extends RefCounted
## All the procedural art for Thornholt. Wraps a CanvasItem during its _draw() call.
## Painterly, earthy medieval look: muted palette, thin ink outlines, light from the top-left.
##
## Trees, bushes and rocks are pre-rendered once per biome into a sprite atlas
## (call Painter.bake(host) after setting Painter.biome). Until the atlas is
## ready (or in headless mode) they are drawn directly.

const Defs = preload("res://scripts/defs.gd")
const T := Defs.T

static var biome := 0

var ci: CanvasItem
var base := Transform2D.IDENTITY
var alpha := 1.0
var font: Font
var _xf := Transform2D.IDENTITY

func _init(target: CanvasItem, f: Font = null) -> void:
	ci = target
	font = f if f != null else ThemeDB.fallback_font

func set_base(t: Transform2D) -> void:
	base = t
	_xf = t
	ci.draw_set_transform_matrix(t)

func _push(t: Transform2D) -> void:
	_xf = base * t
	ci.draw_set_transform_matrix(_xf)

func _pop() -> void:
	_xf = base
	ci.draw_set_transform_matrix(base)

# ======================================================================= primitives
static var _cols := {}

static func col(hex: String) -> Color:
	if _cols.has(hex):
		return _cols[hex]
	var k := Color(hex)
	_cols[hex] = k
	return k

func c(hex: String, a: float = 1.0) -> Color:
	var k: Color = _cols[hex] if _cols.has(hex) else col(hex)
	k.a = a * alpha
	return k

func ca(k: Color) -> Color:
	var r := k
	r.a *= alpha
	return r

static func hh(i: int) -> float:
	var x := sin(float(i) * 12.9898 + 78.233) * 43758.5453
	return x - floor(x)

func circ(p: Vector2, r: float, k: Color) -> void:
	if r <= 0.05:
		return
	ci.draw_circle(p, r, ca(k))

func ring(p: Vector2, r: float, k: Color, w: float = 1.0) -> void:
	if r <= 0.2:
		return
	ci.draw_arc(p, r, 0.0, TAU, maxi(10, int(r * 1.5)), ca(k), w, true)

func ell(p: Vector2, rx: float, ry: float, k: Color) -> void:
	if rx <= 0.05 or ry <= 0.05:
		return
	var prev := _xf
	ci.draw_set_transform_matrix(prev * Transform2D(0.0, Vector2(1.0, ry / rx), 0.0, p))
	ci.draw_circle(Vector2.ZERO, rx, ca(k))
	ci.draw_set_transform_matrix(prev)

func ell_line(p: Vector2, rx: float, ry: float, k: Color, w: float = 1.0, a0: float = 0.0, a1: float = TAU) -> void:
	var pts := PackedVector2Array()
	var n := 18
	for i in n + 1:
		var a := a0 + (a1 - a0) * i / float(n)
		pts.append(p + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_polyline(pts, ca(k), w, true)

func rect(r: Rect2, k: Color) -> void:
	ci.draw_rect(r, ca(k))

func frame(r: Rect2, k: Color, w: float = 2.0) -> void:
	ci.draw_rect(r, ca(k), false, w)

static var debug_poly := false

func poly(pts: PackedVector2Array, k: Color) -> void:
	if debug_poly and Geometry2D.triangulate_polygon(pts).is_empty():
		print("BADPOLY ", pts, " ", get_stack())
	ci.draw_colored_polygon(pts, ca(k))

func pl(pts: PackedVector2Array, k: Color, w: float = 1.0, closed: bool = true) -> void:
	var q := pts
	if closed:
		q = pts.duplicate()
		q.append(pts[0])
	ci.draw_polyline(q, ca(k), w, true)

func polyo(pts: PackedVector2Array, fill: Color, out: Color, w: float = 1.0) -> void:
	poly(pts, fill)
	pl(pts, out, w)

func line(a: Vector2, b: Vector2, k: Color, w: float = 1.0) -> void:
	ci.draw_line(a, b, ca(k), w, true)

func rrect(r: Rect2, rad: float, k: Color) -> void:
	rad = min(rad, r.size.x * 0.5 - 0.05, r.size.y * 0.5 - 0.05)
	if rad <= 0.6 or r.size.x < 2.0 or r.size.y < 2.0:
		ci.draw_rect(r, ca(k))
		return
	ci.draw_colored_polygon(_rr_pts(r, rad), ca(k))

func _rr_pts(r: Rect2, rad: float) -> PackedVector2Array:
	var cs := [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
	var starts := [-PI / 2.0, 0.0, PI / 2.0, PI]
	var pts := PackedVector2Array()
	for i in 4:
		for k in 5:
			var a: float = starts[i] + k * (PI / 2.0) / 4.0
			pts.append(cs[i] + Vector2(cos(a), sin(a)) * rad)
	return pts

func text(pos: Vector2, s: String, size: int, k: Color, center: bool = true, outline: int = 0, ocol: Color = Color(0.16, 0.11, 0.07, 0.85)) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := pos - Vector2(w * 0.5 if center else 0.0, 0.0)
	if outline > 0:
		ci.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, ca(ocol))
	ci.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ca(k))

func text_w(s: String, size: int) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

func quad(a: Vector2, b: Vector2, cc: Vector2, d: Vector2, k: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([a, b, cc, d]), ca(k))

static func _q(e0: Vector2, e1: Vector2, r1: Vector2, r0: Vector2, u: float, v: float) -> Vector2:
	return e0.lerp(e1, u).lerp(r0.lerp(r1, u), v)

# ======================================================================= palettes
const INK := "2a2018"

static var _pal_cache := {}

static func pal() -> Dictionary:
	if _pal_cache.has(biome):
		return _pal_cache[biome]
	var p := {}
	match biome:
		1: # autumn vale
			p.leaf = [["3a2210", "7a3a16", "a55a22", "c98a3a", "e2b45e"],
				["3c2c10", "8a6a1e", "b48d2a", "d2ae4a", "ead07a"],
				["35180f", "6e2618", "933a20", "b85d30", "d4874a"]]
			p.pine = ["1e2e22", "2e4632", "44603f", "6a8458"]
			p.larch = ["3a2a10", "8a6a24", "b08a34", "d2b05a"]
			p.trunk = ["2c2018", "4a3828", "6e573e"]
			p.bush = ["2e1c10", "6a3a1c", "8a5226", "b07a3e"]
			p.rock = ["4e4a42", "7a756a", "a39d8e", "c2bcac"]
			p.moss = "8a7a3a"
			p.snow = false
		2: # highland moor
			p.leaf = [["1b2416", "36452c", "4c5c3a", "68784e", "8a9668"],
				["1c2218", "3a4632", "505e44", "6c7a5a", "8e9a7a"],
				["1d2014", "414630", "5a5e3e", "767a52", "969870"]]
			p.pine = ["1c2620", "2c3c32", "405446", "627664"]
			p.larch = ["1c2620", "2c3c32", "405446", "627664"]
			p.trunk = ["241c16", "3e3328", "5e5040"]
			p.bush = ["1a1e16", "38402e", "4e573e", "6e7456"]
			p.rock = ["45474a", "6f7276", "9a9da0", "bcbfc0"]
			p.moss = "6a7a4a"
			p.snow = false
		3: # winter march
			p.leaf = [["1a1a1c", "3a3430", "5a5048", "8a8278", "e8eef2"],
				["1a1a1c", "3a3430", "5a5048", "8a8278", "e8eef2"],
				["1a1a1c", "3a3430", "5a5048", "8a8278", "e8eef2"]]
			p.pine = ["17241e", "24382e", "365242", "56725e"]
			p.larch = ["17241e", "24382e", "365242", "56725e"]
			p.trunk = ["221a16", "3c3028", "5e5246"]
			p.bush = ["101a14", "22362a", "345040", "4e6a56"]
			p.rock = ["4a4e56", "737882", "9ea3ac", "c4c8ce"]
			p.moss = "e8eef2"
			p.snow = true
		_: # green meadow
			p.leaf = [["16200f", "2e4220", "45602c", "66803c", "92a458"],
				["141e12", "2a4026", "3e5a34", "5e7a46", "86a062"],
				["1c2410", "3c5222", "56702e", "7c9440", "a8b866"]]
			p.pine = ["1c2c20", "2c4430", "41603e", "6a8a56"]
			p.larch = ["1c2c20", "2c4430", "41603e", "6a8a56"]
			p.trunk = ["2a1f17", "4a3a2a", "6e5a42"]
			p.bush = ["15200f", "2c4220", "406030", "5e7e42"]
			p.rock = ["4a4842", "75726a", "a19d92", "c6c1b4"]
			p.moss = "5c7034"
			p.snow = false
	var conv := {}
	for k in p:
		var v = p[k]
		if v is Array:
			var arr := []
			for e in v:
				if e is Array:
					var sub := []
					for h in e:
						sub.append(Color(h))
					arr.append(sub)
				else:
					arr.append(Color(e))
			conv[k] = arr
		elif v is String:
			conv[k] = Color(v)
		else:
			conv[k] = v
	_pal_cache[biome] = conv
	return conv

# ======================================================================= sprite atlas
const CW := 64.0
const CH := 84.0
const AX := 32.0
const AY := 74.0
const BS := 2.0
const NCOL := 6
# slots: 0-2 broadleaf, 3-5 conifer, 6-7 bush, 8-10 rock
const NSLOT := 11

static var _atlas: Texture2D = null
static var _atlas_biome := -1
static var _vp: SubViewport = null
static var _bake_tries := 0

static func bake(host: Node) -> void:
	_atlas = null
	_atlas_biome = -1
	if DisplayServer.get_name() == "headless" or host == null or not host.is_inside_tree():
		return
	if _vp != null and is_instance_valid(_vp):
		_vp.queue_free()
	var rows := int(ceil(NSLOT / float(NCOL)))
	var vp := SubViewport.new()
	vp.size = Vector2i(int(NCOL * CW * BS), int(rows * CH * BS))
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var nd := Node2D.new()
	vp.add_child(nd)
	var want := biome
	nd.draw.connect(func() -> void:
		var Self = load("res://scripts/painter.gd")
		var p = Self.new(nd, null)
		p.set_base(Transform2D(0.0, Vector2(BS, BS), 0.0, Vector2.ZERO))
		for i in NSLOT:
			var o := Vector2((i % NCOL) * CW + AX, (i / NCOL) * CH + AY)
			p._slot_direct(i, o, 1.0, 0.0)
	)
	host.add_child(vp)
	_vp = vp
	_bake_tries = 0
	RenderingServer.frame_post_draw.connect(_bake_done.bind(vp, want), CONNECT_ONE_SHOT)

static func _bake_done(vp: SubViewport, want: int) -> void:
	if not is_instance_valid(vp) or vp != _vp:
		return
	var img := vp.get_texture().get_image()
	var ok := img != null and not img.is_empty() and img.get_pixel(int(AX * BS), int((AY - 30.0) * BS)).a > 0.5
	if not ok:
		_bake_tries += 1
		if _bake_tries < 8:
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			RenderingServer.frame_post_draw.connect(_bake_done.bind(vp, want), CONNECT_ONE_SHOT)
		return
	img.generate_mipmaps()
	_atlas = ImageTexture.create_from_image(img)
	_atlas_biome = want
	vp.queue_free()
	_vp = null

static func atlas_ready() -> bool:
	return _atlas != null and _atlas_biome == biome

func _sprite(slot: int, anchor: Vector2, s: float, sway: float) -> void:
	if not atlas_ready():
		_slot_direct(slot, anchor, s, sway)
		return
	var src := Rect2((slot % NCOL) * CW * BS, (slot / NCOL) * CH * BS, CW * BS, CH * BS)
	var k := -sway / AY
	_push(Transform2D(Vector2(s, 0.0), Vector2(k * s, s), anchor))
	ci.draw_texture_rect_region(_atlas, Rect2(-AX, -AY, CW, CH), src, Color(1, 1, 1, alpha))
	_pop()

func _slot_direct(slot: int, o: Vector2, s: float, sway: float) -> void:
	if slot < 3:
		_tree_broad(o.x, o.y, s, sway, slot)
	elif slot < 6:
		_tree_pine(o.x, o.y, s, sway, slot - 3)
	elif slot < 8:
		_bush_body(o.x, o.y, s, slot - 6)
	else:
		_rock_body(o.x, o.y, s, slot - 8)

# ======================================================================= nature
func tree(n: Dictionary, t: float) -> void:
	var px: float = n.x * T + T * 0.5
	var py: float = n.y * T + T * 0.8
	var v: float = n.v
	var stage := int(n.stage)
	if stage == 0:
		_stump(px, py, v)
		return
	var s := 0.92 + 0.16 * hh(int(n.x) * 31 + int(n.y) * 17)
	if stage == 1:
		var k := clampf(1.0 - float(n.regrow) / Defs.REG2, 0.0, 1.0)
		s = 0.3 + 0.58 * k
		if k < 0.25:
			_sapling(px, py, 0.6 + k * 1.6, t, v)
			return
	var sh: float = sin(t * 55.0) * 1.6 if float(n.get("shake", 0.0)) > 0.0 else 0.0
	var sway: float = sin(t * 1.1 + v * 9.0) * 1.1 * s + sin(t * 2.3 + v * 4.0) * 0.4 + sh * 0.6
	var slot := int(v / 0.62 * 3.0) if v < 0.62 else 3 + int((v - 0.62) / 0.38 * 3.0)
	slot = clampi(slot, 0, 5)
	_sprite(slot, Vector2(px + sh * 0.4, py), s, sway)

func _sapling(px: float, py: float, s: float, t: float, v: float) -> void:
	var P := pal()
	ell(Vector2(px + 2, py + 0.5), 5 * s, 1.8 * s, Color(0, 0, 0, 0.2))
	ell(Vector2(px, py), 3.5 * s, 1.4 * s, col("4a3a28"))
	var sw := sin(t * 1.6 + v * 7.0) * 0.8
	var top := Vector2(px + sw, py - 9 * s)
	line(Vector2(px, py), top, P.trunk[1], 1.1)
	var lc: Array = P.pine if v >= 0.62 else P.leaf[0]
	if biome == 3 and v < 0.62:
		line(top, top + Vector2(-3, -2) * s, P.trunk[1], 0.8)
		line(top + Vector2(0, 3), top + Vector2(3, 0) * s, P.trunk[1], 0.8)
		return
	for i in 5:
		var a := -PI * 0.5 + (i - 2) * 0.7
		var p := top + Vector2(cos(a) * 2.6, sin(a) * 2.0 + 2.0) * s
		ell(p, 2.2 * s, 1.4 * s, lc[1])
		ell(p + Vector2(-0.4, -0.5), 1.4 * s, 0.9 * s, lc[3])

func _stump(px: float, py: float, v: float) -> void:
	var P := pal()
	var tr: Array = P.trunk
	ell(Vector2(px + 3, py + 1), 9, 3.2, Color(0, 0, 0, 0.22))
	# roots
	line(Vector2(px - 5, py - 1), Vector2(px - 8, py + 1), tr[1], 2.0)
	line(Vector2(px + 5, py - 1), Vector2(px + 8, py + 1.5), tr[0], 2.0)
	var body := PackedVector2Array([Vector2(px - 6, py - 6), Vector2(px + 6, py - 6), Vector2(px + 6.5, py), Vector2(px - 6.5, py)])
	polyo(body, tr[1], col(INK), 1.0)
	rect(Rect2(px + 2, py - 6, 4.5, 6), Color(0, 0, 0, 0.25))
	line(Vector2(px - 3, py - 5), Vector2(px - 3.5, py - 0.5), tr[0], 0.8)
	line(Vector2(px + 1, py - 5), Vector2(px + 1, py - 0.5), tr[0], 0.8)
	ell(Vector2(px, py - 6), 6, 2.4, col("b8925e"))
	ell_line(Vector2(px, py - 6), 6, 2.4, col(INK), 0.9)
	ell_line(Vector2(px - 0.3, py - 6), 3.8, 1.5, col("8a6a40"), 0.7)
	ell_line(Vector2(px - 0.3, py - 6), 1.8, 0.7, col("8a6a40"), 0.7)
	# chips
	for i in 4:
		var a := hh(int(v * 1000) + i) * TAU
		var p := Vector2(px + cos(a) * 9, py + sin(a) * 3 + 1)
		rect(Rect2(p, Vector2(1.6, 1.0)), col("c8a26a"))
	if biome == 3:
		ell(Vector2(px - 0.5, py - 6.5), 5, 1.6, col("eef2f5"))

func _canopy(cx: float, cy: float, rx: float, ry: float, s: float, cols: Array, seed_: int, nclump: int) -> void:
	# painterly clump canopy: outline, dark mass, mid, light, highlight dabs
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var pts: Array = []
	var rads: Array = []
	for i in 9:
		var a := TAU * i / 9.0 + rng.randf() * 0.4
		pts.append(Vector2(cx + cos(a) * rx * 0.78, cy + sin(a) * ry * 0.74))
		rads.append((4.6 + rng.randf() * 2.2) * s)
	for i in nclump:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.6
		pts.append(Vector2(cx + cos(a) * rx * d, cy + sin(a) * ry * d))
		rads.append((5.0 + rng.randf() * 2.4) * s)
	var outc: Color = cols[0]
	for i in pts.size():
		circ(pts[i], rads[i] + 1.0 * s, outc)
	for i in pts.size():
		circ(pts[i], rads[i], cols[1])
	# mid tone, shifted towards the light
	for i in pts.size():
		var p: Vector2 = pts[i]
		var rel := Vector2((p.x - cx) / rx, (p.y - cy) / ry)
		if rel.y > 0.55:
			continue
		var k := clampf(0.5 - rel.y * 0.6, 0.0, 1.0)
		circ(p + Vector2(-0.8, -1.1) * s, rads[i] * 0.8, (cols[1] as Color).lerp(cols[2], 0.4 + k * 0.6))
	for i in pts.size():
		var p: Vector2 = pts[i]
		var rel := Vector2((p.x - cx) / rx, (p.y - cy) / ry)
		if rel.dot(Vector2(-0.6, -0.8)) > -0.15:
			circ(p + Vector2(-1.5, -1.8) * s, rads[i] * 0.52, cols[3])
	for i in 16:
		var a := PI * 1.0 + rng.randf() * PI * 0.75
		var d := 0.25 + rng.randf() * 0.65
		var p := Vector2(cx + cos(a) * rx * d - 1.5 * s, cy + sin(a) * ry * d - 1.0 * s)
		ell(p, (0.9 + rng.randf() * 0.8) * s, (0.7 + rng.randf() * 0.5) * s, cols[4])
	for i in 10:
		var a := rng.randf() * PI * 0.9
		var d := 0.3 + rng.randf() * 0.5
		var p := Vector2(cx + cos(a) * rx * d, cy + sin(a) * ry * d)
		ell(p, (1.2 + rng.randf()) * s, 0.7 * s, Color(cols[0], 0.7))

func _trunk(px: float, py: float, s: float, top: Vector2, wb: float, cols: Array, birch: bool) -> void:
	var w := wb * s
	var pts := PackedVector2Array([Vector2(px - w * 1.9, py + 0.5), Vector2(px - w, py - 3 * s), Vector2(top.x - w * 0.6, top.y),
		Vector2(top.x + w * 0.6, top.y), Vector2(px + w, py - 3 * s), Vector2(px + w * 2.0, py + 0.5)])
	polyo(pts, cols[1] if not birch else col("c9c4b4"), cols[0], 1.0 * s)
	# shade right side, lit left
	quad(Vector2(px + w * 0.15, py), Vector2(px + w * 1.6, py), Vector2(top.x + w * 0.6, top.y), Vector2(top.x + w * 0.05, top.y), Color(0, 0, 0, 0.3))
	if birch:
		for i in 5:
			var yy := lerpf(py - 2 * s, top.y + 2, i / 5.0)
			var xx := lerpf(px, top.x, i / 5.0)
			line(Vector2(xx - w * 0.8, yy), Vector2(xx + w * 0.2, yy - 0.4 * s), col("2a2420"), 0.9 * s)
	else:
		line(Vector2(px - w * 0.5, py - 1 * s), Vector2(top.x - w * 0.3, top.y + 2), cols[2], 0.8 * s)
		line(Vector2(px + w * 0.4, py - 2 * s), Vector2(top.x + w * 0.2, top.y + 4), cols[0], 0.7 * s)

func _tree_broad(px: float, py: float, s: float, sw: float, vi: int) -> void:
	var P := pal()
	ell(Vector2(px + 8 * s, py + 0.5), 16 * s, 5 * s, Color(0.05, 0.04, 0.02, 0.28))
	if P.snow:
		_tree_bare(px, py, s, sw, vi)
		return
	var cols: Array = P.leaf[vi]
	var lean := 3.0 * s if biome == 2 else 0.0
	var ch := (25.0 + vi * 2.0) * s
	var rx := (15.0 - (1.5 if vi == 2 else 0.0)) * s
	var ry := 12.5 * s
	if biome == 2:
		rx *= 0.9
		ry *= 0.85
		ch -= 2 * s
	var top := Vector2(px + sw * 0.5 + lean * 0.6, py - ch + ry * 0.4)
	_trunk(px, py, s, top, 2.3, P.trunk, vi == 2 and biome == 0)
	# branch hints
	line(top + Vector2(0, 2 * s), top + Vector2(-6 * s, -4 * s), P.trunk[1], 1.3 * s)
	line(top + Vector2(0, 1 * s), top + Vector2(5 * s, -5 * s), P.trunk[0], 1.2 * s)
	_canopy(px + sw + lean, py - ch, rx, ry, s, cols, 100 + vi * 37 + biome * 7, 9 + vi)

