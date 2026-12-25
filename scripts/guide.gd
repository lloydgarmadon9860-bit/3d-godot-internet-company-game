class_name Guide
extends Control
## The tutorial. It looks at the real state of the game several times a second, finds the next
## small action, explains it and points at it. Nothing is scripted, so the player can do things
## in any order, undo, or load a save and still get the right next instruction.
##
## A lesson is {id, title, why, pay, subs}. subs() returns small actions: {text, done, at}.
## "at" is a place in the world (Vector3), a laptop button {tab, id}, or null.

const PRACTICE_END := "restart"   # random disasters stay off until this lesson is finished

var hud: Hud
var lessons: Array = []
var now := {}               # {text, at, n, of, title, why}
var pin := ""               # contract id the player asked for help with
var settle := 0.0
var old_save := false
var fresh := true           # this lesson has just started
var t := 0.0
var hit := false            # the crosshair is on the marker
var wants_cable := false
var hold_ok := false

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	lessons = [
		{"id": "move", "title": "Look and walk", "pay": 0, "why": "This is your server room. Everything your company runs lives here.", "subs": l_move},
		{"id": "order", "title": "Order your hardware", "pay": 0, "why": "Router: the door to the internet. Switch: many sockets. Server: runs websites.", "subs": l_order},
		{"id": "rack", "title": "Put it in the rack", "pay": 100, "why": "Racks hold the machines and give them power.", "subs": l_rack},
		{"id": "power", "title": "Turn on the power", "pay": 100, "why": "Every machine needs a power cord to the white strip on its own rack.", "subs": l_power},
		{"id": "inet", "title": "Connect to the internet", "pay": 100, "why": "A carrier sells you internet. It arrives at the box on the left wall.", "subs": l_inet},
		{"id": "switch", "title": "Router to switch", "pay": 100, "why": "The router has few sockets. The switch gives you sixteen more.", "subs": l_switch},
		{"id": "server", "title": "Switch to server", "pay": 100, "why": "Now your server can talk to the whole internet.", "subs": l_server},
		{"id": "dns", "title": "Start the DNS program", "pay": 100, "why": "DNS turns names like example.com into addresses. Without it nothing opens.", "subs": l_dns},
		{"id": "accept", "title": "Take your first customer", "pay": 0, "why": "The Nguyen family lives across the road and has no internet.", "subs": func(): return [accept_sub("isp0")]},
		{"id": "house", "title": "Bring internet to the house", "pay": 200, "why": "One long cable: switch, wall, pole, house. You only choose where it hangs.", "subs": func(): return site_subs(contract("isp0"))},
		{"id": "website", "title": "Host your first website", "pay": 150, "why": "A website is a program on your server that answers visitors.", "subs": l_website},
		{"id": "second", "title": "Connect a second customer", "pay": 200, "why": "Same job, new house. Every customer pays you each day.", "subs": func(): return grow_subs(2)},
		{"id": "ping", "title": "Test your network", "pay": 100, "why": "Real engineers use ping to see if something is reachable and how fast.", "subs": l_ping},
		{"id": "splice", "title": "Practice: repair a cut cable", "pay": 200, "why": "Storms and diggers cut cables. Customers are offline until you fix it.", "subs": l_splice},
		{"id": "restart", "title": "Practice: restart a machine", "pay": 200, "why": "A crashed machine has a red light. Everything behind it goes offline.", "subs": l_restart},
		{"id": "three", "title": "Three homes or shops online", "pay": 250, "why": "From now on real problems can happen, so keep an eye on your messages.", "subs": func(): return grow_subs(3)},
		{"id": "app", "title": "Run an app with a database", "pay": 400, "why": "Apps need two programs: a web server for visitors, a database that remembers things.", "subs": l_app},
		{"id": "ups", "title": "Survive a power cut", "pay": 300, "why": "A battery (UPS) keeps the whole rack alive for three minutes.", "subs": l_ups},
		{"id": "faster", "title": "Buy a faster internet line", "pay": 200, "why": "All your traffic shares one line. When it is full, everybody gets slow.", "subs": func(): return [{"text": "Laptop > Shop, scroll to Internet connection. Choose 1 Gbps for Carrier A.", "done": G.transit.tA >= 1, "at": ui("Shop", "transit:tA:1")}]},
		{"id": "share", "title": "Two servers, one website", "pay": 400, "why": "Two servers share the visitors. If one crashes, the site stays online.", "subs": l_share},
		{"id": "school", "title": "Connect the school", "pay": 600, "why": "A far, heavy customer. Copper stops at 100 m. Fibre has no limit here.", "subs": l_school},
		{"id": "carrier", "title": "A second carrier", "pay": 500, "why": "If one carrier fails, your traffic switches to the other by itself.", "subs": l_carrier},
		{"id": "video", "title": "Run Reelbox video", "pay": 2000, "why": "The final exam: over 3 Gbps. It needs fibre, a big server and a 10 Gbps line.", "subs": l_video},
	]

# ------------------------------------------------------------------ small helpers
func p() -> Player: return G.player

