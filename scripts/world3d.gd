extends Node3D
## Thornholt 3D world renderer (Keflings-style fixed tilted camera).
## Reads the live game state every frame through `game` (see setup()).
## Coordinates: 1 tile = 1 unit. world px (x, y) -> Vector3(x / 32, h, y / 32).

const Defs = preload("res://scripts/defs.gd")
const MK = preload("res://scripts/w3d/mk.gd")
const Terrain = preload("res://scripts/w3d/terrain.gd")
const Nature = preload("res://scripts/w3d/nature.gd")
const Bld = preload("res://scripts/w3d/bld.gd")
const Ppl = preload("res://scripts/w3d/ppl.gd")

const T := 32.0
const PITCH_DEG := 41.0
const FOV := 30.0
const TILES_ACROSS := 11.0
const ZMIN := 0.17
const ZMAX := 3.0

const SH_SOLID = preload("res://scripts/w3d/solid.gdshader")
const SH_CLOTH = preload("res://scripts/w3d/cloth.gdshader")
const SH_GLOW = preload("res://scripts/w3d/glow.gdshader")
const SH_GHOST = preload("res://scripts/w3d/ghost.gdshader")
const SH_GHOST_X = preload("res://scripts/w3d/ghost_xray.gdshader")
const SH_FX = preload("res://scripts/w3d/fx.gdshader")
const SH_POOL = preload("res://scripts/w3d/pool.gdshader")
const SH_SPARK = preload("res://scripts/w3d/spark.gdshader")
const SH_RIPPLE = preload("res://scripts/w3d/ripple.gdshader")
const SH_TERRAIN = preload("res://scripts/w3d/terrain.gdshader")
const SH_WATER = preload("res://scripts/w3d/water.gdshader")
const SH_NATURE = preload("res://scripts/w3d/nature.gdshader")

var game = null
var focus := Vector2(28 * 32, 21 * 32)
var zoom := 1.0

var cam: Camera3D
var sun: DirectionalLight3D
var wenv: WorldEnvironment
var env: Environment
var terr: Terrain = null
var W := 56
var H := 42
var biome := 0
var season := 1.0
var look: Dictionary = {}
var anim := 0.0

# materials
var m_terrain: ShaderMaterial
var m_water: ShaderMaterial
var m_nature: ShaderMaterial
var m_solid: ShaderMaterial
var m_char: ShaderMaterial
var m_glow: ShaderMaterial
var m_cloth: ShaderMaterial
var m_ghost_ok: ShaderMaterial
var m_ghost_bad: ShaderMaterial
var m_fx: ShaderMaterial
var m_sel: ShaderMaterial
var m_hover: ShaderMaterial
var m_pool: ShaderMaterial
var m_smoke: StandardMaterial3D
var mats: Dictionary = {}

# scene parts
var ground_mi: MeshInstance3D
var water_mi: MeshInstance3D
var ocean_mi: MeshInstance3D
var ocean_mat: StandardMaterial3D
var bridge_mi: MeshInstance3D
var cover_mis: Array = []
var nat_root: Node3D
var bld_root: Node3D
var vill_root: Node3D
var misc_root: Node3D

# nature state
var nat_mesh: Dictionary = {}       # key -> ArrayMesh
var nat_groups: Dictionary = {}     # key -> {"mmi": MultiMeshInstance3D, "dirty": bool}
var node_state: Dictionary = {}     # node id -> {"key", "xf", "c", "stage"}
var _sap_timer := 0.0
var fallers: Array = []

# buildings / people / misc
var bstate: Dictionary = {}
var bmesh_cache: Dictionary = {}
var vstate: Dictionary = {}
var pmesh_cache: Dictionary = {}
var occ_sig := ""
var bodies_sig := ""
var body_nodes: Array = []
var ship_node: Node3D = null
var ghost_node: Node3D = null
var ghost_mi: MeshInstance3D = null
var ghost_foot: MeshInstance3D = null
var ghost_key := ""
var hover_mi: MeshInstance3D
var hover_key := ""
var sel_mi: MeshInstance3D
var sel_key := ""
var spark_mm: MultiMeshInstance3D
var ripple_mm: MultiMeshInstance3D
var night_lights: Array = []
var nk := 0.0

# ================================================================== setup
func setup(g) -> void:
	game = g
	_make_materials()
	cam = Camera3D.new()
	cam.fov = FOV
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.near = 0.5
	cam.far = 200.0
	add_child(cam)
	cam.make_current()
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.4
	sun.light_angular_distance = 0.0
	add_child(sun)
	RenderingServer.directional_shadow_atlas_set_size(2048 if OS.has_feature("mobile") else 4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.2, 0.18)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.72)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.74, 0.8)
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.0
	wenv = WorldEnvironment.new()
	wenv.environment = env
	add_child(wenv)
	get_viewport().msaa_3d = Viewport.MSAA_2X
	for nm in ["nat", "bld", "vill", "misc"]:
		var n := Node3D.new()
		n.name = nm
		add_child(n)
	nat_root = get_node("nat")
	bld_root = get_node("bld")
	vill_root = get_node("vill")
	misc_root = get_node("misc")
	ground_mi = MeshInstance3D.new()
	ground_mi.material_override = m_terrain
	ground_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground_mi)
	# open sea around the map, so each land reads as an island across the water
	ocean_mat = StandardMaterial3D.new()
	ocean_mat.albedo_color = Color(0.13, 0.3, 0.42)
	ocean_mat.roughness = 0.35
	ocean_mat.metallic_specular = 0.6
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400, 1400)
	ocean_mi = MeshInstance3D.new()
	ocean_mi.mesh = pm
	ocean_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ocean_mi.position = Vector3(W * 0.5, Terrain.WATER_Y - 0.025, H * 0.5)
	add_child(ocean_mi)
	water_mi = MeshInstance3D.new()
	water_mi.material_override = m_water
	ocean_mi.material_override = m_water
	water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water_mi)
	bridge_mi = MeshInstance3D.new()
	add_child(bridge_mi)
	# overlays
	hover_mi = MeshInstance3D.new()
	hover_mi.material_override = m_hover
	hover_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	misc_root.add_child(hover_mi)
	sel_mi = MeshInstance3D.new()
	sel_mi.material_override = m_sel
	sel_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	misc_root.add_child(sel_mi)
	spark_mm = _make_billboard_mm(SH_SPARK, 256)
	ripple_mm = _make_flat_mm(SH_RIPPLE, 64)
	rebuild()

func _sm(sh: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

func _make_materials() -> void:
	m_terrain = _sm(SH_TERRAIN)
	m_terrain.set_shader_parameter("noise", Terrain.noise_tex())
	m_water = _sm(SH_WATER)
	m_water.set_shader_parameter("noise", Terrain.noise_tex())
	m_nature = _sm(SH_NATURE)
	m_solid = _sm(SH_SOLID)
	m_char = _sm(SH_SOLID)
	m_glow = _sm(SH_GLOW)
	m_cloth = _sm(SH_CLOTH)
	m_ghost_ok = _sm(SH_GHOST)
	m_ghost_ok.set_shader_parameter("col", Color(0.45, 1.0, 0.5, 0.5))
	m_ghost_bad = _sm(SH_GHOST)
	m_ghost_bad.set_shader_parameter("col", Color(1.0, 0.35, 0.3, 0.5))
	for gm in [m_ghost_ok, m_ghost_bad]:
		var xr := _sm(SH_GHOST_X)
		xr.set_shader_parameter("col", (gm as ShaderMaterial).get_shader_parameter("col"))
		xr.render_priority = 1
		(gm as ShaderMaterial).next_pass = xr
	m_fx = _sm(SH_FX)
	m_sel = _sm(SH_FX)
	m_sel.set_shader_parameter("col", Color(1.0, 0.86, 0.4, 0.95))
	m_sel.set_shader_parameter("pulse", 1.0)
	m_hover = _sm(SH_FX)
	m_hover.set_shader_parameter("col", Color(1.0, 0.97, 0.8, 0.75))
	m_hover.set_shader_parameter("pulse", 0.6)
	m_pool = _sm(SH_POOL)
	mats = {"main": m_solid, "win": m_glow, "cloth": m_cloth}
	m_smoke = StandardMaterial3D.new()
	m_smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_smoke.vertex_color_use_as_albedo = true
	m_smoke.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m_smoke.disable_fog = true
	m_smoke.albedo_color = Color(0.85, 0.85, 0.87, 0.55)
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	gt.gradient = gr
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 32
	gt.height = 32
	m_smoke.albedo_texture = gt

func _make_billboard_mm(sh: Shader, n: int) -> MultiMeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = q
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _sm(sh)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-100, -10, -100), Vector3(300, 40, 300))
	misc_root.add_child(mmi)
	return mmi

func _make_flat_mm(sh: Shader, n: int) -> MultiMeshInstance3D:
	var mmi := _make_billboard_mm(sh, n)
	var p := PlaneMesh.new()
	p.size = Vector2(1, 1)
	mmi.multimesh.mesh = p
	return mmi

# ================================================================== rebuild
func _S() -> Dictionary:
	return game.S if game != null else {}