func _branch(p: Vector2, ang: float, ln: float, w: float, depth: int, rng: RandomNumberGenerator, cols: Array, snow: Color) -> void:
	var e := p + Vector2(cos(ang), sin(ang)) * ln
	line(p, e, cols[1] if depth < 2 else cols[0], w)
	if depth >= 2 and absf(cos(ang)) > 0.25:
		line(p + Vector2(0, -w * 0.45), e + Vector2(0, -w * 0.45), snow, maxf(0.6, w * 0.6))
	if depth >= 4 or ln < 2.0:
		return
	var n := 2 if depth > 0 else 3
	for i in n:
		var da := (rng.randf() - 0.5) * 1.1 + (i - (n - 1) * 0.5) * 0.55
		_branch(e, ang + da, ln * (0.62 + rng.randf() * 0.15), w * 0.65, depth + 1, rng, cols, snow)

func _tree_bare(px: float, py: float, s: float, sw: float, vi: int) -> void:
	var P := pal()
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + vi * 13
	var top := Vector2(px + sw * 0.4, py - 13 * s)
	_trunk(px, py, s, top, 2.2, P.trunk, false)
	var snow := col("e8eef2")
	# twiggy haze to give the crown mass
	var hz := Color(P.trunk[1], 0.13)
	for i in 6:
		var a := TAU * i / 6.0 + 0.4
		ell(Vector2(px + sw + cos(a) * 6 * s, py - 28 * s + sin(a) * 5 * s), 7 * s, 5.5 * s, hz)
	_branch(top, -PI * 0.5, 9.0 * s, 2.4 * s, 0, rng, P.trunk, snow)
	_branch(top + Vector2(0, 3 * s), -PI * 0.5 - 0.9, 7.0 * s, 1.8 * s, 1, rng, P.trunk, snow)
	_branch(top + Vector2(0, 2 * s), -PI * 0.5 + 0.9, 7.0 * s, 1.8 * s, 1, rng, P.trunk, snow)
	for i in 5:
		var p := Vector2(px + sw + (rng.randf() - 0.5) * 18 * s, py - (22 + rng.randf() * 12) * s)
		ell(p, (1.8 + rng.randf()) * s, 0.9 * s, snow)

func _tree_pine(px: float, py: float, s: float, sw: float, vi: int) -> void:
	var P := pal()
	var cols: Array = P.pine
	if biome == 1 and vi == 2:
		cols = P.larch
	var n := 4 + (1 if vi > 0 else 0)
	var hc := (44.0 + vi * 3.0) * s
	var wb := (13.5 - vi * 1.2) * s
	if biome == 2:
		hc -= 4 * s
	ell(Vector2(px + 7 * s, py + 0.5), wb * 1.05, 4.5 * s, Color(0.05, 0.04, 0.02, 0.3))
	rect(Rect2(px - 1.6 * s, py - 8 * s, 3.2 * s, 8 * s), P.trunk[1])
	rect(Rect2(px + 0.2 * s, py - 8 * s, 1.4 * s, 8 * s), P.trunk[0])
	for i in n:
		var f := i / float(n - 1)
		var yb := py - 5 * s - i * (hc - 14 * s) / n
		var w := lerpf(wb, 4.5 * s, f)
		var th := (hc / n) * 1.75
		var off := sw * (i + 1.0) / n
		var cx := px + off
		var A := Vector2(cx - w, yb)
		var R := Vector2(cx + w, yb)
		var top := Vector2(px + sw * (i + 1.6) / n, yb - th)
		var M1 := A.lerp(top, 0.48)
		var N1 := A.lerp(top, 0.4) + Vector2(w * 0.22, 0.0)
		var M2 := R.lerp(top, 0.48)
		var N2 := R.lerp(top, 0.4) - Vector2(w * 0.22, 0.0)
		var D1 := Vector2(cx + w * 0.5, yb + 1.6 * s)
		var D2 := Vector2(cx, yb + 0.8 * s)
		var D3 := Vector2(cx - w * 0.5, yb + 1.8 * s)
		var pts := PackedVector2Array([A, N1, M1, top, M2, N2, R, D1, D2, D3])
		poly(pts, cols[1])
		# shaded right half
		poly(PackedVector2Array([top, M2, N2, R, D1, D2, Vector2(cx + w * 0.08, yb - th * 0.3)]), (cols[0] as Color).lerp(cols[1], 0.35))
		# lit left needles
		var lit: Color = cols[2]
		poly(PackedVector2Array([A + Vector2(w * 0.18, -0.6 * s), N1 + Vector2(w * 0.05, 0.4), M1 + Vector2(w * 0.12, 0.6), top + Vector2(-0.3, 2.2 * s), Vector2(cx - w * 0.1, yb - th * 0.25)]), lit)
		for j in 3:
			var q := A.lerp(top, 0.15 + j * 0.22) + Vector2(w * 0.2, 0.5 * s)
			line(q, q + Vector2(w * 0.3, 1.2 * s), Color(cols[3], 0.8), 0.7 * s)
		for j in 2:
			var q := R.lerp(top, 0.2 + j * 0.3) - Vector2(w * 0.25, -0.5 * s)
			line(q, q + Vector2(-w * 0.25, 1.2 * s), Color(cols[0], 0.8), 0.7 * s)
		pl(pts, Color(cols[0].darkened(0.4), 0.9), 0.9 * s)
		if P.snow:
			var sc := col("e6ecf0")
			poly(PackedVector2Array([M1.lerp(top, 0.25), top, M2.lerp(top, 0.25), Vector2(cx + w * 0.1, yb - th * 0.5)]), sc)
			line(A + Vector2(1.0, -0.8), N1 + Vector2(0, -0.5), sc, 1.4 * s)
			line(D3 + Vector2(-1, -1.2 * s), A.lerp(D3, 0.5) + Vector2(1, -1.2 * s), sc, 1.2 * s)

# ---------------------------------------------------------------- rocks
func rock(n: Dictionary) -> void:
	var k: float = 0.5 + 0.5 * minf(1.0, float(n.amt) / 24.0)
	var px: float = n.x * T + T * 0.5
	var py: float = n.y * T + T * 0.82
	var v: float = n.v
	_sprite(8 + clampi(int(v * 3.0), 0, 2), Vector2(px, py), k, 0.0)

func _rock_body(px: float, py: float, s: float, vi: int) -> void:
	var P := pal()
	var rc: Array = P.rock
	ell(Vector2(px + 4 * s, py + 0.5), 15 * s, 4.5 * s, Color(0.05, 0.04, 0.02, 0.3))
	var rng := RandomNumberGenerator.new()
	rng.seed = 400 + vi * 19
	# secondary stones behind/beside
	if vi != 1:
		_boulder(px + 9 * s, py - 1 * s, 5.5 * s, rng, rc, P, false)
	_boulder(px - 1 * s, py, (12.5 if vi != 2 else 11.0) * s, rng, rc, P, vi == 2)
	if vi == 1:
		_boulder(px + 9 * s, py + 1 * s, 5.0 * s, rng, rc, P, false)
		_boulder(px - 10 * s, py + 1.5 * s, 4.0 * s, rng, rc, P, false)
	else:
		_boulder(px - 9 * s, py + 1.5 * s, 4.2 * s, rng, rc, P, vi == 2)

func _boulder(cx: float, by: float, r: float, rng: RandomNumberGenerator, rc: Array, P: Dictionary, cut: bool) -> void:
	var hgt := r * (0.95 + rng.randf() * 0.2)
	var pts := PackedVector2Array()
	if cut:
		# squared quarry block
		pts = PackedVector2Array([Vector2(cx - r, by), Vector2(cx - r, by - hgt * 0.62), Vector2(cx - r * 0.55, by - hgt),
			Vector2(cx + r * 0.9, by - hgt), Vector2(cx + r, by - hgt * 0.62), Vector2(cx + r, by)])
	else:
		var n := 7
		for i in n:
			var a := PI + PI * i / float(n - 1)
			var rr := 1.0 + (rng.randf() - 0.5) * 0.25
			pts.append(Vector2(cx + cos(a) * r * rr, by + sin(a) * hgt * rr))
		pts[0] = Vector2(cx - r, by)
		pts[n - 1] = Vector2(cx + r, by)
	poly(pts, rc[1])
	# top face (lit)
	var tf := PackedVector2Array()
	if cut:
		tf = PackedVector2Array([pts[1], pts[2], pts[3], pts[4]])
	else:
		tf = PackedVector2Array([pts[1], pts[2], pts[3], pts[4], Vector2(cx + r * 0.15, by - hgt * 0.45), Vector2(cx - r * 0.55, by - hgt * 0.3)])
	poly(tf, rc[2])
	poly(PackedVector2Array([pts[2] + Vector2(r * 0.1, r * 0.12), pts[3] + Vector2(-r * 0.05, r * 0.2), Vector2(cx - r * 0.25, by - hgt * 0.55)]), rc[3])
	# shadow side
	var sd := PackedVector2Array([Vector2(cx + r * 0.2, by - hgt * 0.5), pts[pts.size() - 2], pts[pts.size() - 1], Vector2(cx + r * 0.1, by)])
	poly(sd, rc[0])
	pl(pts, Color(col(INK), 0.9), maxf(0.8, r * 0.08))
	line(Vector2(cx - r * 0.2, by - hgt * 0.6), Vector2(cx + r * 0.05, by - hgt * 0.25), Color(col(INK), 0.5), 0.8)
	if cut:
		for i in 3:
			var yy := by - hgt * (0.15 + i * 0.15)
			line(Vector2(cx - r * 0.9, yy), Vector2(cx - r * 0.5, yy + 0.5), Color(rc[0], 0.6), 0.7)
	if P.snow:
		poly(PackedVector2Array([pts[1] + Vector2(0.5, 0.5), pts[2], pts[3], pts[4] + Vector2(-0.5, 0.5), Vector2(cx, by - hgt * 0.62)]), col("e8eef2"))
	elif biome != 1:
		ell(Vector2(cx - r * 0.45, by - hgt * 0.62), r * 0.3, r * 0.12, Color(P.moss, 0.75))

# ---------------------------------------------------------------- bushes
const BERRY_SPOTS := [Vector2(-6, -9), Vector2(4, -12), Vector2(0, -6), Vector2(7, -6), Vector2(-2, -13), Vector2(-9, -5)]

func bush(n: Dictionary) -> void:
	var px: float = n.x * T + T * 0.5
	var py: float = n.y * T + T * 0.8
	var v: float = n.v
	_sprite(6 + (1 if v > 0.5 else 0), Vector2(px, py), 1.0, 0.0)
	var bc := col("5a1424") if biome != 3 else col("a01c22")
	var hi := col("c25466") if biome != 3 else col("ff7a6a")
	for i in mini(int(n.amt), 6):
		var p: Vector2 = Vector2(px, py) + BERRY_SPOTS[i]
		circ(p + Vector2(0.6, 0.6), 1.9, col("1a0a0c"))
		circ(p, 1.7, bc)
		circ(p + Vector2(1.6, 0.6), 1.3, bc)
		circ(p + Vector2(-0.5, -0.6), 0.6, hi)

func _bush_body(px: float, py: float, s: float, vi: int) -> void:
	var P := pal()
	var bc: Array = P.bush
	ell(Vector2(px + 4 * s, py + 0.5), 13 * s, 4 * s, Color(0.05, 0.04, 0.02, 0.28))
	# thorny canes
	var rng := RandomNumberGenerator.new()
	rng.seed = 700 + vi
	for i in 5:
		var a := PI + 0.4 + i * 0.55
		var e := Vector2(px + cos(a) * 13 * s, py - 6 * s + sin(a) * 9 * s)
		line(Vector2(px + (i - 2) * 2.0, py), e, col("3a2418"), 1.0 * s)
	var cols := [bc[0], bc[1], bc[2], bc[3], (bc[3] as Color).lightened(0.25)]
	_canopy(px, py - 8 * s, 11 * s, 7.5 * s, s * 0.82, cols, 300 + vi * 11 + biome, 6)
	if P.snow:
		for i in 6:
			var p := Vector2(px + (rng.randf() - 0.6) * 16 * s, py - (10 + rng.randf() * 6) * s)
			ell(p, (2.0 + rng.randf()) * s, 0.9 * s, col("e8eef2"))

# ---------------------------------------------------------------- the dead
func body(pos: Vector2, t: float) -> void:
	var x := pos.x
	var y := pos.y
	# disturbed earth
	ell(Vector2(x + 1, y + 1.5), 13, 4.2, Color(0.12, 0.08, 0.05, 0.35))
	ell(Vector2(x + 2, y + 2), 10, 2.6, Color(0, 0, 0, 0.18))
	# shroud: long wrapped form, head to the left
	var pts := PackedVector2Array()
	for i in 13:
		var a := PI * 0.5 + PI * i / 12.0
		pts.append(Vector2(x - 7 + cos(a) * 3.6, y - 2.5 + sin(a) * 3.2))
	pts.append(Vector2(x + 6, y - 5.4))
	for i in 9:
		var a := -PI * 0.5 + PI * i / 8.0
		pts.append(Vector2(x + 8 + cos(a) * 2.4, y - 2.5 + sin(a) * 2.9))
	pts.append(Vector2(x + 6, y + 0.4))
	poly(pts, col("cfc6ae"))
	poly(PackedVector2Array([Vector2(x - 9, y - 0.8), Vector2(x + 8, y - 1.0), Vector2(x + 8.5, y + 0.2), Vector2(x - 8, y + 0.6)]), col("a89e86"))
	ell(Vector2(x - 6, y - 4), 3.0, 1.1, col("e6dfcc"))
	ell(Vector2(x + 1, y - 4.4), 5.0, 1.0, col("e6dfcc"))
	pl(pts, Color(col(INK), 0.85), 0.9)
	for xx in [-4.0, 1.0, 5.5]:
		line(Vector2(x + xx, y - 5.6), Vector2(x + xx + 0.6, y + 0.5), col("6a5a44"), 0.8)
	# a few wildflowers laid beside
	var fl := [Vector2(-3, 3), Vector2(2, 3.4), Vector2(6, 2.6)]
	for i in fl.size():
		var p: Vector2 = Vector2(x, y) + fl[i]
		line(p, p + Vector2(-2.4, -0.6), col("4a5a2a"), 0.7)
		circ(p, 0.9, col(["d8cfa8", "b9a2c8", "d8b44a"][i]))

# ======================================================================= buildings
func _shadow_rect(x: float, y: float, w: float, h: float) -> void:
	poly(PackedVector2Array([Vector2(x + 2, y + h), Vector2(x + w, y + h), Vector2(x + w + 7, y + h + 3.5), Vector2(x + 7, y + h + 3.5)]), Color(0.04, 0.03, 0.02, 0.26))

func _stone_wall(r: Rect2, k: Color, seed_: int, rh: float = 4.0) -> void:
	rect(r, k)
	var rows := maxi(1, int(r.size.y / rh))
	var hgt := r.size.y / rows
	for i in rows:
		var yy := r.position.y + i * hgt
		var xx := r.position.x - (hh(seed_ + i) * 5.0)
		var j := 0
		while xx < r.end.x:
			var bw := 5.0 + hh(seed_ * 7 + i * 31 + j) * 5.0
			var x0 := maxf(xx, r.position.x)
			var x1 := minf(xx + bw, r.end.x)
			var hv := hh(seed_ * 13 + i * 17 + j * 3)
			if x1 - x0 > 0.6:
				if hv < 0.33:
					rect(Rect2(x0, yy, x1 - x0, hgt), Color(1, 0.97, 0.9, 0.12))
				elif hv > 0.72:
					rect(Rect2(x0, yy, x1 - x0, hgt), Color(0, 0, 0, 0.1))
				if x1 < r.end.x - 0.5:
					line(Vector2(x1, yy + 0.3), Vector2(x1, yy + hgt - 0.3), Color(0.1, 0.08, 0.06, 0.45), 0.7)
			xx += bw
			j += 1
		if i > 0:
			line(Vector2(r.position.x, yy), Vector2(r.end.x, yy), Color(0.1, 0.08, 0.06, 0.45), 0.7)
	# light falls from the left
	rect(Rect2(r.position.x + r.size.x * 0.6, r.position.y, r.size.x * 0.4, r.size.y), Color(0, 0, 0, 0.1))
	rect(Rect2(r.position.x, r.end.y - 2, r.size.x, 2), Color(0, 0, 0, 0.18))

func _timber_wall(r: Rect2, plaster: Color, seed_: int, braces: bool = true) -> void:
	var tim := col("33251a")
	rect(r, plaster)
	rect(Rect2(r.position.x, r.end.y - r.size.y * 0.35, r.size.x, r.size.y * 0.35), Color(0.3, 0.22, 0.12, 0.12))
	rect(Rect2(r.position.x + r.size.x * 0.6, r.position.y, r.size.x * 0.4, r.size.y), Color(0, 0, 0, 0.1))
	var n := maxi(2, int(r.size.x / 11.0))
	var step := r.size.x / n
	for i in n + 1:
		var xx := r.position.x + i * step
		xx = clampf(xx, r.position.x + 0.8, r.end.x - 0.8)
		line(Vector2(xx, r.position.y), Vector2(xx, r.end.y), tim, 1.6)
	line(Vector2(r.position.x, r.position.y + 0.8), Vector2(r.end.x, r.position.y + 0.8), tim, 1.8)
	line(Vector2(r.position.x, r.end.y - 0.8), Vector2(r.end.x, r.end.y - 0.8), tim, 1.8)
	if r.size.y > 9:
		var my := r.position.y + r.size.y * 0.5
		line(Vector2(r.position.x, my), Vector2(r.end.x, my), tim, 1.2)
	if braces:
		for i in n:
			if hh(seed_ + i) < 0.55:
				var x0 := r.position.x + i * step
				if hh(seed_ * 3 + i) < 0.5:
					line(Vector2(x0, r.end.y), Vector2(x0 + step, r.position.y), tim, 1.2)
				else:
					line(Vector2(x0, r.position.y), Vector2(x0 + step, r.end.y), tim, 1.2)

func _plank_wall(r: Rect2, k: Color, seed_: int) -> void:
	rect(r, k)
	var n := int(r.size.x / 3.2)
	for i in n:
		var xx := r.position.x + (i + 0.5) * r.size.x / n
		line(Vector2(xx, r.position.y), Vector2(xx, r.end.y), Color(0.08, 0.05, 0.03, 0.4), 0.7)
		if hh(seed_ + i) > 0.6:
			rect(Rect2(xx - r.size.x / n + 0.4, r.position.y, r.size.x / n - 0.8, r.size.y), Color(1, 0.95, 0.85, 0.08))
	rect(Rect2(r.position.x + r.size.x * 0.6, r.position.y, r.size.x * 0.4, r.size.y), Color(0, 0, 0, 0.12))
	rect(Rect2(r.position.x, r.end.y - 2, r.size.x, 2), Color(0, 0, 0, 0.18))

func _window(x: float, y: float, w: float, h: float, night: bool, shutters: bool = true) -> void:
	rect(Rect2(x - 1, y - 1, w + 2, h + 2), col("2a1f16"))
	if night:
		rect(Rect2(x, y, w, h), col("f2b65a"))
		rect(Rect2(x, y, w, h * 0.45), col("ffd98a"))
	else:
		rect(Rect2(x, y, w, h), col("1c1814"))
		rect(Rect2(x, y, w * 0.45, h * 0.4), Color(0.6, 0.62, 0.6, 0.25))
	line(Vector2(x + w * 0.5, y), Vector2(x + w * 0.5, y + h), col("2a1f16"), 0.8)
	if shutters:
		rect(Rect2(x - 3, y - 0.5, 2.2, h + 1), col("4c3a28"))
		rect(Rect2(x + w + 0.8, y - 0.5, 2.2, h + 1), col("3c2c1e"))

func _door(cx: float, by: float, w: float, h: float, arched: bool = true) -> void:
	var x := cx - w * 0.5
	var pts := PackedVector2Array([Vector2(x, by), Vector2(x, by - h + (w * 0.5 if arched else 0.0))])
	if arched:
		for i in 7:
			var a := PI + PI * i / 6.0
			pts.append(Vector2(cx + cos(a) * w * 0.5, by - h + w * 0.5 + sin(a) * w * 0.5))
	else:
		pts.append(Vector2(x + w, by - h))
	pts.append(Vector2(x + w, by))
	poly(pts, col("3e2a1a"))
	for i in range(1, 4):
		var xx := x + w * i / 4.0
		line(Vector2(xx, by - h + (w * 0.2 if arched else 0.0)), Vector2(xx, by), col("231710"), 0.6)
	line(Vector2(x + 0.5, by - h * 0.35), Vector2(x + w * 0.7, by - h * 0.35), col("15100c"), 0.8)
	line(Vector2(x + 0.5, by - h * 0.7), Vector2(x + w * 0.7, by - h * 0.7), col("15100c"), 0.8)
	pl(pts, col("1c140e"), 0.9)

