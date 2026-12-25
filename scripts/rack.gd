class_name Rack
extends Node3D
## A 19-inch rack (or street cabinet) with a power strip.

const U := 0.1
const BASE := 0.14
const FRONT := 0.40
var rid := ""
var units := 20
var outdoor := false
var pdu: PortHost
var used := {}   # u index -> device nid

func setup(id: String, n: int, is_outdoor := false) -> void:
	rid = id
	units = n
	outdoor = is_outdoor
	var h := n * U + 0.24
	var b := Kit.Builder.new()
	var c := Color("5b6d62") if outdoor else Color("26292e")
	for x in [-0.47, 0.47]:
		for z in [-0.42, 0.38]:
			b.add(Vector3(x, h / 2, z), Vector3(0.07, h, 0.05), c)
	b.add(Vector3(0, 0.05, 0), Vector3(1.24, 0.1, 0.92), c)
	b.add(Vector3(0, h, 0), Vector3(1.24 if not outdoor else 1.34, 0.05, 0.92 if not outdoor else 1.1), c)
	b.add(Vector3(-0.525, h / 2, 0), Vector3(0.02, h, 0.9), c.darkened(0.15))
	b.add(Vector3(0.615, h / 2, 0), Vector3(0.02, h, 0.9), c.darkened(0.15))
	b.add(Vector3(0.04, h / 2, -0.45), Vector3(1.14, h, 0.02), c.darkened(0.3))
	for i in n:   # rail holes
		for x in [-0.445, 0.445]:
			b.add(Vector3(x, BASE + (i + 0.5) * U, 0.405), Vector3(0.012, 0.03, 0.006), Color("0a0b0c"))
	b.done(self, 0.5, 0.4)
	Kit.body(self, Vector3(1.24, h, 0.9), Vector3(0.04, h / 2, 0), 4)
	var slots := Kit.body(self, Vector3(0.96, n * U, 0.05), Vector3(0, BASE + n * U / 2, FRONT - 0.02), 8)
	slots.set_meta("rack", self)
	pdu = PortHost.new()
	pdu.nid = "pdu:" + id
	pdu.kind = "pdu"
	pdu.title = "Power strip"
	pdu.collision_layer = 2
	pdu.collision_mask = 0
	var pb := Kit.Builder.new()
	var ph := n * U
	pb.add(Vector3(0, 0, -0.03), Vector3(0.075, ph, 0.05), Color("d6d2c4"))
	var outs := 12 if n >= 12 else 6
	for i in outs:
		var y := -ph / 2 + (i + 0.5) * ph / outs
		pdu.add_port("pwr", "outlet %d" % (i + 1), Vector3(0, y, 0))
		pb.add(Vector3(0, y, -0.004), Vector3(0.042, 0.032, 0.008), Color("111315"))
	pb.done(pdu, 0.6, 0.0)
	Kit.shape(pdu, Vector3(0.09, ph, 0.06), Vector3(0, 0, -0.03))
	pdu.position = Vector3(0.555, BASE + ph / 2, FRONT + 0.02)
	add_child(pdu)
	pdu.make_leds()
	Kit.label(self, id.to_upper(), Vector3(0, h - 0.045, 0.415), 0.0011, Color("c9d3d8"))
	G.hosts[pdu.nid] = pdu
	G.racks[id] = self

func slot_at(gp: Vector3, u_size: int) -> int:
	var y := to_local(gp).y - BASE
	return clampi(int(round(y / U - u_size * 0.5)), 0, units - u_size)

func is_free(u: int, size: int) -> bool:
	if u < 0 or u + size > units: return false
	for i in size:
		if used.has(u + i): return false
	return true

func slot_pos(u: int, size: int) -> Vector3:
	return Vector3(0, BASE + (u + size * 0.5) * U, FRONT + 0.01)

## Mains power, or battery when there is a power cut.
func has_power() -> bool:
	if G.grid_up: return true
	for d in G.devices():
		if d.type == "ups" and d.rack == self and d.battery > 0 and not d.links.is_empty(): return true
	return false
