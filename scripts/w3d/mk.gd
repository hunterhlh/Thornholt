extends RefCounted
## Mesh kit: accumulates flat-shaded, vertex-coloured triangles into named
## surfaces, then commits them to one ArrayMesh. All faces are given in
## counter-clockwise order as seen from OUTSIDE (normal = (b-a) x (c-a)).
## Vertex colour alpha is used as a material flag by the shaders:
##   1.0 solid, 0.75 broadleaf foliage, 0.5 conifer needles, 0.25 blossom/berries,
##   0.1 "never snow" (walls you want kept clean).

class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()

var surfs := {}
var order: Array = []
var cur := "main"
var xf := Transform3D.IDENTITY
var _stack: Array = []
var jit := 0.0          # per-face random brightness jitter (0..0.15)
var uv := Vector2.ZERO  # uv written with subsequent vertices (used by cloth / sway)
var rng := RandomNumberGenerator.new()

func _init(seed_: int = 1) -> void:
	rng.seed = seed_

func surface(name_: String) -> void:
	cur = name_

func _s() -> Surf:
	var s: Surf = surfs.get(cur)
	if s == null:
		s = Surf.new()
		surfs[cur] = s
		order.append(cur)
	return s

func push(t: Transform3D) -> void:
	_stack.append(xf)
	xf = xf * t

func push_at(p: Vector3, yaw: float = 0.0, sc: Vector3 = Vector3.ONE) -> void:
	push(Transform3D(Basis(Vector3.UP, yaw).scaled(sc), p))

func pop() -> void:
	xf = _stack.pop_back()

func _jc(col: Color) -> Color:
	if jit <= 0.0:
		return col
	var k := 1.0 + rng.randf_range(-jit, jit)
	return Color(clampf(col.r * k, 0, 1), clampf(col.g * k, 0, 1), clampf(col.b * k, 0, 1), col.a)

func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var A := xf * a
	var B := xf * b
	var C := xf * c
	var nn := (B - A).cross(C - A)
	if nn.length_squared() < 1e-14:
		return
	nn = nn.normalized()
	var s := _s()
	var k := _jc(col)
	# Godot front faces are clockwise -> emit a, c, b
	s.v.append(A); s.v.append(C); s.v.append(B)
	s.n.append(nn); s.n.append(nn); s.n.append(nn)
	s.c.append(k); s.c.append(k); s.c.append(k)
	s.u.append(uv); s.u.append(uv); s.u.append(uv)

## smooth-ish triangle with explicit per-vertex normals and colours (local space)
func tri_n(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var s := _s()
	var bs := xf.basis
	s.v.append(xf * a); s.v.append(xf * c); s.v.append(xf * b)
	s.n.append((bs * na).normalized()); s.n.append((bs * nc).normalized()); s.n.append((bs * nb).normalized())
	s.c.append(ca); s.c.append(cc); s.c.append(cb)
	s.u.append(uv); s.u.append(uv); s.u.append(uv)

## quad with per-vertex uv (cloth: uv.x = distance from attachment 0..1, uv.y = 1 wave along z)
func quad_uv(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	var A := xf * a
	var B := xf * b
	var C := xf * c
	var D := xf * d
	var nn := (B - A).cross(C - A)
	if nn.length_squared() < 1e-14:
		return
	nn = nn.normalized()
	var s := _s()
	for e in [[A, ua], [C, uc], [B, ub], [A, ua], [D, ud], [C, uc]]:
		s.v.append(e[0])
		s.n.append(nn)
		s.c.append(col)
		s.u.append(e[1])

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var k := _jc(col)
	var j := jit
	jit = 0.0
	tri(a, b, c, k)
	tri(a, c, d, k)
	jit = j

## axis aligned box from centre & size (in current transform). Optional top colour.
func box(ctr: Vector3, size: Vector3, col: Color, top = null, bottom: bool = false) -> void:
	var h := size * 0.5
	var x0 := ctr.x - h.x
	var x1 := ctr.x + h.x
	var y0 := ctr.y - h.y
	var y1 := ctr.y + h.y
	var z0 := ctr.z - h.z
	var z1 := ctr.z + h.z
	var tc: Color = col if top == null else top
	# +y
	quad(Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0), tc)
	if bottom:
		quad(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), col)
	# +z (front)
	quad(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), col)
	# -z
	quad(Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), col)
	# +x
	quad(Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), col)
	# -x
	quad(Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), col)

## box from base-centre (y = bottom)
func boxb(base: Vector3, size: Vector3, col: Color, top = null) -> void:
	box(base + Vector3(0, size.y * 0.5, 0), size, col, top)