# roofs ------------------------------------------------------------
# A hipped roof seen from the front-above. eL/eR = front eave corners, ridge from rL to rR,
# back eave corners at eL/eR shifted up by d.
func _roof(eL: Vector2, eR: Vector2, rL: Vector2, rR: Vector2, d: float, kind: String, base_c: Color, seed_: int) -> void:
	var bL := eL + Vector2(0, -d)
	var bR := eR + Vector2(0, -d)
	var lit := base_c.lightened(0.16)
	var dark := base_c.darkened(0.3)
	var ink := Color(col(INK), 0.9)
	# hip ends
	var hl := PackedVector2Array([eL, bL, rL])
	var hr := PackedVector2Array([eR, rR, bR])
	if rL.x > bL.x + 0.5:
		poly(hl, lit)
		_roof_tex(PackedVector2Array([eL, rL, rL, bL]), kind, lit, seed_ + 5, 0.6)
	if rR.x < bR.x - 0.5:
		poly(hr, dark)
		_roof_tex(PackedVector2Array([eR, bR, rR, rR]), kind, dark, seed_ + 9, 0.6)
	var fr := PackedVector2Array([eL, eR, rR, rL])
	poly(fr, base_c)
	_roof_tex(fr, kind, base_c, seed_, 1.0)
	# lighting gradient on front slope: lighter near the ridge
	quad(rL.lerp(eL, 0.0), rR, rR.lerp(eR, 0.3), rL.lerp(eL, 0.3), Color(1, 0.95, 0.85, 0.08))
	quad(eL.lerp(rL, 0.18), eR.lerp(rR, 0.18), eR, eL, Color(0, 0, 0, 0.16))
	if biome == 3:
		_snow_quad(eL, eR, rR, rL, seed_)
		if rL.x > bL.x + 0.5:
			poly(PackedVector2Array([eL.lerp(rL, 0.45), bL.lerp(rL, 0.45), rL]), Color(0.92, 0.94, 0.96, 0.9))
		if rR.x < bR.x - 0.5:
			poly(PackedVector2Array([eR.lerp(rR, 0.45), rR, bR.lerp(rR, 0.45)]), Color(0.8, 0.84, 0.88, 0.9))
	# outlines
	var sil := PackedVector2Array([eL, eR])
	if rR.x < bR.x - 0.5:
		sil.append(bR)
	sil.append(rR)
	sil.append(rL)
	if rL.x > bL.x + 0.5:
		sil.append(bL)
	pl(sil, ink, 1.0)
	line(rL, rR, ink, 1.0)
	if rL.x > bL.x + 0.5:
		line(eL, rL, Color(ink, 0.55), 0.8)
	if rR.x < bR.x - 0.5:
		line(eR, rR, Color(ink, 0.55), 0.8)
	if kind == "thatch" and biome != 3:
		# weathered, mossy upper courses
		quad(rL, rR, rR.lerp(eR, 0.35), rL.lerp(eL, 0.35), Color(0.25, 0.27, 0.15, 0.22))
		for i in 7:
			var u := hh(seed_ + 50 + i)
			var v := 0.05 + hh(seed_ + 60 + i) * 0.3
			var p := _q(eL, eR, rR, rL, u, 1.0 - v)
			ell(p, 3.0 + hh(i) * 2.0, 1.2, Color(0.3, 0.36, 0.16, 0.35))
	if kind == "thatch":
		# thick rolled eave and ridge cap
		line(eL + Vector2(0, -1), eR + Vector2(0, -1), base_c.darkened(0.45), 2.6)
		line(eL + Vector2(1, -2.4), eR + Vector2(-1, -2.4), base_c.lightened(0.1), 0.8)
		line(rL + Vector2(0, 1), rR + Vector2(0, 1), base_c.darkened(0.25), 2.6)
		var n := int((rR.x - rL.x) / 4.0)
		for i in n:
			var p := rL.lerp(rR, (i + 0.5) / n)
			line(p + Vector2(-1.5, 0), p + Vector2(1.5, 2.2), base_c.darkened(0.5), 0.6)
			line(p + Vector2(1.5, 0), p + Vector2(-1.5, 2.2), base_c.darkened(0.5), 0.6)
	else:
		line(rL, rR, base_c.darkened(0.45), 1.8)

func _snow_quad(e0: Vector2, e1: Vector2, r1: Vector2, r0: Vector2, seed_: int) -> void:
	# snow lying on the upper part of a roof slope, with a ragged lower edge
	var pts := PackedVector2Array([r0, r1])
	var n := 7
	for i in n + 1:
		var u := 1.0 - i / float(n)
		var v := 0.45 + hh(seed_ + i * 7) * 0.25
		pts.append(_q(e0, e1, r1, r0, u, v))
	poly(pts, Color(0.92, 0.94, 0.96, 0.95))
	line(r0, r1, Color(1, 1, 1, 0.9), 1.2)

func _roof_tex(q: PackedVector2Array, kind: String, k: Color, seed_: int, dens: float) -> void:
	var e0 := q[0]
	var e1 := q[1]
	var r1 := q[2]
	var r0 := q[3]
	var area := absf((e1.x - e0.x) * (e0.y - r0.y)) + 10.0
	match kind:
		"thatch":
			var dk := k.darkened(0.32)
			var lt := k.lightened(0.18)
			var rows := maxi(3, int(absf(e0.y - r0.y) / 4.0))
			for i in range(1, rows):
				var v := i / float(rows)
				line(_q(e0, e1, r1, r0, 0.0, v), _q(e0, e1, r1, r0, 1.0, v), Color(dk, 0.35), 0.8)
			var n := int(area / 7.0 * dens)
			for i in n:
				var u := hh(seed_ + i * 3)
				var v := hh(seed_ + i * 3 + 1)
				var p := _q(e0, e1, r1, r0, u, v)
				var up := (_q(e0, e1, r1, r0, u, minf(1.0, v + 0.12)) - p)
				var cl := dk if hh(seed_ + i * 3 + 2) < 0.55 else lt
				line(p, p + up.normalized() * 2.6, Color(cl, 0.7), 0.6)
		"slate", "shingle":
			var rows := maxi(3, int(absf(e0.y - r0.y) / (3.0 if kind == "slate" else 3.6)))
			var dk := k.darkened(0.4)
			for i in range(0, rows):
				var v0 := i / float(rows)
				var v1 := (i + 1) / float(rows)
				var a := _q(e0, e1, r1, r0, 0.0, v1)
				var b := _q(e0, e1, r1, r0, 1.0, v1)
				line(a, b, Color(dk, 0.5), 0.7)
				var wlen := absf(b.x - a.x)
				var n := int(wlen / (4.0 if kind == "slate" else 3.2))
				for j in n:
					var u := (j + (0.5 if i % 2 == 0 else 0.0) + hh(seed_ + i * 13 + j) * 0.2) / float(n)
					if u >= 1.0:
						continue
					var p0 := _q(e0, e1, r1, r0, u, v0)
					var p1 := _q(e0, e1, r1, r0, u, v1)
					line(p0, p1, Color(dk, 0.4), 0.6)
					var hv := hh(seed_ + i * 7 + j * 5)
					if hv > 0.7:
						var p2 := _q(e0, e1, r1, r0, minf(1.0, u + 0.6 / n), v0)
						quad(p0, p2, _q(e0, e1, r1, r0, minf(1.0, u + 0.6 / n), v1), p1, Color(1, 1, 1, 0.08 * dens))

# gable-front roof: front gable triangle facing the viewer, two slopes running back
func _gable_roof(xl: float, xr: float, wall_top: float, apex_h: float, d: float, o: float, kind: String, base_c: Color, seed_: int) -> void:
	var cx := (xl + xr) * 0.5
	var ap := Vector2(cx, wall_top - apex_h)
	var fl := Vector2(xl - o, wall_top + o * 0.6)
	var fr := Vector2(xr + o, wall_top + o * 0.6)
	var lit := base_c.lightened(0.12)
	var dark := base_c.darkened(0.28)
	var L := PackedVector2Array([fl, ap, ap + Vector2(0, -d), fl + Vector2(0, -d)])
	var R := PackedVector2Array([ap, fr, fr + Vector2(0, -d), ap + Vector2(0, -d)])
	poly(L, lit)
	_roof_tex(PackedVector2Array([fl, ap, ap + Vector2(0, -d), fl + Vector2(0, -d)]), kind, lit, seed_, 0.9)
	poly(R, dark)
	_roof_tex(PackedVector2Array([fr, ap, ap + Vector2(0, -d), fr + Vector2(0, -d)]), kind, dark, seed_ + 3, 0.9)
	var ink := Color(col(INK), 0.9)
	pl(PackedVector2Array([fl, ap, fr, fr + Vector2(0, -d), ap + Vector2(0, -d), fl + Vector2(0, -d)]), ink, 1.0)
	if biome == 3:
		_snow_quad(fl, ap, ap + Vector2(0, -d), fl + Vector2(0, -d), seed_)
		_snow_quad(fr, ap, ap + Vector2(0, -d), fr + Vector2(0, -d), seed_ + 1)
	line(ap, ap + Vector2(0, -d), base_c.darkened(0.5), 1.6)
	# barge boards on the front edge
	line(fl, ap, base_c.darkened(0.5) if kind != "thatch" else base_c.darkened(0.4), 2.2)
	line(ap, fr, base_c.darkened(0.55), 2.2)

# ----------------------------------------------------------------
func building_body(b: Dictionary, t: float, night: bool) -> void:
	var d: Dictionary = Defs.B[b.type]
	var x: float = float(b.x) * T
	var y: float = float(b.y) * T
	var w: float = float(d.w) * T
	var h: float = float(d.h) * T
	var sd := int(b.x) * 7 + int(b.y) * 13
	match b.type:
		"hall": _b_hall(x, y, w, h, t, night, sd)
		"house": _b_house(x, y, w, h, t, night, sd)
		"store": _b_store(x, y, w, h, t, night, sd)
		"mill": _b_mill(x, y, w, h, t, night, sd, bool(b.get("busy", false)))
		"mason": _b_mason(x, y, w, h, t, night, sd, bool(b.get("busy", false)))
		"farm": _b_farm(x, y, w, h, t, int(b.get("crop", 0)), float(b.get("grow", 0.0)), sd)
		"well": _b_well(x, y, w, h, t, sd)
		"tower": _b_tower(x, y, w, h, t, night, sd)
		"graveyard": _b_graveyard(x, y, w, h, t, int(b.get("graves", 0)), sd)
		"castle": _b_castle(x, y, w, h, t, night, sd)
		"gristmill": _b_gristmill(x, y, w, h, t, night, sd)
		"bakery": _b_bakery(x, y, w, h, t, night, sd)
		"smokehouse": _b_smokehouse(x, y, w, h, t, night, sd)
		_: _b_house(x, y, w, h, t, night, sd)

func _pennant(p: Vector2, t: float, ln: float, k: Color, k2: Color, ph: float) -> void:
	line(p + Vector2(0, ln * 0.9), p + Vector2(0, -2), col("2a1f16"), 1.2)
	circ(p + Vector2(0, -2.2), 0.9, col("b8963a"))
	var pts := PackedVector2Array()
	var n := 6
	for i in n + 1:
		var f := i / float(n)
		pts.append(p + Vector2(f * ln, sin(t * 4.0 + ph - f * 3.0) * 1.6 * f + f * 1.5))
	for i in range(n, -1, -1):
		var f := i / float(n)
		var hw := (1.0 - f) * ln * 0.22 + 0.4
		pts.append(p + Vector2(f * ln, sin(t * 4.0 + ph - f * 3.0) * 1.6 * f + f * 1.5 + hw * 2.0))
	poly(pts, k)
	var mid := PackedVector2Array()
	for i in 4:
		var f := i / 3.0 * 0.7
		var hw := (1.0 - f) * ln * 0.22 + 0.4
		mid.append(p + Vector2(f * ln, sin(t * 4.0 + ph - f * 3.0) * 1.6 * f + f * 1.5 + hw * 0.85))
	ci.draw_polyline(mid, ca(k2), 1.0, true)
	pl(pts, Color(col(INK), 0.7), 0.7)

func _chimney(x: float, top: float, bot: float) -> void:
	rect(Rect2(x, top, 6, bot - top), col("6e675c"))
	rect(Rect2(x + 3.5, top, 2.5, bot - top), Color(0, 0, 0, 0.25))
	for i in int((bot - top) / 3.0):
		line(Vector2(x, top + i * 3 + 3), Vector2(x + 6, top + i * 3 + 3), Color(0, 0, 0, 0.3), 0.6)
	rect(Rect2(x - 1, top - 1.5, 8, 2.5), col("57514a"))
	frame(Rect2(x, top, 6, bot - top), Color(col(INK), 0.8), 0.8)

func _b_house(x: float, y: float, w: float, h: float, t: float, night: bool, sd: int) -> void:
	# peasant cottage: low wattle-and-daub walls, heavy thatch, stone chimney
	var gy := y + h - 3
	_shadow_rect(x + 7, gy - 16, w - 14, 16)
	var wall := Rect2(x + 9, gy - 14, w - 18, 14)
	_timber_wall(wall, col("bfae8a"), sd, true)
	_window(x + 14, gy - 10, 5, 5, night)
	_window(x + w - 19, gy - 10, 5, 5, night)
	_door(x + w * 0.5, gy, 7, 11, false)
	frame(wall, Color(col(INK), 0.8), 0.8)
	# heavy thatch
	_roof(Vector2(x + 4, gy - 10), Vector2(x + w - 4, gy - 10), Vector2(x + 21, y + 4), Vector2(x + w - 21, y + 4), 20, "thatch", col("8c7446"), sd)
	_chimney(x + w - 21, y - 4, y + 4)
	# a bit of daily life
	ell(Vector2(x + 6, gy + 1), 3, 1.2, Color(0, 0, 0, 0.25))
	rect(Rect2(x + 3.5, gy - 5, 5, 6), col("6a4e32"))
	line(Vector2(x + 3.5, gy - 3), Vector2(x + 8.5, gy - 3), col("2a1f16"), 0.7)
	frame(Rect2(x + 3.5, gy - 5, 5, 6), Color(col(INK), 0.8), 0.7)

func _b_hall(x: float, y: float, w: float, h: float, t: float, night: bool, sd: int) -> void:
	# manor house: stone ground floor, jettied timber-framed upper storey, steep slate roof
	var gy := y + h - 3
	_shadow_rect(x + 6, gy - 30, w - 12, 30)
	var g := Rect2(x + 8, gy - 14, w - 16, 14)
	_stone_wall(g, col("8c8676"), sd, 3.5)
	frame(g, Color(col(INK), 0.8), 0.8)
	var up := Rect2(x + 6, gy - 30, w - 12, 16)
	_timber_wall(up, col("cdbf9c"), sd + 3, true)
	rect(Rect2(up.position.x - 0.5, up.end.y - 1.2, up.size.x + 1, 2.4), col("2e2116"))
	frame(up, Color(col(INK), 0.8), 0.8)
	for wx in [x + 16, x + 30, x + w - 36, x + w - 22]:
		_window(wx, gy - 26, 5, 7, night, false)
	_window(x + 16, gy - 10, 5, 5, night)
	_window(x + w - 21, gy - 10, 5, 5, night)
	# stone porch with arched door
	var cx := x + w * 0.5
	rect(Rect2(cx - 8, gy - 16, 16, 16), col("958f7e"))
	rect(Rect2(cx + 2, gy - 16, 6, 16), Color(0, 0, 0, 0.12))
	_door(cx, gy, 9, 13, true)
	frame(Rect2(cx - 8, gy - 16, 16, 16), Color(col(INK), 0.8), 0.8)
	# heraldic shield over the door
	_shield_small(Vector2(cx, gy - 21), 3.2)
	# roof
	_roof(Vector2(x + 2, gy - 27), Vector2(x + w - 2, gy - 27), Vector2(x + 20, y - 8), Vector2(x + w - 20, y - 8), 24, "slate", col("4e535a"), sd)
	_chimney(x + 22, y - 18, y - 6)
	_chimney(x + w - 28, y - 18, y - 6)
	# front cross-gable over the porch
	var tri := PackedVector2Array([Vector2(cx - 10, gy - 30), Vector2(cx, gy - 42), Vector2(cx + 10, gy - 30)])
	poly(tri, col("cdbf9c"))
	line(Vector2(cx, gy - 42), Vector2(cx, gy - 30), col("33251a"), 1.4)
	line(Vector2(cx - 6, gy - 30), Vector2(cx, gy - 37), col("33251a"), 1.1)
	line(Vector2(cx + 6, gy - 30), Vector2(cx, gy - 37), col("33251a"), 1.1)
	pl(tri, Color(col(INK), 0.8), 0.8)
	line(Vector2(cx - 12, gy - 29), Vector2(cx, gy - 43.5), col("2e2116"), 2.0)
	line(Vector2(cx + 12, gy - 29), Vector2(cx, gy - 43.5), col("2e2116"), 2.0)
	# banner on the ridge
	_pennant(Vector2(x + w * 0.5 + 6, y - 30), t, 13, col("7e1d1d"), col("c9a03a"), 0.0)

func _shield_small(p: Vector2, s: float) -> void:
	var pts := PackedVector2Array([p + Vector2(-1, -1.1) * s, p + Vector2(1, -1.1) * s, p + Vector2(1, 0.2) * s, p + Vector2(0, 1.3) * s, p + Vector2(-1, 0.2) * s])
	poly(pts, col("7e1d1d"))
	poly(PackedVector2Array([p + Vector2(-1, -0.2) * s, p + Vector2(0, -0.9) * s, p + Vector2(1, -0.2) * s, p + Vector2(1, 0.35) * s, p + Vector2(0, -0.35) * s, p + Vector2(-1, 0.35) * s]), col("c9a03a"))
	pl(pts, col(INK), 0.8)

func _barrel(p: Vector2, s: float = 1.0) -> void:
	ell(p + Vector2(1.5, 0.5), 3.5 * s, 1.2 * s, Color(0, 0, 0, 0.25))
	var r := Rect2(p.x - 2.8 * s, p.y - 7 * s, 5.6 * s, 7 * s)
	rect(r, col("6e4c2e"))
	rect(Rect2(p.x + 0.6 * s, p.y - 7 * s, 2.2 * s, 7 * s), Color(0, 0, 0, 0.25))
	line(Vector2(r.position.x, p.y - 5.5 * s), Vector2(r.end.x, p.y - 5.5 * s), col("3a3530"), 0.9)
	line(Vector2(r.position.x, p.y - 1.5 * s), Vector2(r.end.x, p.y - 1.5 * s), col("3a3530"), 0.9)
	ell(Vector2(p.x, p.y - 7 * s), 2.8 * s, 1.0 * s, col("8a6440"))
	frame(r, Color(col(INK), 0.8), 0.7)

func _sack(p: Vector2, s: float = 1.0) -> void:
	ell(p + Vector2(1.5, 0.3), 3.5 * s, 1.2 * s, Color(0, 0, 0, 0.25))
	var pts := PackedVector2Array([p + Vector2(-3, 0) * s, p + Vector2(-3.2, -3.5) * s, p + Vector2(-1.5, -6) * s, p + Vector2(-0.5, -7.2) * s, p + Vector2(0.8, -7.2) * s, p + Vector2(1.6, -6) * s, p + Vector2(3.2, -3.5) * s, p + Vector2(3, 0) * s])
	poly(pts, col("b2a07a"))
	poly(PackedVector2Array([p + Vector2(0.5, 0) * s, p + Vector2(1.6, -6) * s, p + Vector2(3.2, -3.5) * s, p + Vector2(3, 0) * s]), Color(0, 0, 0, 0.18))
	line(p + Vector2(-1.4, -6) * s, p + Vector2(1.6, -6) * s, col("5a4a30"), 0.8)
	pl(pts, Color(col(INK), 0.8), 0.7)

func _logs(x: float, by: float, rows: int, s: float = 1.0) -> void:
	for r in rows:
		var n := rows - r
		for i in n:
			var p := Vector2(x + (i + r * 0.5) * 5.0 * s, by - 2.4 * s - r * 4.2 * s)
			circ(p, 2.5 * s, col("5a3e26"))
			circ(p, 2.0 * s, col("b58f5e"))
			ring(p, 1.1 * s, col("8a6a40"), 0.5)
			ring(p, 2.5 * s, Color(col(INK), 0.8), 0.6)

func _b_store(x: float, y: float, w: float, h: float, t: float, night: bool, sd: int) -> void:
	# storehouse / granary: plank barn, shingle gable roof, barrels and sacks
	var gy := y + h - 3
	_shadow_rect(x + 9, gy - 20, w - 18, 20)
	var wall := Rect2(x + 11, gy - 18, w - 22, 18)
	_plank_wall(wall, col("6e543a"), sd)
	rect(Rect2(x + 11, gy - 3, w - 22, 3), col("6c6558"))
	# big double barn door
	var cx := x + w * 0.5
	rect(Rect2(cx - 7, gy - 14, 14, 14), col("3e2c1c"))
	line(Vector2(cx, gy - 14), Vector2(cx, gy), col("1c140e"), 0.9)
	line(Vector2(cx - 7, gy - 14), Vector2(cx, gy), col("5a422a"), 1.0)
	line(Vector2(cx + 7, gy - 14), Vector2(cx, gy), col("5a422a"), 1.0)
	frame(Rect2(cx - 7, gy - 14, 14, 14), col("1c140e"), 0.9)
	frame(wall, Color(col(INK), 0.8), 0.8)
	# gable triangle with loft hatch
	var tri := PackedVector2Array([Vector2(x + 11, gy - 18), Vector2(cx, gy - 34), Vector2(x + w - 11, gy - 18)])
	poly(tri, col("614a32"))
	for i in range(1, 8):
		var xx := x + 11 + i * (w - 22) / 8.0
		var yt := gy - 18 - (1.0 - absf(xx - cx) / ((w - 22) * 0.5)) * 16.0
		line(Vector2(xx, gy - 18), Vector2(xx, yt), Color(0, 0, 0, 0.3), 0.7)
	rect(Rect2(cx - 3, gy - 27, 6, 6), col("1c1814"))
	frame(Rect2(cx - 3, gy - 27, 6, 6), col("3e2c1c"), 1.0)
	_gable_roof(x + 11, x + w - 11, gy - 18, 16, 22, 3, "shingle", col("5e5448"), sd)
	# goods outside
	_barrel(Vector2(x + 6, gy + 1))
	_barrel(Vector2(x + 10, gy + 3), 0.9)
	_sack(Vector2(x + w - 7, gy + 1))
	_sack(Vector2(x + w - 3, gy + 2), 0.85)

