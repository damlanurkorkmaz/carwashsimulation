class_name CarBuilder
extends RefCounted
## Geçici, koddan üretilen araba modeli (hatchback).
## Gerçek bir 3D model geldiğinde bunun yerine o kullanılacak; kir sistemi için
## modelin tek şartı çakışmayan bir UV2'ye sahip olmasıdır.
##
## Ölçüler metre. Araba +X yönüne bakar, Y yukarı, Z genişlik.

const K := 0.0145          # profil çiziminden metreye ölçek
const HALF_W := 0.89       # yarım genişlik
const BEVEL := 0.07        # kenar yuvarlatma
const PILLAR := 0.09       # ön/arka cam yanındaki direk payı

const FRONT_WHEEL_X := (245.0 - 162.5) * K
const REAR_WHEEL_X := (80.0 - 162.5) * K
const WHEEL_R := 0.32
const WHEEL_Y := (117.0 - 95.0) * K
const WHEEL_Z := HALF_W - 0.14


static func p(x: float, y: float) -> Vector2:
	return Vector2((x - 162.5) * K, (117.0 - y) * K)


static func width_factor(y: float) -> float:
	# Kabin camların üstünde içe doğru daralır.
	return 1.0 - 0.17 * smoothstep(0.94, 1.41, y)


## Yan profil: kapalı çokgen (saat yönünün tersi) + her nokta için "cam" işareti.
static func profile() -> Dictionary:
	var pts: Array[Vector2] = []
	var glass: Array[bool] = []
	var add_line := func(b: Vector2, is_glass: bool) -> void:
		var a: Vector2 = pts[pts.size() - 1]
		var n := maxi(1, ceili(a.distance_to(b) / 0.13))
		if is_glass:
			glass[glass.size() - 1] = true
		for i in range(1, n + 1):
			pts.append(a.lerp(b, float(i) / n))
			glass.append(is_glass)
	var add_quad := func(c: Vector2, b: Vector2, steps: int) -> void:
		var a: Vector2 = pts[pts.size() - 1]
		for i in range(1, steps + 1):
			var t := float(i) / steps
			pts.append(a.lerp(c, t).lerp(c.lerp(b, t), t))
			glass.append(false)
	var t0 := asin(3.0 / 25.0)
	var add_arch := func(cx: float, steps: int) -> void:
		for i in range(1, steps + 1):
			var t := t0 + (PI - 2.0 * t0) * float(i) / steps
			pts.append(p(cx + 25.0 * cos(t), 95.0 - 25.0 * sin(t)))
			glass.append(false)
	var ax := 25.0 * cos(t0)

	pts.append(p(20, 92))
	glass.append(false)
	add_line.call(p(20, 70), false)
	add_quad.call(p(22, 60), p(40, 57), 5)
	add_line.call(p(90, 52), false)
	add_line.call(p(125, 26), true)
	add_quad.call(p(132, 20), p(145, 20), 5)
	add_line.call(p(215, 20), false)
	add_quad.call(p(228, 20), p(238, 30), 5)
	add_line.call(p(262, 52), true)
	add_line.call(p(292, 58), false)
	add_quad.call(p(305, 61), p(305, 74), 5)
	add_line.call(p(305, 92), false)
	add_line.call(p(245 + ax, 92), false)
	add_arch.call(245.0, 16)
	add_line.call(p(80 + ax, 92), false)
	add_arch.call(80.0, 16)
	add_line.call(p(20, 92), false)
	pts.pop_back()
	glass.pop_back()

	var area := 0.0
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		area += a.x * b.y - b.x * a.y
	if area < 0.0:
		pts.reverse()
		glass.reverse()
	return {"pts": pts, "glass": glass}


static func _poly_quad(pts: Array[Vector2], a: Vector2, c: Vector2, b: Vector2, steps: int) -> void:
	for i in range(1, steps + 1):
		var t := float(i) / steps
		pts.append(a.lerp(c, t).lerp(c.lerp(b, t), t))


## Yan camlar (profil çizimindeki koordinatlarla).
static func side_windows() -> Array:
	var rear: Array[Vector2] = [p(100, 52), p(130, 30)]
	_poly_quad(rear, p(130, 30), p(135, 26), p(142, 26), 4)
	rear.append(p(175, 26))
	rear.append(p(175, 52))
	var front: Array[Vector2] = [p(183, 26), p(212, 26)]
	_poly_quad(front, p(212, 26), p(222, 26), p(229, 33), 4)
	front.append(p(248, 52))
	front.append(p(183, 52))
	var out := []
	for poly in [rear, front]:
		var cen := Vector2.ZERO
		for q in poly:
			cen += q
		cen /= poly.size()
		var shrunk := PackedVector2Array()
		for q in poly:
			shrunk.append(q + (cen - q).normalized() * 0.035)
		out.append(shrunk)
	return out