## oriented box between two points (a stick / beam) with square section w
func beam(a: Vector3, b: Vector3, w: float, col: Color, d: float = -1.0) -> void:
	var dir := b - a
	var ln := dir.length()
	if ln < 1e-5:
		return
	var y := dir / ln
	var ref := Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y).normalized()
	push(Transform3D(Basis(x, y, z), (a + b) * 0.5))
	box(Vector3.ZERO, Vector3(w, ln, d if d > 0.0 else w), col)
	pop()

## cylinder / frustum / cone around +y from base centre
func cyl(base: Vector3, r0: float, r1: float, h: float, seg: int, col: Color, cap_top: bool = true, top = null, cap_bot: bool = false, phase: float = 0.0) -> void:
	var tc: Color = col if top == null else top
	for i in seg:
		var a0 := TAU * (float(i) + phase) / seg
		var a1 := TAU * (float(i + 1) + phase) / seg
		var p0 := Vector3(cos(a0), 0, sin(a0))
		var p1 := Vector3(cos(a1), 0, sin(a1))
		var b0 := base + p0 * r0
		var b1 := base + p1 * r0
		var t0 := base + p0 * r1 + Vector3(0, h, 0)
		var t1 := base + p1 * r1 + Vector3(0, h, 0)
		if r1 <= 0.0001:
			tri(b1, b0, t0, col)
		else:
			quad(b1, b0, t0, t1, col)
			if cap_top:
				tri(base + Vector3(0, h, 0), t1, t0, tc)
		if cap_bot:
			tri(base, b0, b1, col)

func cone(base: Vector3, r: float, h: float, seg: int, col: Color, phase: float = 0.0) -> void:
	cyl(base, r, 0.0, h, seg, col, false, null, false, phase)

## gable roof: ridge along local x. base y at eaves, w along x, d along z,
## includes slab thickness th and triangular gable ends (gcol).
func gable(base: Vector3, w: float, d: float, h: float, col: Color, gcol: Color, th: float = 0.05, ends: bool = true) -> void:
	var x0 := base.x - w * 0.5
	var x1 := base.x + w * 0.5
	var y := base.y
	var zf := base.z + d * 0.5
	var zb := base.z - d * 0.5
	var r := Vector3(0, y + h, base.z)
	# slopes
	quad(Vector3(x0, y, zf), Vector3(x1, y, zf), Vector3(x1, r.y, r.z), Vector3(x0, r.y, r.z), col)
	quad(Vector3(x1, y, zb), Vector3(x0, y, zb), Vector3(x0, r.y, r.z), Vector3(x1, r.y, r.z), col)
	# eave fascia
	var dk := col.darkened(0.35)
	quad(Vector3(x0, y - th, zf), Vector3(x1, y - th, zf), Vector3(x1, y, zf), Vector3(x0, y, zf), dk)
	quad(Vector3(x1, y - th, zb), Vector3(x0, y - th, zb), Vector3(x0, y, zb), Vector3(x1, y, zb), dk)
	# verge edges
	quad(Vector3(x1, y - th, zf), Vector3(x1, y - th, r.z), Vector3(x1, r.y, r.z), Vector3(x1, y, zf), dk)
	quad(Vector3(x1, y - th, r.z), Vector3(x1, y - th, zb), Vector3(x1, y, zb), Vector3(x1, r.y, r.z), dk)
	quad(Vector3(x0, y - th, r.z), Vector3(x0, y - th, zf), Vector3(x0, y, zf), Vector3(x0, r.y, r.z), dk)
	quad(Vector3(x0, y - th, zb), Vector3(x0, y - th, r.z), Vector3(x0, r.y, r.z), Vector3(x0, y, zb), dk)
	if ends:
		var ins := 0.08
		tri(Vector3(x1 - ins, y, zf - ins * 0.6), Vector3(x1 - ins, y, zb + ins * 0.6), Vector3(x1 - ins, r.y - ins, r.z), gcol)
		tri(Vector3(x0 + ins, y, zb + ins * 0.6), Vector3(x0 + ins, y, zf - ins * 0.6), Vector3(x0 + ins, r.y - ins, r.z), gcol)