func rebuild() -> void:
	var S := _S()
	if S.is_empty():
		return
	W = Defs.W
	H = Defs.H
	biome = int(S.get("land", 0)) % 4
	terr = Terrain.new()
	terr.setup(S.get("tiles", ""), W, H, int(S.get("seed", 1)))
	ground_mi.mesh = terr.build_ground_mesh()
	water_mi.mesh = terr.build_water_mesh()
	var bk := MK.new(3)
	terr.build_bridges(bk)
	bridge_mi.mesh = bk.commit({"main": m_solid})
	m_terrain.set_shader_parameter("msize", Vector2(W, H))
	m_terrain.set_shader_parameter("water_y", Terrain.WATER_Y)
	m_water.set_shader_parameter("msize", Vector2(W, H))
	# clear dynamic content
	for g in nat_groups.values():
		(g.mmi as Node).queue_free()
	nat_groups.clear()
	node_state.clear()
	_nat_count = -1
	_nat_timer = 0.0
	nat_mesh.clear()
	for f in fallers:
		(f.node as Node).queue_free()
	fallers.clear()
	for id in bstate.keys():
		_free_building(id)
	bstate.clear()
	bmesh_cache.clear()
	for id in vstate.keys():
		(vstate[id].root as Node).queue_free()
		(vstate[id].drop as Node).queue_free()
	vstate.clear()
	for id in dstate.keys():
		(dstate[id].root as Node).queue_free()
	dstate.clear()
	bodies_sig = "x"
	occ_sig = "x"
	if ship_node != null:
		ship_node.queue_free()
		ship_node = null
	_build_nature_meshes()
	season = -99.0
	_update_look(true)
	_update_cam()
	clamp_focus()
	sync(0.0)

# ================================================================== camera
func _cam_dist() -> float:
	var vs := get_viewport().get_visible_rect().size
	var aspect := vs.x / maxf(1.0, vs.y)
	var tan_h := tan(deg_to_rad(FOV) * 0.5) * minf(aspect, 1.0)
	return TILES_ACROSS / (2.0 * tan_h) / zoom

func _update_cam() -> void:
	if cam == null:
		return
	var p := deg_to_rad(PITCH_DEG)
	var d := _cam_dist()
	var tgt := Vector3(focus.x / T, 0.0, focus.y / T)
	cam.transform = Transform3D(Basis(Vector3.RIGHT, -p), tgt + Vector3(0, sin(p), cos(p)) * d)
	if sun != null:
		sun.directional_shadow_max_distance = d + 14.0
		sun.shadow_enabled = d < 75.0
	cam.far = d + 140.0
	cam.near = clampf(d * 0.02, 0.3, 4.0)
	if env != null:
		env.fog_density = 0.11 / d * clampf(zoom / 0.6, 0.3, 1.0)

func _ray_plane(sp: Vector2, h: float) -> Vector3:
	var o := cam.project_ray_origin(sp)
	var dir := cam.project_ray_normal(sp)
	if absf(dir.y) < 1e-5:
		return o
	var t := (h - o.y) / dir.y
	return o + dir * t

func screen_to_world(screen_pos: Vector2) -> Vector2:
	_update_cam()
	var h := 0.0
	var p := _ray_plane(screen_pos, h)
	for i in 3:
		h = _gh(p.x, p.z)
		p = _ray_plane(screen_pos, h)
	return Vector2(p.x * T, p.z * T)

func world_to_screen(world: Vector2, height: float = 0.0) -> Vector2:
	var p := Vector3(world.x / T, ground_height(world) + height, world.y / T)
	if cam.is_position_behind(p):
		return Vector2(-9999, -9999)
	return cam.unproject_position(p)

func ground_height(world: Vector2) -> float:
	return _gh(world.x / T, world.y / T)

func _gh(tx: float, ty: float) -> float:
	if terr == null:
		return 0.0
	return terr.stand_h(tx, ty)

func pan_screen(delta: Vector2) -> void:
	_update_cam()
	var c := get_viewport().get_visible_rect().size * 0.5
	var a := _ray_plane(c, 0.0)
	var b := _ray_plane(c + delta, 0.0)
	focus -= Vector2(b.x - a.x, b.z - a.z) * T
	clamp_focus()

func zoom_at(screen_pos: Vector2, factor: float) -> void:
	_update_cam()
	var before := _ray_plane(screen_pos, 0.0)
	zoom = clampf(zoom * factor, ZMIN, ZMAX)
	_update_cam()
	var after := _ray_plane(screen_pos, 0.0)
	focus += Vector2(before.x - after.x, before.z - after.z) * T
	clamp_focus()

func clamp_focus() -> void:
	# Keep the point at the centre of the screen over the island (plus a little sea),
	# so any part of the map, edges included, can be dragged into the middle.
	var margin := 2.0
	var fx := clampf(focus.x / T, -margin, W + margin)
	var fy := clampf(focus.y / T, -margin, H + margin)
	focus = Vector2(fx * T, fy * T)
	_update_cam()

# ================================================================== look
static func _c(h: String) -> Color:
	return Color(h)

func _season_key(b: int, s: int) -> Dictionary:
	var L := {}
	match s:
		0:
			L = {"g0": _c("5e7a3a"), "g1": _c("82a04c"), "g2": _c("9eb260"), "leaf_a": _c("6e9442"), "leaf_b": _c("86a650"), "leaf_c": _c("7a9c48"),
				"blossom": _c("d8a2b2"), "blossom_amt": 1.0, "autumn_mix": 0.0, "needle": _c("426442"), "shrub": _c("4e7034"), "grass": _c("7a9a44"),
				"leaf_cover": 1.0, "flowers": 0.85, "snow": 0.0, "ice": 0.0}
		1:
			L = {"g0": _c("587436"), "g1": _c("7a9646"), "g2": _c("97a456"), "leaf_a": _c("4c6c32"), "leaf_b": _c("62843c"), "leaf_c": _c("587a36"),
				"blossom": _c("ecd2d6"), "blossom_amt": 0.0, "autumn_mix": 0.0, "needle": _c("3a5a3a"), "shrub": _c("3e5e2c"), "grass": _c("5e7e38"),
				"leaf_cover": 1.0, "flowers": 0.45, "snow": 0.0, "ice": 0.0}
		2:
			L = {"g0": _c("6c6834"), "g1": _c("958a48"), "g2": _c("ab964e"), "leaf_a": _c("c49434"), "leaf_b": _c("b4622a"), "leaf_c": _c("8a3624"),
				"blossom": _c("cf9a2e"), "blossom_amt": 0.0, "autumn_mix": 1.0, "needle": _c("3a563a"), "shrub": _c("8a4e22"), "grass": _c("8e8a46"),
				"leaf_cover": 0.92, "flowers": 0.0, "snow": 0.0, "ice": 0.0}
		_:
			L = {"g0": _c("6a6a56"), "g1": _c("7c7a64"), "g2": _c("8a8670"), "leaf_a": _c("7a5a34"), "leaf_b": _c("6a4a2a"), "leaf_c": _c("5a3a22"),
				"blossom": _c("7a5a34"), "blossom_amt": 0.0, "autumn_mix": 1.0, "needle": _c("2e463a"), "shrub": _c("3e4a36"), "grass": _c("8a8a70"),
				"leaf_cover": 0.0, "flowers": 0.0, "snow": 1.0, "ice": 1.0}
	L.heath = _c("7a5e76")
	L.heath_amt = 0.0
	L.soil = _c("7a6646")
	L.sand0 = _c("b9a57c")
	L.sand1 = _c("cfbd92")
	L.rock0 = _c("6e6858")
	L.rock1 = _c("8e8672")
	L.bed = _c("3e5048")
	L.shallow = _c("6a9a92")
	L.deep = _c("33607a")
	L.foam = _c("d4dccc")
	match b:
		1:
			for k in ["g0", "g1", "g2", "grass", "shrub"]:
				L[k] = (L[k] as Color).lerp(_c("5e8a34"), 0.12 if s != 3 else 0.0)
			L.shallow = _c("5a8678")
		2:
			for k in ["g0", "g1", "g2", "grass"]:
				L[k] = (L[k] as Color).lerp(_c("6c6e58"), 0.42)
			for k in ["leaf_a", "leaf_b", "leaf_c", "shrub", "needle"]:
				L[k] = (L[k] as Color).lerp(_c("5a5e4a"), 0.25)
			L.heath_amt = 0.85 if s != 3 else 0.3
			L.rock0 = _c("5e6062")
			L.rock1 = _c("8a8c8c")
			L.sand0 = _c("9e9884")
			L.sand1 = _c("b2ab94")
			L.shallow = _c("50707a")
			L.deep = _c("24404e")
			L.snow = float(L.snow) * 0.85
		3:
			for k in ["g0", "g1", "g2", "grass"]:
				L[k] = (L[k] as Color).lerp(_c("5e6e5e"), 0.3)
			L.rock0 = _c("6a6e74")
			L.rock1 = _c("9a9ea4")
			L.sand0 = _c("aea79c")
			L.sand1 = _c("c4beb2")
			L.shallow = _c("6c8e9e")
			L.deep = _c("2c4a5e")
			if s == 2:
				L.snow = 0.35
				L.leaf_cover = 0.7
			elif s == 0:
				L.snow = 0.25
	return L

func _season_look(b: int, s: float) -> Dictionary:
	var a := int(floor(s)) % 4
	var nb := (a + 1) % 4
	var t := smoothstep(0.6, 1.0, s - floor(s))
	var A := _season_key(b, a)
	var B := _season_key(b, nb)
	var out := {}
	for k in A:
		var va = A[k]
		var vb = B[k]
		if va is Color:
			out[k] = (va as Color).lerp(vb as Color, t)
		else:
			out[k] = lerpf(float(va), float(vb), t)
	# leaves fall before the snow comes; buds return after it melts
	if a == 2:
		out.leaf_cover = lerpf(float(A.leaf_cover), 0.0, smoothstep(0.55, 0.9, s - floor(s)))
	if a == 3:
		out.leaf_cover = lerpf(0.0, 1.0, smoothstep(0.85, 1.0, s - floor(s)))
	return out

