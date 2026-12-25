extends Node
## Plays the first tasks through the real player controls, then checks the simulation.
## Run: godot --headless res://tests/smoke.tscn
## Add "-- shots=/some/folder" (without --headless) to save pictures. Overwrites the save file.

var m: Node3D
var p: Player
var fails := 0
var shots := ""

func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok: fails += 1

func shot(n: String) -> void:
	if shots == "": return
	for i in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots + "/" + n + ".png")

func aim(pos: Vector3, target: Vector3) -> void:
	p.position = pos
	p.velocity = Vector3.ZERO
	var d := target - (pos + Vector3(0, 1.62, 0))
	p.rotation.y = atan2(-d.x, -d.z)
	p.cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	for i in 3: await get_tree().physics_frame

func click(pos: Vector3, target: Vector3, want: String) -> void:
	await aim(pos, target)
	if p.aim.get("kind") != want: check(false, "aim at %s, got %s" % [want, p.aim])
	p.use()

func front(h: PortHost, i: int, dist := 0.8) -> Vector3:
	var g := h.port_global(i) + h.normal() * dist
	g.y = 0.1
	return g

func plug(a: PortHost, ai: int, b: PortHost, bi: int) -> void:
	var n := G.cables.size()
	await click(front(a, ai), a.port_global(ai), "port")
	await click(front(b, bi), b.port_global(bi), "port")
	check(G.cables.size() == n + 1, "cable %s:%s to %s:%s" % [a.nid, a.ports[ai].name, b.nid, b.ports[bi].name])

func secs(n: int) -> void:
	for i in n: G.tick()
	await get_tree().process_frame

func dev(id: String) -> Device:
	return G.hosts[id]

