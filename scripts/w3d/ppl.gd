extends RefCounted
## Villager parts. Adult ~0.55 tall: feet y=0, hips y=0.25, shoulders 0.43,
## head centre ~0.5 (head height ~1/6). Body faces +Z. Limb meshes hang from
## their pivot (origin) along -Y.

const MK = preload("res://scripts/w3d/mk.gd")

const HIP := 0.25
const SHOULDER := 0.42
const SH_X := 0.08
const LEG_X := 0.032
const HAND_Y := -0.17

const MAIL := Color("8a8e94")
const MAIL2 := Color("6e7278")
const STEEL := Color("b4b8bc")
const CRIMSON := Color("8e2a1e")
const GOLD := Color("c9a040")
const LEATHER := Color("5a3e28")
const SHOE := Color("3a2a1e")
const LINEN := Color("e2dac4")

static func tunic_for(job: String, idx: int) -> Color:
	var m := {"none": "b8aa8a", "wood": "4f6b35", "stone": "6f7178", "berry": "8a3b2e", "fish": "3c5a78",
		"farm": "b89a4a", "build": "7a5532", "craft": "a07a32", "guard": "8e2a1e", "bury": "3a3a3a", "hunt": "5a4a2a"}
	if job == "none" or job == "child":
		var undyed := ["b8aa8a", "a89a7a", "9c8a6c", "8a7a62", "b4a27e"]
		return Color(undyed[idx % undyed.size()])
	return Color(m.get(job, "b8aa8a"))

static func hose_for(job: String, idx: int) -> Color:
	if job == "guard":
		return MAIL2
	var h := ["4a3a2c", "5a4a36", "3e3a34", "4e4436", "5c5040"]
	return Color(h[idx % h.size()])