func _b_gristmill(x: float, y: float, w: float, h: float, t: float, night: bool, sd: int) -> void:
	# stone tower mill: round fieldstone tower, conical shingle cap, four sails
	var gy := y + h - 3
	var cx := x + w * 0.5
	_shadow_rect(cx - 14, gy - 8, 28, 8)
	var body := PackedVector2Array([Vector2(cx - 15, gy), Vector2(cx - 11, gy - 34), Vector2(cx + 11, gy - 34), Vector2(cx + 15, gy)])
	poly(body, col("8e897d"))
	for i in 9:
		var yy := gy - 3.5 - i * 3.6
		var k := i / 9.0
		var hw := lerpf(15.0, 11.0, k)
		line(Vector2(cx - hw, yy), Vector2(cx + hw, yy), Color(0, 0, 0, 0.22), 0.6)
		var off := 3.0 if i % 2 == 0 else 0.0
		for j in 4:
			var xx := cx - hw + off + j * hw * 0.5
			line(Vector2(xx, yy), Vector2(xx, yy - 3.6), Color(0, 0, 0, 0.16), 0.5)
	poly(PackedVector2Array([Vector2(cx + 4, gy), Vector2(cx + 3, gy - 34), Vector2(cx + 11, gy - 34), Vector2(cx + 15, gy)]), Color(0, 0, 0, 0.16))
	pl(body, Color(col(INK), 0.8), 0.8)
	_door(cx, gy, 7, 11, true)
	_window(cx - 2.5, gy - 25, 5, 5, night, false)
	# cap
	var cap := PackedVector2Array([Vector2(cx - 14, gy - 33), Vector2(cx, gy - 48), Vector2(cx + 14, gy - 33)])
	poly(cap, col("5e4c3a"))
	poly(PackedVector2Array([Vector2(cx, gy - 48), Vector2(cx + 14, gy - 33), Vector2(cx + 4, gy - 33)]), Color(0, 0, 0, 0.2))
	for i in 4:
		var yy := gy - 36 - i * 3.2
		var hw := 14.0 * (1.0 - (i + 1) * 3.2 / 15.0)
		line(Vector2(cx - hw, yy), Vector2(cx + hw, yy), Color(0, 0, 0, 0.25), 0.6)
	pl(cap, Color(col(INK), 0.8), 0.8)
	# sails
	var hub := Vector2(cx, gy - 30)
	var a0 := t * 0.8
	for i in 4:
		var a := a0 + i * PI * 0.5
		var dir := Vector2(cos(a), sin(a))
		var nrm := Vector2(-dir.y, dir.x)
		var tip := hub + dir * 26.0
		line(hub, tip, col("4a3424"), 1.4)
		var q := PackedVector2Array([hub + dir * 7.0, tip, tip + nrm * 6.0, hub + dir * 7.0 + nrm * 6.0])
		poly(q, Color(col("e4dcc6"), 0.92))
		for k in 3:
			var f := 0.35 + k * 0.22
			line(hub + dir * (7.0 + 19.0 * f), hub + dir * (7.0 + 19.0 * f) + nrm * 6.0, Color(col("4a3424"), 0.6), 0.5)
		pl(q, Color(col(INK), 0.7), 0.6)
	circ(hub, 2.2, col("3a2a1e"))
	_sack(Vector2(x + w - 6, gy + 1))
	_sack(Vector2(x + w - 2, gy + 2), 0.8)

func _b_bakery(x: float, y: float, w: float, h: float, t: float, night: bool, sd: int) -> void:
	# timber bakehouse with a domed brick oven built onto the side
	var gy := y + h - 3
	_shadow_rect(x + 5, gy - 16, w - 10, 16)
	var wall := Rect2(x + 6, gy - 15, w - 22, 15)
	_timber_wall(wall, col("d2c4a0"), sd, true)
	_window(x + 10, gy - 11, 5, 5, night)
	_door(x + 23, gy, 7, 11, false)
	frame(wall, Color(col(INK), 0.8), 0.8)
	_gable_roof(x + 6, x + w - 16, gy - 15, 14, 20, 3, "shingle", col("6b5440"), sd)
	# brick oven dome
	var oc := Vector2(x + w - 9, gy)
	ell(oc + Vector2(1, 0.5), 10, 2.4, Color(0, 0, 0, 0.25))
	var dome := PackedVector2Array()
	for i in 13:
		var a := PI + PI * i / 12.0
		dome.append(oc + Vector2(cos(a) * 9.5, sin(a) * 12.0))
	poly(dome, col("a45a3a"))
	for i in 4:
		line(oc + Vector2(-9, -2.5 - i * 2.6), oc + Vector2(9, -2.5 - i * 2.6), Color(0, 0, 0, 0.18), 0.6)
	pl(dome, Color(col(INK), 0.8), 0.8)
	var mouth := PackedVector2Array()
	for i in 9:
		var a := PI + PI * i / 8.0
		mouth.append(oc + Vector2(cos(a) * 4.0, sin(a) * 5.0))
	poly(mouth, col("2a1408"))
	circ(oc + Vector2(0, -1.6), 2.0, Color(col("f0a040"), 0.85 + 0.15 * sin(t * 6.0)))
	_chimney(oc.x - 3, gy - 22, gy - 10)
	# loaves on a trestle
	rect(Rect2(x + 3, gy - 4, 9, 1.6), col("6a4e32"))
	for i in 3:
		ell(Vector2(x + 5 + i * 2.8, gy - 5), 1.6, 1.0, col("c08a44"))

func _b_smokehouse(x: float, y: float, w: float, h: float, t: float, night: bool, sd: int) -> void:
	# plank smokehouse with a louvred roof vent, venison hanging on a rack
	var gy := y + h - 3
	_shadow_rect(x + 9, gy - 18, w - 18, 18)
	var wall := Rect2(x + 10, gy - 17, w - 26, 17)
	_plank_wall(wall, col("5e4632"), sd)
	rect(Rect2(x + 10, gy - 3, w - 26, 3), col("6c6558"))
	rect(Rect2(x + 16, gy - 12, 8, 12), col("2e2016"))
	frame(Rect2(x + 16, gy - 12, 8, 12), col("1c140e"), 0.9)
	frame(wall, Color(col(INK), 0.8), 0.8)
	_gable_roof(x + 10, x + w - 16, gy - 17, 13, 18, 3, "shingle", col("4e4236"), sd)
	var vx := x + 10 + (w - 26) * 0.5
	rect(Rect2(vx - 4, gy - 34, 8, 5), col("3e3228"))
	frame(Rect2(vx - 4, gy - 34, 8, 5), Color(col(INK), 0.8), 0.7)
	for i in 3:
		var ph := fmod(t * 0.6 + i * 0.33, 1.0)
		circ(Vector2(vx + sin(t + i) * 2.0 + ph * 4.0, gy - 36 - ph * 14.0), 2.0 + ph * 3.0, Color(0.85, 0.85, 0.85, 0.45 * (1.0 - ph)))
	# drying rack with venison strips
	var rx := x + w - 13
	line(Vector2(rx, gy), Vector2(rx, gy - 13), col("4a3424"), 1.2)
	line(Vector2(rx + 10, gy), Vector2(rx + 10, gy - 13), col("4a3424"), 1.2)
	line(Vector2(rx - 1, gy - 12), Vector2(rx + 11, gy - 12), col("4a3424"), 1.2)
	for i in 4:
		var mx := rx + 1.6 + i * 2.4
		poly(PackedVector2Array([Vector2(mx - 0.9, gy - 12), Vector2(mx + 0.9, gy - 12), Vector2(mx + 0.6, gy - 6.5 - (i % 2)), Vector2(mx - 0.6, gy - 6.5 - (i % 2))]), col("8a3a2a"))
	_logs(x + 2, gy + 1, 2, 0.8)

func _b_mill(x: float, y: float, w: float, h: float, t: float, night: bool, sd: int, busy: bool) -> void:
	# sawmill: open timber shed with a saw pit, log pile beside
	var gy := y + h - 3
	_shadow_rect(x + 4, gy - 22, w * 0.66, 22)
	var sx0 := x + 5
	var sx1 := x + w * 0.66
	# packed earth floor + back wall in shadow
	rect(Rect2(sx0, gy - 22, sx1 - sx0, 22), col("4a3c2c"))
	_plank_wall(Rect2(sx0, gy - 22, sx1 - sx0, 12), col("4e3a28"), sd)
	rect(Rect2(sx0, gy - 10, sx1 - sx0, 10), col("5e4a34"))
	# trestle with log and saw
	var lx := sx0 + 8
	var lw := sx1 - sx0 - 16
	for px in [lx + 3, lx + lw - 3]:
		line(Vector2(px - 3, gy - 1), Vector2(px, gy - 8), col("3a2a1c"), 1.4)
		line(Vector2(px + 3, gy - 1), Vector2(px, gy - 8), col("3a2a1c"), 1.4)
	rect(Rect2(lx, gy - 11, lw, 4), col("8a6a42"))
	line(Vector2(lx, gy - 11), Vector2(lx + lw, gy - 11), col("b58f5e"), 0.8)
	circ(Vector2(lx + lw, gy - 9), 2.2, col("c8a26a"))
	ring(Vector2(lx + lw, gy - 9), 2.2, col(INK), 0.6)
	frame(Rect2(lx, gy - 11, lw, 4), Color(col(INK), 0.8), 0.7)
	var sy := sin(t * 10.0) * 3.0 if busy else 0.0
	var sxp := lx + lw * 0.55
	rect(Rect2(sxp - 0.6, gy - 19 + sy, 1.2, 14), col("a8acb0"))
	rect(Rect2(sxp - 2.5, gy - 20 + sy, 5, 1.6), col("5a3e26"))
	if busy:
		for i in 4:
			var k := fmod(t * 2.0 + i * 0.25, 1.0)
			rect(Rect2(sxp + 1 + k * 5, gy - 6 + k * 5, 1, 1), col("e0c590"))
	# shed posts and shingle roof
	for px in [sx0 + 1, sx1 - 2]:
		rect(Rect2(px - 1, gy - 24, 2.4, 24), col("4a3624"))
		line(Vector2(px + 1.4, gy - 24), Vector2(px + 1.4, gy), Color(col(INK), 0.6), 0.6)
	_roof(Vector2(sx0 - 4, gy - 22), Vector2(sx1 + 4, gy - 22), Vector2(sx0 + 8, y - 2), Vector2(sx1 - 8, y - 2), 14, "shingle", col("665a4a"), sd)
	# log pile
	_logs(x + w * 0.7, gy + 1, 3, 1.0)
	_logs(x + w * 0.7 + 3, gy - 17, 1, 0.9)
	# sawn plank stack in front of the shed
	ell(Vector2(sx0 + 18, gy + 2.5), 14, 2.2, Color(0, 0, 0, 0.25))
	for i in 3:
		rect(Rect2(sx0 + 5 + i * 0.8, gy - 0.5 - i * 1.8, 24, 1.8), col("c9a56e") if i % 2 == 0 else col("b8935c"))
	frame(Rect2(sx0 + 5, gy - 4.1, 25.6, 5.4), Color(col(INK), 0.7), 0.6)

func _b_mason(x: float, y: float, w: float, h: float, t: float, night: bool, sd: int, busy: bool) -> void:
	# mason's yard: lean-to shed, cut blocks, chisel bench
	var gy := y + h - 3
	_shadow_rect(x + 4, gy - 22, w * 0.55, 22)
	var sx0 := x + 4
	var sx1 := x + w * 0.56
	_stone_wall(Rect2(sx0, gy - 24, sx1 - sx0, 14), col("7a756a"), sd, 3.5)
	rect(Rect2(sx0, gy - 10, sx1 - sx0, 10), col("5a5246"))
	# tools on wall
	line(Vector2(sx0 + 8, gy - 20), Vector2(sx0 + 8, gy - 13), col("6e5030"), 1.0)
	rect(Rect2(sx0 + 6.5, gy - 21, 3, 1.6), col("8a8e92"))
	line(Vector2(sx0 + 14, gy - 21), Vector2(sx0 + 16, gy - 13), col("6e5030"), 1.0)
	# bench with block
	var bx := sx0 + 10
	rect(Rect2(bx, gy - 8, 18, 3), col("6e5030"))
	line(Vector2(bx + 2, gy - 5), Vector2(bx + 2, gy), col("3a2a1c"), 1.4)
	line(Vector2(bx + 16, gy - 5), Vector2(bx + 16, gy), col("3a2a1c"), 1.4)
	_block(Vector2(bx + 9, gy - 8), 5.5)
	var hy := -absf(sin(t * 9.0)) * 4.0 if busy else 0.0
	line(Vector2(bx + 14, gy - 12 + hy), Vector2(bx + 18, gy - 16 + hy), col("6e5030"), 1.1)
	rect(Rect2(bx + 12.5, gy - 14 + hy, 3, 3), col("8a8e92"))
	if busy and hy > -1.0:
		for i in 3:
			rect(Rect2(bx + 11 + i * 2, gy - 12 - i, 0.9, 0.9), col("d8d4c8"))
	for px in [sx0 + 1, sx1 - 2]:
		rect(Rect2(px - 1, gy - 22, 2.4, 22), col("4a3624"))
	# lean-to roof: single slope
	var eL := Vector2(sx0 - 3, gy - 20)
	var eR := Vector2(sx1 + 3, gy - 20)
	var rL := Vector2(sx0 - 3, y + 4)
	var rR := Vector2(sx1 + 3, y + 4)
	poly(PackedVector2Array([eL, eR, rR, rL]), col("575c63"))
	_roof_tex(PackedVector2Array([eL, eR, rR, rL]), "slate", col("575c63"), sd, 1.0)
	quad(eL.lerp(rL, 0.15), eR.lerp(rR, 0.15), eR, eL, Color(0, 0, 0, 0.18))
	pl(PackedVector2Array([eL, eR, rR, rL]), Color(col(INK), 0.9), 1.0)
	# stacked cut stone
	var yx := x + w * 0.64
	for i in 3:
		_block(Vector2(yx + 4 + i * 8.5, gy), 4.0)
	for i in 2:
		_block(Vector2(yx + 8 + i * 8.5, gy - 7), 4.0)
	_block(Vector2(yx + 12, gy - 14), 4.0)
	# rubble
	for i in 6:
		var p := Vector2(x + w * 0.6 + hh(sd + i) * 30, gy - 18 - hh(sd + i + 9) * 6)
		circ(p, 1.0 + hh(sd + i * 2), col("8a857a"))

func _block(p: Vector2, s: float) -> void:
	# a dressed stone block, p = bottom-center
	var fr := Rect2(p.x - s, p.y - s * 1.3, s * 2, s * 1.3)
	rect(fr, col("8e897d"))
	var top := PackedVector2Array([Vector2(fr.position.x, fr.position.y), Vector2(fr.position.x + s * 0.5, fr.position.y - s * 0.6), Vector2(fr.end.x + s * 0.5, fr.position.y - s * 0.6), Vector2(fr.end.x, fr.position.y)])
	poly(top, col("b9b3a4"))
	var side := PackedVector2Array([Vector2(fr.end.x, fr.position.y), Vector2(fr.end.x + s * 0.5, fr.position.y - s * 0.6), Vector2(fr.end.x + s * 0.5, fr.end.y - s * 0.6), Vector2(fr.end.x, fr.end.y)])
	poly(side, col("625e55"))
	pl(PackedVector2Array([fr.position, top[1], top[2], side[2], Vector2(fr.end.x, fr.end.y), Vector2(fr.position.x, fr.end.y)]), Color(col(INK), 0.85), 0.7)
	line(Vector2(fr.end.x, fr.position.y), Vector2(fr.end.x, fr.end.y), Color(col(INK), 0.6), 0.6)
	line(fr.position, Vector2(fr.end.x, fr.position.y), Color(col(INK), 0.5), 0.6)

func _b_farm(x: float, y: float, w: float, h: float, t: float, stage: int, gr: float, sd: int) -> void:
	# ploughed strips, furrows, crops; low wattle fence
	var soil := col("5a4430") if biome != 3 else col("6a5a4c")
	rect(Rect2(x + 3, y + 4, w - 6, h - 7), soil)
	var rows := 7
	var rh := (h - 11) / rows
	for r in rows:
		var yy := y + 6 + r * rh
		rect(Rect2(x + 5, yy, w - 10, rh * 0.5), Color(1, 0.9, 0.7, 0.08))
		line(Vector2(x + 5, yy + rh * 0.75), Vector2(x + w - 5, yy + rh * 0.75), Color(0.1, 0.06, 0.03, 0.45), 1.0)
	# strip boundary
	line(Vector2(x + w * 0.5, y + 5), Vector2(x + w * 0.5, y + h - 4), Color(0.25, 0.3, 0.12, 0.5), 1.2)
	if stage >= 1:
		var cols_n := 11
		for r in rows:
			var yy := y + 6 + r * rh + rh * 0.62
			for cc in cols_n:
				var px := x + 8 + cc * (w - 16) / float(cols_n - 1) + (hh(sd + r * 11 + cc) - 0.5) * 1.5
				var sw := sin(t * 1.5 + px * 0.13 + r) * 0.6
				if stage == 2:
					var hgt := 6.5 + hh(sd + r * 7 + cc) * 1.5
					line(Vector2(px, yy), Vector2(px + sw, yy - hgt), col("a08436"), 0.9)
					line(Vector2(px - 1.2, yy), Vector2(px - 1.2 + sw, yy - hgt + 1), col("8a7030"), 0.8)
					ell(Vector2(px + sw, yy - hgt - 1), 1.0, 2.0, col("d2ae5a"))
					ell(Vector2(px - 1.2 + sw, yy - hgt), 0.9, 1.8, col("c09a48"))
					line(Vector2(px + sw, yy - hgt - 2.6), Vector2(px + sw + 0.8, yy - hgt - 5), Color(col("d8bc70"), 0.8), 0.5)
				else:
					var hgt := 1.5 + gr * 6.0
					var gc := col("5e7a34").lerp(col("8f9440"), clampf((gr - 0.55) / 0.45, 0.0, 1.0))
					line(Vector2(px, yy), Vector2(px - 1.0 + sw, yy - hgt), gc, 0.9)
					line(Vector2(px, yy), Vector2(px + 1.2 + sw, yy - hgt * 0.85), gc.lightened(0.15), 0.9)
					if gr > 0.4:
						line(Vector2(px - 0.8, yy), Vector2(px - 2.2 + sw, yy - hgt * 0.7), gc.darkened(0.15), 0.8)
	# wattle fence: back and front rails, posts
	var fc := col("6a5030")
	for yy in [y + 3.0, y + h - 3.0]:
		for i in 13:
			var px := x + 1.5 + i * (w - 3) / 12.0
			line(Vector2(px, yy + 1), Vector2(px, yy - 4), col("3e2c1c"), 1.4)
		line(Vector2(x + 1, yy - 1.0), Vector2(x + w - 1, yy - 1.0), fc, 2.2)
		line(Vector2(x + 1, yy - 2.8), Vector2(x + w - 1, yy - 2.8), fc.lightened(0.1), 1.6)
		for i in 24:
			var px := x + 2 + i * (w - 4) / 23.0
			line(Vector2(px, yy - 3.6), Vector2(px + 1.6, yy - 0.2), Color(col(INK), 0.35), 0.6)
		line(Vector2(x + 1, yy + 0.3), Vector2(x + w - 1, yy + 0.3), Color(col(INK), 0.6), 0.7)
	for xx in [x + 1.5, x + w - 1.5]:
		line(Vector2(xx, y + 3), Vector2(xx, y + h - 3), col("3e2c1c"), 1.6)
		line(Vector2(xx + 0.6, y + 3), Vector2(xx + 0.6, y + h - 3), Color(col(INK), 0.5), 0.6)
	# gate gap marker (bottom centre) - a gate post pair
	for xx in [x + w * 0.5 - 6, x + w * 0.5 + 6]:
		rect(Rect2(xx - 1, y + h - 9, 2.2, 7), col("3e2c1c"))

func _b_well(x: float, y: float, w: float, h: float, t: float, sd: int) -> void:
	var cx := x + w * 0.5
	var by := y + h - 5
	ell(Vector2(cx + 3, by + 3), 13, 4.5, Color(0.04, 0.03, 0.02, 0.28))
	# round stone shaft
	rect(Rect2(cx - 10, by - 8, 20, 8), col("878172"))
	ell(Vector2(cx, by), 10, 3.6, col("878172"))
	for i in 6:
		var xx := cx - 10 + i * 3.6 + (1.8 if i % 2 == 0 else 0.0)
		line(Vector2(xx, by - 8 + 4.2), Vector2(xx, by - 0.5 + absf(xx - cx) * -0.12), Color(0.1, 0.08, 0.06, 0.45), 0.6)
	line(Vector2(cx - 10, by - 4), Vector2(cx + 10, by - 4), Color(0.1, 0.08, 0.06, 0.45), 0.6)
	rect(Rect2(cx + 3, by - 8, 7, 8), Color(0, 0, 0, 0.15))
	ell(Vector2(cx, by - 8), 10, 3.6, col("a39c8b"))
	ell(Vector2(cx, by - 8), 7.2, 2.4, col("1d2a2e"))
	ell(Vector2(cx - 1, by - 8.4), 4.5, 1.2, col("2e4a50"))
	ell_line(Vector2(cx, by - 8), 10, 3.6, Color(col(INK), 0.8), 0.8)
	line(Vector2(cx - 10, by - 8), Vector2(cx - 10, by), Color(col(INK), 0.8), 0.8)
	line(Vector2(cx + 10, by - 8), Vector2(cx + 10, by), Color(col(INK), 0.8), 0.8)
	ell_line(Vector2(cx, by), 10, 3.6, Color(col(INK), 0.8), 0.8, 0.0, PI)
	# posts, windlass, little roof
	for px in [cx - 9, cx + 8]:
		rect(Rect2(px - 0.2, by - 25, 1.8, 18), col("4a3624"))
	line(Vector2(cx - 9, by - 17), Vector2(cx + 9.5, by - 17), col("6a4e32"), 1.6)
	line(Vector2(cx + 9.5, by - 17), Vector2(cx + 11.5, by - 15), col("6a4e32"), 1.0)
	line(Vector2(cx, by - 17), Vector2(cx, by - 11 + sin(t * 1.2) * 0.6), col("8a7a5a"), 0.6)
	rect(Rect2(cx - 1.8, by - 12 + sin(t * 1.2) * 0.6, 3.6, 3.2), col("5a4028"))
	line(Vector2(cx - 1.8, by - 11 + sin(t * 1.2) * 0.6), Vector2(cx + 1.8, by - 11 + sin(t * 1.2) * 0.6), col("2a2a2a"), 0.6)
	_gable_roof(cx - 10, cx + 10, by - 24, 8, 6, 2, "shingle", col("5e4c3a"), sd)

