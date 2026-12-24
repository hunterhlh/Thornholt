extends RefCounted
## Procedural medieval buildings. Local frame: origin at the footprint's top-left
## tile corner on the ground, +X along width, +Z along depth; the door faces +Z.
## Surfaces: "main" (solid), "win" (glowing windows), "cloth" (banners/flags).

const MK = preload("res://scripts/w3d/mk.gd")

const PLASTER := Color("ddd3bb")
const PLASTER2 := Color("d2c6aa")
const TIMBER := Color("4a3424")
const THATCH := Color("9c8452")
const THATCH2 := Color("85703f")
const SLATE := Color("4f5866")
const SLATE2 := Color("5f6878")
const STONE := Color("948e82")
const STONE2 := Color("a8a294")
const STONE3 := Color("7a756b")
const WOOD := Color("7a5a3a")
const WOOD2 := Color("8f6c46")
const WOODD := Color("4e3a28")
const DOOR := Color("4a3020")
const CRIMSON := Color("8e2a1e")
const GOLD := Color("c9a040")
const IRON := Color("45474c")
const SHINGLE := Color("6b5440")
const SHINGLE2 := Color("5c4636")
const GLASS := Color("2a2622")
const EARTH := Color("6e5a40")
const LINEN := Color("e4dcc6")

# ---------------------------------------------------------------- helpers
static func stone_block(k: MK, base: Vector3, size: Vector3, course: float = 0.15, cols: Array = []) -> void:
	var cs: Array = cols if cols.size() > 0 else [STONE, STONE2, STONE3]
	var n := maxi(1, int(round(size.y / course)))
	var ch := size.y / n
	var j := k.jit
	k.jit = 0.07
	for i in n:
		var c: Color = cs[k.rng.randi_range(0, cs.size() - 1)]
		var ins := 0.0 if i % 2 == 0 else 0.008
		k.boxb(base + Vector3(0, i * ch, 0), Vector3(size.x - ins, ch, size.z - ins), c)
	k.jit = j

static func stone_cyl(k: MK, base: Vector3, r: float, h: float, seg: int, course: float = 0.15, top: bool = true) -> void:
	var n := maxi(1, int(round(h / course)))
	var ch := h / n
	var j := k.jit
	k.jit = 0.07
	for i in n:
		var c: Color = [STONE, STONE2, STONE3][k.rng.randi_range(0, 2)]
		var rr := r - (0.0 if i % 2 == 0 else 0.008)
		k.cyl(base + Vector3(0, i * ch, 0), rr, rr, ch, seg, c, top and i == n - 1, null, false, 0.5 if i % 2 == 0 else 0.0)
	k.jit = j

## crenellated parapet along a straight line (local x from x0 to x1 at z, y top of wall)
static func merlons(k: MK, a: Vector3, b: Vector3, w: float, mh: float = 0.13, msz: float = 0.13) -> void:
	var d := b - a
	var ln := d.length()
	var n := maxi(2, int(floor(ln / (msz * 2.0))))
	var dir := d / ln
	for i in n:
		var t := (i + 0.5) / n
		var p := a + d * t
		k.push(Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z) + PI * 0.5), p))
		k.boxb(Vector3.ZERO, Vector3(msz, mh, w), [STONE, STONE2][i % 2])
		k.pop()

static func merlon_ring(k: MK, ctr: Vector3, r: float, n: int, mh: float = 0.12) -> void:
	for i in n:
		var a := TAU * i / n
		k.push(Transform3D(Basis(Vector3.UP, -a), ctr + Vector3(cos(a) * r, 0, sin(a) * r)))
		k.boxb(Vector3.ZERO, Vector3(0.09, mh, 2.0 * PI * r / n * 0.5), [STONE, STONE2][i % 2])
		k.pop()

## window on a face plane (local: plane z=0, outward +z), centre c
static func window(k: MK, c: Vector3, w: float, h: float, shutters: bool = true, frame: Color = TIMBER, sh_col: Color = Color("4f5a3a")) -> void:
	k.surface("win")
	k.box(c + Vector3(0, 0, 0.008), Vector3(w, h, 0.02), GLASS)
	k.surface("main")
	k.box(c + Vector3(0, -h * 0.5 - 0.015, 0.02), Vector3(w + 0.06, 0.03, 0.05), frame)
	k.box(c + Vector3(0, h * 0.5 + 0.012, 0.015), Vector3(w + 0.05, 0.025, 0.035), frame)
	k.box(c + Vector3(0, 0, 0.022), Vector3(0.015, h, 0.015), frame)
	if shutters:
		k.box(c + Vector3(-w * 0.5 - w * 0.27, 0, 0.022), Vector3(w * 0.5, h, 0.02), sh_col)
		k.box(c + Vector3(w * 0.5 + w * 0.27, 0, 0.022), Vector3(w * 0.5, h, 0.02), sh_col)

static func slit(k: MK, c: Vector3, w: float, h: float) -> void:
	k.surface("win")
	k.box(c + Vector3(0, 0, 0.006), Vector3(w, h, 0.02), GLASS)
	k.surface("main")

## door with frame (local face plane z=0), base centre b
static func door(k: MK, b: Vector3, w: float, h: float, arched: bool = false, col: Color = DOOR) -> void:
	k.boxb(b + Vector3(0, 0, 0.01), Vector3(w, h, 0.025), col)
	for i in 3:
		k.boxb(b + Vector3(-w * 0.33 + i * w * 0.33, 0, 0.024), Vector3(0.008, h * 0.97, 0.006), col.darkened(0.3))
	k.boxb(b + Vector3(-w * 0.5 - 0.02, 0, 0.02), Vector3(0.04, h + 0.03, 0.04), TIMBER)
	k.boxb(b + Vector3(w * 0.5 + 0.02, 0, 0.02), Vector3(0.04, h + 0.03, 0.04), TIMBER)
	if arched:
		k.push_at(b + Vector3(0, h, 0.01))
		k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
		k.cyl(Vector3(0, -0.012, 0), w * 0.5, w * 0.5, 0.024, 8, col, true, col, true)
		k.pop()
		k.pop()
		k.boxb(b + Vector3(0, h + w * 0.5, 0.02), Vector3(w + 0.1, 0.05, 0.04), STONE2)
	else:
		k.boxb(b + Vector3(0, h, 0.02), Vector3(w + 0.1, 0.045, 0.045), TIMBER)
	k.box(b + Vector3(w * 0.28, h * 0.5, 0.04), Vector3(0.02, 0.02, 0.02), IRON)

## timber framing on a plaster face (local face plane z=0, x from -hw..hw, y from y0..y1)
static func timbers(k: MK, hw: float, y0: float, y1: float, braces: bool = true, posts: int = 3, col: Color = TIMBER) -> void:
	var t := 0.045
	k.box(Vector3(0, y0 + t * 0.5, 0.01), Vector3(hw * 2.0 + 0.02, t, 0.03), col)
	k.box(Vector3(0, y1 - t * 0.5, 0.01), Vector3(hw * 2.0 + 0.02, t, 0.03), col)
	for i in posts:
		var x := -hw + (hw * 2.0) * float(i) / (posts - 1)
		k.box(Vector3(x, (y0 + y1) * 0.5, 0.01), Vector3(t, y1 - y0, 0.03), col)
	if braces and posts >= 2:
		var x0 := -hw
		var x1 := -hw + (hw * 2.0) / (posts - 1)
		k.beam(Vector3(x0 + 0.02, y0 + 0.04, 0.01), Vector3(x1 - 0.03, y1 - 0.05, 0.01), 0.035, col, 0.03)
		var x2 := hw
		var x3 := hw - (hw * 2.0) / (posts - 1)
		k.beam(Vector3(x2 - 0.02, y0 + 0.04, 0.01), Vector3(x3 + 0.03, y1 - 0.05, 0.01), 0.035, col, 0.03)

## triangular gable wall at local x plane (normal +x if sgn > 0)
static func gable_wall(k: MK, x: float, z0: float, z1: float, y: float, h: float, col: Color, sgn: float, beams: bool = true) -> void:
	var zc := (z0 + z1) * 0.5
	if sgn > 0:
		k.tri(Vector3(x, y, z1), Vector3(x, y, z0), Vector3(x, y + h, zc), col)
	else:
		k.tri(Vector3(x, y, z0), Vector3(x, y, z1), Vector3(x, y + h, zc), col)
	if beams:
		var o := 0.012 * sgn
		k.beam(Vector3(x + o, y, zc), Vector3(x + o, y + h * 0.95, zc), 0.04, TIMBER, 0.03)
		k.beam(Vector3(x + o, y + 0.02, z0 + 0.06), Vector3(x + o, y + h * 0.45, zc - (zc - z0) * 0.45), 0.035, TIMBER, 0.03)
		k.beam(Vector3(x + o, y + 0.02, z1 - 0.06), Vector3(x + o, y + h * 0.45, zc + (z1 - zc) * 0.45), 0.035, TIMBER, 0.03)

## gable wall facing +z at local z plane (ridge along z)
static func gable_wall_z(k: MK, z: float, x0: float, x1: float, y: float, h: float, col: Color) -> void:
	var xc := (x0 + x1) * 0.5
	k.tri(Vector3(x0, y, z), Vector3(x1, y, z), Vector3(xc, y + h, z), col)

## roof gable whose ridge runs along z (front gable), base centre
static func gable_z(k: MK, base: Vector3, w: float, d: float, h: float, col: Color, th: float = 0.05) -> void:
	k.push(Transform3D(Basis(Vector3.UP, PI * 0.5), base))
	k.gable(Vector3.ZERO, d, w, h, col, col, th, false)
	k.pop()

