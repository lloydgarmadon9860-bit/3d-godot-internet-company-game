extends Node
## Company state, money, customers, random events and saving. Autoloaded as "G".

signal changed
signal toast(text: String, bad: bool)

const DAY := 300.0   # seconds in one game day
const SAVE := "user://packetline.json"

var playing := false
var touch_mode := false   # turned on by the first finger tap
var company := "Packetline"
var cash := 5000.0
var rep := 0.0
var clock := 0.36
var temp := 21.0
var cooling := 2500.0
var loan := 0.0
var transit := {"tA": 0, "tB": -1}
var dns: Array = []
var contracts: Array = []
var counters := {}
var racks := {}
var hosts := {}
var handoffs: Array = []
var cables: Array = []
var boxes: Array = []     # delivered, not installed
var grid_up := true
var grid_t := 0.0
var outage := ""
var outage_t := 0.0
var ddos := {}
var event_t := 150.0
var income := 0.0         # dollars per day, live
var costs := 0.0
var step := 0             # tutorial lesson, see guide.gd
var flags := {}           # small things the player has done once
var safe := true          # no disasters while the first lessons are running
var dirty := false
var world: Node3D
var player: Node3D
var net := Net.new()
var step_id := ""         # name of the lesson, kept in the save file
var _acc := 0.0
var _save_t := 0.0

# ---------------------------------------------------------------- helpers
func devices() -> Array:
	return hosts.values().filter(func(h): return h is Device)

func hour() -> float:
	return fmod(clock, 1.0) * 24.0

func domain() -> String:
	var s := ""
	for ch in company.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"): s += ch
	return (s if s != "" else "packetline") + ".net"

func money(v: float) -> String:
	var s := str(absi(int(v)))
	var o := ""
	while s.length() > 3:
		o = "," + s.right(3) + o
		s = s.left(-3)
	return ("-$" if v <= -1 else "$") + s + o

func speed(m: float) -> String:
	return "%.1f Gbps" % (m / 1000.0) if m >= 1000 else "%d Mbps" % int(m)

func say(t: String, bad := false) -> void:
	toast.emit(t, bad)

func spend(v: float) -> bool:
	if cash < v:
		say("Not enough cash: you need %s" % money(v), true)
		Sfx.play("bad")
		return false
	cash -= v
	return true

func ram_used(s: String) -> int:
	var r := Catalog.RAM_DNS if s in dns else 0
	for c in contracts:
		if c.kind != "host": continue
		if s in c.web: r += Catalog.RAM_WEB
		if c.dbs == s: r += Catalog.RAM_DB
	return r

func servers() -> Array:
	return devices().filter(func(d): return d.kind == "server")

func live(kind := "") -> int:
	return contracts.filter(func(c): return c.status == "active" and c.q > 0.5 and (kind == "" or c.kind == kind)).size()

# ---------------------------------------------------------------- setup
func reset(co: String) -> void:
	company = co
	cash = 5000.0; rep = 0.0; clock = 0.36; temp = 21.0; cooling = 2500.0; loan = 0.0
	transit = {"tA": 0, "tB": -1}
	dns = []; contracts = []; counters = {}; boxes = []
	racks = {}; hosts = {}; handoffs = []; cables = []
	grid_up = true; outage = ""; ddos = {}; event_t = 150.0; step = 0; flags = {}; safe = true
	for i in Catalog.SITES.size():
		var s: Dictionary = Catalog.SITES[i]
		contracts.append({"kind": "isp", "id": "isp%d" % i, "name": s.name, "site": "site%d" % i, "mbps": float(s.mbps), "pay": s.pay, "bonus": s.bonus, "need": s.need})
	for i in Catalog.HOSTING.size():
		var s: Dictionary = Catalog.HOSTING[i]
		var c := s.duplicate()
		c.merge({"kind": "host", "id": "host%d" % i, "web": [], "dbs": ""})
		c.domain = str(s.domain).replace("{co}", domain())
		contracts.append(c)
	for c in contracts:
		c.merge({"status": "hidden", "q": 0.0, "ms": 0.0, "now": 0.0, "sat": 1.0, "state": "", "paid": false, "down": 0.0, "spike": 1.0, "spike_t": 0.0})
	leads(true)

func leads(quiet := false) -> void:
	var names: Array = []
	for c in contracts:
		if c.status == "hidden" and rep >= c.need:
			c.status = "lead"
			dirty = true
			names.append(c.name)
	if not quiet and not names.is_empty(): say("New customers waiting: %s" % ", ".join(names))