func say(s: String) -> String:
	var touch: bool = G.touch_mode
	return s.replace("{OPEN}", "Tap LAPTOP" if touch else "Press Tab for the laptop").replace("{USE}", "USE" if touch else "E").replace("{UNDO}", "UNDO" if touch else "Q").replace("{PULL}", "PULL" if touch else "X").replace("{LAPTOP}", "LAPTOP" if touch else "Tab")

func ui(tab: String, id: String) -> Dictionary: return {"tab": tab, "id": id}

func contract(id: String) -> Dictionary:
	for c in G.contracts: if c.id == id: return c
	return {}

func of_kind(k: String) -> Array: return G.devices().filter(func(d): return d.kind == k)

func has_flag(f: String) -> bool: return G.flags.get(f, false)

func port_name(h: PortHost, i: int) -> String:
	return "%s %s" % [h.nid if h is Device else h.title, h.ports[i].name]

func free_port(h: PortHost, type: String) -> int:
	if not p().cable.is_empty() and p().cable.a == h and h.ports[p().cable.ai].type == type: return p().cable.ai
	for i in h.ports.size(): if h.ports[i].type == type and not h.links.has(i): return i
	return -1

func index() -> int: return G.step

func lesson() -> Dictionary: return lessons[G.step] if G.step < lessons.size() else {}

func practice_over() -> bool:
	for i in lessons.size(): if lessons[i].id == PRACTICE_END: return G.step > i
	return true

# ------------------------------------------------------------------ building blocks
func buy_sub(type: String, have: bool) -> Dictionary:
	var d: Dictionary = Catalog.DEV[type]
	var tx := "{OPEN}, go to Shop and buy: %s, %s." % [d.name, G.money(d.price)]
	if G.cash < d.price: tx = "Save up for the %s. It costs %s and you have %s. More customers bring more money." % [d.name, G.money(d.price), G.money(G.cash)]
	return {"text": tx, "done": have or type in G.boxes or p().carry == type, "at": ui("Shop", "buy:" + type)}

func rack_subs(type: String, have: bool) -> Array:
	var nm: String = Catalog.DEV[type].name
	var i: int = G.boxes.find(type)
	return [buy_sub(type, have),
		{"text": "Go to the orange DELIVERIES pad. Aim at the box with the %s and press {USE}." % nm, "done": have or p().carry == type, "at": World.box_pos(i, type) if i >= 0 else null},
		{"text": "Carry it to the rack. Aim at the green space and press {USE}.", "done": have, "at": slot_for(type)}]

func slot_for(type: String) -> Variant:
	var n: int = Catalog.DEV[type].u
	for r: Rack in G.racks.values():
		if r.outdoor: continue
		for u in [14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0, 15, 16, 17, 18, 19]: if r.is_free(u, n): return r.to_global(r.slot_pos(u, n))
	return null

## Two actions: take a cable at one end, plug it in at the other. Works from both sides.
func pair(a: PortHost, b: PortHost, type: String, ta: String, tb: String, linked: bool) -> Array:
	wants_cable = true
	var held: bool = not p().cable.is_empty() and p().cable.a.ports[p().cable.ai].type == type and p().cable.a in [a, b]
	if held: hold_ok = true
	var ia := free_port(a, type)
	var ib := free_port(b, type)
	if not linked and (ia < 0 or ib < 0):
		var full: PortHost = a if ia < 0 else b
		return [{"text": "%s has no free %s socket. Unplug one with {PULL}, or buy more hardware." % [full.title, "gold fibre" if type == "sfp" else "copper"], "done": false, "at": full.global_position}]
	var from_b: bool = held and p().cable.a == b
	var goal: Variant = null if linked else (a.port_global(ia) if from_b else b.port_global(ib))
	return [{"text": ta, "done": linked or held, "at": null if linked else a.port_global(ia)}, {"text": tb, "done": linked, "at": goal}]

func power_subs(d: Device) -> Array:
	var i := d.ports.size() - 1
	return pair(d, d.rack.pdu, "pwr", "Aim at the black power socket on the right side of %s (%s) and press {USE}." % [d.nid, d.spec.short],
		"Now aim at a free outlet on the white power strip, right beside it. Press {USE}.", d.links.has(i))

## Everything needed to get one more machine racked, powered and on the network.
func bring_up(type: String, have: bool) -> Array:
	return wire_all() + rack_subs(type, have)

## Machines that are in a rack but still miss a power cord or a network cable.
func wire_all(net := true) -> Array:
	var list: Array = G.devices().filter(func(d): return not d.rack.outdoor)
	var cab: Dictionary = p().cable
	if not cab.is_empty() and cab.a is Device: list.sort_custom(func(x, y): return x == cab.a and y != cab.a)
	for d: Device in list:
		if not d.links.has(d.ports.size() - 1): return power_subs(d)
	if not net: return []
	for d: Device in list:
		if d.kind == "server" and d.links.size() < 2: return link_server(d)
		if d.kind == "switch" and d.links.size() < 2 and not of_kind("router").is_empty():
			var ty: String = "rj" if d.type == "switch" else "sfp"
			return pair(of_kind("router")[0], d, ty, "Take a cable from a free socket on the router.", "Plug it into the switch %s." % d.nid, false)
	return []