## flag on a pole. pole base b, pole height ph, flag w x h, waving.
static func flag(k: MK, b: Vector3, ph: float, w: float, h: float, c1: Color, c2: Color, pennant: bool = false) -> void:
	k.beam(b, b + Vector3(0, ph, 0), 0.03, WOODD)
	k.box(b + Vector3(0, ph + 0.02, 0), Vector3(0.05, 0.05, 0.05), GOLD)
	k.surface("cloth")
	var top := b.y + ph - 0.03
	var seg := 4
	for i in seg:
		var u0 := float(i) / seg
		var u1 := float(i + 1) / seg
		var x0 := b.x + 0.02 + w * u0
		var x1 := b.x + 0.02 + w * u1
		var hh0 := h * (1.0 - u0 * 0.75) if pennant else h
		var hh1 := h * (1.0 - u1 * 0.75) if pennant else h
		var m0 := top - h * 0.5
		var c := c1
		# two-tone: lower third in c2
		k.quad_uv(Vector3(x0, m0 - hh0 * 0.5, b.z), Vector3(x1, m0 - hh1 * 0.5, b.z), Vector3(x1, m0 + hh1 * 0.5, b.z), Vector3(x0, m0 + hh0 * 0.5, b.z), c,
			Vector2(u0, 1), Vector2(u1, 1), Vector2(u1, 1), Vector2(u0, 1))
		if not pennant:
			k.quad_uv(Vector3(x0, m0 - hh0 * 0.12, b.z + 0.004), Vector3(x1, m0 - hh1 * 0.12, b.z + 0.004), Vector3(x1, m0 + hh1 * 0.12, b.z + 0.004), Vector3(x0, m0 + hh0 * 0.12, b.z + 0.004), c2,
				Vector2(u0, 1), Vector2(u1, 1), Vector2(u1, 1), Vector2(u0, 1))
			k.quad_uv(Vector3(x1, m0 - hh1 * 0.12, b.z - 0.004), Vector3(x0, m0 - hh0 * 0.12, b.z - 0.004), Vector3(x0, m0 + hh0 * 0.12, b.z - 0.004), Vector3(x1, m0 + hh1 * 0.12, b.z - 0.004), c2,
				Vector2(u1, 1), Vector2(u0, 1), Vector2(u0, 1), Vector2(u1, 1))
	k.surface("main")

