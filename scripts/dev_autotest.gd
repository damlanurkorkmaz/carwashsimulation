extends Node
## Geliştirici testi. Çalıştırma:
##   godot --path . -- --autotest --shots=/tmp/shots
## Bir dış yıkamayı kurallara uygun sırayla baştan sona oynar (gerçek dokunma yolunu
## kullanarak), ekran görüntüsü alır ve her aşamada durumu yazdırır.

const DWELL_WAIT := 11.0
const VIEWS := [[1, 0], [1, 2], [1, 4], [1, 6], [2, 0], [2, 4], [0, 1], [0, 3], [0, 5], [0, 7]]

var main: Node
var out_dir := "user://autotest"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			out_dir = a.substr(8)
	DirAccess.make_dir_recursive_absolute(out_dir)
	Engine.time_scale = 2.0
	_run()


func _shot(name: String) -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(out_dir.path_join(name + ".png"))
	print("SHOT ", name, " | ", main.debug_state())


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _view(h: int, k: int) -> void:
	var rig: CameraRig = main.camera_rig
	rig.height_idx = h
	rig.target_yaw = deg_to_rad(68.0) + k * TAU / 8.0
	await _wait(0.9)


## Arabanın ekrandaki alanını yılan gibi satır satır tarar.
func _cover(bottom_up: bool, step := 30.0, release := true) -> void:
	var vp := get_viewport().get_visible_rect().size
	var r: Rect2 = main.car_screen_rect().grow(20)
	r = r.intersection(Rect2(Vector2(10, 70), vp - Vector2(20, 210)))
	var rows := int(r.size.y / step) + 1
	var cols := int(r.size.x / step) + 1
	for k in rows:
		var y := r.position.y + (k * step if not bottom_up else r.size.y - k * step)
		for i in cols + 1:
			var x := r.position.x + (i * step if k % 2 == 0 else r.size.x - i * step)
			main.sim_touch(Vector2(x, y), true)
			await get_tree().physics_frame
	if release:
		main.sim_touch(Vector2.ZERO, false)


func _all_views(bottom_up: bool) -> void:
	for v in VIEWS:
		await _view(v[0], v[1])
		await _cover(bottom_up)


func _run() -> void:
	await _wait(1.0)
	await _shot("01_start")
	await _cover(false, 30.0, false)
	await _shot("02_spray")
	main.sim_touch(Vector2.ZERO, false)
	await _all_views(false)
	await _all_views(false)
	await _view(1, 0)
	await _shot("03_prerinse")

	main.select_tool("kopuk")
	await _all_views(true)
	await _view(1, 0)
	await _cover(true, 30.0, false)
	await _shot("04_foam")
	main.sim_touch(Vector2.ZERO, false)
	await _wait(DWELL_WAIT)
	await _shot("05_dwell")

	main.select_tool("su")
	await _all_views(false)
	await _all_views(false)
	await _view(1, 0)
	await _wait(1.0)
	await _shot("06_rinse")
	await _wait(2.5)
	await _shot("07_end")
	get_tree().quit()