func first_open(subs: Array) -> Dictionary:
	for s in subs: if not s.done: return s
	return subs[-1]

func link_server(d: Device) -> Array:
	for s: Device in of_kind("switch"):
		if s.rack.outdoor or free_port(s, "rj") < 0: continue
		return pair(s, d, "rj", "Aim at a free silver socket on the switch %s and press {USE}." % s.nid, "Plug it into a silver socket on the server %s." % d.nid, false)
	return [{"text": "Your switches are full. Buy another Access Switch.", "done": false, "at": ui("Shop", "buy:switch")}]

func accept_sub(id: String) -> Dictionary:
	var c := contract(id)
	if c.status == "hidden": return {"text": "%s calls you at reputation %d. You have %d. Connect more customers and keep them online." % [c.name, c.need, int(G.rep)], "done": false, "at": null}
	return {"text": "{OPEN}, go to Customers and press Accept next to %s." % c.name, "done": c.status == "active", "at": ui("Customers", "accept:" + id)}

func role_sub(role: String, c: Dictionary) -> Dictionary:
	var done: bool = not G.dns.is_empty() if role == "dns" else (not c.web.is_empty() if role == "web" else c.dbs != "")
	var what: String = "DNS server" if role == "dns" else "%s: %s" % [c.domain, "web server" if role == "web" else "database"]
	return {"text": "Laptop > Services. Find the line \"%s\" and press your server's button so it says ON." % what, "done": done, "at": ui("Services", "role:%s:%s" % [role, c.get("id", "")])}

func room_for(ram: int) -> bool:
	return G.servers().any(func(d): return G.ram_used(d.nid) + ram <= d.spec.ram)

## The whole cable run from the switch to a building, one action at a time.
func site_subs(c: Dictionary) -> Array:
	wants_cable = true
	var h: PortHost = G.hosts[c.site]
	var ok: bool = c.q > 0.5
	var linked: bool = ok or not h.links.is_empty()
	var jack := h.port_global(0)
	var far: bool = 40.0 + absf(jack.x + 4) > 92 or c.mbps > 900
	var pl := p()
	var cab: Dictionary = pl.cable
	var type := "sfp" if far else "rj"
	var held := false
	if not cab.is_empty() and cab.a.kind in ["switch", "router"]:
		var ht: String = cab.a.ports[cab.ai].type
		held = ht == "sfp" or (ht == "rj" and not far)
		if held:
			type = ht
			hold_ok = true
	var start: Variant = null
	var from := ""
	for k in ["switch", "router"]:
		for d: Device in of_kind(k):
			if start != null or not d.on or d.rack.outdoor: continue
			var i := free_port(d, type)
			if i >= 0:
				start = d.port_global(i)
				from = d.nid
	var word := "gold (fibre)" if type == "sfp" else "silver (copper)"
	var out: Array = []
	if start == null and not linked and not held:
		var kind := "fswitch" if type == "sfp" else "switch"
		return bring_up(kind, false) if p().carry == kind or kind in G.boxes else [buy_sub(kind, false).merged({"done": false}, true)]
	out.append({"text": "Go to the rack. Aim at a free %s socket on %s and press {USE}. You now hold a cable." % [word, from], "done": linked or held, "at": start})
	var way: Array = cab.get("way", [])
	var through: bool = way.any(func(v): return v.z > 6.2)
	var cx := -4.0 if jack.x < 0 else 0.6
	out.append({"text": "Turn around. High on the wall is an ORANGE BOX: the hole to outside. Aim at it and press {USE}.", "done": linked or through, "at": Vector3(cx, 2.8, 5.85)})
	out.append({"text": "The cable is through the wall. Now walk outside through the orange door. The cable follows you.", "done": linked or pl.position.z > 6.7, "at": Vector3(2.9, 1.3, 6.4)})
	var lp: Vector3 = way[-1] if not way.is_empty() else Vector3.ZERO
	var hung: bool = lp.y > 6.0
	var reach: bool = hung and absf(lp.x - jack.x) <= 13.0
	var px: float
	if hung: px = lp.x + 16.0 * signf(jack.x - lp.x)
	else: px = -8.0 if cx < 0 else 8.0
	var tip := "Look up at the wooden pole. Aim at its top and press {USE} to hang the cable there."
	if hung: tip = "Follow the road to the next pole. Aim at its top and press {USE}. (%d m of poles to go)" % int(absf(jack.x - lp.x))
	out.append({"text": tip, "done": linked or reach, "at": Vector3(px, 6.3, 11.1)})
	var ji := 0 if type == "rj" else 1
	out.append({"text": "Walk to %s, %s. Aim at the %s socket in the white box on the front wall and press {USE}." % [c.name, "across the road" if jack.z > 16 else "on this side of the road", "left" if ji == 0 else "right"], "done": linked, "at": h.port_global(ji)})
	if linked: out.append(fix_sub(c))
	return out

