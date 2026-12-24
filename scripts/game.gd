extends Node2D
## Thornholt — main game: world state, simulation, input and world drawing.

const Defs = preload("res://scripts/defs.gd")
const Painter = preload("res://scripts/painter.gd")
const UIScript = preload("res://scripts/ui.gd")
const LayerScript = preload("res://scripts/layer.gd")
const World3DScript = preload("res://scripts/world3d.gd")
const MonetScript = preload("res://scripts/monetize.gd")
const T := Defs.T
const W := Defs.W
const H := Defs.H
const DAY := Defs.DAY

var S: Dictionary = {}
var NODES: Dictionary = {}
var BLDS: Dictionary = {}
var node_at := PackedInt32Array()
var bld_at := PackedInt32Array()
var reach := PackedByteArray()
var astar := AStarGrid2D.new()

var parts: Array = []
var floats: Array = []
var clouds: Array = []
var placing := ""
var ghost := Vector2i.ZERO
var held = null
var hover = null
var sel: Dictionary = {}
var modal := false
var anim := 0.0
var font: Font
var world3d
var shop
var pause_at := 0.0
var fling := Vector2.ZERO
var follow_v = null
var popup_queue: Array = []
var overlay: Node2D
var ui
var L: Dictionary = {}
var glow_tex: GradientTexture2D
var terrain_tex: Texture2D

var touches: Dictionary = {}
var drag: Dictionary = {}
var pointer_world := Vector2.ZERO
var pointer_screen := Vector2.ZERO
var q_timer := 0.0
var save_timer := 0.0
var autotest := false
var errors_seen := 0

# =========================================================== setup
func _ready() -> void:
	randomize()
	font = load("res://assets/Alegreya.ttf")
	if font == null:
		font = ThemeDB.fallback_font
	world3d = World3DScript.new()
	add_child(world3d)
	overlay = LayerScript.new()
	overlay.name = "overlay"
	overlay.fn = _draw_overlay
	add_child(overlay)
	shop = MonetScript.new()
	shop.game = self
	add_child(shop)
	ui = UIScript.new()
	ui.game = self
	add_child(ui)
	world3d.setup(self)
	autotest = "--autotest" in OS.get_cmdline_user_args() or "--shots" in OS.get_cmdline_user_args()
	if "--zoomtest" in OS.get_cmdline_user_args():
		_run_zoomtest.call_deferred()
	if "--woodbudget" in OS.get_cmdline_user_args():
		_run_woodbudget.call_deferred()
	if "--foodtest" in OS.get_cmdline_user_args():
		autotest = true
		_run_foodtest.call_deferred()
		return
	if "--dump" in OS.get_cmdline_user_args():
		_run_dump.call_deferred()
		return
	if "--shots" in OS.get_cmdline_user_args():
		_run_shots.call_deferred()
		return
	if "--foodshots" in OS.get_cmdline_user_args():
		autotest = true
		_run_foodshots.call_deferred()
		return
	if autotest:
		_run_autotest()
		return
	var saved := _load_file()
	if not saved.is_empty() and deserialize(saved):
		fit_zoom()
		ui.show_title(true)
	else:
		new_game()
		fit_zoom()
		ui.show_title(false)
	modal = true

func fit_zoom() -> void:
	world3d.zoom = 1.7
	world3d.clamp_focus()

# =========================================================== world gen
func _nv(n: FastNoiseLite, x: float, y: float) -> float:
	return (n.get_noise_2d(x, y) + 1.0) * 0.5

func gen_world(seed_: int, level: int = 0) -> Dictionary:
	var biome := level % 4
	var lush := maxf(0.35, 1.0 - 0.17 * level)        # trees/bushes get scarcer each land
	var stone_k := maxf(0.45, 1.0 - 0.12 * level)
	if biome == 2:
		lush *= 0.7
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var n1 := FastNoiseLite.new()
	n1.seed = seed_ + 11
	n1.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n1.frequency = 0.05
	n1.fractal_octaves = 3
	var n2 := FastNoiseLite.new()
	n2.seed = seed_ + 22
	n2.frequency = 0.08
	n2.fractal_octaves = 2
	var n3 := FastNoiseLite.new()
	n3.seed = seed_ + 33
	n3.frequency = 0.09
	n3.fractal_octaves = 2
	var tiles := PackedByteArray()
	tiles.resize(W * H)
	var cx := 28
	var cy := 20
	var lx := cx + 10
	var ly := cy + 7
	var rphase := rng.randf() * 6.0
	for y in H:
		for x in W:
			var w := false
			var dl := Vector2((x - lx) / 1.35, y - ly).length()
			if dl < 4.3 + (_nv(n1, x * 3.0, y * 3.0) - 0.5) * 3.0:
				w = true
			if y < ly:
				var rx := lx - 1 + sin(y * 0.3 + rphase) * 2.4
				if absf(x - rx) < 1.15:
					w = true
			var e := _nv(n1, x + 300.0, y + 700.0)
			var dc := Vector2(x - cx, y - cy).length()
			if e < 0.3 and dc > 10.0:
				w = true
			if (x == 0 or y == 0 or x == W - 1 or y == H - 1) and e < 0.42:
				w = true
			if dc < 6.0:
				w = false
			tiles[y * W + x] = 1 if w else 0
	# bridges across the river
	for by in [6, 14]:
		var rx := lx - 1 + sin(by * 0.3 + rphase) * 2.4
		for x in range(int(floor(rx - 3)), int(ceil(rx + 3)) + 1):
			if _inb(x, by) and tiles[by * W + x] == 1 and absf(x - rx) < 2.2:
				tiles[by * W + x] = 4
	# hills
	for y in H:
		for x in W:
			var i := y * W + x
			if tiles[i] != 0:
				continue
			var d := Vector2(x - cx, y - cy).length()
			var g := _nv(n2, x, y)
			if (g > (0.6 if biome == 2 else 0.68) and d > 7.0) or Vector2(x - (cx - 10), y - (cy - 7)).length() < 3.6 + (_nv(n2, x * 4.0, y * 4.0) - 0.5) * 2.0:
				tiles[i] = 3
	# sand next to water
	for y in H:
		for x in W:
			var i := y * W + x
			if tiles[i] != 0 and tiles[i] != 3:
				continue
			var near := false
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if _inb(x + dx, y + dy) and tiles[(y + dy) * W + x + dx] == 1:
						near = true
			if near:
				tiles[i] = 2
	var nodes: Array = []
	var occ := {}
	var nid := 1
	var ctx := {"nodes": nodes, "occ": occ, "nid": nid, "tiles": tiles, "rng": rng, "cx": cx, "cy": cy, "stone_k": stone_k}
	for y in H:
		for x in W:
			var t := tiles[y * W + x]
			var d := Vector2(x - cx, y - cy).length()
			if t == 3 and rng.randf() < 0.3 * (0.6 + 0.4 * stone_k):
				_gen_add(ctx, "rock", x, y)
			elif t == 0 and d > 5.0:
				if _nv(n3, x, y) > 0.6 and rng.randf() < 0.75 * lush:
					_gen_add(ctx, "tree", x, y)
				elif rng.randf() < 0.025 * lush:
					_gen_add(ctx, "tree", x, y)
				elif rng.randf() < 0.014 * lush:
					_gen_add(ctx, "bush", x, y)
	# Forests no longer regrow, so make sure every land holds enough timber to win.
	# Any top-up trees go far from the manor, so players have to venture out for them.
	var want_trees := int((780 + 45 * level) / 6)
	var have_trees := 0
	for nd in nodes:
		if nd.type == "tree":
			have_trees += 1
	var tries := 0
	while have_trees < want_trees and tries < 20000:
		tries += 1
		var tx := rng.randi_range(1, W - 2)
		var ty := rng.randi_range(1, H - 2)
		if tiles[ty * W + tx] != 0 or occ.has(ty * W + tx) or Vector2(tx - cx, ty - cy).length() < 14.0:
			continue
		var before := nodes.size()
		_gen_add(ctx, "tree", tx, ty)
		if nodes.size() > before:
			have_trees += 1
	for y in range(-5, 6):
		for x in range(-5, 6):
			var d := Vector2(x, y).length()
			if d < 4.3 and rng.randf() < 0.8 * lush:
				_gen_add(ctx, "tree", cx - 11 + x, cy + 5 + y)
			if d < 3.2 and rng.randf() < 0.7 * lush:
				_gen_add(ctx, "tree", cx + 2 + x, cy + 12 + y)
	for p in [Vector2i(-9, -6), Vector2i(-8, -8), Vector2i(-10, -5), Vector2i(-11, -8), Vector2i(-7, -6), Vector2i(-9, -9), Vector2i(-6, -8)]:
		_gen_add(ctx, "rock", cx + p.x, cy + p.y)
	var bush_spots := [Vector2i(5, -5), Vector2i(6, -4), Vector2i(4, -6), Vector2i(7, -6), Vector2i(5, -7), Vector2i(8, -4)]
	for i in maxi(2, 6 - level):
		_gen_add(ctx, "bush", cx + bush_spots[i].x, cy + bush_spots[i].y)
	return {"tiles": tiles, "nodes": nodes, "nid": ctx.nid, "cx": cx, "cy": cy}

func _gen_add(ctx: Dictionary, type: String, x: int, y: int) -> void:
	if not _inb(x, y):
		return
	var k := y * W + x
	if ctx.occ.has(k):
		return
	var cx: int = ctx.cx
	var cy: int = ctx.cy
	if (absf(x - cx) <= 2.5 and y >= cy - 2 and y <= cy + 3) or Vector2(x - cx, y - (cy + 2)).length() < 3.2:
		return
	var t: int = ctx.tiles[k]
	if t == 1 or t == 4:
		return
	if type == "bush" and t == 3:
		return
	ctx.occ[k] = true
	var n := {"id": ctx.nid, "type": type, "x": x, "y": y, "v": ctx.rng.randf()}
	ctx.nid += 1
	match type:
		"tree":
			n.merge({"stage": 2, "amt": 3, "regrow": 0.0})
		"rock":
			n.merge({"amt": maxi(6, int((16 + ctx.rng.randi_range(0, 13)) * float(ctx.get("stone_k", 1.0))))})
		"bush":
			n.merge({"amt": 6, "max": 6, "acc": 0.0})
	ctx.nodes.append(n)

# =========================================================== state
func new_game(level: int = 0, chronicle: Array = [], settlers: Array = []) -> void:
	var seed_ := randi()
	var g := gen_world(seed_, level)
	Painter.biome = level % 4
	S = {"v": 2, "seed": seed_, "land": level, "land_name": Defs.LANDS[level % Defs.LANDS.size()] + ("" if level < Defs.LANDS.size() else " %d" % (level / Defs.LANDS.size() + 1)),
		"chronicle": chronicle, "bodies": [], "field_graves": [], "deaths": 0, "tiles": g.tiles, "nodes": g.nodes, "nid": g.nid, "buildings": [], "villagers": [],
		"res": {"wood": 10 + 4 * mini(level, 2), "stone": 4 * mini(level, 2), "plank": 0, "brick": 0, "food": maxi(12, 24 - 3 * level), "wheat": 0, "flour": 0, "meat": 0, "gold": 10},
		"requests": [], "next_request": DAY * 1.2, "trader": {"present": false, "dock": 0, "t": 0.0, "next": 0.0, "prices": {}},
		"births": 0, "trades": 0, "last_season": 0,
		"st": {"wood": 0, "stone": 0, "food": 0, "plank": 0, "brick": 0, "harvest": 0, "fish": 0, "gold": 0, "wheat": 0, "flour": 0, "meat": 0, "bread": 0, "jerky": 0, "deer": 0},
		"deer": [], "next_deer": DAY * 0.6,
		"clock": DAY * 0.05, "morale": 60.0, "hungry": 0, "quest": 0, "next_event": DAY * 0.85, "next_arrive": 30.0,
		"next_spread": 20.0, "fest_until": 0.0, "shelter_until": 0.0, "fence": 0, "speed": 1, "won": false,
		"seen_ev": [], "day": 1}
	var hall := {"id": S.nid, "type": "hall", "x": g.cx - 1, "y": g.cy - 1, "done": true, "prog": 1.0, "have": {}, "pending": {}}
	S.nid += 1
	S.buildings.append(hall)
	_spawn_herd(level)
	if level > 0:
		S.quest = 4
	var n_settlers := 4 if level == 0 else 5
	for i in n_settlers:
		var v := spawn_villager(hall.x * T + T * 1.5 + randf_range(-30, 30), (hall.y + 3) * T + T * 0.7 + randf_range(0, 20))
		v.sex = "m" if i % 2 == 0 else "f"
		v.age = float(randi_range(19, 34))
		if i < settlers.size():
			var o: Dictionary = settlers[i]
			for k in ["name", "skin", "hair", "hs", "sex", "age"]:
				if o.has(k):
					v[k] = o[k]
	_rebake_art()
	after_load()
	world3d.focus = Vector2((g.cx + 0.5) * T, (g.cy + 1.5) * T)
	world3d.clamp_focus()
	ui.set_speed_pressed(1)

func _rebake_art() -> void:
	pass

func next_land() -> void:
	var entry := {"name": S.land_name, "days": int(S.day), "pop": S.villagers.size(), "deaths": int(S.get("deaths", 0))}
	var chron: Array = S.chronicle.duplicate(true)
	chron.append(entry)
	var settlers: Array = []
	for v in S.villagers.slice(0, 5):
		if is_child(v):
			continue
		settlers.append({"name": v.name, "skin": v.skin, "hair": v.hair, "hs": v.hs, "sex": v.get("sex", "m"), "age": float(v.get("age", 25.0))})
	var lvl := int(S.land) + 1
	new_game(lvl, chron, settlers)
	fit_zoom()
	shop.maybe_interstitial("new_land")
	modal = true
	ui.show_new_land(S.land_name, lvl, Defs.BIOME_NAMES[lvl % 4])
	save_game()

func spawn_villager(x: float, y: float) -> Dictionary:
	var used := {}
	for v in S.villagers:
		used[v.name] = true
	var pool := Defs.NAMES.filter(func(n): return not used.has(n))
	var nm: String = pool.pick_random() if pool.size() > 0 else "%s %d" % [Defs.NAMES.pick_random(), S.villagers.size() + 1]
	var v := {"id": S.nid, "name": nm, "x": x, "y": y, "job": {"t": "none"}, "carry": null,
		"skin": Defs.SKIN.pick_random(), "hair": Defs.HAIR.pick_random(), "hs": randi_range(0, 2),
		"ox": randf_range(-6, 6), "oy": randf_range(-4, 6), "sick": 0.0, "state": "think", "task": "",
		"path": [], "t": 0.0, "face": 1.0, "bubble": null, "work": "", "walk": 0.0, "home": 0, "goal": Vector2i.ZERO, "take_type": "",
		"sex": "m" if randf() < 0.5 else "f", "age": float(randi_range(17, 36)), "partner": 0, "inspired": 0.0}
	S.nid += 1
	S.villagers.append(v)
	return v

func after_load() -> void:
	for k in Defs.RES:
		if not S.res.has(k):
			S.res[k] = 0
	for k in ["wheat", "flour", "meat", "bread", "jerky", "deer"]:
		if not S.st.has(k):
			S.st[k] = 0
	if not S.has("deer"):
		S.deer = []
		S.next_deer = S.clock + DAY * 0.5
	for dr in S.deer:
		_int_keys(dr, ["id"])
	NODES.clear()
	for n in S.nodes:
		NODES[n.id] = n
	BLDS.clear()
	for b in S.buildings:
		BLDS[b.id] = b
		b.pending = {}
		if not b.has("have"):
			b.have = {}
	for v in S.villagers:
		v.state = "think"
		v.path = []
		v.task = ""
		v.bubble = null
		v.work = ""
		v.t = 0.0
		var cr = v.carry
		if cr != null and int(cr.get("site", 0)) != 0:
			var b = BLDS.get(int(cr.site))
			if b != null and not b.done:
				b.pending[cr.type] = int(b.pending.get(cr.type, 0)) + int(cr.n)
			else:
				cr.site = 0
	astar.region = Rect2i(0, 0, W, H)
	astar.cell_size = Vector2.ONE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	rebuild_grids()
	compute_reach()
	clouds.clear()
	for i in 5:
		clouds.append({"x": randf() * W * T, "y": randf() * H * T, "s": randf_range(0.7, 1.4), "v": randf_range(6, 12)})
	sel = {}
	held = null
	placing = ""
	parts.clear()
	floats.clear()
	if world3d != null and world3d.has_method("rebuild"):
		world3d.rebuild()
	ui.update_hud(true)
	ui.render_quest(true)
	ui.build_tray()
	ui.close_info()

func rebuild_grids() -> void:
	node_at = PackedInt32Array()
	node_at.resize(W * H)
	bld_at = PackedInt32Array()
	bld_at.resize(W * H)
	for n in S.nodes:
		node_at[int(n.y) * W + int(n.x)] = n.id
	for b in S.buildings:
		var d: Dictionary = Defs.B[b.type]
		for y in d.h:
			for x in d.w:
				if _inb(b.x + x, b.y + y):
					bld_at[(b.y + y) * W + b.x + x] = b.id
	for y in H:
		for x in W:
			astar.set_point_solid(Vector2i(x, y), not walkable(x, y))

func compute_reach() -> void:
	var hall: Dictionary = S.buildings[0]
	var d := door(hall)
	reach = PackedByteArray()
	reach.resize(W * H)
	var q: Array = [d]
	reach[d.y * W + d.x] = 1
	while q.size() > 0:
		var p: Vector2i = q.pop_back()
		for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = p + dd
			if _inb(n.x, n.y) and reach[n.y * W + n.x] == 0 and S.tiles[n.y * W + n.x] != 1:
				reach[n.y * W + n.x] = 1
				q.append(n)

