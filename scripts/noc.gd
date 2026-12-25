class_name Noc
extends Panel
## The laptop: customers, shop, services, network map, web browser, terminal.

const TABS := ["Customers", "Shop", "Services", "Network", "Browser", "Terminal"]
var hud: Hud
var tab := "Customers"
var nav := {}
var body: Control
var head: Label
var live: Array = []       # [Label, Callable] refreshed twice a second
var url := ""
var term_text := "Packetline shell. Type help for commands.\n"
var history: Array = []
var t := 0.0
var scroll_pos := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 28)
	add_theme_stylebox_override("panel", Hud.style(Color("101e25"), 12, 0, Color("35525d")))
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 18)
	h.add_theme_constant_override("separation", 22)
	add_child(h)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 176
	side.add_theme_constant_override("separation", 8)
	h.add_child(side)
	head = Hud.lab(side, "", 17, Hud.AMB, true)
	for n in TABS:
		var b := Hud.btn(side, n, func(): show_tab(n))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		nav[n] = b
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(sp)
	Hud.btn(side, "Close", func(): hud.close_noc())
	body = Control.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.clip_contents = true
	h.add_child(body)
	G.changed.connect(func(): if visible and tab in ["Customers", "Shop", "Services", "Network"]: show_tab(tab))

func open(to := "") -> void:
	visible = true
	show_tab(to if to != "" else tab)

func _process(dt: float) -> void:
	if not visible: return
	t += dt
	if t < 0.5: return
	t = 0
	head.text = "%s\n%s  (%s/day)\nReputation %d" % [G.company, G.money(G.cash), G.money(G.income - G.costs), int(G.rep)]
	for l in live:
		if is_instance_valid(l[0]): l[1].call(l[0])

func watch(l: Node, f: Callable) -> void:
	f.call(l)
	live.append([l, f])

func show_tab(n: String) -> void:
	var keep := 0
	if n == tab and body.get_child_count() > 0 and body.get_child(0) is ScrollContainer: keep = body.get_child(0).scroll_vertical
	tab = n
	t = 1
	live.clear()
	for c in body.get_children():
		body.remove_child(c)
		c.queue_free()
	for k in nav: nav[k].add_theme_color_override("font_color", Hud.AMB if k == n else Hud.TXT)
	match n:
		"Customers": customers(page())
		"Shop": shop(page())
		"Services": services(page())
		"Network": network()
		"Browser": browser()
		"Terminal": terminal()
	if keep > 0:
		await get_tree().process_frame
		if body.get_child_count() > 0 and body.get_child(0) is ScrollContainer: body.get_child(0).scroll_vertical = keep

func page() -> VBoxContainer:
	var s := ScrollContainer.new()
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(s)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	s.add_child(v)
	return v

## One row: text on the left, buttons on the right.
func row(v: Node, ttl: String, sub: String) -> HBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Hud.style(Color("182b33"), 8, 14))
	v.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	var tx := VBoxContainer.new()
	tx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tx.add_theme_constant_override("separation", 0)
	h.add_child(tx)
	Hud.lab(tx, ttl, 18)
	if sub != "": Hud.lab(tx, sub, 15, Hud.DIM, true)
	return h

func shrink(b: Button) -> Button:
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b

# ------------------------------------------------------------------ customers
func customers(v: VBoxContainer) -> void:
	var leads: Array = G.contracts.filter(func(c): return c.status == "lead")
	var act: Array = G.contracts.filter(func(c): return c.status == "active")
	Hud.lab(v, "New requests", 22, Hud.MINT)
	if leads.is_empty(): Hud.lab(v, "Nobody is waiting. Better reputation brings bigger customers.", 16, Hud.DIM)
	for c in leads:
		var sub := ""
		if c.kind == "isp": sub = "Home or business internet, up to %s. Pays %s a day, %s install fee. %s" % [G.speed(c.mbps), G.money(c.pay), G.money(c.bonus), where(c)]
		else: sub = "Host %s: %s, %d requests/s, about %s. Pays %s a day, %s setup fee." % [c.domain, "web + database" if c.db else "web only", c.rps, G.speed(c.rps * c.kb * 0.008), G.money(c.pay), G.money(c.bonus)]
		shrink(Hud.btn(row(v, c.name, sub), "Accept", func(): G.accept(c)))
	Hud.lab(v, "Your customers", 22, Hud.MINT)
	if act.is_empty(): Hud.lab(v, "None yet.", 16, Hud.DIM)
	for c in act:
		var h := row(v, c.name, where(c) if c.kind == "isp" else c.domain)
		var l := Hud.lab(h, "", 16)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		watch(l, func(x: Label):
			x.text = c.state + ("\n%s   %d ms   happy %d%%" % [G.speed(c.now * c.q), int(c.ms), int(c.sat * 100)] if c.q > 0 else "")
			x.add_theme_color_override("font_color", Hud.MINT if c.q > 0.97 else (Hud.AMB if c.q > 0.2 else Hud.RED)))
	if G.cash < 600 and G.loan <= 0:
		shrink(Hud.btn(row(v, "Bank loan", "Get $2,000 now. Repay $120 a day for 20 days."), "Take loan", func(): G.take_loan()))

