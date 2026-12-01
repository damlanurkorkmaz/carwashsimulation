class_name DirtSurface
extends Node
## Bir MeshInstance3D üzerindeki kir katmanları.
##
## Kir, modelin UV2 koordinatlarına yerleşen tek bir RGBA dokusunda tutulur:
##   R = çamur (kaba kir)   G = trafik filmi   B = köpük   A = ıslaklık
## Fırça 3D uzayda çalışır: her doku pikselinin modeldeki konumu açılışta bir kez
## hesaplanır, fırça o konumlara olan uzaklığa göre etki eder. Böylece UV adaları
## arasında taşma olmaz ve gerçek bir araba modeli geldiğinde aynı sistem çalışır
## (modelin çakışmayan bir UV2'si olması yeterli; Godot içe aktarırken üretebilir).

const CH_MUD := 0
const CH_FILM := 1
const CH_FOAM := 2
const CH_WET := 3
const PAD := 1.6

var mesh_instance: MeshInstance3D
var size := 256
var cell := 0.1
var pos := PackedVector3Array()
var nrm := PackedVector3Array()
var state := PackedByteArray()      # 0 boş, 1 kenar dolgusu, 2 üçgen içi
var data := PackedByteArray()       # RGBA kir verisi
var inside := PackedInt32Array()    # ölçüm için üçgen içi pikseller
var grid := {}                      # Vector3i -> PackedInt32Array
var image: Image
var texture: ImageTexture
var dirty := false


## init: func(local_pos: Vector3, normal: Vector3) -> Color döndürür (r,g,b,a = başlangıç kiri).
## reachable: func(local_pos, normal) -> bool; ulaşılamayan yerler (alt şasi, tekerleğin iç yüzü)
## ilerleme ölçümüne katılmaz.
func setup(mi: MeshInstance3D, tex_size: int, init: Callable, grid_cell := 0.1, reachable := Callable()) -> void:
	mesh_instance = mi
	size = tex_size
	cell = grid_cell
	var n := size * size
	pos.resize(n)
	nrm.resize(n)
	state.resize(n)
	state.fill(0)
	data.resize(n * 4)
	data.fill(0)
	var best := PackedFloat32Array()
	best.resize(n)
	best.fill(1e9)

	var mesh: Mesh = mi.mesh
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var uv = arr[Mesh.ARRAY_TEX_UV2]
		if not (uv is PackedVector2Array) or uv.size() != v.size():
			push_warning("DirtSurface: '%s' yüzey %d için UV2 yok, atlandı." % [mi.name, s])
			continue
		var idx = arr[Mesh.ARRAY_INDEX]
		var tri := PackedInt32Array()
		if idx is PackedInt32Array and idx.size() > 0:
			tri = idx
		else:
			tri.resize(v.size())
			for i in v.size():
				tri[i] = i
		for t in range(0, tri.size() - 2, 3):
			var i0 := tri[t]
			var i1 := tri[t + 1]
			var i2 := tri[t + 2]
			_raster(v[i0], v[i1], v[i2], uv[i0] * size, uv[i1] * size, uv[i2] * size, best)

	var g := {}
	var ins: Array[int] = []
	for i in n:
		if state[i] == 0:
			continue
		var c: Color = init.call(pos[i], nrm[i])
		var b := i * 4
		data[b] = int(clampf(c.r, 0.0, 1.0) * 255.0)
		data[b + 1] = int(clampf(c.g, 0.0, 1.0) * 255.0)
		data[b + 2] = int(clampf(c.b, 0.0, 1.0) * 255.0)
		data[b + 3] = int(clampf(c.a, 0.0, 1.0) * 255.0)
		var k := Vector3i((pos[i] / cell).floor())
		if not g.has(k):
			g[k] = []
		g[k].append(i)
		if state[i] == 2 and (not reachable.is_valid() or reachable.call(pos[i], nrm[i])):
			ins.append(i)
	grid = {}
	for k in g:
		grid[k] = PackedInt32Array(g[k])
	inside = PackedInt32Array(ins)

	image = Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, data)
	texture = ImageTexture.create_from_image(image)