func _inb(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < W and y < H

func tile(x: int, y: int) -> int:
	return S.tiles[y * W + x] if _inb(x, y) else 1

func walkable(x: int, y: int) -> bool:
	if not _inb(x, y):
		return false
	if S.tiles[y * W + x] == 1:
		return false
	var bid := bld_at[y * W + x]
	if bid != 0:
		var b = BLDS.get(bid)
		if b != null and b.done and not Defs.B[b.type].get("walk", false):
			return false
	return true

func reachable(x: int, y: int) -> bool:
	return _inb(x, y) and reach[y * W + x] == 1

func door(b: Dictionary) -> Vector2i:
	var d: Dictionary = Defs.B[b.type]
	return Vector2i(int(b.x) + int(d.w) / 2, int(b.y) + int(d.h))

func remove_node(n: Dictionary) -> void:
	S.nodes.erase(n)
	NODES.erase(n.id)
	var i := int(n.y) * W + int(n.x)
	if node_at[i] == n.id:
		node_at[i] = 0

func add_node(type: String, x: int, y: int, extra: Dictionary) -> Dictionary:
	var n := {"id": S.nid, "type": type, "x": x, "y": y, "v": randf()}
	n.merge(extra)
	S.nid += 1
	S.nodes.append(n)
	NODES[n.id] = n
	node_at[y * W + x] = n.id
	return n

# =========================================================== paths
func v_tile(v: Dictionary) -> Vector2i:
	return Vector2i(clampi(int(floor(v.x / T)), 0, W - 1), clampi(int(floor(v.y / T)), 0, H - 1))

func find_path(s: Vector2i, g: Vector2i):
	if not _inb(g.x, g.y) or not _inb(s.x, s.y):
		return null
	if s == g:
		return []
	if not walkable(g.x, g.y):
		return null
	var start_solid := astar.is_point_solid(s)
	if start_solid:
		astar.set_point_solid(s, false)
	var p := astar.get_id_path(s, g)
	if start_solid:
		astar.set_point_solid(s, true)
	if p.is_empty():
		return null
	var out: Array = []
	for i in range(1, p.size()):
		out.append(p[i])
	return out

func walk_to(v: Dictionary, tx: int, ty: int, task: String) -> bool:
	var p = find_path(v_tile(v), Vector2i(tx, ty))
	if p == null:
		return false
	v.path = p
	v.goal = Vector2i(tx, ty)
	v.task = task
	v.state = "walk"
	return true

func nearest_walkable(tx: int, ty: int, max_r: int = 8):
	for r in max_r + 1:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var x := tx + dx
				var y := ty + dy
				if walkable(x, y) and reachable(x, y):
					return Vector2i(x, y)
	return null

func stand_near(x: int, y: int, v: Dictionary):
	var best = null
	var bd := 1e9
	for dd in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var nx: int = x + dd.x
		var ny: int = y + dd.y
		if not walkable(nx, ny):
			continue
		var d := Vector2(nx * T - v.x, ny * T - v.y).length()
		if d < bd:
			bd = d
			best = Vector2i(nx, ny)
	return best

# =========================================================== jobs
func season() -> float:
	return fposmod(S.clock / (DAY * Defs.SEASON_DAYS), 4.0)

func season_idx() -> int:
	return int(season()) % 4

func is_winter() -> bool:
	return season_idx() == 3

func crop_rate() -> float:
	return [1.0, 1.3, 0.8, 0.0][season_idx()]

func berry_rate() -> float:
	return [1.0, 1.3, 0.9, 0.0][season_idx()]

func tree_rate() -> float:
	return [1.2, 1.0, 0.7, 0.0][season_idx()]

func is_child(v: Dictionary) -> bool:
	return float(v.get("age", 25.0)) < 8.0

func is_elder(v: Dictionary) -> bool:
	return float(v.get("age", 25.0)) >= 55.0

func v_mult(v: Dictionary) -> float:
	var k := 1.0
	if is_elder(v):
		k *= 0.8
	if float(v.get("inspired", 0.0)) > S.clock:
		k *= 1.3
	return k

func regrow_mult() -> float:
	return 1.0 + 0.22 * int(S.get("land", 0))

func guards() -> int:
	var n := 0
	for v in S.villagers:
		if v.job.t == "guard":
			var b = BLDS.get(int(v.job.get("b", 0)))
			if b != null and b.done:
				n += 1
	return n

func phase() -> float:
	return fposmod(S.clock, DAY) / DAY

func is_rest(v: Dictionary) -> bool:
	return phase() >= 0.82 or S.clock < S.shelter_until or float(v.get("sick", 0.0)) > S.clock

func mult() -> float:
	return (0.72 + S.morale / 200.0) * (1.25 if S.clock < S.fest_until else 1.0)

func stores() -> Array:
	return S.buildings.filter(func(b): return b.done and Defs.B[b.type].get("store", false))

func homes() -> Array:
	return S.buildings.filter(func(b): return b.done and Defs.B[b.type].has("cap"))

func nearest_of(list: Array, v: Dictionary):
	var best = null
	var bd := 1e18
	for b in list:
		var d := door(b)
		var dd := Vector2(d.x * T - v.x, d.y * T - v.y).length()
		if dd < bd:
			bd = dd
			best = b
	return best

func say(v: Dictionary, s: String, t: float = 2.5) -> void:
	v.bubble = {"text": s, "t": t}

func wait(v: Dictionary, t: float) -> void:
	v.state = "wait"
	v.t = t

func set_work(v: Dictionary, kind: String, dur: float) -> void:
	v.state = "work"
	v.work = kind
	v.t = dur
	v.t0 = dur

func workers_at(b: Dictionary, except = null) -> int:
	var n := 0
	for v in S.villagers:
		if v != except and int(v.job.get("b", 0)) == b.id and (v.job.t == "craft" or v.job.t == "farm" or v.job.t == "guard"):
			n += 1
	return n

func release_job(v: Dictionary) -> void:
	if v.carry != null and v.carry.type == "body":
		drop_body(v)
		return
	var cr = v.carry
	if cr != null and int(cr.get("site", 0)) != 0:
		var b = BLDS.get(int(cr.site))
		if b != null:
			b.pending[cr.type] = maxi(0, int(b.pending.get(cr.type, 0)) - int(cr.n))
		cr.site = 0

func assign(v: Dictionary, job: Dictionary) -> void:
	var same_body: bool = job.has("body") and v.job.get("t") == "bury" and int(v.job.get("body", -1)) == int(job.body)
	if same_body or (job.has("b") and v.job.get("t") == job.get("t") and int(v.job.get("b", -1)) == int(job.b)):
		v.state = "think"
		v.path = []
		v.task = ""
		v.work = ""
		return
	release_job(v)
	v.job = job
	v.state = "think"
	v.path = []
	v.task = ""
	v.work = ""

func set_idle(v: Dictionary) -> void:
	v.job = {"t": "none"}

func think(v: Dictionary) -> void:
	if is_rest(v):
		go_home(v)
		return
	var j: Dictionary = v.job
	var cr = v.carry
	if cr != null and cr.type == "body":
		bury_think(v)
		return
	if cr != null and int(cr.n) > 0:
		if int(cr.get("site", 0)) != 0:
			var b = BLDS.get(int(cr.site))
			if b != null and not b.done:
				var d := door(b)
				if walk_to(v, d.x, d.y, "deliver"):
					return
			release_job(v)
		deposit(v)
		return
	v.carry = null
	if is_child(v):
		v.job = {"t": "child"}
		idle_think(v)
		return
	match j.t:
		"wood", "stone", "berry":
			gather_think(v)
		"fish":
			if not walk_to(v, j.sx, j.sy, "fish"):
				say(v, "Can't reach!")
				set_idle(v)
				wait(v, 2)
		"farm":
			farm_think(v)
		"hunt":
			hunt_think(v)
		"build":
			build_think(v)
		"bury":
			var bd = body_by_id(int(j.get("body", 0)))
			if bd == null:
				set_idle(v)
				wait(v, 1)
				return
			var bt := Vector2i(clampi(int(bd.x / T), 0, W - 1), clampi(int(bd.y / T), 0, H - 1))
			var s = bt if walkable(bt.x, bt.y) else stand_near(bt.x, bt.y, v)
			if s == null or not walk_to(v, s.x, s.y, "lift"):
				say(v, "Can't reach!")
				set_idle(v)
				wait(v, 2)
		"guard":
			var b = BLDS.get(int(j.get("b", 0)))
			if b == null or not b.done:
				set_idle(v)
				wait(v, 1)
				return
			var d := door(b)
			for i in 5:
				var x := d.x + randi_range(-2, 2)
				var y := d.y + randi_range(-1, 2)
				if walkable(x, y) and reachable(x, y) and walk_to(v, x, y, "patrol"):
					return
			wait(v, 3)
		"craft":
			var b = BLDS.get(int(j.b))
			if b == null or not b.done:
				set_idle(v)
				wait(v, 1)
				return
			var d := door(b)
			if v_tile(v) == d:
				craft_act(v)
			elif not walk_to(v, d.x, d.y, "craft"):
				say(v, "Can't reach!")
				set_idle(v)
				wait(v, 2)
		_:
			idle_think(v)

func bury_think(v: Dictionary) -> void:
	var gy = nearest_of(S.buildings.filter(func(b): return b.done and b.type == "graveyard"), v)
	if gy != null:
		var d := door(gy)
		if walk_to(v, d.x, d.y, "inter"):
			return
	# no graveyard (or can't reach it): bury on the spot
	set_work(v, "dig", 5.0)

func idle_think(v: Dictionary) -> void:
	var t := v_tile(v)
	for i in 6:
		var x := t.x + randi_range(-3, 3)
		var y := t.y + randi_range(-3, 3)
		if walkable(x, y) and reachable(x, y) and walk_to(v, x, y, "wander"):
			return
	wait(v, randf_range(1, 3))

const NODEOF := {"wood": "tree", "stone": "rock", "berry": "bush"}

func node_ok(n) -> bool:
	if n == null:
		return false
	if n.type == "tree":
		return int(n.stage) == 2 and int(n.amt) > 0
	return int(n.amt) > 0

func gather_think(v: Dictionary) -> void:
	var j: Dictionary = v.job
	var n = NODES.get(int(j.get("node", 0)))
	var cands: Array = []
	if node_ok(n):
		cands.append(n)
	var want: String = NODEOF[j.t]
	var others: Array = []
	for radius in [9.0, 22.0]:
		for m in S.nodes:
			if m != n and m.type == want and node_ok(m) and Vector2(m.x - j.ax, m.y - j.ay).length() <= radius:
				others.append(m)
		if not others.is_empty() or not cands.is_empty():
			break
	others.sort_custom(func(a, b): return Vector2(a.x * T - v.x, a.y * T - v.y).length_squared() < Vector2(b.x * T - v.x, b.y * T - v.y).length_squared())
	cands.append_array(others.slice(0, 4))
	for cnd in cands:
		var s = stand_near(cnd.x, cnd.y, v)
		if s == null:
			continue
		if walk_to(v, s.x, s.y, "gather"):
			j.node = cnd.id
			return
	var msg := {"wood": "No trees ready...", "stone": "No rocks left here", "berry": "No berries yet..."}
	say(v, msg[j.t], 3)
	wait(v, 4)

func deposit(v: Dictionary) -> void:
	if v.carry != null and v.carry.type == "body":
		bury_think(v)
		return
	var st := stores()
	var s = nearest_of(st, v)
	if s == null:
		wait(v, 2)
		return
	var d := door(s)
	if walk_to(v, d.x, d.y, "deposit"):
		return
	for o in st:
		if o == s:
			continue
		var dd := door(o)
		if walk_to(v, dd.x, dd.y, "deposit"):
			return
	say(v, "Can't get home!")
	var lost = v.carry
	if lost != null:
		S.res[lost.type] += int(lost.n)
	v.carry = null
	set_idle(v)
	wait(v, 2)

func go_home(v: Dictionary) -> void:
	if v.carry != null and v.carry.type == "body":
		drop_body(v)
	var h = nearest_of(homes(), v)
	if h != null:
		var d := door(h)
		if walk_to(v, d.x, d.y, "home"):
			v.home = h.id
			return
	v.state = "sleep"
	v.home = h.id if h != null else 0

func farm_think(v: Dictionary) -> void:
	var b = BLDS.get(int(v.job.b))
	if b == null or not b.done:
		set_idle(v)
		wait(v, 1)
		return
	var x: int = b.x + randi_range(0, 2)
	var y: int = b.y + randi_range(0, 2)
	if not walk_to(v, x, y, "farm"):
		var dd := door(b)
		if not walk_to(v, dd.x, dd.y, "farm"):
			say(v, "Can't reach!")
			set_idle(v)
			wait(v, 2)

func cost_of(t: String) -> Dictionary:
	var c: Dictionary = Defs.B[t].cost.duplicate()
	if t == "castle":
		var L := int(S.get("land", 0))
		c.plank = int(c.plank) + 5 * L
		c.brick = int(c.brick) + 5 * L
		c.stone = int(c.stone) + 5 * L
		c.gold = int(c.get("gold", 20)) + 15 * L
	return c

func bcost(b: Dictionary) -> Dictionary:
	if b.has("cost"):
		return b.cost
	return Defs.B[b.type].cost

func need_left(b: Dictionary, k: String) -> int:
	var need := int(bcost(b).get(k, 0))
	return need - int(b.have.get(k, 0)) - int(b.pending.get(k, 0))

func build_think(v: Dictionary) -> void:
	var b = BLDS.get(int(v.job.b))
	if b == null or b.done:
		set_idle(v)
		wait(v, 0.5)
		return
	var cost: Dictionary = bcost(b)
	var missing := ""
	for k in cost:
		if need_left(b, k) <= 0:
			continue
		if S.res[k] > 0:
			var st = nearest_of(stores(), v)
			if st != null:
				var d := door(st)
				if walk_to(v, d.x, d.y, "take"):
					v.take_type = k
					return
		if missing == "":
			missing = k
	var all_in := true
	for k in cost:
		if int(b.have.get(k, 0)) < int(cost[k]):
			all_in = false
	if all_in:
		var d := door(b)
		if walk_to(v, d.x, d.y, "construct"):
			return
		say(v, "Can't reach!")
		set_idle(v)
		wait(v, 2)
		return
	if missing != "":
		say(v, "Need %s!" % Defs.RESNAME[missing], 3)
		wait(v, 3)
		return
	say(v, "Waiting...", 2)
	wait(v, 2)

func craft_act(v: Dictionary) -> void:
	var b = BLDS.get(int(v.job.get("b", 0)))
	if b == null or not b.done:
		set_idle(v)
		wait(v, 1)
		return
	var inp: String = Defs.B[b.type].craft[0]
	if S.res[inp] >= craft_in(b.type):
		set_work(v, "craft", 5)
	else:
		say(v, "Need %s!" % Defs.RESNAME[inp], 2.5)
		wait(v, 2.5)

func craft_in(t: String) -> int:
	var c: Array = Defs.B[t].craft
	return int(c[2]) if c.size() > 2 else 2

func craft_out(t: String) -> int:
	var c: Array = Defs.B[t].craft
	return int(c[3]) if c.size() > 3 else 1

func arrive(v: Dictionary) -> void:
	var task: String = v.task
	v.task = ""
	v.path = []
	var j: Dictionary = v.job
	match task:
		"wander":
			wait(v, randf_range(2, 5))
		"stalk":
			hunt_think(v)
		"gather":
			var n = NODES.get(int(j.get("node", 0)))
			if not node_ok(n):
				think(v)
				return
			v.face = -1.0 if n.x * T + T * 0.5 < v.x else 1.0
			match j.t:
				"wood": set_work(v, "chop", 2.6)
				"stone": set_work(v, "mine", 3.0)
				_: set_work(v, "pick", 2.0)
		"deposit":
			var cr = v.carry
			if cr != null and cr.type == "body":
				think(v)
				return
			if cr != null:
				S.res[cr.type] += int(cr.n)
				if cr.get("fresh", false):
					S.st[cr.type] = int(S.st.get(cr.type, 0)) + int(cr.n)
					shop.count(cr.type, int(cr.n))
				float_text(Vector2(v.x, v.y - 30), "+%d %s" % [int(cr.n), Defs.RESNAME[cr.type]], Color("fff6c8"))
				v.carry = null
				ui.update_hud()
			think(v)
		"fish":
			v.face = 1.0 if j.wx * T > v.x else -1.0
			set_work(v, "fish", 6.0 * (1.7 if is_winter() else 1.0))
		"farm":
			var b = BLDS.get(int(j.get("b", 0)))
			if b == null:
				think(v)
				return
			var crop := int(b.get("crop", 0))
			if crop == 0:
				if is_winter():
					say(v, "The ground is frozen.", 3)
					wait(v, 5)
					return
				set_work(v, "plant", 4.0)
			elif crop == 2:
				set_work(v, "harvest", 4.0)
			else:
				set_work(v, "tend", randf_range(2.5, 4.0))
		"take":
			var b = BLDS.get(int(j.get("b", 0)))
			var k: String = v.take_type
			if b == null or b.done or k == "":
				think(v)
				return
			var n := mini(3, mini(int(S.res[k]), need_left(b, k)))
			if n <= 0:
				think(v)
				return
			S.res[k] -= n
			b.pending[k] = int(b.pending.get(k, 0)) + n
			v.carry = {"type": k, "n": n, "site": b.id}
			ui.update_hud()
			var d := door(b)
			if not walk_to(v, d.x, d.y, "deliver"):
				release_job(v)
				deposit(v)
		"deliver":
			var cr = v.carry
			var b = BLDS.get(int(cr.get("site", 0))) if cr != null else null
			if b != null and not b.done:
				b.have[cr.type] = int(b.have.get(cr.type, 0)) + int(cr.n)
				b.pending[cr.type] = maxi(0, int(b.pending.get(cr.type, 0)) - int(cr.n))
				v.carry = null
				sparkle(Vector2(v.x, v.y - 10), Color("f5d58a"), 6)
			elif cr != null:
				cr.site = 0
			think(v)
		"construct":
			var b = BLDS.get(int(j.get("b", 0)))
			if b == null or b.done:
				think(v)
				return
			v.state = "construct"
		"craft":
			craft_act(v)
		"home":
			v.state = "sleep"
		"patrol":
			wait(v, randf_range(3, 7))
		"lift":
			var bd = body_by_id(int(j.get("body", 0)))
			if bd == null:
				set_idle(v)
				think(v)
				return
			set_work(v, "lift", 1.5)
		"inter":
			set_work(v, "dig", 4.0)
		_:
			wait(v, 1)

func finish_work(v: Dictionary) -> void:
	var j: Dictionary = v.job
	var k: String = v.work
	v.work = ""
	match k:
		"chop", "mine", "pick":
			var n = NODES.get(int(j.get("node", 0)))
			if not node_ok(n):
				think(v)
				return
			if k == "chop":
				n.amt = int(n.amt) - 1
				v.carry = {"type": "wood", "n": 2, "site": 0, "fresh": true}
				if n.amt <= 0:
					burst(Vector2(n.x * T + T * 0.5, n.y * T + T * 0.5), Color("6aa84f"), 12)
					remove_node(n)
			elif k == "mine":
				var g := mini(2, int(n.amt))
				n.amt = int(n.amt) - g
				v.carry = {"type": "stone", "n": g, "site": 0, "fresh": true}
				if n.amt <= 0:
					burst(Vector2(n.x * T + T * 0.5, n.y * T + T * 0.6), Color("9a9ea6"), 14)
					remove_node(n)
			else:
				var g := mini(2, int(n.amt))
				n.amt = int(n.amt) - g
				v.carry = {"type": "food", "n": g, "site": 0, "fresh": true}
			deposit(v)
		"fish":
			v.carry = {"type": "food", "n": 3, "site": 0, "fresh": true}
			S.st.fish += 3
			shop.count("fish", 3)
			splash(Vector2(j.wx * T + T * 0.5, j.wy * T + T * 0.5))
			deposit(v)
		"lift":
			var bd = body_by_id(int(j.get("body", 0)))
			if bd == null:
				set_idle(v)
				think(v)
				return
			S.bodies.erase(bd)
			v.carry = {"type": "body", "n": 1, "body": int(bd.id), "name": bd.name}
			think(v)
		"dig":
			var cr = v.carry
			if cr == null or cr.type != "body":
				think(v)
				return
			var gy = null
			for b in S.buildings:
				if b.done and b.type == "graveyard":
					var d := door(b)
					if v_tile(v).distance_to(d) <= 1.5:
						gy = b
			if gy != null:
				gy.graves = int(gy.get("graves", 0)) + 1
				add_morale(3)
				ui.toast("%s was laid to rest in the graveyard." % cr.name, "good")
			else:
				S.field_graves.append({"x": v.x + 8.0, "y": v.y, "name": cr.name})
				add_morale(1)
				ui.toast("%s was buried where they fell." % cr.name)
			burst(Vector2(v.x + 6, v.y), Color("6b5236"), 10)
			shop.count("bury")
			v.carry = null
			set_idle(v)
			wait(v, 2)
		"plant":
			var b = BLDS.get(int(j.get("b", 0)))
			if b != null and int(b.get("crop", 0)) == 0:
				b.crop = 1
				b.grow = 0.0
			think(v)
		"tend":
			var b = BLDS.get(int(j.get("b", 0)))
			if b != null and int(b.get("crop", 0)) == 1:
				b.grow = minf(1.0, float(b.get("grow", 0.0)) + 0.04)
			think(v)
		"shoot":
			var dr = deer_by_id(int(j.get("deer", 0)))
			if dr != null and Vector2(dr.x - v.x, dr.y - v.y).length() <= HUNT_RANGE * 1.4 * T and randf() < 0.7:
				S.deer.erase(dr)
				S.st.deer = int(S.st.get("deer", 0)) + 1
				v.carry = {"type": "meat", "n": 3, "site": 0, "fresh": true}
				burst(Vector2(dr.x, dr.y - 6), Color("a8483a"), 10)
				say(v, "Got one!", 2.5)
				shop.count("deer")
			elif dr != null:
				_deer_flee(dr, Vector2(v.x, v.y))
				say(v, "Missed!", 2.0)
			think(v)
		"harvest":
			var b = BLDS.get(int(j.get("b", 0)))
			if b != null and int(b.get("crop", 0)) == 2:
				b.crop = 0
				b.grow = 0.0
				v.carry = {"type": "wheat", "n": 9, "site": 0, "fresh": true}
				S.st.harvest += 1
				shop.count("harvest")
				burst(Vector2(v.x, v.y - 6), Color("e8c24a"), 10)
			think(v)
		"craft":
			var b = BLDS.get(int(j.get("b", 0)))
			if b != null:
				var inp: String = Defs.B[b.type].craft[0]
				var nin := craft_in(b.type)
				if int(S.res[inp]) < nin:
					say(v, "Need %s!" % Defs.RESNAME[inp], 2.5)
					wait(v, 2.5)
					return
				S.res[inp] -= nin
				var out: String = Defs.B[b.type].craft[1]
				var nout := craft_out(b.type)
				S.res[out] += nout
				S.st[out] = int(S.st.get(out, 0)) + nout
				var what: String = Defs.RESNAME[out]
				if b.type == "bakery":
					S.st.bread = int(S.st.get("bread", 0)) + nout
					what = "bread"
				elif b.type == "smokehouse":
					S.st.jerky = int(S.st.get("jerky", 0)) + nout
					what = "jerky"
				shop.count(out, nout)
				var d := door(b)
				float_text(Vector2(d.x * T + T * 0.5, d.y * T - 20), "+%d %s" % [nout, what], Color("fff6c8"))
				ui.update_hud()
			think(v)
		_:
			think(v)

func complete_building(b: Dictionary) -> void:
	b.done = true
	b.prog = 1.0
	b.have = {}
	b.pending = {}
	rebuild_grids()
	var d: Dictionary = Defs.B[b.type]
	for v in S.villagers:
		if v.job.t == "build" and int(v.job.get("b", 0)) == b.id:
			set_idle(v)
			if v.state != "sleep" and v.state != "held":
				v.state = "think"
		if not d.get("walk", false):
			var t := v_tile(v)
			if t.x >= b.x and t.x < b.x + d.w and t.y >= b.y and t.y < b.y + d.h:
				var dd := door(b)
				v.x = dd.x * T + T * 0.5
				v.y = dd.y * T + T * 0.5
		if v.state == "walk":
			var p = find_path(v_tile(v), v.goal)
			if p != null:
				v.path = p
			else:
				v.state = "think"
	burst(Vector2((b.x + d.w * 0.5) * T, (b.y + d.h * 0.5) * T), Color("ffe08a"), 30)
	ui.toast(d.name + " finished!", "good")
	shop.count("build")
	if b.type == "well":
		add_morale(5)
	if b.type == "castle" and not S.won:
		S.won = true
		get_tree().create_timer(0.8).timeout.connect(_show_win)
	ui.build_tray()
	ui.update_hud()

func add_morale(n: float) -> void:
	S.morale = clampf(S.morale + n, 0.0, 100.0)
	ui.update_hud()

func pop_cap() -> int:
	var s := 0
	for b in S.buildings:
		if b.done:
			s += int(Defs.B[b.type].get("cap", 0))
	return s

func count_done(t: String) -> int:
	var n := 0
	for b in S.buildings:
		if b.done and b.type == t:
			n += 1
	return n

# =========================================================== simulation
func sim(dt: float) -> void:
	var day_before := int(floor(S.clock / DAY))
	S.clock += dt
	if int(floor(S.clock / DAY)) > day_before:
		dawn()
	for n in S.nodes:
		if n.type == "tree" and int(n.stage) < 2:
			n.regrow -= dt * tree_rate()
			if n.regrow <= 0.0:
				if int(n.stage) == 0:
					n.stage = 1
					n.regrow = Defs.REG2 * regrow_mult()
				else:
					n.stage = 2
					n.amt = 3
		elif n.type == "bush" and int(n.amt) < int(n.max):
			n.acc += dt * berry_rate()
			if n.acc >= 11.0 * regrow_mult():
				n.acc = 0.0
				n.amt = int(n.amt) + 1
	for b in S.buildings:
		if b.type == "farm" and b.done and int(b.get("crop", 0)) == 1:
			b.grow = float(b.get("grow", 0.0)) + dt / 48.0 * crop_rate()
			if b.grow >= 1.0:
				b.grow = 1.0
				b.crop = 2
	var m := mult()
	for v in S.villagers.duplicate():
		if v.get("sick_die", false) and float(v.sick) <= S.clock:
			v.sick_die = false
			kill_villager(v, "died of fever")
			continue
		update_villager(v, dt, m * v_mult(v))
	for bd in S.bodies:
		bd.t = float(bd.t) + dt
	var si := season_idx()
	if si != int(S.get("last_season", 0)):
		S.last_season = si
		var msg: String = ["Spring has come to %s. Time to sow the fields.", "Summer warms %s. Crops grow fast.", "Autumn in %s. Reap the fields and stock up.", "Winter grips %s. Keep firewood and food stored."][si]
		ui.toast(msg % S.land_name, "bad" if si == 3 else "good")
	_update_trader(dt)
	_update_deer(dt)
	_update_requests()
	S.next_arrive -= dt
	if S.next_arrive <= 0.0:
		S.next_arrive = 55.0
		var pop: int = S.villagers.size()
		if pop < pop_cap() and S.res.food >= pop * 2 and S.morale >= 25.0 and phase() < 0.8 and S.clock >= S.shelter_until:
			arrive_new()
	if S.clock >= S.next_event and held == null and placing == "" and not modal:
		if phase() < 0.7:
			trigger_event()
		else:
			S.next_event = S.clock + DAY * 0.35

func update_villager(v: Dictionary, dt: float, m: float) -> void:
	var bb = v.bubble
	if bb != null:
		bb.t -= dt
		if bb.t <= 0.0:
			v.bubble = null
	if v.state == "held":
		return
	if v.state == "sleep":
		if not is_rest(v):
			v.state = "think"
		return
	if is_rest(v) and v.task != "home":
		v.work = ""
		go_home(v)
		return
	match v.state:
		"think":
			think(v)
		"wait":
			v.t -= dt
			if v.t <= 0.0:
				think(v)
		"walk":
			if v.path.is_empty():
				arrive(v)
				return
			var tp: Vector2i = v.path[0]
			var last: bool = v.path.size() == 1
			var gx: float = tp.x * T + T * 0.5 + (v.ox if last else v.ox * 0.5)
			var gy: float = tp.y * T + T * 0.5 + (v.oy if last else v.oy * 0.5)
			var dx: float = gx - v.x
			var dy: float = gy - v.y
			var d := sqrt(dx * dx + dy * dy)
			var step: float = 40.0 * m * dt * (0.9 if v.carry != null else 1.0)
			if absf(dx) > 0.5:
				v.face = -1.0 if dx < 0 else 1.0
			v.walk += dt
			if d <= step:
				v.x = gx
				v.y = gy
				v.path.pop_front()
			else:
				v.x += dx / d * step
				v.y += dy / d * step
		"work":
			v.t -= dt * m
			var j: Dictionary = v.job
			if v.work == "chop":
				var n = NODES.get(int(j.get("node", 0)))
				if n != null:
					n.shake = 0.15
					if randf() < dt * 3.0:
						burst(Vector2(n.x * T + T * 0.5 + randf_range(-4, 4), n.y * T + T * 0.5), Color("c99a5b"), 2)
			elif v.work == "mine" and randf() < dt * 3.0:
				var n = NODES.get(int(j.get("node", 0)))
				if n != null:
					burst(Vector2(n.x * T + T * 0.5, n.y * T + T * 0.5), Color("d7d9de"), 2)
			elif v.work == "fish" and randf() < dt * 0.8:
				ripple(Vector2(j.wx * T + T * 0.5, j.wy * T + T * 0.5))
			if v.t <= 0.0:
				finish_work(v)
		"construct":
			var b = BLDS.get(int(v.job.get("b", 0)))
			if b == null or b.done:
				v.state = "think"
				return
			var cost: Dictionary = bcost(b)
			for k in cost:
				if int(b.have.get(k, 0)) < int(cost[k]):
					v.state = "think"
					return
			var d: Dictionary = Defs.B[b.type]
			b.prog = minf(1.0, float(b.get("prog", 0.0)) + dt * m / float(d.time))
			if randf() < dt * 2.5:
				burst(Vector2((b.x + d.w * 0.5) * T + randf_range(-12, 12), (b.y + d.h) * T - randf_range(4, 20)), Color("f5d58a"), 2)
			if b.prog >= 1.0:
				complete_building(b)

func spread_forest() -> void:
	var trees: Array = S.nodes.filter(func(n): return n.type == "tree")
	if trees.size() > 400:
		return
	var grown: Array = trees.filter(func(n): return int(n.stage) == 2)
	if grown.is_empty():
		return
	for k in 3:
		var src: Dictionary = grown.pick_random()
		var x: int = src.x + randi_range(-1, 1)
		var y: int = src.y + randi_range(-1, 1)
		if not _inb(x, y) or node_at[y * W + x] != 0 or bld_at[y * W + x] != 0 or S.tiles[y * W + x] != 0:
			continue
		if near_door(x, y):
			continue
		add_node("tree", x, y, {"stage": 1, "amt": 0, "regrow": Defs.REG2 * regrow_mult()})

func near_door(x: int, y: int) -> bool:
	for b in S.buildings:
		var d := door(b)
		if absi(d.x - x) <= 1 and absi(d.y - y) <= 1:
			return true
	var hall: Dictionary = S.buildings[0]
	return Vector2(x - (hall.x + 1), y - (hall.y + 1)).length() < 4.0

func dawn() -> void:
	S.day = int(floor(S.clock / DAY)) + 1
	var pop: int = S.villagers.size()
	var need := pop * 2
	var short := maxi(0, need - int(S.res.food))
	var spare := 0
	if short > 0:
		for k in ["meat", "wheat"]:
			var take := mini(short, int(S.res[k]))
			S.res[k] -= take
			short -= take
			spare += take
	if short <= 0:
		S.res.food = maxi(0, int(S.res.food) - (need - spare))
		S.hungry = 0
		add_morale(2 if spare == 0 else 0)
		if spare > 0:
			ui.toast("Day %d: the larder ran low, so villagers ate %d raw venison and grain." % [S.day, spare])
		else:
			ui.toast("Day %d: everyone ate breakfast (%d food)." % [S.day, need])
	else:
		S.res.food = 0
		S.hungry = int(S.hungry) + 1
		add_morale(-12)
		ui.toast("Day %d: not enough food! Villagers are hungry." % S.day, "bad")
		if S.hungry >= 2 and pop > 0:
			kill_villager(S.villagers.pick_random(), "starved to death")
	_dawn_families()
	if is_winter():
		var fw := int(ceil(S.villagers.size() * (1.0 if Painter.biome == 3 else 0.5)))
		if fw > 0 and S.res.wood >= fw:
			S.res.wood -= fw
			ui.toast("Hearth fires burned %d firewood through the night." % fw)
		elif fw > 0:
			S.res.wood = 0
			add_morale(-8)
			if randf() < 0.4 and S.villagers.size() > 0:
				var frail: Array = S.villagers.filter(func(o): return is_elder(o) or is_child(o))
				var who: Dictionary = frail.pick_random() if not frail.is_empty() else S.villagers.pick_random()
				kill_villager(who, "froze in the night")
			else:
				ui.toast("No firewood! Everyone shivers through the night.", "bad")
	var unburied: int = S.bodies.size()
	if unburied > 0:
		add_morale(-4 * unburied)
		ui.toast("The unburied dead weigh on everyone (%d)." % unburied, "bad")
	var wells := count_done("well")
	if wells > 0:
		add_morale(mini(2, wells) * 3)
	if S.morale > 70:
		add_morale(-1)
	ui.update_hud()
	save_game()

func _dawn_families() -> void:
	# aging
	for v in S.villagers.duplicate():
		var was_child := is_child(v)
		v.age = float(v.get("age", 25.0)) + (1.0 if was_child else 0.5)
		if was_child and not is_child(v):
			v.job = {"t": "none"}
			say(v, "I'm grown!", 3)
			ui.toast("%s has come of age and can work now." % v.name, "good")
	for v in S.villagers.duplicate():
		if is_elder(v) and randf() < 0.05 * (float(v.age) - 54.0):
			kill_villager(v, "died peacefully of old age")
	# marriages
	var singles: Array = S.villagers.filter(func(o): return int(o.get("partner", 0)) == 0 and float(o.get("age", 25.0)) >= 16.0 and float(o.get("age", 25.0)) <= 48.0)
	var men := singles.filter(func(o): return o.get("sex", "m") == "m")
	var women := singles.filter(func(o): return o.get("sex", "m") == "f")
	if not men.is_empty() and not women.is_empty() and S.morale >= 45.0 and randf() < 0.5:
		var a: Dictionary = men.pick_random()
		var b: Dictionary = women.pick_random()
		a.partner = b.id
		b.partner = a.id
		add_morale(3)
		ui.toast("%s and %s have married!" % [a.name, b.name], "good")
	# births
	var pop: int = S.villagers.size()
	if pop >= pop_cap() or S.res.food < pop * 3 or S.morale < 40.0:
		return
	var mothers: Array = S.villagers.filter(func(o): return o.get("sex", "m") == "f" and int(o.get("partner", 0)) != 0 and float(o.get("age", 25.0)) <= 44.0 and _villager_by_id(int(o.partner)) != null)
	if mothers.is_empty():
		return
	var mom: Dictionary = mothers.pick_random()
	if randf() > 0.45:
		return
	var dad = _villager_by_id(int(mom.partner))
	var baby := spawn_villager(mom.x + 6.0, mom.y + 2.0)
	baby.age = 0.0
	baby.job = {"t": "child"}
	baby.skin = [mom.skin, dad.skin].pick_random()
	baby.hair = [mom.hair, dad.hair].pick_random()
	S.births = int(S.get("births", 0)) + 1
	shop.count("birth")
	add_morale(4)
	ui.toast("A baby %s, %s, was born to %s and %s!" % ["boy" if baby.sex == "m" else "girl", baby.name, mom.name, dad.name], "good")

func kill_villager(v: Dictionary, cause: String) -> void:
	if not S.villagers.has(v):
		return
	var pos := Vector2(v.x, v.y)
	if held == v:
		pos = pointer_world
	var t := Vector2i(clampi(int(pos.x / T), 0, W - 1), clampi(int(pos.y / T), 0, H - 1))
	if not (walkable(t.x, t.y) and reachable(t.x, t.y)):
		var nw = nearest_walkable(t.x, t.y, 10)
		if nw == null:
			nw = door(S.buildings[0])
		pos = Vector2(nw.x * T + T * 0.5, nw.y * T + T * 0.5)
	remove_villager(v)
	S.bodies.append({"id": S.nid, "name": v.name, "x": pos.x, "y": pos.y, "t": 0.0})
	S.nid += 1
	S.deaths = int(S.get("deaths", 0)) + 1
	add_morale(-6)
	burst(pos + Vector2(0, -6), Color(0.85, 0.83, 0.78), 10)
	ui.toast("%s %s. Drag someone onto the body to bury them." % [v.name, cause], "bad")
	for o in S.villagers:
		if Vector2(o.x - pos.x, o.y - pos.y).length() < T * 6 and randf() < 0.6:
			say(o, "Poor %s..." % v.name, 3)
	if S.villagers.is_empty() and not autotest:
		_colony_lost.call_deferred()

func _colony_lost() -> void:
	if not S.villagers.is_empty():
		return
	modal = true
	cancel_drag()
	if placing != "":
		stop_placing()
	ui.show_colony_lost(S.land_name)

func retry_land() -> void:
	var lvl := int(S.land)
	new_game(lvl, S.chronicle.duplicate(true))
	fit_zoom()
	modal = true
	ui.show_new_land(S.land_name, lvl, Defs.BIOME_NAMES[lvl % 4])
	save_game()

func body_by_id(id: int):
	for bd in S.bodies:
		if int(bd.id) == id:
			return bd
	return null

func drop_body(v: Dictionary) -> void:
	# put a carried body back on the ground where the villager stands
	var cr = v.carry
	if cr == null or cr.type != "body":
		return
	S.bodies.append({"id": int(cr.get("body", S.nid)), "name": cr.get("name", "Someone"), "x": v.x + 6.0, "y": v.y, "t": 0.0})
	if not cr.has("body"):
		S.nid += 1
	v.carry = null

func remove_villager(v: Dictionary) -> void:
	var pid := int(v.get("partner", 0))
	if pid != 0:
		var p = _villager_by_id(pid)
		if p != null:
			p.partner = 0
	_drop_requests_of(int(v.id))
	release_job(v)
	var cr = v.carry
	if cr != null and cr.type == "body":
		drop_body(v)
	elif cr != null and int(cr.get("n", 0)) > 0:
		S.res[cr.type] += int(cr.n)
	v.carry = null
	S.villagers.erase(v)
	if sel.get("v") == v:
		sel = {}
		ui.close_info()
		ui.close_vbar()
	if follow_v == v:
		follow_v = null
	if held == v:
		held = null
		hover = null
		drag = {}
		ui.hold_label(false, "", Vector2.ZERO, true)

func arrive_new() -> void:
	var hd := door(S.buildings[0])
	var cands: Array = []
	for y in H:
		for x in W:
			if not reachable(x, y) or not walkable(x, y):
				continue
			var d := Vector2(x - hd.x, y - hd.y).length()
			if d > 10.0 and d < 16.0:
				cands.append(Vector2i(x, y))
	if cands.is_empty():
		return
	var p: Vector2i = cands.pick_random()
	var v := spawn_villager(p.x * T + T * 0.5, p.y * T + T * 0.5)
	walk_to(v, hd.x, hd.y, "wander")
	say(v, "Hello!", 4)
	ui.toast(v.name + " moved into the village!", "good")
	ui.update_hud()

# =========================================================== events
func event_ok(id: String) -> bool:
	match id:
		"family": return S.villagers.size() >= 3
		"wolves": return int(S.fence) == 0
		"festival": return S.res.food >= 10
		"sick": return S.villagers.size() >= 2
		"bandits": return S.res.stone >= 4 or S.res.wood >= 10
		"ruins": return int(S.st.stone) >= 6
		"carpenter": return S.res.food >= 12
		"lostkid": return S.villagers.size() >= 4
		"raiders": return int(S.land) >= 1 and S.villagers.size() >= 4
		"cold": return is_winter()
		"fever": return S.villagers.size() >= 3 and int(S.land) >= 1
	return true

func choice_ok(id: String, i: int) -> bool:
	if i != 0:
		return true
	match id:
		"merchant": return S.res.wood >= 10
		"wolves": return S.res.wood >= 8
		"festival": return S.res.food >= 10
		"sick": return S.res.food >= 5
		"shoal": return S.res.wood >= 6
		"ruins": return S.res.food >= 6
		"carpenter": return S.res.food >= 12
		"cold": return S.res.wood >= 12
		"fever": return S.res.food >= 8
	return true

func trigger_event() -> void:
	S.next_event = S.clock + DAY * randf_range(0.75, 1.4) / (1.0 + 0.15 * int(S.land))
	var recent: Array = S.seen_ev.slice(maxi(0, S.seen_ev.size() - 4))
	var pool: Array = Defs.EVENTS.filter(func(e): return event_ok(e.id) and not recent.has(e.id))
	if pool.is_empty():
		return
	var e: Dictionary = pool.pick_random().duplicate(true)
	if e.id == "sick" or e.id == "fever":
		var who: Dictionary = S.villagers.pick_random()
		e.who = who.id
		e.text = who.name + (" caught a nasty chill." if e.id == "sick" else " burns with fever and cannot rise from bed.")
	S.seen_ev.append(e.id)
	if S.seen_ev.size() > 8:
		S.seen_ev.pop_front()
	modal = true
	cancel_drag()
	ui.show_event(e)

func _req_ok(kind: String) -> bool:
	match kind:
		"well": return count_done("well") == 0
		"house": return S.villagers.size() >= pop_cap() - 1
		"graveyard": return count_any("graveyard") == 0 and (S.field_graves.size() + S.bodies.size()) > 0
		"food": return true
		"wood": return season_idx() == 2
		"planks": return count_done("mill") > 0
		"fish": return true
		"knight": return count_done("tower") > 0 and guards() == 0
		"bury": return S.bodies.size() > 0
		"field": return count_any("farm") == 0
		"tower": return count_any("tower") == 0 and int(S.day) >= 3
		"bread": return count_done("bakery") > 0
		"hunt": return not S.get("deer", []).is_empty() and not _any_job(["hunt"])
	return false

func count_any(t: String) -> int:
	var n := 0
	for b in S.buildings:
		if b.type == t:
			n += 1
	return n

func _req_progress(r: Dictionary) -> Vector2:
	var base := int(r.get("base", 0))
	var tgt := int(r.get("target", 1))
	match String(r.kind):
		"well": return Vector2(count_done("well"), 1)
		"house": return Vector2(count_done("house") - base, 1)
		"graveyard": return Vector2(count_done("graveyard"), 1)
		"food": return Vector2(S.res.food, tgt)
		"wood": return Vector2(S.res.wood, tgt)
		"planks": return Vector2(int(S.st.get("plank", 0)) - base, tgt)
		"fish": return Vector2(int(S.st.get("fish", 0)) - base, tgt)
		"knight": return Vector2(mini(guards(), 1), 1)
		"bury": return Vector2(1 if S.bodies.is_empty() else 0, 1)
		"field": return Vector2(count_done("farm"), 1)
		"tower": return Vector2(count_done("tower"), 1)
		"bread": return Vector2(int(S.st.get("bread", 0)) - base, tgt)
		"hunt": return Vector2(int(S.st.get("deer", 0)) - base, tgt)
	return Vector2(0, 1)

func _update_requests() -> void:
	var reqs: Array = S.requests
	for r in reqs.duplicate():
		var v = _villager_by_id(int(r.vid))
		if v == null:
			reqs.erase(r)
			continue
		var p := _req_progress(r)
		if p.x >= p.y:
			reqs.erase(r)
			var g := int(r.gold)
			S.res.gold += g
			S.st.gold = int(S.st.get("gold", 0)) + g
			add_morale(5)
			v.inspired = S.clock + DAY
			say(v, "Thank you!", 3)
			sparkle(Vector2(v.x, v.y - 20), Color("ffd866"), 14)
			ui.toast("%s's wish came true! +%d gold, and %s is inspired to work faster." % [v.name, g, v.name], "good")
		elif S.clock > float(r.expires):
			reqs.erase(r)
			add_morale(-3)
			ui.toast("%s is disappointed." % v.name, "bad")
	if S.clock < float(S.next_request) or reqs.size() >= 2:
		return
	S.next_request = S.clock + DAY * randf_range(0.8, 1.4)
	var taken := {}
	for r in reqs:
		taken[r.kind] = true
	var kinds: Array = Defs.REQUESTS.keys().filter(func(k): return not taken.has(k) and _req_ok(k))
	var askers: Array = S.villagers.filter(func(o): return not is_child(o) and not reqs.any(func(r): return int(r.vid) == int(o.id)))
	if kinds.is_empty() or askers.is_empty():
		return
	var kind: String = kinds.pick_random()
	var who: Dictionary = askers.pick_random()
	var pop: int = S.villagers.size()
	var r := {"kind": kind, "vid": who.id, "text": Defs.REQUESTS[kind], "gold": 6 + randi_range(0, 6) + 3 * int(S.land),
		"expires": S.clock + DAY * 2.5, "base": 0, "target": 1}
	match kind:
		"house": r.base = count_done("house")
		"food": r.target = pop * 6
		"wood": r.target = pop * 4 + 10
		"planks":
			r.base = int(S.st.get("plank", 0))
			r.target = 8
		"fish":
			r.base = int(S.st.get("fish", 0))
			r.target = 15
		"bread":
			r.base = int(S.st.get("bread", 0))
			r.target = 10
		"hunt":
			r.base = int(S.st.get("deer", 0))
			r.target = 2
	reqs.append(r)
	say(who, "I have a request!", 4)
	ui.toast("%s has a request. Tap them to see it." % who.name)

func _drop_requests_of(vid: int) -> void:
	if not S.has("requests"):
		return
	for r in S.requests.duplicate():
		if int(r.vid) == vid:
			S.requests.erase(r)

func request_of(v: Dictionary):
	for r in S.get("requests", []):
		if int(r.vid) == int(v.id):
			return r
	return null

# [gold you get for selling 5, gold it costs to buy 5]
const TRADE_BASE := {"wood": [3, 14], "stone": [3, 14], "food": [3, 15], "plank": [8, 32], "brick": [8, 32]}

func dock_building():
	for b in S.buildings:
		if b.type == "dock" and b.done:
			return b
	return null

func _update_trader(dt: float) -> void:
	var tr: Dictionary = S.trader
	var dk = dock_building()
	if tr.present:
		tr.t = float(tr.t) - dt
		if tr.t <= 0.0 or dk == null:
			tr.present = false
			tr.next = S.clock + DAY * randf_range(1.8, 2.8)
			ui.toast("The trader's ship has set sail.")
			ui.trade_closed()
		return
	if dk == null:
		return
	if float(tr.next) <= 0.0:
		tr.next = S.clock + DAY * 0.5
		return
	if S.clock >= float(tr.next) and phase() < 0.6:
		_trader_arrive(dk)

func _trader_arrive(dk: Dictionary) -> void:
	var tr: Dictionary = S.trader
	if true:
		tr.present = true
		tr.dock = dk.id
		tr.t = DAY * 0.9
		var prices := {}
		for k in TRADE_BASE:
			var f := randf_range(0.8, 1.25)
			prices[k] = [maxi(1, int(round(TRADE_BASE[k][0] * f))), maxi(2, int(round(TRADE_BASE[k][1] * f)))]
		tr.prices = prices
		ui.toast("A trader's cog has moored at the dock! Tap the dock to trade.", "good")

func settlers_cost() -> int:
	return 60 + 15 * int(S.land)

func trade(kind: String, res: String, qty: int) -> String:
	var tr: Dictionary = S.trader
	if not tr.present:
		return "The ship has gone."
	if kind == "settlers":
		var cost := settlers_cost()
		if S.res.gold < cost:
			return "Not enough gold."
		S.res.gold -= cost
		var dk = BLDS.get(int(tr.dock))
		var d := door(dk) if dk != null else door(S.buildings[0])
		for i in 2:
			var v := spawn_villager(d.x * T + T * 0.5 + randf_range(-10, 10), d.y * T + T * 0.5)
			say(v, "A new home!", 3)
		S.trades = int(S.get("trades", 0)) + 1
		shop.count("trade")
		ui.update_hud(true)
		return "Two settlers step off the ship."
	var pr: Array = tr.prices.get(res, [0, 0])
	if kind == "sell":
		if S.res[res] < qty:
			return "You don't have %d %s." % [qty, Defs.RESNAME[res]]
		S.res[res] -= qty
		S.res.gold += int(pr[0])
		S.st.gold = int(S.st.get("gold", 0)) + int(pr[0])
	else:
		if S.res.gold < int(pr[1]):
			return "Not enough gold."
		S.res.gold -= int(pr[1])
		S.res[res] += qty
	S.trades = int(S.get("trades", 0)) + 1
	shop.count("trade")
	ui.update_hud(true)
	return ""

func _villager_by_id(id: int):
	for v in S.villagers:
		if v.id == id:
			return v
	return null

func event_outcome(e: Dictionary, i: int) -> String:
	var r := randf()
	var out := ""
	match [e.id, i]:
		["merchant", 0]:
			S.res.wood -= 10
			if r < 0.2:
				S.res.food += 5
				out = "Half the food was moldy. You got 5 food."
			else:
				S.res.food += 12
				out = "A fair trade. +12 food."
		["merchant", 1]:
			if r < 0.3:
				S.res.stone += 4
				out = "He drops a sack of stones on the way out. +4 stone."
			else:
				out = "He shrugs and rattles away."
		["family", 0]:
			var hd := door(S.buildings[0])
			for k in 2:
				var v := spawn_villager(hd.x * T + T * 0.5 + randf_range(-10, 10), hd.y * T + T * 0.5 + randf_range(0, 10))
				say(v, "Thank you!", 4)
			add_morale(5)
			out = "The village grows! Happiness +5."
		["family", 1]:
			add_morale(-5)
			out = "Your folk feel bad about it. Happiness -5."
		["wolves", 0]:
			S.res.wood -= 8
			S.fence = 1
			add_morale(3)
			out = "A sturdy fence goes up. Everyone sleeps soundly."
		["wolves", 1]:
			if r < 0.3 * guards():
				add_morale(4)
				out = "Your knights drove the pack back into the woods."
			elif r < 0.5:
				var l := int(ceil(S.res.food * 0.35))
				S.res.food -= l
				add_morale(-8)
				out = "Wolves raided the larder! -%d food." % l
			elif r < 0.75 and S.villagers.size() > 1:
				var vv: Dictionary = S.villagers.pick_random()
				out = "Wolves came in the night. %s did not survive." % vv.name
				kill_villager(vv, "was killed by wolves")
			else:
				out = "The wolves moved on. Lucky."
		["storm", 0]:
			S.shelter_until = S.clock + 28.0
			out = "Everyone huddles inside until it passes."
		["storm", 1]:
			if r < 0.5:
				var k := 0
				for b in S.buildings:
					if b.type == "farm" and b.done and int(b.get("crop", 0)) == 1:
						b.crop = 2
						b.grow = 1.0
						k += 1
				if k > 0:
					out = "The rain soaked the fields. Crops are ready to harvest!"
				else:
					S.res.food += 4
					out = "Just a sprinkle. Someone found 4 mushrooms."
			elif r < 0.62 and S.villagers.size() > 1:
				var vv: Dictionary = S.villagers.pick_random()
				out = "Lightning struck the fields. %s was killed." % vv.name
				kill_villager(vv, "was struck by lightning")
			else:
				var trees: Array = S.nodes.filter(func(n): return n.type == "tree" and int(n.stage) == 2)
				var hit := 0
				if not trees.is_empty():
					var c0: Dictionary = trees.pick_random()
					for n in trees:
						if Vector2(n.x - c0.x, n.y - c0.y).length() < 1.6:
							remove_node(n)
							hit += 1
				add_morale(-5)
				out = "Lightning struck the forest! %d trees burned down." % hit
		["seeds", 0]:
			if r < 0.6:
				var hall: Dictionary = S.buildings[0]
				var k := 0
				for t in 80:
					if k >= 8:
						break
					var x: int = hall.x + randi_range(-9, 10)
					var y: int = hall.y + randi_range(-8, 10)
					if _inb(x, y) and node_at[y * W + x] == 0 and bld_at[y * W + x] == 0 and S.tiles[y * W + x] == 0 and not near_door(x, y):
						add_node("bush", x, y, {"amt": 6, "max": 6, "acc": 0.0})
						k += 1
				out = "%d new berry bushes sprouted overnight!" % k
			else:
				for n in S.nodes:
					if n.type == "bush":
						n.amt = 0
				add_morale(-4)
				out = "Thorny weeds choked the berry bushes. They will recover slowly."
		["seeds", 1]:
			out = "The stranger vanishes into the mist."
		["festival", 0]:
			S.res.food -= 10
			add_morale(15)
			S.fest_until = S.clock + DAY
			for v in S.villagers:
				say(v, "Hooray!", 3)
			out = "What a party! Happiness +15 and everyone works faster for a day."
		["festival", 1]:
			add_morale(-8)
			out = "Grumbles all around. Happiness -8."
		["sick", 0]:
			S.res.food -= 5
			add_morale(3)
			var who = _villager_by_id(int(e.get("who", 0)))
			if who != null:
				say(who, "Much better!", 3)
			out = "%s feels better already." % (who.name if who != null else "They")
		["sick", 1]:
			var who = _villager_by_id(int(e.get("who", 0)))
			if who != null:
				who.sick = S.clock + DAY * 0.4
				who.sick_die = randf() < 0.2
			out = "%s goes to bed to rest it off." % (who.name if who != null else "They")
		["bandits", 0]:
			var l := mini(10, int(S.res.stone))
			S.res.stone -= l
			out = "They take %d stone and leave." % l
		["bandits", 1]:
			if r < 0.5 - 0.3 * guards():
				var w := int(floor(S.res.wood * 0.4))
				var s := int(floor(S.res.stone * 0.4))
				S.res.wood -= w
				S.res.stone -= s
				add_morale(-6)
				out = "They raided the storehouse! -%d wood, -%d stone." % [w, s]
				if randf() < 0.35 and S.villagers.size() > 1:
					var vv: Dictionary = S.villagers.pick_random()
					out += " %s fell defending it." % vv.name
					kill_villager(vv, "was slain by outlaws")
			else:
				add_morale(8)
				out = "Your folk chased them off with brooms! Happiness +8."
		["shoal", 0]:
			S.res.wood -= 6
			if r < 0.7:
				S.res.food += 20
				out = "What a haul! +20 food."
			else:
				out = "The net snapped. Nothing caught."
		["shoal", 1]:
			out = "The fish swim off downstream."
		["ruins", 0]:
			S.res.food -= 6
			if r < 0.55:
				S.res.brick += 10
				out = "Ancient bricks! +10 bricks."
			else:
				add_morale(-4)
				out = "Just dirt and a rusty spoon."
		["ruins", 1]:
			out = "Some things are better left alone."
		["carpenter", 0]:
			S.res.food -= 12
			S.res.plank += 8
			out = "+8 planks."
		["carpenter", 1]:
			out = "He tips his hat and walks on."
		["raiders", 0]:
			var gch := 0.15 + 0.4 * guards()
			if r < gch:
				add_morale(10)
				out = "Your knights met them at the bridge. The raiders fled!"
			else:
				var w := int(floor(S.res.wood * 0.3))
				var f := int(floor(S.res.food * 0.3))
				S.res.wood -= w
				S.res.food -= f
				add_morale(-10)
				out = "The raiders broke through. -%d wood, -%d food." % [w, f]
				for k in (1 if guards() > 0 else 2):
					if S.villagers.size() > 1:
						var vv: Dictionary = S.villagers.pick_random()
						out += " %s was cut down." % vv.name
						kill_villager(vv, "was cut down by raiders")
		["raiders", 1]:
			var w := int(floor(S.res.wood / 3.0))
			var f := int(floor(S.res.food / 3.0))
			S.res.wood -= w
			S.res.food -= f
			add_morale(-4)
			out = "They take %d wood and %d food and ride on." % [w, f]
		["cold", 0]:
			S.res.wood -= 12
			out = "Fires burn through the night. Everyone wakes up cold but alive."
		["cold", 1]:
			if r < 0.4 and S.villagers.size() > 1:
				var vv: Dictionary = S.villagers.pick_random()
				out = "%s was found frozen at dawn." % vv.name
				kill_villager(vv, "froze to death")
			else:
				add_morale(-5)
				out = "A miserable night, but everyone made it."
		["fever", 0]:
			S.res.food -= 8
			var who = _villager_by_id(int(e.get("who", 0)))
			if who != null:
				who.sick = S.clock + DAY * 0.2
				who.sick_die = false
			out = "The herbalist's tinctures work. %s will recover." % (who.name if who != null else "They")
		["fever", 1]:
			var who = _villager_by_id(int(e.get("who", 0)))
			if who != null:
				who.sick = S.clock + DAY * 0.3
				who.sick_die = r < 0.5
				out = "The village prays for %s." % who.name
			else:
				out = "The fever passed."
		["lostkid", 0]:
			S.shelter_until = S.clock + 15.0
			add_morale(6)
			out = "Found safe and sound, with a basket of berries! Happiness +6."
		["lostkid", 1]:
			if r < 0.5:
				add_morale(-10)
				out = "They came home at dawn, scared and cold. Happiness -10."
			else:
				S.res.food += 6
				out = "They came back with 6 food they foraged!"
		_:
			out = "Nothing happened."
	for k in Defs.RES:
		S.res[k] = maxi(0, int(S.res[k]))
	ui.update_hud(true)
	return out

func close_modal() -> void:
	modal = false
	save_game()
	shop.maybe_interstitial("event_closed")

func _show_win() -> void:
	modal = true
	cancel_drag()
	ui.show_land_claimed(S.land_name, int(S.day), S.villagers.size(), int(S.get("deaths", 0)))
	for i in 8:
		get_tree().create_timer(i * 0.25).timeout.connect(func():
			for b in S.buildings:
				if b.type == "castle":
					burst(Vector2((b.x + 2) * T + randf_range(-40, 40), b.y * T - randf_range(10, 60)), [Color("ff6b6b"), Color("ffd166"), Color("6bd1ff"), Color("b48bff")].pick_random(), 30)
		)

# =========================================================== quests
func quest_progress(i: int) -> Vector2:
	match i:
		0: return Vector2(1 if _any_job(["wood"]) else 0, 1)
		1: return Vector2(S.st.wood, 12)
		2: return Vector2(1 if _any_job(["berry", "fish"]) else 0, 1)
		3: return Vector2(S.st.stone, 8)
		4: return Vector2(count_done("house"), 1)
		5: return Vector2(mini(int(S.get("births", 0)), 1), 1)
		6: return Vector2(S.st.harvest, 1)
		7: return Vector2(S.st.get("bread", 0), 6)
		8: return Vector2(mini(int(S.st.get("deer", 0)), 1), 1)
		9: return Vector2(S.st.get("plank", 0), 6)
		10: return Vector2(S.st.get("brick", 0), 6)
		11: return Vector2(mini(guards(), 1), 1)
		12: return Vector2(mini(int(S.get("trades", 0)), 1), 1)
		13: return Vector2(S.villagers.size(), 12)
		14: return Vector2(count_done("castle"), 1)
	return Vector2(S.villagers.size(), 30)

func _any_job(ts: Array) -> bool:
	for v in S.villagers:
		if ts.has(v.job.t):
			return true
	return false

func check_quest() -> void:
	var qi: int = S.quest
	if qi >= Defs.QUESTS.size():
		return
	var q: Dictionary = Defs.QUESTS[qi]
	if q.get("end", false):
		ui.render_quest()
		return
	var p := quest_progress(qi)
	if p.x >= p.y:
		var rw: Array = []
		for k in q.r:
			S.res[k] += int(q.r[k])
			rw.append("+%d %s" % [int(q.r[k]), Defs.RESNAME[k]])
		ui.toast("Goal done! " + q.t + ((" (" + ", ".join(rw) + ")") if rw.size() > 0 else ""), "good")
		S.quest = qi + 1
		ui.flash_quest()
		ui.update_hud()
	ui.render_quest()

# =========================================================== placement
func can_place(type: String, x: int, y: int) -> bool:
	var d: Dictionary = Defs.B[type]
	for j in d.h:
		for i in d.w:
			var tx: int = x + i
			var ty: int = y + j
			if not _inb(tx, ty):
				return false
			var t: int = S.tiles[ty * W + tx]
			if t == 1 or t == 4:
				return false
			if bld_at[ty * W + tx] != 0:
				return false
			var nid := node_at[ty * W + tx]
			if nid != 0:
				var nd = NODES.get(nid)
				if nd != null and nd.type == "rock":
					return false
	var dx: int = x + int(d.w) / 2
	var dy: int = y + int(d.h)
	if not _inb(dx, dy):
		return false
	if S.tiles[dy * W + dx] == 1 or bld_at[dy * W + dx] != 0 or not reachable(dx, dy):
		return false
	for b in S.buildings:
		var dd := door(b)
		if dd.x >= x and dd.x < x + d.w and dd.y >= y and dd.y < y + d.h:
			return false
	if d.get("dock", false):
		var water := 0
		for j in d.h:
			for i in d.w:
				for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + i + o.x
					var ny: int = y + j + o.y
					if _inb(nx, ny) and S.tiles[ny * W + nx] == 1:
						water += 1
		if water < 2:
			return false
	return true

func is_locked(t: String) -> bool:
	var d: Dictionary = Defs.B[t]
	if t == "castle":
		for b in S.buildings:
			if b.type == "castle":
				return true
	for r in d.get("req", []):
		if count_done(r) == 0:
			return true
	return false

func start_placing(t: String) -> void:
	placing = t
	var d: Dictionary = Defs.B[t]
	ghost = Vector2i(int(floor(world3d.focus.x / T - d.w * 0.5)), int(floor(world3d.focus.y / T - d.h * 0.5)))
	sel = {}
	ui.close_info()
	ui.set_placing(true, d.name)

func stop_placing() -> void:
	placing = ""
	ui.set_placing(false, "")

func move_ghost(w: Vector2) -> void:
	var d: Dictionary = Defs.B[placing]
	ghost = Vector2i(int(floor(w.x / T)) - int(d.w) / 2, int(floor(w.y / T)) - int(d.h) / 2)

func confirm_place() -> bool:
	if placing == "":
		return false
	var d: Dictionary = Defs.B[placing]
	var x := ghost.x
	var y := ghost.y
	if not can_place(placing, x, y):
		ui.toast("Can't build there. Drag the blueprint to a green spot.", "bad")
		return false
	for j in d.h:
		for i in d.w:
			var id := node_at[(y + j) * W + x + i]
			if id != 0:
				var n = NODES.get(id)
				if n != null:
					remove_node(n)
	var b := {"id": S.nid, "type": placing, "x": x, "y": y, "done": false, "prog": 0.0, "have": {}, "pending": {}, "cost": cost_of(placing)}
	S.nid += 1
	S.buildings.append(b)
	BLDS[b.id] = b
	rebuild_grids()
	ui.toast("Blueprint placed! Drag villagers onto it to build.", "good")
	stop_placing()
	sel = {"b": b}
	ui.show_info(sel)
	save_game()
	return true

func cancel_blueprint(b: Dictionary) -> void:
	if b.done:
		return
	for k in b.have:
		S.res[k] += int(b.have[k])
	for v in S.villagers:
		var cr = v.carry
		if cr != null and int(cr.get("site", 0)) == b.id:
			cr.site = 0
		if int(v.job.get("b", 0)) == b.id:
			set_idle(v)
			if v.state != "sleep" and v.state != "held":
				v.state = "think"
	S.buildings.erase(b)
	BLDS.erase(b.id)
	rebuild_grids()
	sel = {}
	ui.close_info()
	ui.update_hud(true)
	ui.build_tray()
	ui.toast("Blueprint removed. Materials returned.")

# =========================================================== drop targets
func building_at_world(w: Vector2):
	var tx := int(floor(w.x / T))
	var ty := int(floor(w.y / T))
	for yy in [ty, ty + 1, ty + 2]:
		if _inb(tx, yy):
			var id := bld_at[yy * W + tx]
			if id != 0:
				return BLDS.get(id)
	return null

func node_at_world(w: Vector2):
	var tx := int(floor(w.x / T))
	var ty := int(floor(w.y / T))
	var best = null
	var bd := 1e9
	for dy in range(0, 2):
		for dx in range(-1, 2):
			var x := tx + dx
			var y := ty + dy
			if not _inb(x, y):
				continue
			var id := node_at[y * W + x]
			if id == 0:
				continue
			var n = NODES.get(id)
			if n == null:
				continue
			var d := Vector2(n.x * T + T * 0.5 - w.x, n.y * T + T * 0.4 - w.y).length()
			if d < bd and d < T * 0.95:
				bd = d
				best = n
	return best

func body_at_world(w: Vector2):
	var best = null
	var bd := 22.0
	for b in S.bodies:
		var d := Vector2(b.x - w.x, b.y - 4 - w.y).length()
		if d < bd:
			bd = d
			best = b
	return best

func resolve_target(w: Vector2, v) -> Dictionary:
	if v != null and is_child(v):
		return {"kind": "none", "label": "Too young to work. Set down", "ok": false}
	var body = body_at_world(w)
	if body != null:
		return {"kind": "bury", "body": body, "label": "Bury " + str(body.name), "hl": {"c": Vector2(body.x, body.y - 3), "r": 16.0}}
	var b = building_at_world(w)
	if b != null:
		var d: Dictionary = Defs.B[b.type]
		var hl := {"rect": Rect2(b.x * T, b.y * T, d.w * T, d.h * T)}
		if not b.done:
			return {"kind": "build", "b": b, "label": "Build " + d.name.to_lower(), "hl": hl}
		if d.get("guard", false):
			var ng := workers_at(b, v)
			if ng >= int(d.max):
				return {"kind": "none", "label": d.name + " is fully manned", "ok": false, "hl": hl}
			return {"kind": "guard", "b": b, "label": "Stand guard as a knight (%d/%d)" % [ng + 1, int(d.max)], "hl": hl}
		if d.has("craft") or d.get("farm", false):
			var n := workers_at(b, v)
			if n >= int(d.max):
				return {"kind": "none", "label": d.name + " is full", "ok": false, "hl": hl}
			var lbl: String = ("Farm" if d.get("farm", false) else "Work at " + d.name.to_lower()) + " (%d/%d)" % [n + 1, int(d.max)]
			return {"kind": "farm" if d.get("farm", false) else "craft", "b": b, "label": lbl, "hl": hl}
		return {"kind": "none", "b": b, "label": "Take a break", "hl": hl}
	var dr = deer_at_world(w)
	if dr != null:
		return {"kind": "hunt", "deer": dr, "label": "Hunt deer", "hl": {"c": Vector2(dr.x, dr.y), "r": 20.0}}
	var n = node_at_world(w)
	if n != null:
		var hl := {"c": Vector2(n.x * T + T * 0.5, n.y * T + T * 0.4), "r": 18.0}
		match n.type:
			"tree":
				return {"kind": "wood", "n": n, "label": "Chop wood" if int(n.stage) == 2 else "Chop wood (sapling)", "hl": hl}
			"rock":
				return {"kind": "stone", "n": n, "label": "Mine stone", "hl": hl}
			_:
				return {"kind": "berry", "n": n, "label": "Pick berries" if int(n.amt) > 0 else "Pick berries (regrowing)", "hl": hl}
	var tx := int(floor(w.x / T))
	var ty := int(floor(w.y / T))
	if _inb(tx, ty) and S.tiles[ty * W + tx] == 1:
		for r in range(1, 3):
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var x := tx + dx
					var y := ty + dy
					if walkable(x, y) and reachable(x, y):
						return {"kind": "fish", "wx": tx, "wy": ty, "s": Vector2i(x, y), "label": "Go fishing",
							"hl": {"c": Vector2(tx * T + T * 0.5, ty * T + T * 0.5), "r": 14.0}}
		return {"kind": "none", "label": "Too far from shore", "ok": false}
	return {"kind": "none", "label": "Set down here"}

func drop_villager(v: Dictionary, w: Vector2) -> void:
	var tg := resolve_target(w, v)
	var tx := int(floor(w.x / T))
	var ty := int(floor(w.y / T))
	var spot = Vector2i(tx, ty) if (walkable(tx, ty) and reachable(tx, ty)) else nearest_walkable(tx, ty, 10)
	if spot == null:
		spot = door(S.buildings[0])
	if spot == Vector2i(tx, ty):
		v.x = clampf(w.x, tx * T + 4, tx * T + T - 4)
		v.y = clampf(w.y, ty * T + 4, ty * T + T - 4)
	else:
		v.x = spot.x * T + T * 0.5
		v.y = spot.y * T + T * 0.5
	var job := {"t": "none"}
	match tg.kind:
		"build": job = {"t": "build", "b": tg.b.id}
		"craft": job = {"t": "craft", "b": tg.b.id}
		"farm": job = {"t": "farm", "b": tg.b.id}
		"guard": job = {"t": "guard", "b": tg.b.id}
		"bury": job = {"t": "bury", "body": int(tg.body.id)}
		"wood", "stone", "berry": job = {"t": tg.kind, "node": tg.n.id, "ax": tg.n.x, "ay": tg.n.y}
		"fish": job = {"t": "fish", "wx": tg.wx, "wy": tg.wy, "sx": tg.s.x, "sy": tg.s.y}
		"hunt": job = {"t": "hunt", "deer": int(tg.deer.id)}
	if is_child(v):
		job = {"t": "child"}
	assign(v, job)
	if job.t == "none" or job.t == "child":
		wait(v, randf_range(2, 4))
		if tg.get("ok", true) == false:
			say(v, tg.label)
	else:
		var lines := {"wood": "To the woods!", "stone": "To the quarry!", "berry": "Off foraging!", "fish": "Gone fishing!",
			"build": "To the building site!", "craft": "To work!", "farm": "To the fields!", "guard": "For the Crown!", "bury": "Rest now, friend.", "child": "Wheee!", "hunt": "Happy hunting!"}
		say(v, lines[job.t], 2.2)
	select_villager(v)

# =========================================================== input
func screen_to_world(p: Vector2) -> Vector2:
	return world3d.screen_to_world(p)

func hit_villager(w: Vector2):
	var tap: Vector2 = world3d.world_to_screen(w, 0.0)
	var best = null
	var bd := 52.0
	for v in S.villagers:
		if v.state == "sleep":
			continue
		var feet: Vector2 = world3d.world_to_screen(Vector2(v.x, v.y), 0.0)
		var mid: Vector2 = world3d.world_to_screen(Vector2(v.x, v.y), 0.3 if not is_child(v) else 0.18)
		var d := minf(tap.distance_to(mid), tap.distance_to(feet) + 6.0)
		if d < bd:
			bd = d
			best = v
	return best

func clamp_cam() -> void:
	world3d.clamp_focus()

func zoom_at(screen: Vector2, f: float) -> void:
	world3d.zoom_at(screen, f)

func cancel_drag() -> void:
	if held != null:
		var v: Dictionary = held
		held = null
		hover = null
		v.state = "think"
	drag = {}
	touches.clear()
	ui.hold_label(false, "", Vector2.ZERO, true)

func _unhandled_input(e: InputEvent) -> void:
	if S.is_empty() or modal:
		return
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_at(e.position, 1.1)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_at(e.position, 1.0 / 1.1)
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_touch_down(e.index, e.position)
		else:
			_touch_up(e.index, e.position, e.canceled)
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag:
		_touch_move(e.index, e.position)
		get_viewport().set_input_as_handled()
	elif e is InputEventMagnifyGesture:
		zoom_at(e.position, e.factor)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_SPACE: set_speed(0 if int(S.speed) > 0 else 1)
			KEY_1: set_speed(1)
			KEY_2: set_speed(2)
			KEY_3, KEY_4: set_speed(4)
			KEY_B: ui.toggle_tray()
			KEY_ESCAPE:
				if placing != "":
					stop_placing()
				ui.close_info()
				ui.hide_tray()

func _input(e: InputEvent) -> void:
	# Once a finger started on the map, keep its drags/releases even if it slides over a button.
	if S.is_empty() or modal:
		return
	if (e is InputEventScreenDrag or (e is InputEventScreenTouch and not e.pressed)) and touches.has(e.index):
		if e is InputEventScreenDrag:
			_touch_move(e.index, e.position)
		else:
			_touch_up(e.index, e.position, e.canceled)
		get_viewport().set_input_as_handled()

func _touch_down(idx: int, pos: Vector2) -> void:
	if held != null and touches.is_empty():
		cancel_drag()
	touches[idx] = pos
	if touches.size() == 2 and drag.get("mode", "") != "hold":
		var ps: Array = touches.values()
		drag = {"mode": "pinch", "d0": maxf(10.0, (ps[0] as Vector2).distance_to(ps[1])), "z0": float(world3d.zoom)}
		return
	if touches.size() > 1:
		return
	pointer_screen = pos
	pointer_world = screen_to_world(pos)
	if placing != "":
		drag = {"mode": "ghost", "id": idx}
		move_ghost(pointer_world)
		return
	fling = Vector2.ZERO
	var v = hit_villager(pointer_world)
	if v != null:
		# Don't disturb them yet: a tap selects, only a real drag picks them up.
		drag = {"mode": "press_v", "id": idx, "v": v, "start": pos}
		return
	drag = {"mode": "pan", "id": idx, "moved": 0.0, "last": pos, "t": Time.get_ticks_msec(), "vel": Vector2.ZERO}

func _begin_hold(v: Dictionary, idx: int) -> void:
	follow_v = null
	held = v
	v.state = "held"
	v.path = []
	v.work = ""
	drag = {"mode": "hold", "id": idx}
	hover = resolve_target(pointer_world, v)
	sel = {}
	ui.close_info()
	ui.close_vbar()
	ui.hide_tray()

func _touch_move(idx: int, pos: Vector2) -> void:
	if touches.has(idx):
		touches[idx] = pos
	var mode: String = drag.get("mode", "")
	if mode == "pinch":
		if touches.size() >= 2:
			var ps: Array = touches.values()
			var d: float = (ps[0] - ps[1]).length()
			var mid: Vector2 = (ps[0] + ps[1]) * 0.5
			var target: float = drag.z0 * d / drag.d0
			zoom_at(mid, target / float(world3d.zoom))
		return
	if drag.get("id", -1) != idx:
		return
	pointer_screen = pos
	pointer_world = screen_to_world(pos)
	match mode:
		"press_v":
			if pos.distance_to(drag.start) > 16.0 and S.villagers.has(drag.v) and drag.v.state != "sleep":
				_begin_hold(drag.v, idx)
		"hold":
			hover = resolve_target(pointer_world, held)
		"ghost":
			move_ghost(pointer_world)
		"pan":
			var dv: Vector2 = pos - drag.last
			drag.last = pos
			drag.moved += dv.length()
			if drag.moved > 8.0:
				follow_v = null
				world3d.pan_screen(dv)
				var now_ms: int = Time.get_ticks_msec()
				var dtm := maxf(1.0, float(now_ms - int(drag.t))) / 1000.0
				drag.vel = (drag.vel as Vector2).lerp(dv / dtm, 0.35)
				drag.t = now_ms

func _touch_up(idx: int, pos: Vector2, canceled: bool) -> void:
	touches.erase(idx)
	var mode: String = drag.get("mode", "")
	if mode == "pinch":
		if touches.size() < 2:
			drag = {}
		return
	if drag.get("id", -1) != idx:
		return
	match mode:
		"hold":
			var v = held
			held = null
			hover = null
			drag = {}
			ui.hold_label(false, "", Vector2.ZERO, true)
			if v != null and S.villagers.has(v):
				if canceled:
					v.state = "think"
				else:
					drop_villager(v, screen_to_world(pos) + Vector2(0, 4))
		"ghost":
			drag = {}
		"press_v":
			var pv = drag.v
			drag = {}
			if not canceled and pv != null and S.villagers.has(pv):
				select_villager(pv)
		"pan":
			var moved: float = drag.moved
			var since: int = Time.get_ticks_msec() - int(drag.t)
			if moved > 10.0 and since < 90:
				fling = drag.vel
			drag = {}
			if moved < 10.0 and not canceled:
				_tap(screen_to_world(pos))

func select_villager(v: Dictionary) -> void:
	sel = {"v": v}
	ui.close_info()
	ui.show_vbar(v)

func cycle_villager(step: int) -> void:
	var list: Array = S.villagers.filter(func(o): return o.state != "sleep")
	if list.is_empty():
		return
	var cur = sel.get("v")
	var i: int = list.find(cur)
	var nv: Dictionary = list[posmod(i + step, list.size())]
	select_villager(nv)
	world3d.focus = Vector2(nv.x, nv.y)
	world3d.clamp_focus()

func toggle_follow(v: Dictionary) -> void:
	follow_v = null if follow_v == v else v

func activity_of(v: Dictionary) -> Dictionary:
	# what the villager is doing right now, plus a 0..1 progress (or -1)
	var j: Dictionary = v.job
	var cr = v.carry
	match String(v.state):
		"sleep":
			return {"text": "Asleep", "p": -1.0}
		"held":
			return {"text": "Being carried by your hand", "p": -1.0}
		"work":
			var t0: float = float(v.get("t0", 0.0))
			var p: float = clampf(1.0 - float(v.t) / t0, 0.0, 1.0) if t0 > 0.0 else -1.0
			var w: String = v.work
			var txt: String = {"chop": "Chopping a tree", "mine": "Quarrying stone", "pick": "Picking berries", "fish": "Fishing",
				"plant": "Sowing seed", "tend": "Tending the crops", "harvest": "Reaping the wheat", "dig": "Digging a grave",
				"lift": "Lifting the body", "shoot": "Drawing the bow"}.get(w, "Working")
			if w == "craft":
				var b = BLDS.get(int(j.get("b", 0)))
				var ct: String = b.type if b != null else ""
				txt = {"mill": "Sawing planks", "mason": "Cutting stone blocks", "gristmill": "Grinding flour",
					"bakery": "Baking bread", "smokehouse": "Smoking venison into jerky"}.get(ct, "Working")
			return {"text": txt, "p": p}
		"construct":
			var b = BLDS.get(int(j.get("b", 0)))
			if b != null:
				return {"text": "Building the %s" % Defs.B[b.type].name.to_lower(), "p": float(b.get("prog", 0.0))}
		"walk":
			var task: String = v.task
			match task:
				"deposit":
					if cr != null:
						return {"text": "Hauling %d %s to storage" % [int(cr.n), Defs.RESNAME.get(cr.type, cr.type)], "p": -1.0}
				"deliver":
					if cr != null:
						return {"text": "Delivering %d %s to the site" % [int(cr.n), Defs.RESNAME.get(cr.type, cr.type)], "p": -1.0}
				"inter":
					return {"text": "Carrying the body to the graveyard", "p": -1.0}
			var walk_txt: String = {"gather": "Heading to work", "take": "Fetching building materials", "construct": "Going to build",
				"farm": "Walking to the field", "fish": "Walking to the shore", "home": "Going home for the night", "patrol": "On patrol",
				"wander": "Strolling about", "lift": "Going to the body", "craft": "Going to the workshop", "stalk": "Stalking a deer"}.get(task, "Walking")
			return {"text": walk_txt, "p": -1.0}
	var bb = v.bubble
	if bb != null:
		return {"text": "\"%s\"" % bb.text, "p": -1.0}
	return {"text": "Taking a breather", "p": -1.0}

func _tap(w: Vector2) -> void:
	if sel.has("v"):
		# Tapping anywhere else dismisses the villager bar.
		sel = {}
		follow_v = null
		ui.close_vbar()
	var bd = body_at_world(w)
	if bd != null:
		sel = {"body": bd}
		ui.show_info(sel)
		return
	var v = hit_villager(w)
	if v != null:
		select_villager(v)
		return
	var dr = deer_at_world(w)
	if dr != null:
		sel = {"deer": dr}
		ui.show_info(sel)
		return
	var b = building_at_world(w)
	if b != null:
		if b.type == "dock" and b.done and S.trader.present:
			ui.show_trade()
			return
		sel = {"b": b}
		ui.show_info(sel)
		return
	var n = node_at_world(w)
	if n != null:
		sel = {"n": n}
		ui.show_info(sel)
		return
	sel = {}
	ui.close_info()
	ui.hide_tray()

func set_speed(s: int) -> void:
	if not shop.can_speed(s) and not autotest:
		ui.set_speed_pressed(int(S.speed))
		ui.show_speed_offer(s)
		return
	S.speed = s
	ui.set_speed_pressed(s)

func grant_settlers(n: int) -> void:
	var d := door(S.buildings[0])
	for i in n:
		var v := spawn_villager(d.x * T + T * 0.5 + randf_range(-12, 12), d.y * T + T * 0.5 + randf_range(0, 10))
		say(v, "Reporting for duty!", 3)
	ui.update_hud(true)

func instant_build(b: Dictionary) -> void:
	if b.done or b.type == "castle":
		return
	shop.show_rewarded("instant_build", func(ok):
		if ok and S.buildings.has(b) and not b.done:
			b.have = bcost(b).duplicate()
			complete_building(b)
			ui.toast("Extra hands finished the %s!" % Defs.B[b.type].name.to_lower(), "good"))

func summon_trader() -> void:
	var dk = dock_building()
	if dk == null or S.trader.present:
		return
	shop.show_rewarded("trader", func(ok):
		if ok:
			_trader_arrive(dk))

func after_title() -> void:
	# popups shown when entering the game: offline earnings, then daily reward
	popup_queue.clear()
	var away := 0.0
	if S.has("saved_at"):
		away = shop.now() - float(S.saved_at)
	var earn: Dictionary = shop.offline_earnings(away)
	if not earn.is_empty():
		popup_queue.append({"kind": "offline", "earn": earn, "secs": away})
	S.saved_at = shop.now()
	if shop.daily_ready():
		popup_queue.append({"kind": "daily"})
	shop.ensure_tasks()
	next_popup()

func next_popup() -> void:
	if popup_queue.is_empty():
		modal = false
		return
	modal = true
	var p: Dictionary = popup_queue.pop_front()
	match String(p.kind):
		"offline": ui.show_offline(p.earn, float(p.secs))
		"daily": ui.show_daily()

func collect_offline(earn: Dictionary, doubled: bool) -> void:
	for k in earn:
		S.res[k] = int(S.res[k]) + int(earn[k]) * (2 if doubled else 1)
	ui.update_hud(true)

# =========================================================== particles
func burst(p: Vector2, col: Color, n: int) -> void:
	for i in n:
		parts.append({"p": p, "v": Vector2(randf_range(-40, 40), randf_range(-70, -10)), "g": 140.0, "life": randf_range(0.4, 0.9), "max": 0.9, "col": col, "s": randf_range(1.5, 3.2)})

func sparkle(p: Vector2, col: Color, n: int) -> void:
	for i in n:
		parts.append({"p": p, "v": Vector2(randf_range(-20, 20), randf_range(-40, -10)), "g": 20.0, "life": randf_range(0.3, 0.7), "max": 0.7, "col": col, "s": 2.0})

func splash(p: Vector2) -> void:
	for i in 10:
		parts.append({"p": p, "v": Vector2(randf_range(-30, 30), randf_range(-60, -20)), "g": 150.0, "life": 0.6, "max": 0.6, "col": Color("cfeeff"), "s": 2.0})
	ripple(p)

func ripple(p: Vector2) -> void:
	parts.append({"p": p, "ring": true, "life": 1.2, "max": 1.2})

func float_text(p: Vector2, s: String, col: Color) -> void:
	floats.append({"p": p, "o": p, "text": s, "col": col, "life": 1.4})

func step_parts(dt: float) -> void:
	for p in parts:
		p.life -= dt
		if not p.get("ring", false):
			p.v.y += p.g * dt
			p.p += p.v * dt
	parts = parts.filter(func(p): return p.life > 0.0)
	if parts.size() > 600:
		parts = parts.slice(parts.size() - 600)
	for f in floats:
		f.life -= dt
		f.p.y -= 18.0 * dt
	floats = floats.filter(func(f): return f.life > 0.0)

# =========================================================== frame
func _process(delta: float) -> void:
	if S.is_empty():
		return
	var dt := minf(0.1, delta)
	anim += dt
	if not modal and int(S.speed) > 0:
		var g: float = dt * int(S.speed)
		while g > 0.0:
			var st := minf(g, 0.05)
			sim(st)
			g -= st
	step_parts(dt)
	for c in clouds:
		c.x += c.v * dt
		if c.x > W * T + 200:
			c.x = -200.0
			c.y = randf() * H * T
	for n in S.nodes:
		if n.get("shake", 0.0) > 0.0:
			n.shake = maxf(0.0, n.shake - dt)
	if held != null:
		var vs := get_viewport_rect().size
		var m := 70.0
		var dv := Vector2.ZERO
		if pointer_screen.x < m: dv.x = -1
		elif pointer_screen.x > vs.x - m: dv.x = 1
		if pointer_screen.y < m + 60: dv.y = -1
		elif pointer_screen.y > vs.y - m: dv.y = 1
		if dv != Vector2.ZERO:
			world3d.pan_screen(-dv * 520.0 * dt)
			pointer_world = screen_to_world(pointer_screen)
			hover = resolve_target(pointer_world, held)
		if hover != null:
			ui.hold_label(true, hover.label, pointer_screen, hover.get("ok", true))
	if int(S.speed) > 1 and not shop.can_speed(int(S.speed)) and not autotest:
		S.speed = 1
		ui.set_speed_pressed(1)
		ui.toast("Your fast-speed boost ran out.")
	q_timer += dt
	if q_timer > 0.4:
		q_timer = 0.0
		for t in shop.check_tasks():
			ui.toast("Daily task done: " + t, "good")
		check_quest()
		ui.update_hud()
		if not sel.is_empty() and not sel.has("v"):
			ui.show_info(sel)
	save_timer += dt
	if save_timer > 20.0:
		save_timer = 0.0
		save_game()
	if fling.length() > 20.0 and drag.is_empty():
		world3d.pan_screen(fling * dt)
		fling *= exp(-5.0 * dt)
	else:
		fling = Vector2.ZERO
	if follow_v != null:
		if S.villagers.has(follow_v) and follow_v.state != "sleep":
			var tgt := Vector2(follow_v.x, follow_v.y)
			world3d.focus = world3d.focus.lerp(tgt, 1.0 - exp(-4.0 * dt))
			world3d.clamp_focus()
		else:
			follow_v = null
	ui.update_vbar()
	world3d.sync(delta)
	overlay.queue_redraw()

# =========================================================== overlay (screen-space, over the 3D world)
const BADGE := {"wood": ["icon", "wood"], "stone": ["icon", "stone"], "berry": ["icon", "food"], "fish": ["art", "fish"],
	"farm": ["art", "seed"], "build": ["art", "hammer"], "guard": ["art", "sword"], "bury": ["icon", "grave"],
	"craft": ["icon", "plank"], "none": ["text", "zz"], "child": ["text", "~"], "hunt": ["icon", "meat"]}

func _job_badge(pt, c: Vector2, v: Dictionary, selected: bool) -> void:
	var jt: String = v.job.t
	if v.state == "held":
		return
	var r := 21.0 if not selected else 25.0
	pt.set_base(Transform2D.IDENTITY)
	var ring := Color("f2d27a") if selected else Color("2a1a0e")
	pt.circ(c, r + 2.5, ring)
	pt.circ(c, r, Color(Defs.JOBCOL.get(jt, "c9bca0")).lightened(0.15))
	var spec: Array = BADGE.get(jt, ["text", "?"])
	var kind: String = spec[1]
	if jt == "craft":
		var b = BLDS.get(int(v.job.get("b", 0)))
		var ct: String = b.type if b != null else "mill"
		kind = {"mason": "brick", "gristmill": "flour", "bakery": "food", "smokehouse": "meat"}.get(ct, "plank")
	var sz := Vector2(r, r) * 1.5
	match String(spec[0]):
		"icon":
			pt.set_base(Transform2D(0.0, Vector2.ONE, 0.0, c - sz * 0.5))
			pt.icon(kind, sz)
		"art":
			pt.set_base(Transform2D(0.0, Vector2.ONE, 0.0, c - sz * 0.5))
			pt.event_art(kind, sz)
		_:
			pt.text(c + Vector2(0, 7), kind, 20, Color("2a1a0e"))
	pt.set_base(Transform2D.IDENTITY)
	# little progress arc while working
	var act: Dictionary = activity_of(v)
	if float(act.p) >= 0.0:
		pt.ci.draw_arc(c, r + 5.5, -PI / 2, -PI / 2 + TAU * float(act.p), 32, Color("8fd16a"), 4.0, true)

func _draw_overlay(ci: CanvasItem) -> void:
	if S.is_empty() or world3d == null:
		return
	var pt := Painter.new(ci, font)
	var k := 1.9
	pt.set_base(Transform2D(0.0, Vector2(k, k), 0.0, Vector2.ZERO))
	var vs := get_viewport_rect().size
	for v in S.villagers:
		if v.state == "sleep" or v == held:
			continue
		var h := 0.75 if not is_child(v) else 0.5
		var sp: Vector2 = world3d.world_to_screen(Vector2(v.x, v.y), h)
		if sp.x < -50 or sp.y < -50 or sp.x > vs.x + 50 or sp.y > vs.y + 50:
			continue
		if float(world3d.zoom) >= 0.55:
			var bp: Vector2 = world3d.world_to_screen(Vector2(v.x, v.y), h + 0.55)
			_job_badge(pt, bp, v, sel.get("v") == v)
			pt.set_base(Transform2D(0.0, Vector2(k, k), 0.0, Vector2.ZERO))
		var bb = v.bubble
		if bb != null:
			pt.bubble(sp / k + Vector2(0, -16), bb.text)
		elif request_of(v) != null:
			var c := sp / k + Vector2(0, -10 + sin(anim * 4.0) * 1.5)
			pt.circ(c, 6.5, Color("2a1a0e"))
			pt.circ(c, 5.6, Color("e0b545"))
			pt.text(c + Vector2(0, 4), "!", 11, Color("4a2412"))
	for f in floats:
		var col: Color = f.col
		col.a = clampf(f.life, 0, 1)
		var o: Vector2 = f.get("o", f.p)
		var sp2: Vector2 = world3d.world_to_screen(Vector2(o.x, o.y + 30.0), 0.9) + Vector2(0, (f.p.y - o.y) * 1.4)
		pt.text(sp2 / k, f.text, 13, col, true, 4, Color(0.18, 0.1, 0.04, 0.85 * col.a))
	if int(S.quest) == 0 and held == null:
		for v in S.villagers:
			if v.state == "sleep":
				continue
			var sp3: Vector2 = world3d.world_to_screen(Vector2(v.x, v.y), 0.3)
			var a := 0.6 + 0.4 * sin(anim * 5.0)
			pt.set_base(Transform2D.IDENTITY)
			ci.draw_arc(sp3, 34.0, 0, TAU, 40, Color(1, 0.9, 0.5, a), 4.0, true)
			pt.set_base(Transform2D(0.0, Vector2(k, k), 0.0, Vector2.ZERO))
			break
	pt.set_base(Transform2D.IDENTITY)
	if held != null:
		pt.hand(pointer_screen + Vector2(-10, -14), 2.2)

# =========================================================== save / load
func serialize() -> Dictionary:
	var o := {}
	for k in S:
		if k in ["tiles", "nodes", "buildings", "villagers"]:
			continue
		o[k] = S[k]
	var ts := ""
	for i in S.tiles.size():
		ts += str(S.tiles[i])
	o.tiles = ts
	o.saved_at = shop.now() if shop != null else 0.0
	o.nodes = []
	for n in S.nodes:
		var c: Dictionary = n.duplicate(true)
		c.erase("shake")
		o.nodes.append(c)
	o.buildings = []
	for b in S.buildings:
		var c: Dictionary = b.duplicate(true)
		c.erase("busy")
		c.pending = {}
		o.buildings.append(c)
	o.villagers = []
	for v in S.villagers:
		o.villagers.append({"id": v.id, "name": v.name, "x": v.x, "y": v.y, "job": v.job.duplicate(true),
			"carry": v.carry.duplicate(true) if v.carry != null else null, "skin": v.skin, "hair": v.hair, "hs": v.hs,
			"ox": v.ox, "oy": v.oy, "sick": v.sick, "sick_die": v.get("sick_die", false), "face": v.face, "home": v.get("home", 0),
			"age": v.get("age", 25.0), "sex": v.get("sex", "m"), "partner": v.get("partner", 0), "inspired": v.get("inspired", 0.0)})
	return o

func _int_keys(d: Dictionary, keys: Array) -> void:
	for k in keys:
		if d.has(k) and d[k] != null:
			d[k] = int(d[k])

func deserialize(o: Dictionary) -> bool:
	if not int(o.get("v", 0)) in [1, 2] or typeof(o.get("tiles")) != TYPE_STRING or String(o.tiles).length() != W * H:
		return false
	var tiles := PackedByteArray()
	tiles.resize(W * H)
	var ts: String = o.tiles
	for i in W * H:
		tiles[i] = ts.unicode_at(i) - 48
	o.tiles = tiles
	_int_keys(o, ["seed", "nid", "hungry", "quest", "fence", "speed", "day", "land", "deaths"])
	for k in ["bodies", "field_graves", "chronicle", "requests"]:
		if not o.has(k):
			o[k] = []
	if not o.res.has("gold"):
		o.res.gold = 10
	if not o.has("trader"):
		o.trader = {"present": false, "dock": 0, "t": 0.0, "next": 0.0, "prices": {}}
	o.trader.dock = int(o.trader.get("dock", 0))
	for k in ["next_request", "births", "trades", "last_season"]:
		if not o.has(k):
			o[k] = 0
	_int_keys(o, ["births", "trades", "last_season"])
	for r in o.requests:
		_int_keys(r, ["vid", "gold", "base", "target"])
	if int(o.get("v", 1)) < 2:
		# v2 added two goals (bread, hunting) after the wheat field.
		if int(o.get("quest", 0)) >= 7:
			o.quest = int(o.quest) + 2
		o.v = 2
	if not o.has("land"):
		o.land = 0
		o.land_name = Defs.LANDS[0]
	for bd in o.bodies:
		_int_keys(bd, ["id"])
	for k in o.res:
		o.res[k] = int(o.res[k])
	for k in o.st:
		o.st[k] = int(o.st[k])
	for n in o.nodes:
		_int_keys(n, ["id", "x", "y", "stage", "amt", "max"])
	for b in o.buildings:
		_int_keys(b, ["id", "x", "y", "crop", "graves"])
		if b.has("cost"):
			for k in b.cost:
				b.cost[k] = int(b.cost[k])
		for k in b.get("have", {}):
			b.have[k] = int(b.have[k])
	for v in o.villagers:
		_int_keys(v, ["id", "hs", "home", "partner"])
		if not v.has("age"):
			v.age = float(randi_range(19, 40))
			v.sex = "m" if randf() < 0.5 else "f"
		_int_keys(v.job, ["node", "b", "ax", "ay", "wx", "wy", "sx", "sy", "body"])
		if v.carry != null:
			_int_keys(v.carry, ["n", "site", "body"])
		v.merge({"state": "think", "task": "", "path": [], "t": 0.0, "bubble": null, "work": "", "walk": 0.0, "goal": Vector2i.ZERO, "take_type": ""})
	if o.buildings.is_empty():
		return false
	S = o
	Painter.biome = int(S.land) % 4
	after_load()
	_rebake_art()
	set_speed(maxi(1, int(S.speed)))
	var h := door(S.buildings[0])
	world3d.focus = Vector2(h.x * T, h.y * T)
	world3d.clamp_focus()
	return true

func save_game() -> void:
	if S.is_empty() or autotest:
		return
	var tmp := Defs.SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(serialize()))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(Defs.SAVE_PATH))

