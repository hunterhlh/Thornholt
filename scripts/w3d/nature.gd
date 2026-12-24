extends RefCounted
## Procedural meshes for trees, rocks, bushes and ground cover. Foliage colours
## are flags (vertex alpha) recoloured by nature.gdshader per season.

const MK = preload("res://scripts/w3d/mk.gd")

const BARK := Color("4a3a2a")
const BARK2 := Color("5e4a36")
const BIRCH := Color("d8d2c4")
const CUT := Color("c9a46e")

static func _leaf(shade: float) -> Color:
	return Color(shade, shade, shade, 0.75)

static func _needle(shade: float) -> Color:
	return Color(shade, shade, shade, 0.5)

static func _shrub(shade: float) -> Color:
	return Color(shade, shade, shade, 0.9)

## broadleaf tree: ~1.0 tall canopy unit (scaled by instance). kind: 0 oak, 1 round, 2 tall, 3 birch
static func broadleaf(seed_: int, kind: int) -> MK:
	var k := MK.new(seed_)
	var r := k.rng
	var bark := BIRCH if kind == 3 else BARK
	var twig := Color("5a524a") if kind == 3 else BARK
	var trunk_h := 0.62 if kind != 2 else 0.75
	k.jit = 0.05
	k.cyl(Vector3.ZERO, 0.085 if kind != 3 else 0.06, 0.055 if kind != 3 else 0.04, trunk_h, 6, bark, true)
	# root flare
	for i in 4:
		var a := TAU * i / 4.0 + r.randf() * 0.6
		k.beam(Vector3(cos(a) * 0.03, 0.06, sin(a) * 0.03), Vector3(cos(a) * 0.16, 0.0, sin(a) * 0.16), 0.045, bark.darkened(0.1))
	if kind == 3:
		for i in 6:
			var y := 0.1 + i * 0.09
			k.boxb(Vector3(0, y, 0), Vector3(0.125, 0.018, 0.125), Color("2c2622"))
	# branches (visible when bare)
	var tips: Array = []
	var nb := 5 if kind != 3 else 4
	for i in nb:
		var a := TAU * float(i) / nb + r.randf_range(-0.4, 0.4)
		var y0 := trunk_h * r.randf_range(0.55, 0.95)
		var ln := r.randf_range(0.28, 0.42) * (0.75 if kind == 2 else 1.0)
		var tip := Vector3(cos(a) * ln, y0 + r.randf_range(0.25, 0.42), sin(a) * ln)
		k.beam(Vector3(0, y0, 0), tip, 0.04, twig)
		var tw := tip + Vector3(cos(a + 0.7) * 0.12, 0.15, sin(a + 0.7) * 0.12)
		k.beam(tip, tw, 0.022, twig)
		var tw2 := tip + Vector3(cos(a - 0.6) * 0.1, 0.1, sin(a - 0.6) * 0.1)
		k.beam(tip, tw2, 0.02, twig)
		tips.append(tip)
	k.beam(Vector3(0, trunk_h - 0.02, 0), Vector3(r.randf_range(-0.05, 0.05), trunk_h + 0.42, r.randf_range(-0.05, 0.05)), 0.04, twig)
	# canopy clumps
	k.jit = 0.06
	var cy := trunk_h + 0.32
	var R := 0.42
	var ry := 0.34
	if kind == 1:
		R = 0.47
		ry = 0.4
	elif kind == 2:
		R = 0.32
		ry = 0.55
		cy += 0.12
	elif kind == 3:
		R = 0.3
		ry = 0.42
		cy += 0.05
	k.blob(Vector3(0, cy, 0), Vector3(R, ry, R), _leaf(0.95), 0.12, 1, _leaf(0.62))
	var nclump := 5 if kind != 3 else 4
	for i in nclump:
		var a := TAU * float(i) / nclump + r.randf_range(-0.3, 0.3)
		var d := R * r.randf_range(0.55, 0.8)
		var pc := Vector3(cos(a) * d, cy + r.randf_range(-0.12, 0.12) * (2.0 if kind == 2 else 1.0), sin(a) * d)
		var rr := R * r.randf_range(0.48, 0.66)
		k.blob(pc, Vector3(rr, rr * 0.85, rr), _leaf(r.randf_range(0.88, 1.0)), 0.1, 0, _leaf(0.6))
	k.blob(Vector3(r.randf_range(-0.05, 0.05), cy + ry * 0.7, 0), Vector3(R * 0.55, ry * 0.5, R * 0.55), _leaf(1.05), 0.1, 0, _leaf(0.8))
	return k