static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, hint: Vector3) -> void:
	# Godot'da ön yüz, dışarıdan bakınca saat yönünde dizilen üçgendir.
	var n := (c - a).cross(b - a)
	if n.dot(hint) < 0.0:
		var t := b
		b = c
		c = t
		var tu := ub
		ub = uc
		uc = tu
	for pair in [[a, ua], [b, ub], [c, uc]]:
		st.set_uv(pair[1])
		st.set_uv2(pair[1])
		st.add_vertex(pair[0])


## Gövde mesh'i: yüzey 0 = boya, yüzey 1 = camlar.
static func build_body_mesh() -> ArrayMesh:
	var prof := profile()
	var pts: Array[Vector2] = prof["pts"]
	var glass: Array[bool] = prof["glass"]
	var n := pts.size()

	# Köşe normalleri (dışa doğru) ve iç-kaydırma katsayıları
	var vn: Array[Vector2] = []
	var miter: Array[float] = []
	for i in n:
		var a := pts[(i - 1 + n) % n]
		var b := pts[i]
		var c := pts[(i + 1) % n]
		var e1 := (b - a).normalized()
		var e2 := (c - b).normalized()
		var n1 := Vector2(e1.y, -e1.x)
		var n2 := Vector2(e2.y, -e2.x)
		var m := (n1 + n2).normalized()
		if m.length_squared() < 0.5:
			m = n2
		vn.append(m)
		miter.append(1.0 / maxf(0.5, m.dot(n2)))

	var inset := func(i: int, d: float) -> Vector2:
		return pts[i % n] - vn[i % n] * d * miter[i % n]

	# Çevre boyunca uzunluk (UV2'nin u ekseni)
	var cum: Array[float] = [0.0]
	for i in n:
		cum.append(cum[i] + pts[i].distance_to(pts[(i + 1) % n]))
	var total: float = cum[n]

	var minp := Vector2(1e9, 1e9)
	var maxp := Vector2(-1e9, -1e9)
	for q in pts:
		minp = minp.min(q)
		maxp = maxp.max(q)
	var cap_uv := func(q: Vector2, right: bool) -> Vector2:
		var t := (q - minp) / (maxp - minp)
		return Vector2((0.52 if right else 0.01) + t.x * 0.47, 0.01 + (1.0 - t.y) * 0.43)

	# Halka tanımları: [içe kaydırma, z]
	var rings := []
	var thetas := [0.0, PI / 6.0, PI / 3.0, PI / 2.0]
	for th in thetas:
		rings.append([BEVEL * (1.0 - sin(th)), -(HALF_W - BEVEL * (1.0 - cos(th)))])
	rings.append([0.0, -(HALF_W - BEVEL - PILLAR)])
	rings.append([0.0, HALF_W - BEVEL - PILLAR])
	for j in range(thetas.size() - 1, -1, -1):
		var th: float = thetas[j]
		rings.append([BEVEL * (1.0 - sin(th)), HALF_W - BEVEL * (1.0 - cos(th))])
	var across: Array[float] = [0.0]
	for r in range(1, rings.size()):
		var a := Vector2(rings[r - 1][0], rings[r - 1][1])
		var b := Vector2(rings[r][0], rings[r][1])
		across.append(across[r - 1] + a.distance_to(b))
	var across_total: float = across[across.size() - 1]

	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gl := SurfaceTool.new()
	gl.begin(Mesh.PRIMITIVE_TRIANGLES)

	var vtx := func(r: int, i: int) -> Vector3:
		var q: Vector2 = inset.call(i, rings[r][0])
		return Vector3(q.x, q.y, rings[r][1] * width_factor(q.y))
	var vuv := func(r: int, i: int) -> Vector2:
		return Vector2(cum[i] / total, 0.47 + 0.52 * across[r] / across_total)

	# Çevre bandı (kaput, tavan, tamponlar, alt, çamurluk içleri)
	var pillar_ring := thetas.size()  # sol direk halkası indeksi
	for r in rings.size() - 1:
		for i in n:
			var i2 := i + 1
			var a: Vector3 = vtx.call(r, i)
			var b: Vector3 = vtx.call(r, i2)
			var c: Vector3 = vtx.call(r + 1, i2)
			var d: Vector3 = vtx.call(r + 1, i)
			var ua: Vector2 = vuv.call(r, i)
			var ub: Vector2 = vuv.call(r, i2)
			var uc: Vector2 = vuv.call(r + 1, i2)
			var ud: Vector2 = vuv.call(r + 1, i)
			var h2 := (vn[i] + vn[i2 % n]).normalized()
			var hint := Vector3(h2.x, h2.y, 0.0)
			if r == 0:
				hint.z = -1.0
			elif r == rings.size() - 2:
				hint.z = 1.0
			var is_glass := r == pillar_ring and glass[i] and glass[i2 % n]
			var st: SurfaceTool = gl if is_glass else body
			_add_tri(st, a, b, c, ua, ub, uc, hint)
			_add_tri(st, a, c, d, ua, uc, ud, hint)

	# Yan paneller (sol ve sağ)
	for side in [-1.0, 1.0]:
		var poly := PackedVector2Array()
		for i in n:
			poly.append(inset.call(i, BEVEL))
		var tris := Geometry2D.triangulate_polygon(poly)
		if tris.is_empty():
			push_error("CarBuilder: yan panel üçgenlenemedi.")
		for t in range(0, tris.size(), 3):
			var qa := poly[tris[t]]
			var qb := poly[tris[t + 1]]
			var qc := poly[tris[t + 2]]
			_add_tri(body,
				Vector3(qa.x, qa.y, side * HALF_W * width_factor(qa.y)),
				Vector3(qb.x, qb.y, side * HALF_W * width_factor(qb.y)),
				Vector3(qc.x, qc.y, side * HALF_W * width_factor(qc.y)),
				cap_uv.call(qa, side > 0), cap_uv.call(qb, side > 0), cap_uv.call(qc, side > 0),
				Vector3(0, 0, side))
		# Yan camlar: panelin hemen önünde, aynı UV2 bölgesini paylaşır
		for wpoly in side_windows():
			var wt := Geometry2D.triangulate_polygon(wpoly)
			for t in range(0, wt.size(), 3):
				var qa: Vector2 = wpoly[wt[t]]
				var qb: Vector2 = wpoly[wt[t + 1]]
				var qc: Vector2 = wpoly[wt[t + 2]]
				var off := 0.006
				_add_tri(gl,
					Vector3(qa.x, qa.y, side * (HALF_W * width_factor(qa.y) + off)),
					Vector3(qb.x, qb.y, side * (HALF_W * width_factor(qb.y) + off)),
					Vector3(qc.x, qc.y, side * (HALF_W * width_factor(qc.y) + off)),
					cap_uv.call(qa, side > 0), cap_uv.call(qb, side > 0), cap_uv.call(qc, side > 0),
					Vector3(0, 0, side))

	var mesh := ArrayMesh.new()
	for st in [body, gl]:
		st.index()
		st.generate_normals()
		st.commit(mesh)
	return mesh