func fix_sub(c: Dictionary) -> Dictionary:
	var a := advise(c)
	return {"text": a.text, "done": c.q > 0.5, "at": a.at}

func grow_subs(n: int) -> Array:
	if G.live("isp") >= n: return []
	var pick := {}
	for want in ["active", "lead"]:
		for c in G.contracts:
			if pick.is_empty() and c.kind == "isp" and c.status == want and c.q <= 0.5: pick = c
	if pick.is_empty(): return [{"text": "No new requests yet. Keep your customers online and your reputation will grow.", "done": false, "at": null}]
	return [accept_sub(pick.id)] + ([] if pick.status != "active" else site_subs(pick))

# ------------------------------------------------------------------ lessons
func l_move() -> Array:
	return [{"text": "Look around: %s" % ("slide your right thumb over the screen." if G.touch_mode else "move the mouse, or use the arrow keys."), "done": has_flag("looked"), "at": null},
		{"text": "Walk to the orange DELIVERIES pad: %s Follow the marker." % ("push your left thumb in the direction you want." if G.touch_mode else "use W A S D."), "done": has_flag("walked"), "at": Vector3(5.6, 0.4, 3.6)}]

func l_order() -> Array:
	var out: Array = []
	for k in ["router", "switch", "server"]: out.append(buy_sub(k, not of_kind(k).is_empty()))
	return out

func l_rack() -> Array:
	var out: Array = []
	for k in ["router", "switch", "server"]: out.append_array(rack_subs(k, not of_kind(k).is_empty()))
	return out

func l_power() -> Array:
	var ds: Array = G.devices().filter(func(d): return d.type != "ups")
	var cab: Dictionary = p().cable
	if not cab.is_empty() and cab.a is Device: ds.sort_custom(func(x, y): return x == cab.a and y != cab.a)
	var out: Array = []
	for d in ds: out.append_array(power_subs(d))
	out.append({"text": "Starting up. Wait for the green lights.", "done": ds.all(func(d): return d.on or d.crashed), "at": null})
	return out

func l_inet() -> Array:
	var rs := of_kind("router")
	if rs.is_empty(): return rack_subs("router", false)
	var ok: bool = rs.any(func(d): return not G.net.path(d.nid, "inet").is_empty())
	var out := pair(rs[0], G.hosts.tA, "sfp", "Aim at a gold socket (sfp1) on the router %s and press {USE}. You now hold a fibre cable." % rs[0].nid,
		"Go to the white box INTERNET CARRIER A on the left wall. Aim at its gold socket and press {USE}.", ok or G.hosts.tA.links.has(0))
	if not ok and G.hosts.tA.links.has(0): out.append(device_sub(rs[0]))
	return out

func l_switch() -> Array:
	var rs := of_kind("router")
	var ss := of_kind("switch")
	if rs.is_empty(): return rack_subs("router", false)
	if ss.is_empty(): return rack_subs("switch", false)
	var ok := false
	for r in rs: for c: Cable in r.links.values(): if c.other(r).kind == "switch": ok = true
	return pair(rs[0], ss[0], "rj", "Aim at a silver socket (eth1) on the router %s and press {USE}." % rs[0].nid, "Plug the other end into any silver socket on the switch %s." % ss[0].nid, ok)

func l_server() -> Array:
	var sv: Array = G.servers()
	if sv.is_empty(): return rack_subs("server", false)
	if sv.any(func(d): return not G.net.route(d.nid).path.is_empty()): return []
	if sv[0].links.keys().any(func(i): return sv[0].ports[i].type != "pwr"): return [network_sub(sv[0].nid)]
	return link_server(sv[0])

func l_dns() -> Array:
	var out: Array = [role_sub("dns", {})]
	if not G.dns.is_empty() and not G.net.dns_ok(): out.append(network_sub(G.dns[0]))
	return out

func l_website() -> Array:
	var c := contract("host0")
	var out: Array = [accept_sub("host0")]
	if c.status == "active":
		out.append(role_sub("web", c))
		if not c.web.is_empty(): out.append(fix_sub(c))
		out.append({"text": "It works! Laptop > Browser: press %s to visit your own website." % c.domain, "done": has_flag("browsed"), "at": ui("Browser", "go:host0")})
	return out

func l_ping() -> Array:
	return [{"text": "Laptop > Terminal. Press the button \"ping example.com\". The number in ms is the travel time.", "done": has_flag("ping"), "at": ui("Terminal", "term:ping")},
		{"text": "Now press \"traceroute site0\" to see every machine between you and the Nguyen house.", "done": has_flag("traceroute"), "at": ui("Terminal", "term:traceroute")}]