## hanging banner on a face (plane z=0 outward +z), top centre t
static func banner(k: MK, t: Vector3, w: float, h: float, c1: Color, c2: Color) -> void:
	k.box(t + Vector3(0, 0.015, 0.03), Vector3(w + 0.08, 0.03, 0.03), WOODD)
	k.surface("cloth")
	var seg := 4
	for i in seg:
		var v0 := float(i) / seg
		var v1 := float(i + 1) / seg
		var y0 := t.y - h * v0
		var y1 := t.y - h * v1
		var z := t.z + 0.03
		k.quad_uv(Vector3(t.x - w * 0.5, y1, z), Vector3(t.x + w * 0.5, y1, z), Vector3(t.x + w * 0.5, y0, z), Vector3(t.x - w * 0.5, y0, z), c1,
			Vector2(v1 * 0.25, 1), Vector2(v1 * 0.25, 1), Vector2(v0 * 0.25, 1), Vector2(v0 * 0.25, 1))
	# swallowtail point
	var yb := t.y - h
	k.quad_uv(Vector3(t.x - w * 0.5, yb - w * 0.35, t.z + 0.03), Vector3(t.x, yb, t.z + 0.03), Vector3(t.x + w * 0.5, yb, t.z + 0.03), Vector3(t.x - w * 0.5, yb, t.z + 0.03), c1,
		Vector2(0.27, 1), Vector2(0.25, 1), Vector2(0.25, 1), Vector2(0.25, 1))
	k.quad_uv(Vector3(t.x, yb, t.z + 0.03), Vector3(t.x + w * 0.5, yb - w * 0.35, t.z + 0.03), Vector3(t.x + w * 0.5, yb, t.z + 0.03), Vector3(t.x, yb, t.z + 0.03), c1,
		Vector2(0.25, 1), Vector2(0.27, 1), Vector2(0.25, 1), Vector2(0.25, 1))
	# gold cross / border
	var z2 := t.z + 0.036
	var cy := t.y - h * 0.45
	var cw := w * 0.14
	k.quad_uv(Vector3(t.x - cw, t.y - h * 0.12, z2), Vector3(t.x + cw, t.y - h * 0.12, z2), Vector3(t.x + cw, t.y - h * 0.12 + 0.001, z2), Vector3(t.x - cw, t.y - h * 0.12 + 0.001, z2), c2,
		Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	var ys: Array = [t.y - h * 0.12, cy - h * 0.12, cy - h * 0.37, t.y - h * 0.92]
	for i in 3:
		var a: float = ys[i]
		var bb: float = ys[i + 1] if i < 2 else ys[3]
		if i == 2:
			continue
		k.quad_uv(Vector3(t.x - cw, bb, z2), Vector3(t.x + cw, bb, z2), Vector3(t.x + cw, a, z2), Vector3(t.x - cw, a, z2), c2,
			Vector2((t.y - bb) / h * 0.25, 1), Vector2((t.y - bb) / h * 0.25, 1), Vector2((t.y - a) / h * 0.25, 1), Vector2((t.y - a) / h * 0.25, 1))
	k.quad_uv(Vector3(t.x - w * 0.36, cy - cw, z2), Vector3(t.x + w * 0.36, cy - cw, z2), Vector3(t.x + w * 0.36, cy + cw, z2), Vector3(t.x - w * 0.36, cy + cw, z2), c2,
		Vector2((h * 0.45 + cw) / h * 0.25, 1), Vector2((h * 0.45 + cw) / h * 0.25, 1), Vector2((h * 0.45 - cw) / h * 0.25, 1), Vector2((h * 0.45 - cw) / h * 0.25, 1))
	k.surface("main")

static func barrel(k: MK, p: Vector3, s: float = 1.0) -> void:
	k.cyl(p, 0.075 * s, 0.085 * s, 0.09 * s, 8, WOOD2, false)
	k.cyl(p + Vector3(0, 0.09 * s, 0), 0.085 * s, 0.075 * s, 0.09 * s, 8, WOOD2, true, WOOD.darkened(0.1))
	k.cyl(p + Vector3(0, 0.03 * s, 0), 0.083 * s, 0.083 * s, 0.015 * s, 8, IRON, false)
	k.cyl(p + Vector3(0, 0.14 * s, 0), 0.083 * s, 0.083 * s, 0.015 * s, 8, IRON, false)

static func sack(k: MK, p: Vector3) -> void:
	k.blob(p + Vector3(0, 0.06, 0), Vector3(0.07, 0.065, 0.06), Color("bfae86"), 0.1, 0, Color("8f805e"))
	k.cyl(p + Vector3(0, 0.11, 0), 0.025, 0.035, 0.04, 5, Color("a8976e"), true)

static func log_h(k: MK, a: Vector3, b: Vector3, r: float) -> void:
	var d := b - a
	var ln := d.length()
	var y := d / ln
	var x := Vector3.UP.cross(y).normalized()
	if x.length_squared() < 0.01:
		x = Vector3.RIGHT
	var z := x.cross(y)
	k.push(Transform3D(Basis(x, y, z), a))
	k.cyl(Vector3.ZERO, r, r, ln, 7, Color("5e4630"), true, Color("c9a46e"), true)
	k.pop()

static func logpile(k: MK, p: Vector3, along_x: bool, n: int = 3) -> void:
	var rows := [3, 2, 1]
	for row in mini(n, 3):
		for i in rows[row]:
			var off: float = (i - (rows[row] - 1) * 0.5) * 0.13
			var y := 0.06 + row * 0.11
			if along_x:
				log_h(k, p + Vector3(-0.3, y, off), p + Vector3(0.3, y, off), 0.06)
			else:
				log_h(k, p + Vector3(off, y, -0.3), p + Vector3(off, y, 0.3), 0.06)

static func crate(k: MK, p: Vector3, s: float = 1.0) -> void:
	k.boxb(p, Vector3(0.16, 0.14, 0.16) * s, WOOD2)
	k.boxb(p + Vector3(0, 0.0, 0.081 * s), Vector3(0.16, 0.025, 0.005) * s, WOODD)
	k.boxb(p + Vector3(0, 0.115 * s, 0.081 * s), Vector3(0.16, 0.025, 0.005) * s, WOODD)

static func chimney(k: MK, p: Vector3, y0: float, y1: float) -> Vector3:
	stone_block(k, Vector3(p.x, y0, p.z), Vector3(0.2, y1 - y0, 0.2), 0.12)
	k.boxb(Vector3(p.x, y1, p.z), Vector3(0.24, 0.05, 0.24), STONE3)
	k.boxb(Vector3(p.x, y1 + 0.05, p.z), Vector3(0.12, 0.02, 0.12), Color("2a2622"))
	return Vector3(p.x, y1 + 0.08, p.z)


## thick half-hipped thatch: hip roof + deep eave rim + rolled ridge
static func thatch_roof(k: MK, base: Vector3, w: float, d: float, h: float, ridge: float) -> void:
	var j := k.jit
	k.jit = 0.035
	var th := 0.13
	k.hip(base, w, d, h, ridge, THATCH)
	# second layer gives the soft, bulging look
	k.hip(base + Vector3(0, 0.05, 0), w * 0.86, d * 0.86, h * 0.92, ridge, THATCH.lightened(0.04))
	var dk := THATCH2
	k.box(base + Vector3(0, -th * 0.5, d * 0.5 - 0.02), Vector3(w, th, 0.05), dk)
	k.box(base + Vector3(0, -th * 0.5, -d * 0.5 + 0.02), Vector3(w, th, 0.05), dk)
	k.box(base + Vector3(w * 0.5 - 0.02, -th * 0.5, 0), Vector3(0.05, th, d), dk)
	k.box(base + Vector3(-w * 0.5 + 0.02, -th * 0.5, 0), Vector3(0.05, th, d), dk)
	# rolled ridge with pegged liggers
	var ry := base.y + h + 0.01
	k.beam(Vector3(base.x - ridge * 0.5 - 0.05, ry, base.z), Vector3(base.x + ridge * 0.5 + 0.05, ry, base.z), 0.1, dk)
	for i in 4:
		var x := base.x - ridge * 0.5 + ridge * (i + 0.5) / 4.0
		k.box(Vector3(x, ry - 0.02, base.z), Vector3(0.12, 0.012, 0.2), dk.darkened(0.2))
	k.jit = j

# ---------------------------------------------------------------- buildings
## returns {k: MK, chimneys: Array[Vector3], height: float, extras...}
static func build(type: String, w: int, h: int, opts: Dictionary) -> Dictionary:
	var sd: int = int(opts.get("seed", 1))
	var k := MK.new(sd * 7 + type.length())
	k.jit = 0.04
	var out := {"k": k, "chimneys": [], "height": 1.0}
	match type:
		"house": _house(k, out, sd)
		"hall": _hall(k, out)
		"store": _store(k, out)
		"mill": _mill(k, out)
		"mason": _mason(k, out)
		"well": _well(k, out)
		"tower": _tower(k, out)
		"graveyard": _graveyard(k, out, int(opts.get("graves", 0)))
		"castle": _castle(k, out)
		"farm": _farm(k, out)
		"dock": _dock(k, out)
		"gristmill": _gristmill(k, out)
		"bakery": _bakery(k, out)
		"smokehouse": _smokehouse(k, out)
		_:
			k.boxb(Vector3(w * 0.5, 0, h * 0.5), Vector3(w - 0.3, 0.8, h - 0.3), PLASTER)
			out.height = 0.8
	return out

static func _plinth(k: MK, x0: float, z0: float, x1: float, z1: float, ht: float = 0.14) -> void:
	# stone footing that extends below ground to hide slopes
	stone_block(k, Vector3((x0 + x1) * 0.5, -0.4, (z0 + z1) * 0.5), Vector3(x1 - x0 + 0.06, 0.4 + ht, z1 - z0 + 0.06), 0.18)

static func _house(k: MK, out: Dictionary, sd: int) -> void:
	var v := sd % 3
	var x0 := 0.22
	var x1 := 1.78
	var z0 := 0.42
	var z1 := 1.58
	var yb := 0.12
	var yt := 0.84
	var pl := PLASTER if v != 1 else PLASTER2
	_plinth(k, x0, z0, x1, z1, yb)
	k.boxb(Vector3(1.0, yb, 1.0), Vector3(x1 - x0, yt - yb, z1 - z0), pl)
	# timber frame front/back/sides
	k.push_at(Vector3(1.0, 0, z1))
	timbers(k, (x1 - x0) * 0.5, yb, yt, true, 4)
	window(k, Vector3(-0.47, 0.5, 0), 0.17, 0.17, true, TIMBER, [Color("4f5a3a"), Color("5a3a2a"), Color("3e4a5a")][v])
	window(k, Vector3(0.47, 0.5, 0), 0.17, 0.17, true, TIMBER, [Color("4f5a3a"), Color("5a3a2a"), Color("3e4a5a")][v])
	door(k, Vector3(0.0, yb, 0.0), 0.22, 0.44)
	k.boxb(Vector3(0, 0, 0.1), Vector3(0.36, yb, 0.16), STONE2)
	k.pop()
	k.push_at(Vector3(x1, 0, 1.0), PI * 0.5)
	timbers(k, (z1 - z0) * 0.5, yb, yt, false, 3)
	window(k, Vector3(0.0, 0.5, 0), 0.15, 0.15, false)
	k.pop()
	k.push_at(Vector3(x0, 0, 1.0), -PI * 0.5)
	timbers(k, (z1 - z0) * 0.5, yb, yt, true, 3)
	k.pop()
	k.push_at(Vector3(1.0, 0, z0), PI)
	timbers(k, (x1 - x0) * 0.5, yb, yt, false, 4)
	k.pop()
	var rh := 0.78
	thatch_roof(k, Vector3(1.0, yt - 0.03, 1.0), x1 - x0 + 0.36, z1 - z0 + 0.46, rh, (x1 - x0) * 0.42)
	var cx := x1 - 0.32 if v != 2 else x0 + 0.32
	out.chimneys.append(chimney(k, Vector3(cx, 0, 0.78), 0.5, 1.62))
	# yard details
	if v == 0:
		logpile(k, Vector3(x0 - 0.02, 0, 1.78), true, 2)
	elif v == 1:
		barrel(k, Vector3(x1 + 0.0, 0, 1.75))
		sack(k, Vector3(x1 - 0.2, 0, 1.78))
	else:
		# small garden fence + cabbages
		for i in 5:
			k.boxb(Vector3(x1 - 0.05 - i * 0.12, 0, 1.92), Vector3(0.025, 0.12, 0.025), WOOD)
		k.boxb(Vector3(x1 - 0.29, 0.08, 1.92), Vector3(0.5, 0.02, 0.02), WOOD)
		for i in 3:
			k.blob(Vector3(x1 - 0.1 - i * 0.14, 0.03, 1.78), Vector3(0.045, 0.035, 0.045), Color("5e7a3a"), 0.15, 0)
	out.height = yt + rh

static func _hall(k: MK, out: Dictionary) -> void:
	var x0 := 0.25
	var x1 := 2.75
	var z0 := 0.6
	var z1 := 2.35
	var yb := 0.14
	var y1 := 0.84
	var y2 := 1.5
	_plinth(k, x0, z0, x1, z1, yb)
	stone_block(k, Vector3(1.5, yb, (z0 + z1) * 0.5), Vector3(x1 - x0, y1 - yb, z1 - z0), 0.14)
	# jettied upper floor
	var j := 0.06
	k.boxb(Vector3(1.5, y1, (z0 + z1) * 0.5), Vector3(x1 - x0 + j * 2.0, 0.06, z1 - z0 + j * 2.0), TIMBER)
	k.boxb(Vector3(1.5, y1 + 0.06, (z0 + z1) * 0.5), Vector3(x1 - x0 + j * 2.0, y2 - y1 - 0.06, z1 - z0 + j * 2.0), PLASTER)
	k.push_at(Vector3(1.5, 0, z1 + j))
	timbers(k, (x1 - x0) * 0.5 + j, y1 + 0.06, y2, true, 7)
	for i in [-0.95, -0.55, 0.55, 0.95]:
		window(k, Vector3(i, y1 + 0.36, 0), 0.15, 0.2, false)
	k.pop()
	k.push_at(Vector3(1.5, 0, z1))
	for i in [-0.8, -0.45, 0.45, 0.8]:
		window(k, Vector3(i, 0.5, 0), 0.13, 0.2, false, STONE3)
	k.pop()
	for sgn in [-1.0, 1.0]:
		k.push_at(Vector3(1.5 + sgn * ((x1 - x0) * 0.5 + j), 0, (z0 + z1) * 0.5), sgn * PI * 0.5)
		timbers(k, (z1 - z0) * 0.5 + j, y1 + 0.06, y2, sgn > 0, 5)
		window(k, Vector3(0.3, y1 + 0.36, 0), 0.15, 0.2, false)
		window(k, Vector3(-0.3, y1 + 0.36, 0), 0.15, 0.2, false)
		k.pop()
		k.push_at(Vector3(1.5 + sgn * (x1 - x0) * 0.5, 0, (z0 + z1) * 0.5), sgn * PI * 0.5)
		window(k, Vector3(0.0, 0.5, 0), 0.13, 0.2, false, STONE3)
		k.pop()
	# main slate roof
	var rh := 1.0
	var gw := x1 - x0 + j * 2.0
	gable_wall(k, 1.5 + gw * 0.5, z0 - j, z1 + j, y2, rh * 0.85, PLASTER, 1.0)
	gable_wall(k, 1.5 - gw * 0.5, z0 - j, z1 + j, y2, rh * 0.85, PLASTER, -1.0)
	k.jit = 0.05
	k.gable(Vector3(1.5, y2 - 0.03, (z0 + z1) * 0.5), gw + 0.24, z1 - z0 + j * 2.0 + 0.34, rh, SLATE, SLATE, 0.07, false)
	# slate courses
	for i in 4:
		var t := 0.15 + i * 0.21
		var dz := (z1 - z0 + j * 2.0 + 0.34) * 0.5 * (1.0 - t)
		var yy := y2 - 0.03 + rh * t
		k.box(Vector3(1.5, yy + 0.008, (z0 + z1) * 0.5 + dz), Vector3(gw + 0.25, 0.02, 0.04), SLATE2)
		k.box(Vector3(1.5, yy + 0.008, (z0 + z1) * 0.5 - dz), Vector3(gw + 0.25, 0.02, 0.04), SLATE2)
	k.beam(Vector3(1.5 - gw * 0.5 - 0.12, y2 - 0.03 + rh + 0.01, (z0 + z1) * 0.5), Vector3(1.5 + gw * 0.5 + 0.12, y2 - 0.03 + rh + 0.01, (z0 + z1) * 0.5), 0.07, Color("3c434e"))
	k.jit = 0.04
	# front cross gable over the entrance
	var fz0 := 1.45
	var fz1 := z1 + j + 0.12
	k.boxb(Vector3(1.5, y1 + 0.06, (fz0 + fz1) * 0.5), Vector3(0.9, y2 - y1 - 0.06, fz1 - fz0), PLASTER)
	k.push_at(Vector3(1.5, 0, fz1))
	timbers(k, 0.45, y1 + 0.06, y2, true, 3)
	window(k, Vector3(0, y1 + 0.36, 0), 0.18, 0.22, true, TIMBER, Color("6a2a22"))
	gable_wall_z(k, 0.0, -0.45, 0.45, y2, 0.62, PLASTER)
	k.beam(Vector3(0, y2, 0.012), Vector3(0, y2 + 0.58, 0.012), 0.04, TIMBER, 0.03)
	k.beam(Vector3(-0.42, y2 + 0.02, 0.012), Vector3(0, y2 + 0.3, 0.012), 0.035, TIMBER, 0.03)
	k.beam(Vector3(0.42, y2 + 0.02, 0.012), Vector3(0, y2 + 0.3, 0.012), 0.035, TIMBER, 0.03)
	k.pop()
	gable_z(k, Vector3(1.5, y2 - 0.03, (fz0 + fz1) * 0.5 + 0.08), 1.15, fz1 - fz0 + 0.22, 0.66, SLATE, 0.06)
	# porch and door
	k.push_at(Vector3(1.5, 0, z1))
	door(k, Vector3(0, yb, 0), 0.3, 0.48, true)
	k.boxb(Vector3(0, 0, 0.12), Vector3(0.6, yb, 0.22), STONE2)
	k.boxb(Vector3(0, 0, 0.26), Vector3(0.5, yb * 0.5, 0.1), STONE)
	# heraldic shield above the door
	k.box(Vector3(0, 0.76, 0.03), Vector3(0.16, 0.18, 0.02), CRIMSON)
	k.box(Vector3(0, 0.76, 0.042), Vector3(0.03, 0.13, 0.01), GOLD)
	k.box(Vector3(0, 0.79, 0.042), Vector3(0.1, 0.03, 0.01), GOLD)
	k.pop()
	# chimneys
	out.chimneys.append(chimney(k, Vector3(0.55, 0, 1.15), 1.4, 2.6))
	out.chimneys.append(chimney(k, Vector3(2.45, 0, 1.15), 1.4, 2.6))
	# banner pole on the cross gable apex
	flag(k, Vector3(1.5, y2 + 0.6, fz1 - 0.1), 0.55, 0.36, 0.2, CRIMSON, GOLD, true)
	barrel(k, Vector3(x1 + 0.05, 0, z1 + 0.25))
	barrel(k, Vector3(x1 - 0.13, 0, z1 + 0.33), 0.9)
	sack(k, Vector3(x0 + 0.05, 0, z1 + 0.3))
	out.height = y2 + rh

static func _store(k: MK, out: Dictionary) -> void:
	var x0 := 0.2
	var x1 := 1.8
	var z0 := 0.42
	var z1 := 1.62
	var yb := 0.1
	var yt := 0.82
	_plinth(k, x0, z0, x1, z1, yb)
	k.boxb(Vector3(1.0, yb, 1.0), Vector3(x1 - x0, yt - yb, z1 - z0), WOOD)
	# vertical planks on the front and sides
	var n := 12
	for i in n:
		var x := x0 + (x1 - x0) * (i + 0.5) / n
		k.boxb(Vector3(x, yb, z1 + 0.008), Vector3((x1 - x0) / n - 0.012, yt - yb, 0.016), WOOD2 if i % 2 == 0 else WOOD)
	for sgn in [-1.0, 1.0]:
		for i in 8:
			var z := z0 + (z1 - z0) * (i + 0.5) / 8.0
			var xx: float = 1.0 + sgn * ((x1 - x0) * 0.5 + 0.008)
			k.boxb(Vector3(xx, yb, z), Vector3(0.016, yt - yb, (z1 - z0) / 8.0 - 0.012), WOOD2 if i % 2 == 0 else WOOD)
	for p in [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x0, 0, z1), Vector3(x1, 0, z1)]:
		k.boxb(p + Vector3(0, yb, 0), Vector3(0.07, yt - yb, 0.07), WOODD)
	# big double door with Z braces
	k.push_at(Vector3(1.0, 0, z1 + 0.016))
	k.boxb(Vector3(0, yb, 0.0), Vector3(0.5, 0.52, 0.02), DOOR)
	for sgn in [-1.0, 1.0]:
		k.box(Vector3(sgn * 0.125, yb + 0.08, 0.014), Vector3(0.22, 0.035, 0.01), WOODD)
		k.box(Vector3(sgn * 0.125, yb + 0.44, 0.014), Vector3(0.22, 0.035, 0.01), WOODD)
		k.beam(Vector3(sgn * 0.02, yb + 0.1, 0.014), Vector3(sgn * 0.22, yb + 0.42, 0.014), 0.03, WOODD, 0.01)
	k.box(Vector3(0, yb + 0.26, 0.01), Vector3(0.012, 0.52, 0.02), Color("2a1e14"))
	k.boxb(Vector3(0, yb + 0.52, 0.01), Vector3(0.6, 0.05, 0.04), WOODD)
	k.pop()
	# hayloft door in the gable
	var rh := 0.58
	gable_wall(k, x1, z0, z1, yt, rh * 0.8, WOOD, 1.0, false)
	gable_wall(k, x0, z0, z1, yt, rh * 0.8, WOOD, -1.0, false)
	k.jit = 0.06
	k.gable(Vector3(1.0, yt - 0.03, 1.0), x1 - x0 + 0.26, z1 - z0 + 0.36, rh, SHINGLE, SHINGLE, 0.06, false)
	for i in 3:
		var t := 0.2 + i * 0.27
		var dz := (z1 - z0 + 0.36) * 0.5 * (1.0 - t)
		var yy := yt - 0.03 + rh * t
		k.box(Vector3(1.0, yy + 0.008, 1.0 + dz), Vector3(x1 - x0 + 0.27, 0.02, 0.035), SHINGLE2)
		k.box(Vector3(1.0, yy + 0.008, 1.0 - dz), Vector3(x1 - x0 + 0.27, 0.02, 0.035), SHINGLE2)
	k.beam(Vector3(x0 - 0.14, yt - 0.03 + rh + 0.005, 1.0), Vector3(x1 + 0.14, yt - 0.03 + rh + 0.005, 1.0), 0.06, WOODD)
	k.jit = 0.04
	barrel(k, Vector3(x1 - 0.12, 0, z1 + 0.2))
	barrel(k, Vector3(x1 + 0.06, 0, z1 + 0.14), 0.9)
	sack(k, Vector3(x0 + 0.12, 0, z1 + 0.2))
	sack(k, Vector3(x0 + 0.28, 0, z1 + 0.24))
	crate(k, Vector3(x0 + 0.05, 0, z1 + 0.02))
	out.height = yt + rh