## conifer: stacked jagged cones
static func conifer(seed_: int, kind: int) -> MK:
	var k := MK.new(seed_)
	var r := k.rng
	k.jit = 0.04
	k.cyl(Vector3.ZERO, 0.07, 0.05, 0.4, 5, BARK2, false)
	var tiers := 4 if kind != 2 else 5
	var y := 0.22
	var rad := 0.5 if kind != 1 else 0.42
	var tier_h := 0.48 if kind != 2 else 0.42
	k.jit = 0.07
	for i in tiers:
		var f := float(i) / tiers
		var rr := rad * (1.0 - f * 0.72)
		var h := tier_h * (1.0 - f * 0.25)
		var seg := 8
		var ph := r.randf()
		# jagged skirt: alternate radius
		for s in seg:
			var a0 := TAU * (s + ph) / seg
			var a1 := TAU * (s + 1 + ph) / seg
			var am := (a0 + a1) * 0.5
			var r0 := rr * (1.0 if s % 2 == 0 else 0.86)
			var p0 := Vector3(cos(a0) * r0, y + (0.0 if s % 2 == 0 else 0.04), sin(a0) * r0)
			var r1 := rr * (1.0 if (s + 1) % 2 == 0 else 0.86)
			var p1 := Vector3(cos(a1) * r1, y + (0.0 if (s + 1) % 2 == 0 else 0.04), sin(a1) * r1)
			var top := Vector3(0, y + h, 0)
			var sh := 0.72 + 0.3 * (0.5 + 0.5 * sin(am * 1.0 + 0.6)) - 0.05 * f
			k.tri(p1, p0, top, _needle(sh))
			# underside so it isn't hollow from low angles
			var inner := Vector3(0, y + h * 0.22, 0)
			k.tri(p0, p1, inner, _needle(0.42))
		y += h * 0.58
	return k

static func stump(seed_: int) -> MK:
	var k := MK.new(seed_)
	k.jit = 0.05
	k.cyl(Vector3.ZERO, 0.1, 0.085, 0.14, 7, BARK, true, CUT)
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		k.beam(Vector3(cos(a) * 0.04, 0.06, sin(a) * 0.04), Vector3(cos(a) * 0.17, 0.0, sin(a) * 0.17), 0.04, BARK.darkened(0.1))
	k.disc(Vector3(0, 0.142, 0), 0.05, 7, CUT.darkened(0.15))
	return k

## rock cluster, ~0.5 wide at scale 1
static func rock(seed_: int, kind: int, moss: Color, rc: Array) -> MK:
	var k := MK.new(seed_)
	var r := k.rng
	k.jit = 0.1
	var n := 2 + kind
	for i in n:
		var a := r.randf() * TAU
		var d := 0.0 if i == 0 else r.randf_range(0.14, 0.24)
		var s := 0.24 if i == 0 else r.randf_range(0.1, 0.16)
		var p := Vector3(cos(a) * d, s * 0.35, sin(a) * d)
		var col: Color = rc[r.randi_range(1, 2)]
		k.blob(p, Vector3(s * 1.15, s * (0.85 if i == 0 else 0.7), s), col, 0.22, 0, col.darkened(0.3))
	# moss / lichen cap
	k.blob(Vector3(0.02, 0.24 * 0.35 + 0.15, 0.0), Vector3(0.15, 0.05, 0.13), moss, 0.25, 0, moss)
	return k

