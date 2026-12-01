class_name ToolRig
extends Node3D
## Ekranın altında görünen eldivenli eller ve yıkama tabancası.
## Tabanca parmağın dokunduğu noktaya döner; su/köpük jeti ve sıçrama efektleri burada.

var gun: Node3D
var nozzle: Node3D
var foam_can: Node3D
var jet: MeshInstance3D
var jet_mat: ShaderMaterial
var splash: CPUParticles3D
var mud_bits: CPUParticles3D
var mist: CPUParticles3D
var foam_bits: CPUParticles3D
var tool := "su"
var spraying := false
var _noise: Texture2D

var m_glove: StandardMaterial3D
var m_sleeve: StandardMaterial3D
var m_yellow: StandardMaterial3D
var m_dark: StandardMaterial3D
var m_metal: StandardMaterial3D
var m_foamcan: StandardMaterial3D


func build(noise: Texture2D) -> void:
	_noise = noise
	m_glove = _mat(Color(0.07, 0.075, 0.085), 0.55, 0.0)
	m_sleeve = _mat(Color(0.07, 0.2, 0.48), 0.85, 0.0)
	m_yellow = _mat(Color(0.95, 0.74, 0.12), 0.35, 0.0)
	m_dark = _mat(Color(0.06, 0.06, 0.07), 0.5, 0.0)
	m_metal = _mat(Color(0.7, 0.72, 0.75), 0.25, 0.9)
	m_foamcan = _mat(Color(0.92, 0.96, 1.0, 0.78), 0.2, 0.0)
	m_foamcan.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	position = Vector3(0.2, -0.14, -0.56)
	scale = Vector3.ONE * 0.85
	gun = Node3D.new()
	add_child(gun)

	_box(gun, Vector3(0.05, 0.07, 0.15), Vector3(0, 0, 0.03), m_yellow)
	_box(gun, Vector3(0.052, 0.02, 0.15), Vector3(0, -0.028, 0.03), m_dark)
	var grip := _box(gun, Vector3(0.04, 0.12, 0.05), Vector3(0, -0.09, 0.08), m_dark)
	grip.rotation_degrees.x = -14.0
	_limb(gun, Vector3(0, 0.02, -0.07), Vector3(0, 0.02, -0.78), 0.011, m_metal)
	_limb(gun, Vector3(0, 0.02, -0.78), Vector3(0, 0.02, -0.85), 0.019, m_dark)
	_limb(gun, Vector3(0, 0.02, -0.85), Vector3(0, 0.02, -0.865), 0.012, m_yellow)
	nozzle = Node3D.new()
	nozzle.position = Vector3(0, 0.02, -0.87)
	gun.add_child(nozzle)

	foam_can = Node3D.new()
	gun.add_child(foam_can)
	_limb(foam_can, Vector3(0, 0.02, -0.7), Vector3(0, -0.05, -0.7), 0.012, m_dark)
	var can := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.045
	cm.bottom_radius = 0.05
	cm.height = 0.17
	can.mesh = cm
	can.material_override = m_foamcan
	can.position = Vector3(0, -0.14, -0.7)
	foam_can.add_child(can)
	foam_can.visible = false

	# Sağ el: tabanca kabzasında
	_fist(gun, Vector3(0, -0.09, 0.08), Vector3(-14, 0, 0))
	_limb(gun, Vector3(0.0, -0.13, 0.12), Vector3(0.09, -0.55, 0.6), 0.048, m_sleeve)
	_limb(gun, Vector3(0.0, -0.12, 0.11), Vector3(0.01, -0.17, 0.16), 0.051, m_sleeve)
	# Sol el: mızrağın ortasında
	_fist(gun, Vector3(0, 0.02, -0.4), Vector3(90, 0, 0))
	_limb(gun, Vector3(-0.01, -0.02, -0.38), Vector3(-0.36, -0.55, 0.05), 0.048, m_sleeve)

	# Jet
	jet = MeshInstance3D.new()
	var jm := CylinderMesh.new()
	jm.top_radius = 0.01
	jm.bottom_radius = 0.07
	jm.height = 1.0
	jm.radial_segments = 12
	jm.rings = 1
	jm.cap_top = false
	jm.cap_bottom = false
	jet.mesh = jm
	jet_mat = ShaderMaterial.new()
	jet_mat.shader = load("res://shaders/jet.gdshader")
	jet_mat.set_shader_parameter("noise_tex", noise)
	jet.material_override = jet_mat
	jet.top_level = true
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jet.visible = false
	add_child(jet)

	splash = _particles(60, 0.55, Color(0.85, 0.93, 1.0, 0.9), 0.012, 1.2, 3.4, 75.0)
	mud_bits = _particles(26, 0.8, Color(0.33, 0.24, 0.14), 0.016, 0.6, 2.0, 60.0)
	foam_bits = _particles(30, 0.7, Color(0.97, 0.97, 1.0), 0.03, 0.3, 1.2, 70.0)
	mist = _mist()