static func _mill(k: MK, out: Dictionary) -> void:
	var x0 := 0.3
	var x1 := 2.7
	var z0 := 0.4
	var z1 := 1.45
	var yt := 0.88
	k.boxb(Vector3(1.5, -0.3, 0.92), Vector3(2.6, 0.32, 1.3), EARTH)
	# timber floor
	k.boxb(Vector3(1.5, 0.0, 0.92), Vector3(2.5, 0.04, 1.15), WOOD)
	for x in [x0, 1.5, x1]:
		for z in [z0, z1]:
			k.boxb(Vector3(x, 0, z), Vector3(0.08, yt, 0.08), WOODD)
	# back wall of planks
	for i in 14:
		var x := x0 + (x1 - x0) * (i + 0.5) / 14.0
		k.boxb(Vector3(x, 0.02, z0 - 0.02), Vector3((x1 - x0) / 14.0 - 0.01, yt - 0.04, 0.03), WOOD2 if i % 2 == 0 else WOOD)
	k.beam(Vector3(x0, yt - 0.06, z1), Vector3(x1, yt - 0.06, z1), 0.06, WOODD)
	k.beam(Vector3(x0, 0.3, z1), Vector3(x0 + 0.35, yt - 0.06, z1), 0.04, WOODD)
	k.beam(Vector3(x1, 0.3, z1), Vector3(x1 - 0.35, yt - 0.06, z1), 0.04, WOODD)
	# roof
	var rh := 0.5
	k.jit = 0.06
	k.gable(Vector3(1.5, yt, 0.92), x1 - x0 + 0.3, z1 - z0 + 0.45, rh, SHINGLE, SHINGLE, 0.06, false)
	gable_wall(k, x1, z0, z1, yt, rh * 0.75, WOOD, 1.0, false)
	gable_wall(k, x0, z0, z1, yt, rh * 0.75, WOOD, -1.0, false)
	k.beam(Vector3(x0 - 0.16, yt + rh + 0.005, 0.92), Vector3(x1 + 0.16, yt + rh + 0.005, 0.92), 0.06, WOODD)
	k.jit = 0.04
	# saw bench and log
	k.boxb(Vector3(1.4, 0.04, 0.95), Vector3(1.2, 0.2, 0.22), WOODD)
	for x in [0.85, 1.95]:
		k.boxb(Vector3(x, 0.04, 0.95), Vector3(0.06, 0.2, 0.3), WOODD)
	log_h(k, Vector3(0.85, 0.3, 0.95), Vector3(1.95, 0.3, 0.95), 0.075)
	# log pile and plank stack
	logpile(k, Vector3(0.12, 0, 1.0), false, 3)
	for i in 5:
		k.boxb(Vector3(2.6, 0.04 + i * 0.035, 1.62), Vector3(0.62, 0.03, 0.16), Color("d6a565") if i % 2 == 0 else Color("c4935a"))
	k.blob(Vector3(1.4, 0.04, 1.24), Vector3(0.18, 0.04, 0.1), Color("d9bf8c"), 0.2, 0)
	out.saw = Vector3(1.4, 0.3, 0.95)
	out.height = yt + rh

## a frame saw mesh (animated separately)
static func saw_mesh() -> MK:
	var k := MK.new(5)
	k.beam(Vector3(-0.08, -0.2, 0), Vector3(-0.08, 0.32, 0), 0.03, WOODD)
	k.beam(Vector3(0.08, -0.2, 0), Vector3(0.08, 0.32, 0), 0.03, WOODD)
	k.beam(Vector3(-0.12, 0.3, 0), Vector3(0.12, 0.3, 0), 0.03, WOODD)
	k.box(Vector3(0, 0.05, 0), Vector3(0.012, 0.5, 0.008), Color("b8bcc0"))
	return k