func _load_file() -> Dictionary:
	if not FileAccess.file_exists(Defs.SAVE_PATH):
		return {}
	var f := FileAccess.open(Defs.SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	return data if typeof(data) == TYPE_DICTIONARY else {}

func has_save() -> bool:
	return FileAccess.file_exists(Defs.SAVE_PATH)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if not S.is_empty():
			cancel_drag()
		save_game()
		if shop != null:
			pause_at = shop.now()
			shop.save_data()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if shop != null and pause_at > 0.0 and not S.is_empty() and not modal and shop.now() - pause_at > 120.0:
			S.saved_at = pause_at
			pause_at = 0.0
			after_title()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		save_game()

func continue_game() -> void:
	modal = false
	after_title()

func start_new_game() -> void:
	new_game()
	fit_zoom()
	modal = false
	save_game()
	after_title()

func _show_menu() -> void:
	save_game()
	modal = true
	cancel_drag()
	if placing != "":
		stop_placing()
	ui.show_title(true)

func _show_win_test() -> void:
	_show_win()

# =========================================================== automated test (godot --headless -- --autotest)
func _run_autotest() -> void:
	print("AUTOTEST: start")
	new_game()
	fit_zoom()
	modal = false
	await get_tree().process_frame
	world3d.sync(0.016)
	var vp := get_viewport_rect().size
	var grabbed := 0
	var tried := 0
	for v in S.villagers:
		var sp: Vector2 = world3d.world_to_screen(Vector2(v.x, v.y), 0.3)
		if sp.x < 0 or sp.y < 0 or sp.x > vp.x or sp.y > vp.y:
			continue
		tried += 1
		_touch_down(0, sp)
		_touch_move(0, sp + Vector2(30, 0))
		if held == v:
			grabbed += 1
		_touch_up(0, sp + Vector2(30, 0), true)
	print("AUTOTEST: 3D pick grabbed %d/%d on-screen villagers (viewport %s)" % [grabbed, tried, str(vp)])
	var trn = _nearest_node("tree")
	var vv: Dictionary = S.villagers[0]
	var vsp: Vector2 = world3d.world_to_screen(Vector2(vv.x, vv.y), 0.3)
	var tsp: Vector2 = world3d.world_to_screen(Vector2(trn.x * T + 16, trn.y * T + 24), 0.0)
	_touch_down(0, vsp)
	_touch_move(0, vsp + Vector2(25, 0))
	_touch_move(0, tsp)
	_touch_up(0, tsp, false)
	print("AUTOTEST: 3D drag-drop onto tree -> job=", vv.job.t, " screen ", vsp, " -> ", tsp)
	# a tap must NOT interrupt work
	_sim_seconds(6.0)
	var st0: String = vv.state
	var work0: String = vv.work
	var job0: String = vv.job.t
	vsp = world3d.world_to_screen(Vector2(vv.x, vv.y), 0.3)
	_touch_down(0, vsp)
	_touch_up(0, vsp + Vector2(3, 2), false)
	print("AUTOTEST: tap keeps working state %s->%s work %s->%s job %s->%s selected=%s vbar=%s" % [st0, vv.state, work0, vv.work, job0, vv.job.t, str(sel.get("v") == vv), str(ui.vbar.visible)])
	_tap(Vector2(-200, -200))
	print("AUTOTEST: tap away closes bar vbar=", ui.vbar.visible, " sel_empty=", sel.is_empty())
	var ct: Array = S.nodes.filter(func(n): return n.type == "tree" and int(n.stage) == 2)
	if not ct.is_empty():
		var tn: Dictionary = ct[0]
		var tid: int = int(tn.id)
		var chopper: Dictionary = S.villagers[0]
		for k in 3:
			chopper.job = {"t": "wood", "node": tid}
			chopper.work = "chop"
			finish_work(chopper)
		print("AUTOTEST: chopped tree gone=", not NODES.has(tid))
	print("AUTOTEST: activity=", activity_of(vv))
	select_villager(vv)
	ui.update_vbar()
	cycle_villager(1)
	print("AUTOTEST: cycle selected another=", sel.get("v") != vv)
	toggle_follow(sel.get("v"))
	world3d.focus = Vector2(100, 100)
	for i in 30:
		await get_tree().process_frame
	print("AUTOTEST: follow moved camera=", world3d.focus.distance_to(Vector2(100, 100)) > 50.0)
	follow_v = null
	ui.close_vbar()
	sel = {}
	# zoom all the way out: whole map should fit
	world3d.zoom_at(vp * 0.5, 0.01)
	var tl: Vector2 = world3d.screen_to_world(Vector2(0, vp.y * 0.5))
	var tr2: Vector2 = world3d.screen_to_world(Vector2(vp.x, vp.y * 0.5))
	print("AUTOTEST: min zoom=", world3d.zoom, " view width tiles=", (tr2.x - tl.x) / T, " map W=", W)
	world3d.zoom = 0.6
	world3d.focus = Vector2(28 * 32, 21 * 32)
	for k in 40:
		world3d.pan_screen(Vector2(0, 120))
	var top_y: float = world3d.focus.y / 32.0
	for k in 80:
		world3d.pan_screen(Vector2(0, -120))
	var bot_y: float = world3d.focus.y / 32.0
	for k in 40:
		world3d.pan_screen(Vector2(120, 0))
	var left_x: float = world3d.focus.x / 32.0
	print("AUTOTEST: free pan top_y=", top_y, " bottom_y=", bot_y, " left_x=", left_x, " ok=", top_y < 1.0 and bot_y > 41.0 and left_x < 1.0)
	world3d.focus = Vector2(28 * 32, 21 * 32)
	world3d.zoom = 1.7
	world3d.clamp_focus()
	var w0: Vector2 = world3d.screen_to_world(vp * 0.5)
	var back: Vector2 = world3d.world_to_screen(w0, world3d.ground_height(w0))
	print("AUTOTEST: center roundtrip err px=", back.distance_to(vp * 0.5))
	assign(vv, {"t": "none"})
	var water := 0
	var trees := 0
	var rocks := 0
	var bushes := 0
	for i in W * H:
		if S.tiles[i] == 1:
			water += 1
	for n in S.nodes:
		match n.type:
			"tree": trees += 1
			"rock": rocks += 1
			"bush": bushes += 1
	var reach_n := 0
	for i in W * H:
		reach_n += reach[i]
	print("AUTOTEST: map water=%d trees=%d rocks=%d bushes=%d reachable=%d" % [water, trees, rocks, bushes, reach_n])
	call_deferred("_autotest_body")

func _sim_seconds(sec: float) -> void:
	var g := sec
	while g > 0.0:
		var st := minf(g, 0.05)
		sim(st)
		g -= st
		step_parts(st)

func _nearest_node(type: String, need_reach: bool = true):
	var hall: Dictionary = S.buildings[0]
	var best = null
	var bd := 1e18
	for n in S.nodes:
		if n.type != type:
			continue
		if need_reach and stand_near(n.x, n.y, {"x": hall.x * T, "y": hall.y * T}) == null:
			continue
		var d := Vector2(n.x - hall.x, n.y - hall.y).length_squared()
		if d < bd:
			bd = d
			best = n
	return best

func _autotest_body() -> void:
	var vs: Array = S.villagers
	var tr = _nearest_node("tree")
	var rk = _nearest_node("rock")
	var bs = _nearest_node("bush")
	drop_villager(vs[0], Vector2(tr.x * T + T * 0.5, tr.y * T + T * 0.4))
	drop_villager(vs[1], Vector2(rk.x * T + T * 0.5, rk.y * T + T * 0.4))
	drop_villager(vs[2], Vector2(bs.x * T + T * 0.5, bs.y * T + T * 0.4))
	# find a water tile near land for fishing
	var hd := door(S.buildings[0])
	var fishw = null
	for r in range(1, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var x := hd.x + dx
				var y := hd.y + dy
				if fishw == null and _inb(x, y) and S.tiles[y * W + x] == 1:
					var tg := resolve_target(Vector2(x * T + 16, y * T + 16), vs[3])
					if tg.kind == "fish":
						fishw = Vector2(x * T + 16, y * T + 16)
		if fishw != null:
			break
	print("AUTOTEST: jobs ", vs.map(func(v): return v.job.t), " fish target ", fishw)
	if fishw != null:
		drop_villager(vs[3], fishw)
	_sim_seconds(120)
	print("AUTOTEST: after 120s res=", S.res, " st=", S.st, " quest=", S.quest)
	# place a house
	S.res.wood += 40
	S.res.stone += 40
	var placed := _autoplace("house")
	print("AUTOTEST: house placed=", placed)
	var bp = null
	for b in S.buildings:
		if not b.done:
			bp = b
	if bp != null:
		drop_villager(vs[3], Vector2((bp.x + 1) * T, (bp.y + 1) * T))
		drop_villager(vs[2], Vector2((bp.x + 1) * T, (bp.y + 1) * T))
	_sim_seconds(160)
	print("AUTOTEST: house done=", count_done("house"), " pop=", S.villagers.size(), " day=", S.day, " res=", S.res)
	# everything else with cheats
	for k in Defs.RES:
		S.res[k] += 200
	for t in ["farm", "mill", "mason", "store", "well"]:
		var ok := _autoplace(t)
		print("AUTOTEST: place ", t, " ", ok)
	var builders: Array = S.villagers.slice(0, mini(S.villagers.size(), 5))
	for b in S.buildings:
		if not b.done:
			for v in builders:
				drop_villager(v, Vector2((b.x + 0.5) * T, (b.y + 0.5) * T))
			_sim_seconds(70)
	print("AUTOTEST: built farm=%d mill=%d mason=%d store=%d well=%d" % [count_done("farm"), count_done("mill"), count_done("mason"), count_done("store"), count_done("well")])
	for b in S.buildings:
		if b.type in ["farm", "mill", "mason"] and b.done:
			for v in S.villagers.slice(0, 2):
				pass
	var vi := 0
	for b in S.buildings:
		if b.type in ["farm", "mill", "mason"] and b.done and vi + 1 < S.villagers.size():
			drop_villager(S.villagers[vi], Vector2((b.x + 1) * T, (b.y + 1) * T))
			drop_villager(S.villagers[vi + 1], Vector2((b.x + 1) * T, (b.y + 1) * T))
			vi += 2
	_sim_seconds(200)
	print("AUTOTEST: crafting st=", S.st, " jobs=", S.villagers.map(func(v): return v.job.t))
	# castle
	S.res.plank += 30
	S.res.brick += 30
	S.res.stone += 30
	var cok := _autoplace("castle")
	print("AUTOTEST: castle placed=", cok)
	for b in S.buildings:
		if b.type == "castle" and not b.done:
			for v in S.villagers.slice(0, mini(6, S.villagers.size())):
				drop_villager(v, Vector2((b.x + 1) * T, (b.y + 1) * T))
	_sim_seconds(260)
	print("AUTOTEST: castle done=", count_done("castle"), " won=", S.won)
	modal = false
	# ---- death & burial without a graveyard
	var victim: Dictionary = S.villagers[S.villagers.size() - 1]
	kill_villager(victim, "test-died")
	var bd0: Dictionary = S.bodies[0]
	var digger: Dictionary = S.villagers[0]
	drop_villager(digger, Vector2(bd0.x, bd0.y - 4))
	print("AUTOTEST: bury job=", digger.job)
	_sim_seconds(40)
	print("AUTOTEST: field burial bodies=", S.bodies.size(), " field_graves=", S.field_graves.size(), " digger job=", digger.job.t)
	# ---- graveyard burial
	S.res.wood += 20
	S.res.stone += 20
	print("AUTOTEST: graveyard placed=", _autoplace("graveyard"), " tower placed=", _autoplace("tower"))
	for b in S.buildings:
		if not b.done:
			for v in S.villagers.slice(0, 4):
				drop_villager(v, Vector2((b.x + 0.5) * T, (b.y + 0.5) * T))
			_sim_seconds(60)
	var gy = null
	var tw = null
	for b in S.buildings:
		if b.type == "graveyard" and b.done: gy = b
		if b.type == "tower" and b.done: tw = b
	print("AUTOTEST: graveyard done=", gy != null, " tower done=", tw != null)
	kill_villager(S.villagers[S.villagers.size() - 1], "test-died")
	var bd1: Dictionary = S.bodies[0]
	drop_villager(S.villagers[1], Vector2(bd1.x, bd1.y - 4))
	# re-drop the same digger onto the same body before lifting: keeps the job
	_sim_seconds(0.5)
	drop_villager(S.villagers[1], Vector2(bd1.x, bd1.y - 4))
	print("AUTOTEST: same-body redrop job=", S.villagers[1].job)
	_sim_seconds(60)
	print("AUTOTEST: graveyard burial bodies=", S.bodies.size(), " graves=", gy.get("graves", 0) if gy != null else -1)
	# body dropped when digger reassigned mid-carry
	kill_villager(S.villagers[S.villagers.size() - 1], "test-died")
	var bd2: Dictionary = S.bodies[0]
	var d2: Dictionary = S.villagers[2]
	drop_villager(d2, Vector2(bd2.x, bd2.y - 4))
	var ok_carry := false
	for i in 200:
		_sim_seconds(0.25)
		if d2.carry != null and d2.carry.type == "body":
			ok_carry = true
			break
	drop_villager(d2, Vector2(S.buildings[0].x * T, S.buildings[0].y * T + 120))
	print("AUTOTEST: carried=", ok_carry, " after reassign bodies=", S.bodies.size(), " carry=", d2.carry)
	# ---- knight
	if tw != null:
		drop_villager(S.villagers[3], Vector2((tw.x + 1) * T, (tw.y + 1) * T))
		_sim_seconds(10)
	print("AUTOTEST: guards=", guards())
	# ---- families: force a marriage + birth
	S.res.food += 300
	S.morale = 80.0
	for v in S.villagers:
		v.partner = 0
	S.villagers[0].sex = "m"; S.villagers[0].age = 25.0
	S.villagers[1].sex = "f"; S.villagers[1].age = 24.0
	var births0 := int(S.births)
	var cap_houses := 0
	while S.villagers.size() >= pop_cap() and cap_houses < 3:
		S.res.wood += 20; S.res.stone += 10
		_autoplace("house")
		for b in S.buildings.duplicate():
			if not b.done and b.type == "house":
				complete_building(b)
		cap_houses += 1
	for i in 12:
		_dawn_families()
	print("AUTOTEST: families births=%d (was %d) married=%s pop=%d cap=%d" % [S.births, births0, str(S.villagers.filter(func(o): return int(o.get("partner", 0)) != 0).size()), S.villagers.size(), pop_cap()])
	var kid = null
	for v in S.villagers:
		if is_child(v):
			kid = v
	if kid != null:
		var lbl := resolve_target(Vector2(kid.x, kid.y), kid)
		print("AUTOTEST: child drag label=", lbl.label, " job=", kid.job.t)
		for i in 9:
			_dawn_families()
		print("AUTOTEST: child grown=", not is_child(kid), " job=", kid.job.t, " alive=", S.villagers.has(kid))
	var old: Dictionary = S.villagers[2]
	old.age = 70.0
	var n_before: int = S.villagers.size()
	for i in 10:
		_dawn_families()
	print("AUTOTEST: elder alive=", S.villagers.has(old), " pop ", n_before, "->", S.villagers.size(), " bodies=", S.bodies.size())
	# ---- seasons
	var farm = null
	for b in S.buildings:
		if b.type == "farm" and b.done: farm = b
	S.clock = floor(S.clock / (DAY * 12)) * DAY * 12 + DAY * 9.2
	print("AUTOTEST: season idx=", season_idx(), " winter=", is_winter())
	if farm != null:
		farm.crop = 1; farm.grow = 0.2
	var w0: int = S.res.wood
	_sim_seconds(DAY * 1.0)
	print("AUTOTEST: winter farm grow=", farm.grow if farm != null else -1, " wood ", w0, "->", S.res.wood)
	S.clock = floor(S.clock / (DAY * 12)) * DAY * 12 + DAY * 12.2
	_sim_seconds(DAY * 0.5)
	print("AUTOTEST: spring season=", season_idx(), " farm grow=", farm.grow if farm != null else -1)
	# ---- requests
	S.requests = []
	S.next_request = 0.0
	_update_requests()
	print("AUTOTEST: request=", S.requests)
	if not S.requests.is_empty():
		var rq: Dictionary = S.requests[0]
		var g0: int = S.res.gold
		match String(rq.kind):
			"food": S.res.food = int(rq.target) + 5
			"wood": S.res.wood = int(rq.target) + 5
			"planks": S.st.plank = int(rq.base) + int(rq.target)
			"fish": S.st.fish = int(rq.base) + int(rq.target)
			"bread": S.st.bread = int(rq.base) + int(rq.target)
			"hunt": S.st.deer = int(rq.base) + int(rq.target)
			"bury": S.bodies.clear()
			_:
				var t2 := String(rq.kind)
				if t2 == "knight": t2 = "tower"
				if t2 == "field": t2 = "farm"
				S.res.wood += 40; S.res.stone += 40
				_autoplace(t2)
				for b in S.buildings.duplicate():
					if not b.done: complete_building(b)
				if String(rq.kind) == "knight":
					for b in S.buildings:
						if b.type == "tower" and b.done:
							drop_villager(S.villagers[3], Vector2((b.x + 1) * T, (b.y + 1) * T))
		_update_requests()
		print("AUTOTEST: request fulfilled=", S.requests.is_empty(), " gold ", g0, "->", S.res.gold)
	S.requests = []
	S.next_request = 0.0
	S.requests.append({"kind": "food", "vid": S.villagers[0].id, "text": "x", "gold": 10, "expires": S.clock - 1.0, "base": 0, "target": 999999})
	var m0: float = S.morale
	_update_requests()
	print("AUTOTEST: expired request removed=", S.requests.is_empty(), " morale ", m0, "->", S.morale)
	# ---- dock & trader
	S.res.wood += 40
	var dok := _autoplace("dock")
	for b in S.buildings.duplicate():
		if not b.done: complete_building(b)
	print("AUTOTEST: dock placed=", dok, " dock=", dock_building() != null)
	if dock_building() != null:
		S.trader.next = S.clock - 1.0
		S.clock = floor(S.clock / DAY) * DAY + DAY * 1.1
		_update_trader(0.1)
		print("AUTOTEST: trader present=", S.trader.present, " prices=", S.trader.prices)
		var gb: int = S.res.gold
		S.res.wood += 10
		print("AUTOTEST: sell wood -> '", trade("sell", "wood", 5), "' gold ", gb, "->", S.res.gold)
		S.res.gold += 100
		var pb: int = S.res.plank
		print("AUTOTEST: buy plank -> '", trade("buy", "plank", 5), "' plank ", pb, "->", S.res.plank)
		var popb: int = S.villagers.size()
		print("AUTOTEST: settlers -> '", trade("settlers", "", 0), "' pop ", popb, "->", S.villagers.size(), " trades=", S.trades)
		S.res.gold = 0
		print("AUTOTEST: broke buy -> '", trade("buy", "wood", 5), "'")
		_sim_seconds(DAY)
		print("AUTOTEST: trader after a day present=", S.trader.present)
	print("AUTOTEST: castle cost land0=", cost_of("castle"))
	# ---- monetization & retention
	shop.data = {"owned": {}, "boost_until": 0.0, "last_daily": "", "streak": 0, "last_inter": 0.0, "played": 0.0, "life": {}, "tasks_day": "", "tasks": [], "first_seen": shop.now()}
	print("AUTOTEST: speed locked=", not shop.can_speed(2), " 1x ok=", shop.can_speed(1))
	var gotad := [false]
	shop.show_rewarded("speed", func(ok): gotad[0] = ok)
	shop.add_boost(30)
	print("AUTOTEST: rewarded cb=", gotad[0], " boost min=", int(shop.boost_left() / 60.0), " speed ok=", shop.can_speed(4))
	shop.data.boost_until = 0.0
	var g1: int = S.res.gold
	shop.purchase("hv_gold_s", func(ok): pass)
	shop.purchase("hv_hourglass", func(ok): pass)
	var popm: int = S.villagers.size()
	shop.purchase("hv_starter", func(ok): pass)
	var again := [true]
	shop.purchase("hv_starter", func(ok): again[0] = ok)
	print("AUTOTEST: gold ", g1, "->", S.res.gold, " hourglass=", shop.can_speed(4), " starter pop ", popm, "->", S.villagers.size(), " starter twice=", again[0])
	print("AUTOTEST: daily ready=", shop.daily_ready(), " day=", shop.daily_day())
	var got: Dictionary = shop.claim_daily(true)
	print("AUTOTEST: daily got=", got, " ready after=", shop.daily_ready(), " streak=", shop.data.streak)
	shop.ensure_tasks()
	for t in shop.data.tasks:
		shop.count(t.kind, int(t.need))
	var gt: int = S.res.gold
	var done: Array = shop.check_tasks()
	print("AUTOTEST: tasks done=", done.size(), " gold ", gt, "->", S.res.gold, " recheck=", shop.check_tasks().size())
	S.villagers[0].job = {"t": "wood", "node": 0, "ax": 0, "ay": 0}
	S.villagers[1].job = {"t": "fish", "wx": 0, "wy": 0, "sx": 0, "sy": 0}
	S.villagers[2].job = {"t": "farm", "b": 0}
	print("AUTOTEST: offline 1h=", shop.offline_earnings(3600.0), " 10h capped=", shop.offline_earnings(36000.0), " 1min=", shop.offline_earnings(60.0))
	S.res.wood += 20; S.res.stone += 10
	_autoplace("house")
	var bpx = null
	for b in S.buildings:
		if not b.done: bpx = b
	if bpx != null:
		instant_build(bpx)
	print("AUTOTEST: instant build done=", bpx != null and bpx.done)
	S.trader.present = false
	summon_trader()
	print("AUTOTEST: summoned trader=", S.trader.present)
	shop.data.played = 99999.0
	shop.maybe_interstitial("t")
	var li: float = shop.data.last_inter
	shop.maybe_interstitial("t")
	print("AUTOTEST: interstitial rate-limited=", shop.data.last_inter == li)
	shop.data.owned["hv_noads"] = true
	shop.data.last_inter = 0.0
	shop.maybe_interstitial("t")
	print("AUTOTEST: no-ads skips interstitial=", shop.data.last_inter == 0.0)
	# save/load with a body on the ground
	var sd := serialize()
	var back0 = JSON.parse_string(JSON.stringify(sd))
	print("AUTOTEST: reload with body ok=", deserialize(back0), " bodies=", S.bodies.size(), " field_graves=", S.field_graves.size())
	modal = false
	# events: every choice
	for e in Defs.EVENTS:
		for i in 2:
			var ed: Dictionary = e.duplicate(true)
			ed.who = S.villagers[0].id
			for k in Defs.RES:
				S.res[k] += 20
			var out := event_outcome(ed, i)
			print("AUTOTEST: event ", e.id, "/", i, " -> ", out)
	trigger_event()
	modal = false
	# drop onto every kind of target, including invalid ones
	var v0: Dictionary = S.villagers[0]
	for tpos in [Vector2(-100, -100), Vector2(W * T + 50, H * T + 50), Vector2(5, 5), Vector2(W * T - 5, H * T - 5)]:
		drop_villager(v0, tpos)
	# hold then cancel
	_touch_down(0, get_viewport_rect().size * 0.5)
	_touch_move(0, get_viewport_rect().size * 0.5 + Vector2(40, 40))
	_touch_up(0, get_viewport_rect().size * 0.5 + Vector2(40, 40), false)
	_touch_down(0, Vector2(100, 100))
	_touch_down(1, Vector2(300, 300))
	_touch_move(1, Vector2(400, 400))
	_touch_up(1, Vector2(400, 400), false)
	_touch_up(0, Vector2(100, 100), false)
	# long run with starvation
	S.res.food = 0
	_sim_seconds(DAY * 3)
	print("AUTOTEST: after starvation pop=", S.villagers.size(), " morale=", S.morale, " day=", S.day)
	S.res.food = 500
	_sim_seconds(DAY * 8)
	var trees2 := 0
	var stumps := 0
	for n in S.nodes:
		if n.type == "tree":
			trees2 += 1
			if int(n.stage) < 2:
				stumps += 1
	print("AUTOTEST: long run day=%d pop=%d trees=%d regrowing=%d res=%s quest=%d" % [S.day, S.villagers.size(), trees2, stumps, str(S.res), S.quest])
	# sanity: villagers not stuck inside solid tiles
	var stuck := 0
	for v in S.villagers:
		var tt := v_tile(v)
		if not walkable(tt.x, tt.y) and v.state != "sleep":
			stuck += 1
	var neg := false
	for k in Defs.RES:
		if S.res[k] < 0:
			neg = true
	print("AUTOTEST: stuck=%d negative_res=%s" % [stuck, str(neg)])
	# save/load roundtrip
	var data := serialize()
	var txt := JSON.stringify(data)
	var back = JSON.parse_string(txt)
	var ok := deserialize(back)
	print("AUTOTEST: reload ok=", ok, " pop=", S.villagers.size(), " buildings=", S.buildings.size())
	modal = false
	_sim_seconds(DAY)
	print("AUTOTEST: after reload day=", S.day, " res=", S.res)
	# ---- sail on: next land must be harder
	var n0 := {"tree": 0, "rock": 0, "bush": 0}
	for n in S.nodes:
		if n0.has(n.type): n0[n.type] += 1
	for L in 4:
		S.won = true
		next_land()
		modal = false
		var cnt := {"tree": 0, "rock": 0, "bush": 0}
		var stone := 0
		for n in S.nodes:
			if cnt.has(n.type): cnt[n.type] += 1
			if n.type == "rock": stone += int(n.amt)
		print("AUTOTEST: land %d %s biome=%d nodes=%s stone=%d pop=%d food=%d castle_cost=%s quest=%d chronicle=%d" % [S.land, S.land_name, Painter.biome, str(cnt), stone, S.villagers.size(), S.res.food, str(cost_of("castle")), S.quest, S.chronicle.size()])
		_sim_seconds(DAY * 2)
		print("AUTOTEST:   after 2 days pop=", S.villagers.size(), " bodies=", S.bodies.size())
	# let a few frames draw
	set_speed(4)
	for i in 30:
		await get_tree().process_frame
	ui.show_info({"v": S.villagers[0]})
	ui.show_info({"b": S.buildings[S.buildings.size() - 1]})
	for i in 5:
		await get_tree().process_frame
	# colony lost -> retry same land
	autotest = false
	for v in S.villagers.duplicate():
		kill_villager(v, "test")
	await get_tree().process_frame
	print("AUTOTEST: lost modal=", modal, " villagers=", S.villagers.size())
	var lv := int(S.land)
	retry_land()
	autotest = true
	print("AUTOTEST: retry land=", S.land, " (was ", lv, ") pop=", S.villagers.size(), " chronicle=", S.chronicle.size())
	print("AUTOTEST: done")
	get_tree().quit()

func _shot(name: String) -> void:
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("user://shots/%s.png" % name)
	print("SHOT ", name)

func _run_shots() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://shots"))
	new_game()
	fit_zoom()
	ui.show_title(false)
	modal = true
	await _shot("01_title")
	ui.title_root.visible = false
	modal = false
	await _shot("02_start")
	var vs: Array = S.villagers
	var tr = _nearest_node("tree")
	var rk = _nearest_node("rock")
	var bs = _nearest_node("bush")
	drop_villager(vs[0], Vector2(tr.x * T + T * 0.5, tr.y * T + T * 0.4))
	drop_villager(vs[1], Vector2(rk.x * T + T * 0.5, rk.y * T + T * 0.4))
	drop_villager(vs[2], Vector2(bs.x * T + T * 0.5, bs.y * T + T * 0.4))
	S.res.wood += 30
	S.res.stone += 20
	_autoplace("house")
	_autoplace("farm")
	for b in S.buildings:
		if not b.done:
			drop_villager(vs[3], Vector2((b.x + 0.5) * T, (b.y + 0.5) * T))
			break
	S.res.wood += 40
	S.res.stone += 40
	_autoplace("tower")
	_autoplace("graveyard")
	for b in S.buildings.duplicate():
		if not b.done and (b.type == "tower" or b.type == "graveyard"):
			complete_building(b)
			if b.type == "graveyard":
				b.graves = 3
			else:
				drop_villager(vs[2], Vector2((b.x + 1) * T, (b.y + 1) * T))
	_sim_seconds(25)
	if S.villagers.size() > 4:
		kill_villager(S.villagers[S.villagers.size() - 1], "died")
	ui.close_info()
	sel = {}
	await _shot("03_working")
	# hold a villager over a tree
	var v: Dictionary = vs[3]
	var sp: Vector2 = world3d.world_to_screen(Vector2(v.x, v.y), 0.3)
	_touch_down(0, sp)
	var tsp: Vector2 = world3d.world_to_screen(Vector2(tr.x * T + T * 0.5, tr.y * T + T * 0.8), 0.0)
	_touch_move(0, tsp)
	await _shot("04_holding")
	_touch_up(0, tsp, true)
	ui.toggle_tray()
	await _shot("05_build_menu")
	ui.hide_tray()
	_sim_seconds(140)
	S.clock = floor(S.clock / DAY) * DAY + DAY * 0.86
	_sim_seconds(1)
	ui.close_info()
	sel = {}
	await _shot("06_night")
	S.clock = floor(S.clock / DAY) * DAY + DAY * 1.3
	_sim_seconds(1)
	var e: Dictionary = Defs.EVENTS[0].duplicate(true)
	S.res.wood = 30
	modal = true
	ui.show_event(e)
	await _shot("07_event")
	ui._on_choice(e, 0)
	await _shot("08_event_result")
	ui._close_modal()
	start_placing("mill")
	await _shot("09_placing")
	stop_placing()
	world3d.zoom = 0.17
	world3d.clamp_focus()
	await _shot("10_zoomed_out")
	world3d.zoom = 0.5
	world3d.clamp_focus()
	await _shot("10b_mid_zoom")
	world3d.zoom = 1.9
	for sv in S.villagers:
		if sv.state == "work" or sv.state == "walk":
			world3d.focus = Vector2(sv.x, sv.y - 20)
			world3d.clamp_focus()
			select_villager(sv)
			break
	await _shot("26_vbar")
	ui.close_vbar()
	sel = {}
	modal = true
	ui.show_land_claimed(S.land_name, int(S.day), S.villagers.size(), 2)
	await _shot("11_claimed")
	ui.modal_root.visible = false
	for L in 3:
		next_land()
		fit_zoom()
		await _shot("12_land%d_intro" % S.land)
		ui.modal_root.visible = false
		modal = false
		_sim_seconds(15)
		await _shot("13_land%d" % S.land)
	modal = true
	ui.show_speed_offer(2)
	await _shot("20_speed_offer")
	ui._close_plain()
	ui.show_shop()
	for fi in 26:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("user://shots/anim_shop_%02d.png" % fi)
		await get_tree().create_timer(0.06).timeout
	await _shot("21_shop")
	ui._close_plain()
	modal = false
	var g0: int = S.res.gold
	S.res.gold = g0 + 150
	S.res.wood += 12
	ui.update_hud(true)
	for fi in 14:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("user://shots/anim_hud_%02d.png" % fi)
		await get_tree().create_timer(0.05).timeout
	modal = true
	ui.show_shop()
	ui._close_plain()
	modal = true
	ui.show_daily()
	await _shot("22_daily")
	ui._show_tasks()
	await _shot("23_tasks")
	ui.modal_root.visible = false
	ui.show_offline({"wood": 120, "food": 210}, 4000.0)
	await _shot("24_offline")
	ui.modal_root.visible = false
	modal = false
	S.res.wood += 30; S.res.stone += 30
	_autoplace("house")
	for b in S.buildings:
		if not b.done:
			sel = {"b": b}
			ui.show_info(sel)
	await _shot("25_blueprint_info")
	ui.close_info()
	_show_menu()
	await _shot("14_menu")
	get_tree().quit()

func _run_zoomtest() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://shots"))
	new_game()
	modal = false
	ui.title_root.visible = false
	for z in [0.17, 0.3, 0.6]:
		world3d.zoom = z
		world3d.clamp_focus()
		await _shot("z_%d" % int(z * 100))
	get_tree().quit()

func _run_dump() -> void:
	for lvl in [0, 3]:
		new_game(lvl)
		modal = false
		S.res.wood += 300
		S.res.stone += 300
		S.res.plank += 100
		S.res.brick += 100
		for t in ["house", "house", "farm", "store", "mill", "mason", "well", "tower", "graveyard", "castle", "house"]:
			_autoplace(t)
		var i := 0
		for b in S.buildings.duplicate():
			if not b.done:
				i += 1
				if i == 11:
					b.prog = 0.45
					b.have = {"wood": 6, "stone": 2}
					continue
				complete_building(b)
		for k in 8:
			arrive_new()
		var vs: Array = S.villagers
		var tr = _nearest_node("tree")
		var rk = _nearest_node("rock")
		var bs = _nearest_node("bush")
		drop_villager(vs[0], Vector2(tr.x * T + 16, tr.y * T + 12))
		drop_villager(vs[1], Vector2(rk.x * T + 16, rk.y * T + 12))
		drop_villager(vs[2], Vector2(bs.x * T + 16, bs.y * T + 12))
		for b in S.buildings:
			if b.type in ["farm", "mill", "mason", "tower"] and vs.size() > 6:
				drop_villager(vs[3 + (b.id % 4)], Vector2((b.x + 1) * T, (b.y + 1) * T))
		_sim_seconds(30)
		kill_villager(vs[vs.size() - 1], "died")
		for b in S.buildings:
			if b.type == "graveyard":
				b.graves = 4
			if b.type == "farm":
				b.crop = 1
				b.grow = 0.6
		var f := FileAccess.open("user://sample_save_%d.json" % lvl, FileAccess.WRITE)
		f.store_string(JSON.stringify(serialize(), "\t"))
		f.close()
		print("DUMP ", lvl, " villagers=", S.villagers.size(), " buildings=", S.buildings.size())
	get_tree().quit()

func _autoplace(t: String) -> bool:
	var hall: Dictionary = S.buildings[0]
	for r in range(3, 20):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var x: int = hall.x + dx
				var y: int = hall.y + dy
				if can_place(t, x, y):
					start_placing(t)
					ghost = Vector2i(x, y)
					return confirm_place()
	return false


# Wood check for the no-regrowth forests: what each land holds vs. what winning it takes.
func _run_woodbudget() -> void:
	for L in Defs.LANDS.size():
		new_game(L)
		var trees := 0
		for n in S.nodes:
			if n.type == "tree":
				trees += int(n.amt) * 2 if int(n.stage) == 2 else 6
		var supply: int = trees + int(S.res.wood)
		var need := 0
		for bt in ["house", "house", "house", "house", "farm", "farm", "store", "mill", "mason", "well", "graveyard", "tower", "dock"]:
			var c: Dictionary = cost_of(bt)
			need += int(c.get("wood", 0))
		var cc: Dictionary = cost_of("castle")
		need += int(cc.get("wood", 0)) + 2 * int(cc.get("plank", 0))
		var winter_fw := int(ceil(12 * (1.0 if Painter.biome == 3 else 0.5))) * Defs.SEASON_DAYS * 3
		need += winter_fw
		print("WOOD land=%d %s biome=%d supply=%d need~%d (firewood %d over 3 winters) ratio=%.2f" % [L, S.land_name, Painter.biome, supply, need, winter_fw, float(supply) / need])
	get_tree().quit()


# =========================================================== deer & hunting
const HUNT_RANGE := 2.6   # tiles: how close a hunter must get to loose an arrow
const DEER_SPEED := 13.0

func deer_cap() -> int:
	return maxi(4, 9 - int(S.get("land", 0)) / 2)

func _deer_tile_ok(x: int, y: int) -> bool:
	if not _inb(x, y) or S.tiles[y * W + x] != 0:
		return false
	if node_at.size() == W * H and (node_at[y * W + x] != 0 or bld_at[y * W + x] != 0):
		return false
	var hall: Dictionary = S.buildings[0] if not S.buildings.is_empty() else {"x": W / 2, "y": H / 2}
	return Vector2(x - (hall.x + 1), y - (hall.y + 1)).length() > 7.0

func _new_deer(x: int, y: int) -> Dictionary:
	var dr := {"id": S.nid, "x": x * T + T * 0.5, "y": y * T + T * 0.5, "tx": x * T + T * 0.5, "ty": y * T + T * 0.5,
		"st": "graze", "t": randf_range(1.0, 6.0), "fast": false, "buck": randf() < 0.35}
	S.nid += 1
	S.deer.append(dr)
	return dr

func _spawn_herd(_level: int) -> void:
	S.deer = []
	var hall: Dictionary = S.buildings[0]
	var want := deer_cap()
	var tries := 0
	while S.deer.size() < want and tries < 4000:
		tries += 1
		# herds of 2-3 a fair walk from the manor
		var cx := randi_range(2, W - 3)
		var cy := randi_range(2, H - 3)
		if Vector2(cx - hall.x, cy - hall.y).length() < 11.0 or S.tiles[cy * W + cx] != 0:
			continue
		for k in randi_range(2, 3):
			var x := cx + randi_range(-2, 2)
			var y := cy + randi_range(-2, 2)
			if S.deer.size() < want and _inb(x, y) and S.tiles[y * W + x] == 0:
				_new_deer(x, y)

func deer_by_id(id: int):
	for dr in S.get("deer", []):
		if int(dr.id) == id:
			return dr
	return null

func deer_at_world(w: Vector2):
	var tap: Vector2 = world3d.world_to_screen(w, 0.0)
	var best = null
	var bd := 46.0
	for dr in S.get("deer", []):
		var mid: Vector2 = world3d.world_to_screen(Vector2(dr.x, dr.y), 0.25)
		var d := tap.distance_to(mid)
		if d < bd:
			bd = d
			best = dr
	return best

func _line_ok(a: Vector2, b: Vector2) -> bool:
	for i in range(1, 6):
		var p := a.lerp(b, i / 5.0)
		var x := int(floor(p.x / T))
		var y := int(floor(p.y / T))
		if not _inb(x, y) or S.tiles[y * W + x] == 1 or S.tiles[y * W + x] == 3:
			return false
	return true

func _deer_flee(dr: Dictionary, from: Vector2) -> void:
	var away := (Vector2(dr.x, dr.y) - from).normalized()
	for k in 8:
		var dir := away.rotated(randf_range(-0.9, 0.9))
		var tgt := Vector2(dr.x, dr.y) + dir * T * randf_range(4.0, 6.0)
		var x := int(floor(tgt.x / T))
		var y := int(floor(tgt.y / T))
		if _inb(x, y) and S.tiles[y * W + x] == 0 and _line_ok(Vector2(dr.x, dr.y), tgt):
			dr.tx = tgt.x
			dr.ty = tgt.y
			dr.st = "walk"
			dr.fast = true
			return

func _update_deer(dt: float) -> void:
	if not S.has("deer"):
		return
	for dr in S.deer:
		if dr.st == "walk":
			var to := Vector2(float(dr.tx) - float(dr.x), float(dr.ty) - float(dr.y))
			var sp := DEER_SPEED * (4.0 if dr.fast else 1.0) * dt
			if to.length() <= sp:
				dr.x = dr.tx
				dr.y = dr.ty
				dr.st = "graze"
				dr.fast = false
				dr.t = randf_range(3.0, 9.0)
			else:
				var mv := to.normalized() * sp
				dr.x = float(dr.x) + mv.x
				dr.y = float(dr.y) + mv.y
		else:
			dr.t = float(dr.t) - dt
			if dr.t <= 0.0:
				dr.t = randf_range(2.0, 5.0)
				var here := Vector2(dr.x, dr.y)
				for k in 6:
					var x := int(floor(dr.x / T)) + randi_range(-3, 3)
					var y := int(floor(dr.y / T)) + randi_range(-3, 3)
					var tgt := Vector2(x * T + randf_range(6, T - 6), y * T + randf_range(6, T - 6))
					if _deer_tile_ok(x, y) and _line_ok(here, tgt):
						dr.tx = tgt.x
						dr.ty = tgt.y
						dr.st = "walk"
						break
			# startled by anyone who isn't hunting it
			for v in S.villagers:
				if v.job.t != "hunt" and v.state != "sleep" and Vector2(v.x - dr.x, v.y - dr.y).length() < T * 1.6:
					_deer_flee(dr, Vector2(v.x, v.y))
					break
	# fresh herds wander in from the wilds now and then
	if S.clock >= float(S.get("next_deer", 0.0)):
		S.next_deer = S.clock + DAY * 0.55 * (1.0 + 0.12 * int(S.land))
		if S.deer.size() < deer_cap():
			for k in 200:
				var edge := randi() % 4
				var x := randi_range(1, W - 2) if edge < 2 else (1 if edge == 2 else W - 2)
				var y := randi_range(1, H - 2) if edge >= 2 else (1 if edge == 0 else H - 2)
				if _deer_tile_ok(x, y):
					_new_deer(x, y)
					if randf() < 0.7:
						for k2 in 6:
							var x2 := x + randi_range(-1, 1)
							var y2 := y + randi_range(-1, 1)
							if _deer_tile_ok(x2, y2):
								_new_deer(x2, y2)
								break
					break

func hunt_think(v: Dictionary) -> void:
	var j: Dictionary = v.job
	var dr = deer_by_id(int(j.get("deer", 0)))
	if dr == null:
		var best = null
		var bd := INF
		for o in S.deer:
			var taken := false
			for h in S.villagers:
				if h != v and h.job.t == "hunt" and int(h.job.get("deer", 0)) == int(o.id):
					taken = true
					break
			var d := Vector2(o.x - v.x, o.y - v.y).length_squared() * (4.0 if taken else 1.0)
			if d < bd:
				bd = d
				best = o
		dr = best
	if dr == null:
		say(v, "No deer about...", 3)
		wait(v, 6)
		return
	j.deer = int(dr.id)
	var dist := Vector2(dr.x - v.x, dr.y - v.y).length()
	if dist <= HUNT_RANGE * T:
		v.face = -1.0 if dr.x < v.x else 1.0
		set_work(v, "shoot", 2.2)
		return
	# creep up to a spot a couple of tiles short of the deer
	var dt := Vector2i(clampi(int(dr.x / T), 0, W - 1), clampi(int(dr.y / T), 0, H - 1))
	var vt := v_tile(v)
	var dir := Vector2(vt - dt)
	dir = dir.normalized() if dir.length() > 0.1 else Vector2.RIGHT
	for r in [1.6, 1.0, 2.2, 0.0]:
		var p: Vector2 = Vector2(dt) + dir * float(r)
		var tx := int(round(p.x))
		var ty := int(round(p.y))
		if walkable(tx, ty) and reachable(tx, ty) and walk_to(v, tx, ty, "stalk"):
			return
	var s = stand_near(dt.x, dt.y, v)
	if s != null and walk_to(v, s.x, s.y, "stalk"):
		return
	say(v, "Can't reach that deer.", 2.5)
	j.erase("deer")
	wait(v, 3)


# Bread chain + hunting check.
func _run_foodtest() -> void:
	new_game(0)
	world3d.rebuild()
	print("FOOD: deer at start=", S.deer.size(), " cap=", deer_cap())
	for k in ["wood", "stone"]:
		S.res[k] += 300
	for t in ["gristmill", "bakery", "smokehouse", "farm"]:
		print("FOOD: place ", t, " ", _autoplace(t))
	for b in S.buildings.duplicate():
		if not b.done:
			complete_building(b)
	S.res.wheat = 40
	var food0: int = S.res.food
	var vs: Array = S.villagers
	for t in ["gristmill", "bakery", "smokehouse"]:
		pass
	var by := {}
	for b in S.buildings:
		by[b.type] = b
	drop_villager(vs[0], Vector2((by.gristmill.x + 1) * T, (by.gristmill.y + 1) * T))
	drop_villager(vs[1], Vector2((by.bakery.x + 1) * T, (by.bakery.y + 1) * T))
	drop_villager(vs[2], Vector2((by.smokehouse.x + 1) * T, (by.smokehouse.y + 1) * T))
	# hunter: drop onto the nearest deer, aiming at it on screen like a player would
	var dr: Dictionary = S.deer[0]
	world3d.focus = Vector2(dr.x, dr.y)
	world3d.clamp_focus()
	world3d.sync(0.0)
	var tg := resolve_target(Vector2(dr.x, dr.y), vs[3])
	print("FOOD: drop target on deer -> ", tg.kind, " '", tg.label, "'")
	drop_villager(vs[3], Vector2(dr.x, dr.y))
	print("FOOD: jobs=", vs.slice(0, 4).map(func(v): return v.job.t))
	var seen_shoot := false
	var seen_stalk := false
	for i in 400:
		_sim_seconds(1)
		var a: String = activity_of(vs[3]).text
		if a == "Drawing the bow":
			seen_shoot = true
		if a == "Stalking a deer":
			seen_stalk = true
	print("FOOD: after 400s st wheat=%d flour=%d bread=%d deer=%d jerky=%d res=%s" % [int(S.st.get("wheat", 0)), int(S.st.flour), int(S.st.bread), int(S.st.deer), int(S.st.jerky), str(S.res)])
	print("FOOD: hunter stalked=", seen_stalk, " shot=", seen_shoot, " carry=", vs[3].carry, " deer left=", S.deer.size())
	print("FOOD: activities miller='%s' baker='%s'" % [activity_of(vs[0]).text, activity_of(vs[1]).text])
	# deer wander back in over time
	S.deer.clear()
	_sim_seconds(int(DAY * 2.5))
	print("FOOD: deer after clearing + 2.5 days=", S.deer.size())
	var bad := 0
	for d2 in S.deer:
		var x := int(d2.x / T)
		var y := int(d2.y / T)
		if not _inb(x, y) or S.tiles[y * W + x] == 1:
			bad += 1
	print("FOOD: deer in water/out of bounds=", bad)
	# dawn: an empty larder falls back on venison and grain
	S.res.food = 0
	S.res.meat = 30
	S.res.wheat = 0
	var pop: int = S.villagers.size()
	S.hungry = 0
	dawn()
	print("FOOD: dawn with 0 food, 30 venison, pop=%d -> meat=%d hungry=%d" % [pop, int(S.res.meat), int(S.hungry)])
	# quests 7 and 8
	print("FOOD: quest bread progress=", quest_progress(7), " hunt progress=", quest_progress(8))
	# save/load keeps deer and new goods
	var back = JSON.parse_string(JSON.stringify(serialize()))
	var nd: int = S.deer.size()
	var ok := deserialize(back)
	print("FOOD: reload ok=", ok, " deer ", nd, "->", S.deer.size(), " flour=", S.res.flour)
	get_tree().quit()


func _run_foodshots() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://shots"))
	new_game()
	ui.title_root.visible = false
	for k in ["wood", "stone"]:
		S.res[k] += 300
	for t in ["gristmill", "bakery", "smokehouse"]:
		_autoplace(t)
	for b in S.buildings.duplicate():
		if not b.done:
			complete_building(b)
	S.res.wheat = 30
	S.res.meat = 6
	S.st.harvest = 1
	S.st.deer = 1
	var by := {}
	for b in S.buildings:
		by[b.type] = b
	var vs: Array = S.villagers
	drop_villager(vs[0], Vector2((by.gristmill.x + 1) * T, (by.gristmill.y + 1) * T))
	drop_villager(vs[1], Vector2((by.bakery.x + 1) * T, (by.bakery.y + 1) * T))
	drop_villager(vs[2], Vector2((by.smokehouse.x + 1) * T, (by.smokehouse.y + 1) * T))
	_sim_seconds(20)
	sel = {}
	ui.close_vbar()
	ui.close_info()
	# frame the three new buildings
	var c := Vector2.ZERO
	for t in ["gristmill", "bakery", "smokehouse"]:
		c += Vector2((by[t].x + 1) * T, (by[t].y + 1) * T)
	c /= 3.0
	world3d.focus = c
	world3d.zoom = 1.25
	world3d.clamp_focus()
	await _shot("f1_food_buildings")
	world3d.focus = Vector2((by.gristmill.x + 1) * T, (by.gristmill.y + 1.2) * T)
	world3d.zoom = 2.6
	world3d.clamp_focus()
	await _shot("f2_mill_close")
	world3d.focus = Vector2((by.bakery.x + 1) * T, (by.bakery.y + 1.2) * T)
	await _shot("f3_bakery_close")
	world3d.focus = Vector2((by.smokehouse.x + 1) * T, (by.smokehouse.y + 1.2) * T)
	await _shot("f4_smokehouse_close")
	# a small herd in a clearing with a hunter drawing on one
	var hall: Dictionary = S.buildings[0]
	var spot := Vector2i(-1, -1)
	for r in range(6, 14):
		for k in 60:
			var x: int = hall.x + 1 + randi_range(-r, r)
			var y: int = hall.y + 1 + randi_range(-r, r)
			var ok := true
			for dy in range(-1, 2):
				for dx in range(-2, 3):
					if not walkable(x + dx, y + dy) or S.tiles[(y + dy) * W + x + dx] != 0:
						ok = false
			if ok:
				spot = Vector2i(x, y)
				break
		if spot.x >= 0:
			break
	S.deer.clear()
	var d1 := _new_deer(spot.x, spot.y)
	d1.buck = true
	d1.t = 99.0
	var d2 := _new_deer(spot.x + 1, spot.y)
	d2.t = 99.0
	d2.x += 6
	d2.y += 10
	var d3 := _new_deer(spot.x - 1, spot.y + 1)
	d3.t = 99.0
	var hv: Dictionary = vs[3]
	hv.x = (spot.x - 1.6) * T + T * 0.5
	hv.y = (spot.y + 1.6) * T
	hv.job = {"t": "hunt", "deer": int(d1.id)}
	hv.face = 1.0
	set_work(hv, "shoot", 999.0)
	hv.carry = null
	for i in 30:
		_update_deer(0.0)
	world3d.focus = Vector2(spot.x * T, spot.y * T + 10)
	world3d.zoom = 2.6
	world3d.clamp_focus()
	world3d.sync(0.1)
	await _shot("f5_hunt")
	select_villager(hv)
	await _shot("f6_hunter_bar")
	ui.close_vbar()
	sel = {}
	ui.toggle_tray()
	await get_tree().create_timer(0.6).timeout
	ui.tray_scroll.scroll_horizontal = 300
	await _shot("f7_build_menu")
	get_tree().quit()