func _b_tower(x: float, y: float, w: float, h: float, t: float, night: bool, sd: int) -> void:
	# wooden watchtower on a stone footing
	var cx := x + w * 0.5
	var gy := y + h - 4
	poly(PackedVector2Array([Vector2(cx - 14, gy), Vector2(cx + 14, gy), Vector2(cx + 30, gy + 4), Vector2(cx + 2, gy + 4)]), Color(0.04, 0.03, 0.02, 0.26))
	_stone_wall(Rect2(cx - 15, gy - 9, 30, 9), col("878172"), sd, 3.0)
	frame(Rect2(cx - 15, gy - 9, 30, 9), Color(col(INK), 0.8), 0.8)
	rect(Rect2(cx - 16, gy - 10.5, 32, 2), col("a39c8b"))
	var top := gy - 52
	var lc := col("4e3a26")
	var lc2 := col("3a2a1c")
	# legs
	line(Vector2(cx - 13, gy - 10), Vector2(cx - 10, top), lc, 2.6)
	line(Vector2(cx + 13, gy - 10), Vector2(cx + 10, top), lc2, 2.6)
	line(Vector2(cx - 5, gy - 10), Vector2(cx - 4, top), lc2, 1.8)
	line(Vector2(cx + 5, gy - 10), Vector2(cx + 4, top), lc2, 1.8)
	# braces
	for i in 3:
		var y0 := gy - 10 - i * 14.0
		var y1 := y0 - 14.0
		var xl0 := lerpf(cx - 13, cx - 10, i / 3.0)
		var xl1 := lerpf(cx - 13, cx - 10, (i + 1) / 3.0)
		line(Vector2(xl0, y0), Vector2(-xl1 + 2 * cx, y1), lc, 1.2)
		line(Vector2(-xl0 + 2 * cx, y0), Vector2(xl1, y1), lc2, 1.2)
		line(Vector2(xl1, y1), Vector2(-xl1 + 2 * cx, y1), lc, 1.2)
	# ladder
	line(Vector2(cx - 2.5, gy - 10), Vector2(cx - 2.5, top + 2), col("7a5c3a"), 0.9)
	line(Vector2(cx + 2.5, gy - 10), Vector2(cx + 2.5, top + 2), col("7a5c3a"), 0.9)
	for i in 12:
		var yy := gy - 12 - i * 3.4
		line(Vector2(cx - 2.5, yy), Vector2(cx + 2.5, yy), col("8a6c48"), 0.8)
	# platform with plank railing
	rect(Rect2(cx - 15, top - 2, 30, 4), col("5e4630"))
	_plank_wall(Rect2(cx - 14, top - 11, 28, 9), col("6e543a"), sd)
	frame(Rect2(cx - 14, top - 11, 28, 9), Color(col(INK), 0.85), 0.8)
	frame(Rect2(cx - 15, top - 2, 30, 4), Color(col(INK), 0.85), 0.8)
	# sentry silhouette
	circ(Vector2(cx + 3, top - 13), 2.0, col("8a8e92"))
	rect(Rect2(cx + 1.5, top - 12, 3, 2), col("7e1d1d"))
	line(Vector2(cx + 6.5, top - 9), Vector2(cx + 6.5, top - 22), col("5a4028"), 0.8)
	poly(PackedVector2Array([Vector2(cx + 5.6, top - 22), Vector2(cx + 6.5, top - 25), Vector2(cx + 7.4, top - 22)]), col("b0b4b8"))
	# roof posts and pyramidal shingle roof
	for px in [cx - 13, cx + 12]:
		rect(Rect2(px, top - 22, 1.6, 12), lc2)
	var eL := Vector2(cx - 18, top - 20)
	var eR := Vector2(cx + 18, top - 20)
	_roof(eL, eR, Vector2(cx - 1, top - 36), Vector2(cx + 1, top - 36), 6, "shingle", col("5e4c3a"), sd)
	if night:
		circ(Vector2(cx - 8, top - 6), 1.8, col("ffd98a"))
	_pennant(Vector2(cx, top - 44), t, 11, col("7e1d1d"), col("c9a03a"), 1.3)

func _b_graveyard(x: float, y: float, w: float, h: float, t: float, graves: int, sd: int) -> void:
	# low drystone wall enclosure with headstones, crosses and a yew
	var gc := col("4c5a34") if biome != 3 else col("d6dde2")
	if biome == 1:
		gc = col("6a6434")
	elif biome == 2:
		gc = col("54583e")
	rect(Rect2(x + 3, y + 3, w - 6, h - 6), Color(gc, 0.55))
	# yew in the back corner
	var P := pal()
	var yc := [col("0e160e"), col("1a2a18"), col("26381f"), col("3a4e2c"), col("52663c")]
	ell(Vector2(x + 13, y + 15), 10, 3.5, Color(0, 0, 0, 0.25))
	rect(Rect2(x + 9.5, y + 6, 2.5, 9), P.trunk[1])
	_canopy(x + 11, y + 2, 9, 9, 0.8, yc, 55, 6)
	if biome == 3:
		ell(Vector2(x + 9, y - 4), 5, 1.6, col("e8eef2"))
	# graves in rows: back to front
	var cols_n := 4
	var n := mini(graves, 12)
	var slots: Array = []
	for r in 3:
		for cc in cols_n:
			if r == 0 and cc == 0:
				continue
			slots.append(Vector2(x + 12 + cc * (w - 22) / 3.0, y + 18 + r * 13))
	slots.append(Vector2(x + 12, y + 18 + 39))
	for i in n:
		var p: Vector2 = slots[i]
		# earth mound
		ell(p + Vector2(0, 4), 3.6, 1.6, col("4a3a28") if biome != 3 else col("b8bec4"))
		if hh(sd + i * 5) < 0.55:
			# headstone
			var pts := PackedVector2Array([p + Vector2(-2.6, 2), p + Vector2(-2.6, -3)])
			for k in 5:
				var a := PI + PI * k / 4.0
				pts.append(p + Vector2(cos(a) * 2.6, -3 + sin(a) * 2.4))
			pts.append(p + Vector2(2.6, 2))
			poly(pts, col("8e897d"))
			rect(Rect2(p.x + 0.6, p.y - 4, 2, 6), Color(0, 0, 0, 0.2))
			line(p + Vector2(-0.6, -3.5), p + Vector2(-0.6, 0.0), Color(col(INK), 0.6), 0.6)
			line(p + Vector2(-1.8, -2.4), p + Vector2(0.6, -2.4), Color(col(INK), 0.6), 0.6)
			pl(pts, Color(col(INK), 0.85), 0.7)
		else:
			# wooden cross
			line(p + Vector2(0, 2.5), p + Vector2(0, -6), col("5a4028"), 1.4)
			line(p + Vector2(-2.6, -3.5), p + Vector2(2.6, -3.5), col("5a4028"), 1.3)
			line(p + Vector2(0.6, 2.5), p + Vector2(0.6, -6), Color(col(INK), 0.5), 0.5)
	# walls: back wall (thin top), sides, front wall with a gate gap
	var sc := col("8a8474")
	var ink := Color(col(INK), 0.8)
	for seg in [[x + 2, x + w - 2, y + 4]]:
		rect(Rect2(seg[0], seg[2] - 3, seg[1] - seg[0], 3), sc)
		line(Vector2(seg[0], seg[2] - 3), Vector2(seg[1], seg[2] - 3), sc.lightened(0.2), 0.8)
	for xx in [x + 2, x + w - 5]:
		rect(Rect2(xx, y + 1, 3, h - 4), sc.darkened(0.1))
		rect(Rect2(xx, y + 1, 1.2, h - 4), sc.lightened(0.15))
		frame(Rect2(xx, y + 1, 3, h - 4), ink, 0.6)
	var gx0 := x + w * 0.5 - 6
	var gx1 := x + w * 0.5 + 6
	for seg in [[x + 2, gx0], [gx1, x + w - 2]]:
		var r := Rect2(seg[0], y + h - 8, seg[1] - seg[0], 6)
		_stone_wall(r, sc, sd + int(seg[0]), 3.0)
		rect(Rect2(r.position.x, r.position.y - 1.5, r.size.x, 1.8), sc.lightened(0.2))
		frame(r, ink, 0.7)
	# lychgate posts
	for xx in [gx0 - 1, gx1 - 1]:
		rect(Rect2(xx, y + h - 13, 2.2, 11), col("4a3624"))
	line(Vector2(gx0 - 2, y + h - 13), Vector2(gx1 + 2, y + h - 13), col("4a3624"), 1.6)
	if biome == 3:
		line(Vector2(x + 2, y + h - 9.8), Vector2(gx0, y + h - 9.8), col("eef2f5"), 1.2)
		line(Vector2(gx1, y + h - 9.8), Vector2(x + w - 2, y + h - 9.8), col("eef2f5"), 1.2)

# ---------------------------------------------------------------- castle
func _cyl_tower(cx: float, by: float, r: float, ht: float, sd: int, night: bool, roof: bool, t: float, flag: bool) -> void:
	var top := by - ht
	var sc := col("8f897a")
	var body := Rect2(cx - r, top, r * 2, ht)
	_stone_wall(body, sc, sd, 4.0)
	# cylindrical shading
	rect(Rect2(cx - r, top, r * 0.35, ht), Color(1, 0.97, 0.9, 0.1))
	rect(Rect2(cx + r * 0.3, top, r * 0.7, ht), Color(0, 0, 0, 0.12))
	rect(Rect2(cx + r * 0.7, top, r * 0.3, ht), Color(0, 0, 0, 0.12))
	ell(Vector2(cx, by), r, r * 0.3, sc.darkened(0.15))
	line(Vector2(cx - r, top), Vector2(cx - r, by), Color(col(INK), 0.85), 0.9)
	line(Vector2(cx + r, top), Vector2(cx + r, by), Color(col(INK), 0.85), 0.9)
	ell_line(Vector2(cx, by), r, r * 0.3, Color(col(INK), 0.85), 0.9, 0.0, PI)
	# arrow slits / window
	_window(cx - 1.2, top + ht * 0.3, 2.4, 6, night, false)
	if ht > 40:
		_window(cx - 1.2, top + ht * 0.62, 2.4, 6, night, false)
	if roof:
		# corbelled rim + conical slate roof
		ell(Vector2(cx, top), r + 1.5, (r + 1.5) * 0.3, col("6e695e"))
		var ap := Vector2(cx, top - r * 2.4)
		var pts := PackedVector2Array([ap])
		for i in 9:
			var a := PI * i / 8.0
			pts.append(Vector2(cx + cos(a) * (r + 2.5), top + sin(a) * (r + 2.5) * 0.32))
		pts.reverse()
		poly(pts, col("4a4f58"))
		poly(PackedVector2Array([ap, Vector2(cx - r - 2.5, top), Vector2(cx - r * 0.4, top + r * 0.3)]), col("5e646e"))
		poly(PackedVector2Array([ap, Vector2(cx + r * 0.3, top + r * 0.3), Vector2(cx + r + 2.5, top)]), col("363a42"))
		for i in 4:
			var f := (i + 1) / 5.0
			ell_line(ap.lerp(Vector2(cx, top), f), (r + 2.5) * f, (r + 2.5) * f * 0.32, Color(0, 0, 0, 0.3), 0.6, 0.0, PI)
		if biome == 3:
			poly(PackedVector2Array([ap, ap.lerp(Vector2(cx - r - 2.5, top), 0.5), ap.lerp(Vector2(cx, top + r * 0.3), 0.42), ap.lerp(Vector2(cx + r + 2.5, top), 0.5)]), Color(0.92, 0.94, 0.96, 0.95))
		pl(pts, Color(col(INK), 0.9), 0.9)
		if flag:
			_pennant(ap + Vector2(0, -8), t, 10, col("7e1d1d"), col("c9a03a"), cx)
	else:
		# crenellated top
		ell(Vector2(cx, top), r + 1.5, (r + 1.5) * 0.3, col("a39c8b"))
		ell(Vector2(cx, top), r - 1, (r - 1) * 0.3, col("5a5448"))
		var n := 5
		for i in n:
			var a := PI * (i + 0.5) / n
			var px := cx - cos(a) * (r + 0.5)
			var py := top + sin(a) * (r + 0.5) * 0.3
			var mw := r * 0.42
			rect(Rect2(px - mw * 0.5, py - 4.5, mw, 4.5), sc.lightened(0.05) if px < cx else sc.darkened(0.15))
			frame(Rect2(px - mw * 0.5, py - 4.5, mw, 4.5), Color(col(INK), 0.8), 0.6)
		if flag:
			_pennant(Vector2(cx, top - 16), t, 10, col("7e1d1d"), col("c9a03a"), cx)

func _crenel_wall(x0: float, x1: float, top: float, by: float, sd: int, sc: Color) -> void:
	var r := Rect2(x0, top, x1 - x0, by - top)
	_stone_wall(r, sc, sd, 4.0)
	# merlons
	var n := int((x1 - x0) / 6.0)
	for i in n:
		var px := x0 + i * (x1 - x0) / n
		rect(Rect2(px + 0.5, top - 4, (x1 - x0) / n * 0.55, 4), sc.lightened(0.06))
		frame(Rect2(px + 0.5, top - 4, (x1 - x0) / n * 0.55, 4), Color(col(INK), 0.7), 0.6)
	line(Vector2(x0, top), Vector2(x1, top), sc.lightened(0.25), 1.0)
	frame(r, Color(col(INK), 0.85), 0.9)

func _b_castle(x: float, y: float, w: float, h: float, t: float, night: bool, sd: int) -> void:
	var sc := col("8f897a")
	var gy := y + h - 4
	poly(PackedVector2Array([Vector2(x + 6, gy), Vector2(x + w - 2, gy), Vector2(x + w + 10, gy + 5), Vector2(x + 16, gy + 5)]), Color(0.04, 0.03, 0.02, 0.3))
	# courtyard floor seen above the front wall: packed earth and cobbles
	var cy := Rect2(x + 10, y + 14, w - 20, h - 40)
	rect(cy, col("7a6c54"))
	rect(Rect2(cy.position, Vector2(cy.size.x, 6)), Color(0, 0, 0, 0.25))
	for i in 46:
		var p := Vector2(cy.position.x + hh(sd + i * 2) * cy.size.x, cy.position.y + 6 + hh(sd + i * 2 + 1) * (cy.size.y - 6))
		ell(p, 1.6 + hh(i) * 0.8, 0.9, Color(0.86, 0.8, 0.68, 0.28) if i % 3 else Color(0.1, 0.08, 0.05, 0.25))
	ell(Vector2(x + w * 0.5, y + h - 30), 7, 3, Color(0.55, 0.5, 0.4, 0.5))
	# back curtain wall
	_crenel_wall(x + 12, x + w - 12, y + 4, y + 20, sd + 1, sc.darkened(0.08))
	# back towers
	_cyl_tower(x + 13, y + 22, 9, 30, sd + 2, night, true, t, false)
	_cyl_tower(x + w - 13, y + 22, 9, 30, sd + 3, night, true, t, false)
	# keep
	var kx0 := x + w * 0.5 - 22
	var kx1 := x + w * 0.5 + 18
	var ktop := y - 26
	var kby := y + h - 40
	_stone_wall(Rect2(kx0, ktop, kx1 - kx0, kby - ktop), col("9a9383"), sd + 4, 4.0)
	rect(Rect2(kx1 - 12, ktop, 12, kby - ktop), Color(0, 0, 0, 0.1))
	frame(Rect2(kx0, ktop, kx1 - kx0, kby - ktop), Color(col(INK), 0.85), 0.9)
	_window(kx0 + 8, ktop + 14, 3, 7, night, false)
	_window(kx0 + 22, ktop + 14, 3, 7, night, false)
	_window(kx0 + 32, ktop + 14, 3, 7, night, false)
	_window(kx0 + 15, ktop + 34, 3, 7, night, false)
	_window(kx0 + 28, ktop + 34, 3, 7, night, false)
	# keep roof: steep hipped slate
	_roof(Vector2(kx0 - 3, ktop + 2), Vector2(kx1 + 3, ktop + 2), Vector2(kx0 + 10, ktop - 18), Vector2(kx1 - 10, ktop - 18), 8, "slate", col("4a4f58"), sd)
	# corner turret on the keep
	_cyl_tower(kx1 + 3, ktop + 18, 5.5, 26, sd + 5, night, true, t, false)
	_pennant(Vector2(x + w * 0.5 - 4, ktop - 36), t, 16, col("7e1d1d"), col("c9a03a"), 0.5)
	# hanging banner on keep
	var bx := kx0 + 13
	var bt := ktop + 22
	rect(Rect2(bx - 5, bt, 10, 13), col("7e1d1d"))
	poly(PackedVector2Array([Vector2(bx - 5, bt + 13), Vector2(bx, bt + 17), Vector2(bx + 5, bt + 13)]), col("7e1d1d"))
	rect(Rect2(bx - 1, bt + 2, 2, 12), col("c9a03a"))
	rect(Rect2(bx - 4, bt + 6, 8, 2), col("c9a03a"))
	line(Vector2(bx - 6, bt), Vector2(bx + 6, bt), col("3a2a1c"), 1.2)
	pl(PackedVector2Array([Vector2(bx - 5, bt), Vector2(bx + 5, bt), Vector2(bx + 5, bt + 13), Vector2(bx, bt + 17), Vector2(bx - 5, bt + 13)]), Color(col(INK), 0.8), 0.7)
	# front curtain wall
	_crenel_wall(x + 12, x + w - 12, gy - 24, gy, sd + 6, sc)
	# front towers
	_cyl_tower(x + 12, gy, 12, 40, sd + 7, night, false, t, true)
	_cyl_tower(x + w - 12, gy, 12, 40, sd + 8, night, false, t, true)
	# gatehouse
	var gx := x + w * 0.5
	var gw := 34.0
	var gtop := gy - 38
	_stone_wall(Rect2(gx - gw * 0.5, gtop, gw, 38), col("9a9383"), sd + 9, 4.0)
	rect(Rect2(gx + 6, gtop, gw * 0.5 - 6, 38), Color(0, 0, 0, 0.1))
	for i in 5:
		var px := gx - gw * 0.5 + i * gw / 5.0
		rect(Rect2(px + 0.6, gtop - 5, gw / 5.0 * 0.6, 5), sc.lightened(0.05))
		frame(Rect2(px + 0.6, gtop - 5, gw / 5.0 * 0.6, 5), Color(col(INK), 0.7), 0.6)
	frame(Rect2(gx - gw * 0.5, gtop, gw, 38), Color(col(INK), 0.85), 0.9)
	# arch + portcullis
	var aw := 16.0
	var ah := 22.0
	var pts := PackedVector2Array([Vector2(gx - aw * 0.5, gy), Vector2(gx - aw * 0.5, gy - ah + aw * 0.5)])
	for i in 9:
		var a := PI + PI * i / 8.0
		pts.append(Vector2(gx + cos(a) * aw * 0.5, gy - ah + aw * 0.5 + sin(a) * aw * 0.5))
	pts.append(Vector2(gx + aw * 0.5, gy))
	poly(pts, col("1a1612"))
	for i in 5:
		var px := gx - aw * 0.5 + (i + 0.5) * aw / 5.0
		line(Vector2(px, gy - ah + 1), Vector2(px, gy - 3), col("4a4640"), 1.0)
	for i in 4:
		var yy := gy - ah + 4 + i * 5
		line(Vector2(gx - aw * 0.5 + 0.5, yy), Vector2(gx + aw * 0.5 - 0.5, yy), col("4a4640"), 1.0)
	for i in 5:
		var px := gx - aw * 0.5 + (i + 0.5) * aw / 5.0
		poly(PackedVector2Array([Vector2(px - 0.8, gy - 3), Vector2(px + 0.8, gy - 3), Vector2(px, gy - 0.6)]), col("4a4640"))
	pl(pts, Color(col(INK), 0.9), 1.0)
	# voussoirs
	for i in 7:
		var a := PI + PI * i / 6.0
		var p0 := Vector2(gx + cos(a) * aw * 0.5, gy - ah + aw * 0.5 + sin(a) * aw * 0.5)
		var p1 := Vector2(gx + cos(a) * (aw * 0.5 + 3), gy - ah + aw * 0.5 + sin(a) * (aw * 0.5 + 3))
		line(p0, p1, Color(col(INK), 0.5), 0.7)
	# heraldic banners either side of the gate
	for bxx in [gx - 12.0, gx + 12.0]:
		var bt2 := gtop + 4
		rect(Rect2(bxx - 3, bt2, 6, 11), col("7e1d1d"))
		poly(PackedVector2Array([Vector2(bxx - 3, bt2 + 11), Vector2(bxx, bt2 + 14), Vector2(bxx + 3, bt2 + 11)]), col("7e1d1d"))
		_shield_small(Vector2(bxx, bt2 + 6), 1.8)
		line(Vector2(bxx - 4, bt2), Vector2(bxx + 4, bt2), col("3a2a1c"), 1.0)
	_window(gx - 1.5, gtop + 6, 3, 5, night, false)