func l_splice() -> Array:
	if has_flag("spliced"): return []
	var cut: Array = G.cables.filter(func(c): return c.broken)
	if cut.is_empty():
		var l: Array = G.cables.filter(func(c): return c.type != "pwr" and (c.a.kind == "site" or c.b.kind == "site"))
		if l.is_empty(): return []
		l[0].set_broken(true, 0.94 if l[0].b.kind == "site" else 0.06)
		G.dirty = true
		G.say("Practice: the cable at %s was just cut!" % (l[0].b if l[0].b.kind == "site" else l[0].a).title, true)
		cut = [l[0]]
	return [{"text": "Go to the sparks. Aim at them and HOLD {USE} for two seconds to join the cable again.", "done": false, "at": cut[0].at(cut[0].length * cut[0].break_t)}]

func l_restart() -> Array:
	if has_flag("rebooted"): return []
	var bad: Array = G.devices().filter(func(d): return d.crashed)
	if bad.is_empty():
		var l: Array = of_kind("switch").filter(func(d): return d.on)
		if l.is_empty(): return [{"text": "Turn on a switch first.", "done": false, "at": null}]
		G.crash(l[0], "crashed (practice)")
		bad = [l[0]]
	return [device_sub(bad[0])]

func l_app() -> Array:
	var c := contract("host2")
	var out: Array = [accept_sub("host2")]
	if c.status != "active": return out
	if c.q > 0.5: return []
	out.append_array(wire_all())
	if c.web.is_empty():
		if not room_for(Catalog.RAM_WEB): out.append_array(more_room())
		out.append(role_sub("web", c))
	elif c.dbs == "":
		if not room_for(Catalog.RAM_DB): out.append_array(more_room())
		out.append(role_sub("db", c))
	else: out.append(fix_sub(c))
	return out

func more_room() -> Array:
	var out := bring_up("server", false)
	if not ("server" in G.boxes or p().carry == "server"): out[0].text = "Your server's memory is full, so the app needs a second server. " + out[0].text
	return out

func l_share() -> Array:
	var hosts: Array = G.contracts.filter(func(c): return c.kind == "host" and c.status == "active" and not c.web.is_empty())
	if hosts.any(func(c): return c.web.size() > 1): return []
	if hosts.is_empty(): return [accept_sub("host0")]
	var c: Dictionary = hosts[0]
	var out: Array = []
	if not G.servers().any(func(d): return not d.nid in c.web and G.ram_used(d.nid) + Catalog.RAM_WEB <= d.spec.ram): out = bring_up("server", false)
	else: out = wire_all()
	out.append({"text": "Laptop > Services. At \"%s: web server\", turn on a SECOND server too. Both should say ON." % c.domain, "done": false, "at": ui("Services", "role:web:" + c.id)})
	return out

func l_ups() -> Array:
	var u: Array = of_kind("ups")
	var out := rack_subs("ups", not u.is_empty())
	if not u.is_empty(): out.append_array(power_subs(u[0]))
	return out

func l_school() -> Array:
	var c := contract("isp7")
	return [accept_sub("isp7")] + (site_subs(c) if c.status == "active" else [])

func l_carrier() -> Array:
	var out: Array = [{"text": "Laptop > Shop, scroll to Internet connection. Choose any speed for Carrier B.", "done": G.transit.tB >= 0, "at": ui("Shop", "transit:tB:0")}]
	var rs := of_kind("router")
	var linked: bool = G.hosts.tB.links.has(0)
	for r in rs: if free_port(r, "sfp") >= 0 or linked: return out + pair(r, G.hosts.tB, "sfp", "Take a fibre from a free gold socket on the router %s." % r.nid, "Plug it into INTERNET CARRIER B on the left wall.", linked)
	return out + bring_up("router2", false)

func l_video() -> Array:
	var c := contract("host6")
	if c.q > 0.95: return []
	var out: Array = [accept_sub("host6")]
	if c.status != "active": return out
	var big: Array = G.servers().filter(func(d): return d.type == "server2")
	var core: Array = of_kind("router").filter(func(d): return d.type == "router2")
	out.append_array(rack_subs("server2", not big.is_empty()))
	out.append_array(rack_subs("router2", not core.is_empty()))
	out.append_array(wire_all(false))
	if big.is_empty() or core.is_empty(): return out
	var s2: Device = big[0]
	var r2: Device = core[0]
	var ta: PortHost = G.hosts.tA
	var on_a: bool = ta.links.has(0) and ta.links[0].other(ta) == r2
	if not on_a:
		out.append({"text": "Carrier A still uses the old router. Go to its box on the left wall, aim at the plug and press {PULL} to unplug it.", "done": not ta.links.has(0), "at": ta.port_global(0)})
		if ta.links.has(0): return out
	var joined := func(a: Device, b: Device) -> bool: return a.links.values().any(func(x): return x.type != "pwr" and x.other(a) == b)
	var jobs: Array = [[r2, ta, "sfp", "Take a fibre from a gold socket on the new Core Router %s." % r2.nid, "Plug it into INTERNET CARRIER A on the left wall.", on_a],
		[r2, s2, "sfp", "Take another fibre from a gold socket on %s." % r2.nid, "Plug it into a gold socket on the big server %s." % s2.nid, joined.call(r2, s2)]]
	var sw: Array = of_kind("switch").filter(func(d): return d.type == "switch" and not d.rack.outdoor and (joined.call(r2, d) or free_port(d, "rj") >= 0))
	if not sw.is_empty(): jobs.append([r2, sw[0], "rj", "Take a copper cable from a silver socket on %s." % r2.nid, "Plug it into the switch %s, so your other customers use the new router too." % sw[0].nid, joined.call(r2, sw[0])])
	for x in jobs: out.append_array(pair(x[0], x[1], x[2], x[3], x[4], x[5]))
	out.append({"text": "Laptop > Shop, scroll to Internet connection. Choose 10 Gbps for Carrier A.", "done": G.transit.tA >= 3, "at": ui("Shop", "transit:tA:3")})
	for x in [["web", "web server", s2.nid in c.web], ["db", "database", c.dbs == s2.nid]]:
		out.append({"text": "Laptop > Services. At \"%s: %s\", turn on the big server %s." % [c.domain, x[1], s2.nid], "done": x[2], "at": ui("Services", "role:%s:%s:%s" % [x[0], c.id, s2.nid])})
	var a := advise(c)
	out.append({"text": a.text, "done": false, "at": a.at})
	return out

