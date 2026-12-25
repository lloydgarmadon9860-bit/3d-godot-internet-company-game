class_name World
extends Node3D
## Builds the server room and the street, and animates traffic.

const DOTS := 900
const WALK_Y := 0.07   # height of the ground you walk on
const LIMIT := Rect2(-96, -35, 192, 108)   # x and z you can walk to
var cable_root: Node3D
var box_root: Node3D
var sun: DirectionalLight3D
var env: Environment
var sky: ProceduralSkyMaterial
var lamps: Array = []
var win_mat: StandardMaterial3D
var lamp_mat: StandardMaterial3D
var hq_lights: Array = []
var hq_mat: StandardMaterial3D
var dots: MultiMesh
var show_traffic := true
var site_fx := {}
var screen: Label3D
var screen2: Label3D
var fan: AudioStreamPlayer3D
var blink_t := 0.0
var t := 0.0

func _ready() -> void:
	G.world = self
	cable_root = Node3D.new()
	add_child(cable_root)
	box_root = Node3D.new()
	add_child(box_root)
	win_mat = Kit.mat("7f97a8", 0.15, 0.3).duplicate()
	win_mat.emission_enabled = true
	win_mat.emission = Color("ffcf87")
	lamp_mat = StandardMaterial3D.new()
	lamp_mat.albedo_color = Color("fff1d0")
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color("ffdca0")
	build_sky()
	build_street()
	build_hq()
	for i in Catalog.SITES.size(): build_site(i)
	for i in 2:
		var c := add_rack_node("cab%d" % (i + 1), 8, true)
		c.position = Vector3(-52 if i == 0 else 56, 0.55, 23.4)
		c.rotation.y = PI
		Kit.box(self, Vector3(1.4, 0.55, 1.1), c.position + Vector3(0, -0.28, 0), Kit.noisy("8e8d88", "a5a49e"))
		Kit.body(self, Vector3(1.4, 0.55, 1.1), c.position + Vector3(0, -0.28, 0), 4)
		var l := Kit.label(self, "STREET CABINET", c.position + Vector3(0, 1.35, 0), 0.004, Color("d8f0e6"))
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_rack(0)
	dots = MultiMesh.new()
	dots.transform_format = MultiMesh.TRANSFORM_3D
	dots.use_colors = true
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 8
	sm.rings = 4
	dots.mesh = sm
	dots.instance_count = DOTS
	dots.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = dots
	mi.material_override = Kit.unshaded()
	mi.custom_aabb = AABB(Vector3(-100, -1, -20), Vector3(200, 20, 80))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func build_sky() -> void:
	sky = ProceduralSkyMaterial.new()
	var s := Sky.new()
	s.sky_material = sky
	s.radiance_size = Sky.RADIANCE_SIZE_128
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = s
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution = 0.25
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.03
	env.fog_enabled = true
	env.fog_density = 0.0022
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70
	sun.shadow_bias = 0.08
	sun.shadow_normal_bias = 2.5
	add_child(sun)

func build_street() -> void:
	# One flat surface to walk on, everywhere. Grass, road, paths and floors are only
	# pictures on top of it, so there are no edges to get stuck on.
	Kit.body(self, Vector3(260, 1, 160), Vector3(0, WALK_Y - 0.5, 20))
	var pave := Kit.noisy("5f5d58", "76736c", 0.3, 0.03)
	Kit.box(self, Vector3(260, 1, 160), Vector3(0, -0.48, 20), grass_mat())
	Kit.box(self, Vector3(200, 0.1, 9), Vector3(0, -0.02, 16), Kit.noisy("38393c", "4c4d50", 0.3, 0.05))
	var joints := Kit.Builder.new()
	for z in [10.2, 21.8]:
		var road: float = signf(16 - z)
		Kit.box(self, Vector3(200, 0.16, 2.6), Vector3(0, -0.01, z), pave)
		Kit.box(self, Vector3(200, 0.17, 0.16), Vector3(0, -0.01, z + road * 1.3), Kit.noisy("85827a", "99968d", 0.5, 0.03))
		joints.add(Vector3(0, 0.032, z + road * 1.62), Vector3(200, 0.004, 0.1), Color("c9c6b8"))
		for i in 133: joints.add(Vector3(-99.5 + i * 1.5, 0.071, z), Vector3(0.025, 0.003, 2.5), Color("5f5d58"))
	joints.done(self, 0.95, 0.0)
	for s in Catalog.SITES:   # a path from every front door to the pavement
		var door := 0.0 if s.type == "home" else 1.2
		var far: bool = s.side == 1
		Kit.box(self, Vector3(1.6, 0.1, 4.2), Vector3(s.x + (-door if far else door), 0.015, 25.0 if far else 6.95), pave)
	edges()
	tufts()
	for i in 34:
		Kit.box(self, Vector3(2.4, 0.01, 0.14), Vector3(-97 + i * 6, 0.032, 16), Kit.mat("dcd9cc", 0.9))
	Kit.box(self, Vector3(4, 0.12, 3.4), Vector3(2.9, 0.0, 7.6), pave)
	var wood := Kit.noisy("4a3828", "6b533c", 0.8, 0.03)
	for i in 10:   # utility poles
		var x := -72.0 + i * 16
		Kit.cyl(self, 0.11, 0.16, 7.2, Vector3(x, 3.6, 11.1), wood)
		Kit.box(self, Vector3(0.12, 0.14, 1.9), Vector3(x, 6.35, 11.1), wood)
		for k in 5: Kit.cyl(self, 0.03, 0.045, 0.12, Vector3(x, 6.48, 11.1 + (k - 2) * 0.4), Kit.mat("7fb7a6", 0.2))
		Kit.body(self, Vector3(0.3, 7, 0.3), Vector3(x, 3.5, 11.1), 4)
		var p := Kit.body(self, Vector3(1.0, 7.2, 2.2), Vector3(x, 3.6, 11.1), 16)
		p.set_meta("pole", Vector3(x, 6.56, 11.1))
		if i % 2 == 0:   # street lamp on every other pole
			Kit.box(self, Vector3(0.08, 0.08, 1.6), Vector3(x, 5.5, 11.9), Kit.mat("50555a", 0.5, 0.6))
			Kit.box(self, Vector3(0.24, 0.07, 0.5), Vector3(x, 5.45, 12.7), lamp_mat)
			var l := OmniLight3D.new()
			l.position = Vector3(x, 5.0, 13.2)
			l.omni_range = 17
			l.light_color = Color("ffd9a0")
			add_child(l)
			lamps.append(l)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 46:   # trees behind and between the houses
		var x := r.randf_range(-95, 95)
		var z := r.randf_range(42, 70) if i < 26 else r.randf_range(-34, -14)
		tree(Vector3(x, 0, z), r.randf_range(0.8, 1.5), r)
	for p in [[-14.5, 26], [18.5, 26], [-31, 7], [34, 7], [54, 6], [36, 26], [-54, 7], [14, 5]]: tree(Vector3(p[0], 0, p[1]), 0.9, r)
	for c in [[-16, 18.7, "8c2f2b"], [15, 18.7, "2d4a66"], [33, 13.3, "c9c5b8"], [-36, 13.3, "3a5a45"], [52, 18.7, "3b3d42"]]: car(Vector3(c[0], 0, c[1]), c[2])
	van(Vector3(9.8, 0, 13.1))

