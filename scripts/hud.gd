class_name Hud
extends CanvasLayer
## Money bar, task list, prompts, messages, menus and touch controls.

const VERSION := "4"   # shown on the main menu
const INK := Color("0e1a20")
const TXT := Color("e8efec")
const DIM := Color("9db0b3")
const AMB := Color("ffb347")
const MINT := Color("5fe0c0")
const RED := Color("ff7a66")

var bar: Label
var bar2: Label
var goal_box: PanelContainer
var goal: Label
var prompt: Label
var cross: Control
var toasts: VBoxContainer
var noc: Noc
var guide: Guide
var goal_bar: ProgressBar
var goal_why: Label
var menu: Control
var root: Control
var touch: Control
var stick_o := Vector2.ZERO

static func style(bg: Color, r := 8, pad := 12, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(r)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	if border.a > 0:
		s.border_color = border
		s.set_border_width_all(1)
	return s

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16
	t.set_color("font_color", "Label", TXT)
	t.set_stylebox("normal", "Button", style(Color("24404b"), 6, 14))
	t.set_stylebox("hover", "Button", style(Color("30566480"), 6, 14, AMB))
	t.set_stylebox("pressed", "Button", style(Color("ffb347"), 6, 14))
	t.set_stylebox("disabled", "Button", style(Color("18272e"), 6, 14))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", INK)
	t.set_color("font_disabled_color", "Button", Color("667a80"))
	t.set_stylebox("normal", "LineEdit", style(Color("0a1317"), 6, 12, Color("35525d")))
	t.set_stylebox("focus", "LineEdit", style(Color("0a1317"), 6, 12, AMB))
	return t

static func lab(p: Node, text: String, size := 16, col := TXT, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if wrap: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return l

static func btn(p: Node, text: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(f)
	p.add_child(b)
	return b

func _ready() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme()
	add_child(root)
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", style(Color(INK, 0.82), 8, 14))
	top.position = Vector2(16, 14)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(v)
	bar = lab(v, "", 24, AMB)
	bar2 = lab(v, "", 15, DIM)
	goal_box = PanelContainer.new()
	goal_box.add_theme_stylebox_override("panel", style(Color(INK, 0.82), 8, 14))
	goal_box.position = Vector2(16, 92)
	goal_box.custom_minimum_size.x = 330
	goal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(goal_box)
	var gv := VBoxContainer.new()
	gv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal_box.add_child(gv)
	var gt := lab(gv, "", 17, MINT)
	gt.name = "t"
	goal = lab(gv, "", 17, TXT, true)
	goal.custom_minimum_size.x = 320
	goal_bar = ProgressBar.new()
	goal_bar.show_percentage = false
	goal_bar.custom_minimum_size.y = 6
	goal_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal_bar.add_theme_stylebox_override("background", style(Color("24404b"), 3, 0))
	goal_bar.add_theme_stylebox_override("fill", style(MINT, 3, 0))
	gv.add_child(goal_bar)
	goal_why = lab(gv, "", 14, DIM, true)
	prompt = lab(root, "", 18, TXT)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	prompt.offset_top = 46
	prompt.add_theme_color_override("font_outline_color", INK)
	prompt.add_theme_constant_override("outline_size", 8)
	cross = Control.new()
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.draw.connect(func():
		var hit: bool = not G.player.aim.is_empty()
		cross.draw_circle(Vector2.ZERO, 4.5, Color(INK, 0.7))
		cross.draw_circle(Vector2.ZERO, 3.0, AMB if hit else Color(1, 1, 1, 0.8))
		if G.player.hold > 0: cross.draw_arc(Vector2.ZERO, 22, -PI / 2, -PI / 2 + TAU * G.player.hold, 40, MINT, 5, true))
	root.add_child(cross)
	toasts = VBoxContainer.new()
	toasts.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	toasts.offset_left = -396
	toasts.offset_right = -16
	toasts.offset_top = 14
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toasts)
	noc = Noc.new()
	noc.hud = self
	noc.visible = false
	root.add_child(noc)
	guide = Guide.new()
	guide.hud = self
	root.add_child(guide)
	G.toast.connect(add_toast)
	if G.touch_mode or on_phone(): build_touch()

func on_phone() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") or (OS.has_feature("web_macos") and DisplayServer.is_touchscreen_available())   # iPads say they are Macs

func add_toast(t: String, bad: bool) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(Color(INK, 0.92), 8, 14, RED if bad else Color("35525d")))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lab(p, t, 16, Color("ffd2c9") if bad else TXT, true).custom_minimum_size.x = 340
	toasts.add_child(p)
	while toasts.get_child_count() > 5:
		var old := toasts.get_child(0)
		toasts.remove_child(old)
		old.queue_free()
	var tw := p.create_tween()
	tw.tween_interval(7.0 if bad else 5.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)

func blocking() -> bool:
	return noc.visible or (menu != null)

func open_noc(tab := "") -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	noc.open(tab)

func close_noc() -> void:
	noc.visible = false
	grab()

func grab() -> void:
	if not G.touch_mode: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(_dt: float) -> void:
	root.visible = true
	var play: bool = G.playing
	for c in [bar.get_parent().get_parent(), cross, prompt]: c.visible = play and not blocking()
	goal_box.visible = play and not blocking() and not guide.now.is_empty()
	if touch:
		touch.visible = play and not blocking()
		touch.queue_redraw()
		if not touch.visible and not fingers.is_empty(): release_all()
	if not play: return
	var net := G.income - G.costs
	bar.text = "%s" % G.money(G.cash)
	bar2.text = "%s%s/day    Rep %d    Day %d  %02d:%02d    %d C" % ["+" if net >= 0 else "", G.money(net), int(G.rep), int(G.clock) + 1, int(G.hour()), int(fmod(G.hour(), 1) * 60), int(G.temp)]
	bar2.add_theme_color_override("font_color", RED if G.temp > 32 or G.cash < 0 else DIM)
	prompt.text = G.player.prompt()
	if touch: prompt.text = prompt.text.replace("[E]", "[USE]").replace("[X]", "[PULL]").replace("[Q] Undo", "[UNDO]").replace("[Q]", "[UNDO]").replace("[C] Colour", "[COLOUR]")
	cross.queue_redraw()
	G.safe = not guide.practice_over()
	G.step_id = guide.lesson().get("id", "end")
	if goal_box.visible:
		var g := guide.now
		(goal_box.get_child(0).get_child(0) as Label).text = g.title if guide.pin != "" else "Lesson %d of %d: %s" % [G.step + 1, guide.lessons.size(), g.title]
		goal_bar.max_value = g.of
		goal_bar.value = g.n - 1
		var why: String = g.why + ("\nTap this box for help." if touch else "\nPress G for help.")
		if goal.text != g.text or goal_why.text != why:
			goal.text = g.text
			goal_why.text = why
			goal_box.reset_size.call_deferred()

## Large message in the middle of the screen when a lesson is finished.
func banner(a: String, b: String) -> void:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", style(Color(INK, 0.92), 10, 26, MINT))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.offset_top = 14
	var v := VBoxContainer.new()
	c.add_child(v)
	lab(v, a, 19, MINT).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab(v, b, 18, AMB).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(c)
	var tw := c.create_tween()
	tw.tween_interval(2.4)
	tw.tween_property(c, "modulate:a", 0.0, 0.5)
	tw.tween_callback(c.queue_free)

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and touch == null: build_touch()
	elif touch and e is InputEventMouseButton and e.device != InputEvent.DEVICE_ID_EMULATION and not on_phone(): drop_touch()
	if touch and G.playing and not blocking(): touch_input(e)
	if not G.playing: return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_TAB:
			if noc.visible: close_noc()
			elif menu == null: open_noc()
			get_viewport().set_input_as_handled()
		elif e.physical_keycode == KEY_G and not blocking(): open_noc("Guide")
		elif e.keycode == KEY_ESCAPE:
			if noc.visible: close_noc()
			elif menu: resume()
			else: pause_menu()
			get_viewport().set_input_as_handled()

# ------------------------------------------------------------------ menus
func menu_base(bg: float) -> VBoxContainer:
	if menu: menu.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu = ColorRect.new()
	(menu as ColorRect).color = Color(INK, bg)
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(menu)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	v.offset_left = 72
	v.offset_right = 520
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 12)
	menu.add_child(v)
	return v

