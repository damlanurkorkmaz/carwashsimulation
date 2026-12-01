extends Node3D
## Ana sahne: yıkama alanı, araba, kamera, aletler ve dış yıkama akışı
## (ön yıkama → köpük + bekleme → durulama) ile iş kuralları.

const DWELL := 10.0        # köpüğün bekleme süresi (oyunda saniye; gerçekte birkaç dakika)
const DRY_LIMIT := 30.0    # bu süreyi aşarsa köpük kurur
const MEASURE_EVERY := 0.25
const WATER_RADIUS := 0.2
const FOAM_RADIUS := 0.27

var noise_tex: NoiseTexture2D
var noise := FastNoiseLite.new()
var body: MeshInstance3D
var body_mats: Array[ShaderMaterial] = []
var body_dirt: DirtSurface
var dirts: Array[DirtSurface] = []
var camera_rig: CameraRig
var tool_rig: ToolRig
var hud: Hud
var sfx: Sfx

var tool := "su"
var touching := false
var touch_pos := Vector2.ZERO
var time_s := 0.0
var _measure_t := 0.0

var mud0 := 1.0
var film0 := 1.0
var mud_p := 0.0
var film_p := 0.0
var foam_cov := 0.0
var dwell_start := -1.0
var foam_dried := false
var last_foam := -1.0
var rinsed := false
var ys := {"pre": [], "foam": [], "rin": []}
var car_mid_y := 0.8


func _ready() -> void:
	noise.seed = 7
	noise.frequency = 1.6
	noise_tex = NoiseTexture2D.new()
	var nn := FastNoiseLite.new()
	nn.frequency = 0.03
	noise_tex.noise = nn
	noise_tex.seamless = true
	noise_tex.width = 256
	noise_tex.height = 256
	noise_tex.generate_mipmaps = true

	_build_environment()
	_build_car()

	camera_rig = CameraRig.new()
	add_child(camera_rig)
	tool_rig = ToolRig.new()
	camera_rig.camera.add_child(tool_rig)
	tool_rig.build(noise_tex)

	sfx = Sfx.new()
	add_child(sfx)

	hud = Hud.new()
	add_child(hud)
	hud.tool_selected.connect(select_tool)
	hud.camera_step.connect(func(d): camera_rig.step(d))
	hud.camera_height.connect(func():
		camera_rig.cycle_height()
		hud.set_height_name(camera_rig.height_name()))
	hud.new_job.connect(_new_job)
	Job.changed.connect(hud.refresh_job)
	Job.toast.connect(func(t, bad):
		hud.show_toast(t, bad)
		if bad:
			sfx.error()
			Input.vibrate_handheld(40)
		else:
			sfx.chime()
			Input.vibrate_handheld(15))
	Job.finished.connect(func(): get_tree().create_timer(1.5).timeout.connect(hud.show_final))

	_reset_state()
	hud.refresh_job()
	select_tool("su")

	if "--autotest" in OS.get_cmdline_user_args():
		var t: Node = load("res://scripts/dev_autotest.gd").new()
		t.main = self
		add_child(t)


# ---------------------------------------------------------------- ortam

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.32, 0.53, 0.84)
	psm.sky_horizon_color = Color(0.78, 0.86, 0.94)
	psm.ground_horizon_color = Color(0.62, 0.66, 0.7)
	psm.ground_bottom_color = Color(0.28, 0.3, 0.33)
	sky.sky_material = psm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 32, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 25.0
	add_child(sun)

	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor.mesh = pm
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/floor.gdshader")
	fm.set_shader_parameter("noise_tex", noise_tex)
	floor.material_override = fm
	add_child(floor)

	var wall := _mat(Color(0.86, 0.9, 0.94), 0.6)
	var blue := _mat(Color(0.16, 0.42, 0.74), 0.4)
	var dark := _mat(Color(0.2, 0.23, 0.27), 0.5)
	_box(Vector3(16, 4.6, 0.4), Vector3(0, 2.3, -3.6), wall)
	_box(Vector3(16, 0.35, 0.42), Vector3(0, 1.15, -3.6), blue)
	for x in [-5.6, 5.6]:
		_box(Vector3(0.4, 4.6, 0.4), Vector3(x, 2.3, -3.3), dark)
	_box(Vector3(11.6, 0.4, 0.6), Vector3(0, 4.5, -3.3), dark)
	var sign := Label3D.new()
	sign.text = "KÖPÜK OTO DETAY"
	sign.font_size = 96
	sign.pixel_size = 0.005
	sign.modulate = Color(0.04, 0.15, 0.3)
	sign.outline_size = 0
	sign.position = Vector3(0, 2.75, -3.38)
	add_child(sign)
	for b in [[Vector3(-3.2, 0.16, -2.9), Color(0.15, 0.45, 0.85)], [Vector3(-2.75, 0.16, -3.0), Color(0.85, 0.2, 0.18)]]:
		var bucket := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.17
		cm.bottom_radius = 0.14
		cm.height = 0.32
		bucket.mesh = cm
		bucket.material_override = _mat(b[1], 0.4)
		bucket.position = b[0]
		add_child(bucket)