# ---------------------------------------------------------------- blueprint
func building(b: Dictionary, t: float, night: bool) -> void:
	if b.done:
		building_body(b, t, night)
		return
	var d: Dictionary = Defs.B[b.type]
	var x: float = float(b.x) * T
	var y: float = float(b.y) * T
	var w: float = float(d.w) * T
	var h: float = float(d.h) * T
	var p: float = float(b.get("prog", 0.0))
	# staked-out plot of trampled earth
	rect(Rect2(x + 2, y + 2, w - 4, h - 4), Color(0.32, 0.24, 0.15, 0.28))
	# the building rising: faint, and drawn only up to the progress height
	var old := alpha
	alpha = old * (0.22 + 0.5 * p)
	building_body(b, t, night)
	alpha = old
	# rope line between stakes (animated dash)
	var off := fmod(t * 8.0, 8.0)
	var r := Rect2(x + 3, y + 3, w - 6, h - 6)
	var edges := [[r.position, Vector2(r.end.x, r.position.y)], [Vector2(r.end.x, r.position.y), r.end],
		[r.end, Vector2(r.position.x, r.end.y)], [Vector2(r.position.x, r.end.y), r.position]]
	for e in edges:
		var a: Vector2 = e[0]
		var bb: Vector2 = e[1]
		var ln := a.distance_to(bb)
		var dir := (bb - a) / ln
		var s := -off
		while s < ln:
			var s0 := maxf(0.0, s)
			var s1 := minf(ln, s + 5.0)
			if s1 > s0:
				line(a + dir * s0, a + dir * s1, Color(0.93, 0.87, 0.7, 0.9), 1.4)
			s += 8.0
	for sp in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		rect(Rect2(sp.x - 1.2, sp.y - 7, 2.4, 8), c("5a3e26"))
		rect(Rect2(sp.x - 1.2, sp.y - 7, 2.4, 1.6), c("b58f5e"))
	# scaffolding once work has begun
	if p > 0.02 and b.type != "farm" and b.type != "graveyard" and b.type != "well":
		var sh := 14.0 + p * (h * 0.6)
		var sc := c("7a5c3a", 0.95)
		var xs := [x + 5, x + w * 0.5, x + w - 5]
		for xx in xs:
			line(Vector2(xx, y + h - 3), Vector2(xx, y + h - 3 - sh), sc, 1.3)
		var lv := int(sh / 10.0)
		for i in lv:
			var yy := y + h - 8 - i * 10.0
			line(Vector2(x + 4, yy), Vector2(x + w - 4, yy), sc, 1.0)
			rect(Rect2(x + 4, yy - 1.2, w - 8, 1.4), c("9a7a50", 0.8))
		if lv >= 1:
			line(Vector2(x + 5, y + h - 3), Vector2(x + w * 0.5, y + h - 13), c("6a4e32", 0.8), 0.8)
	# materials tag (parchment)
	var bc: Dictionary = b.get("cost", d.cost)
	var ks: Array = bc.keys()
	var cw := 44.0
	var bw := ks.size() * cw + 6.0
	var bx := x + w / 2 - bw / 2
	var by := y - h * 0.25 - 34
	if ks.size() > 0:
		_parchment(Rect2(bx, by, bw, 18))
		for i in ks.size():
			var k: String = ks[i]
			var cx := bx + 4 + i * cw
			_push(Transform2D(0.0, Vector2.ONE, 0.0, Vector2(cx, by + 2.5)))
			icon(k, Vector2(13, 13))
			_pop()
			var hv := int(b.have.get(k, 0))
			var need := int(bc[k])
			text(Vector2(cx + 15, by + 13.5), "%d/%d" % [hv, need], 10, c("2f5a1e" if hv >= need else "3a2414"), false)
	if p > 0.0:
		rect(Rect2(x + 6, y + h - 4, w - 12, 3.5), c("2a2018", 0.8))
		rect(Rect2(x + 6.5, y + h - 3.5, (w - 13) * p, 2.5), c("c9a03a"))

func _parchment(r: Rect2) -> void:
	rect(Rect2(r.position + Vector2(1.5, 2), r.size), c("000000", 0.25))
	rect(r, c("e6d6b0"))
	rect(Rect2(r.position.x, r.end.y - 4, r.size.x, 4), c("c9b488", 0.6))
	rect(Rect2(r.position.x, r.position.y, r.size.x, 2), c("f4e8c8", 0.8))
	# rolled ends
	for xx in [r.position.x - 2.5, r.end.x - 0.5]:
		rect(Rect2(xx, r.position.y - 1.5, 3, r.size.y + 3), c("cdb98e"))
		rect(Rect2(xx + 1.8, r.position.y - 1.5, 1.2, r.size.y + 3), c("9a845a"))
		frame(Rect2(xx, r.position.y - 1.5, 3, r.size.y + 3), c(INK, 0.8), 0.7)
	frame(r, c(INK, 0.8), 0.8)

# ======================================================================= villagers
const JOBTUNIC := {"none": "a89a7a", "wood": "4a6232", "stone": "676b6e", "berry": "8a4430", "fish": "3a5874",
	"farm": "b89a50", "build": "6a5440", "craft": "a2742c", "guard": "7e1d1d", "bury": "3a3532"}
const HOSE := ["4a3d2e", "3e3a34", "5a4a36", "44403a"]

func villager(v: Dictionary, t: float, held: bool, sleepy: bool) -> void:
	var x: float = v.x
	var y: float = v.y
	var moving: bool = v.state == "walk"
	var working: bool = v.state == "work"
	var wk: float = float(v.get("walk", 0.0))
	var f: float = 1.0 if float(v.get("face", 1.0)) >= 0.0 else -1.0
	var job: Dictionary = v.get("job", {})
	var jt: String = str(job.get("t", "none"))
	var wkind: String = str(v.get("work", "")) if v.get("work") != null else ""
	var skin := col(str(v.get("skin", "e0ac7e")))
	var hair := col(str(v.get("hair", "3b2414")))
	var hs := int(v.get("hs", 0))
	var knight := jt == "guard"
	var tun := col(JOBTUNIC.get(jt, "a89a7a"))
	var ink := col(INK)
	var ph := sin(wk * 11.0) if moving else 0.0
	var bob := absf(ph) * 0.9 if moving else 0.0
	if held:
		x += sin(t * 6.0) * 2.0
	else:
		ell(Vector2(x + 1.0, y + 0.5), 5.5, 1.8, Color(0.04, 0.03, 0.02, 0.32))
	var by := y - bob
	var P := func(px: float, py: float) -> Vector2: return Vector2(x + px * f, by + py)
	# ----- legs
	var hose := col(HOSE[int(hh(int(v.get("id", 0)) * 3 + 1) * 3.99)]) if not knight else col("6a6e74")
	var lsw := ph * 2.2
	var kick := sin(t * 9.0) * 1.5 if held else 0.0
	var lA: Vector2 = P.call(-1.2 + lsw, 0.0) + Vector2(0, kick if held else 0.0)
	var lB: Vector2 = P.call(1.2 - lsw, 0.0) + Vector2(0, -kick if held else 0.0)
	if held:
		lA = P.call(-1.0, 1.5 + kick)
		lB = P.call(1.4, 1.5 - kick)
	line(P.call(-1.0, -7.5), lA, hose.darkened(0.2), 2.0)
	line(P.call(1.0, -7.5), lB, hose, 2.0)
	ell(lA + Vector2(0.6 * f, -0.2), 1.5, 0.9, col("231a12"))
	ell(lB + Vector2(0.6 * f, -0.2), 1.5, 0.9, col("231a12"))
	# ----- back arm (behind body)
	var sh_b: Vector2 = P.call(-2.6, -16.0)
	var hand_b: Vector2 = P.call(-3.4 - ph * 1.6, -10.5)
	var sh_f: Vector2 = P.call(2.4, -16.0)
	var hand_f: Vector2 = P.call(3.2 + ph * 1.6, -10.5)
	var tool := ""
	var tool_ang := 0.0
	if held:
		hand_b = P.call(-4.0, -21.0)
		hand_f = P.call(4.0, -21.0 + sin(t * 9.0))
	elif working:
		match wkind:
			"chop", "mine":
				var sw := sin(t * 7.0) * 0.5 + 0.5
				tool_ang = lerpf(-2.6, 0.2, sw * sw)
				hand_f = sh_f + Vector2(cos(tool_ang) * f, sin(tool_ang)) * 5.5
				hand_b = hand_f + Vector2(-1.0 * f, 0.8)
				tool = "axe" if wkind == "chop" else "pick"
			"fish":
				hand_f = P.call(4.5, -12.5)
				hand_b = P.call(3.0, -11.5)
				tool = "rod"
			"pick":
				var k := sin(t * 3.0)
				hand_f = P.call(5.0, -13.0 + k * 2.0)
				hand_b = P.call(-2.5, -9.5)
				tool = "basket"
			"plant", "tend", "dig":
				var k := sin(t * 5.0) * 0.5 + 0.5
				hand_f = P.call(4.0, -12.0 + k * 2.5)
				hand_b = P.call(1.5, -14.0 + k * 2.5)
				tool = "hoe" if wkind != "dig" else "shovel"
				tool_ang = k
			"harvest":
				var k := sin(t * 6.0)
				hand_f = P.call(4.5 + k, -9.0 + k * 1.5)
				tool = "sickle"
			"craft", "lift":
				var k := absf(sin(t * 8.0))
				hand_f = P.call(4.5, -12.0 - k * 4.0)
				hand_b = P.call(4.0, -9.5)
				tool = "hammer"
				tool_ang = k
			_:
				hand_f = P.call(4.0, -12.0 + sin(t * 6.0))
	if jt == "bury" and tool == "" and not held and v.get("carry") == null:
		tool = "shovel_carry"
	if knight and not held:
		tool = "spear"
	var sleeve := tun.darkened(0.1) if not knight else col("7a7e84")
	line(sh_b, hand_b, sleeve.darkened(0.25), 2.0)
	circ(hand_b, 1.1, skin.darkened(0.15))
	var cr = v.get("carry")
	var crt := ""
	if cr != null and cr is Dictionary:
		crt = str(cr.get("type", ""))
	if crt == "body":
		_carry(crt, x, by, f, jt)
	# ----- body / tunic
	var hem := 4.4
	var bodyp := PackedVector2Array([P.call(-3.0, -16.8), P.call(3.0, -16.8), P.call(3.3, -12.0), P.call(hem, -7.0), P.call(-hem, -7.0), P.call(-3.3, -12.0)])
	if f < 0:
		bodyp.reverse()
	if knight:
		# mail hauberk under a crimson tabard
		poly(bodyp, col("7a7e84"))
		var tab := PackedVector2Array([P.call(-2.2, -16.6), P.call(2.2, -16.6), P.call(2.6, -7.6), P.call(-2.6, -7.6)])
		if f < 0:
			tab.reverse()
		poly(tab, col("7e1d1d"))
		line(P.call(0, -16.2), P.call(0, -8.0), col("c9a03a"), 1.0)
		line(P.call(-2.2, -13.4), P.call(2.2, -13.4), col("c9a03a"), 1.0)
		for i in 3:
			line(P.call(-3.6, -9.5 + i * 0.9), P.call(-2.7, -9.5 + i * 0.9), Color(0.2, 0.2, 0.22, 0.5), 0.5)
	else:
		poly(bodyp, tun)
		# lit left / shaded right
		var shp := PackedVector2Array([P.call(0.8, -16.8), P.call(3.0, -16.8), P.call(3.3, -12.0), P.call(hem, -7.0), P.call(1.4, -7.0)])
		if f < 0:
			shp.reverse()
		poly(shp, Color(0, 0, 0, 0.2) if f > 0 else Color(1, 1, 1, 0.07))
		# folds
		line(P.call(-1.2, -11.0), P.call(-1.8, -7.3), Color(0, 0, 0, 0.25), 0.6)
		line(P.call(1.6, -11.0), P.call(2.3, -7.3), Color(0, 0, 0, 0.25), 0.6)
	if jt == "build":
		var ap := PackedVector2Array([P.call(-1.0, -15.5), P.call(3.2, -15.5), P.call(3.6, -7.8), P.call(-0.6, -7.8)])
		if f < 0:
			ap.reverse()
		poly(ap, col("8a6038"))
		line(P.call(-1.0, -15.5), P.call(-2.8, -16.5), col("5a3a20"), 0.6)
	# belt
	line(P.call(-3.3, -12.0), P.call(3.3, -12.0), col("2e2118"), 1.0)
	if not knight:
		rect(Rect2(P.call(1.6 if f > 0 else 2.4, -12.6), Vector2(0.9, 1.4)), col("6a5a40"))
	pl(bodyp, Color(ink, 0.9), 0.75)
	# ----- head
	var hc: Vector2 = P.call(0.4, -19.7)
	line(P.call(0.2, -16.8), P.call(0.3, -18.0), skin.darkened(0.1), 1.6)
	if knight:
		_knight_head(hc, f, skin, ink)
	else:
		_peasant_head(hc, f, skin, hair, hs, jt, tun, ink, held, sleepy, t)
	# ----- front arm and tools
	_tool_back(tool, hand_f, hand_b, f, t, tool_ang, P)
	line(sh_f, hand_f, sleeve, 2.0)
	line(sh_f + Vector2(0.6 * f, 0), hand_f + Vector2(0.5 * f, 0), Color(ink, 0.4), 0.5)
	circ(hand_f, 1.15, skin if not knight else col("6a6e74"))
	_tool_front(tool, hand_f, f, t, tool_ang, P)
	if knight and not held:
		_kite_shield(P.call(-2.0, -12.5), f)
	# ----- carried things
	if crt != "" and crt != "body":
		_carry(crt, x, by, f, jt)

func _peasant_head(hc: Vector2, f: float, skin: Color, hair: Color, hs: int, jt: String, tun: Color, ink: Color, held: bool, sleepy: bool, t: float) -> void:
	var r := 2.55
	var hood := tun.darkened(0.25).lerp(col("6a5e4a"), 0.4)
	if jt == "bury":
		hood = col("2a2622")
	if hs == 1 or jt == "bury":
		# hood / chaperon
		circ(hc + Vector2(-0.6 * f, -0.3), r + 1.2, Color(ink, 0.9))
		circ(hc + Vector2(-0.6 * f, -0.3), r + 0.6, hood)
		poly(PackedVector2Array([hc + Vector2(-3.4 * f, 0.5), hc + Vector2(-1.0 * f, 3.6), hc + Vector2(-4.4 * f, 3.6)]) if f > 0 else PackedVector2Array([hc + Vector2(-4.4 * f, 3.6), hc + Vector2(-1.0 * f, 3.6), hc + Vector2(-3.4 * f, 0.5)]), hood)
		circ(hc + Vector2(0.7 * f, 0.4), r * 0.82, skin)
		circ(hc + Vector2(1.2 * f, 0.9), r * 0.5, skin.darkened(0.08))
	else:
		circ(hc, r + 0.6, Color(ink, 0.9))
		circ(hc, r, skin)
		circ(hc + Vector2(0.6 * f, 0.8), r * 0.55, skin.darkened(0.08))
		if hs == 2:
			# linen coif
			var cf := col("d8ccb0")
			var pts := PackedVector2Array()
			for i in 9:
				var a := PI * 0.95 + PI * 1.1 * i / 8.0
				pts.append(hc + Vector2(cos(a) * (r + 0.5) - 0.3 * f, sin(a) * (r + 0.5) - 0.2))
			poly(pts, cf)
			pl(pts, Color(ink, 0.7), 0.5, false)
			line(hc + Vector2(-2.0 * f, 0.5), hc + Vector2(-0.8 * f, 2.6), cf, 1.2)
			line(hc + Vector2(-2.6 * f, -0.4), hc + Vector2(-2.6 * f, 1.0), hair, 1.0)
		else:
			var pts := PackedVector2Array()
			for i in 9:
				var a := PI * 0.92 + PI * 1.1 * i / 8.0
				pts.append(hc + Vector2(cos(a) * (r + 0.35) - 0.5 * f, sin(a) * (r + 0.35) - 0.3))
			poly(pts, hair)
			# hair at back of head
			ell(hc + Vector2(-1.6 * f, 0.3), 1.3, 1.8, hair)
	# face
	if held:
		circ(hc + Vector2(1.0 * f, -0.1), 0.45, col("1a120c"))
		circ(hc + Vector2(1.4 * f, 1.4), 0.5, col("3a1a12"))
	elif sleepy:
		line(hc + Vector2(0.6 * f, 0.0), hc + Vector2(1.6 * f, 0.0), col("1a120c"), 0.5)
	else:
		circ(hc + Vector2(1.2 * f, -0.1), 0.42, col("1a120c"))
	circ(hc + Vector2(2.5 * f, 0.6), 0.5, skin.darkened(0.1))

func _knight_head(hc: Vector2, f: float, skin: Color, ink: Color) -> void:
	var st := col("8e9298")
	# mail coif under a nasal helm
	circ(hc + Vector2(-0.3 * f, 0.4), 3.4, Color(ink, 0.9))
	circ(hc + Vector2(-0.3 * f, 0.4), 2.9, col("6a6e74"))
	circ(hc + Vector2(0.8 * f, 0.6), 1.9, skin)
	var pts := PackedVector2Array([hc + Vector2(-3.1, -0.4), hc + Vector2(-2.6, -2.6), hc + Vector2(0, -4.4), hc + Vector2(2.6, -2.6), hc + Vector2(3.1, -0.4)])
	poly(pts, st)
	poly(PackedVector2Array([hc + Vector2(-2.6, -2.6), hc + Vector2(0, -4.4), hc + Vector2(-0.3, -1.0), hc + Vector2(-3.0, -0.6)]), col("b8bcc2"))
	pl(pts, Color(ink, 0.9), 0.6)
	line(hc + Vector2(-3.1, -0.4), hc + Vector2(3.1, -0.4), col("4a4e54"), 0.9)
	line(hc + Vector2(1.6 * f, -0.4), hc + Vector2(1.6 * f, 1.4), st, 0.8)
	circ(hc + Vector2(1.0 * f, 0.1), 0.4, col("1a120c"))

func _kite_shield(p: Vector2, f: float) -> void:
	var pts := PackedVector2Array([p + Vector2(-2.6, -3.4), p + Vector2(2.6, -3.4), p + Vector2(2.7, 0.2), p + Vector2(0, 4.6), p + Vector2(-2.7, 0.2)])
	poly(pts, col("7e1d1d"))
	poly(PackedVector2Array([p + Vector2(-2.6, -1.0), p + Vector2(0, -2.8), p + Vector2(2.6, -1.0), p + Vector2(2.65, 0.4), p + Vector2(0, -1.4), p + Vector2(-2.65, 0.4)]), col("c9a03a"))
	poly(PackedVector2Array([p + Vector2(0.4, -3.4), p + Vector2(2.6, -3.4), p + Vector2(2.7, 0.2), p + Vector2(0.4, 4.0)]), Color(0, 0, 0, 0.2))
	pl(pts, col(INK), 0.7)

func _tool_back(tool: String, hf: Vector2, hb: Vector2, f: float, t: float, ang: float, P: Callable) -> void:
	match tool:
		"rod":
			var tip: Vector2 = P.call(15.0, -24.0)
			line(hf, tip, col("6a4e2e"), 0.9)
			var bobber: Vector2 = P.call(17.5, 3.0 + sin(t * 2.5) * 0.6)
			line(tip, bobber, Color(0.9, 0.9, 0.85, 0.65), 0.5)
			circ(bobber, 0.8, col("b8963a"))
		"spear":
			var bot: Vector2 = P.call(4.4, 0.0)
			var top: Vector2 = P.call(4.4, -30.0)
			line(bot, top, col("5a4028"), 1.0)
			poly(PackedVector2Array([top + Vector2(-1.1, 0.5), top + Vector2(0, -4.2), top + Vector2(1.1, 0.5)]), col("b0b4b8"))
			line(top + Vector2(0, -4.2), top + Vector2(0, 0.5), col("6a6e74"), 0.4)
		"shovel_carry":
			var a: Vector2 = P.call(-3.5, -20.0)
			var b: Vector2 = P.call(3.0, -8.0)
			line(a, b, col("5a4028"), 1.1)
			_shovel_head(a, (a - b).normalized())

func _shovel_head(p: Vector2, dir: Vector2) -> void:
	var n := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array([p - n * 1.6, p + n * 1.6, p + n * 1.4 + dir * 3.5, p + dir * 4.6, p - n * 1.4 + dir * 3.5])
	poly(pts, col("8a8e92"))
	pl(pts, col(INK), 0.5)

func _tool_front(tool: String, hf: Vector2, f: float, t: float, ang: float, P: Callable) -> void:
	match tool:
		"axe", "pick":
			var dir := (hf - (P.call(2.4, -16.0) as Vector2)).normalized()
			var end := hf + dir * 6.0
			line(hf - dir * 1.5, end, col("6a4e2e"), 1.1)
			var n := Vector2(-dir.y, dir.x)
			if tool == "axe":
				var pts := PackedVector2Array([end - dir * 0.5, end + n * 0.3 * f - dir * 2.8, end + n * 3.0 * f - dir * 3.4, end + n * 3.2 * f + dir * 0.6])
				poly(pts, col("9a9ea4"))
				pl(pts, col(INK), 0.5)
			else:
				var pts := PackedVector2Array([end + n * 3.6 + dir * -1.2, end + n * 0.4 + dir * 0.9, end - n * 0.4 + dir * 0.9, end - n * 3.6 + dir * -1.2, end - dir * 0.4])
				ci.draw_polyline(pts, ca(col("8a8e92")), 1.2, true)
		"basket":
			var p: Vector2 = P.call(-3.0, -8.0)
			rect(Rect2(p.x - 2.6, p.y - 2.5, 5.2, 3.5), col("8a6a3a"))
			line(Vector2(p.x - 2.6, p.y - 1.2), Vector2(p.x + 2.6, p.y - 1.2), col("5a4024"), 0.6)
			circ(Vector2(p.x - 1.0, p.y - 2.8), 0.9, col("5a1424"))
			circ(Vector2(p.x + 1.0, p.y - 2.6), 0.9, col("6a1a2c"))
			frame(Rect2(p.x - 2.6, p.y - 2.5, 5.2, 3.5), col(INK), 0.5)
		"hoe", "shovel":
			var bot: Vector2 = P.call(7.5, -0.5 - ang * 2.0)
			var top: Vector2 = P.call(0.5, -15.0 + ang * 2.0)
			line(top, bot, col("6a4e2e"), 1.0)
			if tool == "hoe":
				line(bot, bot + Vector2(-2.2 * f, 0.6), col("8a8e92"), 1.4)
			else:
				_shovel_head(bot, (bot - top).normalized())
		"sickle":
			line(hf, hf + Vector2(1.6 * f, -1.6), col("6a4e2e"), 1.0)
			var c0 := hf + Vector2(1.6 * f, -1.6)
			var pts := PackedVector2Array()
			for i in 7:
				var a := -PI * 0.5 + PI * 1.1 * i / 6.0
				pts.append(c0 + Vector2(cos(a) * 2.6 * f, sin(a) * 2.6 - 2.4))
			ci.draw_polyline(pts, ca(col("a8acb0")), 0.9, true)
		"hammer":
			var dir := Vector2(0.4 * f, -1.0).rotated(-ang * 0.8 * f).normalized()
			var end := hf + dir * 4.5
			line(hf, end, col("6a4e2e"), 1.0)
			var n := Vector2(-dir.y, dir.x)
			line(end - n * 1.6, end + n * 1.6, col("6a6e72"), 2.0)

