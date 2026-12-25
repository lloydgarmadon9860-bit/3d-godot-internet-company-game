class_name Cable
extends Node3D
## A cable between two ports, following the clips the player placed.

const COLORS := ["2f86ff", "ffb021", "31c46b", "e8483f", "b07cff", "e9edf0"]
var a: PortHost
var ai := 0
var b: PortHost
var bi := 0
var type := "rj"
var way: Array = []
var color := 0
var broken := false
var break_t := 0.5
var pts: PackedVector3Array
var cum: PackedFloat32Array
var length := 0.0
# filled by the network simulation
var up := false
var load_ab := 0.0
var load_ba := 0.0
var brk: StaticBody3D

func cap() -> float:
	return Catalog.CABLE[type].speed

func util() -> float:
	return 0.0 if cap() <= 0 else maxf(load_ab, load_ba) / cap()

func other(h: PortHost) -> PortHost:
	return b if h == a else a

func rebuild() -> void:
	pts = path_points(a.port_global(ai), a.normal(), way, b.port_global(bi), b.normal(), ai * 7 + bi * 13)
	measure()
	for c in get_children(): c.queue_free()
	var mi := MeshInstance3D.new()
	mi.mesh = tube(pts, radius())
	mi.material_override = Kit.mat("17181a" if type == "pwr" else COLORS[color], 0.45)
	add_child(mi)
	var plug := {"rj": Vector3(0.024, 0.02, 0.04), "sfp": Vector3(0.026, 0.018, 0.05), "pwr": Vector3(0.036, 0.03, 0.045)}[type] as Vector3
	for e in [[a, ai], [b, bi]]:
		var m := Kit.box(self, plug, Vector3.ZERO, Kit.mat("1d1f22" if type == "pwr" else ("d9e4ea" if type == "rj" else "39c6b0"), 0.35))
		m.global_transform = Transform3D(e[0].global_transform.basis, e[0].port_global(e[1]) + e[0].normal() * 0.018)
	if broken: show_break()

func radius() -> float:
	return 0.022 if length > 14 else 0.0065

func measure() -> void:
	cum = PackedFloat32Array([0.0])
	length = 0.0
	for i in range(1, pts.size()):
		length += pts[i].distance_to(pts[i - 1])
		cum.append(length)

func at(d: float) -> Vector3:
	var i := cum.bsearch(d)
	if i <= 0: return pts[0]
	if i >= pts.size(): return pts[pts.size() - 1]
	return pts[i - 1].lerp(pts[i], (d - cum[i - 1]) / maxf(0.0001, cum[i] - cum[i - 1]))

func set_broken(v: bool, t := 0.5) -> void:
	broken = v
	break_t = t
	if v: show_break()
	elif brk:
		brk.queue_free()
		brk = null

func show_break() -> void:
	if brk and not brk.is_queued_for_deletion(): brk.queue_free()
	var p := at(length * break_t)
	brk = Kit.body(self, Vector3(1.0, 1.0, 1.0), Vector3.ZERO, 2)
	brk.global_position = p
	brk.set_meta("cable", self)
	var ps := CPUParticles3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3.ONE * 0.05
	pm.material = Kit.mat("ffc35a", 0.5, 0, 3.0)
	ps.mesh = pm
	ps.amount = 24
	ps.lifetime = 0.7
	ps.spread = 80
	ps.initial_velocity_min = 1.0
	ps.initial_velocity_max = 3.0
	ps.scale_amount_min = 0.3
	brk.add_child(ps)
	var l := Kit.label(brk, "CABLE CUT", Vector3(0, 0.35, 0), 0.0009, Color("ff6a55"))
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.outline_size = 12
	l.no_depth_test = true
	l.fixed_size = true

static func path_points(pa: Vector3, na: Vector3, mid: Array, pb: Vector3, nb: Vector3, sd: int) -> PackedVector3Array:
	var ctl: Array = [pa + na * 0.09]
	ctl.append_array(mid)
	ctl.append(pb + nb * 0.09)
	var out := PackedVector3Array([pa])
	var jit := (sd % 9) * 0.011
	for i in range(1, ctl.size()):
		var p: Vector3 = ctl[i - 1]
		var q: Vector3 = ctl[i]
		var d := p.distance_to(q)
		var sag := minf(d * (0.035 if d > 3 else 0.12), 0.55)
		var bulge := (na + nb).normalized() * (0.05 + jit + minf(d, 1.0) * 0.08) if mid.is_empty() else Vector3.ZERO
		var n := clampi(int(d * 3), 8, 16)
		for k in range(0 if i == 1 else 1, n + 1):
			var t := float(k) / n
			var w := 4 * t * (1 - t)
			var v := p.lerp(q, t) + Vector3.DOWN * sag * w + bulge * w
			v.y = maxf(v.y, 0.09)
			out.append(v)
	out.append(pb)
	return out

static func tube(p: PackedVector3Array, rad: float) -> ArrayMesh:
	const S := 6
	const THIN := 0.0065
	var run := PackedFloat32Array([0.0])
	for i in range(1, p.size()): run.append(run[i - 1] + p[i].distance_to(p[i - 1]))
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in p.size():
		var dir := (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized()
		var x := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		var y := x.cross(dir)
		# long cables are drawn thicker so you can see them, but stay thin at the plugs
		var r := lerpf(THIN, rad, clampf((minf(run[i], run[p.size() - 1] - run[i]) - 1.0) / 2.5, 0, 1))
		for s in S:
			var n := x * cos(TAU * s / S) + y * sin(TAU * s / S)
			v.append(p[i] + n * r)
			nn.append(n)
	for i in p.size() - 1:
		for s in S:
			var c := i * S + s
			var d := i * S + (s + 1) % S
			idx.append_array([c, d, c + S, d, d + S, c + S])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
