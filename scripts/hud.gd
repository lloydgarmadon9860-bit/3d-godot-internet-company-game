class_name Hud
extends CanvasLayer
## Money bar, task list, prompts, messages, menus and touch controls.

const VERSION := "3"   # shown on the main menu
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
var menu: Control
var root: Control
var touch: Control
var stick_o := Vector2.ZERO

static var steps: Array = []

func has_dev(k: String) -> bool:
	return G.devices().any(func(d): return d.kind == k)

func owns(k: String) -> bool:
	return has_dev(k) or k in G.boxes or k + "2" in G.boxes or "f" + k in G.boxes or G.player.carry == k

func isp0() -> Dictionary:
	return G.contracts[0]

func make_steps() -> void:
	steps = [
		["Order your first hardware", "Press Tab for your laptop. In Shop, buy an Edge Router, an Access Switch and a Server S1.", func(): return owns("router") and owns("switch") and owns("server")],
		["Rack it", "Pick up each box from the orange pad with E and install it in the rack.", func(): return has_dev("router") and has_dev("switch") and has_dev("server")],
		["Power on", "Each device has a black power socket on its right side. Press E on it, then E on the white power strip.", func(): return ["router", "switch", "server"].all(func(k): return G.devices().any(func(d): return d.kind == k and d.on))],
		["Connect to the internet", "Run a fibre from a gold sfp port on the router to the CARRIER A jack on the left wall.", func(): return G.devices().any(func(d): return d.kind == "router" and not G.net.path(d.nid, "inet").is_empty())],
		["Build your network", "Copper cable: router eth port to the switch, then switch to the server.", func(): return G.servers().any(func(d): return not G.net.route(d.nid).path.is_empty())],
		["Start DNS", "Laptop > Services. Turn on DNS for your server. Without it, nobody can look up names like example.com.", func(): return G.net.dns_ok()],
		["Take your first customer", "Laptop > Customers. Accept Nguyen Home.", func(): return isp0().status == "active"],
		["Cable the Nguyen house", "Start at a free switch port. Click the orange wall conduit, go outside, click a pole, then the jack on the house across the road.", func(): return isp0().q > 0.5],
		["Host a website", "Laptop > Customers: accept your company website. In Services, put it on your server. Then open it in Browser.", func(): return G.live("host") > 0],
		["Grow", "Get 5 customers online. A second switch or a street cabinet gives you more ports.", func(): return G.live() >= 5],
		["Run a real app", "Host a site that needs a database, such as StreetNews. Web and database can sit on different servers.", func(): return G.contracts.any(func(c): return c.kind == "host" and c.db and c.q > 0.5)],
		["Go big", "Upgrade to fibre and 10 Gbps, add a second carrier, and get Reelbox video running at full speed.", func(): return G.contracts.any(func(c): return c.id == "host6" and c.q > 0.95)],
	]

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
	make_steps()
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
	goal = lab(gv, "", 15, TXT, true)
	goal.custom_minimum_size.x = 300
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
	goal_box.visible = play and not blocking() and G.step_done < steps.size()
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
	if touch: prompt.text = prompt.text.replace("[E]", "[USE]").replace("[X]", "[PULL]").replace("[Q]", "[UNDO]")
	cross.queue_redraw()
	if G.step_done < steps.size():
		var s: Array = steps[G.step_done]
		(goal_box.get_child(0).get_child(0) as Label).text = "%d/%d  %s" % [G.step_done + 1, steps.size(), s[0]]
		var tip: String = s[1]
		if touch: tip = tip.replace("Press Tab for", "Tap LAPTOP to open").replace("with E", "with USE").replace("Press E on it, then E on", "Press USE on it, then USE on")
		if goal.text != tip:
			goal.text = tip
			goal_box.reset_size.call_deferred()
		if s[2].call():
			G.step_done += 1
			Sfx.play("good")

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
	else: lab(v, "WASD walk, Shift run\nMouse or arrow keys: look around\nE or click: use, plug in, pick up\nX: unplug or remove     Q or right click: undo\nTab: laptop     C: cable colour\nT: show traffic     F: torch", 15, DIM)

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