func _update_look(force: bool = false) -> void:
	var S := _S()
	var s := fposmod(float(S.get("season", 1.0)), 4.0)
	if not force and absf(s - season) < 0.002:
		return
	season = s
	look = _season_look(biome, s)
	for k in ["g0", "g1", "g2", "heath", "soil", "sand0", "sand1", "rock0", "rock1", "bed"]:
		m_terrain.set_shader_parameter(k, look[k])
	m_terrain.set_shader_parameter("heath_amt", look.heath_amt)
	m_terrain.set_shader_parameter("snow", look.snow)
	for k in ["leaf_a", "leaf_b", "leaf_c", "blossom", "needle", "shrub", "grass"]:
		m_nature.set_shader_parameter(k, look[k])
	for k in ["blossom_amt", "autumn_mix", "leaf_cover", "snow", "flowers"]:
		m_nature.set_shader_parameter(k, look[k])
	m_water.set_shader_parameter("shallow", look.shallow)
	m_water.set_shader_parameter("deep", look.deep)
	if ocean_mat != null:
		ocean_mat.albedo_color = Color(look.deep).lightened(0.1)
	m_water.set_shader_parameter("foam", look.foam)
	m_water.set_shader_parameter("ice", look.ice * (1.0 if biome == 3 else 0.6))
	m_solid.set_shader_parameter("snow", look.snow)
	for st in bstate.values():
		if st.get("cutmat") != null:
			(st.cutmat as ShaderMaterial).set_shader_parameter("snow", look.snow)

func _night_amount(ph: float) -> float:
	if ph < 0.7:
		return 0.0
	if ph < 0.8:
		return (ph - 0.7) / 0.1
	if ph < 0.95:
		return 1.0
	return (1.0 - ph) / 0.05

func _update_light() -> void:
	var ph: float = game.phase() if game != null else 0.3
	nk = _night_amount(ph)
	var dusk := 0.0
	if ph > 0.62 and ph < 0.86:
		dusk = 1.0 - absf(ph - 0.74) / 0.12
	var dawn := 0.0
	if ph > 0.93 or ph < 0.06:
		var d := ph - 1.0 if ph > 0.5 else ph
		dawn = 1.0 - absf(d - 0.0) / 0.07
	dusk = maxf(dusk, dawn * 0.8)
	var snow: float = look.get("snow", 0.0)
	var day_col := Color(1.0, 0.95, 0.86).lerp(Color(0.92, 0.95, 1.0), snow * 0.6)
	if biome == 2:
		day_col = day_col.lerp(Color(0.9, 0.93, 0.96), 0.35)
	var dusk_col := Color(1.0, 0.62, 0.36)
	var moon_col := Color(0.55, 0.65, 1.0)
	var col := day_col.lerp(dusk_col, clampf(dusk, 0.0, 1.0) * 0.85).lerp(moon_col, nk)
	var energy := lerpf(lerpf(1.25, 0.95, clampf(dusk, 0, 1)), 0.3, nk)
	energy *= lerpf(1.0, 0.72, snow)
	var elev := deg_to_rad(lerpf(lerpf(52.0, 24.0, clampf(dusk, 0, 1)), 48.0, nk))
	var azi := deg_to_rad(-38.0)
	var dir := Vector3(sin(azi + PI) * cos(elev), -sin(elev), cos(azi + PI) * cos(elev))
	dir = Vector3(0.55 * cos(elev), -sin(elev), -0.6 * cos(elev)).normalized()
	sun.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), Vector3.ZERO)
	sun.light_color = col
	sun.light_energy = energy
	sun.shadow_opacity = lerpf(0.7, 0.5, nk)
	var amb_day := Color(0.6, 0.66, 0.74).lerp(Color(0.58, 0.62, 0.7), snow)
	var amb := amb_day.lerp(Color(0.62, 0.5, 0.48), clampf(dusk, 0, 1) * 0.4).lerp(Color(0.26, 0.32, 0.56), nk)
	env.ambient_light_color = amb
	env.ambient_light_energy = lerpf(0.7, 0.55, nk)
	var edge := ocean_mat.albedo_color if ocean_mat != null else Color(0.13, 0.3, 0.42)
	env.background_color = Color(0.14, 0.27, 0.36).lerp(Color(0.03, 0.04, 0.08), nk)
	m_terrain.set_shader_parameter("edge_col", edge)
	m_water.set_shader_parameter("edge_col", edge)
	env.fog_light_color = Color(0.72, 0.76, 0.82).lerp(Color(0.85, 0.6, 0.45), clampf(dusk, 0, 1) * 0.5).lerp(Color(0.1, 0.12, 0.22), nk)
	m_glow.set_shader_parameter("night", clampf(nk * 1.1 + dusk * 0.25, 0.0, 1.0))
	m_pool.set_shader_parameter("amount", nk)
	m_smoke.albedo_color = Color(0.85, 0.85, 0.87, 0.55).lerp(Color(0.3, 0.32, 0.4, 0.4), nk)
	m_water.set_shader_parameter("night", nk)
	for l in night_lights:
		(l as OmniLight3D).light_energy = nk * 1.4
		(l as OmniLight3D).visible = nk > 0.02

# ================================================================== nature
func _build_nature_meshes() -> void:
	var rc: Array = []
	var moss := Color("5c7034")
	match biome:
		2:
			rc = [_c("45474a"), _c("6f7276"), _c("9a9da0"), _c("bcbfc0")]
			moss = _c("6a7a4a")
		3:
			rc = [_c("4a4e56"), _c("737882"), _c("9ea3ac"), _c("c4c8ce")]
			moss = _c("5a6a5a")
		_:
			rc = [_c("4a4842"), _c("7a766c"), _c("a19d92"), _c("c6c1b4")]
	var m := {"main": m_nature}
	for i in 3:
		nat_mesh["broad%d" % i] = Nature.broadleaf(100 + i, i).commit(m)
		nat_mesh["pine%d" % i] = Nature.conifer(200 + i, i).commit(m)
		nat_mesh["rock%d" % i] = Nature.rock(300 + i, i, moss, rc).commit(m)
	nat_mesh["birch"] = Nature.broadleaf(150, 3).commit(m)
	nat_mesh["stump"] = Nature.stump(400).commit(m)
	for i in 2:
		nat_mesh["bush%d" % i] = Nature.bush(500 + i, false, i).commit(m)
		nat_mesh["bush%db" % i] = Nature.bush(500 + i, true, i).commit(m)
	nat_mesh["tuft"] = Nature.tuft(600).commit(m)
	nat_mesh["flowers"] = Nature.flowers(601, [_c("e8e0c8"), _c("e2c24a"), _c("b86a9a"), _c("d8584a"), _c("8aa0d8")]).commit(m)
	nat_mesh["heather"] = Nature.heather(602).commit(m)
	nat_mesh["pebbles"] = Nature.pebbles(603, rc).commit(m)

func _h01(a: float) -> float:
	return fposmod(sin(a * 12.9898) * 43758.5453, 1.0)

func _node_key_xf(n: Dictionary) -> Array:
	var id := int(n.id)
	var v := float(n.get("v", 0.5))
	var tx := float(n.x) + 0.5 + (_h01(id * 1.3) - 0.5) * 0.3
	var tz := float(n.y) + 0.5 + (_h01(id * 2.7) - 0.5) * 0.3
	var yaw := _h01(id * 0.77) * TAU
	var key := ""
	var sc := 1.0
	match String(n.type):
		"tree":
			var stage := int(n.get("stage", 2))
			var conifer := v >= 0.62
			var vi := int(v * 1000.0) % 3
			if conifer:
				key = "pine%d" % vi
			else:
				key = "broad%d" % vi
				if biome == 1 and _h01(id * 3.1) > 0.62:
					key = "birch"
			var base := lerpf(1.0, 1.42, _h01(id * 5.3))
			if biome == 2:
				base *= 0.85
			if stage == 0:
				key = "stump"
				sc = lerpf(0.9, 1.2, _h01(id * 5.3))
			elif stage == 1:
				var g := clampf(1.0 - float(n.get("regrow", 0.0)) / Defs.REG2, 0.0, 1.0)
				sc = base * (0.2 + 0.55 * g)
			else:
				sc = base
		"rock":
			key = "rock%d" % (id % 3)
			var amt := clampf(float(n.get("amt", 20)) / 30.0, 0.0, 1.0)
			sc = 0.55 + 0.6 * amt
			if biome == 2:
				sc *= 1.15
		_:
			var berries := float(n.get("amt", 0)) > 0.0
			key = "bush%d%s" % [id % 2, "b" if berries else ""]
			sc = lerpf(0.85, 1.15, _h01(id * 4.1))
	var y := _gh(tx, tz) - (0.03 if key.begins_with("rock") else 0.0)
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(tx, y, tz))
	return [key, xf]

const CHUNK := 8

func _gkey(key: String, xf: Transform3D) -> String:
	return "%s@%d,%d" % [key, int(floor(xf.origin.x / CHUNK)), int(floor(xf.origin.z / CHUNK))]

