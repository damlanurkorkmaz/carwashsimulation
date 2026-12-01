class_name CameraRig
extends Node3D
## Arabanın etrafında 8 noktada duran birinci şahıs kamera.
## ◀ ▶ ile arabanın çevresinde yürür, "Yükseklik" ile eğilir / normal / üstten bakar.

const HEIGHTS := [0.85, 1.55, 2.55]
const DISTANCES := [3.6, 4.2, 3.7]
const LOOK_Y := [0.55, 0.62, 0.55]

var camera: Camera3D
var yaw := deg_to_rad(68.0)
var target_yaw := deg_to_rad(68.0)
var height_idx := 1
var _h := 1.55
var _d := 4.2
var _ly := 0.62


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 58.0
	camera.near = 0.03
	add_child(camera)
	camera.make_current()
	_apply(1.0)


func step(dir: int) -> void:
	target_yaw += dir * TAU / 8.0


func cycle_height() -> void:
	height_idx = (height_idx + 1) % HEIGHTS.size()


func height_name() -> String:
	return ["Alçak", "Normal", "Üstten"][height_idx]


func _process(delta: float) -> void:
	_apply(1.0 - exp(-delta * 5.0))


func _apply(k: float) -> void:
	yaw = lerp_angle(yaw, target_yaw, k)
	_h = lerpf(_h, HEIGHTS[height_idx], k)
	_d = lerpf(_d, DISTANCES[height_idx], k)
	_ly = lerpf(_ly, LOOK_Y[height_idx], k)
	camera.global_position = Vector3(cos(yaw) * _d, _h, sin(yaw) * _d)
	camera.look_at(Vector3(0.0, _ly, 0.0), Vector3.UP)