## Grass that changes colour in big patches and small blades, so it does not look flat.
func grass_mat() -> ShaderMaterial:
	var n := FastNoiseLite.new()
	n.frequency = 0.02
	n.fractal_octaves = 5
	var tx := NoiseTexture2D.new()
	tx.width = 512
	tx.height = 512
	tx.seamless = true
	tx.generate_mipmaps = true
	tx.noise = n
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode specular_disabled;
uniform sampler2D n : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	float big = smoothstep(0.3, 0.7, texture(n, w * 0.013).r);
	float mid = texture(n, w.yx * 0.09).r;
	float fine = texture(n, w * vec2(1.3, 0.9)).r;
	vec3 c = mix(vec3(0.085, 0.16, 0.035), vec3(0.19, 0.27, 0.07), big * 0.6 + mid * 0.4);
	c = mix(c, vec3(0.25, 0.24, 0.09), smoothstep(0.62, 0.8, mid) * 0.4);
	ALBEDO = c * (0.55 + fine * 0.95);
	ROUGHNESS = 1.0;
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("n", tx)
	return m

func on_grass(x: float, z: float) -> bool:
	if z > 8.7 and z < 23.3: return false
	if absf(x) < 8.6 and z > -6.6 and z < 6.6: return false
	if x > 0.7 and x < 5.1 and z > 0 and z < 9.5: return false
	for s in Catalog.SITES:
		var half := 8.0 if s.type == "office" else 5.6
		if absf(x - s.x) > half: continue
		if s.side == 1 and z > 26.6 and z < 38: return false
		if s.side == -1 and z > -6 and z < 5.4 and s.type != "mast": return false
		if absf(x - s.x) < 2.3 and ((s.side == 1 and z < 27) or (s.side == -1 and z > 5)): return false
	return true

## Little clumps of grass and a few flowers. One draw call each.
func tufts() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 11
	for kind in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 7:
			var a := k * 2.4
			var o := Vector3(cos(a), 0, sin(a)) * 0.07 * (k % 3)
			var sd := Vector3(-sin(a), 0, cos(a)) * 0.014
			var tip := o + Vector3(cos(a) * 0.07, 0.13 + (k % 3) * 0.05, sin(a) * 0.07)
			var low := Color(0.22, 0.32, 0.12)
			var high := Color(0.5, 0.62, 0.27)
			for q in [[o - sd, low], [tip, high], [o + sd, low]]:
				st.set_normal(Vector3.UP)
				st.set_color(q[1])
				st.add_vertex(q[0])
			if kind == 1 and k < 3:
				for e in [Vector3(-0.03, 0, -0.03), Vector3(0.03, 0, -0.03), Vector3(0.03, 0, 0.03), Vector3(-0.03, 0, -0.03), Vector3(0.03, 0, 0.03), Vector3(-0.03, 0, 0.03)]:
					st.set_normal(Vector3.UP)
					st.set_color(Color(0.95, 0.9, 0.7))
					st.add_vertex(tip + e)
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 1.0
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = st.commit()
		mm.instance_count = 7000 if kind == 0 else 350
		var i := 0
		while i < mm.instance_count:
			var x := r.randf_range(-96, 96)
			var z := r.randf_range(-20, 50)
			if not on_grass(x, z): continue
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.7, 1.5)), Vector3(x, 0.01, z)))
			i += 1
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