static func _mason(k: MK, out: Dictionary) -> void:
	k.boxb(Vector3(1.5, -0.3, 1.0), Vector3(2.7, 0.31, 1.6), Color("8a8070"))
	# stone hut
	var x0 := 0.15
	var x1 := 1.2
	var z0 := 0.3
	var z1 := 1.3
	stone_block(k, Vector3((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.72, z1 - z0), 0.12)
	k.push_at(Vector3((x0 + x1) * 0.5, 0, z1))
	door(k, Vector3(0.12, 0.0, 0.0), 0.2, 0.42)
	window(k, Vector3(-0.25, 0.46, 0), 0.13, 0.14, false, STONE3)
	k.pop()
	k.push_at(Vector3(x1, 0, (z0 + z1) * 0.5), PI * 0.5)
	window(k, Vector3(0.0, 0.46, 0), 0.13, 0.14, false, STONE3)
	k.pop()
	gable_wall(k, x1, z0, z1, 0.72, 0.38, STONE2, 1.0, false)
	gable_wall(k, x0, z0, z1, 0.72, 0.38, STONE2, -1.0, false)
	k.gable(Vector3((x0 + x1) * 0.5, 0.7, (z0 + z1) * 0.5), x1 - x0 + 0.2, z1 - z0 + 0.3, 0.45, SLATE, SLATE, 0.06, false)
	k.beam(Vector3(x0 - 0.1, 1.155, (z0 + z1) * 0.5), Vector3(x1 + 0.1, 1.155, (z0 + z1) * 0.5), 0.06, Color("3c434e"))
	out.chimneys.append(chimney(k, Vector3(x0 + 0.2, 0, 0.6), 0.6, 1.25))
	# cut block stack (pyramid)
	var bc := Color("c9c2b0")
	for row in 3:
		for i in 3 - row:
			for j in 2:
				k.boxb(Vector3(2.0 + i * 0.2 + row * 0.1, row * 0.14, 0.45 + j * 0.2), Vector3(0.18, 0.13, 0.18), bc if (i + j + row) % 2 == 0 else bc.darkened(0.08))
	# rough stones
	k.jit = 0.1
	for i in 4:
		k.blob(Vector3(2.55 + (i % 2) * 0.16, 0.07, 1.25 + (i / 2) * 0.17), Vector3(0.1, 0.08, 0.09), STONE3, 0.25, 0, STONE3.darkened(0.3))
	k.jit = 0.04
	# work bench with a block
	k.boxb(Vector3(1.75, 0.0, 1.35), Vector3(0.45, 0.22, 0.22), WOODD)
	k.boxb(Vector3(1.75, 0.22, 1.35), Vector3(0.16, 0.12, 0.16), bc)
	# A-frame hoist
	k.beam(Vector3(1.45, 0, 0.55), Vector3(1.6, 1.0, 0.75), 0.05, WOOD)
	k.beam(Vector3(1.75, 0, 0.55), Vector3(1.6, 1.0, 0.75), 0.05, WOOD)
	k.beam(Vector3(1.6, 0, 1.05), Vector3(1.6, 1.0, 0.75), 0.05, WOOD)
	k.beam(Vector3(1.6, 0.98, 0.75), Vector3(1.6, 0.45, 0.75), 0.012, Color("8a7a5a"))
	k.boxb(Vector3(1.6, 0.3, 0.75), Vector3(0.16, 0.15, 0.16), bc)
	out.height = 1.2

static func _well(k: MK, out: Dictionary) -> void:
	var c := Vector3(0.5, 0, 0.5)
	stone_cyl(k, c + Vector3(0, -0.2, 0), 0.27, 0.48, 9, 0.12, false)
	k.disc(c + Vector3(0, 0.26, 0), 0.22, 9, Color("1e2a30"))
	k.ring(c + Vector3(0, 0.28, 0), 0.2, 0.29, 9, STONE2)
	for sgn in [-1.0, 1.0]:
		k.boxb(c + Vector3(sgn * 0.25, 0.2, 0), Vector3(0.05, 0.5, 0.05), WOODD)
	k.beam(c + Vector3(-0.3, 0.52, 0), c + Vector3(0.3, 0.52, 0), 0.035, WOOD)
	k.beam(c + Vector3(0.3, 0.52, 0), c + Vector3(0.36, 0.45, 0), 0.02, WOODD)
	k.beam(c + Vector3(0, 0.52, 0), c + Vector3(0, 0.38, 0), 0.008, Color("8a7a5a"))
	k.cyl(c + Vector3(0, 0.3, 0), 0.045, 0.055, 0.08, 6, WOOD2, true, WOOD)
	k.gable(c + Vector3(0, 0.68, 0), 0.72, 0.56, 0.22, SHINGLE, SHINGLE, 0.04, false)
	gable_wall(k, 0.5 + 0.27, 0.27, 0.73, 0.68, 0.17, WOOD, 1.0, false)
	gable_wall(k, 0.5 - 0.27, 0.27, 0.73, 0.68, 0.17, WOOD, -1.0, false)
	k.cyl(c + Vector3(0.18, 0.0, 0.3), 0.05, 0.06, 0.09, 6, WOOD2, true, Color("3a5a6a"))
	out.height = 0.92

static func _tower(k: MK, out: Dictionary) -> void:
	var c := Vector3(1.0, 0, 1.0)
	stone_block(k, c + Vector3(0, -0.35, 0), Vector3(1.25, 0.75, 1.25), 0.13)
	var py := 2.0
	var lo := 0.52
	var hi := 0.44
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			k.beam(c + Vector3(sx * lo, 0.38, sz * lo), c + Vector3(sx * hi, py, sz * hi), 0.09, TIMBER)
	# cross braces
	for lvl in [[0.42, 1.2], [1.2, 1.95]]:
		var ya: float = lvl[0]
		var yb: float = lvl[1]
		var ra := lerpf(lo, hi, (ya - 0.38) / (py - 0.38))
		var rb := lerpf(lo, hi, (yb - 0.38) / (py - 0.38))
		for s in [-1.0, 1.0]:
			k.beam(c + Vector3(-ra, ya, s * ra), c + Vector3(rb, yb, s * rb), 0.045, WOOD)
			k.beam(c + Vector3(ra, ya, s * ra), c + Vector3(-rb, yb, s * rb), 0.045, WOOD)
			k.beam(c + Vector3(s * ra, ya, -ra), c + Vector3(s * rb, yb, rb), 0.045, WOOD)
			k.beam(c + Vector3(s * ra, ya, ra), c + Vector3(s * rb, yb, -rb), 0.045, WOOD)
		k.beam(c + Vector3(-rb, yb, rb), c + Vector3(rb, yb, rb), 0.05, TIMBER)
	# ladder
	for sgn in [-1.0, 1.0]:
		k.beam(c + Vector3(sgn * 0.09, 0.38, 0.66), c + Vector3(sgn * 0.09, py, 0.47), 0.03, WOOD2)
	for i in 9:
		var t := (i + 0.5) / 9.0
		k.beam(c + Vector3(-0.09, lerpf(0.38, py, t), lerpf(0.66, 0.47, t)), c + Vector3(0.09, lerpf(0.38, py, t), lerpf(0.66, 0.47, t)), 0.02, WOOD2)
	# platform + plank parapet
	k.boxb(c + Vector3(0, py, 0), Vector3(1.25, 0.08, 1.25), WOOD)
	var pr := 0.6
	for side in 4:
		k.push_at(c + Vector3(0, py + 0.08, 0), side * PI * 0.5)
		for i in 7:
			var x := -pr + pr * 2.0 * (i + 0.5) / 7.0
			k.boxb(Vector3(x, 0, pr), Vector3(pr * 2.0 / 7.0 - 0.01, 0.26, 0.04), WOOD2 if i % 2 == 0 else WOOD)
		k.boxb(Vector3(0, 0.26, pr), Vector3(pr * 2.0 + 0.04, 0.04, 0.06), WOODD)
		k.pop()
	# roof posts and pyramid roof
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			k.boxb(c + Vector3(sx * 0.56, py + 0.08, sz * 0.56), Vector3(0.06, 0.62, 0.06), TIMBER)
	k.jit = 0.06
	k.hip(c + Vector3(0, py + 0.68, 0), 1.45, 1.45, 0.6, 0.0, SHINGLE)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			k.beam(c + Vector3(sx * 0.74, py + 0.67, sz * 0.74), c + Vector3(0, py + 1.29, 0), 0.05, SHINGLE2.darkened(0.2))
	k.jit = 0.04
	# lantern (glows at night)
	k.surface("win")
	k.box(c + Vector3(0.3, py + 0.48, 0.3), Vector3(0.07, 0.09, 0.07), Color("4a3a20"))
	k.surface("main")
	flag(k, c + Vector3(0, py + 1.25, 0), 0.5, 0.4, 0.2, CRIMSON, GOLD, true)
	out.height = py + 1.3

static func _graveyard(k: MK, out: Dictionary, graves: int) -> void:
	k.boxb(Vector3(1.0, -0.2, 1.0), Vector3(1.9, 0.215, 1.9), Color("55663a"))
	# low stone wall with a gap for the lychgate
	var y := 0.0
	var wcol := [STONE, STONE2, STONE3]
	k.jit = 0.08
	for i in 9:
		var x := 0.1 + 1.8 * (i + 0.5) / 9.0
		k.boxb(Vector3(x, y, 0.1), Vector3(0.2, 0.18, 0.1), wcol[i % 3])
		if absf(x - 1.0) > 0.25:
			k.boxb(Vector3(x, y, 1.9), Vector3(0.2, 0.18, 0.1), wcol[(i + 1) % 3])
	for i in 9:
		var z := 0.1 + 1.8 * (i + 0.5) / 9.0
		k.boxb(Vector3(0.1, y, z), Vector3(0.1, 0.18, 0.2), wcol[(i + 2) % 3])
		k.boxb(Vector3(1.9, y, z), Vector3(0.1, 0.18, 0.2), wcol[i % 3])
	k.jit = 0.04
	# lychgate
	for sgn in [-1.0, 1.0]:
		k.boxb(Vector3(1.0 + sgn * 0.26, 0, 1.9), Vector3(0.1, 0.3, 0.1), STONE2)
		k.boxb(Vector3(1.0 + sgn * 0.26, 0.3, 1.9), Vector3(0.12, 0.03, 0.12), STONE3)

	# graves
	var slots := [Vector2(0.45, 0.55), Vector2(1.0, 0.55), Vector2(1.55, 0.55), Vector2(0.45, 1.05), Vector2(1.0, 1.05), Vector2(1.55, 1.05),
		Vector2(0.45, 1.5), Vector2(1.55, 1.5)]
	for i in mini(graves, slots.size()):
		var s: Vector2 = slots[i]
		k.blob(Vector3(s.x, 0.0, s.y + 0.12), Vector3(0.13, 0.05, 0.2), Color("6a5236"), 0.1, 0, Color("4a3a26"))
		if i % 3 == 1:
			k.boxb(Vector3(s.x, 0, s.y - 0.08), Vector3(0.03, 0.3, 0.03), WOOD)
			k.boxb(Vector3(s.x, 0.19, s.y - 0.08), Vector3(0.16, 0.03, 0.03), WOOD)
		else:
			k.boxb(Vector3(s.x, 0, s.y - 0.08), Vector3(0.16, 0.2, 0.05), STONE2)
			k.push_at(Vector3(s.x, 0.2, s.y - 0.08))
			k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
			k.cyl(Vector3(0, -0.025, 0), 0.08, 0.08, 0.05, 6, STONE2, true, STONE2, true)
			k.pop()
			k.pop()
	# yew in the corner
	k.cyl(Vector3(0.38, 0, 0.36), 0.04, 0.03, 0.2, 5, TIMBER, false)
	k.blob(Vector3(0.38, 0.4, 0.36), Vector3(0.2, 0.3, 0.2), Color(0.55, 0.55, 0.55, 0.5), 0.12, 1, Color(0.35, 0.35, 0.35, 0.5))
	out.height = 0.8

static func _farm(k: MK, out: Dictionary) -> void:
	# tilled soil with furrows and a split-rail fence
	k.boxb(Vector3(1.5, -0.2, 1.5), Vector3(2.9, 0.22, 2.9), Color("5e4630"))
	for i in 8:
		var z := 0.25 + i * 0.36
		k.boxb(Vector3(1.5, 0.02, z + 0.1), Vector3(2.6, 0.035, 0.14), Color("6e543a"))
	var post := WOOD
	for i in 7:
		var t := 0.05 + 2.9 * i / 6.0
		for p in [Vector3(t, 0, 0.05), Vector3(t, 0, 2.95), Vector3(0.05, 0, t), Vector3(2.95, 0, t)]:
			if absf(p.x - 1.5) < 0.3 and p.z > 2.9:
				continue
			k.boxb(p, Vector3(0.05, 0.22, 0.05), post)
	for rail in [0.1, 0.18]:
		k.beam(Vector3(0.05, rail, 0.05), Vector3(2.95, rail, 0.05), 0.025, WOOD2)
		k.beam(Vector3(0.05, rail, 0.05), Vector3(0.05, rail, 2.95), 0.025, WOOD2)
		k.beam(Vector3(2.95, rail, 0.05), Vector3(2.95, rail, 2.95), 0.025, WOOD2)
		k.beam(Vector3(0.05, rail, 2.95), Vector3(1.2, rail, 2.95), 0.025, WOOD2)
		k.beam(Vector3(1.8, rail, 2.95), Vector3(2.95, rail, 2.95), 0.025, WOOD2)
	out.height = 0.3

## wheat crop: crop 1 growing (g = 0..1), 2 ripe
static func crop_mesh(crop: int, g: float) -> MK:
	var k := MK.new(77)
	var r := k.rng
	if crop <= 0:
		return k
	var ht := lerpf(0.06, 0.26, g) if crop == 1 else 0.3
	var col := Color("6f8a3a").lerp(Color("8c9a48"), g) if crop == 1 else Color("d2ae4a")
	var col2 := col.darkened(0.25)
	for i in 8:
		var z := 0.35 + i * 0.36
		for j in 13:
			var x := 0.3 + j * 0.2 + r.randf_range(-0.03, 0.03)
			var hh := ht * r.randf_range(0.85, 1.1)
			var p := Vector3(x, 0.04, z)
			for s in 3:
				var a := r.randf() * TAU
				var lean := Vector3(cos(a), 0, sin(a)) * 0.03
				var sd := Vector3(-sin(a), 0, cos(a)) * 0.022
				var top := p + lean + Vector3(0, hh, 0)
				var nrm := Vector3.UP
				var ca := Color(col2.r, col2.g, col2.b, 1.0)
				var cb := Color(col.r, col.g, col.b, 1.0)
				k.tri_n(p - sd, p + sd, top, nrm, nrm, nrm, ca, ca, cb)
				k.tri_n(p + sd, p - sd, top, nrm, nrm, nrm, ca, ca, cb)
			if crop == 2:
				k.blob(p + Vector3(0, hh, 0), Vector3(0.025, 0.05, 0.025), Color("e2c060"), 0.1, 0)
	return k

static func _dock(k: MK, out: Dictionary) -> void:
	# local frame: water toward +z; footprint 2x2 centred on (1, 1)
	var dy := 0.1
	k.boxb(Vector3(1.0, -0.4, 0.8), Vector3(1.8, 0.4 + dy - 0.04, 1.2), Color("6a5a44"))
	for i in 10:
		var z := 0.3 + (i + 0.5) * 0.17
		k.boxb(Vector3(1.0, dy - 0.04, z), Vector3(1.7, 0.04, 0.155), WOOD2 if i % 2 == 0 else WOOD)
	# pier reaching into the water
	var pz1 := 4.0
	var n := int((pz1 - 2.0) / 0.17)
	for i in n:
		var z := 2.0 + (i + 0.5) * 0.17
		k.boxb(Vector3(1.0, dy - 0.04, z), Vector3(0.72, 0.04, 0.155), WOOD2 if i % 2 == 0 else WOOD)
	for z in [1.0, 2.0, 2.7, 3.4, 3.95]:
		for sgn in [-1.0, 1.0]:
			var hw := 0.85 if z < 1.9 else 0.33
			k.boxb(Vector3(1.0 + sgn * hw, -0.55, z), Vector3(0.08, 0.55 + dy + (0.18 if z > 2.5 else 0.0), 0.08), WOODD)
	k.beam(Vector3(0.65, dy - 0.06, 2.0), Vector3(0.65, dy - 0.06, pz1), 0.05, WOODD)
	k.beam(Vector3(1.35, dy - 0.06, 2.0), Vector3(1.35, dy - 0.06, pz1), 0.05, WOODD)
	# bollards, rope, cargo
	for p in [Vector3(1.3, dy, 3.4), Vector3(1.3, dy, 2.7), Vector3(0.7, dy, 3.9)]:
		k.cyl(p, 0.04, 0.04, 0.12, 6, WOODD, true, WOOD)
	k.ring(Vector3(0.78, dy + 0.01, 3.2), 0.03, 0.08, 8, Color("a8946a"))
	crate(k, Vector3(0.4, dy, 0.6))
	crate(k, Vector3(0.58, dy, 0.62), 0.9)
	crate(k, Vector3(0.48, dy + 0.14, 0.6), 0.85)
	barrel(k, Vector3(1.55, dy, 0.6))
	barrel(k, Vector3(1.7, dy, 0.8), 0.9)
	sack(k, Vector3(1.3, dy, 0.55))
	# lantern post at the end of the pier
	k.boxb(Vector3(0.7, dy, 3.6), Vector3(0.04, 0.5, 0.04), WOODD)
	k.beam(Vector3(0.7, dy + 0.48, 3.6), Vector3(0.82, dy + 0.48, 3.6), 0.03, WOODD)
	k.surface("win")
	k.box(Vector3(0.82, dy + 0.4, 3.6), Vector3(0.06, 0.08, 0.06), Color("4a3a20"))
	k.surface("main")
	out.ship = Vector3(1.55, 0, 4.8)
	out.height = 0.6

# ---------------------------------------------------------------- castle
static func _round_tower(k: MK, c: Vector3, r: float, h: float, roof: bool, flg: bool) -> void:
	stone_cyl(k, c + Vector3(0, -0.4, 0), r, h + 0.4, 10, 0.16)
	# corbelled top
	k.cyl(c + Vector3(0, h - 0.06, 0), r, r + 0.05, 0.08, 10, STONE3, true)
	k.cyl(c + Vector3(0, h + 0.02, 0), r + 0.05, r + 0.05, 0.08, 10, STONE2, true)
	# arrow slits facing out
	for i in 3:
		var a := TAU * (i + 0.3) / 3.0
		k.push(Transform3D(Basis(Vector3.UP, PI * 0.5 - a), c + Vector3(cos(a) * r, 0, sin(a) * r)))
		slit(k, Vector3(0, h * 0.55, 0.0), 0.04, 0.16)
		k.pop()
	if roof:
		k.jit = 0.05
		k.cone(c + Vector3(0, h + 0.08, 0), r + 0.12, r * 2.3, 10, SLATE)
		k.cyl(c + Vector3(0, h + 0.08, 0), r + 0.12, r + 0.12, 0.04, 10, Color("3c434e"), false)
		k.jit = 0.04
		if flg:
			flag(k, c + Vector3(0, h + 0.08 + r * 2.2, 0), 0.38, 0.3, 0.16, CRIMSON, GOLD, true)
	else:
		merlon_ring(k, c + Vector3(0, h + 0.1, 0), r + 0.02, 8)

static func _castle(k: MK, out: Dictionary) -> void:
	# courtyard
	k.boxb(Vector3(2.0, -0.35, 2.0), Vector3(3.6, 0.38, 3.6), Color("857a66"))
	k.jit = 0.1
	for i in 40:
		var p := Vector3(k.rng.randf_range(0.7, 3.3), 0.03, k.rng.randf_range(2.2, 3.3))
		k.boxb(p, Vector3(0.12, 0.01, 0.1), Color("968b76"))
	k.jit = 0.04
	var wh := 1.25
	var wt := 0.26
	var lo := 0.35
	var hi := 3.65
	# curtain walls (front split for the gatehouse)
	stone_block(k, Vector3(2.0, -0.3, lo), Vector3(hi - lo, wh + 0.3, wt), 0.16)
	stone_block(k, Vector3(lo, -0.3, 2.0), Vector3(wt, wh + 0.3, hi - lo), 0.16)
	stone_block(k, Vector3(hi, -0.3, 2.0), Vector3(wt, wh + 0.3, hi - lo), 0.16)
	stone_block(k, Vector3((lo + 1.35) * 0.5, -0.3, hi), Vector3(1.35 - lo, wh + 0.3, wt), 0.16)
	stone_block(k, Vector3((2.65 + hi) * 0.5, -0.3, hi), Vector3(hi - 2.65, wh + 0.3, wt), 0.16)
	# wall-walk and merlons on outer edges
	merlons(k, Vector3(lo, wh, lo - wt * 0.35), Vector3(hi, wh, lo - wt * 0.35), 0.08)
	merlons(k, Vector3(lo - wt * 0.35, wh, lo), Vector3(lo - wt * 0.35, wh, hi), 0.08)
	merlons(k, Vector3(hi + wt * 0.35, wh, lo), Vector3(hi + wt * 0.35, wh, hi), 0.08)
	merlons(k, Vector3(lo, wh, hi + wt * 0.35), Vector3(1.35, wh, hi + wt * 0.35), 0.08)
	merlons(k, Vector3(2.65, wh, hi + wt * 0.35), Vector3(hi, wh, hi + wt * 0.35), 0.08)
	# arrow slits on the front walls
	for x in [0.95, 3.05]:
		slit(k, Vector3(x, 0.7, hi + wt * 0.5), 0.04, 0.16)
	# corner towers
	for p in [Vector3(lo, 0, lo), Vector3(hi, 0, lo), Vector3(lo, 0, hi), Vector3(hi, 0, hi)]:
		_round_tower(k, p, 0.42, 1.85, true, p.z < 1.0)
	# gatehouse
	for sx in [1.55, 2.45]:
		stone_block(k, Vector3(sx, -0.3, hi + 0.05), Vector3(0.42, 1.95, 0.6), 0.16)
		merlons(k, Vector3(sx - 0.2, 1.65, hi + 0.35), Vector3(sx + 0.2, 1.65, hi + 0.35), 0.07)
		merlons(k, Vector3(sx - 0.2, 1.65, hi - 0.25), Vector3(sx + 0.2, 1.65, hi - 0.25), 0.07)
		k.push_at(Vector3(sx, 0, hi + 0.35))
		slit(k, Vector3(0, 1.25, 0.0), 0.04, 0.15)
		banner(k, Vector3(0, 1.1, 0.0), 0.22, 0.6, CRIMSON, GOLD)
		k.pop()
	stone_block(k, Vector3(2.0, 0.82, hi + 0.02), Vector3(0.5, 0.68, 0.5), 0.17)
	merlons(k, Vector3(1.78, 1.5, hi + 0.26), Vector3(2.22, 1.5, hi + 0.26), 0.07, 0.11, 0.1)
	# gate arch: dark passage + portcullis
	k.boxb(Vector3(2.0, 0.0, hi + 0.12), Vector3(0.48, 0.82, 0.3), Color("1e1a16"))
	k.push_at(Vector3(2.0, 0.82, hi + 0.27))
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	k.cyl(Vector3(0, -0.02, 0), 0.24, 0.24, 0.04, 8, Color("1e1a16"), true, Color("1e1a16"), true)
	k.pop()
	k.pop()
	for i in 5:
		k.boxb(Vector3(1.82 + i * 0.09, 0.35, hi + 0.28), Vector3(0.018, 0.68, 0.018), IRON)
	for i in 3:
		k.boxb(Vector3(2.0, 0.45 + i * 0.17, hi + 0.28), Vector3(0.44, 0.018, 0.018), IRON)
	k.boxb(Vector3(2.0, 1.02, hi + 0.28), Vector3(0.64, 0.06, 0.04), STONE2)
	# torches by the gate (glow)
	k.surface("win")
	k.box(Vector3(1.7, 0.72, hi + 0.37), Vector3(0.05, 0.07, 0.05), Color("4a3a20"))
	k.box(Vector3(2.3, 0.72, hi + 0.37), Vector3(0.05, 0.07, 0.05), Color("4a3a20"))
	k.surface("main")
	# keep
	var kc := Vector3(2.0, 0, 1.45)
	var kw := 1.6
	var kd := 1.4
	var kh := 3.0
	stone_block(k, kc + Vector3(0, -0.3, 0), Vector3(kw, kh + 0.3, kd), 0.17)
	# string course & corbels
	k.boxb(kc + Vector3(0, kh - 0.08, 0), Vector3(kw + 0.08, 0.1, kd + 0.08), STONE3)
	merlons(k, kc + Vector3(-kw * 0.5, kh + 0.02, kd * 0.5 + 0.02), kc + Vector3(kw * 0.5, kh + 0.02, kd * 0.5 + 0.02), 0.1, 0.16, 0.15)
	merlons(k, kc + Vector3(-kw * 0.5, kh + 0.02, -kd * 0.5 - 0.02), kc + Vector3(kw * 0.5, kh + 0.02, -kd * 0.5 - 0.02), 0.1, 0.16, 0.15)
	merlons(k, kc + Vector3(-kw * 0.5 - 0.02, kh + 0.02, -kd * 0.5), kc + Vector3(-kw * 0.5 - 0.02, kh + 0.02, kd * 0.5), 0.1, 0.16, 0.15)
	merlons(k, kc + Vector3(kw * 0.5 + 0.02, kh + 0.02, -kd * 0.5), kc + Vector3(kw * 0.5 + 0.02, kh + 0.02, kd * 0.5), 0.1, 0.16, 0.15)
	# low slate roof inside the battlements
	k.hip(kc + Vector3(0, kh + 0.02, 0), kw - 0.18, kd - 0.18, 0.55, 0.5, SLATE)
	# corner turrets
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var tc := kc + Vector3(sx * kw * 0.5, 0, sz * kd * 0.5)
			stone_cyl(k, tc + Vector3(0, kh - 0.6, 0), 0.19, 1.05, 8, 0.15)
			k.cone(tc + Vector3(0, kh + 0.45, 0), 0.26, 0.6, 8, SLATE)
	# keep front: windows, door, banners
	k.push_at(kc + Vector3(0, 0, kd * 0.5))
	door(k, Vector3(0, 0.0, 0.0), 0.3, 0.5, true, Color("3e2818"))
	k.boxb(Vector3(0, 0, 0.14), Vector3(0.5, 0.1, 0.28), STONE2)
	for x in [-0.45, 0.45]:
		window(k, Vector3(x, 1.25, 0), 0.12, 0.26, false, STONE3)
		window(k, Vector3(x, 2.15, 0), 0.12, 0.26, false, STONE3)
	window(k, Vector3(0, 2.3, 0), 0.16, 0.3, false, STONE3)
	banner(k, Vector3(0, 1.85, 0.0), 0.34, 0.95, CRIMSON, GOLD)
	k.pop()
	for sgn in [-1.0, 1.0]:
		k.push_at(kc + Vector3(sgn * kw * 0.5, 0, 0), sgn * PI * 0.5)
		window(k, Vector3(0.0, 1.7, 0), 0.12, 0.26, false, STONE3)
		slit(k, Vector3(0.0, 0.9, 0), 0.04, 0.18)
		k.pop()
	# great standard on the keep
	k.beam(kc + Vector3(0, kh + 0.5, 0), kc + Vector3(0, kh + 1.55, 0), 0.04, WOODD)
	flag(k, kc + Vector3(0, kh + 0.95, 0), 0.62, 0.62, 0.36, CRIMSON, GOLD, false)
	# a little stable along the west wall
	k.boxb(Vector3(0.75, 0, 2.6), Vector3(0.45, 0.55, 0.9), WOOD)
	k.push(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.75, 0.55, 2.6)))
	k.gable(Vector3.ZERO, 0.98, 0.56, 0.22, SHINGLE, SHINGLE, 0.04, false)
	k.pop()
	barrel(k, Vector3(3.1, 0.0, 2.9))
	barrel(k, Vector3(3.25, 0.0, 3.05), 0.9)
	crate(k, Vector3(3.15, 0, 2.6))
	out.height = kh + 1.6
	out.chimneys = []