func _group(gk: String) -> Dictionary:
	var g: Dictionary = nat_groups.get(gk, {})
	if g.is_empty():
		var key := gk.get_slice("@", 0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true
		mm.mesh = nat_mesh[key]
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		nat_root.add_child(mmi)
		g = {"mmi": mmi, "dirty": true}
		nat_groups[gk] = g
	return g

var _nat_timer := 0.0
var _nat_count := -1

func _sync_nature(dt: float) -> void:
	_animate_fallers(dt)
	var S := _S()
	var nodes: Array = S.get("nodes", [])
	_nat_timer -= dt
	if _nat_timer > 0.0 and nodes.size() == _nat_count:
		return
	_nat_timer = 0.12
	_nat_count = nodes.size()
	var seen := {}
	_sap_timer -= 0.12
	var do_sap := _sap_timer <= 0.0
	if do_sap:
		_sap_timer = 0.5
	for n in nodes:
		var id := int(n.id)
		seen[id] = true
		var st: Dictionary = node_state.get(id, {})
		var stage := int(n.get("stage", 2))
		var amt := float(n.get("amt", 0))
		if not st.is_empty() and int(st.stage) == stage and float(st.amt) == amt and not (stage == 1 and do_sap):
			continue
		var r := _node_key_xf(n)
		var key: String = r[0]
		var xf: Transform3D = r[1]
		var gk := _gkey(key, xf)
		if st.is_empty():
			node_state[id] = {"key": key, "gk": gk, "xf": xf, "c": Color(_h01(id * 9.1), 0, 0, 0), "stage": stage, "amt": amt}
			_group(gk).dirty = true
			continue
		if st.gk != gk or not (st.xf as Transform3D).is_equal_approx(xf):
			if int(st.stage) == 2 and stage == 0 and String(n.type) == "tree":
				_spawn_faller(String(st.key), st.xf)
			_group(String(st.gk)).dirty = true
			_group(gk).dirty = true
			st.key = key
			st.gk = gk
			st.xf = xf
		st.stage = stage
		st.amt = amt
	for id in node_state.keys():
		if not seen.has(id):
			var gone: Dictionary = node_state[id]
			var gkey := String(gone.key)
			if int(gone.stage) == 2 and (gkey.begins_with("broad") or gkey.begins_with("pine") or gkey == "birch") and _nat_count >= 0:
				_spawn_faller(gkey, gone.xf)
			_group(String(gone.gk)).dirty = true
			node_state.erase(id)
	var dirty: Array = []
	for gk in nat_groups:
		if nat_groups[gk].dirty:
			dirty.append(gk)
	if not dirty.is_empty():
		var lists := {}
		for gk in dirty:
			lists[gk] = []
			nat_groups[gk].dirty = false
		for id in node_state:
			var ns: Dictionary = node_state[id]
			if lists.has(ns.gk):
				(lists[ns.gk] as Array).append(ns)
		for gk in dirty:
			var list: Array = lists[gk]
			var mmi: MultiMeshInstance3D = nat_groups[gk].mmi
			var mm: MultiMesh = mmi.multimesh
			mm.instance_count = list.size()
			mmi.visible = list.size() > 0
			for i in list.size():
				mm.set_instance_transform(i, list[i].xf)
				mm.set_instance_custom_data(i, list[i].c)
				mm.set_instance_color(i, Color.WHITE)

func _animate_fallers(dt: float) -> void:
	for f in fallers:
		f.t += dt
		var nd: Node3D = f.node
		var fx: Transform3D = f.xf
		var k := clampf(f.t / 0.9, 0.0, 1.0)
		var ang := k * k * 1.45
		var s := 1.0
		if f.t > 0.9:
			s = clampf(1.0 - (f.t - 0.9) / 0.6, 0.01, 1.0)
		nd.transform = Transform3D(Basis(f.axis as Vector3, ang) * fx.basis.scaled(Vector3(s, s, s)), fx.origin)
	for i in range(fallers.size() - 1, -1, -1):
		if fallers[i].t > 1.5:
			(fallers[i].node as Node).queue_free()
			fallers.remove_at(i)

func _spawn_faller(key: String, xf: Transform3D) -> void:
	if not nat_mesh.has(key):
		return
	var mi := MeshInstance3D.new()
	mi.mesh = nat_mesh[key]
	nat_root.add_child(mi)
	mi.transform = xf
	var a := randf() * TAU
	fallers.append({"node": mi, "t": 0.0, "xf": xf, "axis": Vector3(cos(a), 0, sin(a))})

func _build_cover(occ: PackedByteArray) -> void:
	for m in cover_mis:
		(m as Node).queue_free()
	cover_mis.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_S().get("seed", 1)) + 77
	var lists := {"tuft": [], "flowers": [], "pebbles": [], "heather": []}
	for y in H:
		for x in W:
			var t := int(terr.tiles[y * W + x])
			if occ[y * W + x] != 0:
				continue
			if t == 0:
				var n := 2 if biome != 2 else 1
				for i in n:
					lists.tuft.append(Vector2(x + rng.randf(), y + rng.randf()))
				if rng.randf() < (0.35 if biome != 2 else 0.15):
					lists.flowers.append(Vector2(x + rng.randf(), y + rng.randf()))
				if biome == 2 and rng.randf() < 0.45:
					lists.heather.append(Vector2(x + rng.randf(), y + rng.randf()))
			elif t == 3:
				if rng.randf() < 0.7:
					lists.pebbles.append(Vector2(x + rng.randf(), y + rng.randf()))
				if biome == 2 and rng.randf() < 0.35:
					lists.heather.append(Vector2(x + rng.randf(), y + rng.randf()))
				elif rng.randf() < 0.3:
					lists.tuft.append(Vector2(x + rng.randf(), y + rng.randf()))
	for key in lists:
		var pts: Array = lists[key]
		var chunks := {}
		for p in pts:
			var pv: Vector2 = p
			var ck := Vector2i(int(floor(pv.x / CHUNK)), int(floor(pv.y / CHUNK)))
			if not chunks.has(ck):
				chunks[ck] = []
			(chunks[ck] as Array).append(pv)
		for ck in chunks:
			var cp: Array = chunks[ck]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.use_colors = true
			mm.mesh = nat_mesh[key]
			mm.instance_count = cp.size()
			for i in cp.size():
				var p: Vector2 = cp[i]
				var sc := rng.randf_range(0.8, 1.35)
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc)), Vector3(p.x, terr.terrain_h(p.x, p.y), p.y)))
				mm.set_instance_custom_data(i, Color(rng.randf(), 0, 0, 0))
				mm.set_instance_color(i, Color.WHITE)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			nat_root.add_child(mmi)
			cover_mis.append(mmi)

# ================================================================== buildings
func _bdef(type: String) -> Dictionary:
	if Defs.B.has(type):
		return Defs.B[type]
	if type == "dock":
		return {"w": 2, "h": 2}
	return {"w": 2, "h": 2}

func _water_dir(bx: int, by: int, w: int, h: int) -> Vector2i:
	var best := Vector2i(0, 1)
	var bc := -1
	for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
		var c := 0
		for k in range(1, 3):
			if d.x == 0:
				for i in w:
					var ty: int = (by + h - 1 + k) if d.y > 0 else (by - k)
					if terr.tile(bx + i, ty) == 1:
						c += 1
			else:
				for j in h:
					var tx: int = (bx + w - 1 + k) if d.x > 0 else (bx - k)
					if terr.tile(tx, by + j) == 1:
						c += 1
		if c > bc:
			bc = c
			best = d
	return best

func _dir_yaw(d: Vector2i) -> float:
	if d == Vector2i(0, -1):
		return PI
	if d == Vector2i(1, 0):
		return PI * 0.5
	if d == Vector2i(-1, 0):
		return -PI * 0.5
	return 0.0

func _bmesh(type: String, b: Dictionary) -> Dictionary:
	var graves := int(b.get("graves", 0)) if type == "graveyard" else 0
	var variant := int(b.get("id", 0)) % 3 if type == "house" else 0
	var key := "%s|%d|%d" % [type, variant, graves]
	if bmesh_cache.has(key):
		return bmesh_cache[key]
	var d := _bdef(type)
	var r := Bld.build(type, int(d.w), int(d.h), {"seed": variant, "graves": graves})
	var mk: MK = r.k
	var mesh := mk.commit(mats)
	var e := {"mesh": mesh, "chimneys": r.chimneys, "height": r.height, "saw": r.get("saw"), "ship": r.get("ship"), "sails": r.get("sails")}
	bmesh_cache[key] = e
	return e

func _base_y(bx: int, by: int, w: int, h: int) -> float:
	var hm := -1.0
	for j in range(0, h * 2 + 1):
		for i in range(0, w * 2 + 1):
			var px := bx + 0.15 + (w - 0.3) * i / float(w * 2)
			var py := by + 0.15 + (h - 0.3) * j / float(h * 2)
			hm = maxf(hm, terr.terrain_h(px, py))
	return maxf(hm, Terrain.WATER_Y + 0.04)

func _free_building(id) -> void:
	var st: Dictionary = bstate.get(id, {})
	if st.is_empty():
		return
	(st.root as Node).queue_free()
	for l in st.get("lights", []):
		night_lights.erase(l)

func _scaffold_mesh(w: int, h: int, ht: float) -> ArrayMesh:
	var key := "scaf|%d|%d|%.2f" % [w, h, ht]
	if bmesh_cache.has(key):
		return bmesh_cache[key].mesh
	var k := MK.new(w * 13 + h)
	var pole := Color("8a6a44")
	var top := clampf(ht * 0.85, 0.5, 2.6)
	var x0 := 0.12
	var x1 := w - 0.12
	var z0 := 0.12
	var z1 := h - 0.12
	var xs: Array = []
	var nx := maxi(2, w + 1)
	for i in nx:
		xs.append(lerpf(x0, x1, float(i) / (nx - 1)))
	for x in xs:
		k.beam(Vector3(x, 0, z1), Vector3(x, top, z1), 0.04, pole)
		k.beam(Vector3(x, 0, z0), Vector3(x, top, z0), 0.04, pole)
	for z in [lerpf(z0, z1, 0.5)]:
		k.beam(Vector3(x0, 0, z), Vector3(x0, top, z), 0.04, pole)
		k.beam(Vector3(x1, 0, z), Vector3(x1, top, z), 0.04, pole)
	var y := 0.45
	while y < top:
		k.beam(Vector3(x0, y, z1), Vector3(x1, y, z1), 0.03, pole)
		k.beam(Vector3(x0, y, z0), Vector3(x1, y, z0), 0.03, pole)
		k.beam(Vector3(x0, y, z0), Vector3(x0, y, z1), 0.03, pole)
		k.beam(Vector3(x1, y, z0), Vector3(x1, y, z1), 0.03, pole)
		k.boxb(Vector3((x0 + x1) * 0.5, y + 0.015, z1 + 0.06), Vector3(x1 - x0, 0.02, 0.14), Color("a08058"))
		y += 0.6
	k.beam(Vector3(x0, 0.05, z1), Vector3(x0 + (x1 - x0) * 0.5, top * 0.8, z1), 0.025, pole)
	# chalk lines + corner stakes
	k.frame_rect(0.05, 0.05, w - 0.05, h - 0.05, 0.03, 0.015, Color("e8e2d0"))
	# heaps of material by the door
	k.jit = 0.08
	for i in 3:
		k.blob(Vector3(w - 0.25 - i * 0.12, 0.05, h + 0.18), Vector3(0.08, 0.06, 0.07), Color("8f8a80"), 0.2, 0)
	k.push_at(Vector3(0.35, 0, h + 0.2))
	Bld.log_h(k, Vector3(-0.22, 0.05, 0), Vector3(0.22, 0.05, 0), 0.045)
	Bld.log_h(k, Vector3(-0.22, 0.05, 0.1), Vector3(0.22, 0.05, 0.1), 0.045)
	Bld.log_h(k, Vector3(-0.22, 0.13, 0.05), Vector3(0.22, 0.13, 0.05), 0.045)
	k.pop()
	var m := k.commit({"main": m_solid})
	bmesh_cache[key] = {"mesh": m}
	return m