# ---------------------------------------------------------------- actions
func buy(t: String) -> bool:
	if boxes.size() >= 8:
		say("The delivery pad is full. Install something first.", true)
		return false
	if not spend(Catalog.DEV[t].price): return false
	boxes.append(t)
	world.refresh_boxes()
	Sfx.play("cash")
	say("%s delivered to the pad by the door" % Catalog.DEV[t].name)
	changed.emit()
	return true

func buy_rack() -> void:
	if racks.size() - 2 >= 5:
		say("The server room is full.", true)
	elif spend(Catalog.RACK_PRICE):
		world.add_rack(racks.size() - 2)
		Sfx.play("cash")
		changed.emit()

func install(t: String, rack: Rack, u: int, id := "") -> Device:
	var sp: Dictionary = Catalog.DEV[t]
	if not rack.is_free(u, sp.u): return null
	if id == "":
		counters[sp.prefix] = int(counters.get(sp.prefix, 0)) + 1
		id = "%s%d" % [sp.prefix, counters[sp.prefix]]
	var d := Device.new()
	d.setup(t, id)
	d.rack = rack
	d.u = u
	d.on = false
	d.position = rack.slot_pos(u, sp.u)
	rack.add_child(d)
	for i in sp.u: rack.used[u + i] = id
	hosts[id] = d
	Sfx.play("clunk")
	changed.emit()
	return d

func uninstall(d: Device) -> bool:
	if not d.links.is_empty():
		say("Unplug every cable from %s first" % d.nid, true)
		return false
	for i in d.spec.u: d.rack.used.erase(d.u + i)
	hosts.erase(d.nid)
	dns.erase(d.nid)
	for c in contracts:
		if c.kind == "host":
			c.web.erase(d.nid)
			if c.dbs == d.nid: c.dbs = ""
	d.queue_free()
	Sfx.play("clunk")
	changed.emit()
	return true

## Returns "" when it works, or the reason it does not.
func connect_cable(a: PortHost, ai: int, b: PortHost, bi: int, way: Array, color: int, free := false) -> String:
	if a == b: return "That is the same device"
	var t: String = a.ports[ai].type
	if b.ports[bi].type != t: return "Wrong plug: this is a %s cable" % Catalog.CABLE[t].name
	if a.links.has(ai) or b.links.has(bi): return "That port is already in use"
	if t == "pwr" and (a.kind == "pdu") == (b.kind == "pdu"): return "Plug the power cord into the rack's power strip"
	if t == "pwr" and (a if a.kind != "pdu" else b).rack.pdu != (b if a.kind != "pdu" else a): return "Use the power strip in the same rack"
	var c := Cable.new()
	c.a = a; c.ai = ai; c.b = b; c.bi = bi
	c.type = t; c.way = way; c.color = color
	c.pts = Cable.path_points(a.port_global(ai), a.normal(), way, b.port_global(bi), b.normal(), 0)
	c.measure()
	if not free:
		var err := ""
		if t == "rj" and c.length > Catalog.CAT6_MAX: err = "%d m is too long for copper (max 100 m). Use fibre." % int(c.length)
		elif cash < c.length * Catalog.CABLE[t].cost: err = "Not enough cash for %d m of cable" % int(c.length)
		if err != "":
			c.free()
			return err
		cash -= c.length * Catalog.CABLE[t].cost
	a.links[ai] = c
	b.links[bi] = c
	cables.append(c)
	world.cable_root.add_child(c)
	c.rebuild()
	dirty = true
	return ""

func remove_cable(c: Cable) -> void:
	c.a.links.erase(c.ai)
	c.b.links.erase(c.bi)
	cables.erase(c)
	c.queue_free()
	Sfx.play("unplug")
	dirty = true

func accept(c: Dictionary) -> void:
	c.status = "active"
	c.sat = 1.0
	c.down = 0.0
	c.state = "Waiting for you to connect it"
	Sfx.play("cash")
	changed.emit()