# ------------------------------------------------------------------ what is wrong, and how to fix it
func device_sub(d: Device) -> Dictionary:
	var mid := d.to_global(Vector3(-0.27, 0, 0))
	if d.on: return {"text": d.nid + " is running.", "done": true, "at": mid}
	if d.crashed: return {"text": "%s has crashed (red light). Go to it, aim at its name and press {USE} to restart it." % d.nid, "done": false, "at": mid}
	if not d.links.has(d.ports.size() - 1): return first_open(power_subs(d))
	if not d.rack.has_power(): return {"text": "Power cut. Wait for the mains to come back, or add a UPS battery to this rack.", "done": false, "at": null}
	return {"text": "%s is starting. Wait a few seconds." % d.nid, "done": false, "at": mid}

## Why can this machine or building not reach the internet?
func network_sub(id: String) -> Dictionary:
	var h: PortHost = G.hosts[id]
	if h is Device and not h.on: return device_sub(h)
	var lines: Array = h.links.values().filter(func(c): return c.type != "pwr")
	if lines.is_empty() and h is Device and h.kind == "server": return first_open(link_server(h))
	if lines.is_empty(): return {"text": "%s has no network cable. Connect it to a switch." % h.title, "done": false, "at": h.port_global(0)}
	for c: Cable in G.cables: if c.broken: return {"text": "A cable is cut. Go to the sparks and HOLD {USE} to repair it.", "done": false, "at": c.at(c.length * c.break_t)}
	for c: Cable in lines: if c.other(h) is Device and not c.other(h).on: return device_sub(c.other(h))
	for k in ["router", "switch"]: for d: Device in of_kind(k): if not d.on: return device_sub(d)
	var rs := of_kind("router")
	if rs.is_empty(): return {"text": "You have no router. Buy one in the Shop.", "done": false, "at": ui("Shop", "buy:router")}
	if G.net.route(id).router == "":
		return {"text": "There is no cable path from here to your router %s. Connect the switch to a silver socket on the router." % rs[0].nid, "done": false, "at": rs[0].global_position}
	if G.net.route(id).path.is_empty():
		if G.outage != "": return {"text": "Your carrier has an outage. Wait, or cable up the second carrier.", "done": false, "at": null}
		return {"text": "The router is not connected to the internet. Run a fibre from its gold socket to CARRIER A on the left wall.", "done": false, "at": G.hosts.tA.port_global(0)}
	return {"text": "Connected. It goes live in a moment.", "done": true, "at": null}

## Finds the tightest spot on the way and says what to do about it.
func slow_sub(id: String) -> Dictionary:
	var path: Array = G.net.route(id).path
	var worst := 0.0
	var res := {"text": "The network is busy.", "done": false, "at": null}
	for i in path.size() - 1:
		var e: Dictionary = G.net.edges.get(G.net.key(path[i], path[i + 1]), {})
		if e.is_empty(): continue
		var u: float = maxf(e.load[0], e.load[1]) / e.cap
		if u <= worst: continue
		worst = u
		if path[i + 1] == "inet" or path[i] == "inet": res = {"text": "Your internet line is full. Buy a faster one: Laptop > Shop > Internet connection.", "done": false, "at": ui("Shop", "transit:tA:")}
		else: res = {"text": "The cable between %s and %s is full. Use a fibre (gold sockets), or plug in a second cable next to it." % [G.hosts[path[i]].nid if G.hosts[path[i]] is Device else G.hosts[path[i]].title, G.hosts[path[i + 1]].nid if G.hosts[path[i + 1]] is Device else G.hosts[path[i + 1]].title], "done": false, "at": G.hosts[path[i]].global_position}
	for n in path:
		if n != "inet" and G.hosts[n].kind == "router" and G.hosts[n].routed / G.hosts[n].spec.fwd > worst:
			worst = G.hosts[n].routed / G.hosts[n].spec.fwd
			res = {"text": "The router %s is at its limit. A Core Router can handle 40 Gbps." % n, "done": false, "at": ui("Shop", "buy:router2")}
	return res