## Hedges and road barriers show where the map ends.
func edges() -> void:
	var leaf := Kit.noisy("2f4a22", "4d6b2e", 0.7, 0.05)
	for z in [LIMIT.position.y - 1.0, LIMIT.end.y + 1.0]:
		Kit.box(self, Vector3(198, 1.7, 1.0), Vector3(0, 0.85, z), leaf)
		Kit.body(self, Vector3(200, 4, 1.0), Vector3(0, 2, z), 4)
	for x in [LIMIT.position.x - 1.0, LIMIT.end.x + 1.0]:
		for q in [[LIMIT.position.y - 1, 11.4], [20.6, LIMIT.end.y + 1]]:
			Kit.box(self, Vector3(1.0, 1.7, q[1] - q[0]), Vector3(x, 0.85, (q[0] + q[1]) / 2), leaf)
		for k in 9: Kit.box(self, Vector3(0.12, 0.32, 1.02), Vector3(x, 0.85, 11.9 + k * 1.02), Kit.mat("d8432f" if k % 2 else "f0eee6", 0.6))
		for z in [12.4, 16.0, 19.6]: Kit.box(self, Vector3(0.5, 0.9, 0.1), Vector3(x, 0.45, z), Kit.mat("50555a", 0.5, 0.5))
		Kit.body(self, Vector3(1.0, 4, 112), Vector3(x, 2, 19), 4)

func tree(p: Vector3, s: float, r: RandomNumberGenerator) -> void:
	Kit.cyl(self, 0.12 * s, 0.2 * s, 2.4 * s, p + Vector3(0, 1.2 * s, 0), Kit.noisy("4a3828", "6b533c", 0.8, 0.03))
	for i in 4:
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var rad := r.randf_range(0.9, 1.4) * s
		sm.radius = rad
		sm.height = rad * 1.8
		sm.radial_segments = 14
		sm.rings = 7
		m.mesh = sm
		m.material_override = Kit.noisy("2f4a22", "5d7c37", 0.7, 0.05)
		m.position = p + Vector3(r.randf_range(-0.8, 0.8) * s, (2.6 + i * 0.45) * s, r.randf_range(-0.8, 0.8) * s)
		add_child(m)
	Kit.body(self, Vector3(0.4, 3, 0.4), p + Vector3(0, 1.5, 0), 4)

func car(p: Vector3, col: String) -> void:
	var b := Kit.Builder.new()
	var c := Color(col)
	b.add(Vector3(0, 0.55, 0), Vector3(4.2, 0.55, 1.75), c)
	b.add(Vector3(-0.15, 1.05, 0), Vector3(2.2, 0.5, 1.55), Color("20262c"))
	b.add(Vector3(-0.15, 1.32, 0), Vector3(1.9, 0.06, 1.5), c)
	for x in [-1.3, 1.3]:
		for z in [-0.8, 0.8]: b.add(Vector3(x, 0.32, z), Vector3(0.62, 0.62, 0.2), Color("101112"))
	b.add(Vector3(2.1, 0.62, 0), Vector3(0.03, 0.14, 1.5), Color("e9e4cf"))
	b.add(Vector3(-2.1, 0.62, 0), Vector3(0.03, 0.14, 1.5), Color("7a1512"))
	b.done(self, 0.3, 0.4).position = p
	Kit.body(self, Vector3(4.2, 1.4, 1.8), p + Vector3(0, 0.7, 0), 4)

func van(p: Vector3) -> void:
	var b := Kit.Builder.new()
	var c := Color("eae6da")
	b.add(Vector3(-0.5, 1.25, 0), Vector3(3.6, 1.8, 1.9), c)
	b.add(Vector3(1.75, 0.85, 0), Vector3(1.3, 1.0, 1.9), c)
	b.add(Vector3(1.5, 1.6, 0), Vector3(0.7, 0.7, 1.75), Color("20262c"))
	b.add(Vector3(-0.5, 1.0, 0), Vector3(3.62, 0.22, 1.92), Color("ff9f43"))
	b.add(Vector3(-0.6, 2.3, 0), Vector3(3.0, 0.06, 0.5), Color("a9adb0"))
	for x in [-1.5, 1.6]:
		for z in [-0.87, 0.87]: b.add(Vector3(x, 0.38, z), Vector3(0.72, 0.72, 0.2), Color("101112"))
	b.done(self, 0.35, 0.2).position = p
	Kit.body(self, Vector3(4.9, 2.2, 1.95), p + Vector3(0, 1.1, 0), 4)
	Kit.label(self, G.company, p + Vector3(-0.5, 1.6, 0.97), 0.006, Color("20303a"))