func where(c: Dictionary) -> String:
	var s: Dictionary = Catalog.SITES[int(str(c.site).trim_prefix("site"))]
	return "%s, %d m %s." % ["Across the road" if s.side == 1 else "Our side of the road", absi(s.x), "left" if s.x < 0 else "right"]

# ------------------------------------------------------------------ shop
func shop(v: VBoxContainer) -> void:
	Hud.lab(v, "Hardware", 22, Hud.MINT)
	for k in Catalog.DEV:
		var d: Dictionary = Catalog.DEV[k]
		var b := shrink(Hud.btn(row(v, d.name, "%s Uses %d W, %dU of rack space." % [d.desc, d.watts, d.u]), G.money(d.price), func(): G.buy(k)))
		b.custom_minimum_size.x = 96
	Hud.lab(v, "Internet connection", 22, Hud.MINT)
	for id in G.transit:
		var cur: int = G.transit[id]
		var h := row(v, "Carrier " + id.right(1), "Now: %s. A second carrier keeps you online when one fails." % ("not leased" if cur < 0 else "%s, %s a day" % [Catalog.TRANSIT[cur].name, G.money(Catalog.TRANSIT[cur].day)]))
		for i in Catalog.TRANSIT.size():
			var b := shrink(Hud.btn(h, "%s\n%s/day" % [Catalog.TRANSIT[i].name, G.money(Catalog.TRANSIT[i].day)], func(): G.set_transit(id, i)))
			b.disabled = i == cur
			b.add_theme_font_size_override("font_size", 14)
	Hud.lab(v, "Building", 22, Hud.MINT)
	shrink(Hud.btn(row(v, "Server rack, 20U", "Another rack with its own power strip. You have %d of 5." % (G.racks.size() - 2)), G.money(Catalog.RACK_PRICE), func(): G.buy_rack()))
	shrink(Hud.btn(row(v, "Extra cooling", "Removes 3,000 W of heat. You can cool %d W now. Above 32 C hardware starts to fail." % int(G.cooling)), G.money(Catalog.COOL_PRICE), func(): G.buy_cooling()))

# ------------------------------------------------------------------ services
func services(v: VBoxContainer) -> void:
	var sv: Array = G.servers()
	Hud.lab(v, "Servers", 22, Hud.MINT)
	if sv.is_empty():
		Hud.lab(v, "No servers installed. Buy one in Shop and rack it.", 16, Hud.DIM)
		return
	for d: Device in sv:
		var h := row(v, "%s   %s" % [d.nid, d.title], "")
		watch(Hud.lab(h, "", 16, Hud.DIM), func(x: Label):
			if not is_instance_valid(d): return
			x.text = "%s   CPU %d%%   RAM %d of %d GB" % [G.net.ip(d.nid) if d.on else "OFF", int(d.cpu / d.spec.cores * 100), G.ram_used(d.nid), d.spec.ram]
			x.add_theme_color_override("font_color", Hud.RED if not d.on or d.cpu > d.spec.cores else Hud.DIM))
	Hud.lab(v, "What runs where", 22, Hud.MINT)
	Hud.lab(v, "Click a server to start or stop a program on it. Put a website on several servers to share the load.", 15, Hud.DIM, true)
	role_row(v, "DNS server", "Turns names into IP addresses. %d GB RAM. Run two so one can fail." % Catalog.RAM_DNS, "dns", {}, sv)
	for c in G.contracts:
		if c.kind != "host" or c.status != "active": continue
		role_row(v, "%s: web server" % c.domain, "%d GB RAM each. One core handles %d requests/s. Normal load %d requests/s." % [Catalog.RAM_WEB, int(Catalog.WEB_RPS_PER_CORE), c.rps], "web", c, sv)
		if c.db: role_row(v, "%s: database" % c.domain, "%d GB RAM. One core handles %d requests/s." % [Catalog.RAM_DB, int(Catalog.DB_RPS_PER_CORE)], "db", c, sv)

