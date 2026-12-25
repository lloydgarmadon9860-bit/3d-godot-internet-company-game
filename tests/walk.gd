extends Node
## Really walks (no teleporting) along routes over every kind of ground, both ways.
## Run: godot --headless --fixed-fps 60 res://tests/walk.tscn

var p: Player
var fails := 0

func walk(what: String, pts: Array) -> void:
	p.position = Vector3(pts[0].x, 0.2, pts[0].y)
	p.velocity = Vector3.ZERO
	for i in 20: await get_tree().physics_frame
	for i in range(1, pts.size()):
		var goal: Vector2 = pts[i]
		var left := int(Vector2(p.position.x, p.position.z).distance_to(goal) / 3.8 * 60 * 1.3) + 40
		while Vector2(p.position.x, p.position.z).distance_to(goal) > 0.3 and left > 0:
			left -= 1
			p.rotation.y = atan2(p.position.x - goal.x, p.position.z - goal.y)
			p.move_touch = Vector2(0, -0.9)
			await get_tree().physics_frame
		p.move_touch = Vector2.ZERO
		if left <= 0:
			fails += 1
			print("FAIL  %s: stuck at %s on the way to %s" % [what, p.position, goal])
			return
	print("ok    " + what)

func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	m.start(false, "Packetline")
	p = m.player
	G.set_process(false)
	var v := func(x: float, z: float) -> Vector2: return Vector2(x, z)
	await walk("out of the door and back in", [v.call(2.9, 3), v.call(2.9, 9), v.call(2.9, 3)])
	await walk("across the road and back", [v.call(5, 8.4), v.call(5, 25.5), v.call(5, 8.4)])
	await walk("grass into the office", [v.call(6, 7.5), v.call(2.9, 7.5), v.call(2.9, 2)])
	await walk("around the office", [v.call(-10, 8), v.call(-10, -9), v.call(10, -9), v.call(10, 8), v.call(-10, 8)])
	await walk("to the edges of the map", [v.call(-90, 9), v.call(-90, 40), v.call(-90, 68), v.call(80, 72), v.call(92, 40), v.call(92, -30), v.call(-90, -33), v.call(-90, 9)])
	await walk("whole street", [v.call(-90, 22), v.call(90, 22), v.call(90, 9.6), v.call(-90, 9.6)])
	for i in Catalog.SITES.size():
		var s: Dictionary = Catalog.SITES[i]
		var j: Vector3 = G.hosts["site%d" % i].port_global(0)
		var z: float = j.z + (-1.0 if s.side == 1 else 1.0)
		await walk("road to the jack at " + s.name, [v.call(j.x, 16), v.call(j.x, z), v.call(j.x, 16)])
	print("DONE, %d failed" % fails)
	get_tree().quit(1 if fails else 0)