func _make_smoke(p: Vector3) -> CPUParticles3D:
	var cp := CPUParticles3D.new()
	cp.amount = 9
	cp.lifetime = 3.2
	cp.preprocess = 3.0
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	q.material = m_smoke
	cp.mesh = q
	cp.direction = Vector3(0.2, 1, -0.1)
	cp.spread = 12.0
	cp.gravity = Vector3(0.12, 0.05, -0.05)
	cp.initial_velocity_min = 0.18
	cp.initial_velocity_max = 0.28
	cp.scale_amount_min = 0.6
	cp.scale_amount_max = 1.0
	var c := Curve.new()
	c.add_point(Vector2(0, 0.5))
	c.add_point(Vector2(1, 2.2))
	cp.scale_amount_curve = c
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 0.0))
	gr.add_point(0.15, Color(1, 1, 1, 0.75))
	gr.set_color(gr.get_point_count() - 1, Color(1, 1, 1, 0.0))
	cp.color_ramp = gr
	cp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cp.local_coords = false
	cp.position = p
	return cp

func _make_building(b: Dictionary) -> Dictionary:
	var type := String(b.type)
	var d := _bdef(type)
	var w := int(d.w)
	var h := int(d.h)
	var bx := int(b.x)
	var by := int(b.y)
	var root := Node3D.new()
	bld_root.add_child(root)
	var base := _base_y(bx, by, w, h)
	root.position = Vector3(bx, base, by)
	var st := {"root": root, "sig": "", "type": type, "lights": []}
	var e := _bmesh(type, b)
	var holder := Node3D.new()
	root.add_child(holder)
	if type == "dock":
		var wd := _water_dir(bx, by, w, h)
		holder.transform = Transform3D(Basis(Vector3.UP, _dir_yaw(wd)), Vector3(w * 0.5, 0, h * 0.5)) * Transform3D(Basis.IDENTITY, Vector3(-w * 0.5, 0, -h * 0.5))
		st.dock_xf = holder.transform
	var mi := MeshInstance3D.new()
	mi.mesh = e.mesh
	holder.add_child(mi)
	st.mi = mi
	st.e = e
	st.holder = holder
	st.height = float(e.height)
	return st

func _sync_buildings(dt: float) -> void:
	var S := _S()
	var seen := {}
	var busy_set := {}
	for v in S.get("villagers", []):
		if String(v.get("state", "")) == "work":
			var jb = (v.job as Dictionary).get("b")
			if jb != null:
				busy_set[int(jb)] = true
	for b in S.get("buildings", []):
		var id := int(b.id)
		seen[id] = true
		var type := String(b.type)
		var done := bool(b.get("done", true))
		var graves := int(b.get("graves", 0))
		var sig := "%s|%d|%d|%d|%d" % [type, int(b.x), int(b.y), graves, int(done)]
		var st: Dictionary = bstate.get(id, {})
		if st.is_empty() or (st.sig as String).get_slice("|", 0) != type or (st.sig as String).get_slice("|", 1) != str(int(b.x)) or (st.sig as String).get_slice("|", 2) != str(int(b.y)) or (st.sig as String).get_slice("|", 3) != str(graves):
			if not st.is_empty():
				_free_building(id)
			st = _make_building(b)
			bstate[id] = st
		if st.sig != sig:
			st.sig = sig
			_apply_done(st, b, done)
		if not done:
			var prog := clampf(float(b.get("prog", 0.0)), 0.0, 1.0)
			var cut: float = (st.root as Node3D).position.y + prog * float(st.height) * 1.02 - 0.02
			(st.cutmat as ShaderMaterial).set_shader_parameter("cut_y", cut)
			(st.mi as MeshInstance3D).visible = prog > 0.01
		# animated bits
		if st.has("saw") and st.saw != null:
			var busy := bool(b.get("busy", false)) or busy_set.has(id)
			var sn: Node3D = st.saw
			sn.position.y = float(st.saw_y) + (sin(anim * 14.0) * 0.07 if busy else 0.0)
		if st.get("sails") != null:
			var busy2 := busy_set.has(id)
			st.sail_spd = lerpf(float(st.get("sail_spd", 0.3)), 2.2 if busy2 else 0.35, clampf(dt * 0.8, 0.0, 1.0))
			(st.sails as Node3D).rotation.z += float(st.sail_spd) * dt
		if type == "farm":
			_sync_crop(st, b)
	for id in bstate.keys():
		if not seen.has(id):
			_free_building(id)
			bstate.erase(id)

func _apply_done(st: Dictionary, b: Dictionary, done: bool) -> void:
	var root: Node3D = st.root
	var mi: MeshInstance3D = st.mi
	var e: Dictionary = st.e
	for c in st.get("dyn", []):
		(c as Node).queue_free()
	for l in st.get("lights", []):
		night_lights.erase(l)
	st.lights = []
	var dyn: Array = []
	st.saw = null
	st.sails = null
	if done:
		mi.material_override = null
		mi.visible = true
		st.cutmat = null
		var holder: Node3D = st.holder
		for cp in e.chimneys:
			var sm := _make_smoke(cp)
			holder.add_child(sm)
			dyn.append(sm)
		if e.saw != null:
			var sk := Bld.saw_mesh()
			var smi := MeshInstance3D.new()
			smi.mesh = sk.commit({"main": m_solid})
			smi.position = e.saw
			holder.add_child(smi)
			st.saw = smi
			st.saw_y = (e.saw as Vector3).y
			dyn.append(smi)
		if e.get("sails") != null:
			var sm2 := MeshInstance3D.new()
			sm2.mesh = Bld.sails_mesh().commit({"main": m_solid, "cloth": m_cloth})
			sm2.position = e.sails
			holder.add_child(sm2)
			st.sails = sm2
			dyn.append(sm2)
		var type := String(b.type)
		var d := _bdef(type)
		if type in ["hall", "house", "castle", "tower", "store", "dock", "mason", "mill", "gristmill", "bakery", "smokehouse"]:
			var pool := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			var r := 1.6 if type in ["hall", "castle"] else 1.1
			pm.size = Vector2(r * 2.0, r * 2.0)
			pool.mesh = pm
			pool.material_override = m_pool
			pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pool.position = Vector3(int(d.w) * 0.5, 0.04, int(d.h) + 0.1)
			if type == "tower":
				pool.position = Vector3(1.0, 0.04, 1.0)
			root.add_child(pool)
			dyn.append(pool)
		if type in ["hall", "castle"]:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.7, 0.4)
			l.omni_range = 3.2
			l.light_energy = 0.0
			l.shadow_enabled = false
			l.position = Vector3(int(d.w) * 0.5, 0.8, int(d.h) + 0.5)
			root.add_child(l)
			dyn.append(l)
			st.lights.append(l)
			night_lights.append(l)
	else:
		var cm: ShaderMaterial = m_solid.duplicate()
		cm.set_shader_parameter("snow", look.get("snow", 0.0))
		mi.material_override = cm
		st.cutmat = cm
		var d := _bdef(String(b.type))
		var sc := MeshInstance3D.new()
		sc.mesh = _scaffold_mesh(int(d.w), int(d.h), float(st.height))
		root.add_child(sc)
		dyn.append(sc)
	st.dyn = dyn

func _sync_crop(st: Dictionary, b: Dictionary) -> void:
	var crop := int(b.get("crop", 0))
	var g := clampf(float(b.get("grow", 0.0)), 0.0, 1.0)
	var bucket := int(g * 6.0) if crop == 1 else 0
	var key := "crop|%d|%d" % [crop, bucket]
	if st.get("crop_key", "") == key:
		return
	st.crop_key = key
	if not bmesh_cache.has(key):
		bmesh_cache[key] = {"mesh": Bld.crop_mesh(crop, (bucket + 0.5) / 6.0).commit({"main": m_nature})}
	if not st.has("crop_mi"):
		var cmi := MeshInstance3D.new()
		(st.root as Node3D).add_child(cmi)
		st.crop_mi = cmi
	(st.crop_mi as MeshInstance3D).mesh = bmesh_cache[key].mesh
	(st.crop_mi as MeshInstance3D).visible = crop > 0 and bool(b.get("done", true))

func _occupancy() -> PackedByteArray:
	var occ := PackedByteArray()
	occ.resize(W * H)
	for b in _S().get("buildings", []):
		var d := _bdef(String(b.type))
		for j in int(d.h):
			for i in int(d.w):
				var x := int(b.x) + i
				var y := int(b.y) + j
				if x >= 0 and y >= 0 and x < W and y < H:
					occ[y * W + x] = 1
	return occ