func role_row(v: Node, ttl: String, sub: String, role: String, c: Dictionary, sv: Array) -> void:
	var h := row(v, ttl, sub)
	var f := HFlowContainer.new()
	f.custom_minimum_size.x = 300
	f.alignment = FlowContainer.ALIGNMENT_END
	f.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(f)
	for d: Device in sv:
		var on: bool = d.nid in G.dns if role == "dns" else (d.nid in c.web if role == "web" else c.dbs == d.nid)
		var b := Hud.btn(f, d.nid + ("  ON" if on else ""), func(): G.toggle_role(role, d.nid, c))
		if on:
			b.add_theme_stylebox_override("normal", Hud.style(Color("1f6b5a"), 6, 14))
			b.add_theme_stylebox_override("hover", Hud.style(Color("288570"), 6, 14))

# ------------------------------------------------------------------ network map
func network() -> void:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	body.add_child(v)
	if not G.ddos.is_empty():
		shrink(Hud.btn(row(v, "DDoS attack on " + str(G.ddos.target.domain), "%s of junk traffic is hitting your internet link." % G.speed(G.ddos.mbps)), "Filter it, $300", func(): G.scrub()))
	var l := Hud.lab(v, "", 16, Hud.DIM)
	watch(l, func(x: Label): x.text = "Internet traffic %s    DNS %s    Room %d C    Green: fine   Amber: over 60%%   Red: full or down" % [G.speed(G.net.transit_load), "OK" if G.net.dns_ok() else "DOWN", int(G.temp)])
	var map := Control.new()
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(map)
	map.draw.connect(draw_map.bind(map))
	watch(map, func(x: Control): x.queue_redraw())

