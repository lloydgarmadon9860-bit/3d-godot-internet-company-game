extends Node
## A robot that only follows the tutorial's instructions, from a new game to the last lesson.
## If it gets stuck, the tutorial is broken. Money and reputation are topped up to save time.
## Run: godot --headless --fixed-fps 60 res://tests/guide.tscn      Overwrites the save file.

var m: Node3D
var p: Player
var g: Guide

func frames(n: int) -> void:
	for i in n: await get_tree().physics_frame

func look_at_point(from: Vector3, at: Vector3) -> void:
	p.position = from
	p.velocity = Vector3.ZERO
	var d := at - (from + Vector3(0, 1.62, 0))
	p.rotation.y = atan2(-d.x, -d.z)
	p.cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	await frames(2)

## Find a place to stand where the crosshair really hits the marker.
func reach(at: Vector3) -> bool:
	for r in [1.0, 1.7, 2.6, 0.7, 4.5, 7.0, 10.0]:
		for k in 16:
			var a := TAU * k / 16
			var s := Vector3(at.x + sin(a) * r, 0.08, at.z + cos(a) * r)
			if absf(at.z - 5.85) < 0.01 and s.z > 5.4: continue   # the wall box: from inside
			if absf(s.z - 6.1) < 0.6 or not World.LIMIT.has_point(Vector2(s.x, s.z)): continue
			await look_at_point(s, at)
			if g.aim_matches(): return true
	return false

func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	m.start(false, "Packetline")
	p = m.player
	g = m.hud.guide
	var same := 0
	var before := ""
	var seen := {}
	var lesson := -1
	var actions := 0
	while G.step < g.lessons.size():
		if not G.safe:   # keep random trouble out of this test
			G.event_t = 100
		if G.step != lesson:
			lesson = G.step
			seen.clear()
			print("lesson %d: %s" % [lesson + 1, g.lesson().title])
			if lesson >= 11: G.cash = maxf(G.cash, 20000)
			if lesson >= 15: G.rep = maxf(G.rep, 55)
		g.refresh()
		if g.now.is_empty(): continue
		var text: String = g.now.text
		seen[text] = seen.get(text, 0) + 1
		same = seen[text]
		if text != before: print("      ", text)
		before = text
		if same > 14:
			print("FAIL  stuck in lesson %d at: %s   target %s, aim %s" % [lesson + 1, text, g.now.at, p.aim])
			return done(1)
		var at: Variant = g.now.at
		actions += 1
		if at is Dictionary:
			m.hud.open_noc(at.tab)
			await frames(2)
			var c := g.find_ui(at.id)
			if c == null or (c is Button and c.disabled):
				print("      (no button %s yet)" % at.id)
				for i in 5: G.tick()
			else: (c as Button).pressed.emit()
			m.hud.close_noc()
			await frames(2)
		elif at == null:
			if text.begins_with("Look"): p.look(Vector2(300, 0))
			elif text.contains("not the cable"): p.undo()
			for i in 4: G.tick()
			await frames(2)
		elif at.distance_to(Vector3(2.9, 1.3, 6.4)) < 0.1 or (text.begins_with("Walk to the orange") and p.carry == ""):
			p.position = Vector3(at.x, 0.1, at.z + (1.2 if at.z > 5 else 0.0))   # just walk there
			await frames(2)
		else:
			if await reach(at):
				if p.aim.get("kind") == "cable":
					G.repaired(p.aim.v)
				elif g.now.pull: p.pull()
				else: p.use()
			for i in 3: G.tick()
			await frames(2)
	print("finished every lesson in %d actions, day %d" % [actions, int(G.clock)])
	# a save must come back to the same lesson, and an old save must find its place
	G.step = 9
	G.step_id = "house"
	G.save_game()
	m.start(true, "")
	if G.step != 9: return done(1)
	print("ok    save remembers the lesson")
	var o: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(G.SAVE))
	o.erase("lesson")
	o.erase("flags")
	o.cables = o.cables.filter(func(c): return not str(c[2]).begins_with("site") and not str(c[0]).begins_with("site"))
	for c in o.contracts: if c.id == "host0": c.status = "lead"
	FileAccess.open(G.SAVE, FileAccess.WRITE).store_string(JSON.stringify(o))
	m.start(true, "")
	await frames(400)
	print("old save without the house cable opens lesson: ", g.lesson().id)
	done(0 if g.lesson().id == "house" else 1)

func done(code: int) -> void:
	print("DONE, %d failed" % code)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(G.SAVE))
	get_tree().quit(code)