func _sync_occupancy() -> void:
	var S := _S()
	var sig := ""
	for b in S.get("buildings", []):
		sig += "%s%d,%d;" % [String(b.type), int(b.x), int(b.y)]
	if sig == occ_sig:
		return
	occ_sig = sig
	var occ := _occupancy()
	# trodden earth: around footprints and doors
	var tr := PackedFloat32Array()
	tr.resize(W * H)
	for b in S.get("buildings", []):
		var type := String(b.type)
		if type == "farm" or type == "graveyard":
			continue
		var d := _bdef(type)
		var bx := int(b.x)
		var by := int(b.y)
		for j in range(-1, int(d.h) + 2):
			for i in range(-1, int(d.w) + 1):
				var x := bx + i
				var y := by + j
				if x < 0 or y < 0 or x >= W or y >= H:
					continue
				var v := 0.22
				if j >= int(d.h):
					v = 0.62 if i == int(d.w) / 2 else 0.3
				tr[y * W + x] = maxf(tr[y * W + x], v)
	m_terrain.set_shader_parameter("fields", terr.field_texture(tr))
	_build_cover(occ)

# ================================================================== villagers
func _pmesh(key: String, maker: Callable) -> ArrayMesh:
	if pmesh_cache.has(key):
		return pmesh_cache[key]
	var k: MK = maker.call()
	var m := k.commit({"main": m_char})
	pmesh_cache[key] = m
	return m

func _make_rig(v: Dictionary) -> Dictionary:
	var root := Node3D.new()
	vill_root.add_child(root)
	var hip := Node3D.new()
	hip.position.y = Ppl.HIP
	root.add_child(hip)
	var body := MeshInstance3D.new()
	body.position.y = -Ppl.HIP
	hip.add_child(body)
	var arm_l := MeshInstance3D.new()
	arm_l.position = Vector3(Ppl.SH_X, Ppl.SHOULDER - Ppl.HIP, 0)
	hip.add_child(arm_l)
	var arm_r := MeshInstance3D.new()
	arm_r.position = Vector3(-Ppl.SH_X, Ppl.SHOULDER - Ppl.HIP, 0)
	hip.add_child(arm_r)
	var tool := MeshInstance3D.new()
	tool.position = Vector3(0, Ppl.HAND_Y, 0)
	arm_r.add_child(tool)
	var shield := MeshInstance3D.new()
	arm_l.add_child(shield)
	var carry := MeshInstance3D.new()
	hip.add_child(carry)
	var leg_l := MeshInstance3D.new()
	leg_l.position = Vector3(Ppl.LEG_X, Ppl.HIP, 0)
	root.add_child(leg_l)
	var leg_r := MeshInstance3D.new()
	leg_r.position = Vector3(-Ppl.LEG_X, Ppl.HIP, 0)
	root.add_child(leg_r)
	var id := int(v.id)
	var drop := MeshInstance3D.new()
	drop.mesh = _drop_mesh()
	drop.material_override = m_drop
	drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drop.visible = false
	vill_root.add_child(drop)
	return {"drop": drop, "root": root, "hip": hip, "body": body, "arm_l": arm_l, "arm_r": arm_r, "tool": tool, "shield": shield, "carry": carry,
		"leg_l": leg_l, "leg_r": leg_r, "sig": "", "yaw": 0.0, "t": _h01(id * 1.7) * 10.0, "walk": 0.0, "last": Vector2(float(v.x), float(v.y)),
		"moving": 0.0, "tool_name": ""}

var _drop_m: ArrayMesh = null
var m_drop: ShaderMaterial = null

func _drop_mesh() -> ArrayMesh:
	if _drop_m == null:
		var k := MK.new(1)
		k.disc(Vector3.ZERO, 0.16, 16, Color(1, 1, 1, 0.45))
		k.ring(Vector3.ZERO, 0.16, 0.22, 16, Color(1, 1, 1, 0.2))
		_drop_m = k.commit()
		m_drop = _sm(SH_FX)
		m_drop.set_shader_parameter("col", Color(0.05, 0.05, 0.08, 1.0))
	return _drop_m

func _tool_for(job: String, work: String) -> String:
	match job:
		"wood": return "axe"
		"stone": return "pick"
		"berry": return "basket"
		"fish": return "rod"
		"farm": return "sickle" if work == "harvest" else "hoe"
		"build", "craft": return "hammer"
		"guard": return "spear"
		"hunt": return "bow"
		"bury": return "shovel"
	return ""

func _rig_sig(v: Dictionary) -> String:
	var job := String((v.job as Dictionary).get("t", "none"))
	var cr = v.get("carry")
	var ct := String((cr as Dictionary).get("type", "")) if cr is Dictionary else ""
	var age := float(v.get("age", 30))
	return "%s|%s|%d|%d|%s" % [job, ct, int(age < 8.0), int(age >= 55.0), _tool_for(job, String(v.get("work", "")))]

func _apply_rig(r: Dictionary, v: Dictionary) -> void:
	var job := String((v.job as Dictionary).get("t", "none"))
	var cr = v.get("carry")
	var ct := String((cr as Dictionary).get("type", "")) if cr is Dictionary else ""
	var age := float(v.get("age", 30))
	var child := age < 8.0
	var elder := age >= 55.0
	var id := int(v.id)
	var knight := job == "guard"
	var tun := Ppl.tunic_for(job, id)
	var skin := Color(String(v.get("skin", "e0ac7e")))
	var hair := Color(String(v.get("hair", "3b2414")))
	var hs := int(v.get("hs", 0))
	var sex := String(v.get("sex", "m" if id % 2 == 0 else "f"))
	var bkey := "body|%s|%s|%s|%s|%d|%s|%d|%d" % [job, tun.to_html(), skin.to_html(), hair.to_html(), hs, sex, int(elder), int(child)]
	(r.body as MeshInstance3D).mesh = _pmesh(bkey, func() -> MK: return Ppl.body({"tunic": tun, "skin": skin, "hair": hair, "hs": hs, "sex": sex, "elder": elder, "child": child, "job": job, "seed": id}))
	var hose := Ppl.hose_for(job, id)
	(r.leg_l as MeshInstance3D).mesh = _pmesh("leg|" + hose.to_html() + str(knight), func() -> MK: return Ppl.leg(hose, knight))
	(r.leg_r as MeshInstance3D).mesh = (r.leg_l as MeshInstance3D).mesh
	var sleeve := Ppl.MAIL if knight else tun
	(r.arm_l as MeshInstance3D).mesh = _pmesh("arm|" + sleeve.to_html() + skin.to_html() + str(knight), func() -> MK: return Ppl.arm(sleeve, skin, knight))
	(r.arm_r as MeshInstance3D).mesh = (r.arm_l as MeshInstance3D).mesh
	var tn := "" if child else _tool_for(job, String(v.get("work", "")))
	if ct != "" and tn != "spear":
		tn = ""
	r.tool_name = tn
	(r.tool as MeshInstance3D).mesh = _pmesh("tool|" + tn, func() -> MK: return Ppl.tool(tn)) if tn != "" else null
	(r.shield as MeshInstance3D).mesh = _pmesh("shield", func() -> MK: return Ppl.shield()) if knight else null
	(r.carry as MeshInstance3D).mesh = _pmesh("carry|" + ct, func() -> MK: return Ppl.carry(ct)) if ct != "" else null
	r.carry_type = ct
	var sc := 0.66 if child else (1.04 if elder else 1.08)
	if sex == "f" and not child:
		sc *= 0.96
	(r.root as Node3D).scale = Vector3(sc, sc, sc)
	r.child = child
	r.elder = elder

func _sync_villagers(dt: float) -> void:
	var S := _S()
	var seen := {}
	var held = game.held if game != null else null
	var held_id := int((held as Dictionary).get("id", -1)) if held is Dictionary else -1
	for v in S.get("villagers", []):
		var id := int(v.id)
		seen[id] = true
		var r: Dictionary = vstate.get(id, {})
		if r.is_empty():
			r = _make_rig(v)
			vstate[id] = r
		var sig := _rig_sig(v)
		if sig != r.sig:
			r.sig = sig
			_apply_rig(r, v)
		_animate_rig(r, v, dt, held_id == id)
	for id in vstate.keys():
		if not seen.has(id):
			(vstate[id].root as Node).queue_free()
			(vstate[id].drop as Node).queue_free()
			vstate.erase(id)