func draw_map(m: Control) -> void:
	var f := get_theme_default_font()
	var rows := [[["inet", "INTERNET"]], [], [], [], [], []]
	for h in G.handoffs: if G.transit[h.nid] >= 0: rows[1].append([h.nid, "Carrier " + h.nid.right(1)])
	for d: Device in G.devices():
		var i: int = {"router": 2, "switch": 3, "server": 4}.get(d.kind, -1)
		if i > 0: rows[i].append([d.nid, d.nid])
	for c in G.contracts:
		if c.kind == "isp" and c.status == "active": rows[5].append([c.site, c.name])
	var pos := {}
	for i in 6:
		var y: float = 24 + (m.size.y - 70) * i / 5.0
		for k in rows[i].size(): pos[rows[i][k][0]] = Vector2(m.size.x * (lerpf(0.66, 1.0, (k + 0.5) / rows[i].size()) if i == 4 else (k + 0.5) / rows[i].size()), y + (k % 3 * 30 - 30 if i == 5 and rows[i].size() > 5 else 0))
	for c: Cable in G.cables:
		if c.type == "pwr" or not pos.has(c.a.nid) or not pos.has(c.b.nid): continue
		var u := c.util()
		var col := Hud.RED if not c.up or u > 0.95 else (Hud.AMB if u > 0.6 else Hud.MINT)
		var a: Vector2 = pos[c.a.nid]
		var b: Vector2 = pos[c.b.nid]
		if c.up: m.draw_line(a, b, col, 5.0 if c.type == "sfp" else 2.5, true)
		else: m.draw_dashed_line(a, b, col, 2.0, 7.0)
		if c.up: m.draw_string(f, a.lerp(b, 0.55) + Vector2(6, 0), G.speed(maxf(c.load_ab, c.load_ba)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Hud.DIM)
	for h in G.handoffs:
		if pos.has(h.nid): m.draw_line(pos[h.nid], pos.inet, Hud.RED if G.outage == h.nid else Hud.MINT, 5, true)
	for i in 6:
		for n in rows[i]:
			var p: Vector2 = pos[n[0]]
			var w := f.get_string_size(n[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 18
			var ok: bool = n[0] == "inet" or G.net.alive(G.hosts[n[0]])
			var r := Rect2(p - Vector2(w / 2, 13), Vector2(w, 26))
			m.draw_style_box(Hud.style(Color("24404b") if ok else Color("5a2620"), 6, 0, Hud.AMB if i < 2 else Color("4d6f7b")), r)
			m.draw_string(f, p + Vector2(-w / 2 + 9, 5), n[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Hud.TXT)

# ------------------------------------------------------------------ browser
func browser() -> void:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 10)
	body.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var le := LineEdit.new()
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.placeholder_text = "Type a web address, for example " + G.domain()
	le.text = url
	h.add_child(le)
	var go := func(s: String):
		url = s.strip_edges().to_lower().trim_prefix("https://").trim_prefix("http://").trim_suffix("/")
		show_tab("Browser")
	le.text_submitted.connect(go)
	Hud.btn(h, "Go", func(): go.call(le.text))
	var marks := HFlowContainer.new()
	v.add_child(marks)
	for c in G.contracts:
		if c.kind == "host" and c.status != "hidden": Hud.btn(marks, c.domain, func(): go.call(c.domain)).add_theme_font_size_override("font_size", 14)
	var p := PanelContainer.new()
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", Hud.style(Color("f7f6f2"), 6, 0))
	v.add_child(p)
	var pg := VBoxContainer.new()
	pg.add_theme_constant_override("separation", 14)
	p.add_child(pg)
	if url == "": return
	var hit: Array = G.contracts.filter(func(c): return c.kind == "host" and c.domain == url)
	if hit.is_empty() or hit[0].status != "active": return web_error(pg, "This site can't be reached", "%s has no DNS record. Nobody hosts it yet." % url, "DNS_PROBE_FINISHED_NXDOMAIN")
	var c: Dictionary = hit[0]
	if c.q <= 0: return web_error(pg, "This site can't be reached", {"DNS": "The DNS server did not answer. Check that a powered, connected server runs DNS.", "502": "The web server answered, but it could not reach the database.", "Not": "The name exists, but no web server is running this site."}.get(str(c.state).left(3), "The server took too long to respond. Check its power and cables."), c.state)
	var col := Color(c.color)
	var hd := PanelContainer.new()
	hd.add_theme_stylebox_override("panel", Hud.style(col, 0, 36))
	pg.add_child(hd)
	var hv := VBoxContainer.new()
	hd.add_child(hv)
	var nm: String = G.company if c.id == "host0" else str(c.name).trim_suffix(" website").trim_suffix(" chat app").trim_suffix(" online store").trim_suffix(" game server").trim_suffix(" video")
	var fg := Color("1b1b1b") if col.get_luminance() > 0.45 else Color.WHITE
	Hud.lab(hv, nm, 40, fg)
	Hud.lab(hv, c.tag, 20, fg)
	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", 36)
	mg.add_theme_constant_override("margin_right", 36)
	pg.add_child(mg)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 14)
	mg.add_child(mv)
	Hud.lab(mv, c.body, 19, Color("2a2f33"), true)
	var g := HBoxContainer.new()
	g.add_theme_constant_override("separation", 14)
	mv.add_child(g)
	for i in 3:
		var bx := ColorRect.new()
		bx.color = col.lightened(0.35 + i * 0.15)
		bx.custom_minimum_size = Vector2(0, 110)
		bx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(bx)
	watch(Hud.lab(mv, "", 15, Color("5d6468"), true), func(x: Label): x.text = "Loaded in %d ms from %s%s.   %s" % [int((c.ms * 3 + c.kb * 0.08) / maxf(0.05, c.q)), ", ".join(c.web), " with database on " + c.dbs if c.db else "", "Slow right now: " + c.state if c.q < 0.97 else "Connection is healthy"])

func web_error(p: Node, a: String, b: String, code: String) -> void:
	var mg := MarginContainer.new()
	for s in ["left", "right", "top"]: mg.add_theme_constant_override("margin_" + s, 60)
	p.add_child(mg)
	var v := VBoxContainer.new()
	mg.add_child(v)
	Hud.lab(v, a, 30, Color("2a2f33"))
	Hud.lab(v, b, 18, Color("4a5054"), true)
	Hud.lab(v, code, 15, Color("83898d"))

# ------------------------------------------------------------------ terminal
func terminal() -> void:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	body.add_child(v)
	var o := RichTextLabel.new()
	o.size_flags_vertical = Control.SIZE_EXPAND_FILL
	o.scroll_following = true
	o.add_theme_font_override("normal_font", mono())
	o.add_theme_stylebox_override("normal", Hud.style(Color("070d10"), 6, 14))
	o.add_theme_color_override("default_color", Color("bfe8dc"))
	o.text = term_text
	v.add_child(o)
	var le := LineEdit.new()
	le.placeholder_text = "ping, traceroute, nslookup, curl, show, help"
	le.add_theme_font_override("font", mono())
	le.keep_editing_on_text_submit = true
	v.add_child(le)
	le.text_submitted.connect(func(s: String):
		if s.strip_edges() == "clear": term_text = ""
		else: term_text += "$ %s\n%s\n" % [s, run(s.strip_edges().to_lower())]
		term_text = term_text.right(6000)
		o.text = term_text
		le.clear())
	if not G.touch_mode and le.is_inside_tree(): le.grab_focus()

func mono() -> Font:
	var f := SystemFont.new()
	f.font_names = ["DejaVu Sans Mono", "Consolas", "Menlo", "monospace"]
	return f

## Turns what the player typed into a node on the network.
func resolve(s: String) -> Dictionary:
	if G.hosts.has(s): return {"id": s, "ip": G.net.ip(s)}
	if s in ["1.1.1.1", "8.8.8.8"]: return {"id": "inet", "ip": s}
	for h in G.hosts.values():
		if h.kind in ["router", "switch", "server", "site"] and G.net.ip(h.nid) == s: return {"id": h.nid, "ip": s}
	if not G.net.dns_ok(): return {"err": "could not resolve %s: DNS server not responding" % s}
	if s == "example.com": return {"id": "inet", "ip": "93.184.215.14"}
	for c in G.contracts:
		if c.kind == "host" and c.domain == s and c.status == "active" and not c.web.is_empty(): return {"id": c.web[0], "ip": G.net.ip(c.web[0])}
	return {"err": "could not resolve %s: NXDOMAIN" % s}

func run(s: String) -> String:
	var a := s.split(" ", false)
	if a.is_empty(): return ""
	var arg := a[1] if a.size() > 1 else ""
	match a[0]:
		"help": return "ping <name or ip>        is it reachable, and how fast\ntraceroute <name or ip>  every hop on the way\nnslookup <domain>        ask your DNS server\ncurl <domain>            HTTP status of a website\nshow devices | links     inventory and cable load\nclear\nTry: ping example.com, traceroute site0, show links"
		"nslookup":
			var r := resolve(arg)
			return r.err if r.has("err") else "Server: %s\nName:   %s\nAddress: %s" % [G.net.ip(G.dns[0]) if not G.dns.is_empty() else "none", arg, r.ip]
		"curl":
			for c in G.contracts:
				if c.kind == "host" and c.domain == arg and c.status == "active":
					return "curl: (6) could not resolve host" if str(c.state).begins_with("DNS") else ("HTTP/2 200\nserver: %s\ncontent-length: %d" % [c.web[0], c.kb * 1024] if c.q > 0.97 else ("curl: (28) connection timed out" if c.q <= 0 and not str(c.state).begins_with("502") else "HTTP/2 " + str(c.state)))
			return "curl: (6) could not resolve host: " + arg
		"ping", "traceroute":
			if arg == "": return "usage: %s <name or ip>" % a[0]
			var r := resolve(arg)
			if r.has("err"): return r.err
			var rt: Array = []
			for d: Device in G.devices():   # we sit at the first working router
				if d.kind == "router" and d.on:
					rt = G.net.path(d.nid, r.id)
					if not rt.is_empty(): break
			if rt.is_empty(): return "PING %s: request timed out. No path from your router." % r.ip
			if a[0] == "ping":
				var out := "PING %s (%s)" % [arg, r.ip]
				for i in 4: out += "\nreply from %s: seq=%d ttl=%d time=%.1f ms" % [r.ip, i + 1, 64 - rt.size(), G.net.latency(rt) + randf_range(0.1, 0.7)]
				return out
			var out := "traceroute to %s" % r.ip
			for i in rt.size(): out += "\n%2d  %-8s %-16s %.1f ms" % [i + 1, "internet" if rt[i] == "inet" else rt[i], r.ip if rt[i] == "inet" else G.net.ip(rt[i]), G.net.latency(rt.slice(0, i + 1)) + randf_range(0.1, 0.4)]
			return out
		"show":
			var out := ""
			if arg == "devices":
				for d: Device in G.devices(): out += "%-7s %-20s %-15s %s\n" % [d.nid, d.title, G.net.ip(d.nid) if d.on else "-", "up" if d.on else ("CRASHED" if d.crashed else "no power")]
			elif arg == "links":
				for c: Cable in G.cables:
					if c.type != "pwr": out += "%-7s %-6s to %-7s %-6s %4d m  %-9s %3d%%  %s\n" % [c.a.nid, c.a.ports[c.ai].name, c.b.nid, c.b.ports[c.bi].name, int(c.length), G.speed(c.cap()), int(c.util() * 100), "up" if c.up else ("CUT" if c.broken else "down")]
			else: return "usage: show devices | show links"
			return out if out != "" else "nothing yet"
	return "%s: command not found. Type help." % a[0]