func main_menu() -> void:
	var v := menu_base(0.62)
	lab(v, "Packetline", 64, AMB)
	lab(v, "Run an internet company. Rack the servers, pull the cables, keep the street online.", 19, TXT, true)
	lab(v, "Company name", 15, DIM)
	var le := LineEdit.new()
	le.text = "Packetline"
	le.max_length = 18
	v.add_child(le)
	if G.has_save(): btn(v, "Continue saved company", func(): get_parent().start(true, ""))
	btn(v, "Start a new company", func(): get_parent().start(false, le.text.strip_edges() if le.text.strip_edges() != "" else "Packetline"))
	controls(v)
	lab(v, "Version " + VERSION, 13, DIM)

func controls(v: Control) -> void:
	if touch: lab(v, "Left side: walk.  Right side: look around.", 15, DIM, true)
	else: lab(v, "WASD walk, Shift run\nMouse or arrow keys: look around\nE or click: use, plug in, pick up\nX: unplug or remove     Q or right click: undo\nTab: laptop     G: help     C: cable colour\nT: show traffic     F: torch", 15, DIM)

func pause_menu() -> void:
	var v := menu_base(0.75)
	lab(v, "Paused", 44, AMB)
	btn(v, "Resume", resume)
	btn(v, "Save game", func():
		G.save_game()
		G.say("Saved"))
	btn(v, "Save and go to main menu", func():
		G.save_game()
		G.playing = false
		get_tree().paused = false
		get_tree().reload_current_scene())
	controls(v)
	get_tree().paused = true

