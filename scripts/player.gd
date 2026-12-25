class_name Player
extends CharacterBody3D
## First-person walking, carrying hardware and plugging in cables.

var cam: Camera3D
var ray := {}
var aim := {}
var carry := ""             # hardware type in hands
var carry_mesh: Node3D
var ghost: MeshInstance3D
var cable := {}             # {a, ai, way, color}
var cable_mi: MeshInstance3D
var color := 0
var torch: SpotLight3D
var hold := 0.0
var use_held := false       # set by the touch button
var move_touch := Vector2.ZERO
var bob := 0.0
var turned := 0.0
var step_acc := 0.0
var hl: MeshInstance3D

func _ready() -> void:
	G.player = self
	collision_layer = 0
	collision_mask = 1 | 4
	floor_snap_length = 0.3
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.28
	s.height = 1.75
	c.shape = s
	c.position.y = 0.88
	add_child(c)
	cam = Camera3D.new()
	cam.position.y = 1.62
	cam.fov = 72
	cam.near = 0.03
	cam.far = 300
	add_child(cam)
	torch = SpotLight3D.new()
	torch.spot_range = 22
	torch.spot_angle = 32
	torch.light_energy = 4
	torch.visible = false
	cam.add_child(torch)
	cable_mi = MeshInstance3D.new()
	G.world.add_child(cable_mi)
	ghost = MeshInstance3D.new()
	ghost.mesh = BoxMesh.new()
	var gm := StandardMaterial3D.new()
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost.material_override = gm
	ghost.visible = false
	G.world.add_child(ghost)
	hl = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.026
	tm.outer_radius = 0.031
	hl.mesh = tm
	hl.material_override = Kit.mat("ffb347", 0.5, 0, 3.0)
	hl.visible = false
	G.world.add_child(hl)

func ui_open() -> bool:
	return G.world.get_parent().hud.blocking()

func look(d: Vector2) -> void:
	rotation.y -= d.x * 0.0022
	cam.rotation.x = clampf(cam.rotation.x - d.y * 0.0022, -1.5, 1.5)
	turned += d.length()
	if turned > 260: G.flags.looked = true

func _unhandled_input(e: InputEvent) -> void:
	if ui_open(): return
	if e is InputEventMouseMotion and not G.touch_mode:
		# if the browser refuses to lock the mouse, hold a button and drag instead
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or e.button_mask != 0: look(e.relative)
	elif e is InputEventMouseButton and e.pressed and not G.touch_mode:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif e.button_index == MOUSE_BUTTON_LEFT: use()
		elif e.button_index == MOUSE_BUTTON_RIGHT: undo()
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_E: use()
			KEY_Q: undo()
			KEY_X: pull()
			KEY_C: next_color()
			KEY_T: toggle_traffic()
			KEY_F: torch.visible = not torch.visible

func next_color() -> void:
	color = (color + 1) % Cable.COLORS.size()
	if not cable.is_empty(): cable.color = color
	Sfx.play("click")

func toggle_traffic() -> void:
	G.world.show_traffic = not G.world.show_traffic

func _physics_process(dt: float) -> void:
	var m := move_touch
	var fast := false
	if not ui_open():
		m.x += float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		m.y += float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
		fast = Input.is_physical_key_pressed(KEY_SHIFT) or move_touch.length() > 0.95
		if Input.is_physical_key_pressed(KEY_SPACE) and is_on_floor(): velocity.y = 4.2
		# arrow keys turn the camera: many touchpads switch off while a key is held
		var turn := Vector2(float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT)), float(Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_UP)))
		look(turn * dt * 950.0)
	else: m = Vector2.ZERO
	m = m.limit_length(1)
	var sp := 7.5 if fast else 3.8
	var dir := (global_transform.basis * Vector3(m.x, 0, m.y)) * sp
	velocity.x = move_toward(velocity.x, dir.x, dt * 40)
	velocity.z = move_toward(velocity.z, dir.z, dt * 40)
	velocity.y -= 12.0 * dt
	move_and_slide()
	if position.y < -5: position = Vector3(1, 0.2, 2)
	position.x = clampf(position.x, World.LIMIT.position.x, World.LIMIT.end.x)
	position.z = clampf(position.z, World.LIMIT.position.y, World.LIMIT.end.y)
	var v := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and v > 0.5:
		bob += dt * v * 1.7
		step_acc += v * dt
		if step_acc > 2.1:
			step_acc = 0
			Sfx.play("step", randf_range(0.85, 1.15))
	cam.position.y = 1.62 + sin(bob) * 0.018
	find_aim()
	repair(dt)
	previews()