## torso + head + hair + headwear. d: {tunic, skin, hair, hs, sex, elder, child, job}
static func body(d: Dictionary) -> MK:
	var k := MK.new(int(d.get("seed", 3)))
	k.jit = 0.03
	var tun: Color = d.tunic
	var skin: Color = d.skin
	var hair: Color = d.hair
	var hs: int = int(d.hs)
	var fem: bool = d.sex == "f"
	var job: String = d.job
	var knight := job == "guard"
	var hk: float = 1.3 if d.child else 1.0
	# --- torso
	if fem and not knight:
		# long dress to the ankles
		k.push_at(Vector3.ZERO, 0, Vector3(1.0, 1.0, 0.78))
		k.cyl(Vector3(0, 0.02, 0), 0.088, 0.064, 0.29, 8, tun, false)
		k.cyl(Vector3(0, 0.31, 0), 0.064, 0.07, 0.12, 8, tun, true)
		k.pop()
		if hs != 1:
			# apron
			k.box(Vector3(0, 0.17, 0.062), Vector3(0.09, 0.24, 0.012), LINEN.darkened(0.05))
	else:
		k.push_at(Vector3.ZERO, 0, Vector3(1.0, 1.0, 0.72))
		var skirt := MAIL if knight else tun
		k.cyl(Vector3(0, 0.17, 0), 0.08, 0.066, 0.14, 8, skirt, false)
		k.cyl(Vector3(0, 0.31, 0), 0.066, 0.074, 0.12, 8, MAIL if knight else tun, true)
		k.pop()
	# belt
	k.push_at(Vector3.ZERO, 0, Vector3(1.0, 1.0, 0.75))
	k.cyl(Vector3(0, 0.285, 0), 0.07, 0.07, 0.022, 8, LEATHER, false)
	k.pop()
	if knight:
		# crimson tabard with a gold cross, front and back
		for sgn in [1.0, -1.0]:
			k.push_at(Vector3(0, 0, sgn * 0.052), 0.0 if sgn > 0 else PI)
			k.box(Vector3(0, 0.3, 0.0), Vector3(0.11, 0.25, 0.012), CRIMSON)
			k.box(Vector3(0, 0.33, 0.008), Vector3(0.022, 0.12, 0.006), GOLD)
			k.box(Vector3(0, 0.355, 0.008), Vector3(0.07, 0.022, 0.006), GOLD)
			k.pop()
		# sword at the hip
		k.beam(Vector3(-0.075, 0.29, 0.0), Vector3(-0.085, 0.1, -0.03), 0.018, LEATHER)
		k.box(Vector3(-0.075, 0.3, 0.005), Vector3(0.012, 0.012, 0.05), GOLD)
	elif job == "build" or job == "craft":
		k.box(Vector3(0, 0.22, 0.056), Vector3(0.1, 0.18, 0.012), LEATHER)
	elif job == "farm" or job == "berry":
		k.box(Vector3(0.05, 0.27, 0.0), Vector3(0.03, 0.05, 0.05), LEATHER.lightened(0.2))
	# shoulders
	k.blob(Vector3(0, 0.405, 0), Vector3(0.083, 0.035, 0.05), MAIL if knight else tun, 0.04, 0)
	# neck
	k.cyl(Vector3(0, 0.42, 0), 0.02, 0.02, 0.04 * hk, 6, skin, false)
	# --- head
	var hy := 0.495 + (hk - 1.0) * 0.04
	var hr := 0.046 * hk
	k.jit = 0.0
	k.blob(Vector3(0, hy, 0.002), Vector3(hr * 0.95, hr * 1.08, hr), skin, 0.02, 1)
	k.box(Vector3(0, hy - 0.004, hr * 0.98), Vector3(0.012, 0.016, 0.014), skin.darkened(0.08))
	var eye := Color("231a14")
	k.box(Vector3(-0.017 * hk, hy + 0.008 * hk, hr * 0.93), Vector3(0.009, 0.01, 0.006), eye)
	k.box(Vector3(0.017 * hk, hy + 0.008 * hk, hr * 0.93), Vector3(0.009, 0.01, 0.006), eye)
	k.jit = 0.03
	var grey: bool = d.elder
	var hc := hair.lerp(Color("d8d4cc"), 0.75) if grey else hair
	if knight:
		# mail coif + nasal helm
		k.blob(Vector3(0, hy - 0.01, -0.004), Vector3(hr * 1.12, hr * 1.12, hr * 1.06), MAIL2, 0.03, 1)
		k.box(Vector3(0, hy - 0.004, hr * 1.02), Vector3(hr * 1.3, hr * 1.2, 0.012), skin)
		k.cyl(Vector3(0, hy + 0.012, 0), hr * 1.12, hr * 1.1, 0.03, 8, STEEL, false)
		k.cyl(Vector3(0, hy + 0.042, 0), hr * 1.1, 0.0, 0.05, 8, STEEL, false)
		k.box(Vector3(0, hy + 0.005, hr * 1.12), Vector3(0.01, 0.04, 0.01), STEEL)
		k.cyl(Vector3(0, hy + 0.012, 0), hr * 1.14, hr * 1.14, 0.008, 8, GOLD.darkened(0.2), false)
		return k
	# hair
	if fem:
		if hs == 2:
			# white linen coif
			k.blob(Vector3(0, hy + 0.012, -0.01), Vector3(hr * 1.14, hr * 1.12, hr * 1.06), LINEN, 0.03, 1)
			k.blob(Vector3(0, hy - 0.03, -0.03), Vector3(hr * 0.95, hr * 0.8, hr * 0.6), LINEN, 0.04, 0)
		else:
			k.blob(Vector3(0, hy + 0.012, -0.012), Vector3(hr * 1.1, hr * 1.04, hr * 1.04), hc, 0.05, 1)
			if hs == 1:
				# long braid / hair down the back
				k.blob(Vector3(0, hy - 0.06, -0.035), Vector3(hr * 0.75, hr * 1.4, hr * 0.42), hc, 0.08, 0)
			else:
				k.blob(Vector3(0, hy + 0.035, -0.04), Vector3(0.024, 0.024, 0.024) * hk, hc, 0.05, 0)
	else:
		if hs == 2 and not d.child:
			# balding fringe + beard
			k.blob(Vector3(0, hy - 0.004, -0.016), Vector3(hr * 1.06, hr * 0.8, hr * 0.96), hc, 0.05, 0)
			k.blob(Vector3(0, hy - 0.035, 0.03), Vector3(hr * 0.7, hr * 0.45, hr * 0.45), hc, 0.06, 0)
		else:
			k.blob(Vector3(0, hy + 0.014, -0.012), Vector3(hr * 1.08, hr * 1.0, hr * 1.03), hc, 0.07 if hs == 1 else 0.04, 1)
			if hs == 1 and not d.child:
				k.blob(Vector3(0, hy - 0.035, 0.03), Vector3(hr * 0.7, hr * 0.4, hr * 0.4), hc, 0.06, 0)
	# headwear by trade
	if d.child:
		return k
	match job:
		"farm":
			k.cyl(Vector3(0, hy + 0.03, 0), hr * 2.1, hr * 1.9, 0.01, 10, Color("d4b86e"), true)
			k.cyl(Vector3(0, hy + 0.04, 0), hr * 0.95, hr * 0.8, 0.04, 8, Color("c9ac62"), true)
		"wood", "fish", "bury":
			if not fem:
				var hood := tun.darkened(0.15) if job != "bury" else Color("2a2826")
				k.blob(Vector3(0, hy + 0.012, -0.014), Vector3(hr * 1.2, hr * 1.16, hr * 1.12), hood, 0.04, 1)
				k.blob(Vector3(0, hy - 0.055, -0.01), Vector3(hr * 1.4, hr * 0.5, hr * 1.2), hood, 0.04, 0)
				k.cone(Vector3(0, hy + 0.03, -0.035), 0.022, 0.06, 5, hood)
		"stone", "build":
			if not fem:
				k.cyl(Vector3(0, hy + 0.022, -0.004), hr * 1.08, hr * 0.92, 0.04, 8, LEATHER if job == "build" else Color("5a5a56"), true)
	return k

static func leg(col: Color, knight: bool) -> MK:
	var k := MK.new(11)
	k.jit = 0.02
	k.box(Vector3(0, -0.12, 0), Vector3(0.046, 0.24, 0.05), col)
	if knight:
		k.box(Vector3(0, -0.12, 0.022), Vector3(0.05, 0.05, 0.012), STEEL)
	k.box(Vector3(0, -0.236, 0.014), Vector3(0.052, 0.034, 0.078), SHOE)
	return k

static func arm(sleeve: Color, skin: Color, knight: bool) -> MK:
	var k := MK.new(13)
	k.jit = 0.02
	k.box(Vector3(0, -0.07, 0), Vector3(0.042, 0.15, 0.045), sleeve)
	if knight:
		k.box(Vector3(0, -0.15, 0), Vector3(0.044, 0.035, 0.046), LEATHER)
	k.blob(Vector3(0, HAND_Y + 0.005, 0.004), Vector3(0.022, 0.024, 0.022), LEATHER if knight else skin, 0.02, 0)
	return k

## tools are held at the hand (origin = grip), pointing roughly forward (+Z)
static func tool(name_: String) -> MK:
	var k := MK.new(17)
	var hdl := Color("6e5236")
	match name_:
		"axe":
			k.beam(Vector3(0, 0.03, -0.04), Vector3(0, -0.1, 0.24), 0.016, hdl)
			k.push_at(Vector3(0, -0.092, 0.215))
			k.box(Vector3(0, -0.02, 0.0), Vector3(0.012, 0.07, 0.04), STEEL)
			k.box(Vector3(0, -0.06, 0.0), Vector3(0.01, 0.025, 0.055), STEEL.lightened(0.2))
			k.pop()
		"pick":
			k.beam(Vector3(0, 0.03, -0.04), Vector3(0, -0.09, 0.22), 0.016, hdl)
			k.beam(Vector3(0, -0.02, 0.21), Vector3(0, -0.16, 0.2), 0.016, Color("6a6c70"))
			k.beam(Vector3(0, -0.02, 0.21), Vector3(0, 0.08, 0.26), 0.016, Color("6a6c70"))
		"hammer":
			k.beam(Vector3(0, 0.02, -0.02), Vector3(0, -0.04, 0.14), 0.014, hdl)
			k.box(Vector3(0, -0.04, 0.15), Vector3(0.035, 0.07, 0.035), Color("5a5c60"))
		"shovel":
			k.beam(Vector3(0, 0.08, -0.1), Vector3(0, -0.12, 0.26), 0.016, hdl)
			k.push(Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0, -0.14, 0.3)))
			k.box(Vector3.ZERO, Vector3(0.07, 0.012, 0.09), Color("6a6c70"))
			k.pop()
		"hoe":
			k.beam(Vector3(0, 0.1, -0.12), Vector3(0, -0.12, 0.28), 0.014, hdl)
			k.box(Vector3(0, -0.15, 0.3), Vector3(0.06, 0.05, 0.012), Color("6a6c70"))
		"rod":
			k.beam(Vector3(0, 0.0, -0.06), Vector3(0, 0.3, 0.42), 0.012, hdl)
			k.beam(Vector3(0, 0.3, 0.42), Vector3(0, -0.15, 0.5), 0.004, Color("d8d4c8"))
		"spear":
			k.beam(Vector3(0, -0.22, 0.02), Vector3(0, 0.6, 0.02), 0.016, hdl)
			k.cone(Vector3(0, 0.6, 0.02), 0.02, 0.09, 4, STEEL)
			k.box(Vector3(0, 0.45, 0.02), Vector3(0.005, 0.07, 0.05), CRIMSON)
		"basket":
			k.cyl(Vector3(0, -0.05, 0.05), 0.045, 0.055, 0.06, 7, Color("a08454"), false, null, true)
			k.disc(Vector3(0, 0.005, 0.05), 0.05, 7, Color("8a2a2a"))
			k.beam(Vector3(-0.05, 0.01, 0.05), Vector3(0, 0.05, 0.05), 0.008, Color("8a6e44"))
			k.beam(Vector3(0.05, 0.01, 0.05), Vector3(0, 0.05, 0.05), 0.008, Color("8a6e44"))
		"bow":
			var bw := Color("5a3a22")
			var pts := []
			for i in 7:
				var t := -1.0 + i / 3.0
				pts.append(Vector3(0, -0.02 + t * 0.2, 0.1 - t * t * 0.07))
			for i in 6:
				k.beam(pts[i], pts[i + 1], 0.014, bw)
			k.beam(pts[0], pts[6], 0.003, Color("d8d4c8"))
			k.box(Vector3(0, -0.02, 0.1), Vector3(0.02, 0.05, 0.022), LEATHER)
		"sickle":
			k.beam(Vector3(0, 0.0, -0.02), Vector3(0, -0.02, 0.08), 0.014, hdl)
			k.beam(Vector3(0, -0.02, 0.08), Vector3(0, 0.03, 0.16), 0.01, STEEL)
			k.beam(Vector3(0, 0.03, 0.16), Vector3(0, 0.09, 0.14), 0.01, STEEL)
	return k

static func shield() -> MK:
	var k := MK.new(19)
	# kite shield on the outside of the left forearm (local +x out is -x for left arm)
	k.push(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.03, -0.11, 0.0)))
	var w := 0.075
	var c := CRIMSON
	k.quad(Vector3(-w, 0.06, 0), Vector3(w, 0.06, 0), Vector3(w, -0.06, 0), Vector3(-w, -0.06, 0), c)
	k.quad(Vector3(-w, -0.06, 0), Vector3(w, -0.06, 0), Vector3(0, -0.17, 0), Vector3(0, -0.17, 0), c)
	k.quad(Vector3(w, 0.06, -0.01), Vector3(-w, 0.06, -0.01), Vector3(-w, -0.06, -0.01), Vector3(w, -0.06, -0.01), LEATHER)
	k.quad(Vector3(w, -0.06, -0.01), Vector3(-w, -0.06, -0.01), Vector3(0, -0.17, -0.01), Vector3(0, -0.17, -0.01), LEATHER)
	k.box(Vector3(0, -0.03, 0.004), Vector3(0.018, 0.16, 0.006), GOLD)
	k.box(Vector3(0, 0.01, 0.004), Vector3(0.11, 0.018, 0.006), GOLD)
	k.box(Vector3(0, 0.065, 0.0), Vector3(w * 2.0 + 0.01, 0.012, 0.016), GOLD.darkened(0.2))
	k.pop()
	return k

## carried goods, relative to the hip pivot
static func carry(type: String) -> MK:
	var k := MK.new(23)
	k.jit = 0.05
	match type:
		"wood":
			for i in 3:
				var y := 0.1 + (0.035 if i == 2 else 0.0)
				var z := 0.12 + (i % 2) * 0.05 - (0.025 if i == 2 else 0.0)
				_log(k, Vector3(-0.15, y, z), Vector3(0.15, y + 0.01, z), 0.028)
		"plank":
			k.box(Vector3(0, 0.1, 0.12), Vector3(0.44, 0.016, 0.08), Color("d6a565"))
			k.box(Vector3(0, 0.117, 0.12), Vector3(0.42, 0.016, 0.075), Color("c4935a"))
		"stone":
			k.blob(Vector3(0, 0.06, 0.1), Vector3(0.06, 0.05, 0.05), Color("8f8a80"), 0.2, 0, Color("6a665e"))
		"brick":
			k.box(Vector3(0, 0.06, 0.1), Vector3(0.1, 0.07, 0.07), Color("c9c2b0"))
		"food":
			k.cyl(Vector3(0, 0.03, 0.1), 0.05, 0.06, 0.06, 7, Color("a08454"), false, null, true)
			for i in 4:
				k.blob(Vector3(-0.025 + (i % 2) * 0.05, 0.095, 0.085 + (i / 2) * 0.03), Vector3(0.022, 0.02, 0.022), Color("b03a2a") if i % 2 == 0 else Color("6a8a3a"), 0.1, 0)
		"meat":
			k.blob(Vector3(0, 0.08, 0.12), Vector3(0.1, 0.05, 0.06), Color("8a3a2a"), 0.1, 0, Color("6e2a20"))
			k.blob(Vector3(0.03, 0.1, 0.11), Vector3(0.07, 0.035, 0.05), Color("a8483a"), 0.1, 0)
			k.beam(Vector3(0.08, 0.08, 0.12), Vector3(0.16, 0.07, 0.12), 0.02, Color("e6dcc6"))
		"wheat":
			for i in 5:
				var x := -0.06 + i * 0.03
				k.beam(Vector3(x * 0.4, 0.02, 0.12), Vector3(x, 0.24, 0.12), 0.008, Color("c4a24a"))
				k.blob(Vector3(x, 0.26, 0.12), Vector3(0.012, 0.03, 0.012), Color("d9b450"), 0.1, 0)
			k.box(Vector3(0, 0.08, 0.12), Vector3(0.06, 0.02, 0.03), Color("8a3a2a"))
		"flour":
			k.blob(Vector3(0, 0.07, 0.11), Vector3(0.07, 0.07, 0.055), Color("e8e0cc"), 0.1, 0, Color("c8bea8"))
			k.cyl(Vector3(0, 0.13, 0.11), 0.02, 0.03, 0.035, 5, Color("d8d0bc"), true)
		"body":
			k.push(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.0, 0.12, 0.13)))
			_shroud(k, 0.4)
			k.pop()
	return k

static func _log(k: MK, a: Vector3, b: Vector3, r: float) -> void:
	var d := b - a
	var y := d.normalized()
	var x := Vector3.UP.cross(y).normalized()
	if x.length_squared() < 0.01:
		x = Vector3.RIGHT
	var z := x.cross(y)
	k.push(Transform3D(Basis(x, y, z), a))
	k.cyl(Vector3.ZERO, r, r, d.length(), 6, Color("6a4e34"), true, Color("c9a46e"), true)
	k.pop()

## shrouded body lying along z, centred at origin
static func _shroud(k: MK, ln: float) -> void:
	var c := Color("d8cfb6")
	k.blob(Vector3(0, 0.0, 0), Vector3(0.075, 0.05, ln * 0.42), c, 0.05, 1, c.darkened(0.25))
	k.blob(Vector3(0, 0.01, ln * 0.42), Vector3(0.055, 0.05, 0.06), c, 0.05, 0, c.darkened(0.2))
	for i in 3:
		var z := -ln * 0.3 + i * ln * 0.28
		k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, z)))
		k.cyl(Vector3(0, -0.008, 0), 0.08, 0.08, 0.016, 8, Color("8a7656"), false)
		k.pop()

static func shroud_ground() -> MK:
	var k := MK.new(29)
	k.push(Transform3D(Basis(Vector3.UP, 0.25), Vector3(0, 0.05, 0)))
	_shroud(k, 0.46)
	k.pop()
	# a few flowers left by mourners
	k.blob(Vector3(0.12, 0.02, 0.05), Vector3(0.02, 0.015, 0.02), Color("c9a040"), 0.1, 0)
	k.blob(Vector3(0.13, 0.02, 0.09), Vector3(0.02, 0.015, 0.02), Color("e8e2d0"), 0.1, 0)
	return k

static func field_grave() -> MK:
	var k := MK.new(31)
	k.blob(Vector3(0, 0.0, 0.05), Vector3(0.14, 0.06, 0.24), Color("6a5236"), 0.12, 1, Color("4a3a26"))
	k.boxb(Vector3(0, 0, -0.18), Vector3(0.03, 0.34, 0.03), Color("6e5236"))
	k.boxb(Vector3(0, 0.22, -0.18), Vector3(0.18, 0.03, 0.03), Color("6e5236"))
	return k
