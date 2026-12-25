class_name Kit
## Small helpers for building meshes and materials in code.

static var cache := {}

static func mat(hex: String, rough := 0.8, metal := 0.0, emit := 0.0) -> StandardMaterial3D:
	var k := "%s/%s/%s/%s" % [hex, rough, metal, emit]
	if cache.has(k): return cache[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex)
	m.roughness = rough
	m.metallic = metal
	if emit > 0:
		m.emission_enabled = true
		m.emission = Color(hex)
		m.emission_energy_multiplier = emit
	cache[k] = m
	return m

## Surface with fine noise so big areas do not look flat.
static func noisy(a: String, b: String, scale := 0.25, freq := 0.02, rough := 0.95) -> StandardMaterial3D:
	var k := "n%s%s%s%s" % [a, b, scale, freq]
	if cache.has(k): return cache[k]
	var n := FastNoiseLite.new()
	n.frequency = freq
	n.fractal_octaves = 5
	var g := Gradient.new()
	g.set_color(0, Color(a))
	g.set_color(1, Color(b))
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = n
	t.color_ramp = g
	var m := StandardMaterial3D.new()
	m.albedo_texture = t
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.roughness = rough
	cache[k] = m
	return m

static func unshaded() -> StandardMaterial3D:
	if cache.has("un"): return cache["un"]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	cache["un"] = m
	return m

static func box(parent: Node, size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi

static func cyl(parent: Node, r1: float, r2: float, h: float, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r1
	c.bottom_radius = r2
	c.height = h
	c.radial_segments = 14
	c.rings = 1
	mi.mesh = c
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi

static func body(parent: Node, size: Vector3, pos: Vector3, layer := 1) -> StaticBody3D:
	var s := StaticBody3D.new()
	s.collision_layer = layer
	s.collision_mask = 0
	shape(s, size)
	s.position = pos
	parent.add_child(s)
	return s

static func shape(b: Node, size: Vector3, pos := Vector3.ZERO) -> void:
	var c := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	c.shape = bs
	c.position = pos
	b.add_child(c)

static func solid(parent: Node, size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	body(parent, size, pos)
	return box(parent, size, pos, m)

static func label(parent: Node, text: String, pos: Vector3, px: float, col := Color.WHITE, size := 48) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.pixel_size = px
	l.font_size = size
	l.outline_size = 0
	l.modulate = col
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	parent.add_child(l)
	return l

## Merges many coloured boxes into one mesh (cheap to draw).
class Builder:
	var st := SurfaceTool.new()
	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	func add(c: Vector3, s: Vector3, col: Color) -> void:
		var h := s * 0.5
		for ax in 3:
			for sg in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[ax] = sg
				var u := Vector3.ZERO
				u[(ax + 1) % 3] = h[(ax + 1) % 3]
				var v := Vector3.ZERO
				v[(ax + 2) % 3] = h[(ax + 2) % 3] * sg
				var o := c + n * h[ax]
				for p in [o - u - v, o + u + v, o + u - v, o - u - v, o - u + v, o + u + v]:
					st.set_color(col)
					st.set_normal(n)
					st.add_vertex(p)
	func done(parent: Node, rough := 0.55, metal := 0.35) -> MeshInstance3D:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = rough
		m.metallic = metal
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		parent.add_child(mi)
		return mi