func cast(mask: int, dist: float) -> Dictionary:
	var o := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(o, o - cam.global_transform.basis.z * dist, mask)
	return get_world_3d().direct_space_state.intersect_ray(q)

func blocked(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func last_point() -> Vector3:
	if cable.way.is_empty(): return cable.a.port_global(cable.ai) + cable.a.normal() * 0.12
	return cable.way[-1]

func find_aim() -> void:
	aim = {}
	if carry != "":
		var r := cast(1 | 8, 4.0)
		if not r.is_empty() and r.collider.has_meta("rack"):
			var rk: Rack = r.collider.get_meta("rack")
			var size: int = Catalog.DEV[carry].u
			var u := rk.slot_at(r.position, size)
			aim = {"kind": "slot", "rack": rk, "u": u, "ok": rk.is_free(u, size)}
		return
	var pulling := not cable.is_empty()
	if not pulling:   # splicing works from the ground, so cuts high on a pole are reachable
		var br := cast(1 | 2, 11.0)
		if not br.is_empty() and br.collider.has_meta("cable"):
			aim = {"kind": "cable", "v": br.collider.get_meta("cable")}
			return
	var r := cast(1 | 2, 3.6)
	if not r.is_empty():
		var c: Object = r.collider
		if c is PortHost:
			var big: bool = c.kind in ["site", "handoff"]
			var want: String = cable.a.ports[cable.ai].type if pulling else ""
			var i: int = c.nearest_port(r.position, 0.3 if big else (0.12 if pulling else 0.07), want, pulling)
			if i >= 0: aim = {"kind": "port", "host": c, "port": i}
			elif c is Device: aim = {"kind": "device", "host": c}
			return
		if not pulling:
			for k in ["box", "noc"]:
				if c.has_meta(k): aim = {"kind": k, "v": c.get_meta(k)}
			return
	if pulling:
		r = cast(1 | 16, 16.0)
		if r.is_empty(): return
		var c: Object = r.collider
		var lp := last_point()
		var add: Array = []
		var what := "surface"
		if c.has_meta("pole"):
			var p: Vector3 = c.get_meta("pole")
			add = [p + Vector3(0, 0, ((G.cables.size() % 5) - 2) * 0.4)]
			what = "pole"
		elif c.has_meta("conduit"):
			var p: Vector3 = c.get_meta("conduit")
			var off := Vector3((G.cables.size() % 5 - 2) * 0.04, (G.cables.size() % 3 - 1) * 0.05, 0)
			var inn := p + off + Vector3(0, 0, -0.32)
			var out := p + off + Vector3(0, 0, 0.32)
			add = [inn, out] if lp.z < 6.1 else [out, inn]
			what = "conduit"
		else: add = [r.position + r.normal * 0.05]
		aim = {"kind": "clip", "pts": add, "what": what, "ok": not blocked(lp, add[0])}

func use() -> void:
	match aim.get("kind", ""):
		"noc": G.world.get_parent().hud.open_noc()
		"box":
			carry = G.boxes[aim.v]
			G.boxes.remove_at(aim.v)
			G.world.refresh_boxes()
			hold_mesh()
			Sfx.play("clunk", 1.3)
		"slot":
			if aim.ok:
				G.install(carry, aim.rack, aim.u)
				carry = ""
				hold_mesh()
			else: Sfx.play("bad")
		"device":
			if aim.host.crashed: G.reboot(aim.host)
			elif carry == "" and cable.is_empty(): G.say("Aim at one of its sockets to start a cable.")
		"clip":
			if aim.ok:
				cable.way.append_array(aim.pts)
				Sfx.play("clip")
			else:
				G.say("A wall is in the way. Use an orange conduit to go through.", true)
		"port":
			if cable.is_empty():
				if aim.host.links.has(aim.port): return
				cable = {"a": aim.host, "ai": aim.port, "way": [], "color": color}
				Sfx.play("plug")
			else:
				if blocked(last_point(), aim.host.port_global(aim.port) + aim.host.normal() * 0.12):
					G.say("A wall is in the way. Use an orange conduit to go through.", true)
					return
				var err: String = G.connect_cable(cable.a, cable.ai, aim.host, aim.port, cable.way, cable.color)
				if err != "":
					G.say(err, true)
					Sfx.play("bad")
				else:
					cable = {}
					Sfx.play("plug")

func undo() -> void:
	if not cable.is_empty():
		if cable.way.is_empty(): cable = {}
		else:
			var p: Vector3 = cable.way.pop_back()
			if not cable.way.is_empty() and cable.way[-1].distance_to(p) < 0.7 and absf(p.y - 2.8) < 0.1: cable.way.pop_back()
		Sfx.play("unplug")
	elif carry != "":
		if G.boxes.size() < 8:
			G.boxes.append(carry)
			carry = ""
			hold_mesh()
			G.world.refresh_boxes()
			G.say("Put back on the delivery pad")

func pull() -> void:
	if aim.get("kind") == "port" and cable.is_empty():
		if aim.host.links.has(aim.port): G.remove_cable(aim.host.links[aim.port])
		elif aim.host is Device: take(aim.host)
	elif aim.get("kind") == "device" and carry == "": take(aim.host)

func take(d: Device) -> void:
	var ty := d.type
	if G.uninstall(d):
		carry = ty
		hold_mesh()

func hold_mesh() -> void:
	if carry_mesh: carry_mesh.queue_free()
	carry_mesh = null
	if carry == "": return
	carry_mesh = Node3D.new()
	Device.build_look(carry_mesh, carry, false)
	carry_mesh.position = Vector3(0, -0.42, -0.75)
	carry_mesh.rotation = Vector3(0.25, 0, 0)
	carry_mesh.scale = Vector3.ONE * 0.8
	cam.add_child(carry_mesh)

func repair(dt: float) -> void:
	var h := use_held or Input.is_physical_key_pressed(KEY_E) or (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not G.touch_mode)
	if aim.get("kind") == "cable" and h and not ui_open():
		hold += dt / 2.0
		if hold >= 1:
			hold = 0
			G.repaired(aim.v)
	else: hold = 0

func previews() -> void:
	ghost.visible = aim.get("kind") == "slot"
	if ghost.visible:
		var u: int = Catalog.DEV[carry].u
		(ghost.mesh as BoxMesh).size = Vector3(0.9, u * Rack.U, 0.7)
		ghost.global_transform = aim.rack.global_transform * Transform3D(Basis(), aim.rack.slot_pos(aim.u, u) + Vector3(0, 0, -0.33))
		ghost.material_override.albedo_color = Color(0.35, 1, 0.7, 0.35) if aim.ok else Color(1, 0.25, 0.2, 0.35)
	hl.visible = aim.get("kind") == "port"
	if hl.visible:
		var b: Basis = aim.host.global_transform.basis.rotated(aim.host.global_transform.basis.x.normalized(), PI / 2)
		hl.global_transform = Transform3D(b, aim.host.port_global(aim.port) + aim.host.normal() * 0.012)
	cable_mi.visible = not cable.is_empty()
	if cable_mi.visible:
		var end := cam.global_position - cam.global_transform.basis.z * 0.7 + Vector3.DOWN * 0.15
		var way: Array = cable.way.duplicate()
		var nb := cam.global_transform.basis.z
		var bad := false
		if aim.get("kind") == "port":
			end = aim.host.port_global(aim.port)
			nb = aim.host.normal()
		elif aim.get("kind") == "clip":
			end = aim.pts[-1]
			way.append_array(aim.pts.slice(0, -1))
			bad = not aim.ok
		var p := Cable.path_points(cable.a.port_global(cable.ai), cable.a.normal(), way, end, nb, 0)
		cable.len = 0.0
		for i in range(1, p.size()): cable.len += p[i].distance_to(p[i - 1])
		cable_mi.mesh = Cable.tube(p, 0.02 if cable.len > 14 else 0.0065)
		var ty: String = cable.a.ports[cable.ai].type
		if ty == "rj" and cable.len > Catalog.CAT6_MAX: bad = true
		cable_mi.material_override = Kit.mat("ff3b2e", 0.5, 0, 1.0) if bad else Kit.mat("17181a" if ty == "pwr" else Cable.COLORS[cable.color], 0.45)

func prompt() -> String:
	var s := ""
	match aim.get("kind", ""):
		"noc": s = "[E] Use computer"
		"box": s = "[E] Pick up %s" % Catalog.DEV[G.boxes[aim.v]].name if aim.v < G.boxes.size() else ""
		"cable": s = "Hold [E] to splice the cable" if hold <= 0 else "Splicing  %d%%" % int(hold * 100)
		"slot": s = "[E] Install %s here" % Catalog.DEV[carry].name if aim.ok else "No room in this slot"
		"device":
			var d: Device = aim.host
			s = "%s  %s\n" % [d.nid, d.title]
			if d.crashed: s += "Crashed.  [E] Restart"
			elif not d.on: s += "Starting..." if d.power_ok() else "No power: plug the socket on the right into the rack's power strip"
			elif d.kind == "server": s += "IP %s   CPU %d%%   RAM %d/%d GB" % [G.net.ip(d.nid), int(d.cpu / d.spec.cores * 100), G.ram_used(d.nid), d.spec.ram]
			elif d.type == "ups": s += "Battery %d%%" % int(d.battery / 1.8)
			else: s += "IP %s" % G.net.ip(d.nid)
			if d.links.is_empty(): s += "\n[X] Remove from rack"
		"port":
			var h: PortHost = aim.host
			var p: Dictionary = h.ports[aim.port]
			s = "%s  %s  (%s)\n" % [h.nid if h is Device else h.title, p.name, Catalog.CABLE[p.type].name]
			if h.links.has(aim.port):
				var c: Cable = h.links[aim.port]
				var o := c.other(h)
				s += "to %s, %d m" % [o.nid if o is Device else o.title, ceili(c.length)]
				if c.type != "pwr": s += ",  link %s" % ("CUT" if c.broken else ("%s of %s" % [G.speed(maxf(c.load_ab, c.load_ba)), G.speed(c.cap())] if c.up else "down"))
				s += "\n[X] Unplug"
			else: s += "[E] Plug in" if not cable.is_empty() else "[E] Start a cable"
		"clip":
			s = {"pole": "[E] Hang on this pole", "conduit": "[E] Pass through the wall", "surface": "[E] Clip cable here"}[aim.what] if aim.ok else "Blocked by a wall. Use an orange conduit."
	if not cable.is_empty():
		var ty: String = cable.a.ports[cable.ai].type
		s += "\n%s  %d m  %s%s    [Q] Undo   [C] Colour" % [Catalog.CABLE[ty].name, int(cable.get("len", 0)), G.money(cable.get("len", 0) * Catalog.CABLE[ty].cost), "  (max 100 m)" if ty == "rj" else ""]
	elif carry != "" and s == "": s = "Carrying %s. Aim at a rack.   [Q] Put back" % Catalog.DEV[carry].name
	return s