# ---------------------------------------------------------------- ship
static func ship() -> MK:
	var k := MK.new(99)
	k.jit = 0.05
	var hull := Color("5e4430")
	var strake := Color("7a5a3c")
	# cross sections along z: [z, half width, keel depth, sheer height]
	var secs := [[-1.2, 0.06, -0.05, 0.66], [-0.95, 0.36, -0.2, 0.58], [-0.45, 0.5, -0.28, 0.45],
		[0.25, 0.5, -0.28, 0.43], [0.8, 0.38, -0.22, 0.5], [1.2, 0.05, -0.06, 0.66]]
	for i in secs.size() - 1:
		var a: Array = secs[i]
		var b: Array = secs[i + 1]
		for sgn in [-1.0, 1.0]:
			# 3 strakes from keel to sheer
			for s in 3:
				var t0 := s / 3.0
				var t1 := (s + 1) / 3.0
				var pa0 := Vector3(sgn * a[1] * sqrt(t0), lerpf(a[2], a[3], t0), a[0])
				var pa1 := Vector3(sgn * a[1] * sqrt(t1), lerpf(a[2], a[3], t1), a[0])
				var pb0 := Vector3(sgn * b[1] * sqrt(t0), lerpf(b[2], b[3], t0), b[0])
				var pb1 := Vector3(sgn * b[1] * sqrt(t1), lerpf(b[2], b[3], t1), b[0])
				var col := hull if s % 2 == 0 else strake
				if sgn > 0:
					k.quad(pb0, pa0, pa1, pb1, col)
				else:
					k.quad(pa0, pb0, pb1, pa1, col)
		# deck
		var da := Vector3(a[1] * 0.92, a[3] - 0.12, a[0])
		var db := Vector3(b[1] * 0.92, b[3] - 0.12, b[0])
		k.quad(Vector3(-db.x, db.y, db.z), Vector3(db.x, db.y, db.z), Vector3(da.x, da.y, da.z), Vector3(-da.x, da.y, da.z), Color("8a6a46"))
		# gunwale cap
		for sgn in [-1.0, 1.0]:
			k.beam(Vector3(sgn * a[1], a[3], a[0]), Vector3(sgn * b[1], b[3], b[0]), 0.035, Color("3a2a1c"))
	# castles
	k.boxb(Vector3(0, 0.45, -0.72), Vector3(0.62, 0.2, 0.42), strake)
	k.boxb(Vector3(0, 0.65, -0.72), Vector3(0.66, 0.04, 0.46), Color("8a6a46"))
	for sx in [-0.31, 0.31]:
		k.boxb(Vector3(sx, 0.69, -0.72), Vector3(0.03, 0.1, 0.46), Color("3a2a1c"))
	k.boxb(Vector3(0, 0.4, 0.8), Vector3(0.4, 0.18, 0.26), strake)
	# mast, yard, rigging
	k.cyl(Vector3(0, 0.2, 0.05), 0.035, 0.025, 2.1, 6, Color("5e4630"), true)
	k.beam(Vector3(-0.62, 1.95, 0.05), Vector3(0.62, 1.95, 0.05), 0.035, Color("5e4630"))
	k.cyl(Vector3(0, 2.15, 0.05), 0.06, 0.07, 0.1, 6, Color("4e3826"), true)
	k.beam(Vector3(0, 2.2, 0.05), Vector3(0, 0.6, 1.05), 0.01, Color("3a3024"))
	k.beam(Vector3(0, 2.2, 0.05), Vector3(0, 0.75, -1.0), 0.01, Color("3a3024"))
	k.beam(Vector3(0, 0.5, 1.0), Vector3(0, 0.75, 1.45), 0.04, Color("5e4630"))
	# rudder
	k.boxb(Vector3(0, -0.15, -1.08), Vector3(0.04, 0.6, 0.12), hull)
	# square sail with vertical stripes
	k.surface("cloth")
	var seg := 6
	var vs := 4
	for i in seg:
		var x0 := -0.56 + 1.12 * i / seg
		var x1 := -0.56 + 1.12 * (i + 1) / seg
		var c := Color("8e2a1e") if i % 2 == 0 else Color("e0d6bc")
		for j in vs:
			var y0 := 1.92 - 1.0 * j / vs
			var y1 := 1.92 - 1.0 * (j + 1) / vs
			var b0 := sin(PI * (j + 0.0) / vs) * 0.12
			var b1 := sin(PI * (j + 1.0) / vs) * 0.12
			var u0 := float(j) / vs * 0.35
			var u1 := float(j + 1) / vs * 0.35
			k.quad_uv(Vector3(x0, y1, 0.08 + b1), Vector3(x1, y1, 0.08 + b1), Vector3(x1, y0, 0.08 + b0), Vector3(x0, y0, 0.08 + b0), c,
				Vector2(u1, 1), Vector2(u1, 1), Vector2(u0, 1), Vector2(u0, 1))
	k.surface("main")
	flag(k, Vector3(0, 2.2, 0.05), 0.2, 0.35, 0.1, Color("c9a040"), Color("8e2a1e"), true)
	# lantern at the stern
	k.surface("win")
	k.box(Vector3(0, 0.85, -0.92), Vector3(0.06, 0.08, 0.06), Color("4a3a20"))
	k.surface("main")
	return k