func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _box(s: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	add_child(mi)


# ---------------------------------------------------------------- araba

func _build_car() -> void:
	var car := Node3D.new()
	car.name = "Car"
	add_child(car)
	var paint_shader: Shader = load("res://shaders/car_paint.gdshader")

	body = MeshInstance3D.new()
	body.name = "Body"
	body.mesh = CarBuilder.build_body_mesh()
	car.add_child(body)
	body_dirt = DirtSurface.new()
	body.add_child(body_dirt)
	body_dirt.setup(body, 384, _init_body_dirt, 0.1, func(_p, n): return n.y > -0.35)
	for s in body.mesh.get_surface_count():
		var m := ShaderMaterial.new()
		m.shader = paint_shader
		m.set_shader_parameter("is_glass", s == 1)
		m.set_shader_parameter("dirt_tex", body_dirt.texture)
		m.set_shader_parameter("noise_tex", noise_tex)
		body.set_surface_override_material(s, m)
		body_mats.append(m)
	_add_collider(body, body_dirt)
	dirts.append(body_dirt)

	var wheel_shader: Shader = load("res://shaders/wheel.gdshader")
	var wheel_mesh := CarBuilder.build_wheel_mesh()
	for x in [CarBuilder.FRONT_WHEEL_X, CarBuilder.REAR_WHEEL_X]:
		for z in [-CarBuilder.WHEEL_Z, CarBuilder.WHEEL_Z]:
			var w := MeshInstance3D.new()
			w.mesh = wheel_mesh
			w.position = Vector3(x, CarBuilder.WHEEL_Y, z)
			w.rotation_degrees = Vector3(90, 0, 0)
			car.add_child(w)
			var d := DirtSurface.new()
			w.add_child(d)
			var outer := signf(z)
			d.setup(w, 128, _init_wheel_dirt, 0.08, func(_p, n): return n.y * outer > -0.5)
			var m := ShaderMaterial.new()
			m.shader = wheel_shader
			m.set_shader_parameter("dirt_tex", d.texture)
			m.set_shader_parameter("noise_tex", noise_tex)
			w.material_override = m
			_add_collider(w, d)
			dirts.append(d)
	CarBuilder.add_details(car)


func _add_collider(mi: MeshInstance3D, d: DirtSurface) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mi.mesh.create_trimesh_shape()
	sb.add_child(cs)
	sb.set_meta("dirt", d)
	mi.add_child(sb)


func _init_body_dirt(p: Vector3, n: Vector3) -> Color:
	var nz := noise.get_noise_3dv(p * 1.8)
	var mud := clampf(0.68 + (0.8 - p.y) * 0.6 + nz * 0.35, 0.4, 1.0)
	if n.y > 0.6:
		mud *= 0.8
	var film := clampf(0.82 + nz * 0.2, 0.55, 1.0)
	return Color(mud, film, 0.0, 0.0)


func _init_wheel_dirt(p: Vector3, _n: Vector3) -> Color:
	var nz := noise.get_noise_3dv(p * 6.0)
	return Color(clampf(0.85 + nz * 0.3, 0.5, 1.0), 0.9, 0.0, 0.0)


# ---------------------------------------------------------------- iş akışı

func _reset_state() -> void:
	dwell_start = -1.0
	foam_dried = false
	last_foam = -1.0
	rinsed = false
	ys = {"pre": [], "foam": [], "rin": []}
	mud0 = 0.0
	for d in dirts:
		mud0 += d.count_above(DirtSurface.CH_MUD, 40)
	mud0 = maxf(mud0, 1.0)
	film0 = maxf(body_dirt.count_above(DirtSurface.CH_FILM, 40), 1.0)
	_measure()


func _new_job() -> void:
	Job.reset()
	for d in dirts:
		var init := _init_body_dirt if d == body_dirt else _init_wheel_dirt
		for i in range(0, d.size * d.size):
			if d.state[i] == 0:
				continue
			var c: Color = init.call(d.pos[i], d.nrm[i])
			var b := i * 4
			d.data[b] = int(c.r * 255.0)
			d.data[b + 1] = int(c.g * 255.0)
			d.data[b + 2] = 0
			d.data[b + 3] = 0
		d.dirty = true
		d.commit()
	_reset_state()
	select_tool("su")


func select_tool(id: String) -> void:
	tool = id
	tool_rig.set_tool(id)
	hud.select_tool(id)


func _loosen() -> float:
	if dwell_start < 0.0:
		return 0.0
	var l := clampf((time_s - dwell_start) / DWELL, 0.0, 1.0)
	return minf(l, 0.55) if foam_dried else l


func _track_y(key: String, y: float, rule: String, low_is_bad: bool) -> void:
	var arr: Array = ys[key]
	if arr.size() >= 40:
		return
	arr.append(y)
	if arr.size() == 40:
		var avg := 0.0
		for v in arr:
			avg += v
		avg /= 40.0
		if (avg < car_mid_y) == low_is_bad:
			Job.penal(rule)


func _apply_tool(d: DirtSurface, at: Vector3, dir: Vector3, eff: float, delta: float) -> void:
	var ops := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	if tool == "su":
		var rinsing := rinsed or foam_cov > 0.08
		if rinsing:
			if not rinsed:
				rinsed = true
				if not Job.is_done("kopuk"):
					Job.penal("R3")
					Job.complete("kopuk", true)
			_track_y("rin", at.y, "R4", true)
		elif not Job.is_done("onyikama"):
			_track_y("pre", at.y, "R4", true)
		var film_rate := 0.04
		if dwell_start >= 0.0 or Job.is_done("kopuk"):
			film_rate = 7.5 * (0.1 + 0.9 * _loosen())
			if Job.is_done("kopuk") and dwell_start < 0.0:
				film_rate = 7.5
		ops[0] = -6.5 * eff * delta
		ops[1] = -film_rate * eff * delta
		ops[2] = -7.0 * eff * delta
		ops[3] = 4.0 * delta
		d.paint(at, dir, WATER_RADIUS, ops)
	else:
		if not Job.is_done("onyikama"):
			if mud_p >= 0.85:
				Job.complete("onyikama")
			else:
				Job.penal("R2")
		_track_y("foam", at.y, "R5", false)
		last_foam = time_s
		ops[2] = 5.0 * eff * delta
		d.paint(at, dir, FOAM_RADIUS, ops)


func _measure() -> void:
	var mud_left := 0.0
	for d in dirts:
		mud_left += d.count_above(DirtSurface.CH_MUD, 40)
	mud_p = clampf((1.0 - mud_left / mud0) / 0.95, 0.0, 1.0)
	film_p = clampf((1.0 - body_dirt.count_above(DirtSurface.CH_FILM, 40) / film0) / 0.94, 0.0, 1.0)
	foam_cov = float(body_dirt.count_above(DirtSurface.CH_FOAM, 70)) / body_dirt.sample_count()

	if not Job.is_done("onyikama") and mud_p >= 1.0:
		Job.complete("onyikama")
		hud.show_toast("Ön yıkama tamam! Köpük tabancasına geç.", false)
	if dwell_start < 0.0 and foam_cov >= 0.88 and not rinsed:
		dwell_start = time_s
		hud.show_toast("Köpük tamam. Bekle: köpük trafik filmini çözüyor.", false)
	if dwell_start >= 0.0 and not Job.is_done("kopuk") and not rinsed and time_s - dwell_start >= DWELL:
		Job.complete("kopuk")
		hud.show_toast("Köpük hazır! Basınçlı suya geç ve yukarıdan aşağı durula.", false)
	# Köpük, en son sıkıldığı andan itibaren uzun süre durulanmazsa kurur.
	if dwell_start >= 0.0 and not rinsed and not foam_dried and time_s - maxf(dwell_start, last_foam) > DRY_LIMIT:
		foam_dried = true
		Job.penal("R3k")
	if rinsed and not Job.is_done("durulama") and foam_cov < 0.03 and film_p >= 1.0:
		Job.complete("durulama")


func _update_hud() -> void:
	if not Job.is_done("onyikama") and dwell_start < 0.0 and foam_cov < 0.05 and not rinsed:
		hud.set_progress("Ön yıkama", "Çamur temiz %%%d" % int(mud_p * 100), mud_p)
		hud.set_hint("Basılı tut ve sürükle: tavandan aşağı doğru sık. Kaba çamur gider, gri trafik filmi kalır. ◀ ▶ ile arabanın etrafında dolaş.")
	elif not rinsed and not Job.is_done("kopuk"):
		var v := foam_cov if dwell_start < 0.0 else clampf((time_s - dwell_start) / DWELL, 0.0, 1.0)
		hud.set_progress("Köpükleme", "Kaplama %%%d" % int(foam_cov * 100), v)
		hud.set_hint("Köpük tabancası: alttan başla, aracı her yerden köpükle kapla (tavan için 'Üstten')." if dwell_start < 0.0 else "Köpük çalışıyor. Bekle ama kurumasına izin verme.")
	elif not Job.is_done("durulama"):
		hud.set_progress("Durulama", "Köpük %%%d · Film %%%d" % [int(foam_cov * 100), int((1.0 - film_p) * 100)], film_p * (1.0 - foam_cov))
		hud.set_hint("Yukarıdan aşağı durula: köpük, çözdüğü kiri alıp götürsün. Her taraftan kontrol et.")
	else:
		hud.set_progress("Dış yıkama", "Tamam", 1.0)
		hud.set_hint("Dış yıkama bitti. Sıradaki sürümde: jantlar, kurulama ve iç temizlik.")
	if dwell_start >= 0.0 and not rinsed:
		var left := DWELL - (time_s - dwell_start)
		if left > 0.0:
			hud.show_badge("Köpük çalışıyor · %d sn" % ceili(left), Hud.NAVY)
		elif foam_dried:
			hud.show_badge("Köpük kurudu! Hemen durula", Hud.RED)
		else:
			hud.show_badge("Köpük hazır · durula", Color(0.12, 0.42, 0.28))
	else:
		hud.show_badge("", Hud.NAVY)


# ---------------------------------------------------------------- giriş ve döngü

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.index == 0:
		if event.pressed:
			if hud.is_over_ui(event.position):
				return
			touching = true
			touch_pos = event.position
		else:
			touching = false
	elif event is InputEventScreenDrag and event.index == 0 and touching:
		touch_pos = event.position


## Otomatik test için dokunma taklidi.
func sim_touch(p: Vector2, down: bool) -> void:
	touching = down
	touch_pos = p


func _physics_process(delta: float) -> void:
	var cam := camera_rig.camera
	if not touching:
		if tool_rig.spraying:
			tool_rig.stop()
			sfx.water(false)
		tool_rig.idle(cam)
		return
	var from := cam.project_ray_origin(touch_pos)
	var dir := cam.project_ray_normal(touch_pos)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 15.0)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var target: Vector3 = hit.position if hit else from + dir * 6.0
	tool_rig.aim_at(target)
	sfx.water(true, tool)
	var mud_here := 0.0
	if hit:
		var col: Object = hit.collider
		if col.has_meta("dirt"):
			var d: DirtSurface = col.get_meta("dirt")
			var nozzle := tool_rig.nozzle_global()
			var spray_dir: Vector3 = (hit.position - nozzle).normalized()
			var eff := clampf(1.45 - nozzle.distance_to(hit.position) / 4.0, 0.3, 1.0)
			_apply_tool(d, hit.position, spray_dir, eff, delta)
			mud_here = d.sample(hit.position, DirtSurface.CH_MUD)
	tool_rig.spray(target, hit.normal if hit else Vector3.UP, not hit.is_empty(), mud_here)


func _process(delta: float) -> void:
	time_s += delta
	for d in dirts:
		d.commit()
	var lo := _loosen()
	for m in body_mats:
		m.set_shader_parameter("foam_dirt", lo)
	_measure_t += delta
	if _measure_t >= MEASURE_EVERY:
		_measure_t = 0.0
		_measure()
		_update_hud()


## Test yardımcıları
func debug_state() -> String:
	return "mud=%.2f film=%.2f foam=%.2f dwell=%s rinsed=%s done=%s score=%d hits=%s" % [
		mud_p, film_p, foam_cov, str(dwell_start >= 0.0), str(rinsed), str(Job.done), Job.score, str(Job.hits.keys())]


func car_screen_rect() -> Rect2:
	var cam := camera_rig.camera
	var r := Rect2()
	var first := true
	for x in [-2.1, 2.1]:
		for y in [0.0, 1.42]:
			for z in [-0.9, 0.9]:
				var sp := cam.unproject_position(Vector3(x, y, z))
				if first:
					r = Rect2(sp, Vector2.ZERO)
					first = false
				else:
					r = r.expand(sp)
	return r