func pw(d: Device) -> int:
	return d.ports.size() - 1

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="): shots = a.trim_prefix("shots=")
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await shot("00_menu")
	m.start(false, "Packetline")
	p = m.player
	G.set_process(false)
	await shot("01_start")
	m.hud.open_noc("Shop")
	await shot("02_shop")
	m.hud.close_noc()
	for t in ["router", "switch", "server"]: check(G.buy(t), "buy " + t)
	var rk: Rack = G.racks.rack1
	for i in 3:
		await click(Vector3(4.6, 0.1, 2.2), Vector3(4.6, 0.25, 3.2), "box")
		await aim(rk.to_global(Vector3(0, 0, 1.6)), rk.to_global(rk.slot_pos([17, 15, 12][i], 1)))
		if i == 1: await shot("03_install")
		p.use()
	check(G.devices().size() == 3, "three devices racked")
	if G.devices().size() < 3: return finish()
	for i in 3: await plug(G.devices()[i], pw(G.devices()[i]), rk.pdu, 9 - i)
	secs(4)
	check(G.devices().all(func(d): return d.on), "all powered")
	await plug(dev("r1"), 0, G.hosts.tA, 0)
	await plug(dev("r1"), 2, dev("sw1"), 0)
	await plug(dev("sw1"), 2, dev("srv1"), 0)
	secs(2)
	check(not G.net.route("srv1").path.is_empty(), "server reaches the internet")
	G.toggle_role("dns", "srv1")
	G.accept(G.contracts[0])
	# pull cable to the Nguyen house, by hand
	var site: PortHost = G.hosts.site0
	await click(front(dev("sw1"), 5), dev("sw1").port_global(5), "port")
	await click(Vector3(-5.2, 0.1, -2.6), Vector3(-4.0, 2.94, -2.9), "clip")
	await click(Vector3(-4, 0.1, 3), Vector3(-4, 2.8, 5.9), "clip")
	await shot("04_pulling")
	await click(Vector3(-5, 0.1, 9), Vector3(-8, 5, 11.1), "clip")
	await aim(front(site, 0, 1.6), site.port_global(0))
	await shot("05_house")
	p.use()
	secs(3)
	check(G.contracts[0].q > 0.9, "Nguyen online: " + G.contracts[0].state)
	check(p.cable.is_empty(), "hands free")
	var web: Dictionary = G.contracts[Catalog.SITES.size()]
	G.accept(web)
	G.toggle_role("web", "srv1", web)
	secs(3)
	check(web.q > 0.9, "website: " + web.state)
	print("cash %d  rep %.1f  step %d" % [G.cash, G.rep, G.step_done])
	await aim(rk.to_global(Vector3(0.1, 0, 1.0)), rk.to_global(Vector3(0.05, 1.65, 0.4)))
	await shot("06_rack")
	await aim(Vector3(-12, 0.1, 13), Vector3(0, 2.5, 26))
	await shot("07_street")
	await aim(Vector3(0.5, 0.1, 5.0), Vector3(-1, 1.4, -5))
	await shot("08_room")
	for t in ["Customers", "Services", "Network", "Browser", "Terminal"]:
		m.hud.noc.url = web.domain
		m.hud.open_noc(t)
		if t == "Terminal":
			for c in ["ping example.com", "traceroute site0", "nslookup " + web.domain, "curl " + web.domain, "show links"]:
				m.hud.noc.term_text += "$ %s\n%s\n" % [c, m.hud.noc.run(c)]
			print(m.hud.noc.term_text)
			m.hud.noc.show_tab(t)
		await get_tree().create_timer(0.7).timeout
		await shot("09_" + t)
	m.hud.close_noc()
	# failures
	var line: Cable = site.links[0]
	line.set_broken(true, 0.93)
	secs(2)
	check(G.contracts[0].q == 0.0, "cut line: " + G.contracts[0].state)
	var bp := line.at(line.length * 0.93)
	await aim(Vector3(bp.x, 0.1, bp.z - 1.5), bp)
	await shot("10_cut")
	check(p.aim.get("kind") == "cable", "can aim at the break")
	G.repaired(line)
	line.set_broken(true, 0.62)   # up in the air, over the road
	bp = line.at(line.length * 0.62)
	await aim(Vector3(bp.x + 1.5, 0.1, bp.z), bp)
	check(p.aim.get("kind") == "cable", "can reach a break %.1f m up" % bp.y)
	G.repaired(line)
	dev("r1").crashed = true
	secs(2)
	check(web.q == 0.0, "router down: " + web.state)
	G.reboot(dev("r1"))
	secs(5)
	check(web.q > 0.9, "router back")
	G.toggle_role("dns", "srv1")
	secs(1)
	check(web.state.contains("NXDOMAIN"), "no DNS: " + web.state)
	G.toggle_role("dns", "srv1")
	# app with database, then overload
	var app: Dictionary = G.contracts[Catalog.SITES.size() + 2]
	G.accept(app)
	G.toggle_role("web", "srv1", app)
	secs(1)
	check(app.state.begins_with("502"), "no database: " + app.state)
	G.cash = 90000
	var s2: Device = G.install("server2", rk, 8)
	check(G.connect_cable(s2, pw(s2), rk.pdu, 0, [], 0) == "", "power s2")
	check(G.connect_cable(s2, 2, dev("sw1"), 7, [], 1) == "", "wire s2")
	G.toggle_role("db", "srv2", app)
	secs(5)
	check(app.q > 0.9, "app: " + app.state)
	var vid: Dictionary = G.contracts[-1]
	G.accept(vid)
	G.toggle_role("web", "srv2", vid)
	G.toggle_role("db", "srv2", vid)
	secs(3)
	check(vid.q > 0.05 and vid.q < 0.6, "video squeezed on 500 Mbps: " + vid.state)
	G.accept(G.contracts[-1])
	var far: PortHost = G.hosts.site10
	check(G.connect_cable(dev("sw1"), 9, far, 0, [Vector3(-4, 2.8, 5.7), Vector3(-4, 2.8, 6.5), Vector3(8, 6.5, 11), Vector3(-72, 6.5, 11), Vector3(56, 6.5, 11)], 2).contains("too long"), "copper limit")
	G.fire_event("power")
	secs(2)
	check(G.live() == 0, "power cut takes the room down")
	G.grid_up = true
	secs(5)
	for e in ["viral", "ddos", "crash", "carrier", "cut"]: G.fire_event(e)
	secs(300)
	print("after a day: cash %d rep %.1f live %d" % [G.cash, G.rep, G.live()])
	# save and load
	G.save_game()
	var nc := G.cables.size()
	var cash := G.cash
	m.start(true, "")
	p = m.player
	G.set_process(false)
	check(G.cables.size() == nc and G.devices().size() == 4 and absf(G.cash - cash) < 1, "save and load")
	secs(6)
	G.clock = 0.88
	await aim(Vector3(-12, 0.1, 12.4), Vector3(4, 3, 24))
	await shot("11_night")
	await aim(Vector3(-16, 0.1, 19), Vector3(-2, 3.2, 5))
	await shot("12_night_hq")
	finish()

func finish() -> void:
	print("DONE, %d failed" % fails)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(G.SAVE))
	get_tree().quit(1 if fails else 0)
