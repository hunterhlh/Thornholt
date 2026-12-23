extends RefCounted
## Terrain for the 3D world: heightfield (gentle relief), ground mesh, water
## mesh, bridges, field texture for the terrain shader and ground-cover
## placement. 1 tile = 1 unit; tile (x, y) spans [x, x+1] x [y, y+1] in XZ.

const MK = preload("res://scripts/w3d/mk.gd")
const R := 2            # height samples per tile
const M := 22           # skirt margin (tiles) drawn outside the map
const WATER_Y := -0.07
const BRIDGE_Y := 0.07

var W := 56
var H := 42
var tiles := PackedByteArray()
var hgt := PackedFloat32Array()
var gw := 0
var gh := 0
var seed_ := 1
var bridge_dir := {}     # Vector2i -> 0 horizontal (travel along x) / 1 vertical

static var _noise_tex: ImageTexture = null

func tile(x: int, y: int) -> int:
	return tiles[clampi(y, 0, H - 1) * W + clampi(x, 0, W - 1)]

func in_map(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < W and y < H

static func noise_tex() -> ImageTexture:
	if _noise_tex != null:
		return _noise_tex
	var N := 256
	var chans: Array = []
	var specs := [[11, 0.02, 3], [23, 0.035, 2], [37, 0.05, 2], [51, 0.09, 1]]
	for sp in specs:
		var n := FastNoiseLite.new()
		n.seed = sp[0]
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = sp[1]
		n.fractal_octaves = sp[2]
		var img := n.get_seamless_image(N, N, false, false, 0.1, true)
		if img.get_format() != Image.FORMAT_L8:
			img.convert(Image.FORMAT_L8)
		chans.append(img.get_data())
	var out := PackedByteArray()
	out.resize(N * N * 4)
	var c0: PackedByteArray = chans[0]
	var c1: PackedByteArray = chans[1]
	var c2: PackedByteArray = chans[2]
	var c3: PackedByteArray = chans[3]
	for i in N * N:
		var o := i * 4
		out[o] = c0[i]
		out[o + 1] = c1[i]
		out[o + 2] = c2[i]
		out[o + 3] = c3[i]
	var im := Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, out)
	im.generate_mipmaps()
	_noise_tex = ImageTexture.create_from_image(im)
	return _noise_tex

func setup(tiles_in, w: int, h: int, sd: int) -> void:
	W = w
	H = h
	seed_ = sd
	tiles = PackedByteArray()
	tiles.resize(W * H)
	if tiles_in is String:
		var s: String = tiles_in
		for i in mini(s.length(), W * H):
			tiles[i] = s.unicode_at(i) - 48
	elif tiles_in is PackedByteArray:
		tiles = (tiles_in as PackedByteArray).duplicate()
	elif tiles_in is Array:
		for i in mini((tiles_in as Array).size(), W * H):
			tiles[i] = int(tiles_in[i])
	_bridges()
	_heights()

func _bridges() -> void:
	bridge_dir.clear()
	for y in H:
		for x in W:
			if tiles[y * W + x] != 4:
				continue
			var lr := int(tile(x - 1, y) != 1) + int(tile(x + 1, y) != 1)
			var ud := int(tile(x, y - 1) != 1) + int(tile(x, y + 1) != 1)
			# prefer the axis that continues into land/bridge on both sides
			var hz := lr >= ud
			if tile(x - 1, y) == 4 or tile(x + 1, y) == 4:
				hz = true
			if tile(x, y - 1) == 4 or tile(x, y + 1) == 4:
				hz = lr > ud
			bridge_dir[Vector2i(x, y)] = 0 if hz else 1

## bilinear sample of a per-tile field (values at tile centres), clamped
func _bil(f: PackedFloat32Array, px: float, py: float) -> float:
	var fx := px - 0.5
	var fy := py - 0.5
	var x0 := int(floor(fx))
	var y0 := int(floor(fy))
	var tx := fx - x0
	var ty := fy - y0
	var a := f[clampi(y0, 0, H - 1) * W + clampi(x0, 0, W - 1)]
	var b := f[clampi(y0, 0, H - 1) * W + clampi(x0 + 1, 0, W - 1)]
	var c := f[clampi(y0 + 1, 0, H - 1) * W + clampi(x0, 0, W - 1)]
	var d := f[clampi(y0 + 1, 0, H - 1) * W + clampi(x0 + 1, 0, W - 1)]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)