func advise(c: Dictionary) -> Dictionary:
	if c.q > 0.97: return {"text": "Everything works.", "done": true, "at": null}
	if c.kind == "isp":
		if G.hosts[c.site].links.is_empty():
			for s in site_subs(c): if not s.done: return s
		if c.q > 0: return slow_sub(c.site)
		var n := network_sub(c.site)
		return n if not n.done or G.net.dns_ok() else dns_fix()
	if c.web.is_empty(): return role_sub("web", c)
	if not G.net.dns_ok(): return dns_fix()
	for s in c.web:
		var n := network_sub(s)
		if not n.done and c.q <= 0: return n
	if c.db and c.dbs == "": return role_sub("db", c)
	if c.db and c.q <= 0:
		var n := network_sub(c.dbs)
		if not n.done: return n
	if c.q > 0:
		for s in c.web + ([c.dbs] if c.db else []):
			var d: Device = G.hosts[s]
			if d.cpu > d.spec.cores: return {"text": "%s has too much work. Turn on another server for this website in Services." % s, "done": false, "at": ui("Services", "role:web:" + c.id)}
		return slow_sub(c.web[0])
	return {"text": "Starting. It goes live in a moment.", "done": false, "at": null}

func dns_fix() -> Dictionary:
	if G.dns.is_empty(): return role_sub("dns", {})
	return network_sub(G.dns[0])

# ------------------------------------------------------------------ running
func problems() -> Array:
	return G.contracts.filter(func(c): return c.status == "active" and c.q < 0.97)

func skip() -> void:
	pin = ""
	G.step = mini(G.step + 1, lessons.size())
	fresh = true
	refresh()

func refresh() -> void:
	now = {}
	wants_cable = false
	hold_ok = false
	var subs: Array = []
	var ttl := ""
	var why := ""
	if pin != "":
		var c := contract(pin)
		if c.is_empty() or c.status != "active" or c.q > 0.97:
			if not c.is_empty() and c.q > 0.97: G.say("%s is fine again." % c.name)
			pin = ""
		else:
			subs = [advise(c)]
			ttl = "Fixing: " + c.name
			why = c.state
	if pin == "":
		if G.step >= lessons.size(): return
		var l := lesson()
		subs = l.subs.call()
		ttl = l.title
		why = l.why
		if subs.all(func(s): return s.done):
			finish(l)
			return
		fresh = false
	var n := 0
	for s in subs:
		n += 1
		if s.done: continue
		now = {"text": s.text, "at": s.at, "n": n, "of": subs.size(), "title": ttl, "why": why}
		break
	if now.is_empty():
		now = {"text": subs[-1].text, "at": subs[-1].at, "n": n, "of": n, "title": ttl, "why": why}
	# things in your hands that do not fit the next action
	if not now.at is Dictionary:
		if p().carry != "":
			now.text = "You are carrying: %s. Aim at the green space in the rack and press {USE}." % Catalog.DEV[p().carry].name
			now.at = slot_for(p().carry)
		elif not p().cable.is_empty() and not hold_ok and now.at != null:
			now.text = "That is not the cable we need now. Press {UNDO} until your hands are empty."
			now.at = null
	now.pull = now.text.contains("press {PULL}")
	now.text = say(now.text)

func finish(l: Dictionary) -> void:
	G.step += 1
	if not fresh:   # lessons that were already true when they started pass quietly
		if l.pay > 0: G.cash += l.pay
		Sfx.play("good")
		hud.banner("Lesson done: %s" % l.title, "+%s" % G.money(l.pay) if l.pay > 0 else ("%d of %d" % [G.step, lessons.size()]))
	fresh = true

func _process(dt: float) -> void:
	visible = G.playing and hud.menu == null
	if not visible: return
	if settle > 0:   # after loading, give machines time to start before judging anything
		settle -= dt
		if settle <= 0 and old_save:
			G.flags.merge({"looked": true, "walked": true, "browsed": true, "ping": true, "traceroute": true})
			var keep := G.step
			while G.step < lessons.size() and not lesson().id in ["splice", "restart"] and lesson().subs.call().all(func(s): return s.done): G.step += 1
			if G.step == keep: fresh = true
			G.flags.erase("ping")
			G.flags.erase("traceroute")
		queue_redraw()
		return
	if not has_flag("walked") and Vector2(p().position.x - 5.6, p().position.z - 3.6).length() < 2.6: G.flags.walked = true
	t -= dt
	if t <= 0:
		t = 0.12
		refresh()
	queue_redraw()