func _carry(ty: String, x: float, by: float, f: float, jt: String) -> void:
	var hy := by - 19.7
	var P := func(px: float, py: float) -> Vector2: return Vector2(x + px * f, py)
	match ty:
		"wood":
			for i in 2:
				var yy := hy - 4.0 - i * 2.6
				var a: Vector2 = P.call(-7.0 + i, yy)
				var b: Vector2 = P.call(6.0 + i, yy)
				line(a, b, col("2a1c12"), 3.2)
				line(a, b, col("6a4a2c"), 2.4)
				line(a + Vector2(0, -0.6), b + Vector2(0, -0.6), col("8a6a42"), 0.7)
				circ(b, 1.25, col("c8a26a"))
				ring(b, 1.25, col(INK), 0.5)
		"plank":
			var a: Vector2 = P.call(-9.0, hy - 4.0)
			var b: Vector2 = P.call(8.0, hy - 5.5)
			line(a, b, col("2a1c12"), 2.8)
			line(a, b, col("c9a56e"), 2.0)
			line(a + Vector2(0, 0.6), b + Vector2(0, 0.6), col("9a7a48"), 0.5)
		"stone":
			_block(P.call(-2.6, hy + 3.2), 3.0)
		"brick":
			for i in 3:
				var p: Vector2 = P.call(2.6 + (i % 2) * 0.8, by - 9.0 - i * 1.9)
				rect(Rect2(p.x - 2.2, p.y - 1.8, 4.4, 1.8), col("9a4a30"))
				frame(Rect2(p.x - 2.2, p.y - 1.8, 4.4, 1.8), col(INK), 0.5)
		"food":
			var p: Vector2 = P.call(3.4, by - 10.0)
			ell(p + Vector2(0, 1.2), 3.6, 1.6, col("5a4024"))
			rect(Rect2(p.x - 3.4, p.y - 1.0, 6.8, 2.6), col("8a6a3a"))
			line(Vector2(p.x - 3.4, p.y + 0.4), Vector2(p.x + 3.4, p.y + 0.4), col("5a4024"), 0.5)
			if jt == "fish":
				ell(p + Vector2(-0.5, -1.4), 2.6, 1.0, col("8a9aa4"))
				ell(p + Vector2(0.8, -1.9), 2.4, 0.9, col("a2b0b8"))
			elif jt == "farm":
				for i in 4:
					line(p + Vector2(-2.0 + i * 1.3, -0.5), p + Vector2(-2.6 + i * 1.6, -4.0), col("c9a24a"), 0.8)
			else:
				for i in 4:
					circ(p + Vector2(-1.8 + i * 1.2, -1.6 - (i % 2) * 0.6), 1.0, col("6a1a2c"))
			frame(Rect2(p.x - 3.4, p.y - 1.0, 6.8, 2.6), col(INK), 0.5)
		"body":
			# a shrouded body slung over the shoulder
			var pts := PackedVector2Array()
			for q in [Vector2(-8.0, -9.5), Vector2(-7.0, -14.0), Vector2(-4.0, -17.3), Vector2(0.0, -18.3), Vector2(4.0, -17.3), Vector2(6.8, -14.5), Vector2(7.6, -11.5)]:
				pts.append(P.call(q.x, by + q.y))
			ci.draw_polyline(pts, ca(col(INK)), 5.6, true)
			ci.draw_polyline(pts, ca(col("cfc6ae")), 4.2, true)
			var hi := PackedVector2Array()
			for q in pts:
				hi.append(q + Vector2(0, -1.0))
			hi.remove_at(0)
			hi.remove_at(hi.size() - 1)
			ci.draw_polyline(hi, ca(col("e6dfcc")), 1.2, true)
			circ(pts[0] + Vector2(0, 0.4), 2.5, col(INK))
			circ(pts[0] + Vector2(0, 0.4), 2.0, col("cfc6ae"))
			for k in [1, 5]:
				var dd := (pts[k + 1] - pts[k - 1]).normalized()
				var nn := Vector2(-dd.y, dd.x) * 2.0
				line(pts[k] + nn, pts[k] - nn, col("7a6a50"), 0.6)
		_:
			var rc := col(Defs.RESCOL.get(ty, "999999"))
			rect(Rect2(x - 3, hy - 7, 6, 4), rc)
			frame(Rect2(x - 3, hy - 7, 6, 4), col(INK), 0.5)

# ======================================================================= UI bits
func bubble(pos: Vector2, s: String) -> void:
	var w := text_w(s, 11) + 12.0
	var r := Rect2(pos.x - w / 2, pos.y - 17, w, 14)
	# tail
	poly(PackedVector2Array([Vector2(pos.x - 3, r.end.y - 0.5), Vector2(pos.x + 0.5, pos.y + 2.5), Vector2(pos.x + 3, r.end.y - 0.5)]), c("e6d6b0"))
	ci.draw_polyline(PackedVector2Array([Vector2(pos.x - 3, r.end.y), Vector2(pos.x + 0.5, pos.y + 2.5), Vector2(pos.x + 3, r.end.y)]), c(INK, 0.8), 0.8, true)
	_parchment(r)
	rect(Rect2(pos.x - 2.4, r.end.y - 1.2, 4.8, 1.6), c("d9c79f"))
	text(Vector2(pos.x, pos.y - 6.5), s, 11, c("2e1e10"))

func hand(pos: Vector2, k: float) -> void:
	# a leather gauntlet reaching down from above, gripping the villager by the scruff
	var o := pos
	var Q := func(px: float, py: float) -> Vector2: return o + Vector2(px, py) * k
	var lc := col("6e4a2c")
	var ld := col("4a301c")
	var ll := col("8e6840")
	var ink := col("1e140c")
	# shadow cast on the ground handled by game; slight drop shadow here
	var cuff := PackedVector2Array([Q.call(-12, -74), Q.call(20, -74), Q.call(18, -52), Q.call(-8, -52)])
	poly(PackedVector2Array([Q.call(-9, -72), Q.call(23, -72), Q.call(21, -50), Q.call(-5, -50)]), Color(0, 0, 0, 0.18))
	polyo(cuff, ld, ink, 1.4 * k)
	line(Q.call(-11, -68), Q.call(19.5, -68), col("2e1e12"), 1.2 * k)
	for i in 5:
		var px := -9.0 + i * 6.5
		circ(Q.call(px, -71), 0.9 * k, col("b8963a"))
	# back of the hand
	var back := PackedVector2Array([Q.call(-9, -53), Q.call(18, -53), Q.call(20, -40), Q.call(16, -30), Q.call(-6, -30), Q.call(-10, -40)])
	polyo(back, lc, ink, 1.4 * k)
	poly(PackedVector2Array([Q.call(-8, -51), Q.call(4, -51), Q.call(2, -34), Q.call(-7, -34), Q.call(-9, -41)]), ll)
	# stitching
	for i in 4:
		line(Q.call(-2 + i * 5, -50), Q.call(-1 + i * 5.2, -34), Color(col("2e1e12"), 0.6), 0.8 * k)
	# curled fingers
	for i in 4:
		var fx := -6.0 + i * 5.6
		var fr := Rect2(Q.call(fx, -34), Vector2(5.2, 11 - absf(i - 1.5) * 1.6) * k)
		rrect(fr.grow(0.9 * k), 2.6 * k, ink)
		rrect(fr, 2.4 * k, lc if i > 0 else ll)
		line(Q.call(fx + 0.8, -28), Q.call(fx + 4.4, -28), Color(ld, 0.9), 0.9 * k)
	# thumb wrapping from the left
	var th := PackedVector2Array([Q.call(-10, -46), Q.call(-6, -44), Q.call(-3, -32), Q.call(-6, -27), Q.call(-11, -30), Q.call(-13, -40)])
	polyo(th, ll, ink, 1.4 * k)

# ======================================================================= HUD icons
func icon(kind: String, sz: Vector2) -> void:
	var s := minf(sz.x, sz.y) / 20.0
	var o := (sz - Vector2(20, 20) * s) * 0.5
	var P := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	var ink := col("2a1a0e")
	var lw := maxf(0.8, 1.1 * s)
	match kind:
		"gold":
			circ(P.call(11, 12), 6.2 * s, ink)
			circ(P.call(11, 12), 5.4 * s, col("b8892c"))
			circ(P.call(8, 8.5), 6.2 * s, ink)
			circ(P.call(8, 8.5), 5.4 * s, col("e0b545"))
			circ(P.call(8, 8.5), 3.4 * s, col("c99a34"))
			circ(P.call(6.8, 7.2), 1.2 * s, col("f6dc8a"))
		"wood":
			for i in 2:
				var yy := 6.0 + i * 6.0
				var xo := i * 1.5
				var r := PackedVector2Array([P.call(2 + xo, yy - 2.6), P.call(15 + xo, yy - 2.6), P.call(15 + xo, yy + 2.6), P.call(2 + xo, yy + 2.6)])
				polyo(r, col("6e4a2a") if i == 0 else col("5e3e22"), ink, lw)
				line(P.call(3 + xo, yy - 0.8), P.call(13 + xo, yy - 0.8), col("8a6440"), 0.8 * s)
				circ(P.call(15 + xo, yy), 2.6 * s, col("c8a26a"))
				ring(P.call(15 + xo, yy), 2.6 * s, ink, lw)
				ring(P.call(15 + xo, yy), 1.2 * s, col("8a6a40"), 0.6 * s)
			line(P.call(9, 15.5), P.call(10, 17.5), col("4a6a2a"), 1.0 * s)
		"stone":
			var fr := PackedVector2Array([P.call(3, 9), P.call(13, 9), P.call(13, 17), P.call(3, 17)])
			var tp := PackedVector2Array([P.call(3, 9), P.call(7, 4), P.call(17, 4), P.call(13, 9)])
			var sd := PackedVector2Array([P.call(13, 9), P.call(17, 4), P.call(17, 12), P.call(13, 17)])
			poly(fr, col("8e897d"))
			poly(tp, col("bdb7a8"))
			poly(sd, col("625e55"))
			pl(PackedVector2Array([P.call(3, 9), P.call(7, 4), P.call(17, 4), P.call(17, 12), P.call(13, 17), P.call(3, 17)]), ink, lw)
			line(P.call(3, 9), P.call(13, 9), ink, 0.7 * s)
			line(P.call(13, 9), P.call(13, 17), ink, 0.7 * s)
			line(P.call(5, 12), P.call(9, 13), Color(ink, 0.5), 0.6 * s)
		"plank":
			for i in 2:
				var yy := 5.0 + i * 6.0
				var r := PackedVector2Array([P.call(2, yy), P.call(18, yy - 1.5), P.call(18, yy + 3.5), P.call(2, yy + 5)])
				polyo(r, col("c9a56e") if i == 0 else col("b08a55"), ink, lw)
				line(P.call(4, yy + 2), P.call(16, yy + 1), Color(col("7a5a30"), 0.8), 0.6 * s)
				circ(P.call(6, yy + 3), 0.6 * s, col("5a3e20"))
		"brick":
			var rows := [[2.0, 12.0, 9.0], [11.5, 12.0, 6.5], [6.5, 6.0, 9.0]]
			for i in rows.size():
				var rr: Array = rows[i]
				var r := Rect2(P.call(rr[0], rr[1]), Vector2(rr[2], 5) * s)
				rect(r, col("9a4a30") if i != 1 else col("8a4028"))
				rect(Rect2(r.position, Vector2(r.size.x, 1.2 * s)), col("b8664a"))
				frame(r, ink, lw)
		"wheat":
			for i in 3:
				var bx := 7.0 + i * 3.0
				line(P.call(10, 18.5), P.call(bx, 6.5), col("8a6a2a"), 1.0 * s)
				for g in 4:
					var gp: Vector2 = P.call(bx - 0.4 + (g % 2) * 0.8, 3.0 + g * 1.7)
					ell(gp, 1.1 * s, 1.6 * s, col("d9b450"))
					ell_line(gp, 1.1 * s, 1.6 * s, ink, 0.6 * s)
			line(P.call(7, 13.5), P.call(13, 13.5), col("8a3a2a"), 1.6 * s)
		"flour":
			var sk := PackedVector2Array([P.call(4, 18), P.call(3.5, 11), P.call(6, 6), P.call(8, 4.5), P.call(12, 4.5), P.call(14, 6), P.call(16.5, 11), P.call(16, 18)])
			polyo(sk, col("e8e0cc"), ink, lw)
			poly(PackedVector2Array([P.call(10.5, 18), P.call(14, 6), P.call(16.5, 11), P.call(16, 18)]), Color(0, 0, 0, 0.12))
			line(P.call(6.5, 6.5), P.call(13.5, 6.5), col("8a6a40"), 1.2 * s)
			ell(P.call(10, 4), 2.6 * s, 1.2 * s, col("f6f2e6"))
			line(P.call(7, 12), P.call(13, 12), Color(col("b8a888"), 0.8), 0.8 * s)
		"meat":
			ell(P.call(9, 11), 6.6 * s, 5.6 * s, col("8a3226"))
			ell(P.call(8.4, 10.2), 5.2 * s, 4.0 * s, col("b4483a"))
			ell(P.call(7, 9), 2.0 * s, 1.2 * s, col("d47a68"))
			ell_line(P.call(9, 11), 6.6 * s, 5.6 * s, ink, lw)
			line(P.call(13.5, 14.5), P.call(18, 18.5), col("e6dcc6"), 2.2 * s)
			circ(P.call(18.2, 18.2), 1.6 * s, col("e6dcc6"))
			circ(P.call(17.0, 19.2), 1.4 * s, col("e6dcc6"))
		"food":
			# a round loaf of bread
			ell(P.call(10, 12), 8 * s, 6 * s, col("8a5a28"))
			ell(P.call(9.5, 11), 7 * s, 4.6 * s, col("b8823e"))
			ell(P.call(8, 9.5), 3.6 * s, 2.0 * s, col("d2a45c"))
			ell_line(P.call(10, 12), 8 * s, 6 * s, ink, lw)
			for i in 3:
				line(P.call(6 + i * 3.5, 8.5), P.call(8 + i * 3.5, 13.5), col("6a4018"), 1.0 * s)
		"pop":
			var hood := col("6a5a40")
			var pts := PackedVector2Array([P.call(3, 19), P.call(4, 12), P.call(7, 9.5), P.call(13, 9.5), P.call(16, 12), P.call(17, 19)])
			polyo(pts, col("7a6040"), ink, lw)
			circ(P.call(10, 6.5), 4.6 * s, hood)
			ring(P.call(10, 6.5), 4.6 * s, ink, lw)
			circ(P.call(10.8, 7.2), 2.8 * s, col("d8b08a"))
			line(P.call(7, 10), P.call(10, 13), Color(ink, 0.6), 0.8 * s)
		"mood", "sad":
			var k := col("c9a03a") if kind == "mood" else col("8a8478")
			circ(P.call(10, 10), 8 * s, k)
			circ(P.call(9, 9), 6 * s, k.lightened(0.15))
			ring(P.call(10, 10), 8 * s, ink, lw)
			circ(P.call(7.2, 8.4), 0.9 * s, ink)
			circ(P.call(12.8, 8.4), 0.9 * s, ink)
			var pts := PackedVector2Array()
			for i in 7:
				var a := PI * 0.2 + PI * 0.6 * i / 6.0
				if kind == "mood":
					pts.append(P.call(10, 9.5) + Vector2(cos(a), sin(a)) * 4.4 * s)
				else:
					pts.append(P.call(10, 17.5) + Vector2(cos(a), -sin(a)) * 4.0 * s)
			ci.draw_polyline(pts, ca(ink), 1.3 * s, true)
		"sun":
			for i in 16:
				var a := i * TAU / 16.0
				var ln := 9.5 if i % 2 == 0 else 7.6
				var p0: Vector2 = P.call(10, 10) + Vector2(cos(a - 0.12), sin(a - 0.12)) * 5.0 * s
				var p1: Vector2 = P.call(10, 10) + Vector2(cos(a), sin(a)) * ln * s
				var p2: Vector2 = P.call(10, 10) + Vector2(cos(a + 0.12), sin(a + 0.12)) * 5.0 * s
				polyo(PackedVector2Array([p0, p1, p2]), col("c9962e"), ink, 0.6 * s)
			circ(P.call(10, 10), 5.2 * s, col("d8aa3e"))
			circ(P.call(9.2, 9.2), 3.2 * s, col("e8c466"))
			ring(P.call(10, 10), 5.2 * s, ink, lw)
		"moon":
			var pts := PackedVector2Array()
			var mc: Vector2 = P.call(11, 10)
			var rot := Transform2D(-0.35, Vector2.ZERO)
			for i in 13:
				var a := PI * 0.5 + PI * i / 12.0
				pts.append(mc + rot * (Vector2(cos(a), sin(a)) * 8.0 * s))
			for i in range(1, 12):
				var a := PI * 1.5 - PI * i / 12.0
				pts.append(mc + rot * (Vector2(cos(a) * 3.6, sin(a) * 8.0) * s))
			polyo(pts, col("d8d2bc"), ink, lw)
			circ(P.call(5.5, 11), 0.9 * s, col("b8b29c"))
			circ(P.call(7, 6.5), 0.6 * s, col("b8b29c"))
		"grave":
			ell(P.call(10, 18), 8 * s, 2 * s, col("4a5a2a"))
			var pts := PackedVector2Array([P.call(4.5, 18), P.call(4.5, 8)])
			for i in 9:
				var a := PI + PI * i / 8.0
				pts.append(P.call(10, 8) + Vector2(cos(a) * 5.5, sin(a) * 5.5) * s)
			pts.append(P.call(15.5, 18))
			polyo(pts, col("9a9486"), ink, lw)
			rect(Rect2(P.call(12.5, 5), Vector2(3, 13) * s), Color(0, 0, 0, 0.18))
			line(P.call(10, 6), P.call(10, 14), ink, 1.2 * s)
			line(P.call(7.5, 8.5), P.call(12.5, 8.5), ink, 1.2 * s)
			for i in 3:
				line(P.call(4 + i * 5, 19), P.call(5 + i * 5, 16.5), col("4a6a2a"), 0.9 * s)
		"crown":
			var pts := PackedVector2Array([P.call(3, 16), P.call(2, 6), P.call(6.5, 10.5), P.call(10, 4), P.call(13.5, 10.5), P.call(18, 6), P.call(17, 16)])
			polyo(pts, col("c9a03a"), ink, lw)
			poly(PackedVector2Array([P.call(3, 13), P.call(17, 13), P.call(17, 16), P.call(3, 16)]), col("a8822a"))
			line(P.call(3, 13), P.call(17, 13), ink, 0.7 * s)
			circ(P.call(10, 14.5), 1.3 * s, col("7e1d1d"))
			circ(P.call(6, 14.5), 0.9 * s, col("2a4a6a"))
			circ(P.call(14, 14.5), 0.9 * s, col("2a4a6a"))
			for q in [Vector2(2, 6), Vector2(10, 4), Vector2(18, 6)]:
				circ(P.call(q.x, q.y), 1.1 * s, col("e8d08a"))
				ring(P.call(q.x, q.y), 1.1 * s, ink, 0.6 * s)