static func _ss(e0: float, e1: float, x: float) -> float:
	var t := clampf((x - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func _field(pred: Callable) -> PackedFloat32Array:
	var f := PackedFloat32Array()
	f.resize(W * H)
	for i in W * H:
		f[i] = 1.0 if pred.call(int(tiles[i])) else 0.0
	return f

func _blur(f: PackedFloat32Array, rad: int) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(W * H)
	for y in H:
		for x in W:
			var acc := 0.0
			var ws := 0.0
			for dy in range(-rad, rad + 1):
				for dx in range(-rad, rad + 1):
					var wgt := 1.0 / (1.0 + dx * dx + dy * dy)
					acc += f[clampi(y + dy, 0, H - 1) * W + clampi(x + dx, 0, W - 1)] * wgt
					ws += wgt
			o[y * W + x] = acc / ws
	return o

func _heights() -> void:
	gw = (W + 2 * M) * R + 1
	gh = (H + 2 * M) * R + 1
	hgt.resize(gw * gh)
	var wat := _field(func(k: int) -> bool: return k == 1 or k == 4)
	var wat_b := _blur(wat, 2)
	var rok := _field(func(k: int) -> bool: return k == 3)
	var snd := _field(func(k: int) -> bool: return k == 2)
	var n1 := FastNoiseLite.new()
	n1.seed = seed_ + 7
	n1.frequency = 0.25
	var n2 := FastNoiseLite.new()
	n2.seed = seed_ + 19
	n2.frequency = 0.7
	n2.fractal_octaves = 2
	var nw := FastNoiseLite.new()
	nw.seed = seed_ + 31
	nw.frequency = 0.45
	for j in gh:
		for i in gw:
			var px := -M + float(i) / R
			var py := -M + float(j) / R
			var wx := nw.get_noise_2d(px, py) * 0.28
			var wy := nw.get_noise_2d(px + 91.0, py - 37.0) * 0.28
			var wf := _bil(wat, px + wx, py + wy)
			var rf := _bil(rok, px + wx, py + wy)
			var sf := _bil(snd, px, py)
			var a := n1.get_noise_2d(px, py)
			var b := n2.get_noise_2d(px, py)
			var h := 0.025 * a + 0.012 * b
			h += 0.42 * _ss(0.22, 0.85, rf) * (0.75 + 0.45 * a + 0.25 * b)
			h -= 0.03 * sf
			h -= 0.55 * _ss(0.32, 1.0, wf)
			h -= 0.35 * _ss(0.55, 0.95, _bil(wat_b, px, py))
			# beyond the playable map the land slopes away into the open sea
			var dout := maxf(maxf(-px, px - W), maxf(-py, py - H))
			if dout > -1.0:
				var ragged := dout + nw.get_noise_2d(px * 0.6, py * 0.6) * 1.6
				h = lerpf(h, -1.6, _ss(0.0, 5.0, ragged))
			hgt[j * gw + i] = h

## raw terrain height at a tile-space point
func terrain_h(px: float, py: float) -> float:
	var fx := (px + M) * R
	var fy := (py + M) * R
	var x0 := clampi(int(floor(fx)), 0, gw - 2)
	var y0 := clampi(int(floor(fy)), 0, gh - 2)
	var tx := clampf(fx - x0, 0.0, 1.0)
	var ty := clampf(fy - y0, 0.0, 1.0)
	var a := hgt[y0 * gw + x0]
	var b := hgt[y0 * gw + x0 + 1]
	var c := hgt[(y0 + 1) * gw + x0]
	var d := hgt[(y0 + 1) * gw + x0 + 1]
	# match the mesh triangulation (a,b,c) / (b,d,c)
	if tx + ty <= 1.0:
		return a + (b - a) * tx + (c - a) * ty
	return d + (c - d) * (1.0 - tx) + (b - d) * (1.0 - ty)

## standing height (bridges count as their deck)
func stand_h(px: float, py: float) -> float:
	var tx := int(floor(px))
	var ty := int(floor(py))
	var h := terrain_h(px, py)
	if in_map(tx, ty) and tiles[ty * W + tx] == 4:
		return maxf(h, BRIDGE_Y)
	return maxf(h, WATER_Y - 0.02) if h < WATER_Y else h

func build_ground_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	verts.resize(gw * gh)
	norms.resize(gw * gh)
	var step := 1.0 / R
	for j in gh:
		for i in gw:
			var k := j * gw + i
			verts[k] = Vector3(-M + i * step, hgt[k], -M + j * step)
			var hl := hgt[j * gw + maxi(i - 1, 0)]
			var hr := hgt[j * gw + mini(i + 1, gw - 1)]
			var hu := hgt[maxi(j - 1, 0) * gw + i]
			var hd := hgt[mini(j + 1, gh - 1) * gw + i]
			norms[k] = Vector3((hl - hr) / (2.0 * step), 1.0, (hu - hd) / (2.0 * step)).normalized()
	var idx := PackedInt32Array()
	idx.resize((gw - 1) * (gh - 1) * 6)
	var p := 0
	for j in gh - 1:
		for i in gw - 1:
			var a := j * gw + i
			var b := a + 1
			var c := a + gw
			var d := c + 1
			idx[p] = a; idx[p + 1] = b; idx[p + 2] = c
			idx[p + 3] = b; idx[p + 4] = d; idx[p + 5] = c
			p += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func build_water_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	var vmap := PackedInt32Array()
	vmap.resize(gw * gh)
	vmap.fill(-1)
	var step := 1.0 / R
	var idx := PackedInt32Array()
	for j in gh - 1:
		for i in gw - 1:
			var a := j * gw + i
			var lo := minf(minf(hgt[a], hgt[a + 1]), minf(hgt[a + gw], hgt[a + gw + 1]))
			if lo > WATER_Y + 0.005:
				continue
			var q := [a, a + 1, a + gw, a + gw + 1]
			for k in q:
				var kk: int = k
				if vmap[kk] < 0:
					vmap[kk] = verts.size()
					var ii := kk % gw
					var jj := kk / gw
					verts.append(Vector3(-M + ii * step, WATER_Y, -M + jj * step))
					norms.append(Vector3.UP)
					var dep := clampf((WATER_Y - hgt[kk]) / 0.5, 0.0, 1.0)
					cols.append(Color(dep, 0, 0, 1))
			idx.append(vmap[a]); idx.append(vmap[a + 1]); idx.append(vmap[a + gw])
			idx.append(vmap[a + 1]); idx.append(vmap[a + gw + 1]); idx.append(vmap[a + gw])
	var m := ArrayMesh.new()
	if verts.size() == 0:
		return m
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func build_bridges(k: MK) -> void:
	var plank := Color("7a5c3c")
	var plank2 := Color("8a6a46")
	var dark := Color("4a3626")
	for key in bridge_dir:
		var t: Vector2i = key
		var hz: bool = bridge_dir[key] == 0
		k.push_at(Vector3(t.x + 0.5, 0, t.y + 0.5), 0.0 if hz else PI * 0.5)
		# local: travel along x, width along z
		for i in 7:
			var x := -0.5 + (i + 0.5) / 7.0
			k.boxb(Vector3(x, BRIDGE_Y - 0.05, 0), Vector3(1.0 / 7.0 - 0.012, 0.05, 0.86), plank if i % 2 == 0 else plank2)
		# stringers
		k.boxb(Vector3(0, BRIDGE_Y - 0.09, 0.3), Vector3(1.0, 0.05, 0.07), dark)
		k.boxb(Vector3(0, BRIDGE_Y - 0.09, -0.3), Vector3(1.0, 0.05, 0.07), dark)
		var side_n := Vector2i(t.x, t.y - 1) if hz else Vector2i(t.x + 1, t.y)
		var side_s := Vector2i(t.x, t.y + 1) if hz else Vector2i(t.x - 1, t.y)
		for sd in [[side_n, -0.4], [side_s, 0.4]]:
			var nt: Vector2i = sd[0]
			if tile(nt.x, nt.y) == 4:
				continue
			var z: float = sd[1]
			k.boxb(Vector3(-0.42, BRIDGE_Y, z), Vector3(0.06, 0.26, 0.06), dark)
			k.boxb(Vector3(0.42, BRIDGE_Y, z), Vector3(0.06, 0.26, 0.06), dark)
			k.boxb(Vector3(0, BRIDGE_Y + 0.2, z), Vector3(1.0, 0.04, 0.045), plank)
			# piles into the water
			k.boxb(Vector3(-0.42, WATER_Y - 0.4, z), Vector3(0.07, 0.4 + BRIDGE_Y - WATER_Y, 0.07), dark.darkened(0.2))
			k.boxb(Vector3(0.42, WATER_Y - 0.4, z), Vector3(0.07, 0.4 + BRIDGE_Y - WATER_Y, 0.07), dark.darkened(0.2))
		k.pop()

## field texture: R sand, G rock, B water, A trodden earth (from occupancy)
func field_texture(trodden: PackedFloat32Array) -> ImageTexture:
	var data := PackedByteArray()
	data.resize(W * H * 4)
	for i in W * H:
		var t := int(tiles[i])
		data[i * 4] = 255 if t == 2 else 0
		data[i * 4 + 1] = 255 if t == 3 else 0
		data[i * 4 + 2] = 255 if (t == 1 or t == 4) else 0
		data[i * 4 + 3] = int(clampf(trodden[i] if trodden.size() == W * H else 0.0, 0.0, 1.0) * 255.0)
	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, data)
	return ImageTexture.create_from_image(img)
