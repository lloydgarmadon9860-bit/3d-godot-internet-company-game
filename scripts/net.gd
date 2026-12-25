class_name Net
extends RefCounted
## The network simulation. Runs once a second:
## finds which links are up, routes every flow along real paths,
## adds up the load on each link, then works out speed and latency.

const INET := "inet"
var edges := {}     # "a|b" -> {a, b, cap, load:[ab, ba], cables}
var adj := {}       # node -> [neighbours]
var flows: Array = []
var transit_load := 0.0
var _routes := {}

func alive(h: PortHost) -> bool:
	if h.kind == "handoff": return G.transit.get(h.nid, -1) >= 0 and G.outage != h.nid
	return h.on

func forwards(id: String) -> bool:
	if not G.hosts.has(id): return false
	return G.hosts[id].kind in ["router", "switch", "handoff"]

func key(x: String, y: String) -> String:
	return x + "|" + y if x < y else y + "|" + x

func add_edge(x: String, y: String, c: float, cb: Cable) -> void:
	var k := key(x, y)
	if not edges.has(k):
		edges[k] = {"a": x if x < y else y, "b": y if x < y else x, "cap": 0.0, "load": [0.0, 0.0], "cables": []}
		adj.get_or_add(x, []).append(y)
		adj.get_or_add(y, []).append(x)
	edges[k].cap += c   # parallel cables add up (link aggregation)
	if cb: edges[k].cables.append(cb)

func build() -> void:
	edges.clear()
	adj.clear()
	_routes.clear()
	flows.clear()
	for c: Cable in G.cables:
		c.load_ab = 0
		c.load_ba = 0
		c.up = c.type != "pwr" and not c.broken and alive(c.a) and alive(c.b)
		if c.up: add_edge(c.a.nid, c.b.nid, c.cap(), c)
	for h in G.handoffs:
		if alive(h): add_edge(h.nid, INET, Catalog.TRANSIT[G.transit[h.nid]].mbps, null)

## Shortest path. Only routers and switches pass traffic on.
func path(src: String, dst: String) -> Array:
	if src == dst: return [src]
	var from := {src: ""}
	var q: Array = [src]
	while not q.is_empty():
		var n: String = q.pop_front()
		if n != src and not forwards(n): continue
		for m in adj.get(n, []):
			if from.has(m): continue
			from[m] = n
			if m == dst:
				var p: Array = [dst]
				var c: String = n
				while c != "":
					p.push_front(c)
					c = from[c]
				return p
			q.append(m)
	return []

## Path to the internet, always through a router (that is what gives you an IP).
func route(id: String) -> Dictionary:
	if _routes.has(id): return _routes[id]
	var best := {"router": "", "path": []}
	var blen := 9999
	for d: Device in G.devices():
		if d.kind != "router" or not d.on: continue
		var p1 := path(id, d.nid)
		if p1.is_empty(): continue
		var p2 := path(d.nid, INET)
		var ln := p1.size() + p2.size() + (1000 if p2.is_empty() else 0)
		if ln < blen:
			blen = ln
			best = {"router": d.nid, "path": [] if p2.is_empty() else p1 + p2.slice(1)}
	_routes[id] = best
	return best

func add_flow(nodes: Array, fwd: float, rev: float) -> Dictionary:
	var f := {"nodes": nodes, "fwd": fwd, "rev": rev}
	for i in nodes.size() - 1:
		var e: Dictionary = edges[key(nodes[i], nodes[i + 1])]
		var d := 0 if e.a == nodes[i] else 1
		e.load[d] += fwd
		e.load[1 - d] += rev
	for n in nodes:
		if n != INET and G.hosts[n] is Device: G.hosts[n].routed += fwd + rev
	flows.append(f)
	return f

## Share of the wanted speed this flow really gets (1 = all of it).
func ratio(f: Dictionary) -> float:
	var r := 1.0
	for i in f.nodes.size() - 1:
		var e: Dictionary = edges[key(f.nodes[i], f.nodes[i + 1])]
		var d := 0 if e.a == f.nodes[i] else 1
		if f.fwd > f.rev: r = minf(r, e.cap / maxf(e.cap, e.load[d]))
		else: r = minf(r, e.cap / maxf(e.cap, e.load[1 - d]))
	for n in f.nodes:
		if n != INET and G.hosts[n].kind == "router":
			var cap: float = G.hosts[n].spec.fwd
			r = minf(r, cap / maxf(cap, G.hosts[n].routed))
	return r

## Round-trip time in ms. Busy links queue packets, so latency climbs above 80% load.
func latency(nodes: Array) -> float:
	var ms := 0.0
	for i in nodes.size() - 1:
		var e: Dictionary = edges[key(nodes[i], nodes[i + 1])]
		var u: float = maxf(e.load[0], e.load[1]) / e.cap
		ms += 11.0 if INET in [nodes[i], nodes[i + 1]] else 0.4
		ms += clampf(u - 0.8, 0.0, 0.6) * 250.0
	return ms