# ------------------------------------------------------------------ HQ
func build_hq() -> void:
	var wall := Kit.noisy("c9c6bd", "d6d3ca", 0.4, 0.02)
	var out := Kit.noisy("7b8287", "8c9398", 0.4, 0.03)
	var tile := Kit.mat("8c9296", 0.45, 0.05)
	Kit.box(self, Vector3(16.1, 0.1, 12.3), Vector3(0, 0.02, 0.05), tile)
	var g := Kit.Builder.new()
	for i in 27: g.add(Vector3(-7.8 + i * 0.6, 0.071, 0), Vector3(0.012, 0.004, 12), Color("5c6266"))
	for i in 20: g.add(Vector3(0, 0.071, -5.7 + i * 0.6), Vector3(16, 0.004, 0.012), Color("5c6266"))
	g.done(self)
	var parts := [[Vector3(16.4, 3.7, 0.2), Vector3(0, 1.85, -6.1)], [Vector3(0.2, 3.7, 12), Vector3(-8.1, 1.85, 0)], [Vector3(0.2, 3.7, 12), Vector3(8.1, 1.85, 0)],
		[Vector3(10.2, 3.7, 0.2), Vector3(-3.1, 1.85, 6.1)], [Vector3(1.8, 1.2, 0.2), Vector3(2.9, 3.1, 6.1)], [Vector3(0.7, 3.7, 0.2), Vector3(4.15, 1.85, 6.1)],
		[Vector3(3, 1, 0.2), Vector3(6, 0.5, 6.1)], [Vector3(3, 1.2, 0.2), Vector3(6, 3.1, 6.1)], [Vector3(0.7, 3.7, 0.2), Vector3(7.85, 1.85, 6.1)]]
	for p in parts:
		Kit.solid(self, p[0], p[1], wall)
		var o: Vector3 = p[1]
		var n := Vector3(signf(o.x), 0, 0) if p[0].x < 0.3 else Vector3(0, 0, signf(o.z))
		Kit.box(self, p[0] + Vector3(0.01, 0, 0.01), o + n * 0.06, out)
	var gl := StandardMaterial3D.new()
	gl.albedo_color = Color(0.6, 0.8, 0.85, 0.16)
	gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gl.roughness = 0.05
	Kit.solid(self, Vector3(3, 1.5, 0.04), Vector3(6, 1.75, 6.1), gl).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x in [4.5, 6.0, 7.5]: Kit.box(self, Vector3(0.06, 1.5, 0.12), Vector3(x, 1.75, 6.12), Kit.mat("2b2f33", 0.5, 0.5))
	for x in [1.97, 3.83]: Kit.box(self, Vector3(0.08, 2.5, 0.3), Vector3(x, 1.25, 6.12), Kit.mat("ff9f43", 0.5))
	Kit.box(self, Vector3(1.94, 0.08, 0.3), Vector3(2.9, 2.52, 6.12), Kit.mat("ff9f43", 0.5))
	Kit.solid(self, Vector3(16.9, 0.25, 13), Vector3(0, 3.8, 0), Kit.noisy("55595d", "63686c", 0.3))
	Kit.box(self, Vector3(16, 0.02, 12), Vector3(0, 3.66, 0), Kit.mat("e2e2de", 0.9))
	Kit.box(self, Vector3(6.4, 0.95, 0.12), Vector3(-3.1, 4.45, 6.3), Kit.mat("10222c", 0.4))
	Kit.label(self, G.company, Vector3(-3.1, 4.45, 6.38), 0.0085, Color("ffb347"), 72)
	hq_mat = Kit.mat("f4f8ff", 0.5, 0, 2.2).duplicate()
	for x in [-4.8, 0.0, 4.8]:
		for z in [-2.4, 2.6]:
			Kit.box(self, Vector3(1.6, 0.05, 0.5), Vector3(x, 3.62, z), hq_mat)
			var l := OmniLight3D.new()
			l.position = Vector3(x, 3.1, z)
			l.omni_range = 7.5
			l.light_energy = 0.75
			l.light_color = Color("fff6ea")
			l.light_specular = 0.2
			add_child(l)
			hq_lights.append(l)
	# overhead cable tray
	var tb := Kit.Builder.new()
	var steel := Color("9aa0a4")
	for z in [-3.25, -2.85]: tb.add(Vector3(-2.8, 2.95, z), Vector3(9.6, 0.07, 0.03), steel)
	for i in 32: tb.add(Vector3(-7.5 + i * 0.3, 2.93, -3.05), Vector3(0.03, 0.02, 0.4), steel)
	for x in [-4.2, -3.8]: tb.add(Vector3(x, 2.95, 1.5), Vector3(0.03, 0.07, 8.7), steel)
	for i in 29: tb.add(Vector3(-4, 2.93, -2.7 + i * 0.3), Vector3(0.4, 0.02, 0.03), steel)
	for p in [[-7, -3.05], [-1, -3.05], [1.8, -3.05], [-4, 0], [-4, 3], [-4, 5.4]]: tb.add(Vector3(p[0], 3.3, p[1]), Vector3(0.02, 0.7, 0.02), steel)
	tb.done(self, 0.4, 0.7)
	Kit.body(self, Vector3(9.6, 0.06, 0.45), Vector3(-2.8, 2.94, -3.05), 16)
	Kit.body(self, Vector3(0.45, 0.06, 8.7), Vector3(-4, 2.94, 1.5), 16)
	for x in [-4.0, 0.6]:   # wall conduits
		Kit.box(self, Vector3(0.42, 0.42, 0.5), Vector3(x, 2.8, 6.1), Kit.mat("ff9f43", 0.5))
		Kit.box(self, Vector3(0.3, 0.3, 0.52), Vector3(x, 2.8, 6.1), Kit.mat("0c0d0e", 1.0))
		var c := Kit.body(self, Vector3(0.8, 0.8, 0.8), Vector3(x, 2.8, 6.1), 16)
		c.set_meta("conduit", Vector3(x, 2.8, 6.1))
		Kit.label(self, "OUTSIDE CONDUIT", Vector3(x, 2.48, 5.98), 0.0022, Color("30363a")).rotation.y = PI
	for i in 2:   # carrier jacks
		var h := jack("t" + "AB"[i], "handoff", "Carrier %s internet" % "AB"[i], false)
		h.position = Vector3(-7.93, 1.5, 0.4 + i * 1.3)
		h.rotation.y = PI / 2
		add_child(h)
		G.handoffs.append(h)
		var l := Kit.label(h, "INTERNET\nCARRIER " + "AB"[i], Vector3(0, 0.3, 0), 0.0016, Color("23323a"))
		l.name = "tag"
	# desk
	var top := Kit.noisy("8a6a48", "a07e58", 0.9, 0.02, 0.6)
	Kit.box(self, Vector3(3.2, 0.06, 1.1), Vector3(5.2, 0.78, -3.6), top)
	for x in [3.8, 6.6]: Kit.box(self, Vector3(0.08, 0.75, 0.9), Vector3(x, 0.4, -3.6), Kit.mat("2b2f33", 0.5, 0.5))
	Kit.body(self, Vector3(3.2, 0.85, 1.1), Vector3(5.2, 0.42, -3.6), 4)
	var ms := Kit.mat("0e2a33", 0.3, 0, 0.6)
	for i in 3:
		var m := Node3D.new()
		m.position = Vector3(4.25 + i * 0.95, 1.2, -3.8 + (0.1 if i != 1 else 0.0))
		m.rotation.y = [0.22, 0.0, -0.22][i]
		add_child(m)
		Kit.box(m, Vector3(0.9, 0.54, 0.04), Vector3.ZERO, Kit.mat("15171a", 0.4))
		Kit.box(m, Vector3(0.85, 0.48, 0.01), Vector3(0, 0, 0.021), ms)
		Kit.box(m, Vector3(0.06, 0.25, 0.05), Vector3(0, -0.32, -0.02), Kit.mat("15171a", 0.4))
		var g2 := Kit.Builder.new()
		for k in 9: g2.add(Vector3(-0.36 + k * 0.09, -0.19 + absf(sin(k * 2.1 + i)) * 0.14, 0.03), Vector3(0.055, absf(sin(k * 2.1 + i)) * 0.28 + 0.02, 0.002), [Color("5fe0c0"), Color("ffb347"), Color("6fb4ff")][i])
		g2.done(m)
	Kit.box(self, Vector3(0.5, 0.02, 0.18), Vector3(5.2, 0.82, -3.35), Kit.mat("1d2023", 0.6))
	Kit.box(self, Vector3(0.55, 0.08, 0.5), Vector3(5.2, 0.5, -2.5), Kit.mat("2d3a44", 0.9))
	Kit.box(self, Vector3(0.5, 0.65, 0.07), Vector3(5.2, 0.9, -2.25), Kit.mat("2d3a44", 0.9))
	Kit.cyl(self, 0.04, 0.04, 0.45, Vector3(5.2, 0.25, -2.5), Kit.mat("50555a", 0.4, 0.7))
	var noc := Kit.body(self, Vector3(3.2, 1.0, 0.7), Vector3(5.2, 1.1, -3.7), 2)
	noc.set_meta("noc", true)
	# wall screen
	Kit.box(self, Vector3(4.6, 1.7, 0.08), Vector3(4.6, 2.55, -5.94), Kit.mat("0b0d0f", 0.4))
	Kit.box(self, Vector3(4.46, 1.56, 0.02), Vector3(4.6, 2.55, -5.89), Kit.mat("0b1d26", 0.6, 0, 0.35))
	screen = Kit.label(self, "", Vector3(2.5, 2.55, -5.87), 0.0028, Color("8ff0d6"))
	screen.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	screen2 = Kit.label(self, "", Vector3(4.65, 2.55, -5.87), 0.0028, Color("ffcf87"))
	screen2.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	for i in 5:   # floor marks where racks can go
		var x := -6.3 + i * 1.34
		for e in [[Vector3(1.24, 0.004, 0.03), Vector3(x + 0.04, 0.076, -3.72)], [Vector3(0.03, 0.004, 0.9), Vector3(x - 0.58, 0.076, -4.17)], [Vector3(0.03, 0.004, 0.9), Vector3(x + 0.66, 0.076, -4.17)]]:
			Kit.box(self, e[0], e[1], Kit.mat("ff9f43", 0.8))
		var rl := Kit.label(self, "RACK %d" % (i + 1), Vector3(x + 0.04, 0.08, -3.5), 0.003, Color("2b2f33"))
		rl.rotation = Vector3(-PI / 2, 0, 0)
	for w in [[Vector3(16, 0.14, 0.03), Vector3(0, 0.14, -5.98)], [Vector3(0.03, 0.14, 12), Vector3(-7.98, 0.14, 0)], [Vector3(0.03, 0.14, 12), Vector3(7.98, 0.14, 0)], [Vector3(10, 0.14, 0.03), Vector3(-3.1, 0.14, 5.98)]]:
		Kit.box(self, w[0], w[1], Kit.mat("3f474c", 0.7))
	# shelf of cable spools on the right wall
	for y in [0.45, 1.05, 1.65]:
		Kit.box(self, Vector3(0.55, 0.04, 3.0), Vector3(7.68, y, 0.4), Kit.mat("50565b", 0.5, 0.5))
	for z in [-1.08, 1.88]:
		Kit.box(self, Vector3(0.55, 1.7, 0.04), Vector3(7.68, 0.88, z), Kit.mat("50565b", 0.5, 0.5))
	Kit.body(self, Vector3(0.6, 2, 3), Vector3(7.68, 1, 0.4), 4)
	for i in 12:
		@warning_ignore("integer_division")
		var c0 := Vector3(7.66, 0.65 + (i / 6) * 0.6, -0.8 + (i % 6) * 0.48)
		for q in [[0.18, 0.2, -0.0, Cable.COLORS[i % 6]], [0.2, 0.02, -0.11, "c7b48f"], [0.2, 0.02, 0.11, "c7b48f"]]:
			Kit.cyl(self, q[0], q[0], q[1], c0 + Vector3(0, 0, q[2]), Kit.mat(q[3], 0.6)).rotation.x = PI / 2
	for i in 4: Kit.box(self, Vector3(0.4, 0.3, 0.55), Vector3(7.68, 1.82, -0.7 + i * 0.72), Kit.noisy("a57f52", "b98f5f", 1.2, 0.03))
	# whiteboard on the left wall
	Kit.box(self, Vector3(0.04, 1.3, 2.4), Vector3(-7.97, 1.8, 4.2), Kit.mat("50565b", 0.5, 0.5))
	Kit.box(self, Vector3(0.05, 1.2, 2.3), Vector3(-7.96, 1.8, 4.2), Kit.mat("f3f4f1", 0.3))
	var wb := Kit.label(self, "INTERNET\n   |  fibre\nROUTER   gives out IPs\n   |  copper\nSWITCH\n   |         |\nSERVER   HOMES\nDNS, web, database", Vector3(-7.93, 1.8, 5.2), 0.0026, Color("24508a"))
	wb.rotation.y = PI / 2
	wb.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	# delivery pad and air conditioner
	Kit.box(self, Vector3(3.0, 0.015, 1.8), Vector3(5.6, 0.08, 3.6), Kit.mat("ff9f43", 0.8))
	Kit.box(self, Vector3(2.85, 0.018, 1.65), Vector3(5.6, 0.081, 3.6), Kit.mat("5a6064", 0.8))
	var dl := Kit.label(self, "DELIVERIES", Vector3(5.6, 0.095, 4.2), 0.005, Color("ffcf87"))
	dl.rotation = Vector3(-PI / 2, 0, 0)
	Kit.box(self, Vector3(1.4, 2.1, 0.7), Vector3(0.9, 1.1, -5.6), Kit.mat("d5d8d8", 0.5))
	var ac := Kit.Builder.new()
	for i in 14: ac.add(Vector3(0.9, 0.35 + i * 0.08, -5.24), Vector3(1.2, 0.03, 0.02), Color("5b6165"))
	ac.done(self)
	Kit.label(self, "COOLING", Vector3(0.9, 1.9, -5.24), 0.002, Color("30363a"))
	Kit.body(self, Vector3(1.4, 2.1, 0.7), Vector3(0.9, 1.1, -5.6), 5)
	fan = AudioStreamPlayer3D.new()
	fan.stream = Sfx.fan_loop()
	fan.position = Vector3(-3.6, 1.2, -4)
	fan.unit_size = 3.0
	fan.max_distance = 16
	add_child(fan)