func resume() -> void:
	get_tree().paused = false
	if menu: menu.queue_free()
	menu = null
	grab()

# ------------------------------------------------------------------ touch
# Every finger is tracked by itself, so you can walk, look and press buttons together.
const PADS := [["USE", -78, -98, 52], ["PULL", -198, -68, 42], ["UNDO", -188, -168, 42], ["LAPTOP", -75, -225, 45], ["COLOUR", -293, -45, 37], ["MENU", -383, -45, 37]]
var fingers := {}   # finger id -> "stick", "look" or a button name
var last := {}      # finger id -> where that finger was

func build_touch() -> void:
	G.touch_mode = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().root.content_scale_factor = 1.35   # bigger text and buttons on phones
	touch = Control.new()
	touch.set_anchors_preset(Control.PRESET_FULL_RECT)
	touch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(touch)
	root.move_child(touch, 0)
	touch.draw.connect(draw_touch)

func drop_touch() -> void:
	release_all()
	G.touch_mode = false
	get_tree().root.content_scale_factor = 1.0
	touch.queue_free()
	touch = null
	if G.playing and not blocking(): grab()

func pad_center(d: Array) -> Vector2:
	return root.size + Vector2(d[1], d[2])

func draw_touch() -> void:
	var f := root.get_theme_default_font()
	for d in PADS:
		var c := pad_center(d)
		var down: bool = d[0] in fingers.values()
		touch.draw_circle(c, d[3], Color(AMB, 0.8) if down else Color(INK, 0.65), true, -1, true)
		touch.draw_arc(c, d[3], 0, TAU, 48, DIM, 1.5, true)
		touch.draw_string(f, c + Vector2(-d[3], 5), d[0], HORIZONTAL_ALIGNMENT_CENTER, d[3] * 2, 14, INK if down else TXT)
	if "stick" in fingers.values():
		touch.draw_circle(stick_o, 70, Color(1, 1, 1, 0.12))
		touch.draw_circle(stick_o + G.player.move_touch * 55, 28, Color(1, 1, 1, 0.35))
	else:
		touch.draw_arc(Vector2(120, root.size.y - 120), 60, 0, TAU, 48, Color(1, 1, 1, 0.3), 2, true)
		touch.draw_string(f, Vector2(60, root.size.y - 115), "WALK", HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color(1, 1, 1, 0.5))

func release_all() -> void:
	fingers.clear()
	last.clear()
	G.player.move_touch = Vector2.ZERO
	G.player.use_held = false

func touch_input(e: InputEvent) -> void:
	var p: Player = G.player
	if e is InputEventScreenTouch and e.pressed:
		var role := "look"
		for d in PADS:
			if pad_center(d).distance_to(e.position) < d[3] + 8: role = d[0]
		if role == "look" and goal_box.visible and goal_box.get_global_rect().has_point(e.position): role = "GUIDE"
		if role == "look" and e.position.x < root.size.x * 0.42 and not "stick" in fingers.values():
			role = "stick"
			stick_o = e.position
		fingers[e.index] = role
		last[e.index] = e.position
		match role:
			"USE":
				p.use_held = true
				p.use()
			"PULL": p.pull()
			"UNDO": p.undo()
			"COLOUR": p.next_color()
	elif e is InputEventScreenTouch:
		var role: String = fingers.get(e.index, "")
		fingers.erase(e.index)
		last.erase(e.index)
		match role:
			"stick": p.move_touch = Vector2.ZERO
			"USE": p.use_held = false
			"LAPTOP": open_noc()   # on release, so the same tap cannot press something inside
			"MENU": pause_menu()
			"GUIDE": open_noc("Guide")
	elif e is InputEventScreenDrag:
		if not fingers.has(e.index):   # the press was missed, for example during a menu
			var left: bool = e.position.x < root.size.x * 0.42 and not "stick" in fingers.values()
			fingers[e.index] = "stick" if left else "look"
			last[e.index] = e.position
			if left: stick_o = e.position
		# Do not use e.relative: in browsers Godot 4.5 measures it from another finger's
		# position when two fingers move, which throws the camera around.
		var moved: Vector2 = e.position - last[e.index]
		last[e.index] = e.position
		if fingers[e.index] == "stick": p.move_touch = ((e.position - stick_o) / 60.0).limit_length(1)
		else: p.look(moved * 1.8)   # a drag from a button turns the camera too
