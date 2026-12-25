class_name PortHost
extends StaticBody3D
## Anything a cable can plug into: rack devices, power strips, wall jacks.

var nid := ""
var kind := ""        # router / switch / server / ups / pdu / site / handoff
var title := ""
var ports: Array = [] # {type, name, pos}
var links := {}       # port index -> Cable
var on := true
var led_mm: MultiMesh

func add_port(type: String, pname: String, pos: Vector3) -> void:
	ports.append({"type": type, "name": pname, "pos": pos})

func port_global(i: int) -> Vector3:
	return to_global(ports[i].pos)

func normal() -> Vector3:
	return global_transform.basis.z.normalized()

func nearest_port(gp: Vector3, maxd: float, want := "", free_only := false) -> int:
	var l := to_local(gp)
	var best := -1
	var bd := maxd
	for i in ports.size():
		if want != "" and ports[i].type != want: continue
		if free_only and links.has(i): continue
		var p: Vector3 = ports[i].pos
		var d := Vector2(p.x - l.x, p.y - l.y).length()
		if d < bd:
			bd = d
			best = i
	return best

func make_leds() -> void:
	led_mm = MultiMesh.new()
	led_mm.transform_format = MultiMesh.TRANSFORM_3D
	led_mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(0.012, 0.006)
	led_mm.mesh = q
	led_mm.instance_count = ports.size()
	for i in ports.size():
		var p: Vector3 = ports[i].pos
		led_mm.set_instance_transform(i, Transform3D(Basis(), p + Vector3(0, 0.0185, 0.004)))
		led_mm.set_instance_color(i, Color(0.05, 0.05, 0.05))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = led_mm
	mi.material_override = Kit.unshaded()
	add_child(mi)

func blink() -> void:
	if led_mm == null: return
	for i in ports.size():
		var c := Color(0.06, 0.07, 0.07)
		if links.has(i):
			var cb: Cable = links[i]
			if cb.type == "pwr":
				if on: c = Color(0.3, 1, 0.4)
			elif cb.broken: c = Color(1, 0.15, 0.1)
			elif cb.up:
				var u := cb.util()
				c = Color(0.2, 1, 0.45) if u < 0.8 else Color(1, 0.65, 0.1)
				if u > 0.0005 and randf() < 0.45: c = c * 0.25
		led_mm.set_instance_color(i, c)