func _raster(p0: Vector3, p1: Vector3, p2: Vector3, a: Vector2, b: Vector2, c: Vector2, best: PackedFloat32Array) -> void:
	var fn := (p2 - p0).cross(p1 - p0)  # Godot sarımında dışa bakan normal
	if fn.length_squared() < 1e-14:
		return
	fn = fn.normalized()
	var den := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
	if absf(den) < 1e-9:
		return
	var minx := clampi(int(floor(minf(a.x, minf(b.x, c.x)) - PAD)), 0, size - 1)
	var maxx := clampi(int(ceil(maxf(a.x, maxf(b.x, c.x)) + PAD)), 0, size - 1)
	var miny := clampi(int(floor(minf(a.y, minf(b.y, c.y)) - PAD)), 0, size - 1)
	var maxy := clampi(int(ceil(maxf(a.y, maxf(b.y, c.y)) + PAD)), 0, size - 1)
	var pad2 := PAD * PAD
	for y in range(miny, maxy + 1):
		var py := y + 0.5
		for x in range(minx, maxx + 1):
			var i := y * size + x
			if state[i] == 2:
				continue
			var px := x + 0.5
			var l0 := ((b.y - c.y) * (px - c.x) + (c.x - b.x) * (py - c.y)) / den
			var l1 := ((c.y - a.y) * (px - c.x) + (a.x - c.x) * (py - c.y)) / den
			var l2 := 1.0 - l0 - l1
			if l0 >= 0.0 and l1 >= 0.0 and l2 >= 0.0:
				state[i] = 2
				pos[i] = p0 * l0 + p1 * l1 + p2 * l2
				nrm[i] = fn
			else:
				var q0 := maxf(l0, 0.0)
				var q1 := maxf(l1, 0.0)
				var q2 := maxf(l2, 0.0)
				var qs := q0 + q1 + q2
				q0 /= qs
				q1 /= qs
				q2 /= qs
				var uvq := a * q0 + b * q1 + c * q2
				var d := uvq.distance_squared_to(Vector2(px, py))
				if d < pad2 and d < best[i]:
					best[i] = d
					state[i] = 1
					pos[i] = p0 * q0 + p1 * q1 + p2 * q2
					nrm[i] = fn


## Dünya konumunda fırça uygular. ops: kanal başına değişim (0..1 ölçeğinde,
## eksi = temizle, artı = ekle). dir: püskürtme yönü (arka yüzleri etkilememek için).
func paint(world_pos: Vector3, dir: Vector3, radius: float, ops: PackedFloat32Array) -> void:
	var inv := mesh_instance.global_transform.affine_inverse()
	var lp: Vector3 = inv * world_pos
	var ld: Vector3 = (inv.basis * dir).normalized()
	var r2 := radius * radius
	var lo := Vector3i(((lp - Vector3.ONE * radius) / cell).floor())
	var hi := Vector3i(((lp + Vector3.ONE * radius) / cell).floor())
	var d0 := ops[0] * 255.0
	var d1 := ops[1] * 255.0
	var d2 := ops[2] * 255.0
	var d3 := ops[3] * 255.0
	for cx in range(lo.x, hi.x + 1):
		for cy in range(lo.y, hi.y + 1):
			for cz in range(lo.z, hi.z + 1):
				var arr = grid.get(Vector3i(cx, cy, cz))
				if arr == null:
					continue
				for i in arr:
					var dd := pos[i].distance_squared_to(lp)
					if dd > r2:
						continue
					if nrm[i].dot(ld) > 0.2:
						continue
					var f := 1.0 - sqrt(dd) / radius
					f = f * f * (3.0 - 2.0 * f)
					var b: int = i * 4
					if d0 != 0:
						data[b] = clampi(data[b] + roundi(d0 * f), 0, 255)
					if d1 != 0:
						data[b + 1] = clampi(data[b + 1] + roundi(d1 * f), 0, 255)
					if d2 != 0:
						data[b + 2] = clampi(data[b + 2] + roundi(d2 * f), 0, 255)
					if d3 != 0:
						data[b + 3] = clampi(data[b + 3] + roundi(d3 * f), 0, 255)
	dirty = true


## Dünya konumundaki kir değerini (0..1) okur: en yakın pikselin değeri.
func sample(world_pos: Vector3, ch: int) -> float:
	var lp: Vector3 = mesh_instance.global_transform.affine_inverse() * world_pos
	var arr = grid.get(Vector3i((lp / cell).floor()))
	if arr == null:
		return 0.0
	var best := 1e9
	var val := 0
	for i in arr:
		var dd := pos[i].distance_squared_to(lp)
		if dd < best:
			best = dd
			val = data[i * 4 + ch]
	return val / 255.0


## Kanaldaki değeri thr'den büyük olan üçgen içi piksel sayısı (stride ile örnekler).
func count_above(ch: int, thr: int, stride := 2) -> int:
	var n := 0
	for k in range(0, inside.size(), stride):
		if data[inside[k] * 4 + ch] > thr:
			n += 1
	return n


func sample_count(stride := 2) -> int:
	return (inside.size() + stride - 1) / stride


## Bir kanalı her yerde belli bir miktar değiştirir (ör. köpüğün kendi kendine incelmesi).
func shift_channel(ch: int, delta: int) -> void:
	for i in range(ch, data.size(), 4):
		data[i] = clampi(data[i] + delta, 0, 255)
	dirty = true


func commit() -> void:
	if not dirty:
		return
	dirty = false
	image.set_data(size, size, false, Image.FORMAT_RGBA8, data)
	texture.update(image)