func toggle_role(role: String, s: String, c := {}) -> void:
	var need: int = {"dns": Catalog.RAM_DNS, "web": Catalog.RAM_WEB, "db": Catalog.RAM_DB}[role]
	var has: bool = s in dns if role == "dns" else (s in c.web if role == "web" else c.dbs == s)
	if not has and ram_used(s) + need > hosts[s].spec.ram:
		say("%s does not have %d GB of free RAM" % [s, need], true)
		return
	match role:
		"dns", "web":
			var l: Array = dns if role == "dns" else c.web
			if has: l.erase(s)
			else: l.append(s)
		"db": c.dbs = "" if has else s
	Sfx.play("click")
	changed.emit()

func set_transit(h: String, tier: int) -> void:
	transit[h] = tier
	Sfx.play("cash")
	changed.emit()

func buy_cooling() -> void:
	if spend(Catalog.COOL_PRICE):
		cooling += Catalog.COOL_STEP
		Sfx.play("cash")
		changed.emit()

func take_loan() -> void:
	loan = 2400.0
	cash += 2000.0
	Sfx.play("cash")
	changed.emit()

func scrub() -> void:
	if not ddos.is_empty() and spend(300):
		ddos = {}
		say("Attack traffic filtered out. Links are clear again.")
		Sfx.play("good")
		changed.emit()

func repaired(c: Cable) -> void:
	c.set_broken(false)
	flags.spliced = true
	rep += 0.5
	Sfx.play("good")
	say("Cable spliced. Link restored.")
	dirty = true

func reboot(d: Device) -> void:
	d.crashed = false
	flags.rebooted = true
	d.on = false
	d.boot = 0.0
	Sfx.play("click")
	say("%s is restarting" % d.nid)

# ---------------------------------------------------------------- simulation
func _process(dt: float) -> void:
	if not playing: return
	_acc += dt
	_save_t += dt
	if _acc >= 1.0:
		_acc -= 1.0
		tick()
	if _save_t > 45:
		_save_t = 0
		save_game()

func tick() -> void:
	clock += 1.0 / DAY
	var watts := 0.0
	for d: Device in devices():
		d.step(1.0)
		if d.on and not d.rack.outdoor: watts += d.spec.watts
	var target := 21.0 + maxf(0, watts - cooling) / 130.0 + (0.0 if grid_up else 6.0)
	temp = lerpf(temp, target, 0.03)
	net.tick()
	income = 0.0
	for c in contracts:
		if c.status != "active": continue
		if c.spike_t > 0:
			c.spike_t -= 1
			if c.spike_t <= 0: c.spike = 1.0
		c.sat = move_toward(c.sat, c.q, 0.02)
		if c.q > 0.6 and not c.paid:
			c.paid = true
			c.sat = 1.0
			cash += c.bonus
			rep += 3.0 if c.kind == "isp" else 4.0
			say("%s is live! +%s install fee" % [c.name, money(c.bonus)])
			Sfx.play("good")
			dirty = true
		if c.paid:
			income += c.pay * c.q
			rep += (c.q - 0.6) * 0.0012
			c.down = c.down + 1.0 if c.q < 0.2 and not safe else 0.0
			if c.down == 90: say("%s is furious about the outage" % c.name, true)
			if c.down >= 240:
				c.status = "lead"
				c.down = 0.0
				rep -= 4.0
				say("%s cancelled. Win them back in Customers." % c.name, true)
				Sfx.play("bad")
				dirty = true
	rep = clampf(rep, 0, 100)
	costs = watts * 0.12 + (120.0 if loan > 0 else 0.0)
	for h in transit:
		if transit[h] >= 0: costs += Catalog.TRANSIT[transit[h]].day
	if loan > 0: loan = maxf(0, loan - 120.0 / DAY)
	cash += (income - costs) / DAY
	leads()
	events()
	if dirty:
		dirty = false
		changed.emit()

func events() -> void:
	if grid_t > 0:
		grid_t -= 1
		if grid_t <= 0:
			grid_up = true
			say("Mains power is back")
	if outage_t > 0:
		outage_t -= 1
		if outage_t <= 0:
			outage = ""
			say("Carrier link restored")
	if not ddos.is_empty():
		ddos.t -= 1
		if ddos.t <= 0: ddos = {}
	for d: Device in devices():   # heat kills hardware
		if d.on and d.type != "ups" and not d.rack.outdoor and temp > 32 and randf() < (temp - 32) * 0.0006: crash(d, "overheated")
	if safe or live() < 3: return
	event_t -= 1
	if event_t > 0: return
	event_t = randf_range(110, 190)
	fire_event(["cut", "cut", "crash", "viral", "viral", "ddos", "power", "carrier"].pick_random())