func add_rack_node(id: String, n: int, outdoor: bool) -> Rack:
	var r := Rack.new()
	add_child(r)
	r.setup(id, n, outdoor)
	return r

func add_rack(i: int) -> void:
	add_rack_node("rack%d" % (i + 1), 20, false).position = Vector3(-6.3 + i * 1.34, 0.07, -4.3)

## A wall box with one copper and one fibre socket (or fibre only for carriers).
func jack(id: String, k: String, ttl: String, copper: bool) -> PortHost:
	var h := PortHost.new()
	h.nid = id
	h.kind = k
	h.title = ttl
	h.collision_layer = 2
	h.collision_mask = 0
	var b := Kit.Builder.new()
	b.add(Vector3(0, 0, -0.05), Vector3(0.42, 0.34, 0.1), Color("dfe2e0"))
	b.add(Vector3(0, 0.13, 0.002), Vector3(0.42, 0.06, 0.008), Color("ff9f43"))
	var list := [["rj", Vector3(-0.09, -0.03, 0)], ["sfp", Vector3(0.09, -0.03, 0)]] if copper else [["sfp", Vector3(0, -0.03, 0)]]
	for p in list:
		h.add_port(p[0], "copper" if p[0] == "rj" else "fibre", p[1])
		b.add(p[1], Vector3(0.07, 0.06, 0.008), Color("8d9296") if p[0] == "rj" else Color("c9a24a"))
		b.add(p[1] + Vector3(0, 0, 0.003), Vector3(0.036, 0.03, 0.006), Color("08090a"))
	b.done(h, 0.6, 0.1)
	Kit.shape(h, Vector3(0.5, 0.42, 0.12), Vector3(0, 0, -0.05))
	h.make_leds()
	G.hosts[id] = h
	return h