# ---------------------------------------------------------------- food buildings
const BRICK := Color("9a5236")
const BRICK2 := Color("ab6040")

static func _gristmill(k: MK, out: Dictionary) -> void:
	# stone tower mill with a conical shingle cap and four sails (sails animated separately)
	var c := Vector3(1.0, 0, 0.95)
	var r := 0.6
	stone_cyl(k, c + Vector3(0, -0.4, 0), r + 0.04, 0.5, 12, 0.14, false)
	stone_cyl(k, c + Vector3(0, 0.1, 0), r, 0.62, 12, 0.13, false)
	stone_cyl(k, c + Vector3(0, 0.72, 0), r - 0.05, 0.5, 12, 0.13, true)
	k.cyl(c + Vector3(0, 1.2, 0), r + 0.04, r + 0.04, 0.05, 12, WOODD, true)
	k.jit = 0.05
	k.cone(c + Vector3(0, 1.25, 0), r + 0.1, 0.62, 12, SHINGLE)
	k.cone(c + Vector3(0, 1.28, 0), r - 0.1, 0.55, 12, SHINGLE2, 0.5)
	k.jit = 0.04
	k.box(c + Vector3(0, 1.9, 0), Vector3(0.05, 0.08, 0.05), GOLD)
	# door and windows on the front
	k.push_at(c + Vector3(0, 0, r - 0.02))
	door(k, Vector3(0, 0.1, 0.0), 0.22, 0.4, true)
	window(k, Vector3(0.0, 0.85, 0), 0.12, 0.14, false, STONE3)
	k.pop()
	k.push_at(c + Vector3(r - 0.02, 0, 0), PI * 0.5)
	window(k, Vector3(0.0, 0.55, 0), 0.11, 0.13, false, STONE3)
	k.pop()
	# windshaft boss
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), c + Vector3(0, 1.32, r - 0.02)))
	k.cyl(Vector3.ZERO, 0.07, 0.06, 0.2, 8, WOODD, true)
	k.pop()
	# millstones and flour sacks outside
	k.cyl(Vector3(1.75, 0, 1.75), 0.16, 0.16, 0.06, 10, STONE2, true, STONE)
	k.cyl(Vector3(1.75, 0.06, 1.75), 0.15, 0.15, 0.05, 10, STONE, true, STONE3)
	sack(k, Vector3(0.32, 0, 1.68))
	sack(k, Vector3(0.48, 0, 1.78))
	sack(k, Vector3(0.36, 0, 1.86))
	crate(k, Vector3(1.55, 0, 1.45))
	out.sails = c + Vector3(0, 1.32, r + 0.12)
	out.height = 1.95