func crash(d: Device, why: String) -> void:
	d.crashed = true
	d.on = false
	say("%s %s. Press E on it to restart." % [d.nid, why], true)
	Sfx.play("bad")
	dirty = true

func fire_event(e: String) -> void:
	match e:
		"cut":
			var l := cables.filter(func(c): return c.length > 25 and not c.broken and c.type != "pwr")
			if l.is_empty(): return
			var c: Cable = l.pick_random()
			var t := 0.5
			for i in 20:   # somewhere outdoors that a person can reach
				t = randf_range(0.2, 0.97)
				if c.at(c.length * t).z > 7.0: break
			c.set_broken(true, t)
			var who: PortHost = c.b if c.b.kind == "site" else c.a
			say("Cable cut! The line at %s is down. Go outside and splice it." % who.title, true)
			Sfx.play("bad")
		"crash":
			var l := devices().filter(func(d): return d.on and d.type != "ups")
			if not l.is_empty(): crash(l.pick_random(), "crashed")
		"viral":
			var l := contracts.filter(func(c): return c.status == "active" and c.kind == "host" and c.q > 0.5)
			if l.is_empty(): return
			var c: Dictionary = l.pick_random()
			c.spike = 3.0
			c.spike_t = 90.0
			say("%s is going viral: traffic x3. Add web servers to share the load." % c.name)
			Sfx.play("ring")
		"ddos":
			var l := contracts.filter(func(c): return c.status == "active" and c.kind == "host" and c.q > 0.5)
			if l.is_empty() or rep < 15: return
			var c: Dictionary = l.pick_random()
			ddos = {"target": c, "mbps": 4000.0, "t": 120}
			say("DDoS attack on %s! Junk traffic is filling your internet link. Laptop > Network to filter it." % c.domain, true)
			Sfx.play("bad")
		"power":
			grid_up = false
			grid_t = 60
			say("Power cut! Only racks with a UPS stay up.", true)
			Sfx.play("bad")
		"carrier":
			if transit.tB < 0: return
			outage = ["tA", "tB"].pick_random()
			outage_t = 75
			say("Carrier %s has an outage. Traffic moves to the other one if it is cabled." % outage.right(1), true)
	dirty = true

# ---------------------------------------------------------------- save / load
func has_save() -> bool:
	return FileAccess.file_exists(SAVE)

func save_game() -> void:
	if not playing: return
	var bx := boxes.duplicate()
	if player and player.carry != "": bx.append(player.carry)
	var o := {"company": company, "cash": cash, "rep": rep, "clock": clock, "temp": temp, "cooling": cooling, "loan": loan, "transit": transit,
		"dns": dns, "contracts": contracts, "counters": counters, "boxes": bx, "racks": racks.size() - 2, "lesson": step_id, "flags": flags, "devices": [], "cables": []}
	for d: Device in devices(): o.devices.append([d.type, d.rack.rid, d.u, d.nid, d.crashed])
	for c: Cable in cables:
		var w := []
		for p: Vector3 in c.way: w.append([p.x, p.y, p.z])
		o.cables.append([c.a.nid, c.ai, c.b.nid, c.bi, w, c.color, c.broken, c.break_t])
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(o))

## Called by main.gd after a fresh world exists.
func load_game() -> bool:
	var o = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if typeof(o) != TYPE_DICTIONARY: return false
	cash = o.cash; rep = o.rep; clock = o.clock; temp = o.temp; cooling = o.cooling; loan = o.loan
	transit = {"tA": int(o.transit.tA), "tB": int(o.transit.tB)}
	dns = o.dns; contracts = o.contracts; counters = o.counters; boxes = o.boxes; flags = o.get("flags", {})
	step_id = o.get("lesson", "")
	for i in range(1, int(o.racks)): world.add_rack(i)
	for d in o.devices:
		var n := install(d[0], racks[d[1]], int(d[2]), d[3])
		if n: n.crashed = d[4]
	for c in o.cables:
		var w := []
		for p in c[4]: w.append(Vector3(p[0], p[1], p[2]))
		if connect_cable(hosts[c[0]], int(c[1]), hosts[c[2]], int(c[3]), w, int(c[5]), true) == "" and c[6]:
			cables[-1].set_broken(true, c[7])
	world.refresh_boxes()
	changed.emit()
	return true

func _notification(w: int) -> void:
	if w in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_GO_BACK_REQUEST]: save_game()