static func bush(seed_: int, berries: bool, kind: int) -> MK:
	var k := MK.new(seed_)
	var r := k.rng
	k.jit = 0.07
	# woody stems for winter
	for i in 5:
		var a := r.randf() * TAU
		k.beam(Vector3(0, 0, 0), Vector3(cos(a) * 0.2, 0.26, sin(a) * 0.2), 0.02, BARK)
	var n := 4 + kind
	for i in n:
		var a := TAU * i / n + r.randf_range(-0.3, 0.3)
		var d := r.randf_range(0.08, 0.17)
		var s := r.randf_range(0.13, 0.18)
		k.blob(Vector3(cos(a) * d, 0.13 + r.randf_range(-0.02, 0.05), sin(a) * d), Vector3(s, s * 0.85, s), _shrub(r.randf_range(0.85, 1.0)), 0.15, 0, _shrub(0.55))
	k.blob(Vector3(0, 0.24, 0), Vector3(0.14, 0.1, 0.14), _shrub(1.05), 0.15, 1, _shrub(0.8))
	if berries:
		for i in 10:
			var a := r.randf() * TAU
			var el := r.randf_range(0.1, 1.2)
			var p := Vector3(cos(a) * cos(el) * 0.24, 0.14 + sin(el) * 0.15, sin(a) * cos(el) * 0.22)
			var bc := Color("b02a2a") if i % 3 != 0 else Color("7a1830")
			k.blob(p, Vector3(0.028, 0.028, 0.028), bc, 0.0, 0)
	return k

## a grass tuft (crossed blades)
static func tuft(seed_: int) -> MK:
	var k := MK.new(seed_)
	var r := k.rng
	for i in 5:
		var a := r.randf() * TAU
		var h := r.randf_range(0.07, 0.13)
		var w := 0.018
		var base := Vector3(r.randf_range(-0.04, 0.04), 0, r.randf_range(-0.04, 0.04))
		var lean := Vector3(cos(a), 0, sin(a)) * r.randf_range(0.01, 0.04)
		var side := Vector3(-sin(a), 0, cos(a)) * w
		var top := base + lean + Vector3(0, h, 0)
		var sh := r.randf_range(0.75, 1.0)
		var cb := Color(sh * 0.7, sh * 0.7, sh * 0.7, 0.62)
		var ct := Color(sh, sh, sh, 0.62)
		var nrm := Vector3(0, 1, 0)
		k.tri_n(base - side, base + side, top, nrm, nrm, nrm, cb, cb, ct)
		k.tri_n(base + side, base - side, top, nrm, nrm, nrm, cb, cb, ct)
	return k

## a few wildflowers (fixed colours, hidden out of season by shader)
static func flowers(seed_: int, cols: Array) -> MK:
	var k := MK.new(seed_)
	var r := k.rng
	for i in 4:
		var p := Vector3(r.randf_range(-0.12, 0.12), 0, r.randf_range(-0.12, 0.12))
		var h := r.randf_range(0.06, 0.11)
		k.beam(p, p + Vector3(0, h, 0), 0.008, Color(0.3, 0.4, 0.2, 0.3))
		var c: Color = cols[r.randi_range(0, cols.size() - 1)]
		c.a = 0.3
		k.blob(p + Vector3(0, h, 0), Vector3(0.022, 0.014, 0.022), c, 0.0, 0)
	return k

## heather / small shrub clump for moors
static func heather(seed_: int) -> MK:
	var k := MK.new(seed_)
	var r := k.rng
	for i in 3:
		var p := Vector3(r.randf_range(-0.08, 0.08), 0.03, r.randf_range(-0.08, 0.08))
		var s := r.randf_range(0.05, 0.08)
		k.blob(p, Vector3(s, s * 0.7, s), Color(0.47, 0.36, 0.48, 1.0), 0.2, 0)
	return k