# ======================================================================= event vignettes
func _circle_below(cc: Vector2, r: float, yl: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var dy := clampf((yl - cc.y) / r, -0.99, 0.99)
	var a0 := asin(dy)
	var a1 := PI - a0
	for i in 21:
		var a := a0 + (a1 - a0) * i / 20.0
		pts.append(cc + Vector2(cos(a), sin(a)) * r)
	return pts

func event_art(kind: String, sz: Vector2) -> void:
	var s := minf(sz.x, sz.y) / 64.0
	var o := (sz - Vector2(64, 64) * s) * 0.5
	var P := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	var ink := col("2a1a0e")
	var lw := maxf(1.0, 1.2 * s)
	var cc: Vector2 = P.call(32, 32)
	var R := 30.0 * s
	# medallion vignette: sky + ground
	var sky := col("c9c2a8")
	var gnd := col("6e7a48")
	match kind:
		"cloud", "sword", "mask", "paw", "skull":
			sky = col("9a9ca0")
			gnd = col("4e5638")
		"fish", "ship":
			sky = col("c4c8c0")
			gnd = col("4e6a74")
		"win", "crown", "flag":
			sky = col("d8c89a")
	circ(cc + Vector2(1.5, 2) * s, R + 1.5 * s, Color(0, 0, 0, 0.25))
	circ(cc, R, sky)
	circ(cc + Vector2(-6, -8) * s, R * 0.55, sky.lightened(0.12))
	poly(_circle_below(cc, R, cc.y + 10 * s), gnd)
	poly(_circle_below(cc, R, cc.y + 20 * s), gnd.darkened(0.15))
	match kind:
		"hourglass":
			polyo(PackedVector2Array([P.call(20, 12), P.call(44, 12), P.call(44, 16), P.call(20, 16)]), col("6e4a2a"), ink, lw)
			polyo(PackedVector2Array([P.call(20, 48), P.call(44, 48), P.call(44, 52), P.call(20, 52)]), col("6e4a2a"), ink, lw)
			polyo(PackedVector2Array([P.call(23, 16), P.call(41, 16), P.call(33, 32), P.call(41, 48), P.call(23, 48), P.call(31, 32)]), col("dce6e8"), ink, lw)
			poly(PackedVector2Array([P.call(26, 20), P.call(38, 20), P.call(32, 30)]), col("d8b040"))
			poly(PackedVector2Array([P.call(32, 38), P.call(39, 47), P.call(25, 47)]), col("d8b040"))
			line(P.call(32, 30), P.call(32, 40), col("d8b040"), 1.2 * s)
		"chest":
			polyo(PackedVector2Array([P.call(14, 30), P.call(50, 30), P.call(50, 48), P.call(14, 48)]), col("7a4a24"), ink, lw)
			polyo(PackedVector2Array([P.call(14, 30), P.call(18, 20), P.call(46, 20), P.call(50, 30)]), col("8e5a2c"), ink, lw)
			rect(Rect2(P.call(14, 34), Vector2(36, 3) * s), col("c9a24a"))
			rect(Rect2(P.call(29, 31), Vector2(6, 9) * s), col("e0b545"))
			circ(P.call(24, 22), 3.0 * s, col("f0cf5a"))
			circ(P.call(31, 19), 3.2 * s, col("e0b545"))
			circ(P.call(39, 21), 3.0 * s, col("f0cf5a"))
		"scroll":
			polyo(PackedVector2Array([P.call(18, 14), P.call(46, 14), P.call(46, 50), P.call(18, 50)]), col("e8dcb8"), ink, lw)
			circ(P.call(18, 14), 4.0 * s, col("cdbd92"))
			circ(P.call(46, 50), 4.0 * s, col("cdbd92"))
			for i in 5:
				line(P.call(23, 21 + i * 6), P.call(41 - (i % 2) * 6, 21 + i * 6), col("6b5236"), 1.2 * s)
			circ(P.call(40, 44), 4.0 * s, col("8e2a1e"))
		"cart":
			# a merchant's covered cart
			var bx := 12.0
			polyo(PackedVector2Array([P.call(bx, 38), P.call(bx + 32, 38), P.call(bx + 30, 46), P.call(bx + 2, 46)]), col("6e4a2a"), ink, lw)
			var cov := PackedVector2Array([P.call(bx + 1, 38)])
			for i in 9:
				var a := PI + PI * i / 8.0
				cov.append(P.call(bx + 16 + cos(a) * 15, 38 + sin(a) * 14))
			cov.append(P.call(bx + 31, 38))
			polyo(cov, col("c9b98e"), ink, lw)
			for i in 3:
				line(P.call(bx + 8 + i * 8, 25), P.call(bx + 8 + i * 8, 38), Color(ink, 0.4), 0.8 * s)
			for wx in [bx + 8, bx + 26]:
				circ(P.call(wx, 47), 5.5 * s, col("4a3220"))
				ring(P.call(wx, 47), 5.5 * s, ink, lw)
				circ(P.call(wx, 47), 1.2 * s, ink)
				for k in 4:
					var a := k * PI / 4.0
					line(P.call(wx, 47) + Vector2(cos(a), sin(a)) * 5 * s, P.call(wx, 47) - Vector2(cos(a), sin(a)) * 5 * s, ink, 0.6 * s)
			line(P.call(bx + 32, 42), P.call(56, 44), col("5a3e26"), 1.6 * s)
			_barrel_ev(P.call(bx + 22, 37), s * 0.9, ink)
		"family":
			_figure(P.call(22, 50), s * 1.5, col("6a5440"), col("d8b08a"), ink, true)
			_figure(P.call(36, 50), s * 1.4, col("7a3a2a"), col("c08a64"), ink, false)
			_figure(P.call(45, 51), s * 0.9, col("4a6232"), col("d8b08a"), ink, true)
			line(P.call(14, 52), P.call(10, 30), col("5a4028"), 1.4 * s)
		"paw":
			# wolf at the forest's edge under a moon
			circ(P.call(44, 18), 6 * s, col("e6e0c8"))
			for i in 4:
				var tx := 8.0 + i * 13.0
				var tp := PackedVector2Array([P.call(tx - 6, 42), P.call(tx, 14 + (i % 2) * 6), P.call(tx + 6, 42)])
				polyo(tp, col("26382a"), ink, 0.8 * s)
			var wc := col("4a4c50")
			for q in [[22, 43, 23, 51], [26, 43, 27, 51], [38, 43, 39, 51], [42, 42, 43, 51]]:
				line(P.call(q[0], q[1]), P.call(q[2], q[3]), ink, 3.0 * s)
				line(P.call(q[0], q[1]), P.call(q[2], q[3]), wc, 1.8 * s)
			polyo(PackedVector2Array([P.call(21, 41), P.call(12, 46), P.call(14, 42), P.call(20, 38)]), wc, ink, 0.8 * s)
			ell(P.call(31, 41), 12 * s, 4.6 * s, wc)
			ell_line(P.call(31, 41), 12 * s, 4.6 * s, ink, lw)
			ell(P.call(30, 39.5), 9 * s, 2.0 * s, col("6a6c70"))
			var hd := PackedVector2Array([P.call(39, 40), P.call(41, 34), P.call(43, 30), P.call(44.5, 33), P.call(50, 36), P.call(49, 38.5), P.call(44, 40)])
			polyo(hd, wc, ink, lw)
			circ(P.call(45.5, 34.5), 0.8 * s, col("d8b44a"))
		"cloud":
			for q in [[22, 24, 11], [36, 20, 13], [46, 27, 9], [30, 29, 10]]:
				circ(P.call(q[0], q[1]), q[2] * s, col("5e6470"))
			for q in [[20, 22, 8], [34, 17, 10]]:
				circ(P.call(q[0], q[1]), q[2] * s, col("7a808a"))
			polyo(PackedVector2Array([P.call(34, 34), P.call(28, 45), P.call(33, 45), P.call(29, 56), P.call(40, 41), P.call(35, 41), P.call(39, 34)]), col("e8d08a"), ink, 0.9 * s)
			for i in 6:
				line(P.call(14 + i * 6, 36), P.call(12 + i * 6, 44), Color(col("c8ccd4"), 0.7), 0.8 * s)
		"seed":
			ell(P.call(32, 46), 12 * s, 6 * s, col("5a4430"))
			var pouch := PackedVector2Array([P.call(22, 44), P.call(20, 32), P.call(26, 26), P.call(38, 26), P.call(44, 32), P.call(42, 44)])
			polyo(pouch, col("8a6a42"), ink, lw)
			line(P.call(25, 28), P.call(39, 28), col("4a3220"), 1.4 * s)
			for q in [Vector2(30, 22), Vector2(34, 20), Vector2(32, 17)]:
				circ(P.call(q.x, q.y), 1.8 * s, col("d8c870"))
				circ(P.call(q.x, q.y), 3.6 * s, Color(col("e8d890"), 0.3))
			line(P.call(48, 46), P.call(48, 36), col("4a6a2a"), 1.2 * s)
			ell(P.call(45.5, 37), 2.6 * s, 1.2 * s, col("5e7a34"))
			ell(P.call(50.5, 38), 2.6 * s, 1.2 * s, col("5e7a34"))
		"flag":
			line(P.call(18, 52), P.call(18, 12), col("4a3624"), 1.6 * s)
			_pennant_ev(P.call(18, 14), s, ink, col("7e1d1d"), col("c9a03a"))
			# pies and a lute-ish garland
			ell(P.call(38, 48), 9 * s, 3.5 * s, col("6e4a2a"))
			ell(P.call(38, 46.5), 8 * s, 3 * s, col("c08a44"))
			ell_line(P.call(38, 46.5), 8 * s, 3 * s, ink, 0.8 * s)
			for i in 5:
				var p: Vector2 = P.call(26 + i * 6, 26 + sin(i * 1.3) * 2.0)
				poly(PackedVector2Array([p, p + Vector2(4, 0) * s, p + Vector2(2, 4) * s]), col(["7e1d1d", "c9a03a", "3a5874", "c9a03a", "7e1d1d"][i]))
			line(P.call(22, 25), P.call(56, 25), Color(ink, 0.6), 0.6 * s)
		"cup":
			# a steaming earthen mug of herb tea
			var m := Rect2(P.call(22, 28), Vector2(18, 20) * s)
			ci.draw_arc(P.call(41, 38), 5 * s, -PI * 0.5, PI * 0.5, 12, ca(ink), 4.2 * s, true)
			ci.draw_arc(P.call(41, 38), 5 * s, -PI * 0.5, PI * 0.5, 12, ca(col("7a5a3a")), 2.6 * s, true)
			rect(m, col("7a5a3a"))
			rect(Rect2(m.position, Vector2(6 * s, m.size.y)), col("9a7a52"))
			rect(Rect2(m.position + Vector2(12 * s, 0), Vector2(6 * s, m.size.y)), Color(0, 0, 0, 0.2))
			frame(m, ink, lw)
			ell(P.call(31, 28), 9 * s, 2.4 * s, col("4a5a2a"))
			for i in 3:
				var xx := 26.0 + i * 5
				ci.draw_polyline(PackedVector2Array([P.call(xx, 24), P.call(xx + 2, 20), P.call(xx, 16), P.call(xx + 2, 12)]), ca(Color(1, 1, 1, 0.55)), 1.2 * s, true)
			ell(P.call(14, 46), 3.4 * s, 1.6 * s, col("5e7a34"))
			ell(P.call(48, 48), 3.4 * s, 1.6 * s, col("5e7a34"))
		"mask":
			# a hooded bandit with a scarf
			var cl := PackedVector2Array([P.call(16, 56), P.call(20, 30), P.call(26, 18), P.call(38, 18), P.call(44, 30), P.call(48, 56)])
			polyo(cl, col("3a3430"), ink, lw)
			ell(P.call(32, 31), 7 * s, 8 * s, col("1a1612"))
			ell(P.call(32, 31), 5.2 * s, 6 * s, col("b08a64"))
			rect(Rect2(P.call(26.5, 32), Vector2(11, 6) * s), col("5a1a1a"))
			circ(P.call(29.5, 29), 0.9 * s, ink)
			circ(P.call(34.5, 29), 0.9 * s, ink)
			line(P.call(28, 27), P.call(31, 27.6), ink, 0.8 * s)
			line(P.call(36, 27), P.call(33, 27.6), ink, 0.8 * s)
			line(P.call(46, 54), P.call(52, 38), col("8a8e92"), 1.6 * s)
		"fish":
			for i in 3:
				ci.draw_arc(P.call(14 + i * 16, 50), 6 * s, PI, TAU, 10, ca(col("8aa8b0")), 1.4 * s, true)
			var fpts := PackedVector2Array()
			for i in 13:
				var a := PI * i / 12.0
				fpts.append(P.call(30 + cos(a) * 14, 34 - sin(a) * 7))
			for i in range(1, 12):
				var a := PI - PI * i / 12.0
				fpts.append(P.call(30 + cos(a) * 14, 34 + sin(a) * 6))
			polyo(fpts, col("7a8e94"), ink, lw)
			ell(P.call(28, 31), 10 * s, 2.5 * s, col("a2b4b8"))
			polyo(PackedVector2Array([P.call(43, 34), P.call(54, 26), P.call(52, 34), P.call(54, 42)]), col("5e7278"), ink, lw)
			circ(P.call(21, 32), 1.4 * s, col("e8e0c8"))
			circ(P.call(21, 32), 0.7 * s, ink)
			line(P.call(25, 29), P.call(25, 38), Color(ink, 0.5), 0.8 * s)
			for i in 3:
				circ(P.call(12 + i * 4, 22 - i * 3), 1.2 * s, Color(1, 1, 1, 0.6))
		"pillar":
			# an old buried ruin
			for q in [[18, 20, 9, 30], [38, 30, 9, 20]]:
				var r := Rect2(P.call(q[0], q[1]), Vector2(q[2], q[3]) * s)
				rect(r, col("a8a090"))
				rect(Rect2(r.position + Vector2(r.size.x * 0.6, 0), Vector2(r.size.x * 0.4, r.size.y)), Color(0, 0, 0, 0.2))
				for k in 3:
					line(r.position + Vector2((k + 1) * r.size.x / 4.0, 0), r.position + Vector2((k + 1) * r.size.x / 4.0, r.size.y), Color(ink, 0.4), 0.7 * s)
				frame(r, ink, lw)
			polyo(PackedVector2Array([P.call(15, 20), P.call(30, 20), P.call(29, 15), P.call(16, 15)]), col("b8b0a0"), ink, lw)
			polyo(PackedVector2Array([P.call(36, 30), P.call(49, 30), P.call(50, 26), P.call(44, 24), P.call(35, 27)]), col("b8b0a0"), ink, lw)
			ell(P.call(32, 51), 22 * s, 4 * s, col("5a4430"))
			line(P.call(50, 50), P.call(56, 38), col("5a4028"), 1.4 * s)
			_shovel_head_ev(P.call(56, 38), s, ink)
		"hammer":
			line(P.call(20, 54), P.call(38, 24), ink, 6.0 * s)
			line(P.call(20, 54), P.call(38, 24), col("7a5a3a"), 4.2 * s)
			var hd := PackedVector2Array([P.call(26, 18), P.call(46, 28), P.call(42, 35), P.call(22, 25)])
			polyo(hd, col("6a6e74"), ink, lw)
			poly(PackedVector2Array([P.call(26, 18), P.call(46, 28), P.call(45, 30), P.call(25, 20)]), col("9a9ea4"))
			for i in 3:
				rect(Rect2(P.call(36 + i * 5, 46 - i * 2), Vector2(9, 2.6) * s), col("c9a56e"))
				frame(Rect2(P.call(36 + i * 5, 46 - i * 2), Vector2(9, 2.6) * s), ink, 0.7 * s)
		"win":
			_castle_ev(P, s, ink, lw)
		"skull":
			# a headstone by candlelight
			ell(P.call(30, 50), 18 * s, 4 * s, col("4a3a28"))
			var pts := PackedVector2Array([P.call(20, 50), P.call(20, 28)])
			for i in 9:
				var a := PI + PI * i / 8.0
				pts.append(P.call(30, 28) + Vector2(cos(a), sin(a)) * 10 * s)
			pts.append(P.call(40, 50))
			polyo(pts, col("8e897d"), ink, lw)
			rect(Rect2(P.call(35, 20), Vector2(5, 30) * s), Color(0, 0, 0, 0.18))
			line(P.call(30, 24), P.call(30, 40), ink, 1.6 * s)
			line(P.call(25, 29), P.call(35, 29), ink, 1.6 * s)
			rect(Rect2(P.call(45, 42), Vector2(4, 8) * s), col("e0d6b8"))
			frame(Rect2(P.call(45, 42), Vector2(4, 8) * s), ink, 0.8 * s)
			circ(P.call(47, 38), 4.5 * s, Color(col("f2c060"), 0.3))
			ell(P.call(47, 39), 1.4 * s, 2.4 * s, col("f2c060"))
			ell(P.call(47, 39.6), 0.7 * s, 1.2 * s, col("fff0c0"))
			for i in 3:
				line(P.call(14 + i * 3, 50), P.call(13 + i * 3, 46), col("4a6a2a"), 0.9 * s)
		"ship":
			for i in 3:
				ci.draw_arc(P.call(12 + i * 18, 48), 7 * s, PI, TAU, 10, ca(col("9ab4ba")), 1.4 * s, true)
			var hull := PackedVector2Array([P.call(12, 38), P.call(52, 38), P.call(46, 47), P.call(18, 47)])
			polyo(hull, col("5a3e26"), ink, lw)
			line(P.call(14, 41), P.call(50, 41), col("7a5a3a"), 1.0 * s)
			line(P.call(32, 38), P.call(32, 10), col("4a3220"), 1.6 * s)
			var sail := PackedVector2Array([P.call(20, 14), P.call(44, 14), P.call(46, 34), P.call(18, 34)])
			polyo(sail, col("d8ccae"), ink, lw)
			for i in 3:
				line(P.call(19 + i * 0.6, 20 + i * 5), P.call(45 - i * 0.3, 20 + i * 5), Color(ink, 0.25), 0.7 * s)
			# heraldic cross on the sail
			rect(Rect2(P.call(29.5, 15), Vector2(5, 19) * s), col("7e1d1d"))
			rect(Rect2(P.call(19, 21.5), Vector2(26, 5) * s), col("7e1d1d"))
			_pennant_ev(P.call(32, 10), s * 0.6, ink, col("7e1d1d"), col("c9a03a"))
		"sword":
			# crossed sword and spear over a shield
			line(P.call(14, 54), P.call(50, 12), col("5a4028"), 2.0 * s)
			poly(PackedVector2Array([P.call(48, 10), P.call(54, 6), P.call(51, 13)]), col("b0b4b8"))
			var sh := PackedVector2Array([P.call(20, 22), P.call(44, 22), P.call(44, 36), P.call(32, 52), P.call(20, 36)])
			polyo(sh, col("7e1d1d"), ink, lw)
			poly(PackedVector2Array([P.call(20, 30), P.call(32, 24), P.call(44, 30), P.call(44, 34), P.call(32, 28), P.call(20, 34)]), col("c9a03a"))
			line(P.call(48, 54), P.call(18, 14), ink, 4.4 * s)
			line(P.call(48, 54), P.call(18, 14), col("c4c8cc"), 2.8 * s)
			line(P.call(44, 52), P.call(52, 46), ink, 3.2 * s)
			line(P.call(44, 52), P.call(52, 46), col("b8963a"), 2.0 * s)
			line(P.call(48, 54), P.call(53, 60), col("4a3220"), 2.2 * s)
		"crown":
			ell(P.call(32, 48), 16 * s, 4 * s, col("5a1a1a"))
			_push(Transform2D(0.0, Vector2(2.2, 2.2) * s, 0.0, P.call(10, 16)))
			icon("crown", Vector2(20, 20))
			_pop()
	ring(cc, R, ink, lw * 1.4)
	ring(cc, R - 2.5 * s, Color(ink, 0.35), 0.8 * s)

func _figure(p: Vector2, s: float, tun: Color, skin: Color, ink: Color, hood: bool) -> void:
	var body := PackedVector2Array([p + Vector2(-5, 0) * s, p + Vector2(-3.2, -11) * s, p + Vector2(3.2, -11) * s, p + Vector2(5, 0) * s])
	polyo(body, tun, ink, 0.9 * s)
	circ(p + Vector2(0, -14) * s, 3.4 * s, ink)
	circ(p + Vector2(0, -14) * s, 2.8 * s, skin)
	if hood:
		ci.draw_arc(p + Vector2(0, -14) * s, 3.0 * s, PI * 0.9, PI * 2.1, 10, ca(tun.darkened(0.2)), 1.8 * s, true)

func _barrel_ev(p: Vector2, s: float, ink: Color) -> void:
	var r := Rect2(p + Vector2(-3, -7) * s, Vector2(6, 7) * s)
	rect(r, col("6e4c2e"))
	line(r.position + Vector2(0, 2 * s), r.position + Vector2(6 * s, 2 * s), ink, 0.6 * s)
	frame(r, ink, 0.8 * s)

func _pennant_ev(p: Vector2, s: float, ink: Color, k: Color, k2: Color) -> void:
	var pts := PackedVector2Array([p, p + Vector2(26, 3) * s, p + Vector2(20, 8) * s, p + Vector2(26, 13) * s, p + Vector2(0, 16) * s])
	polyo(pts, k, ink, 0.9 * s)
	line(p + Vector2(2, 8) * s, p + Vector2(18, 8) * s, k2, 1.6 * s)

func _shovel_head_ev(p: Vector2, s: float, ink: Color) -> void:
	polyo(PackedVector2Array([p + Vector2(-2, -1) * s, p + Vector2(3, 1) * s, p + Vector2(4, -5) * s, p + Vector2(1, -8) * s, p + Vector2(-1, -5) * s]), col("8a8e92"), ink, 0.7 * s)

func _castle_ev(P: Callable, s: float, ink: Color, lw: float) -> void:
	var sc := col("9a9383")
	for q in [[10, 22, 10, 30], [44, 22, 10, 30]]:
		var r := Rect2(P.call(q[0], q[1]), Vector2(q[2], q[3]) * s)
		rect(r, sc)
		rect(Rect2(r.position + Vector2(r.size.x * 0.6, 0), Vector2(r.size.x * 0.4, r.size.y)), Color(0, 0, 0, 0.15))
		frame(r, ink, lw)
		polyo(PackedVector2Array([r.position + Vector2(-1.5 * s, 0), r.position + Vector2(r.size.x * 0.5, -12 * s), r.position + Vector2(r.size.x + 1.5 * s, 0)]), col("4a4f58"), ink, lw)
		line(r.position + Vector2(r.size.x * 0.5, -12 * s), r.position + Vector2(r.size.x * 0.5, -18 * s), ink, 0.8 * s)
		poly(PackedVector2Array([r.position + Vector2(r.size.x * 0.5, -18 * s), r.position + Vector2(r.size.x * 0.5 + 6 * s, -16.5 * s), r.position + Vector2(r.size.x * 0.5, -15 * s)]), col("7e1d1d"))
	var wall := Rect2(P.call(20, 32), Vector2(24, 20) * s)
	rect(wall, sc.lightened(0.05))
	for i in 4:
		rect(Rect2(P.call(20.5 + i * 6.2, 28.5), Vector2(3.6, 3.5) * s), sc.lightened(0.05))
		frame(Rect2(P.call(20.5 + i * 6.2, 28.5), Vector2(3.6, 3.5) * s), ink, 0.7 * s)
	for i in 3:
		line(P.call(20, 37 + i * 5), P.call(44, 37 + i * 5), Color(ink, 0.3), 0.6 * s)
	frame(wall, ink, lw)
	var pts := PackedVector2Array([P.call(27, 52), P.call(27, 43)])
	for i in 7:
		var a := PI + PI * i / 6.0
		pts.append(P.call(32, 43) + Vector2(cos(a), sin(a)) * 5 * s)
	pts.append(P.call(37, 52))
	polyo(pts, col("2a1f16"), ink, 0.8 * s)
	for i in 3:
		line(P.call(29 + i * 3, 40), P.call(29 + i * 3, 52), col("5a5650"), 0.7 * s)