func _animate_rig(r: Dictionary, v: Dictionary, dt: float, is_held: bool) -> void:
	var root: Node3D = r.root
	var state := String(v.get("state", "walk"))
	var drop: MeshInstance3D = r.drop
	if state == "sleep":
		root.visible = false
		drop.visible = false
		return
	root.visible = true
	var p := Vector2(float(v.x), float(v.y))
	var mv: Vector2 = p - (r.last as Vector2)
	r.last = p
	var spd := mv.length() / maxf(dt, 0.001)
	r.moving = lerpf(float(r.moving), 1.0 if spd > 4.0 else 0.0, clampf(dt * 8.0, 0.0, 1.0))
	var t: float = float(r.t) + dt
	r.t = t
	var tx := p.x / T
	var tz := p.y / T
	var hip: Node3D = r.hip
	var arm_l: Node3D = r.arm_l
	var arm_r: Node3D = r.arm_r
	var leg_l: Node3D = r.leg_l
	var leg_r: Node3D = r.leg_r
	var sleepy: bool = game != null and game.is_rest(v)
	var face := float(v.get("face", 1))
	var work := String(v.get("work", ""))
	var held_state := is_held or state == "held"
	# defaults
	var lean := 0.12 if r.elder else 0.0
	var al := 0.0
	var ar := 0.0
	var ll := 0.0
	var lr := 0.0
	var bob := 0.0
	var roll := 0.0
	var arz := 0.0
	var alz := 0.0
	var gy := _gh(tx, tz)
	var tyaw := float(r.yaw)
	if held_state:
		gy += 0.95 + sin(t * 2.2) * 0.04
		tyaw = 0.0
		ll = sin(t * 13.0) * 0.6
		lr = -ll
		al = -2.7 + sin(t * 9.0) * 0.25
		ar = -2.7 - sin(t * 9.0) * 0.25
		alz = 0.3
		arz = -0.3
		roll = sin(t * 2.2) * 0.12
	elif float(r.moving) > 0.3 or state == "walk":
		var f := 12.0 if r.child else (7.5 if r.elder else 10.0)
		r.walk = float(r.walk) + dt * f * clampf(spd / 28.0, 0.6, 1.4)
		var w: float = r.walk
		ll = sin(w) * 0.55
		lr = -ll
		al = -sin(w) * 0.45
		ar = sin(w) * 0.45
		bob = absf(cos(w)) * 0.014
		lean += 0.06
		if mv.length() > 0.05:
			tyaw = atan2(mv.x, mv.y)
	else:
		tyaw = atan2(face, 0.6)
		var breathe := sin(t * 1.6) * 0.02
		al = breathe
		ar = -breathe
		if state == "work" or state == "construct":
			match work:
				"chop", "mine":
					var c := fmod(t * 1.35, 1.0)
					var th := 0.0
					if c < 0.62:
						th = lerpf(-0.6, -2.75, smoothstep(0.0, 1.0, c / 0.62))
					else:
						th = lerpf(-2.75, -0.35, pow((c - 0.62) / 0.38, 0.6))
					al = th
					ar = th
					alz = -0.25
					arz = 0.25
					lean = 0.05 + (0.22 if c > 0.62 else 0.0) * (1.0 - (c - 0.62) / 0.38 if c > 0.62 else 0.0)
				"dig":
					var c2 := sin(t * 3.5)
					al = -0.9 + c2 * 0.4
					ar = -0.6 + c2 * 0.4
					lean = 0.35 + c2 * 0.1
				"pick", "plant", "tend", "harvest":
					lean = 0.55
					al = -0.8 + sin(t * 4.0) * 0.35
					ar = -0.8 - sin(t * 4.0) * 0.35
					if work == "harvest":
						ar = -0.5 + sin(t * 5.0) * 0.6
				"shoot":
					# bow arm out front, draw hand pulls back, then the loose
					var cs := fmod(t * 0.9, 1.0)
					al = -1.5
					alz = -0.15
					ar = -1.45 + (0.25 if cs > 0.85 else 0.0)
					arz = 0.35 - (0.25 * smoothstep(0.0, 0.8, cs) if cs <= 0.85 else 0.0)
					lean = -0.04
				"fish":
					ar = -1.0 + sin(t * 1.3) * 0.06 + (0.25 if fmod(t, 5.0) < 0.3 else 0.0)
					al = -0.8
					alz = -0.3
				_:
					# craft / lift / construct: hammering
					var c3 := fmod(t * 2.2, 1.0)
					ar = lerpf(-0.6, -2.3, c3 / 0.7) if c3 < 0.7 else lerpf(-2.3, -0.5, (c3 - 0.7) / 0.3)
					al = -0.85
					lean = 0.18
		elif state == "think":
			ar = -2.0
			arz = 0.5
		elif sleepy:
			lean += 0.08
	# carrying poses override arms
	var ct := String(r.get("carry_type", ""))
	if ct != "" and not held_state:
		var sway := sin(float(r.walk)) * 0.06
		al = -0.95 + sway
		ar = -0.95 - sway
		alz = 0.12
		arz = -0.12
	if String(r.tool_name) == "spear" and state != "work" and not held_state and ct == "":
		ar = -0.35 + ar * 0.3
	root.position = Vector3(tx, gy, tz)
	drop.visible = held_state
	if held_state:
		drop.position = Vector3(tx, _gh(tx, tz) + 0.02, tz)
	r.yaw = lerp_angle(float(r.yaw), tyaw, clampf(dt * 10.0, 0.0, 1.0))
	root.rotation = Vector3(0, float(r.yaw), 0)
	hip.position.y = Ppl.HIP + bob
	hip.rotation = Vector3(lean, 0, roll)
	arm_l.rotation = Vector3(al, 0, alz)
	arm_r.rotation = Vector3(ar, 0, arz)
	leg_l.rotation = Vector3(ll, 0, 0)
	leg_r.rotation = Vector3(lr, 0, 0)

# ================================================================== bodies, graves, ship
func _sync_bodies() -> void:
	var S := _S()
	var sig := ""
	for b in S.get("bodies", []):
		sig += "b%d,%d;" % [int(b.x), int(b.y)]
	for g in S.get("field_graves", []):
		sig += "g%d,%d;" % [int(g.x), int(g.y)]
	if sig == bodies_sig:
		return
	bodies_sig = sig
	for n in body_nodes:
		(n as Node).queue_free()
	body_nodes.clear()
	var sm := _pmesh("shroud", func() -> MK: return Ppl.shroud_ground())
	var gm := _pmesh("fgrave", func() -> MK: return Ppl.field_grave())
	for b in S.get("bodies", []):
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		var wp := Vector2(float(b.x), float(b.y))
		mi.position = Vector3(wp.x / T, ground_height(wp), wp.y / T)
		misc_root.add_child(mi)
		body_nodes.append(mi)
	for g in S.get("field_graves", []):
		var mi := MeshInstance3D.new()
		mi.mesh = gm
		var wp := Vector2(float(g.x), float(g.y))
		mi.position = Vector3(wp.x / T, ground_height(wp), wp.y / T)
		misc_root.add_child(mi)
		body_nodes.append(mi)

func _sync_ship() -> void:
	var S := _S()
	var tr = S.get("trader")
	var present := tr is Dictionary and bool((tr as Dictionary).get("present", false))
	var dock_st: Dictionary = {}
	if present:
		var did := int((tr as Dictionary).get("dock", 0))
		dock_st = bstate.get(did, {})
		if dock_st.is_empty() or String(dock_st.type) != "dock":
			for st in bstate.values():
				if String(st.type) == "dock":
					dock_st = st
					break
		if dock_st.is_empty() or not dock_st.has("dock_xf"):
			present = false
	if not present:
		if ship_node != null:
			ship_node.visible = false
		return
	if ship_node == null:
		ship_node = Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = _pmesh_mats("ship", func() -> MK: return Bld.ship())
		ship_node.add_child(mi)
		misc_root.add_child(ship_node)
	ship_node.visible = true
	var root: Node3D = dock_st.root
	var e: Dictionary = dock_st.e
	var anchor: Vector3 = e.ship
	var dxf: Transform3D = dock_st.dock_xf
	var base := root.global_transform * dxf * Transform3D(Basis(Vector3.UP, 1.0), Vector3.ZERO)
	var wp := root.global_transform * dxf * anchor
	var bob := sin(anim * 1.1) * 0.025
	var roll := sin(anim * 0.9) * 0.035
	var pitch := sin(anim * 0.7 + 1.0) * 0.02
	ship_node.global_transform = Transform3D(base.basis * Basis.from_euler(Vector3(pitch, 0, roll)), Vector3(wp.x, Terrain.WATER_Y + bob, wp.z))

func _pmesh_mats(key: String, maker: Callable) -> ArrayMesh:
	if pmesh_cache.has(key):
		return pmesh_cache[key]
	var k: MK = maker.call()
	var m := k.commit(mats)
	pmesh_cache[key] = m
	return m

# ================================================================== overlays
func _rect_frame_mesh(w: float, h: float, t: float) -> ArrayMesh:
	var k := MK.new(1)
	k.frame_rect(0, 0, w, h, t, 0.0, Color(1, 1, 1, 1))
	# corner ticks, slightly thicker
	return k.commit()

func _ring_mesh(r: float, t: float) -> ArrayMesh:
	var k := MK.new(1)
	k.ring(Vector3.ZERO, r - t, r, 28, Color(1, 1, 1, 1))
	return k.commit()

func _sync_ghost() -> void:
	var placing: String = game.placing if game != null else ""
	if placing == "":
		if ghost_node != null:
			ghost_node.visible = false
		return
	if ghost_node == null:
		ghost_node = Node3D.new()
		misc_root.add_child(ghost_node)
		ghost_mi = MeshInstance3D.new()
		ghost_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost_node.add_child(ghost_mi)
		ghost_foot = MeshInstance3D.new()
		ghost_foot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost_foot.material_override = m_fx.duplicate()
		ghost_node.add_child(ghost_foot)
	ghost_node.visible = true
	var d := _bdef(placing)
	var w := int(d.w)
	var h := int(d.h)
	var gp: Vector2i = game.ghost
	var ok: bool = game.can_place(placing, gp.x, gp.y)
	if ghost_key != placing:
		ghost_key = placing
		var e := _bmesh(placing, {"id": 0})
		ghost_mi.mesh = e.mesh
		var k := MK.new(1)
		k.quad(Vector3(0, 0, h), Vector3(w, 0, h), Vector3(w, 0, 0), Vector3(0, 0, 0), Color(1, 1, 1, 0.35))
		k.frame_rect(0, 0, w, h, 0.06, 0.005, Color(1, 1, 1, 1))
		# door marker
		k.ring(Vector3(int(w / 2) + 0.5, 0.005, h + 0.5), 0.18, 0.26, 16, Color(1, 1, 1, 0.9))
		ghost_foot.mesh = k.commit()
	if placing == "dock" and terr != null:
		var wd := _water_dir(gp.x, gp.y, w, h)
		ghost_mi.transform = Transform3D(Basis(Vector3.UP, _dir_yaw(wd)), Vector3(w * 0.5, 0, h * 0.5)) * Transform3D(Basis.IDENTITY, Vector3(-w * 0.5, 0, -h * 0.5))
	else:
		ghost_mi.transform = Transform3D.IDENTITY
	ghost_mi.material_override = m_ghost_ok if ok else m_ghost_bad
	(ghost_foot.material_override as ShaderMaterial).set_shader_parameter("col", Color(0.5, 1.0, 0.55, 0.9) if ok else Color(1.0, 0.4, 0.35, 0.9))
	ghost_node.position = Vector3(gp.x, _base_y(gp.x, gp.y, w, h) + 0.02, gp.y)