static func build_wheel_mesh() -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = WHEEL_R
	m.bottom_radius = WHEEL_R
	m.height = 0.23
	m.radial_segments = 32
	m.rings = 1
	m.add_uv2 = true
	return m


## Küçük süs parçaları (far, stop, ayna, ızgara). Kir takibi yok.
static func add_details(car: Node3D) -> void:
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(0.95, 0.95, 0.9)
	lamp.emission_enabled = true
	lamp.emission = Color(0.6, 0.6, 0.55)
	lamp.roughness = 0.1
	var tail := StandardMaterial3D.new()
	tail.albedo_color = Color(0.7, 0.05, 0.05)
	tail.emission_enabled = true
	tail.emission = Color(0.4, 0.0, 0.0)
	tail.roughness = 0.15
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.04, 0.04, 0.05)
	dark.roughness = 0.6
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.62, 0.06, 0.04)
	paint.roughness = 0.2
	paint.metallic = 0.3
	var front_x := (305.0 - 162.5) * K
	var rear_x := (20.0 - 162.5) * K
	for z in [-0.58, 0.58]:
		_box(car, Vector3(0.06, 0.09, 0.34), Vector3(front_x - 0.02, (117.0 - 68.0) * K, z), lamp)
		_box(car, Vector3(0.06, 0.16, 0.22), Vector3(rear_x + 0.01, (117.0 - 68.0) * K, z * 1.12), tail)
	_box(car, Vector3(0.05, 0.12, 0.9), Vector3(front_x - 0.01, (117.0 - 80.0) * K, 0.0), dark)
	for z in [-1.0, 1.0]:
		_box(car, Vector3(0.16, 0.09, 0.12), Vector3((253.0 - 162.5) * K, (117.0 - 50.0) * K, z * (HALF_W * width_factor(1.0) + 0.06)), paint)


static func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi
