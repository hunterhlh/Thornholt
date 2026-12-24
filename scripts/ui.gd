extends CanvasLayer
## All on-screen UI, built in code so the project has no fragile scene files.

const Defs = preload("res://scripts/defs.gd")
const Painter = preload("res://scripts/painter.gd")

var game
var font: Font
var th: Theme
var root: Control
var chips: Dictionary = {}
var speed_btns: Dictionary = {}
var quest_panel: PanelContainer
var quest_title: Label
var quest_hint: Label
var quest_bar: ProgressBar
var toasts: VBoxContainer
var build_btn: Button
var place_bar: PanelContainer
var place_lbl: Label
var tray: PanelContainer
var tray_box: HBoxContainer
var info: PanelContainer
var info_box: VBoxContainer
var hold_panel: PanelContainer
var hold_lbl: Label
var modal_root: Control
var ev_art: Control
var ev_title: Label
var ev_text: Label
var ev_btns: VBoxContainer
var title_root: Control
var cont_btn: Button
var new_btn: Button
var sail_btn: Button
var tasks_btn: Button
var hud_key := ""
var vbar: PanelContainer
var vbar_icon: Control
var vbar_name: Label
var vbar_job: Label
var vbar_act: Label
var vbar_prog: ProgressBar
var vbar_extra: Label
var vbar_follow: Button
var vbar_v = null
var ev_card: PanelContainer
var title_card: PanelContainer
var chip_vals: Dictionary = {}
var build_pulse: Tween
var title_glow: Tween
var req_box: VBoxContainer
var req_key := ""
var trade_root: Control
var trade_rows: VBoxContainer
var trade_msg: Label
var tray_scroll: ScrollContainer
var press_scroll := 0
var tray_sig := ""
var info_struct := ""
var hold_ok_sb: StyleBoxFlat
var hold_bad_sb: StyleBoxFlat
var hold_ok := true
var quest_key := ""
var info_key := ""
var top_inset := 0.0
var bottom_inset := 0.0

const PAPER := "efe3c6"
const PAPER2 := "e2d1a8"
const EDGE := "4a3220"
const INK := "2b1d12"
const ACCENT := "8e2a1e"
const GOLD := "c9a24a"
const LEATHER := "2e2117"
const CHIPINK := "f1e4c4"
var head_font: Font

# ------------------------------------------------ helpers
class UIFx:
	static var _dot: ImageTexture
	static func dot_texture() -> ImageTexture:
		if _dot == null:
			var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
			for y in 16:
				for x in 16:
					var d := Vector2(x - 7.5, y - 7.5).length() / 7.5
					var a := clampf(1.0 - d, 0.0, 1.0)
					a = a * a
					var cross := maxf(0.0, 1.0 - absf(x - 7.5) / 1.2) + maxf(0.0, 1.0 - absf(y - 7.5) / 1.2)
					a = clampf(a + cross * 0.35 * (1.0 - d), 0.0, 1.0)
					img.set_pixel(x, y, Color(1, 1, 1, a))
			_dot = ImageTexture.create_from_image(img)
		return _dot

class IconRect extends Control:
	var kind := "wood"
	var fnt: Font
	func _draw() -> void:
		var P = load("res://scripts/painter.gd")
		P.new(self, fnt).icon(kind, size)

class ArtRect extends Control:
	var kind := "cart"
	var bg := Color.WHITE
	var fnt: Font
	var t := 0.0
	var sparkles: CPUParticles2D
	const SHINY := ["crown", "chest", "win", "hourglass", "ship"]
	func _ready() -> void:
		sparkles = CPUParticles2D.new()
		sparkles.amount = 22
		sparkles.lifetime = 1.4
		sparkles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		sparkles.emission_sphere_radius = 58.0
		sparkles.direction = Vector2(0, -1)
		sparkles.spread = 40.0
		sparkles.gravity = Vector2(0, -12)
		sparkles.initial_velocity_min = 8.0
		sparkles.initial_velocity_max = 26.0
		sparkles.scale_amount_min = 0.35
		sparkles.scale_amount_max = 0.9
		sparkles.texture = UIFx.dot_texture()
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.92, 0.55, 0.0))
		g.add_point(0.25, Color(1.0, 0.9, 0.5, 1.0))
		g.set_color(g.get_point_count() - 1, Color(1.0, 0.85, 0.4, 0.0))
		sparkles.color_ramp = g
		add_child(sparkles)
	func _process(dt: float) -> void:
		if is_visible_in_tree():
			t += dt
			queue_redraw()
			sparkles.position = size * 0.5
			sparkles.emitting = kind in SHINY
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), bg)
		var P = load("res://scripts/painter.gd")
		var k := 1.0 + 0.035 * sin(t * 2.2)
		var art_size := Vector2(size.y * 0.9, size.y * 0.9) * k
		var wob := 0.0
		if kind == "chest":
			wob = sin(t * 9.0) * 0.06 * maxf(0.0, sin(t * 1.3))
		var off := (size - art_size) * 0.5 + Vector2(0, sin(t * 1.7) * 3.0)
		var p = P.new(self, fnt)
		var c := off + art_size * 0.5
		p.set_base(Transform2D(wob, Vector2.ONE, 0.0, c) * Transform2D(0.0, Vector2.ONE, 0.0, -art_size * 0.5))
		p.event_art(kind, art_size)
		p.set_base(Transform2D.IDENTITY)

class BuildingPreview extends Control:
	var btype := "house"
	var fnt: Font
	func _draw() -> void:
		var D = load("res://scripts/defs.gd")
		var P = load("res://scripts/painter.gd")
		var d: Dictionary = D.B[btype]
		var w: float = d.w * D.T
		var h: float = d.h * D.T + D.T * 1.4
		var s := minf(size.x * 0.9 / w, size.y * 0.92 / h)
		var off := Vector2((size.x - w * s) * 0.5, size.y - d.h * D.T * s - 4)
		var p = P.new(self, fnt)
		p.set_base(Transform2D(0.0, Vector2(s, s), 0.0, off))
		p.building_body({"type": btype, "x": 0, "y": 0, "done": true, "prog": 1.0, "have": {}, "crop": 2}, 0.0, false)
		p.set_base(Transform2D.IDENTITY)

func _sb(bg: String, border: String, bw: int = 3, rad: int = 18, margin: int = 12, shadow: bool = true) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(bg)
	s.border_color = Color(border)
	s.set_border_width_all(bw)
	s.set_corner_radius_all(mini(rad, 7))
	s.set_content_margin_all(margin)
	s.anti_aliasing = true
	if shadow:
		s.shadow_color = Color(0.27, 0.16, 0.06, 0.45)
		s.shadow_offset = Vector2(0, 4)
		s.shadow_size = 1
	return s

func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = 26
	t.set_stylebox("panel", "PanelContainer", _sb(PAPER, EDGE))
	t.set_color("font_color", "Label", Color(INK))
	var bn := _sb(PAPER2, "7a5a36", 2, 16, 10, false)
	var bh := _sb("ead9b2", "5a3d22", 2, 16, 10, false)
	var bp := _sb("d4c095", "4a3220", 2, 16, 10, false)
	var bd := _sb("ddd3bd", "b8a684", 2, 16, 10, false)
	t.set_stylebox("normal", "Button", bn)
	t.set_stylebox("hover", "Button", bh)
	t.set_stylebox("pressed", "Button", bp)
	t.set_stylebox("disabled", "Button", bd)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(k, "Button", Color(INK))
	t.set_color("font_disabled_color", "Button", Color(INK, 0.45))
	t.set_type_variation("Accent", "Button")
	t.set_stylebox("normal", "Accent", _sb(ACCENT, GOLD, 3, 18, 12, true))
	t.set_stylebox("hover", "Accent", _sb("a3352a", GOLD, 3, 18, 12, true))
	t.set_stylebox("pressed", "Accent", _sb("6e2016", GOLD, 3, 18, 12, false))
	t.set_stylebox("disabled", "Accent", _sb("9a7a70", "a08a60", 3, 18, 12, false))
	t.set_stylebox("focus", "Accent", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(k, "Accent", Color("f6ead0"))
	t.set_type_variation("Toggle", "Button")
	t.set_stylebox("normal", "Toggle", _sb(LEATHER, "8a6a3a", 2, 14, 6, true))
	t.set_stylebox("hover", "Toggle", _sb("3d2d20", "a8844a", 2, 14, 6, true))
	t.set_stylebox("pressed", "Toggle", _sb(ACCENT, GOLD, 2, 14, 6, false))
	t.set_stylebox("hover_pressed", "Toggle", _sb(ACCENT, GOLD, 2, 14, 6, false))
	for k in ["font_color", "font_hover_color", "font_focus_color"]:
		t.set_color(k, "Toggle", Color(CHIPINK))
	t.set_stylebox("focus", "Toggle", StyleBoxEmpty.new())
	t.set_color("font_pressed_color", "Toggle", Color("f6ead0"))
	t.set_color("font_hover_pressed_color", "Toggle", Color("f6ead0"))
	var pb_bg := _sb("d8c69c", "d8c69c", 0, 3, 0, false)
	var pb_fg := _sb("6b7a3a", "6b7a3a", 0, 3, 0, false)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fg)
	var sc := StyleBoxEmpty.new()
	t.set_stylebox("scroll", "HScrollBar", sc)
	t.set_stylebox("grabber", "HScrollBar", _sb("a8844a", "a8844a", 0, 4, 0, false))
	t.set_stylebox("grabber_highlight", "HScrollBar", _sb("b8915a", "b8915a", 0, 4, 0, false))
	t.set_stylebox("grabber_pressed", "HScrollBar", _sb("a07a44", "a07a44", 0, 4, 0, false))
	return t

func _label(txt: String, size: int = 26, col: String = INK, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(col))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _ignore(c: Control) -> Control:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

# ------------------------------------------------ build
func _head(l: Label) -> Label:
	l.add_theme_font_override("font", head_font)
	return l

# ================= animation helpers
func _kill_meta_tween(c: Object, key: String) -> void:
	if not c.has_meta(key):
		return
	var old = c.get_meta(key)
	if old is Tween and old.is_valid():
		old.kill()

func _scale_to(c: Control, k: float, dur: float, bounce: bool = false) -> void:
	if not is_instance_valid(c):
		return
	_kill_meta_tween(c, "stw")
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2(k, k), dur).set_trans(Tween.TRANS_BACK if bounce else Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	c.set_meta("stw", tw)

func _juice(b: Button) -> void:
	if b.has_meta("juiced"):
		return
	b.set_meta("juiced", true)
	b.button_down.connect(func(): _scale_to(b, 0.93, 0.07))
	b.button_up.connect(func(): _scale_to(b, 1.0, 0.3, true))
	b.mouse_entered.connect(func():
		if not b.disabled:
			_scale_to(b, 1.035, 0.12))
	b.mouse_exited.connect(func(): _scale_to(b, 1.0, 0.15))

func _on_node_added(n: Node) -> void:
	if n is Button and is_ancestor_of(n):
		_juice(n)

## Pop a control in: fade + scale up with a little overshoot.
func _pop_in(c: Control, delay: float = 0.0, from: float = 0.82) -> void:
	if not is_instance_valid(c):
		return
	c.modulate.a = 0.0
	await get_tree().process_frame
	if not is_instance_valid(c):
		return
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(from, from)
	_kill_meta_tween(c, "stw")
	var tw := c.create_tween().set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, 0.22).set_delay(delay)
	tw.tween_property(c, "scale", Vector2.ONE, 0.42).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	c.set_meta("stw", tw)

## Children appear one after another.
func _cascade(box: Control, start: float = 0.12, step: float = 0.06) -> void:
	var i := 0
	for ch in box.get_children():
		if ch is Control and ch.visible:
			_pop_in(ch, start + i * step, 0.9)
			i += 1

func _typewriter(l: Label, cps: float = 55.0) -> void:
	l.visible_ratio = 0.0
	var dur := clampf(l.text.length() / cps, 0.25, 1.6)
	var tw := l.create_tween()
	tw.tween_property(l, "visible_ratio", 1.0, dur)

## Glowing "breathing" brightness loop (doesn't fight scale tweens).
func _glow_loop(c: CanvasItem, hi: float = 1.18, period: float = 1.4) -> Tween:
	var tw := c.create_tween().set_loops()
	tw.tween_property(c, "modulate", Color(hi, hi, hi * 0.95), period * 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(c, "modulate", Color.WHITE, period * 0.5).set_trans(Tween.TRANS_SINE)
	return tw

## A diagonal light sweep across a button, repeating.
func _add_shine(b: Control) -> void:
	b.clip_contents = true
	var sh := ColorRect.new()
	sh.color = Color(1, 1, 1, 0.28)
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh.size = Vector2(34, 220)
	sh.rotation = 0.35
	sh.position = Vector2(-120, -60)
	b.add_child(sh)
	var tw := sh.create_tween().set_loops()
	tw.tween_property(sh, "position:x", 760.0, 0.9).from(-120.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(1.6)

func _ribbon(b: Control, txt: String, col: String = "8e2a1e") -> void:
	var r := PanelContainer.new()
	r.add_theme_stylebox_override("panel", _sb(col, GOLD, 2, 4, 4, false))
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _head(_label(txt, 15, "f6e2a8"))
	r.add_child(l)
	r.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	r.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	r.offset_right = -8
	r.offset_top = 6
	b.add_child(r)
	var tw := r.create_tween().set_loops()
	tw.tween_property(r, "modulate", Color(1.25, 1.2, 1.1), 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(r, "modulate", Color.WHITE, 0.6).set_trans(Tween.TRANS_SINE)

## Floating "+5" / "-3" that drifts away from a HUD chip.
func _chip_delta(chip: Control, delta: int) -> void:
	var l := _label(("+%d" if delta > 0 else "%d") % delta, 24, "9fe07a" if delta > 0 else "ff8f6b")
	l.add_theme_color_override("font_outline_color", Color(0.12, 0.08, 0.04))
	l.add_theme_constant_override("outline_size", 6)
	root.add_child(l)
	l.position = chip.global_position + Vector2(chip.size.x - 14, 4)
	l.z_index = 5
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "position", l.position + Vector2(18, -16), 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.35)
	tw.chain().tween_callback(l.queue_free)

func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	font = load("res://assets/Alegreya.ttf")
	if font == null:
		font = ThemeDB.fallback_font
	head_font = load("res://assets/Cinzel.ttf")
	if head_font == null:
		head_font = font
	th = _make_theme()
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = th
	add_child(root)
	_compute_insets()
	_build_top()
	_build_bottom()
	_build_info()
	_build_toasts()
	_build_vbar()
	_build_hold()
	_build_modal()
	_build_title()
	get_viewport().size_changed.connect(_on_resize)

func _compute_insets() -> void:
	var safe := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	var vp := root.get_viewport_rect().size
	top_inset = 0.0
	bottom_inset = 0.0
	if win.y > 0 and safe.size.y > 0 and OS.has_feature("mobile"):
		var k := vp.y / float(win.y)
		top_inset = maxf(0.0, safe.position.y * k)
		bottom_inset = maxf(0.0, (win.y - safe.end.y) * k)

func _on_resize() -> void:
	_compute_insets()
	var top: Control = root.get_node_or_null("Top")
	if top:
		top.offset_top = 12 + top_inset
	var bottom: Control = root.get_node_or_null("Bottom")
	if bottom:
		bottom.offset_bottom = -14 - bottom_inset
	if info:
		info.offset_bottom = -120 - bottom_inset

func _chip(kind: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(LEATHER, "8a6a3a", 2, 6, 6, true))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(hb)
	var ic := IconRect.new()
	ic.kind = kind
	ic.fnt = font
	ic.custom_minimum_size = Vector2(32, 32)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)
	var l := _label("0", 26, CHIPINK)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(l)
	p.set_meta("icon", ic)
	p.set_meta("label", l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

func _build_top() -> void:
	var top := VBoxContainer.new()
	top.name = "Top"
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 12
	top.offset_right = -12
	top.offset_top = 12 + top_inset
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var row1 := HFlowContainer.new()
	row1.add_theme_constant_override("h_separation", 6)
	row1.add_theme_constant_override("v_separation", 6)
	row1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(row1)
	for k in ["wood", "stone", "plank", "brick", "food", "wheat", "flour", "meat", "gold", "dead"]:
		chips[k] = _chip("grave" if k == "dead" else k)
		row1.add_child(chips[k])
	chips.dead.visible = false
	chips.gold.mouse_filter = Control.MOUSE_FILTER_STOP
	chips.gold.gui_input.connect(func(e):
		if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
			show_shop())
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	row2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(row2)
	for k in ["pop", "mood", "day"]:
		chips[k] = _chip("sun" if k == "day" else k)
		row2.add_child(chips[k])
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row2.add_child(sp)
	for s in [[0, "II"], [1, "1x"], [2, "2x"], [4, "4x"]]:
		var b := Button.new()
		b.theme_type_variation = "Toggle"
		b.toggle_mode = true
		b.text = s[1]
		b.custom_minimum_size = Vector2(54, 56)
		b.add_theme_font_size_override("font_size", 24)
		b.focus_mode = Control.FOCUS_NONE
		var sv: int = s[0]
		b.pressed.connect(func(): game.set_speed(sv))
		row2.add_child(b)
		speed_btns[sv] = b
	var menu := Button.new()
	menu.theme_type_variation = "Toggle"
	menu.text = "Menu"
	menu.custom_minimum_size = Vector2(80, 56)
	menu.add_theme_font_size_override("font_size", 22)
	menu.focus_mode = Control.FOCUS_NONE
	menu.pressed.connect(func(): game._show_menu())
	row2.add_child(menu)
	# goal card
	quest_panel = PanelContainer.new()
	quest_panel.add_theme_stylebox_override("panel", _sb(PAPER, EDGE, 3, 18, 14, true))
	quest_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	quest_panel.custom_minimum_size = Vector2(420, 0)
	quest_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(quest_panel)
	var qv := VBoxContainer.new()
	qv.add_theme_constant_override("separation", 2)
	qv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_panel.add_child(qv)
	var qh := _head(_label("Royal decree", 18, "7a3a22"))
	qh.name = "QHead"
	qv.add_child(qh)
	quest_title = _label("", 26, INK, true)
	quest_title.custom_minimum_size = Vector2(392, 0)
	qv.add_child(quest_title)
	quest_hint = _label("", 20, "6b5440", true)
	quest_hint.custom_minimum_size = Vector2(392, 0)
	qv.add_child(quest_hint)
	req_box = VBoxContainer.new()
	req_box.add_theme_constant_override("separation", 0)
	req_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	qv.add_child(req_box)
	quest_bar = ProgressBar.new()
	quest_bar.show_percentage = false
	quest_bar.custom_minimum_size = Vector2(0, 12)
	quest_bar.max_value = 1.0
	quest_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	qv.add_child(quest_bar)

func _build_bottom() -> void:
	var bottom := VBoxContainer.new()
	bottom.name = "Bottom"
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 12
	bottom.offset_right = -12
	bottom.offset_bottom = -14 - bottom_inset
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 10)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)
	tray = PanelContainer.new()
	tray.visible = false
	bottom.add_child(tray)
	var sc := ScrollContainer.new()
	tray_scroll = sc
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(0, 330)
	tray.add_child(sc)
	tray_box = HBoxContainer.new()
	tray_box.add_theme_constant_override("separation", 10)
	sc.add_child(tray_box)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(row)
	build_btn = Button.new()
	build_btn.theme_type_variation = "Accent"
	build_btn.text = "Build"
	build_btn.custom_minimum_size = Vector2(240, 84)
	build_btn.add_theme_font_size_override("font_size", 32)
	build_btn.add_theme_font_override("font", head_font)
	build_btn.focus_mode = Control.FOCUS_NONE
	build_btn.pressed.connect(toggle_tray)
	row.add_child(build_btn)
	place_bar = PanelContainer.new()
	place_bar.visible = false
	row.add_child(place_bar)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 10)
	place_bar.add_child(ph)
	place_lbl = _label("", 22, INK, true)
	place_lbl.custom_minimum_size = Vector2(250, 0)
	place_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ph.add_child(place_lbl)
	var okb := Button.new()
	okb.theme_type_variation = "Accent"
	okb.text = "Place"
	okb.custom_minimum_size = Vector2(130, 72)
	okb.focus_mode = Control.FOCUS_NONE
	okb.pressed.connect(func(): game.confirm_place())
	ph.add_child(okb)
	var cb := Button.new()
	cb.text = "Cancel"
	cb.custom_minimum_size = Vector2(130, 72)
	cb.focus_mode = Control.FOCUS_NONE
	cb.pressed.connect(func(): game.stop_placing())
	ph.add_child(cb)

func build_tray() -> void:
	if tray_box == null or game == null or game.S.is_empty():
		return
	tray_sig = _lock_sig()
	for c in tray_box.get_children():
		c.queue_free()
	for t in Defs.BUILDABLE:
		var d: Dictionary = Defs.B[t]
		var locked: bool = game.is_locked(t)
		var b := Button.new()
		b.custom_minimum_size = Vector2(220, 300)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.button_down.connect(func(): press_scroll = tray_scroll.scroll_horizontal)
		b.modulate = Color(1, 1, 1, 0.6 if locked else 1.0)
		var bt: String = t
		b.pressed.connect(func(): _on_card(bt))
		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.offset_left = 10
		vb.offset_right = -10
		vb.offset_top = 8
		vb.offset_bottom = -8
		vb.add_theme_constant_override("separation", 4)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(vb)
		var pv := BuildingPreview.new()
		pv.btype = t
		pv.fnt = font
		pv.custom_minimum_size = Vector2(200, 120)
		pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(pv)
		vb.add_child(_head(_label(d.name, 22)))
		var cost := HFlowContainer.new()
		cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost.add_theme_constant_override("h_separation", 8)
		var tcost: Dictionary = game.cost_of(t)
		for k in tcost:
			var hb := HBoxContainer.new()
			hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hb.add_theme_constant_override("separation", 2)
			var ic := IconRect.new()
			ic.kind = k
			ic.fnt = font
			ic.custom_minimum_size = Vector2(24, 24)
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hb.add_child(ic)
			var enough: bool = int(game.S.res[k]) >= int(tcost[k])
			var cl := _label(str(tcost[k]), 22, INK if enough else "b9442f")
			cl.set_meta("res", k)
			cl.set_meta("need", int(tcost[k]))
			cl.add_to_group("cost_labels")
			hb.add_child(cl)
			cost.add_child(hb)
		vb.add_child(cost)
		var desc: String = "Needs a sawmill and a mason's yard first." if locked else d.desc
		if locked and t == "castle" and game.S.buildings.any(func(x): return x.type == "castle"):
			desc = "Already placed."
		var dl := _label(desc, 19, "6b5440", true)
		dl.custom_minimum_size = Vector2(196, 0)
		vb.add_child(dl)
		tray_box.add_child(b)

func _lock_sig() -> String:
	var sg := ""
	for t in Defs.BUILDABLE:
		sg += "1" if game.is_locked(t) else "0"
	return sg

func refresh_tray() -> void:
	if _lock_sig() != tray_sig:
		build_tray()
		return
	for cl in get_tree().get_nodes_in_group("cost_labels"):
		if not is_instance_valid(cl) or cl.is_queued_for_deletion():
			continue
		var enough: bool = int(game.S.res[cl.get_meta("res")]) >= int(cl.get_meta("need"))
		cl.add_theme_color_override("font_color", Color(INK if enough else "b9442f"))

func _on_card(t: String) -> void:
	if absi(tray_scroll.scroll_horizontal - press_scroll) > 12:
		return
	if game.is_locked(t):
		toast("Build a sawmill and a mason's yard first." if t == "castle" else "Locked.")
		return
	hide_tray()
	game.start_placing(t)

func toggle_tray() -> void:
	if tray.visible:
		hide_tray()
	else:
		build_tray()
		tray.visible = true
		close_info()

func hide_tray() -> void:
	tray.visible = false

func set_placing(on: bool, nm: String) -> void:
	build_btn.visible = not on
	place_bar.visible = on
	if on:
		place_lbl.text = "Drag to move the %s, then tap Place" % nm.to_lower()
		hide_tray()

func _build_info() -> void:
	info = PanelContainer.new()
	info.visible = false
	info.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	info.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	info.grow_vertical = Control.GROW_DIRECTION_BEGIN
	info.offset_right = -12
	info.offset_bottom = -120 - bottom_inset
	info.custom_minimum_size = Vector2(420, 0)
	root.add_child(info)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	info.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var t := _head(_label("", 26))
	t.name = "Title"
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var x := Button.new()
	x.text = "X"
	x.custom_minimum_size = Vector2(56, 56)
	x.focus_mode = Control.FOCUS_NONE
	x.pressed.connect(func():
		game.sel = {}
		close_info())
	head.add_child(x)
	info_box = VBoxContainer.new()
	info_box.add_theme_constant_override("separation", 2)
	vb.add_child(info_box)

func show_info(sel: Dictionary) -> void:
	var S: Dictionary = game.S
	var title := ""
	var lines: Array = []
	var cancel_b = null
	if sel.has("body"):
		var bd: Dictionary = sel.body
		if not S.bodies.has(bd):
			close_info()
			return
		title = str(bd.name)
		lines.append("Lies unburied. The village grieves every day the dead go unburied.")
		lines.append("~Drag a villager onto the body to bury them. A graveyard gives a proper burial.")
	elif sel.has("v"):
		var v: Dictionary = sel.v
		if not S.villagers.has(v):
			close_info()
			return
		var states := {"walk": "Walking", "work": "Working", "wait": "Taking a breather", "sleep": "Sleeping",
			"construct": "Building", "think": "Thinking", "held": "Being carried"}
		var st: String = states.get(v.state, "")
		if v.state == "work":
			var works := {"chop": "Chopping a tree", "mine": "Mining", "pick": "Picking berries", "fish": "Fishing",
				"plant": "Sowing", "tend": "Tending crops", "harvest": "Reaping", "craft": "Crafting", "dig": "Digging a grave", "lift": "Lifting the body"}
			st = works.get(v.work, st)
		title = v.name
		var agev := int(v.get("age", 25))
		var stage := "child" if game.is_child(v) else ("elder" if game.is_elder(v) else "")
		lines.append("Age %d%s" % [agev, (" (" + stage + ")") if stage != "" else ""] + ("" if int(v.get("partner", 0)) == 0 or game._villager_by_id(int(v.partner)) == null else ", married to %s" % game._villager_by_id(int(v.partner)).name))
		lines.append(Defs.JOBNAME.get(v.job.t, "Resting") + " - " + st)
		var rq = game.request_of(v)
		if rq != null:
			lines.append("Request: \"%s\" (+%d gold)" % [rq.text, int(rq.gold)])
		if float(v.get("inspired", 0.0)) > S.clock:
			lines.append("Inspired: working faster today.")
		if v.carry != null:
			if v.carry.type == "body":
				lines.append("Carrying %s to be buried" % str(v.carry.get("name", "the dead")))
			else:
				lines.append("Carrying %d %s" % [int(v.carry.n), Defs.RESNAME[v.carry.type]])
		if float(v.sick) > S.clock:
			lines.append("Has a cold, resting.")
		lines.append("~Drag them onto something to change jobs.")
	elif sel.has("b"):
		var b: Dictionary = sel.b
		if not S.buildings.has(b):
			close_info()
			return
		var d: Dictionary = Defs.B[b.type]
		title = d.name
		lines.append(d.desc)
		if not b.done:
			var parts: Array = []
			var bc: Dictionary = game.bcost(b)
			for k in bc:
				parts.append("%d/%d %s" % [int(b.have.get(k, 0)), int(bc[k]), Defs.RESNAME[k]])
			lines.append("Materials: " + ", ".join(parts))
			lines.append("Progress: %d%%" % int(round(float(b.get("prog", 0.0)) * 100)))
			lines.append("~Drag villagers onto the blueprint to build it.")
			cancel_b = b
		else:
			if d.has("craft") or d.get("farm", false) or d.get("guard", false):
				lines.append(("Knights: %d/%d" if d.get("guard", false) else "Workers: %d/%d") % [game.workers_at(b), int(d.max)])
			if b.type == "graveyard":
				lines.append("%d laid to rest here." % int(b.get("graves", 0)))
			if b.type == "dock":
				var tr: Dictionary = S.trader
				if tr.present:
					lines.append("A trader is moored here! Tap the dock to trade.")
				else:
					var wait_d: float = maxf(0.0, float(tr.next) - S.clock) / game.DAY
					lines.append("Next trader expected in about %d day%s." % [maxi(1, int(ceil(wait_d))), "" if ceil(wait_d) <= 1 else "s"])
			if d.get("farm", false):
				var crop := int(b.get("crop", 0))
				lines.append("Field: " + ["Empty, needs planting", "Growing %d%%" % int(float(b.get("grow", 0.0)) * 100), "Ready to harvest!"][crop])
			if d.has("cap"):
				lines.append("Room for %d villagers." % int(d.cap))
	elif sel.has("deer"):
		var dr: Dictionary = sel.deer
		if not S.get("deer", []).has(dr):
			close_info()
			return
		title = "Red stag" if dr.get("buck", false) else "Red deer"
		lines.append("Grazing in the wilds. Skittish: it bolts if villagers wander too close.")
		lines.append("A hunt brings home 3 venison. Smoke it into jerky at a smokehouse.")
		lines.append("~Drag a villager onto the deer to make them a hunter.")
	elif sel.has("n"):
		var n: Dictionary = sel.n
		if not game.NODES.has(n.id):
			close_info()
			return
		match n.type:
			"tree":
				title = "Oak tree" if n.v < 0.62 else "Pine tree"
				if int(n.stage) == 2:
					lines.append("%d chops of wood left" % int(n.amt))
				elif int(n.stage) == 1:
					lines.append("Sapling, fully grown in %ds" % int(ceil(n.regrow)))
				else:
					lines.append("Stump, sprouts in %ds" % int(ceil(n.regrow)))
			"rock":
				title = "Rock"
				lines.append("%d stone left. Rocks don't grow back." % int(n.amt))
			_:
				title = "Berry bush"
				lines.append("%d/%d berries. Regrows over time." % [int(n.amt), int(n.max)])
	else:
		close_info()
		return
	var key := title + "|" + "|".join(lines) + ("|c" if cancel_b != null else "")
	var struct := "%s|%d|%s|%d|%s" % [title, lines.size(), str(cancel_b != null), cancel_b.id if cancel_b != null else 0, str(sel.has("b") and sel.b.type == "dock" and S.trader.present)]
	info.visible = true
	if key == info_key:
		return
	info_key = key
	(info.find_child("Title", true, false) as Label).text = title
	if struct == info_struct:
		var kids := info_box.get_children()
		for i in lines.size():
			var s0: String = lines[i]
			if i < kids.size() and kids[i] is Label:
				(kids[i] as Label).text = s0.substr(1) if s0.begins_with("~") else s0
		return
	info_struct = struct
	for c in info_box.get_children():
		info_box.remove_child(c)
		c.queue_free()
	for ln in lines:
		var s: String = ln
		var small := s.begins_with("~")
		var l := _label(s.substr(1) if small else s, 20 if small else 23, "7a5a3a" if small else INK, true)
		l.custom_minimum_size = Vector2(390, 0)
		info_box.add_child(l)
	if cancel_b != null and cancel_b.type != "castle":
		var ib := Button.new()
		ib.text = "Finish now (%s)" % ("free" if game.shop.no_ads() else "watch an ad")
		ib.focus_mode = Control.FOCUS_NONE
		ib.add_theme_font_size_override("font_size", 22)
		ib.theme_type_variation = "Accent"
		var ibb: Dictionary = cancel_b
		ib.pressed.connect(func(): game.instant_build(ibb))
		info_box.add_child(ib)
	if sel.has("b") and sel.b.type == "dock" and sel.b.done and not S.trader.present:
		var tb := Button.new()
		tb.text = "Signal a trader now (%s)" % ("free" if game.shop.no_ads() else "watch an ad")
		tb.focus_mode = Control.FOCUS_NONE
		tb.theme_type_variation = "Accent"
		tb.add_theme_font_size_override("font_size", 22)
		tb.pressed.connect(func():
			close_info()
			game.sel = {}
			game.summon_trader())
		info_box.add_child(tb)
	if cancel_b != null:
		var cb := Button.new()
		cb.text = "Cancel blueprint"
		cb.focus_mode = Control.FOCUS_NONE
		cb.add_theme_stylebox_override("normal", _sb("fbe1d9", "b9442f", 3, 14, 8, false))
		cb.add_theme_font_size_override("font_size", 22)
		var bb: Dictionary = cancel_b
		cb.pressed.connect(func(): game.cancel_blueprint(bb))
		info_box.add_child(cb)

# ---------------- villager info bar (tap a villager; doesn't interrupt them)
class JobIcon extends Control:
	var game
	var v = null
	func _draw() -> void:
		if v == null or game == null:
			return
		var P = load("res://scripts/painter.gd")
		var pt = P.new(self, null)
		game._job_badge(pt, size * 0.5, v, false)

func _build_vbar() -> void:
	vbar = PanelContainer.new()
	vbar.visible = false
	vbar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	vbar.offset_left = 10
	vbar.offset_right = -10
	vbar.offset_bottom = -118 - bottom_inset
	vbar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(vbar)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	vbar.add_child(hb)
	vbar_icon = JobIcon.new()
	vbar_icon.game = game
	vbar_icon.custom_minimum_size = Vector2(62, 62)
	vbar_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(vbar_icon)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 2)
	hb.add_child(mid)
	vbar_name = _head(_label("", 24))
	mid.add_child(vbar_name)
	vbar_job = _label("", 20, "6b4a2a")
	mid.add_child(vbar_job)
	vbar_act = _label("", 22, INK, true)
	vbar_act.custom_minimum_size = Vector2(300, 0)
	mid.add_child(vbar_act)
	vbar_prog = ProgressBar.new()
	vbar_prog.show_percentage = false
	vbar_prog.max_value = 1.0
	vbar_prog.custom_minimum_size = Vector2(0, 10)
	mid.add_child(vbar_prog)
	vbar_extra = _label("", 19, "6b5440", true)
	vbar_extra.custom_minimum_size = Vector2(300, 0)
	mid.add_child(vbar_extra)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 6)
	hb.add_child(side)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	side.add_child(nav)
	for d in [[-1, "<"], [1, ">"]]:
		var b := Button.new()
		b.text = d[1]
		b.custom_minimum_size = Vector2(56, 56)
		b.focus_mode = Control.FOCUS_NONE
		var st: int = d[0]
		b.pressed.connect(func(): game.cycle_villager(st))
		nav.add_child(b)
	var x := Button.new()
	x.text = "X"
	x.custom_minimum_size = Vector2(56, 56)
	x.focus_mode = Control.FOCUS_NONE
	x.pressed.connect(func():
		game.sel = {}
		game.follow_v = null
		close_vbar())
	nav.add_child(x)
	vbar_follow = Button.new()
	vbar_follow.text = "Follow"
	vbar_follow.toggle_mode = true
	vbar_follow.theme_type_variation = "Toggle"
	vbar_follow.custom_minimum_size = Vector2(180, 52)
	vbar_follow.focus_mode = Control.FOCUS_NONE
	vbar_follow.pressed.connect(func():
		if vbar_v != null:
			game.toggle_follow(vbar_v))
	side.add_child(vbar_follow)

func show_vbar(v: Dictionary) -> void:
	hide_tray()
	var was_open := vbar.visible
	vbar_v = v
	vbar_icon.v = v
	vbar.visible = true
	update_vbar()
	if not was_open:
		_pop_in(vbar, 0.0, 0.92)

func close_vbar() -> void:
	if vbar != null:
		vbar.visible = false
	vbar_v = null

func update_vbar() -> void:
	if vbar == null or not vbar.visible:
		return
	var v = vbar_v
	if v == null or not game.S.villagers.has(v):
		close_vbar()
		return
	var S: Dictionary = game.S
	var agev := int(v.get("age", 25))
	var stage := " (child)" if game.is_child(v) else (" (elder)" if game.is_elder(v) else "")
	vbar_name.text = "%s, %d%s" % [v.name, agev, stage]
	var jt: String = v.job.t
	vbar_job.text = Defs.JOBNAME.get(jt, "Resting")
	var act: Dictionary = game.activity_of(v)
	vbar_act.text = act.text
	vbar_prog.visible = float(act.p) >= 0.0
	if vbar_prog.visible:
		vbar_prog.value = float(act.p)
	var extra: Array = []
	var cr = v.carry
	if cr != null and cr.type != "body":
		extra.append("Carrying %d %s" % [int(cr.n), Defs.RESNAME.get(cr.type, cr.type)])
	var pid := int(v.get("partner", 0))
	if pid != 0 and game._villager_by_id(pid) != null:
		extra.append("Married to %s" % game._villager_by_id(pid).name)
	if float(v.get("inspired", 0.0)) > S.clock:
		extra.append("Inspired: working faster")
	if float(v.get("sick", 0.0)) > S.clock:
		extra.append("Sick in bed")
	var rq = game.request_of(v)
	if rq != null:
		extra.append("Wants: %s (+%d gold)" % [rq.text, int(rq.gold)])
	if extra.is_empty():
		extra.append("Drag them onto something to give a new job.")
	vbar_extra.text = "  ·  ".join(extra)
	vbar_follow.set_pressed_no_signal(game.follow_v == v)
	vbar_icon.queue_redraw()

func close_info() -> void:
	if info:
		info.visible = false
	info_key = ""
	info_struct = ""

func _build_toasts() -> void:
	toasts = VBoxContainer.new()
	toasts.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toasts.offset_top = 380
	toasts.offset_left = -320
	toasts.offset_right = 320
	toasts.alignment = BoxContainer.ALIGNMENT_BEGIN
	toasts.add_theme_constant_override("separation", 8)
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toasts)

func toast(msg: String, kind: String = "") -> void:
	if toasts == null:
		return
	var p := PanelContainer.new()
	var bg := PAPER
	var bd := EDGE
	if kind == "bad":
		bg = "fbe1d9"
		bd = "b9442f"
	elif kind == "good":
		bg = "e6f4d3"
		bd = "3f7a2b"
	p.add_theme_stylebox_override("panel", _sb(bg, bd, 3, 16, 10, true))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var l := _label(msg, 20, INK, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(minf(560.0, font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 8.0), 0)
	p.add_child(l)
	toasts.add_child(p)
	while toasts.get_child_count() > 2:
		var f := toasts.get_child(0)
		toasts.remove_child(f)
		f.queue_free()
	_pop_in(p, 0.0, 0.7)
	var tw := p.create_tween()
	tw.tween_interval(3.25)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)

func _build_hold() -> void:
	hold_panel = PanelContainer.new()
	hold_panel.visible = false
	hold_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hold_panel)
	hold_lbl = _label("", 26)
	hold_panel.add_child(hold_lbl)

func hold_label(show: bool, txt: String, pos: Vector2, ok: bool) -> void:
	if hold_panel == null:
		return
	hold_panel.visible = show
	if not show:
		return
	if hold_lbl.text != txt:
		hold_lbl.text = txt
		hold_panel.reset_size()
	if hold_ok_sb == null:
		hold_ok_sb = _sb("fff5df", EDGE, 3, 18, 10, true)
		hold_bad_sb = _sb("fbe1d9", "b9442f", 3, 18, 10, true)
		hold_panel.add_theme_stylebox_override("panel", hold_ok_sb)
	if ok != hold_ok:
		hold_ok = ok
		hold_panel.add_theme_stylebox_override("panel", hold_ok_sb if ok else hold_bad_sb)
	var sz := hold_panel.get_combined_minimum_size()
	var vp := root.get_viewport_rect().size
	hold_panel.position = Vector2(clampf(pos.x - sz.x * 0.5, 8, vp.x - sz.x - 8), clampf(pos.y - 190, 8, vp.y - sz.y - 8))

# ------------------------------------------------ modal (events / win)
func _build_modal() -> void:
	modal_root = Control.new()
	modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_root.visible = false
	modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(modal_root)
	var dim := ColorRect.new()
	dim.color = Color(0.12, 0.08, 0.04, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_root.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _sb(PAPER, EDGE, 4, 22, 0, true))
	card.custom_minimum_size = Vector2(620, 0)
	center.add_child(card)
	ev_card = card
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)
	ev_art = ArtRect.new()
	ev_art.fnt = font
	ev_art.custom_minimum_size = Vector2(0, 150)
	vb.add_child(ev_art)
	var inner := MarginContainer.new()
	for side in ["left", "right", "bottom"]:
		inner.add_theme_constant_override("margin_" + side, 28)
	vb.add_child(inner)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 12)
	inner.add_child(iv)
	ev_title = _head(_label("", 34, "4a2412", true))
	ev_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	iv.add_child(ev_title)
	ev_text = _label("", 27, INK, true)
	ev_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev_text.custom_minimum_size = Vector2(560, 0)
	iv.add_child(ev_text)
	ev_btns = VBoxContainer.new()
	ev_btns.add_theme_constant_override("separation", 10)
	iv.add_child(ev_btns)

func _choice_button(t: String, sub: String, enabled: bool, accent: bool = false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 92 if sub != "" else 78)
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = not enabled
	if accent:
		b.theme_type_variation = "Accent"
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 0)
	b.add_child(vb)
	var l := _label(t, 28, "ffffff" if accent else INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.modulate.a = 1.0 if enabled else 0.5
	vb.add_child(l)
	if sub != "":
		var s := _label(sub + ("" if enabled else " (not enough)"), 20, "ecd9b4" if accent else "6b5440")
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s.modulate.a = 1.0 if enabled else 0.6
		vb.add_child(s)
	return b

func show_event(e: Dictionary) -> void:
	close_info()
	hide_tray()
	ev_art.kind = e.icon
	ev_art.bg = Color(e.hue)
	ev_art.queue_redraw()
	ev_title.text = e.title
	ev_text.text = e.text
	for c in ev_btns.get_children():
		c.queue_free()
	for i in e.ch.size():
		var ch: Dictionary = e.ch[i]
		var b := _choice_button(ch.t, ch.s, game.choice_ok(e.id, i))
		var idx: int = i
		b.pressed.connect(func(): _on_choice(e, idx))
		ev_btns.add_child(b)
	modal_root.visible = true
	_pop_in(ev_card)
	_typewriter(ev_text)
	_cascade(ev_btns, 0.3, 0.08)

func _on_choice(e: Dictionary, i: int) -> void:
	if not game.choice_ok(e.id, i):
		return
	var out: String = game.event_outcome(e, i)
	ev_text.text = out
	_typewriter(ev_text)
	_scale_to(ev_card, 1.03, 0.1)
	get_tree().create_timer(0.12).timeout.connect(func(): _scale_to(ev_card, 1.0, 0.3, true))
	for c in ev_btns.get_children():
		c.queue_free()
	var ok := _choice_button("OK", "", true, true)
	ok.pressed.connect(_close_modal)
	ev_btns.add_child(ok)

func _close_modal() -> void:
	modal_root.visible = false
	game.close_modal()

func _modal_card(art: String, bg: String, title: String, text: String) -> void:
	close_info()
	hide_tray()
	ev_art.kind = art
	ev_art.bg = Color(bg)
	ev_art.queue_redraw()
	ev_title.text = title
	ev_text.text = text
	for c in ev_btns.get_children():
		ev_btns.remove_child(c)
		c.queue_free()
	modal_root.visible = true
	_pop_in(ev_card)
	_typewriter(ev_text, 80.0)
	_cascade.call_deferred(ev_btns, 0.25, 0.07)

func show_land_claimed(land: String, day: int, pop: int, deaths: int) -> void:
	_modal_card("crown", "d8c79c", "%s is claimed for the Crown!" % land,
		"The keep stands on day %d. %d villagers live here%s. A new colony is founded. The King bids you sail on to harsher lands." % [day, pop, (", and %d lie buried" % deaths) if deaths > 0 else ""])
	var go := _choice_button("Sail to the next land", "Take 5 settlers. Fewer trees, thinner soil", true, true)
	_add_shine(go)
	go.pressed.connect(func():
		modal_root.visible = false
		game.next_land())
	ev_btns.add_child(go)
	var stay := _choice_button("Stay a while longer", "You can sail later from the menu", true)
	stay.pressed.connect(_close_modal)
	ev_btns.add_child(stay)

func _build_trade() -> void:
	trade_root = Control.new()
	trade_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	trade_root.visible = false
	trade_root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(trade_root)
	var dim := ColorRect.new()
	dim.color = Color(0.12, 0.08, 0.04, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	trade_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	trade_root.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _sb(PAPER, EDGE, 4, 8, 24, true))
	card.custom_minimum_size = Vector2(640, 0)
	center.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)
	var art := ArtRect.new()
	art.fnt = font
	art.kind = "ship"
	art.bg = Color("b9c6cf")
	art.custom_minimum_size = Vector2(0, 110)
	vb.add_child(art)
	var t := _head(_label("The trader's cog", 32, "4a2412"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	trade_msg = _label("", 22, "5a3d22", true)
	trade_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trade_msg.custom_minimum_size = Vector2(580, 0)
	vb.add_child(trade_msg)
	trade_rows = VBoxContainer.new()
	trade_rows.add_theme_constant_override("separation", 8)
	vb.add_child(trade_rows)
	var close := _choice_button("Done trading", "", true, true)
	close.pressed.connect(func(): trade_closed())
	vb.add_child(close)

func show_trade() -> void:
	if trade_root == null:
		_build_trade()
	close_info()
	hide_tray()
	game.modal = true
	game.cancel_drag()
	trade_msg.text = "Sell your goods for gold, or buy what you lack. 5 of each per trade."
	_render_trade()
	trade_root.visible = true

func _render_trade() -> void:
	for c in trade_rows.get_children():
		trade_rows.remove_child(c)
		c.queue_free()
	var S: Dictionary = game.S
	var pr: Dictionary = S.trader.get("prices", {})
	for k in ["wood", "stone", "food", "plank", "brick"]:
		if not pr.has(k):
			continue
		var p: Array = pr[k]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var ic := IconRect.new()
		ic.kind = k
		ic.fnt = font
		ic.custom_minimum_size = Vector2(40, 40)
		row.add_child(ic)
		var nm := _label("%s (%d)" % [Defs.RESNAME[k].capitalize(), int(S.res[k])], 22)
		nm.custom_minimum_size = Vector2(170, 0)
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(nm)
		var sell := Button.new()
		sell.text = "Sell 5: +%d gold" % int(p[0])
		sell.custom_minimum_size = Vector2(190, 64)
		sell.focus_mode = Control.FOCUS_NONE
		sell.disabled = int(S.res[k]) < 5
		var kk: String = k
		sell.pressed.connect(func(): _do_trade("sell", kk))
		row.add_child(sell)
		var buy := Button.new()
		buy.text = "Buy 5: %d gold" % int(p[1])
		buy.custom_minimum_size = Vector2(190, 64)
		buy.focus_mode = Control.FOCUS_NONE
		buy.disabled = int(S.res.gold) < int(p[1])
		buy.pressed.connect(func(): _do_trade("buy", kk))
		row.add_child(buy)
		trade_rows.add_child(row)
	var cost: int = game.settlers_cost()
	var hire := _choice_button("Buy passage for 2 settlers: %d gold" % cost, "They step off the ship and join the village", int(S.res.gold) >= cost)
	hire.pressed.connect(func(): _do_trade("settlers", ""))
	trade_rows.add_child(hire)
	var gl := _label("Your gold: %d" % int(S.res.gold), 24, "6b4a12")
	gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trade_rows.add_child(gl)

func _do_trade(kind: String, res: String) -> void:
	var err: String = game.trade(kind, res, 5)
	trade_msg.text = err if err != "" else ("Settlers welcomed!" if kind == "settlers" else "A fair deal.")
	_render_trade()

func trade_closed() -> void:
	if trade_root != null and trade_root.visible:
		trade_root.visible = false
		game.modal = false

func _close_plain() -> void:
	modal_root.visible = false
	game.modal = false

func _close_queue() -> void:
	modal_root.visible = false
	game.next_popup()

func _fmt_time(secs: float) -> String:
	var m := int(secs / 60.0)
	if m >= 60:
		return "%dh %02dm" % [m / 60, m % 60]
	return "%d min" % maxi(1, m)

func show_speed_offer(_s: int) -> void:
	game.modal = true
	game.cancel_drag()
	_modal_card("hourglass", "d9c7a0", "Speed up time",
		"Fast speed (2x and 4x) is a royal privilege. Unlock it for a while, or for good.")
	var adb := _choice_button("Watch an ad", "%d minutes of 2x and 4x speed" % game.shop.BOOST_MINUTES, true, true)
	_add_shine(adb)
	adb.pressed.connect(func():
		_close_plain()
		game.shop.show_rewarded("speed", func(ok):
			if ok:
				game.shop.add_boost(game.shop.BOOST_MINUTES)
				game.set_speed(2)
				toast("Fast speed unlocked for %d minutes!" % game.shop.BOOST_MINUTES, "good")))
	ev_btns.add_child(adb)
	var p: Dictionary = game.shop.PRODUCTS.hv_hourglass
	var buy := _choice_button("%s: %s" % [p.title, p.price], p.desc, true)
	buy.pressed.connect(func(): _buy("hv_hourglass", func():
		game.set_speed(2)))
	ev_btns.add_child(buy)
	var no := _choice_button("Not now", "", true)
	no.pressed.connect(_close_plain)
	ev_btns.add_child(no)

func _buy(id: String, after: Callable = Callable()) -> void:
	game.shop.purchase(id, func(ok):
		if ok:
			_close_plain()
			toast("Thank you! %s is yours." % game.shop.PRODUCTS[id].title, "good")
			if after.is_valid():
				after.call()
		else:
			toast("Purchase didn't go through.", "bad"))

func show_shop() -> void:
	if game.S.is_empty():
		return
	game.modal = true
	game.cancel_drag()
	close_info()
	hide_tray()
	var boost: float = game.shop.boost_left()
	var status := ""
	if game.shop.owns("hv_hourglass"):
		status = "You own the Royal Hourglass: fast speed forever."
	elif boost > 0.0:
		status = "Fast speed boost: %s left." % _fmt_time(boost)
	_modal_card("crown", "d8c79c", "The Royal Treasury", status if status != "" else "Gold, speed and comforts for your colonies.")
	var P: Dictionary = game.shop.PRODUCTS
	for id in ["hv_starter", "hv_hourglass", "hv_noads", "hv_gold_s", "hv_gold_m", "hv_gold_l"]:
		var p: Dictionary = P[id]
		if p.kind != "gold" and game.shop.owns(id):
			continue
		var b := _choice_button("%s  ·  %s" % [p.title, p.price], p.desc, true, id == "hv_starter")
		match id:
			"hv_starter":
				_ribbon(b, "One time only", "6e2016")
				_add_shine(b)
				_glow_loop(b, 1.15, 1.6)
			"hv_hourglass":
				_ribbon(b, "Most popular")
			"hv_gold_l":
				_ribbon(b, "Best value", "3f6a2a")
				_add_shine(b)
			"hv_gold_m":
				_ribbon(b, "+20% gold", "7a5a1e")
		var pid: String = id
		b.pressed.connect(func(): _buy(pid))
		ev_btns.add_child(b)
	if not game.shop.owns("hv_hourglass"):
		var adb := _choice_button("Free: watch an ad", "%d minutes of fast speed" % game.shop.BOOST_MINUTES, true)
		adb.pressed.connect(func():
			_close_plain()
			game.shop.show_rewarded("speed", func(ok):
				if ok:
					game.shop.add_boost(game.shop.BOOST_MINUTES)
					toast("Fast speed unlocked for %d minutes!" % game.shop.BOOST_MINUTES, "good")))
		ev_btns.add_child(adb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var rs := Button.new()
	rs.text = "Restore purchases"
	rs.custom_minimum_size = Vector2(0, 64)
	rs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rs.focus_mode = Control.FOCUS_NONE
	rs.pressed.connect(func(): game.shop.restore_purchases(func(ok): toast("Purchases restored." if ok else "Couldn't reach the store.")))
	row.add_child(rs)
	var cl := Button.new()
	cl.text = "Close"
	cl.custom_minimum_size = Vector2(0, 64)
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cl.focus_mode = Control.FOCUS_NONE
	cl.pressed.connect(_close_plain)
	row.add_child(cl)
	ev_btns.add_child(row)

func show_daily() -> void:
	var day: int = game.shop.daily_day()
	var r: Dictionary = game.shop.DAILY[day]
	var cal := ""
	for i in 7:
		cal += ("[%d]" if i == day else " %d ") % (i + 1)
	_modal_card("chest", "e2cf9a", "Daily tribute: day %d of 7" % (day + 1),
		"Come back every day to keep your streak.  %s\nToday: %s" % [cal, game.shop.reward_text(r)])
	var dbl := _choice_button("Double it", "Watch an ad" if not game.shop.no_ads() else "Free with No Ads", true, true)
	_add_shine(dbl)
	_ribbon(dbl, "x2")
	dbl.pressed.connect(func():
		modal_root.visible = false
		game.shop.show_rewarded("daily_double", func(ok):
			var got: Dictionary = game.shop.claim_daily(ok)
			toast("Collected: " + game.shop.reward_text(got), "good")
			_show_tasks()))
	ev_btns.add_child(dbl)
	var take := _choice_button("Collect", "", true)
	take.pressed.connect(func():
		var got: Dictionary = game.shop.claim_daily(false)
		toast("Collected: " + game.shop.reward_text(got), "good")
		_show_tasks())
	ev_btns.add_child(take)

func _show_tasks() -> void:
	game.shop.ensure_tasks()
	var lines: Array = []
	for t in game.shop.data.tasks:
		lines.append(("[done] " if t.done else "• ") + "%s  (%d/%d)  +%d gold" % [t.label, game.shop.task_progress(t), int(t.need), int(t.gold)])
	_modal_card("scroll", "e6d8b4", "Today's tasks", "\n".join(lines) + "\n\nNew tasks every day.")
	var ok := _choice_button("To work!", "", true, true)
	ok.pressed.connect(_close_queue)
	ev_btns.add_child(ok)

func show_tasks_menu() -> void:
	title_root.visible = false
	game.modal = true
	game.popup_queue.clear()
	_show_tasks()

func show_offline(earn: Dictionary, secs: float) -> void:
	var parts: Array = []
	for k in earn:
		parts.append("%d %s" % [int(earn[k]), Defs.RESNAME.get(k, k)])
	_modal_card("cart", "d6c7a3", "While you were away",
		"You were gone %s. Your villagers kept working and gathered:\n%s" % [_fmt_time(minf(secs, game.shop.OFFLINE_CAP_H * 3600.0)), ", ".join(parts)])
	var dbl := _choice_button("Double it", "Watch an ad" if not game.shop.no_ads() else "Free with No Ads", true, true)
	_add_shine(dbl)
	_ribbon(dbl, "x2")
	dbl.pressed.connect(func():
		modal_root.visible = false
		game.shop.show_rewarded("offline_double", func(ok):
			game.collect_offline(earn, ok)
			game.next_popup()))
	ev_btns.add_child(dbl)
	var take := _choice_button("Collect", "", true)
	take.pressed.connect(func():
		game.collect_offline(earn, false)
		_close_queue())
	ev_btns.add_child(take)

func show_colony_lost(land: String) -> void:
	_modal_card("skull", "b8b0a4", "The colony of %s has fallen" % land,
		"The last of your settlers is gone. The King will send another ship, but this land must be tamed anew.")
	var go := _choice_button("Send new settlers", "Start this land over on a fresh map", true, true)
	go.pressed.connect(func():
		modal_root.visible = false
		game.retry_land())
	ev_btns.add_child(go)

func show_new_land(land: String, lvl: int, biome: String) -> void:
	var hard := ["", "The forests here are thinner than at home.", "Little grows here. Stone and wood are scarce.", "Hard land. Every tree and bramble counts."]
	_modal_card("ship", "b9c6cf", "Land %d: %s" % [lvl + 1, land],
		"Your ships make landfall on %s %s. %s Raise a castle to claim it." % ["an" if biome[0] in "aeiou" else "a", biome, hard[mini(lvl, 3)]])
	var ok := _choice_button("Make camp", "", true, true)
	ok.pressed.connect(_close_modal)
	ev_btns.add_child(ok)

func show_win(day: int, pop: int) -> void:
	ev_art.kind = "win"
	ev_art.bg = Color("cfe3f7")
	ev_art.queue_redraw()
	ev_title.text = "Your kingdom is complete!"
	ev_text.text = "The castle stands tall on day %d with %d happy villagers. Keep playing as long as you like." % [day, pop]
	for c in ev_btns.get_children():
		c.queue_free()
	var ok := _choice_button("Keep playing", "", true, true)
	ok.pressed.connect(_close_modal)
	ev_btns.add_child(ok)
	modal_root.visible = true

# ------------------------------------------------ title
func _build_title() -> void:
	title_root = Control.new()
	title_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_root.visible = false
	title_root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(title_root)
	var dim := ColorRect.new()
	dim.color = Color(0.12, 0.08, 0.04, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_root.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _sb(PAPER, EDGE, 4, 26, 30, true))
	card.custom_minimum_size = Vector2(640, 0)
	center.add_child(card)
	title_card = card
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)
	var t := _head(_label("Thornholt", 72, "4a2412"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var s := _head(_label("Chronicles of the Colonies", 26, "7a3a22"))
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(s)
	var story := _label("By order of the King, you are to settle the wild lands beyond the sea. Raise a castle in each land to claim it for the Crown, then sail on. Each land is harsher than the last.", 24, INK, true)
	story.custom_minimum_size = Vector2(570, 0)
	story.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(story)
	for line in ["Press and drag a villager onto a tree, rock, bramble or the water to give them work.",
			"Tap Build, place a blueprint, then drag villagers onto it.",
			"Everyone eats at dawn. Without food, the weak die, and the dead must be buried.",
			"Felled trees never grow back, so plan your forests. Drag to look around, pinch to zoom."]:
		var l := _label("•  " + line, 22, INK, true)
		l.custom_minimum_size = Vector2(570, 0)
		vb.add_child(l)
	var chron := _label("", 21, "5a3d22", true)
	chron.name = "Chronicle"
	chron.custom_minimum_size = Vector2(570, 0)
	vb.add_child(chron)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	vb.add_child(gap)
	cont_btn = _choice_button("Continue village", "", true, true)
	cont_btn.pressed.connect(func():
		title_root.visible = false
		game.continue_game())
	vb.add_child(cont_btn)
	var tre := _choice_button("Royal Treasury", "Speed, gold and no ads", true)
	tre.pressed.connect(func():
		title_root.visible = false
		show_shop())
	vb.add_child(tre)
	tasks_btn = _choice_button("Today's tasks", "", true)
	tasks_btn.pressed.connect(show_tasks_menu)
	vb.add_child(tasks_btn)
	sail_btn = _choice_button("Sail to the next land", "", true, true)
	sail_btn.pressed.connect(func():
		title_root.visible = false
		game.next_land())
	vb.add_child(sail_btn)
	new_btn = _choice_button("Start a new village", "", true, false)
	new_btn.pressed.connect(_on_new)
	vb.add_child(new_btn)

func _set_btn_text(b: Button, txt: String) -> void:
	var l: Label = b.get_child(0).get_child(0)
	l.text = txt

func show_title(has_save: bool) -> void:
	close_info()
	hide_tray()
	cont_btn.visible = has_save
	new_btn.set_meta("confirm", false)
	new_btn.set_meta("fresh", not has_save)
	_set_btn_text(new_btn, "Begin a new campaign" if has_save else "Set sail for Greenmere")
	var S: Dictionary = game.S
	_set_btn_text(cont_btn, "Continue in %s" % str(S.get("land_name", "your land")) if not S.is_empty() else "Continue")
	sail_btn.visible = has_save and not S.is_empty() and S.get("won", false)
	var chron: Label = title_root.find_child("Chronicle", true, false)
	var lines: Array = []
	if not S.is_empty():
		for e in S.get("chronicle", []):
			lines.append("%s: claimed on day %d, %d villagers, %d dead" % [e.name, int(e.days), int(e.pop), int(e.deaths)])
	chron.text = ("Colonies founded:\n" + "\n".join(lines)) if lines.size() > 0 else ""
	chron.visible = lines.size() > 0
	title_root.visible = true
	_pop_in(title_card, 0.0, 0.9)
	var vb: Control = title_card.get_child(0)
	_cascade(vb, 0.15, 0.05)
	var tl: Label = vb.get_child(0)
	if title_glow == null or not title_glow.is_valid():
		title_glow = tl.create_tween().set_loops()
		title_glow.tween_property(tl, "modulate", Color(1.35, 1.12, 0.85), 1.6).set_trans(Tween.TRANS_SINE)
		title_glow.tween_property(tl, "modulate", Color.WHITE, 1.6).set_trans(Tween.TRANS_SINE)

func _on_new() -> void:
	if new_btn.get_meta("fresh", false):
		# the village behind the title is already a fresh one
		title_root.visible = false
		game.modal = false
		game.save_game()
		game.after_title()
		return
	if not new_btn.get_meta("confirm", false):
		new_btn.set_meta("confirm", true)
		_set_btn_text(new_btn, "Tap again: this erases your campaign")
		return
	title_root.visible = false
	game.start_new_game()

# ------------------------------------------------ HUD
func set_speed_pressed(s: int) -> void:
	for k in speed_btns:
		speed_btns[k].set_pressed_no_signal(k == s)

func _set_chip(k: String, txt: String, low: bool = false, icon_kind: String = "") -> void:
	var p: PanelContainer = chips[k]
	var l: Label = p.get_meta("label")
	l.text = txt
	l.add_theme_color_override("font_color", Color("ff8f6b") if low else Color(CHIPINK))
	if icon_kind != "":
		var ic = p.get_meta("icon")
		if ic.kind != icon_kind:
			ic.kind = icon_kind
			ic.queue_redraw()

func _res_chip(k: String, val: int, low: bool = false) -> void:
	var p: PanelContainer = chips[k]
	var l: Label = p.get_meta("label")
	l.add_theme_color_override("font_color", Color("ff8f6b") if low else Color(CHIPINK))
	if not chip_vals.has(k) or not p.is_visible_in_tree():
		chip_vals[k] = val
		l.text = str(val)
		return
	var old: int = chip_vals[k]
	if old == val:
		l.text = str(val)
		return
	chip_vals[k] = val
	_kill_meta_tween(l, "roll")
	var tw := l.create_tween()
	tw.tween_method(func(x: float): l.text = str(int(round(x))), float(old), float(val), 0.45).set_trans(Tween.TRANS_SINE)
	l.set_meta("roll", tw)
	_scale_to(p, 1.14 if val > old else 0.92, 0.08)
	get_tree().create_timer(0.1).timeout.connect(func(): _scale_to(p, 1.0, 0.35, true))
	_kill_meta_tween(p, "flash")
	var ft := p.create_tween()
	ft.tween_property(p, "modulate", Color(0.85, 1.35, 0.8) if val > old else Color(1.4, 0.8, 0.75), 0.08)
	ft.tween_property(p, "modulate", Color.WHITE, 0.4)
	p.set_meta("flash", ft)
	if absi(val - old) >= 1 and absi(val - old) < 100000:
		_chip_delta(p, val - old)

func update_hud(force: bool = false) -> void:
	if game == null or game.S.is_empty() or chips.is_empty():
		return
	var S: Dictionary = game.S
	var r: Dictionary = S.res
	var pop: int = S.villagers.size()
	var cap: int = game.pop_cap()
	var night: bool = game.phase() >= 0.8
	var key := "%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%s,%d,%s,%d,%d,%d" % [r.wood, r.stone, r.plank, r.brick, r.food, int(r.get("wheat", 0)), int(r.get("flour", 0)), int(r.get("meat", 0)), pop, cap, int(round(S.morale)), S.day, str(night), S.bodies.size(), str(S.get("land_name", "")), int(r.get("gold", 0)), game.season_idx(), S.get("requests", []).size()]
	if key == hud_key and not force:
		return
	hud_key = key
	_res_chip("wood", int(r.wood))
	_res_chip("stone", int(r.stone))
	_res_chip("plank", int(r.plank))
	_res_chip("brick", int(r.brick))
	chips.plank.visible = int(r.plank) > 0 or game.count_done("mill") > 0 or int(S.st.get("plank", 0)) > 0
	chips.brick.visible = int(r.brick) > 0 or game.count_done("mason") > 0 or int(S.st.get("brick", 0)) > 0
	_res_chip("food", int(r.food), int(r.food) < pop * 2)
	for k in ["wheat", "flour", "meat"]:
		_res_chip(k, int(r.get(k, 0)))
	chips.wheat.visible = int(r.get("wheat", 0)) > 0 or int(S.st.get("harvest", 0)) > 0
	chips.flour.visible = int(r.get("flour", 0)) > 0 or game.count_done("gristmill") > 0
	chips.meat.visible = int(r.get("meat", 0)) > 0 or int(S.st.get("deer", 0)) > 0
	_res_chip("gold", int(r.get("gold", 0)))
	_set_chip("pop", "%d/%d" % [pop, cap])
	_set_chip("mood", "%d%%" % int(round(S.morale)), S.morale < 30, "mood" if S.morale >= 40 else "sad")
	_set_chip("day", "Day %d · %s" % [int(S.day), ["Spr", "Sum", "Aut", "Win"][game.season_idx()]], game.is_winter(), "moon" if night else "sun")
	chips.dead.visible = S.bodies.size() > 0
	if chips.dead.visible:
		_set_chip("dead", "%d unburied" % S.bodies.size(), true)
	var qh = quest_panel.find_child("QHead", true, false)
	if qh:
		qh.text = "Royal decree · %s" % str(S.get("land_name", ""))
	if tray.visible:
		refresh_tray()

func render_quest(force: bool = false) -> void:
	if game == null or game.S.is_empty() or quest_title == null:
		return
	var qi := mini(int(game.S.quest), Defs.QUESTS.size() - 1)
	var q: Dictionary = Defs.QUESTS[qi]
	var p: Vector2 = game.quest_progress(qi)
	_render_requests()
	var key := "%d:%d" % [qi, int(minf(p.x, p.y))]
	if key == quest_key and not force:
		return
	quest_key = key
	quest_title.text = q.t
	_update_build_pulse(qi in [4] or q.t.begins_with("Build") or q.t.begins_with("Raise"))
	if quest_title.get_meta("qi", -1) != qi:
		quest_title.set_meta("qi", qi)
		_pop_in(quest_title, 0.0, 0.92)
	quest_hint.text = q.h + (("  (%d/%d)" % [int(minf(p.x, p.y)), int(p.y)]) if p.y > 1 else "")
	quest_bar.value = clampf(p.x / maxf(1.0, p.y), 0.0, 1.0)

func _render_requests() -> void:
	var S: Dictionary = game.S
	var lines: Array = []
	for r in S.get("requests", []):
		var v = game._villager_by_id(int(r.vid))
		if v == null:
			continue
		var p: Vector2 = game._req_progress(r)
		var prog := ("  %d/%d" % [int(minf(p.x, p.y)), int(p.y)]) if p.y > 1 else ""
		lines.append("%s asks: %s%s  (+%d gold)" % [v.name, r.text, prog, int(r.gold)])
	var key := "|".join(lines)
	if key == req_key:
		return
	req_key = key
	for c in req_box.get_children():
		req_box.remove_child(c)
		c.queue_free()
	if lines.is_empty():
		return
	req_box.add_child(_head(_label("Requests", 16, "7a3a22")))
	for ln in lines:
		var l := _label("• " + ln, 19, "3d2a18", true)
		l.custom_minimum_size = Vector2(392, 0)
		req_box.add_child(l)

func _update_build_pulse(on: bool) -> void:
	if on and (build_pulse == null or not build_pulse.is_valid()):
		build_pulse = _glow_loop(build_btn, 1.3, 1.1)
	elif not on and build_pulse != null and build_pulse.is_valid():
		build_pulse.kill()
		build_btn.modulate = Color.WHITE

func flash_quest() -> void:
	_scale_to(quest_panel, 1.07, 0.12)
	get_tree().create_timer(0.14).timeout.connect(func(): _scale_to(quest_panel, 1.0, 0.45, true))
	var tw := quest_panel.create_tween()
	tw.tween_property(quest_panel, "modulate", Color(0.8, 1.0, 0.7), 0.25)
	tw.tween_property(quest_panel, "modulate", Color.WHITE, 0.35)
	tw.tween_property(quest_panel, "modulate", Color(0.8, 1.0, 0.7), 0.25)
	tw.tween_property(quest_panel, "modulate", Color.WHITE, 0.35)