## four lattice sails around the hub, in the local XY plane (spun about Z)
static func sails_mesh() -> MK:
	var k := MK.new(9)
	var ln := 0.95
	for i in 4:
		var a := i * PI * 0.5
		k.push(Transform3D(Basis(Vector3.FORWARD, a), Vector3.ZERO))
		k.box(Vector3(0, ln * 0.5, 0), Vector3(0.04, ln, 0.03), WOODD)
		k.surface("cloth")
		k.quad(Vector3(0.03, 0.16, 0.0), Vector3(0.2, 0.16, 0.0), Vector3(0.2, ln, 0.0), Vector3(0.03, ln, 0.0), LINEN)
		k.quad(Vector3(0.2, 0.16, -0.004), Vector3(0.03, 0.16, -0.004), Vector3(0.03, ln, -0.004), Vector3(0.2, ln, -0.004), LINEN.darkened(0.08))
		k.surface("main")
		for j in 5:
			var y := 0.18 + j * (ln - 0.2) / 4.0
			k.box(Vector3(0.115, y, 0.012), Vector3(0.18, 0.015, 0.012), WOOD)
		k.box(Vector3(0.2, (ln + 0.16) * 0.5, 0.012), Vector3(0.015, ln - 0.16, 0.012), WOOD)
		k.pop()
	k.cyl(Vector3(0, 0, -0.02), 0.06, 0.06, 0.06, 8, IRON)
	return k

static func _bakery(k: MK, out: Dictionary) -> void:
	var x0 := 0.18
	var x1 := 1.3
	var z0 := 0.35
	var z1 := 1.5
	var yb := 0.1
	var yt := 0.78
	_plinth(k, x0, z0, x1, z1, yb)
	k.boxb(Vector3((x0 + x1) * 0.5, yb, (z0 + z1) * 0.5), Vector3(x1 - x0, yt - yb, z1 - z0), PLASTER)
	k.push_at(Vector3((x0 + x1) * 0.5, 0, z1))
	timbers(k, (x1 - x0) * 0.5, yb, yt, true, 3)
	window(k, Vector3(-0.3, 0.48, 0), 0.15, 0.15, true, TIMBER, Color("6a4a2a"))
	door(k, Vector3(0.2, yb, 0.0), 0.2, 0.42)
	k.pop()
	k.push_at(Vector3(x0, 0, (z0 + z1) * 0.5), -PI * 0.5)
	timbers(k, (z1 - z0) * 0.5, yb, yt, true, 3)
	window(k, Vector3(0.0, 0.48, 0), 0.14, 0.14, false)
	k.pop()
	k.push_at(Vector3((x0 + x1) * 0.5, 0, z0), PI)
	timbers(k, (x1 - x0) * 0.5, yb, yt, false, 3)
	k.pop()
	var rh := 0.5
	gable_wall(k, x1, z0, z1, yt, rh * 0.8, PLASTER, 1.0)
	gable_wall(k, x0, z0, z1, yt, rh * 0.8, PLASTER, -1.0)
	k.jit = 0.06
	k.gable(Vector3((x0 + x1) * 0.5, yt - 0.03, (z0 + z1) * 0.5), x1 - x0 + 0.24, z1 - z0 + 0.34, rh, SHINGLE, SHINGLE, 0.06, false)
	k.beam(Vector3(x0 - 0.12, yt - 0.03 + rh + 0.005, (z0 + z1) * 0.5), Vector3(x1 + 0.12, yt - 0.03 + rh + 0.005, (z0 + z1) * 0.5), 0.06, WOODD)
	k.jit = 0.04
	# domed brick oven on the side, mouth to the front
	var oc := Vector3(1.62, 0, 1.08)
	k.boxb(oc + Vector3(0, -0.2, 0), Vector3(0.66, 0.38, 0.78), STONE3)
	k.jit = 0.03
	k.blob(oc + Vector3(0, 0.18, 0), Vector3(0.3, 0.3, 0.36), BRICK, 0.06, 1, BRICK2)
	k.jit = 0.04
	k.push_at(oc + Vector3(0, 0.18, 0.34))
	k.box(Vector3(0, 0.08, 0.0), Vector3(0.22, 0.16, 0.04), STONE2)
	k.surface("win")
	k.box(Vector3(0, 0.07, 0.024), Vector3(0.15, 0.11, 0.02), Color("e8902a"))
	k.surface("main")
	k.pop()
	out.chimneys.append(chimney(k, oc + Vector3(0.05, 0, -0.22), 0.3, 0.86))
	# trestle with loaves and a flour barrel
	k.boxb(Vector3(0.55, 0, 1.78), Vector3(0.5, 0.18, 0.16), WOODD)
	for i in 4:
		k.blob(Vector3(0.38 + i * 0.11, 0.2, 1.78), Vector3(0.05, 0.035, 0.04), Color("c0843e"), 0.08, 0, Color("8a5a28"))
	barrel(k, Vector3(1.2, 0, 1.78), 0.9)
	sack(k, Vector3(1.38, 0, 1.86))
	logpile(k, Vector3(1.75, 0, 0.3), true, 2)
	out.height = yt + rh

static func _smokehouse(k: MK, out: Dictionary) -> void:
	var x0 := 0.25
	var x1 := 1.25
	var z0 := 0.35
	var z1 := 1.35
	var yb := 0.08
	var yt := 0.82
	_plinth(k, x0, z0, x1, z1, yb)
	var dark := Color("5a4230")
	k.boxb(Vector3((x0 + x1) * 0.5, yb, (z0 + z1) * 0.5), Vector3(x1 - x0, yt - yb, z1 - z0), dark)
	var n := 9
	for i in n:
		var x := x0 + (x1 - x0) * (i + 0.5) / n
		k.boxb(Vector3(x, yb, z1 + 0.008), Vector3((x1 - x0) / n - 0.012, yt - yb, 0.016), dark.lightened(0.06) if i % 2 == 0 else dark)
	for p in [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x0, 0, z1), Vector3(x1, 0, z1)]:
		k.boxb(p + Vector3(0, yb, 0), Vector3(0.07, yt - yb, 0.07), WOODD)
	k.push_at(Vector3((x0 + x1) * 0.5, 0, z1 + 0.016))
	door(k, Vector3(0, yb, 0.0), 0.24, 0.48)
	k.pop()
	# blackened roof with a louvred smoke vent
	var rh := 0.5
	gable_wall(k, x1, z0, z1, yt, rh * 0.8, dark, 1.0, false)
	gable_wall(k, x0, z0, z1, yt, rh * 0.8, dark, -1.0, false)
	k.jit = 0.06
	k.gable(Vector3((x0 + x1) * 0.5, yt - 0.03, (z0 + z1) * 0.5), x1 - x0 + 0.24, z1 - z0 + 0.32, rh, SHINGLE2, SHINGLE2, 0.06, false)
	k.jit = 0.04
	var vt := Vector3((x0 + x1) * 0.5, yt + rh - 0.06, (z0 + z1) * 0.5)
	k.boxb(vt, Vector3(0.3, 0.14, 0.24), WOODD)
	k.gable(vt + Vector3(0, 0.14, 0), 0.4, 0.34, 0.1, SHINGLE, SHINGLE, 0.04, false)
	out.chimneys.append(vt + Vector3(0, 0.22, 0))
	# drying rack hung with venison strips
	var rx0 := 1.45
	var rx1 := 1.88
	for x in [rx0, rx1]:
		k.beam(Vector3(x, 0, 1.0), Vector3(x, 0.62, 1.0), 0.035, WOODD)
		k.beam(Vector3(x, 0, 1.6), Vector3(x, 0.62, 1.6), 0.035, WOODD)
	k.beam(Vector3(rx0, 0.6, 1.0), Vector3(rx1, 0.6, 1.0), 0.03, WOOD)
	k.beam(Vector3(rx0, 0.6, 1.6), Vector3(rx1, 0.6, 1.6), 0.03, WOOD)
	for i in 5:
		var z := 1.06 + i * 0.12
		k.beam(Vector3(rx0, 0.6, z), Vector3(rx1, 0.6, z), 0.015, WOODD)
		for j in 3:
			var x := rx0 + 0.09 + j * 0.13
			k.box(Vector3(x, 0.5 - (i + j) % 2 * 0.03, z), Vector3(0.035, 0.18, 0.012), Color("8a3a2a") if (i + j) % 2 == 0 else Color("6e2e22"))
	# stretched hide on a frame
	k.push(Transform3D(Basis(Vector3.RIGHT, -0.3), Vector3(0.75, 0.0, 1.82)))
	k.box(Vector3(0, 0.25, 0), Vector3(0.48, 0.42, 0.015), Color("a07a52"))
	k.box(Vector3(0, 0.25, 0.012), Vector3(0.56, 0.03, 0.03), WOODD)
	k.box(Vector3(0, 0.0, 0.012), Vector3(0.56, 0.03, 0.03), WOODD)
	k.pop()
	logpile(k, Vector3(0.2, 0, 1.72), true, 2)
	out.height = yt + rh + 0.2