# ------------------------------------------------------------------ the marker
func aim_matches() -> bool:
	if not now.get("at") is Vector3: return false
	var a: Dictionary = p().aim
	var at: Vector3 = now.at
	match a.get("kind", ""):
		"port": return a.host.port_global(a.port).distance_to(at) < (0.2 if a.host.kind in ["site", "handoff"] else 0.03) or (a.host.kind == "pdu" and at.distance_to(a.host.port_global(a.port)) < 1.2)
		"clip": return a.ok and (Vector2(a.pts[0].x - at.x, a.pts[0].z - at.z).length() < 1.2 and a.what != "surface")
		"slot": return a.ok
		"box": return World.box_pos(a.v, G.boxes[a.v]).distance_to(at) < 0.1
		"device": return a.host.to_global(Vector3(-0.27, 0, 0)).distance_to(at) < 0.02
		"cable": return true
	return false

func find_ui(id: String) -> Control:
	return search(hud.noc, id)

func search(n: Node, id: String) -> Control:
	for c in n.get_children():
		if c is Control and c.has_meta("hint") and str(c.get_meta("hint")).begins_with(id): return c
		var r := search(c, id)
		if r: return r
	return null

func ring_ui(c: Control, clip := Rect2()) -> void:
	var r := c.get_global_rect()
	if clip.size.x > 0 and not clip.intersects(r):   # scrolled out of view
		var down := r.position.y > clip.position.y
		arrow(Vector2(clip.get_center().x, clip.end.y - 40 if down else clip.position.y + 40), Vector2(0, 1 if down else -1), 1.4)
		return
	var g := 4.0 + sin(Time.get_ticks_msec() * 0.007) * 3.0
	draw_rect(r.grow(g), Hud.AMB, false, 3.0)

func arrow(at: Vector2, dir: Vector2, s := 1.0) -> void:
	var side := dir.orthogonal()
	var pts := PackedVector2Array([at + dir * 20 * s, at - dir * 8 * s + side * 16 * s, at - dir * 1 * s, at - dir * 8 * s - side * 16 * s])
	draw_colored_polygon(pts, Hud.AMB)
	pts.append(pts[0])
	draw_polyline(pts, Hud.INK, 2.0, true)

func _draw() -> void:
	hit = false
	if now.is_empty() or settle > 0: return
	var at: Variant = now.at
	var noc := hud.noc
	if noc.visible:
		if at is Dictionary:
			if noc.tab != at.tab: ring_ui(noc.nav[at.tab])
			else:
				var c := find_ui(at.id)
				if c: ring_ui(c, noc.body.get_global_rect())
		elif at != null: ring_ui(noc.close_btn)
		return
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.007)
	if at is Dictionary:
		if hud.touch: draw_arc(hud.pad_center(Hud.PADS[3]), 50 + pulse * 8, 0, TAU, 48, Hud.AMB, 4, true)
		return
	if at == null: return
	hit = aim_matches()
	var cam: Camera3D = p().cam
	var l: Vector3 = cam.global_transform.affine_inverse() * at
	var f := get_theme_default_font()
	var dist: float = cam.global_position.distance_to(at)
	var mid := size / 2
	var pos := cam.unproject_position(at) if l.z < -0.05 else Vector2(-1, -1)
	var col := Hud.MINT if hit else Hud.AMB
	if l.z < -0.05 and Rect2(Vector2(30, 60), (size - Vector2(60, 90)).max(Vector2.ONE)).has_point(pos):
		var r := clampf(150.0 / dist, 13, 42) + pulse * 5
		draw_arc(pos, r, 0, TAU, 48, Hud.INK, 7, true)
		draw_arc(pos, r, 0, TAU, 48, col, 4, true)
		if not hit: arrow(pos - Vector2(0, r + 26 + pulse * 8), Vector2.DOWN, 0.8)
		var tx := say("Press {PULL}" if now.get("pull", false) else "Press {USE}") if hit else "%d m" % maxi(1, int(dist))
		var ty := -r - 14 if hit else r + 22   # above the ring, clear of the socket details
		draw_string_outline(f, pos + Vector2(-60, ty), tx, HORIZONTAL_ALIGNMENT_CENTER, 120, 17, 8, Hud.INK)
		draw_string(f, pos + Vector2(-60, ty), tx, HORIZONTAL_ALIGNMENT_CENTER, 120, 17, col)
	else:   # not on screen: an arrow around the middle shows which way to turn
		var d := Vector2(l.x, -l.y)
		if l.z > 0: d = Vector2(signf(l.x) if l.x != 0 else 1.0, 0.0)
		d = d.normalized()
		var q := mid + d * minf(size.x, size.y) * 0.27
		arrow(q, d, 1.3)
		draw_string_outline(f, q - d * 34 + Vector2(-60, 6), "%d m" % int(dist), HORIZONTAL_ALIGNMENT_CENTER, 120, 16, 8, Hud.INK)
		draw_string(f, q - d * 34 + Vector2(-60, 6), "%d m" % int(dist), HORIZONTAL_ALIGNMENT_CENTER, 120, 16, col)
	if hit and hud.touch: draw_arc(hud.pad_center(Hud.PADS[1 if now.get("pull", false) else 0]), 56 + pulse * 8, 0, TAU, 48, Hud.MINT, 5, true)