func _sync_hover() -> void:
	var hv = game.hover if game != null else null
	var hl = (hv as Dictionary).get("hl") if hv is Dictionary else null
	if not (hl is Dictionary):
		hover_mi.visible = false
		return
	hover_mi.visible = true
	var hd: Dictionary = hl
	if hd.has("rect"):
		var r: Rect2 = hd.rect
		var key := "r%.1f,%.1f,%.1f,%.1f" % [r.position.x, r.position.y, r.size.x, r.size.y]
		if key != hover_key:
			hover_key = key
			hover_mi.mesh = _rect_frame_mesh(r.size.x / T, r.size.y / T, 0.07)
		var c := (r.position + r.size * 0.5)
		hover_mi.position = Vector3(r.position.x / T, ground_height(c) + 0.06, r.position.y / T)
	elif hd.has("c"):
		var cc: Vector2 = hd.c
		var rr := float(hd.get("r", 16.0)) / T
		var key2 := "c%.2f" % rr
		if key2 != hover_key:
			hover_key = key2
			hover_mi.mesh = _ring_mesh(maxf(rr, 0.2), 0.06)
		hover_mi.position = Vector3(cc.x / T, ground_height(cc) + 0.05, cc.y / T)
	else:
		hover_mi.visible = false

func _sync_sel() -> void:
	var sel: Dictionary = game.sel if game != null and game.sel is Dictionary else {}
	if sel.is_empty():
		sel_mi.visible = false
		return
	var key := ""
	var pos := Vector3.ZERO
	var mesh_maker := Callable()
	if sel.has("v") and sel.v is Dictionary:
		var v: Dictionary = sel.v
		if String(v.get("state", "")) == "sleep":
			sel_mi.visible = false
			return
		var wp := Vector2(float(v.x), float(v.y))
		var r: Dictionary = vstate.get(int(v.id), {})
		pos = Vector3(wp.x / T, ground_height(wp) + 0.03, wp.y / T)
		if not r.is_empty():
			pos.y = (r.root as Node3D).position.y + 0.03
		key = "v"
		mesh_maker = func() -> ArrayMesh: return _ring_mesh(0.24, 0.05)
	elif sel.has("b") and sel.b is Dictionary:
		var b: Dictionary = sel.b
		var d := _bdef(String(b.type))
		key = "b%dx%d" % [int(d.w), int(d.h)]
		var st: Dictionary = bstate.get(int(b.id), {})
		var by := _base_y(int(b.x), int(b.y), int(d.w), int(d.h)) if st.is_empty() else (st.root as Node3D).position.y
		pos = Vector3(float(b.x) - 0.1, by + 0.04, float(b.y) - 0.1)
		var ww := float(d.w) + 0.2
		var hh := float(d.h) + 0.2
		mesh_maker = func() -> ArrayMesh: return _rect_frame_mesh(ww, hh, 0.08)
	elif sel.has("n") and sel.n is Dictionary:
		var n: Dictionary = sel.n
		var c := Vector2((float(n.x) + 0.5) * T, (float(n.y) + 0.5) * T)
		pos = Vector3(c.x / T, ground_height(c) + 0.04, c.y / T)
		key = "n"
		mesh_maker = func() -> ArrayMesh: return _ring_mesh(0.48, 0.06)
	elif sel.has("body") and sel.body is Dictionary:
		var bd: Dictionary = sel.body
		var c2 := Vector2(float(bd.x), float(bd.y))
		pos = Vector3(c2.x / T, ground_height(c2) + 0.04, c2.y / T)
		key = "body"
		mesh_maker = func() -> ArrayMesh: return _ring_mesh(0.34, 0.05)
	else:
		sel_mi.visible = false
		return
	if key != sel_key:
		sel_key = key
		sel_mi.mesh = mesh_maker.call()
	sel_mi.visible = true
	sel_mi.position = pos

func _sync_particles() -> void:
	var parts: Array = game.parts if game != null else []
	var mm := spark_mm.multimesh
	var rm := ripple_mm.multimesh
	var n := 0
	var nr := 0
	for p in parts:
		if not (p is Dictionary):
			continue
		var pd: Dictionary = p
		var pp: Vector2 = pd.get("p", Vector2.ZERO)
		if not pd.has("_o"):
			pd["_o"] = pp
		var o: Vector2 = pd["_o"]
		var life := float(pd.get("life", 0.0))
		var mx := maxf(0.001, float(pd.get("max", 1.0)))
		var k := clampf(life / mx, 0.0, 1.0)
		if bool(pd.get("ring", false)):
			if nr >= rm.instance_count:
				continue
			var s := lerpf(0.15, 0.7, 1.0 - k)
			rm.set_instance_transform(nr, Transform3D(Basis.IDENTITY.scaled(Vector3(s, 1, s)), Vector3(pp.x / T, maxf(ground_height(pp), Terrain.WATER_Y) + 0.02, pp.y / T)))
			rm.set_instance_color(nr, Color(1, 1, 1, k * 0.8))
			nr += 1
			continue
		if n >= mm.instance_count:
			continue
		var col: Color = pd.get("col", Color.WHITE)
		col.a *= k
		var sz := float(pd.get("s", 2.0)) / T * 1.6
		var hgt := (o.y - pp.y) / T + 0.35
		var gp := Vector2(pp.x, o.y)
		mm.set_instance_transform(n, Transform3D(Basis.IDENTITY.scaled(Vector3(sz, sz, sz)), Vector3(pp.x / T, ground_height(gp) + hgt, o.y / T)))
		mm.set_instance_color(n, col)
		n += 1
	mm.visible_instance_count = n
	rm.visible_instance_count = nr

# ================================================================== per frame
func sync(dt: float) -> void:
	if game == null or terr == null:
		return
	anim += dt
	if debug_perf:
		_perf(dt)
		return
	_update_cam()
	_update_look()
	_update_light()
	_sync_occupancy()
	_sync_nature(dt)
	_sync_buildings(dt)
	_sync_villagers(dt)
	_sync_deer(dt)
	_sync_bodies()
	_sync_ship()
	_sync_ghost()
	_sync_hover()
	_sync_sel()
	_sync_particles()

var debug_perf := false

func _perf(dt: float) -> void:
	var calls := [["cam", _update_cam], ["look", _update_look], ["light", _update_light], ["occ", _sync_occupancy],
		["nature", _sync_nature.bind(dt)], ["bld", _sync_buildings.bind(dt)], ["vill", _sync_villagers.bind(dt)], ["bodies", _sync_bodies],
		["ship", _sync_ship], ["ghost", _sync_ghost], ["hover", _sync_hover], ["sel", _sync_sel], ["parts", _sync_particles]]
	var out := ""
	for c in calls:
		var t0 := Time.get_ticks_usec()
		(c[1] as Callable).call()
		out += "%s=%d " % [c[0], Time.get_ticks_usec() - t0]
	print("perf us: ", out)


# ================================================================== deer
var dstate: Dictionary = {}
var deer_meshes: Dictionary = {}

func _deer_mesh(key: String) -> ArrayMesh:
	if not deer_meshes.has(key):
		var m := {"main": m_solid}
		match key:
			"body": deer_meshes[key] = Nature.deer_body(41).commit(m)
			"head": deer_meshes[key] = Nature.deer_head(41, false).commit(m)
			"head_buck": deer_meshes[key] = Nature.deer_head(41, true).commit(m)
	return deer_meshes[key]

func _sync_deer(dt: float) -> void:
	var S := _S()
	var seen := {}
	for dr in S.get("deer", []):
		var id := int(dr.id)
		seen[id] = true
		var st: Dictionary = dstate.get(id, {})
		if st.is_empty():
			var root := Node3D.new()
			misc_root.add_child(root)
			var body := MeshInstance3D.new()
			body.mesh = _deer_mesh("body")
			root.add_child(body)
			var head := MeshInstance3D.new()
			head.mesh = _deer_mesh("head_buck" if dr.get("buck", false) else "head")
			head.position = Vector3(0, 0.34, 0.17)
			root.add_child(head)
			st = {"root": root, "body": body, "head": head, "yaw": _h01(id * 1.7) * TAU, "ph": _h01(id * 3.3) * 10.0,
				"lx": float(dr.x), "ly": float(dr.y), "graze": 0.0, "fade": 0.0}
			dstate[id] = st
			root.scale = Vector3(0.01, 0.01, 0.01)
		var root2: Node3D = st.root
		var tx := float(dr.x) / T
		var tz := float(dr.y) / T
		var mv := Vector2(float(dr.x) - float(st.lx), float(dr.y) - float(st.ly))
		st.lx = float(dr.x)
		st.ly = float(dr.y)
		var spd := mv.length() / maxf(dt, 0.001)
		if mv.length() > 0.01:
			st.yaw = lerp_angle(float(st.yaw), atan2(mv.x, mv.y), clampf(dt * 8.0, 0.0, 1.0))
		var moving := spd > 2.0
		st.ph = float(st.ph) + dt * (2.0 + spd * 0.35)
		var bob := absf(sin(float(st.ph) * 2.0)) * (0.03 if spd > 30.0 else 0.012) if moving else 0.0
		var grazing := not moving and fmod(float(st.ph) * 0.15, 1.0) < 0.6
		st.graze = lerpf(float(st.graze), 1.0 if grazing else 0.0, clampf(dt * 3.0, 0.0, 1.0))
		st.fade = minf(1.0, float(st.fade) + dt * 2.0)
		root2.position = Vector3(tx, _gh(tx, tz) + bob, tz)
		root2.rotation = Vector3(0, float(st.yaw), 0)
		var sc := float(st.fade)
		root2.scale = Vector3(sc, sc, sc) * 1.05
		var hd: Node3D = st.head
		hd.rotation = Vector3(lerpf(-0.15, 1.25, float(st.graze)) + sin(float(st.ph) * 0.7) * 0.05, sin(float(st.ph) * 0.37) * 0.25 * (1.0 - float(st.graze)), 0)
		if spd > 30.0:
			hd.rotation.x = -0.35
	for id in dstate.keys():
		if not seen.has(id):
			(dstate[id].root as Node).queue_free()
			dstate.erase(id)