func dns_ok() -> bool:
	for s in G.dns:
		if G.hosts.has(s) and G.hosts[s].on and route(s).router != "": return true
	return false

func demand() -> float:
	return 0.62 + 0.38 * cos((G.hour() - 20.0) / 24.0 * TAU)

func tick() -> void:
	build()
	for d: Device in G.devices():
		d.cpu = 0
		d.routed = 0
		if d.nid in G.dns: d.cpu += 0.1
	var dns := dns_ok()
	var dem := demand()
	var todo: Array = []
	for c in G.contracts:
		if c.status != "active": continue
		c.q = 0.0
		c.ms = 0.0
		c.now = 0.0
		if c.kind == "isp":
			var h: PortHost = G.hosts[c.site]
			var rt := route(c.site)
			if h.links.is_empty(): c.state = "No cable to the building"
			elif adj.get(c.site, []).is_empty(): c.state = "Link down: cable cut or equipment off"
			elif rt.router == "": c.state = "No IP address: no router reachable (DHCP)"
			elif rt.path.is_empty(): c.state = "No internet: router has no upstream"
			elif not dns: c.state = "No DNS: names do not resolve"
			else:
				c.now = c.mbps * dem * c.get("spike", 1.0)
				todo.append([c, add_flow(rt.path, c.now * 0.12, c.now), []])
		else:
			var webs: Array = []
			for s in c.web:
				if G.hosts.has(s) and G.hosts[s].on and not route(s).path.is_empty(): webs.append(s)
			var rps: float = c.rps * dem * c.get("spike", 1.0)
			if c.web.is_empty(): c.state = "Not deployed: pick a web server"
			elif not dns: c.state = "DNS_PROBE_FINISHED_NXDOMAIN"
			elif webs.is_empty(): c.state = "Timed out: web server unreachable"
			elif c.db and (c.dbs == "" or not G.hosts.has(c.dbs) or not G.hosts[c.dbs].on or path(webs[0], c.dbs).is_empty()):
				c.state = "502 Bad Gateway: no database"
			else:
				c.now = rps * c.kb * 8.0 / 1000.0
				var fs: Array = []
				var cpus: Array = webs.duplicate()
				for s in webs:   # load balanced across web servers
					fs.append(add_flow(route(s).path, c.now / webs.size(), c.now * 0.04 / webs.size()))
					G.hosts[s].cpu += rps / webs.size() / Catalog.WEB_RPS_PER_CORE
					if c.db and s != c.dbs: fs.append(add_flow(path(s, c.dbs), c.now * 0.02 / webs.size(), c.now * 0.15 / webs.size()))
				if c.db:
					G.hosts[c.dbs].cpu += rps / Catalog.DB_RPS_PER_CORE
					cpus.append(c.dbs)
				todo.append([c, fs[0], fs, cpus])
	if not G.ddos.is_empty():
		var c: Dictionary = G.ddos.target
		for s in c.web:
			var rt := route(s)
			if not rt.path.is_empty(): add_flow(rt.path, 5.0, G.ddos.mbps / c.web.size())
	for t in todo:   # second pass: loads are known, so work out quality
		var c: Dictionary = t[0]
		var q := 1.0
		var why := "congested link"
		for f in (t[2] if c.kind == "host" else [t[1]]): q = minf(q, ratio(f))
		if c.kind == "host":
			for s in t[3]:
				var d: Device = G.hosts[s]
				var r: float = d.spec.cores / maxf(d.spec.cores, d.cpu)
				if r < q:
					q = r
					why = s + " CPU full"
		c.q = q
		c.ms = latency(t[1].nodes)
		if q > 0.97: c.state = "Online" if c.kind == "isp" else "200 OK"
		else: c.state = "%s %d%% (%s)" % ["Slow" if c.kind == "isp" else "503 Overloaded", int(q * 100), why]
	transit_load = 0.0
	for e in edges.values():
		if INET in [e.a, e.b]: transit_load += maxf(e.load[0], e.load[1])
		for cb: Cable in e.cables:
			var same: bool = cb.a.nid == e.a
			cb.load_ab = e.load[0 if same else 1] / e.cables.size()
			cb.load_ba = e.load[1 if same else 0] / e.cables.size()

## ---- addressing (documentation and CGNAT ranges, like a real ISP) ----
func ip(id: String) -> String:
	if not G.hosts.has(id): return ""
	var h: PortHost = G.hosts[id]
	var r := route(id)
	if h.kind != "router" and r.router == "": return "no IP"
	match h.kind:
		"router": return "203.0.113.%d" % int(id.trim_prefix("r"))
		"server": return "203.0.113.%d" % (9 + int(id.trim_prefix("srv")))
		"switch": return "10.0.0.%d" % (1 + int(id.trim_prefix("sw")))
		"site": return "100.64.0.%d" % (10 + int(id.trim_prefix("site")))
	return "no IP"