# ------------------------------------------------------------------ customers
func build_site(i: int) -> void:
	var s: Dictionary = Catalog.SITES[i]
	var root := Node3D.new()
	root.position = Vector3(s.x, 0, 27.0 if s.side == 1 else 5.0)
	root.rotation.y = PI if s.side == 1 else 0.0   # local +Z faces the road
	add_child(root)
	var r := RandomNumberGenerator.new()
	r.seed = i * 31 + 4
	var top := 5.0
	var jx := 2.6
	match s.type:
		"home":
			var tones: Array = [["b8a583", "c9b795"], ["8f9ea6", "a3b1b8"], ["b98068", "c99179"], ["d3cdbd", "e0dacb"], ["8b9a7b", "9dab8c"]][i % 5]
			Kit.solid(root, Vector3(9, 3.2, 7.5), Vector3(0, 1.6, -3.75), Kit.noisy(tones[0], tones[1], 0.4))
			var roof := MeshInstance3D.new()
			var pm := PrismMesh.new()
			pm.size = Vector3(8.6, 2.4, 10)
			roof.mesh = pm
			roof.material_override = Kit.noisy(["5a3a32", "3f454b", "4b4038"][i % 3], ["6f4a3f", "50575e", "5e5148"][i % 3], 0.8, 0.06)
			roof.position = Vector3(0, 4.35, -3.75)
			roof.rotation.y = PI / 2
			root.add_child(roof)
			Kit.box(root, Vector3(0.7, 1.8, 0.7), Vector3(-2.8, 5.0, -4.6), Kit.noisy("7a4a3a", "8c5a49", 1.0))
			Kit.box(root, Vector3(1.1, 2.2, 0.08), Vector3(0, 1.1, 0.02), Kit.mat(["2f4b57", "7a2f2a", "3c5a41"][i % 3], 0.5))
			Kit.box(root, Vector3(1.8, 0.14, 1.4), Vector3(0, 0.05, 0.7), Kit.noisy("7a7872", "94918a", 0.3, 0.03))
			for x in [-3.0, 3.6 - 0.2]:
				window(root, Vector3(x if x < 0 else 1.75, 1.7, 0), Vector2(1.3, 1.2))
			jx = 3.4
			top = 6.2
		"shop":
			Kit.solid(root, Vector3(10, 4.0, 8), Vector3(0, 2, -4), Kit.noisy("a35f48", "b5705a", 0.5, 0.03))
			Kit.box(root, Vector3(10.3, 0.3, 8.3), Vector3(0, 4.1, -4), Kit.mat("3a3d40"))
			window(root, Vector3(-2.2, 1.5, 0), Vector2(4.2, 2.0))
			Kit.box(root, Vector3(1.1, 2.3, 0.08), Vector3(1.2, 1.15, 0.02), Kit.mat("20303a", 0.3))
			for k in 8: Kit.box(root, Vector3(0.9, 0.06, 1.3), Vector3(-4.05 + k * 0.9, 2.85, 0.6), Kit.mat("e9e2d0" if k % 2 else "2d6a62")).rotation.x = 0.3
			Kit.label(root, s.name, Vector3(0, 3.5, 0.03), 0.009, Color("fff3dc"), 64)
			jx = 3.6
			top = 4.6
		"office":
			var fl := 4 if s.mbps > 1000 else 2
			Kit.solid(root, Vector3(15, fl * 3.2 + 0.6, 10), Vector3(0, (fl * 3.2 + 0.6) / 2, -5), Kit.noisy("9a9c98", "acaea9", 0.3) if fl == 4 else Kit.noisy("a8794f", "b98a5f", 0.5))
			for f in fl:
				for k in 6:
					if f == 0 and k in [3, 5]: continue
					window(root, Vector3(-6 + k * 2.4, 1.9 + f * 3.2, 0), Vector2(1.7, 1.5))
			Kit.box(root, Vector3(1.8, 2.5, 0.08), Vector3(1.2, 1.25, 0.03), Kit.mat("20303a", 0.2, 0.2))
			Kit.label(root, s.name, Vector3(0, fl * 3.2 + 0.1, 0.04), 0.011, Color("22303a"), 64)
			jx = 5.4
			top = fl * 3.2 + 1.4
		"mast":
			Kit.cyl(root, 0.1, 0.18, 8, Vector3(2.6, 4, -0.6), Kit.mat("9aa0a4", 0.4, 0.7))
			for a in 3:
				var q := Kit.box(root, Vector3(0.3, 1.1, 0.12), Vector3(2.6 + sin(a * TAU / 3) * 0.35, 7.5, -0.6 + cos(a * TAU / 3) * 0.35), Kit.mat("eceeee", 0.5))
				q.rotation.y = a * TAU / 3
			Kit.solid(root, Vector3(1.2, 2.0, 0.5), Vector3(2.6, 1, -0.25), Kit.mat("6b7a70", 0.6))
			for b in 2:
				Kit.box(root, Vector3(1.8, 0.08, 0.5), Vector3(-2 - b * 3, 0.5, -1), Kit.noisy("8a6a48", "a07e58", 0.9))
				Kit.box(root, Vector3(1.6, 0.45, 0.3), Vector3(-2 - b * 3, 0.24, -1), Kit.mat("3a3d40"))
			Kit.label(root, "PARK WI-FI", Vector3(2.6, 1.8, 0.01), 0.004, Color("eaf4ee"))
			jx = 2.6
			top = 8.6
	var h := jack("site%d" % i, "site", s.name, true)
	h.position = Vector3(jx, 1.35, 0.11)
	root.add_child(h)
	# floating status and Wi-Fi waves
	var l := Kit.label(self, "", root.position + Vector3(0, top + 0.9, -2 * (-1 if s.side == 1 else 1)), 0.011, Color.WHITE)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.outline_size = 10
	l.visibility_range_end = 62
	var rings: Array = []
	for k in 3:
		var m := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.96
		tm.outer_radius = 1.0
		tm.rings = 40
		tm.ring_segments = 6
		m.mesh = tm
		var mm := StandardMaterial3D.new()
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mm.albedo_color = Color("5fe0c0")
		m.material_override = mm
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.position = l.position + Vector3(2.6 if s.type == "mast" else 0.0, -0.9 if s.type != "mast" else -1.5, 0)
		m.visible = false
		add_child(m)
		rings.append(m)
	site_fx["site%d" % i] = {"label": l, "rings": rings}