func set_tool(t: String) -> void:
	tool = t
	foam_can.visible = t == "kopuk"
	if t == "kopuk":
		(jet.mesh as CylinderMesh).bottom_radius = 0.16
		jet_mat.set_shader_parameter("color", Color(1, 1, 1, 0.85))
		jet_mat.set_shader_parameter("density", 0.35)
		jet_mat.set_shader_parameter("speed", 2.5)
	else:
		(jet.mesh as CylinderMesh).bottom_radius = 0.07
		jet_mat.set_shader_parameter("color", Color(0.9, 0.97, 1.0, 0.8))
		jet_mat.set_shader_parameter("density", 0.5)
		jet_mat.set_shader_parameter("speed", 5.0)


func nozzle_global() -> Vector3:
	return nozzle.global_position


func aim_at(target: Vector3, k := 0.35) -> void:
	var from := gun.global_position
	if from.distance_to(target) < 0.2:
		return
	var desired := Transform3D(Basis.IDENTITY, from).looking_at(target, Vector3.UP)
	var cur := gun.global_basis.orthonormalized().get_rotation_quaternion()
	var q := cur.slerp(desired.basis.get_rotation_quaternion(), k)
	gun.global_basis = Basis(q)


func idle(cam: Camera3D) -> void:
	aim_at(cam.global_position - cam.global_basis.z * 4.0 + Vector3(0, -0.4, 0), 0.12)
	gun.position = gun.position.lerp(Vector3.ZERO, 0.2)


func spray(target: Vector3, normal: Vector3, hit: bool, mud_amount: float) -> void:
	spraying = true
	gun.position = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(0, 1.5)) * 0.002 * (1.0 if tool == "su" else 0.5)
	var a := nozzle_global()
	var b := target
	var v := a - b
	var length := v.length()
	if length < 0.05:
		return
	var y := v / length
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y)
	jet.global_transform = Transform3D(Basis(x, y * length, z), (a + b) * 0.5)
	jet.visible = true
	var show_hit := hit
	for p in [splash, mist]:
		p.emitting = show_hit and tool == "su"
	mud_bits.emitting = show_hit and tool == "su" and mud_amount > 0.25
	foam_bits.emitting = show_hit and tool == "kopuk"
	if show_hit:
		var nx := normal.cross(Vector3.UP)
		if nx.length() < 0.01:
			nx = normal.cross(Vector3.RIGHT)
		nx = nx.normalized()
		var basis := Basis(nx, normal, nx.cross(normal))
		for p in [splash, mist, mud_bits, foam_bits]:
			p.global_transform = Transform3D(basis, target + normal * 0.02)


func stop() -> void:
	spraying = false
	jet.visible = false
	for p in [splash, mist, mud_bits, foam_bits]:
		p.emitting = false


# --- yapım yardımcıları ---

func _mat(c: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _box(parent: Node3D, s: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _limb(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r * 1.05
	cm.height = a.distance_to(b)
	cm.radial_segments = 14
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	mi.transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)
	parent.add_child(mi)
	return mi


## Eldivenli yumruk: tutulan çubuğun etrafında halka + avuç + başparmak.
func _fist(parent: Node3D, at: Vector3, rot_deg: Vector3) -> void:
	var hand := Node3D.new()
	hand.position = at
	hand.rotation_degrees = rot_deg
	parent.add_child(hand)
	for i in 4:
		var t := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.02
		tm.outer_radius = 0.042
		tm.rings = 16
		tm.ring_segments = 10
		t.mesh = tm
		t.material_override = m_glove
		t.position = Vector3(0, -0.033 + i * 0.022, 0)
		t.scale = Vector3(1.0, 0.85, 1.12)
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hand.add_child(t)
	var palm := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.045
	sm.height = 0.1
	palm.mesh = sm
	palm.material_override = m_glove
	palm.position = Vector3(0.0, 0.0, 0.035)
	palm.scale = Vector3(1.0, 1.0, 0.8)
	palm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hand.add_child(palm)
	_limb(hand, Vector3(-0.035, 0.03, 0.02), Vector3(-0.03, 0.06, -0.03), 0.013, m_glove)


func _particles(amount: int, life: float, col: Color, size: float, v0: float, v1: float, spread: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = v0
	p.initial_velocity_max = v1
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var sm := SphereMesh.new()
	sm.radius = size
	sm.height = size * 2.0
	sm.radial_segments = 6
	sm.rings = 3
	p.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.2
	if col.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p.material_override = m
	p.top_level = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _mist() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 14
	p.lifetime = 0.9
	p.emitting = false
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.7
	p.gravity = Vector3(0, 0.2, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = curve
	var q := QuadMesh.new()
	q.size = Vector2(0.35, 0.35)
	p.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.55))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	var m := StandardMaterial3D.new()
	m.albedo_texture = gt
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(1, 1, 1, 0.7)
	p.material_override = m
	p.top_level = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p