## pebbles strewn on highland
static func pebbles(seed_: int, rc: Array) -> MK:
	var k := MK.new(seed_)
	var r := k.rng
	k.jit = 0.1
	for i in 3:
		var p := Vector3(r.randf_range(-0.15, 0.15), 0.0, r.randf_range(-0.15, 0.15))
		var s := r.randf_range(0.035, 0.07)
		var c: Color = rc[r.randi_range(1, 3)]
		k.blob(p, Vector3(s, s * 0.6, s), c, 0.25, 0)
	return k


# ---------------------------------------------------------------- deer
const HIDE := Color("8a5a36")
const HIDE2 := Color("a87448")
const BELLY := Color("d8c4a0")

## red deer body + legs, facing +Z, feet at y=0 (shoulder ~0.36). Head is separate.
static func deer_body(seed_: int) -> MK:
	var k := MK.new(seed_)
	k.jit = 0.02
	k.blob(Vector3(0, 0.3, 0.0), Vector3(0.09, 0.085, 0.2), HIDE, 0.05, 1, HIDE2)
	k.blob(Vector3(0, 0.26, -0.02), Vector3(0.07, 0.05, 0.15), BELLY, 0.05, 0)
	k.blob(Vector3(0, 0.33, 0.14), Vector3(0.085, 0.09, 0.09), HIDE, 0.05, 0, HIDE2)
	k.blob(Vector3(0, 0.33, -0.16), Vector3(0.08, 0.08, 0.07), HIDE, 0.05, 0)
	k.blob(Vector3(0, 0.33, -0.22), Vector3(0.05, 0.05, 0.035), BELLY, 0.05, 0)
	k.beam(Vector3(0, 0.36, -0.22), Vector3(0, 0.33, -0.26), 0.03, Color("4a3020"))
	for sx in [-0.05, 0.05]:
		for sz in [0.14, -0.15]:
			var top := Vector3(sx, 0.27, sz)
			var knee := Vector3(sx, 0.12, sz + (0.01 if sz > 0 else -0.02))
			k.beam(top, knee, 0.035, HIDE)
			k.beam(knee, Vector3(sx, 0.0, sz), 0.022, Color("5a3e28"))
			k.box(Vector3(sx, 0.008, sz + 0.005), Vector3(0.026, 0.016, 0.03), Color("2a2018"))
	return k

## neck + head, pivot at the base of the neck (local origin), muzzle toward +Z
static func deer_head(seed_: int, buck: bool) -> MK:
	var k := MK.new(seed_ + 1)
	k.jit = 0.02
	k.beam(Vector3(0, 0.0, 0.0), Vector3(0, 0.15, 0.08), 0.07, HIDE)
	k.blob(Vector3(0, 0.17, 0.12), Vector3(0.05, 0.05, 0.065), HIDE, 0.05, 0, HIDE2)
	k.blob(Vector3(0, 0.15, 0.19), Vector3(0.032, 0.03, 0.04), HIDE2, 0.05, 0)
	k.box(Vector3(0, 0.145, 0.23), Vector3(0.03, 0.025, 0.01), Color("2a2018"))
	for sx in [-1.0, 1.0]:
		k.box(Vector3(sx * 0.03, 0.19, 0.15), Vector3(0.012, 0.012, 0.012), Color("1a1410"))
		k.beam(Vector3(sx * 0.03, 0.21, 0.1), Vector3(sx * 0.075, 0.245, 0.085), 0.025, HIDE2)
		if buck:
			var a := Vector3(sx * 0.02, 0.22, 0.1)
			var b := Vector3(sx * 0.07, 0.36, 0.07)
			var c := Vector3(sx * 0.1, 0.46, 0.02)
			var ant := Color("d8c8a8")
			k.beam(a, b, 0.016, ant)
			k.beam(b, c, 0.013, ant)
			k.beam(b + (c - b) * 0.2, b + Vector3(sx * 0.0, 0.08, 0.06), 0.011, ant)
			k.beam(a + (b - a) * 0.5, a + (b - a) * 0.5 + Vector3(sx * 0.02, 0.04, 0.07), 0.011, ant)
			k.beam(c, c + Vector3(sx * 0.04, 0.05, 0.0), 0.01, ant)
	return k