func window(root: Node3D, p: Vector3, s: Vector2) -> void:
	Kit.box(root, Vector3(s.x + 0.16, s.y + 0.16, 0.06), p, Kit.mat("e8e5da", 0.7))
	Kit.box(root, Vector3(s.x, s.y, 0.08), p, win_mat)
	Kit.box(root, Vector3(0.05, s.y, 0.1), p, Kit.mat("e8e5da", 0.7))

# ------------------------------------------------------------------ deliveries
static func box_pos(i: int, ty: String) -> Vector3:
	@warning_ignore("integer_division")
	return Vector3(4.6 + (i % 4) * 0.68, 0.09 + (0.26 + Catalog.DEV[ty].u * 0.05) / 2, 3.2 + (i / 4) * 0.75)

func refresh_boxes() -> void:
	for c in box_root.get_children(): c.queue_free()
	for i in G.boxes.size():
		var ty: String = G.boxes[i]
		var h: float = 0.26 + Catalog.DEV[ty].u * 0.05
		var p := box_pos(i, ty)
		var b := Kit.body(box_root, Vector3(0.6, h, 0.6), p, 6)
		b.set_meta("box", i)
		Kit.box(b, Vector3(0.6, h, 0.6), Vector3.ZERO, Kit.noisy("a57f52", "b98f5f", 1.2, 0.03))
		Kit.box(b, Vector3(0.09, h + 0.006, 0.606), Vector3.ZERO, Kit.mat("d8c193", 0.4))
		var l := Kit.label(b, Catalog.DEV[ty].short, Vector3(0, h / 2 + 0.006, 0), 0.0028, Color("2a1d10"))
		l.rotation = Vector3(-PI / 2, 0, 0)

