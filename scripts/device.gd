class_name Device
extends PortHost
## A piece of rack hardware.

var type := ""
var spec: Dictionary
var rack: Rack
var u := 0
var crashed := false
var boot := 0.0
var battery := 180.0
var cpu := 0.0          # cores wanted right now
var routed := 0.0       # Mbps through a router
var status_led: MeshInstance3D
var led_mat: StandardMaterial3D

func setup(t: String, id: String) -> void:
	type = t
	spec = Catalog.DEV[t]
	nid = id
	title = spec.name
	kind = {"router2": "router", "fswitch": "switch", "server2": "server"}.get(t, t)
	collision_layer = 2
	collision_mask = 0
	build_look(self, t, true)
	var h: float = spec.u * Rack.U - 0.006
	Kit.shape(self, Vector3(0.88, h, 0.7), Vector3(0, 0, -0.35))
	make_leds()
	var l := Kit.label(self, id, Vector3(-0.375, -0.012, 0.003), 0.0008, Color("ffd9a0"), 40)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var l2 := Kit.label(self, spec.short, Vector3(-0.375, 0.022, 0.003), 0.0006, Color("9fb0b8"), 32)
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	led_mat = StandardMaterial3D.new()
	led_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	led_mat.albedo_color = Color.BLACK
	status_led = Kit.box(self, Vector3(0.012, 0.012, 0.006), Vector3(-0.405, 0.02, 0.002), led_mat)

static func layout(t: String) -> Array:
	var s: Dictionary = Catalog.DEV[t]
	var out: Array = []
	var x := -0.14
	for g in (["rj", "sfp"] if s.rj > 4 else ["sfp", "rj"]):
		var n: int = s[g]
		if n == 0: continue
		var two: bool = n > 4 or (g == "sfp" and s.rj > 4)
		var cols := int(ceil(n / 2.0)) if two else n
		for i in n:
			@warning_ignore("integer_division")
			var cx := i / 2 if two else i
			var y := (0.021 if i % 2 == 0 else -0.024) if two else -0.002
			var label: String = ("eth%d" if g == "rj" else "sfp%d") % (i + 1)
			out.append({"type": g, "name": label, "pos": Vector3(x + cx * 0.045, y, 0.0)})
		x += cols * 0.045 + 0.02
	out.append({"type": "pwr", "name": "power", "pos": Vector3(0.385, 0, 0.0)})
	return out

static func build_look(n: Node3D, t: String, real: bool) -> void:
	var s: Dictionary = Catalog.DEV[t]
	var h: float = s.u * Rack.U - 0.006
	var c := Color(s.color)
	var b := Kit.Builder.new()
	b.add(Vector3(0, 0, -0.355), Vector3(0.86, h, 0.7), Color("34373c"))
	b.add(Vector3(0, 0, -0.004), Vector3(0.94, h, 0.006), c)
	b.add(Vector3(0, h / 2 - 0.004, 0.0), Vector3(0.94, 0.004, 0.004), c.lightened(0.25))
	for p in layout(t):
		var pp: Vector3 = p.pos
		match p.type:
			"rj":
				b.add(pp, Vector3(0.036, 0.034, 0.005), Color("8d9296"))
				b.add(pp + Vector3(0, -0.002, 0.002), Vector3(0.028, 0.024, 0.004), Color("08090a"))
			"sfp":
				b.add(pp, Vector3(0.038, 0.030, 0.005), Color("c9a24a"))
				b.add(pp + Vector3(0, -0.001, 0.002), Vector3(0.030, 0.020, 0.004), Color("0b1512"))
			"pwr":
				b.add(pp, Vector3(0.05, 0.042, 0.005), Color("0b0b0c"))
				for k in 3: b.add(pp + Vector3(-0.012 + k * 0.012, 0.004 if k == 1 else -0.004, 0.003), Vector3(0.004, 0.012, 0.003), Color("b9bcbf"))
	if t.begins_with("server"):   # drive bays
		var rows: int = 1 if s.u == 1 else 3
		for r in rows:
			for k in 8:
				var x := -0.03 + k * 0.042
				var y := 0.0 if rows == 1 else -0.055 + r * 0.055
				if rows == 1 and k == 0: continue
				if rows == 3 and x < 0.06: continue
				b.add(Vector3(x, y, 0.001), Vector3(0.036, 0.07 if rows == 1 else 0.045, 0.006), Color("4a4f56"))
				b.add(Vector3(x, y - 0.012, 0.004), Vector3(0.026, 0.004, 0.004), Color("15171a"))
	elif t == "ups":
		b.add(Vector3(-0.02, 0.04, 0.001), Vector3(0.22, 0.09, 0.006), Color("7fd6b0"))
		for k in 9: b.add(Vector3(-0.02, -0.03 - k * 0.011, 0.001), Vector3(0.5, 0.004, 0.005), Color("3c3e42"))
	b.done(n)
	if real:
		for p in layout(t): (n as PortHost).add_port(p.type, p.name, p.pos)

func power_ok() -> bool:
	var i := ports.size() - 1
	if not links.has(i) or rack == null: return false
	return rack.has_power()

func step(dt: float) -> void:
	if type == "ups":
		if G.grid_up: battery = minf(180.0, battery + dt * 2)
		elif not links.is_empty(): battery = maxf(0.0, battery - dt)
	var was := on
	if not power_ok() or crashed:
		on = false
		boot = 0.0
	elif not on:
		boot += dt
		if boot >= 2.5: on = true
	if was != on: G.dirty = true
	var c := Color(0.04, 0.04, 0.04)
	if on: c = Color(0.25, 1, 0.45)
	elif crashed and power_ok(): c = Color(1, 0.12, 0.08)
	elif power_ok(): c = Color(1, 0.7, 0.1)
	led_mat.albedo_color = c