## hipped roof (ridge along x, shortened by hip), or pyramid when ridge = 0
func hip(base: Vector3, w: float, d: float, h: float, ridge: float, col: Color) -> void:
	var x0 := base.x - w * 0.5
	var x1 := base.x + w * 0.5
	var zf := base.z + d * 0.5
	var zb := base.z - d * 0.5
	var y := base.y
	var rl := Vector3(base.x - ridge * 0.5, y + h, base.z)
	var rr := Vector3(base.x + ridge * 0.5, y + h, base.z)
	if ridge > 0.001:
		quad(Vector3(x0, y, zf), Vector3(x1, y, zf), rr, rl, col)
		quad(Vector3(x1, y, zb), Vector3(x0, y, zb), rl, rr, col)
	else:
		tri(Vector3(x0, y, zf), Vector3(x1, y, zf), rr, col)
		tri(Vector3(x1, y, zb), Vector3(x0, y, zb), rr, col)
	tri(Vector3(x1, y, zf), Vector3(x1, y, zb), rr, col)
	tri(Vector3(x0, y, zb), Vector3(x0, y, zf), rl, col)

## low-poly blob (icosphere, 1 subdivision) with radial jitter
func blob(ctr: Vector3, rad: Vector3, col: Color, rough: float = 0.12, sub: int = 1, col2 = null) -> void:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var vs: Array = [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	for i in vs.size():
		vs[i] = (vs[i] as Vector3).normalized()
	var fs: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for s in sub:
		var mid := {}
		var nf: Array = []
		for f in fs:
			var m: Array = []
			for e in 3:
				var a: int = f[e]
				var b: int = f[(e + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not mid.has(key):
					vs.append(((vs[a] as Vector3) + (vs[b] as Vector3)).normalized())
					mid[key] = vs.size() - 1
				m.append(mid[key])
			nf.append([f[0], m[0], m[2]])
			nf.append([f[1], m[1], m[0]])
			nf.append([f[2], m[2], m[1]])
			nf.append([m[0], m[1], m[2]])
		fs = nf
	var pts: Array = []
	for v in vs:
		var k := 1.0 + rng.randf_range(-rough, rough)
		var vv: Vector3 = v
		pts.append(ctr + Vector3(vv.x * rad.x, vv.y * rad.y, vv.z * rad.z) * k)
	for f in fs:
		var a: Vector3 = pts[f[0]]
		var b: Vector3 = pts[f[1]]
		var c: Vector3 = pts[f[2]]
		var cc := col
		if col2 != null:
			# lower faces take the second (shadow-side) colour
			var my := (a.y + b.y + c.y) / 3.0
			var k2 := clampf((ctr.y + rad.y * 0.2 - my) / (rad.y * 1.0), 0.0, 1.0)
			cc = col.lerp(col2, k2)
		tri(a, b, c, cc)

## flat disc / polygon lying on y (facing up)
func disc(ctr: Vector3, r: float, seg: int, col: Color) -> void:
	for i in seg:
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		tri(ctr, ctr + Vector3(cos(a1), 0, sin(a1)) * r, ctr + Vector3(cos(a0), 0, sin(a0)) * r, col)

## flat rectangle frame on the ground (thickness t), facing up
func frame_rect(x0: float, z0: float, x1: float, z1: float, t: float, y: float, col: Color) -> void:
	quad(Vector3(x0, y, z0 + t), Vector3(x1, y, z0 + t), Vector3(x1, y, z0), Vector3(x0, y, z0), col)
	quad(Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z1 - t), Vector3(x0, y, z1 - t), col)
	quad(Vector3(x0, y, z1 - t), Vector3(x0 + t, y, z1 - t), Vector3(x0 + t, y, z0 + t), Vector3(x0, y, z0 + t), col)
	quad(Vector3(x1 - t, y, z1 - t), Vector3(x1, y, z1 - t), Vector3(x1, y, z0 + t), Vector3(x1 - t, y, z0 + t), col)

func ring(ctr: Vector3, r0: float, r1: float, seg: int, col: Color) -> void:
	for i in seg:
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		quad(ctr + d0 * r1, ctr + d0 * r0, ctr + d1 * r0, ctr + d1 * r1, col)

func is_empty() -> bool:
	for k in surfs:
		if (surfs[k] as Surf).v.size() > 0:
			return false
	return true

## mats: surface name -> Material (missing names use mats["main"] if present)
func commit(mats: Dictionary = {}, into: ArrayMesh = null) -> ArrayMesh:
	var m := into if into != null else ArrayMesh.new()
	for name_ in order:
		var s: Surf = surfs[name_]
		if s.v.size() == 0:
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = s.v
		arr[Mesh.ARRAY_NORMAL] = s.n
		arr[Mesh.ARRAY_COLOR] = s.c
		arr[Mesh.ARRAY_TEX_UV] = s.u
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mat = mats.get(name_, mats.get("main"))
		if mat != null:
			m.surface_set_material(m.get_surface_count() - 1, mat)
	return m