# ------------------------------------------------------------------ animation
func _process(dt: float) -> void:
	t += dt
	daylight()
	blink_t += dt
	if blink_t > 0.12:
		blink_t = 0
		for h: PortHost in G.hosts.values(): h.blink()
		update_sites()
	traffic()

func daylight() -> void:
	var h: float = G.hour()
	var el := sin((h - 6.0) / 12.0 * PI)      # sun height
	var day := smoothstep(-0.12, 0.3, el)
	sun.rotation = Vector3(-asin(clampf(absf(el) * 0.85 + 0.12, 0, 1)), 0.6 + (h - 12) * 0.12, 0)
	sun.light_energy = lerpf(0.12, 1.1, day)
	sun.light_color = Color("7f9bd6").lerp(Color("ffb877").lerp(Color("fff3e0"), smoothstep(0.1, 0.6, el)), day)
	sky.sky_top_color = Color("070b18").lerp(Color("5487bd"), day)
	sky.sky_horizon_color = Color("1a2136").lerp(Color("e0a070").lerp(Color("b9d0e2"), smoothstep(0.1, 0.5, el)), day)
	sky.ground_horizon_color = sky.sky_horizon_color
	sky.ground_bottom_color = Color("0a0d14").lerp(Color("56604c"), day)
	env.fog_light_color = sky.sky_horizon_color
	env.ambient_light_color = Color("5a6a94").lerp(Color("d5d9da"), day)
	env.ambient_light_energy = lerpf(0.5, 0.75, day)
	win_mat.emission_energy_multiplier = lerpf(1.5, 0.0, day)
	lamp_mat.emission_energy_multiplier = lerpf(4.0, 0.0, day)
	for l: OmniLight3D in lamps: l.light_energy = lerpf(5.0, 0.0, day)
	for l: OmniLight3D in hq_lights:
		l.light_energy = 0.75 if G.grid_up else 0.12
		l.light_color = Color("fff6ea") if G.grid_up else Color("ff5a3c")
	hq_mat.emission_energy_multiplier = 1.6 if G.grid_up else 0.1
	var n: int = G.devices().filter(func(d): return d.on and not d.rack.outdoor).size()
	if n > 0 and not fan.playing and G.playing: fan.play()
	fan.volume_db = linear_to_db(clampf(n * 0.12, 0.001, 0.8))

func update_sites() -> void:
	for c in G.contracts:
		if c.kind != "isp": continue
		var fx: Dictionary = site_fx[c.site]
		var l: Label3D = fx.label
		var live: bool = c.status == "active" and c.q > 0.05
		l.visible = c.status in ["active", "lead"]
		if c.status == "lead":
			l.text = "%s\nwants internet" % c.name
			l.modulate = Color("ffcf87")
		elif live:
			l.text = "%s\n%s  %d ms" % [c.name, G.speed(c.now * c.q), int(c.ms)]
			l.modulate = Color("8ff0d6") if c.q > 0.9 else Color("ffb347")
		else:
			l.text = "%s\n%s" % [c.name, c.state]
			l.modulate = Color("ff8a75")
		for k in 3:
			var m: MeshInstance3D = fx.rings[k]
			m.visible = live
			if live:
				var f := fmod(t * 0.35 + k / 3.0, 1.0)
				m.scale = Vector3(1, 0.6, 1) * (0.5 + f * 5.0)
				m.material_override.albedo_color.a = (1.0 - f) * 0.55
	for i in 2:
		var h: PortHost = G.handoffs[i]
		var tier: int = G.transit[h.nid]
		(h.get_node("tag") as Label3D).text = "INTERNET\nCARRIER %s\n%s" % ["AB"[i], "not leased" if tier < 0 else ("OUTAGE" if G.outage == h.nid else Catalog.TRANSIT[tier].name)]
	var down: int = G.contracts.filter(func(c): return c.status == "active" and c.q < 0.5).size()
	screen.text = "NETWORK\n\nOnline   %d\nDown     %d\nRoom     %d C\nPower    %s" % [G.live(), down, int(G.temp), "OK" if G.grid_up else "CUT"]
	screen2.text = "TRAFFIC\n\nInternet %s\nDNS      %s\nEarning  %s/day\nCosts    %s/day" % [G.speed(G.net.transit_load), "OK" if G.net.dns_ok() else "DOWN", G.money(G.income), G.money(G.costs)]

func traffic() -> void:
	var n := 0
	if show_traffic:
		for c: Cable in G.cables:
			if not c.up: continue
			var rad := c.radius() * 1.7
			var sp := clampf(c.length / 4.0, 0.35, 8.0)
			for dir in 2:
				var ld := c.load_ab if dir == 0 else c.load_ba
				if ld < 0.5: continue
				var cnt := clampi(int(sqrt(ld / c.cap()) * 10.0 * maxf(1.0, c.length / 18.0)) + 1, 1, 40)
				var col := Color("6ff5ff") if dir == 0 else Color("ffc04d")
				for k in cnt:
					if n >= DOTS: break
					var f := fposmod(t * sp / c.length + float(k) / cnt + dir * 0.37, 1.0)
					if dir == 1: f = 1.0 - f
					dots.set_instance_transform(n, Transform3D(Basis().scaled(Vector3.ONE * rad), c.at(f * c.length)))
					dots.set_instance_color(n, col)
					n += 1
	dots.visible_instance_count = n
