extends Node3D
## Grandval, la grande ville : rues, trottoirs, feux, arbres, place et parc. Les immeubles sont dans city_block.gd,
## le plan (rues, îlots, feux) dans city_plan.gd. Tout est posé à l'altitude Plan.Y : ici, y = 0 est la chaussée.

const Plan := preload("res://scripts/world/city_plan.gd")
const Block := preload("res://scripts/world/city_block.gd")

const Life := preload("res://scripts/world/city_life.gd")
const Tower := preload("res://scripts/world/city_tower.gd")
const Showroom := preload("res://scripts/world/city_showroom.gd")

const LAMP_STEP := 27.0
const HALL_END := 669.5                    # à l'ouest, le hall de la concession (city_showroom.gd)
## Portes de la ville, côté extérieur du boulevard : le trottoir s'y ouvre.
const GATES := {"n": 430.0, "e": 202.0, "s": 525.0}

var world: World
var facade: ShaderMaterial
var stone: Material
var railing: ShaderMaterial
var crown: StandardMaterial3D              # couronnes lumineuses des tours
var beacon: StandardMaterial3D             # balises rouges
var signs: ShaderMaterial
var spots: Array = []                      # places de stationnement le long des trottoirs : [position, cap]
var tower: Tower                           # belvédère de la tour Horizon
var showroom: Showroom                     # hall de la concession, sur le parking Gambetta
var life: Life                             # passants et voitures garées
var clock := 0.0                           # horloge des feux
var shared := Callable()                   # entre amis : l'horloge commune, sinon -1

var _mb := MeshBuilder.new()
var _solid: StaticBody3D
var _paint: StandardMaterial3D
var _lamps_mat: ShaderMaterial
var _names := {}                           # îlot -> SurfaceTool des enseignes
var _rng := RandomNumberGenerator.new()


func build(w: World) -> void:
	world = w
	position.y = Plan.Y
	_rng.seed = 5150
	_solid = StaticBody3D.new()
	_solid.collision_layer = 1
	add_child(_solid)
	_materials()
	_ground()
	_streets()
	for r in 4:
		for c in 4:
			_pavement(c, r)
			var b := Block.new()
			b.name = "Ilot%d%d" % [c, r]
			add_child(b)
			b.setup(self, c, r)
			_finish_names(b)
	_outside()
	_crossings()
	_lamp_posts()
	_avenue_trees()
	_square(Plan.plot(1, 2))
	_park(Plan.plot(2, 3))
	_car_park(Plan.plot(3, 3))
	_mb.commit(self)
	_probes()
	life = Life.new()
	life.position.y = -Plan.Y                  # elle compte en altitude réelle
	add_child(life)
	life.setup(world)
	tower = Tower.new()
	tower.position.y = -Plan.Y
	add_child(tower)
	showroom = Showroom.new()
	showroom.position.y = -Plan.Y
	add_child(showroom)


func _materials() -> void:
	facade = ShaderMaterial.new()
	facade.shader = load("res://scripts/world/city_facade.gdshader")
	for pair: Array in [["diff", "facades/matieres_diff.jpg"], ["nor", "facades/matieres_nor.jpg"], ["homes", "facades/pieces.jpg"], ["works", "facades/ville.jpg"]]:
		facade.set_shader_parameter(pair[0], load("res://assets/" + pair[1]))
	facade.set_shader_parameter("noise", world.scenery.noise())
	stone = world.houses.wall_material()
	railing = ShaderMaterial.new()
	railing.shader = load("res://scripts/world/city_rail.gdshader")
	signs = ShaderMaterial.new()
	signs.shader = load("res://scripts/world/city_sign.gdshader")
	signs.set_shader_parameter("names", load("res://assets/facades/enseignes_ville.png"))
	crown = _glowing(Color(0.75, 0.88, 1.0))
	beacon = _glowing(Color(1.0, 0.05, 0.03))
	_paint = StandardMaterial3D.new()
	_paint.albedo_color = Color(0.70, 0.70, 0.67)
	_paint.roughness = 0.7
	_lamps_mat = ShaderMaterial.new()
	_lamps_mat.shader = load("res://scripts/world/city_lights.gdshader")
	for pair: Array in [["cycle", Plan.CYCLE], ["green", Plan.GREEN], ["amber", Plan.AMBER]]:
		_lamps_mat.set_shader_parameter(pair[0], pair[1])


func _glowing(tone: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tone * 0.25
	m.roughness = 0.4
	m.emission_enabled = true
	m.emission = tone
	m.emission_energy_multiplier = 0.0
	return m


## Fenêtres, enseignes, couronnes et balises, selon la nuit (0 à 1) et l'heure.
func set_night(on: float, dark: float, hour: float) -> void:
	var from_noon := hour if hour > 12.0 else hour + 24.0
	var late := smoothstep(22.5, 25.0, from_noon) * (1.0 - smoothstep(29.3, 30.8, from_noon))
	for m: ShaderMaterial in [facade, signs]:
		m.set_shader_parameter("evening", maxf(dark, on * 0.5))
		m.set_shader_parameter("late", late)
	crown.emission_energy_multiplier = 3.2 * on
	beacon.emission_energy_multiplier = 1.0 + 5.0 * on


func _process(delta: float) -> void:
	var common: float = shared.call() if shared.is_valid() else -1.0
	clock = clock + delta if common < 0.0 else common
	_lamps_mat.set_shader_parameter("clock", fposmod(clock, Plan.CYCLE * 100.0))


## Boîte de collision ; center dans le repère de la ville.
func solid(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = center
	cs.rotation.y = yaw
	_solid.add_child(cs)


# --- Sol, chaussées, trottoirs ------------------------------------------------------------------------------

func _outer() -> Rect2:
	var a := Vector2(Plan.XS[0] - Plan.RING, Plan.ZS[0] - Plan.RING)
	return Rect2(a, Vector2(Plan.XS[4] + Plan.RING, Plan.ZS[4] + Plan.RING) - a)


## Collisions : une dalle pour les rues, un plateau par îlot avec un bord en pente douce que les roues montent.
func _ground() -> void:
	var road := StaticBody3D.new()
	road.add_to_group("Road")
	add_child(road)
	var o := _outer().grow(3.0)
	var box := BoxShape3D.new()
	box.size = Vector3(o.size.x, 1.0, o.size.y)
	var cs := CollisionShape3D.new()
	cs.shape = box
	cs.position = Vector3(o.get_center().x, -0.5, o.get_center().y)
	road.add_child(cs)
	var tris := PackedVector3Array()
	for r in 4:
		for c in 4:
			_plateau(tris, Plan.block(c, r))
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(tris)
	var tops := CollisionShape3D.new()
	tops.shape = shape
	road.add_child(tops)


func _plateau(tris: PackedVector3Array, b: Rect2) -> void:
	var i := b.grow(-0.10)
	var top := func(p: Vector2) -> Vector3: return Vector3(p.x, Plan.TOP, p.y)
	var low := func(p: Vector2) -> Vector3: return Vector3(p.x, 0.0, p.y)
	var a: Array = [i.position, Vector2(i.position.x, i.end.y), i.end, Vector2(i.end.x, i.position.y)]
	var g: Array = [b.position, Vector2(b.position.x, b.end.y), b.end, Vector2(b.end.x, b.position.y)]
	tris.append_array(PackedVector3Array([top.call(a[0]), top.call(a[2]), top.call(a[1]), top.call(a[0]), top.call(a[3]), top.call(a[2])]))
	for k in 4:
		var q := (k + 1) % 4
		tris.append_array(PackedVector3Array([low.call(g[k]), top.call(a[k]), top.call(a[q]), low.call(g[k]), top.call(a[q]), low.call(g[q])]))


## Toutes les chaussées en un maillage : un ruban entre deux carrefours, une simple dalle dans les carrefours.
func _streets() -> void:
	var a := RoadMesh._arrays()
	for i in 5:
		var h := Plan.half(i)
		for j in 4:
			_strip(a, Vector2(Plan.XS[i], Plan.ZS[j] + Plan.half(j)), Vector2(Plan.XS[i], Plan.ZS[j + 1] - Plan.half(j + 1)), h)
			_strip(a, Vector2(Plan.XS[j] + Plan.half(j), Plan.ZS[i]), Vector2(Plan.XS[j + 1] - Plan.half(j + 1), Plan.ZS[i]), h)
		for j in 5:
			_slab(a, Rect2(Plan.XS[i] - h, Plan.ZS[j] - Plan.half(j), 2.0 * h, 2.0 * Plan.half(j)), 0.0)
		world.minimap_roads.append([PackedVector2Array([Vector2(Plan.XS[i], Plan.ZS[0]), Vector2(Plan.XS[i], Plan.ZS[4])]), h * 2.0])
		world.minimap_roads.append([PackedVector2Array([Vector2(Plan.XS[0], Plan.ZS[i]), Vector2(Plan.XS[4], Plan.ZS[i])]), h * 2.0])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = world.region.road_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 6.0
	add_child(mi)


func _strip(a: Array, from: Vector2, to: Vector2, h: float) -> void:
	var along := (to - from).normalized()
	var side := Vector2(-along.y, along.x)
	var length := from.distance_to(to)
	var n := int(ceil(length / 6.0))
	var k: int = a[Mesh.ARRAY_VERTEX].size()
	for i in n + 1:
		var d := length * i / n
		for s: float in [-h, h]:
			var p := from + along * d + side * s
			a[Mesh.ARRAY_VERTEX].append(Vector3(p.x, 0.0, p.y))
			a[Mesh.ARRAY_NORMAL].append(Vector3.UP)
			a[Mesh.ARRAY_TEX_UV].append(Vector2(s, d + from.x + from.y))
			a[Mesh.ARRAY_COLOR].append(Color(0.0, h * 0.1, 1.0 if i > 1 and i < n - 1 else 0.0, 0.25))
		if i < n:
			var q := k + i * 2
			a[Mesh.ARRAY_INDEX].append_array(PackedInt32Array([q, q + 2, q + 3, q, q + 3, q + 1]))


func _slab(a: Array, r: Rect2, y: float) -> void:
	var k: int = a[Mesh.ARRAY_VERTEX].size()
	for p: Vector2 in [r.position, Vector2(r.position.x, r.end.y), r.end, Vector2(r.end.x, r.position.y)]:
		a[Mesh.ARRAY_VERTEX].append(Vector3(p.x, y, p.y))
		a[Mesh.ARRAY_NORMAL].append(Vector3.UP)
		a[Mesh.ARRAY_TEX_UV].append(p)
		a[Mesh.ARRAY_COLOR].append(Color(0, 0, 0, 1))
	a[Mesh.ARRAY_INDEX].append_array(PackedInt32Array([k, k + 2, k + 1, k, k + 3, k + 2]))


func _pavement(c: int, r: int) -> void:
	var b := Plan.block(c, r)
	var p := Plan.plot(c, r)
	var s := Streets.new()
	add_child(s)
	s.sidewalk(b.position.x, b.end.x, b.position.y, p.position.y, "n", 0.0)
	s.sidewalk(b.position.x, b.end.x, p.end.y, b.end.y, "s", 0.0)
	s.sidewalk(b.position.x, p.position.x, p.position.y, p.end.y, "o", 0.0)
	s.sidewalk(p.end.x, b.end.x, p.position.y, p.end.y, "e", 0.0)
	if Plan.use(c, r) in ["bureaux", "habitat", "hotel"]:
		s.ground(Shell.CONCRETE, p.position.x, p.end.x, p.position.y, p.end.y, Plan.TOP - 0.01, Color(0.80, 0.79, 0.76), 0.7)
	elif Plan.use(c, r) == "place":
		s.ground(Shell.SETTS, p.position.x, p.end.x, p.position.y, p.end.y, Plan.TOP, Color(1.0, 0.97, 0.92), 0.6)
		s.ground(Shell.FAN, p.position.x + 9.0, p.end.x - 9.0, p.position.y + 8.0, p.end.y - 8.0, Plan.TOP + 0.006, Color(1.0, 0.98, 0.95), 0.5)
	s.finish(stone)


## Le bord extérieur du boulevard : trottoir, puis une rangée d'arbres et une haie qui cachent la fin de la ville.
func _outside() -> void:
	var o := _outer()
	var s := Streets.new()
	add_child(s)
	var gap := 5.0
	var n: float = GATES["n"]
	var e: float = GATES["e"]
	var south: float = GATES["s"]
	for part: Vector2 in [Vector2(o.position.x - 3.0, n - gap), Vector2(n + gap, o.end.x + 3.0)]:
		s.sidewalk(part.x, part.y, o.position.y - 3.0, o.position.y, "s", 0.0)
	for part: Vector2 in [Vector2(o.position.x - 3.0, south - gap), Vector2(south + gap, o.end.x + 3.0)]:
		s.sidewalk(part.x, part.y, o.end.y, o.end.y + 3.0, "n", 0.0)
	s.sidewalk(o.position.x - 3.0, o.position.x, o.position.y, o.end.y, "e", 0.0)
	for part: Vector2 in [Vector2(o.position.y, e - gap), Vector2(e + gap, o.end.y)]:
		s.sidewalk(o.end.x, o.end.x + 3.0, part.x, part.y, "o", 0.0)
	s.finish(stone)
	var ring := o.grow(4.6)
	var x := ring.position.x
	while x < ring.end.x:
		for z: float in [ring.position.y, ring.end.y]:
			var gate: float = n if z < 200.0 else south
			if absf(x - gate) > 11.0:
				_tree(x + _rng.randf_range(-0.6, 0.6), z, _rng.randf_range(1.0, 1.35))
		x += 12.5
	var z_ := ring.position.y + 12.0
	while z_ < ring.end.y - 4.0:
		for side: float in [ring.position.x, ring.end.x]:
			if side < 400.0 or absf(z_ - e) > 11.0:
				_tree(side, z_ + _rng.randf_range(-0.6, 0.6), _rng.randf_range(1.0, 1.35))
		z_ += 12.5


func _tree(x: float, z: float, size: float, y := 0.0) -> void:
	world.scenery.tree("tree_a" if _rng.randf() < 0.6 else "tree_b", Vector3(x, Plan.Y + y, z), size)


# --- Carrefours --------------------------------------------------------------------------------------------------

func _crossings() -> void:
	var lamps := SurfaceTool.new()
	lamps.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		for j in 5:
			var center := Vector3(Plan.XS[i], 0, Plan.ZS[j])
			for way: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
				# way : sens de ceux qui arrivent ; ils viennent de l'autre côté du carrefour
				if not _arrives(i, j, way):
					continue
				var north := absf(way.z) > 0.5
				var reach := Plan.half(j) if north else Plan.half(i)
				var wide := Plan.half(i) if north else Plan.half(j)
				var right := way.cross(Vector3.UP)
				_zebra(center - way * (reach + 2.4), way, right, wide)
				if not Plan.has_lights(i, j):
					continue
				var line := center - way * (reach + 5.0)
				_quad_on_road(line + right * 0.1, right * (wide - 2.5), -way * 0.4)
				_signal(lamps, center - way * (reach + 5.2) + right * (wide + 0.45), way, right, i, j, north)
	var mi := MeshInstance3D.new()
	mi.mesh = lamps.commit()
	mi.material_override = _lamps_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Y a-t-il une rue qui débouche dans ce carrefour en roulant dans ce sens ?
func _arrives(i: int, j: int, way: Vector3) -> bool:
	if way.z > 0.5:
		return j > 0 or i == 1
	if way.z < -0.5:
		return j < 4 or i == 2
	if way.x > 0.5:
		return i > 0
	return i < 4 or j == 2


func _quad_on_road(o: Vector3, a: Vector3, b: Vector3) -> void:
	var up := Vector3(0, 0.006, 0)
	if a.cross(b).y < 0.0:
		o += a
		a = -a
	_mb.quad(_paint, o + up, o + a + up, o + a + b + up, o + b + up)


func _zebra(m: Vector3, way: Vector3, right: Vector3, wide: float) -> void:
	var n := int((wide * 2.0 - 0.6) / 1.0)
	for k in n:
		_quad_on_road(m + right * (-wide + 0.55 + k * (wide * 2.0 - 0.6) / n) - way * 1.3, right * 0.5, way * 2.6)


## Poteau, caisson et ses trois lampes, tourné vers ceux qui arrivent ; un petit rappel à hauteur d'yeux.
func _signal(lamps: SurfaceTool, at: Vector3, way: Vector3, right: Vector3, i: int, j: int, north: bool) -> void:
	at.y = Plan.TOP
	var steel: Material = world.material("zinc")
	var black: Material = world.material("black")
	_mb.cylinder(steel, at, 0.055, 3.3, 8)
	solid(at + Vector3(0, 1.6, 0), Vector3(0.16, 3.2, 0.16))
	var yaw := atan2(-way.x, -way.z)
	var shift := Plan.shift(i, j) / Plan.CYCLE
	for big: Array in [[2.55, 0.30, 0.105], [1.35, 0.13, 0.045]]:
		var y: float = big[0]
		var step: float = big[1]
		var face := at - way * (0.11 if step > 0.2 else 0.09)
		_mb.box(black, face + Vector3(0, y + step, 0), Vector3(step * 1.05, step * 3.25, 0.16 if step > 0.2 else 0.08), yaw)
		for k in 3:
			var m := face - way * (0.09 if step > 0.2 else 0.045) + Vector3(0, y + step * k, 0)
			_lamp_disc(lamps, m, right, big[2], Color(k * 0.5, shift, 1.0 if north else 0.0))
			if step > 0.2:
				_mb.box(black, m - way * 0.07 + Vector3(0, 0.115, 0), Vector3(0.23, 0.015, 0.16), yaw)


func _lamp_disc(st: SurfaceTool, m: Vector3, right: Vector3, radius: float, tone: Color) -> void:
	var n := right.cross(Vector3.UP) * -1.0
	for k in 10:
		var a := TAU * k / 10.0
		var b := TAU * (k + 1) / 10.0
		for p: Vector2 in [Vector2.ZERO, Vector2(cos(a), sin(a)), Vector2(cos(b), sin(b))]:
			st.set_color(tone)
			st.set_normal(n)
			st.set_uv(p * 0.5 + Vector2(0.5, 0.5))
			st.add_vertex(m + (right * p.x + Vector3.UP * p.y) * radius)


# --- Le long des rues ------------------------------------------------------------------------------------------------

## Appelle place(point au bord du trottoir, vers l'îlot, sens de la rue) tous les « step » mètres, entre les carrefours.
func _along(step: float, clear: float, place: Callable) -> void:
	for r in 4:
		for c in 4:
			var b := Plan.block(c, r)
			for side: Array in [[Vector2(b.position.x, b.end.y), Vector2.RIGHT, Vector2.UP, b.size.x], [b.end, Vector2.UP, Vector2.LEFT, b.size.y],
					[Vector2(b.end.x, b.position.y), Vector2.LEFT, Vector2.DOWN, b.size.x], [b.position, Vector2.DOWN, Vector2.RIGHT, b.size.y]]:
				var o: Vector2 = side[0]
				var length: float = side[3] - 2.0 * clear
				var n := maxi(1, int(length / step))
				for k in n:
					place.call(o + side[1] * (clear + length * (k + 0.5) / n), side[2], side[1])


func _lamp_posts() -> void:
	_along(LAMP_STEP, 8.0, func(p: Vector2, inn: Vector2, _way: Vector2) -> void:
		_lamp_post(Vector3(p.x + inn.x * 0.55, Plan.TOP, p.y + inn.y * 0.55), Vector3(-inn.x, 0, -inn.y)))


## Mât de rue : une crosse au-dessus de la chaussée et une lanterne plate.
func _lamp_post(at: Vector3, out: Vector3) -> void:
	var iron: Material = world.material("black")
	var yaw := atan2(out.x, out.z)
	_mb.cylinder(iron, at, 0.13, 0.75, 8)
	_mb.cylinder(iron, at, 0.065, 7.2, 8)
	_mb.beam(iron, at + Vector3(0, 7.1, 0), at + out * 1.7 + Vector3(0, 7.45, 0), 0.07)
	_mb.box(iron, at + out * 1.9 + Vector3(0, 7.46, 0), Vector3(0.34, 0.09, 0.75), yaw)
	_mb.box(world.material("lamp_glass"), at + out * 1.9 + Vector3(0, 7.40, 0), Vector3(0.26, 0.04, 0.62), yaw)
	solid(at + Vector3(0, 1.6, 0), Vector3(0.2, 3.2, 0.2))
	world.lamp_heads.append([at + out * 1.9 + Vector3(0, Plan.Y + 7.3, 0), 19.0])


## Platanes des deux grandes avenues, chacun dans sa grille ; bancs entre les arbres.
func _avenue_trees() -> void:
	_along(13.0, 9.0, func(p: Vector2, inn: Vector2, way: Vector2) -> void:
		var avenue: bool = absf(p.x - Plan.XS[2]) < 7.0 or absf(p.y - Plan.ZS[2]) < 7.0
		if not avenue:
			return
		var at := p + inn * 1.9 + way * 5.0
		_tree(at.x, at.y, _rng.randf_range(0.80, 1.02), Plan.TOP)
		var iron: Material = world.material("manhole")
		_mb.box(iron, Vector3(at.x, Plan.TOP + 0.005, at.y), Vector3(1.5, 0.012, 1.5))
		if _rng.randf() < 0.35:
			var seat := at + way * 5.5
			world.scenery.prop("painted_wooden_bench", Vector3(seat.x, Plan.Y + Plan.TOP, seat.y), atan2(inn.x, inn.y), Vector3.ZERO, 1.35, true))
	# places de stationnement, des deux côtés des rues du centre
	_along(6.2, 11.0, func(p: Vector2, inn: Vector2, way: Vector2) -> void:
		var m := p - inn * 1.15
		spots.append([Vector3(m.x, Plan.Y, m.y), atan2(way.x, way.y)])
		var o := p - inn * 2.15 - way * 3.1
		_quad_on_road(Vector3(o.x, 0, o.y), Vector3(inn.x, 0, inn.y) * 2.1, Vector3(way.x, 0, way.y) * 0.10))


## Enseignes des boutiques d'une façade ancienne : mêmes boutiques, mêmes métiers que dans city_facade.gdshader.
func shop_row(block: Node3D, o: Vector3, right: Vector3, out: Vector3, w: float, base: float, bay: float, id: int) -> void:
	var columns := int(maxf(1.0, round(w / (bay * 2.0))))
	var wide := w / columns
	if not _names.has(block):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_names[block] = st
	var g := 0
	while g * 2 < columns:
		var last := mini(columns, g * 2 + 2)
		var kind := int(fmod(id % 256 * 3.0 + g * 5.0 + floorf(id % 256 / 4.0), 4.0))
		var name_ := (id * 5 + g * 3) % 8
		var half := minf(2.0, (last - g * 2) * wide * 0.5 - 0.35)
		var m := o + right * ((g * 2 + last) * 0.5 * wide) + out * 0.03 + Vector3(0, base - 0.36, 0)
		_sign_quad(_names[block], m, right, half, Vector2(kind, name_))
		if _rng.randf() < 0.45:
			_awning(block, m + Vector3(0, -0.34, 0), right, out, (last - g * 2) * wide * 0.5 - 0.3)
		g += 1


func _sign_quad(st: SurfaceTool, m: Vector3, right: Vector3, half: float, cell: Vector2) -> void:
	var tall := half * 2.0 / 8.0
	var up := Vector3.UP * tall * 0.5
	var uv := func(x: float, y: float) -> Vector2: return Vector2((cell.x + x) / 4.0, (cell.y + y) / 8.0)
	var c := [[m - right * half - up, uv.call(0, 1)], [m + right * half - up, uv.call(1, 1)], [m + right * half + up, uv.call(1, 0)], [m - right * half + up, uv.call(0, 0)]]
	for k: int in [0, 2, 1, 0, 3, 2]:
		st.set_normal(right.cross(Vector3.UP))
		st.set_uv(c[k][1])
		st.add_vertex(c[k][0])


## Store de toile déplié au-dessus de la vitrine.
func _awning(block: Node3D, m: Vector3, right: Vector3, out: Vector3, half: float) -> void:
	var tone: Color = [Color(0.30, 0.03, 0.03), Color(0.03, 0.12, 0.07), Color(0.04, 0.06, 0.16), Color(0.55, 0.48, 0.36)][_rng.randi() % 4]
	var s: Shell = block._fine
	s.use(Shell.PAINT, tone, Shell.PLAIN)
	var low := out * 1.25 + Vector3(0, -0.55, 0)
	s.face(m - right * half + low, right * half * 2.0, -low)
	s.face(m + right * half + low + Vector3(0, -0.02, 0), -right * half * 2.0, -low)
	s.face(m - right * half + low + Vector3(0, -0.22, 0), right * half * 2.0, Vector3(0, 0.22, 0))
	s.face(m + right * half + low + Vector3(0, -0.22, 0), -right * half * 2.0, Vector3(0, 0.22, 0))


func _finish_names(block: Node3D) -> void:
	if not _names.has(block):
		return
	var mi := MeshInstance3D.new()
	mi.mesh = (_names[block] as SurfaceTool).commit()
	mi.material_override = signs
	mi.visibility_range_end = 190.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Grandes lettres au sommet d'une tour.
func tower_sign(block: Node3D, text: String, at: Vector3, yaw: float, tall: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = load("res://assets/polices/large.ttf")
	label.font_size = 96
	label.pixel_size = tall / 96.0
	label.outline_size = 0
	label.modulate = Color(1.0, 0.98, 0.94)
	label.double_sided = false
	label.position = at + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.12)
	label.rotation.y = yaw
	block.add_child(label)


# --- Place, parc, jardins --------------------------------------------------------------------------------------------

func _lawn(r: Rect2, y: float) -> void:
	_mb.quad(world.material("pitch_b"), Vector3(r.position.x, y, r.end.y), Vector3(r.end.x, y, r.end.y), Vector3(r.end.x, y, r.position.y), Vector3(r.position.x, y, r.position.y))


## Pelouse, bordure et quelques arbres entre deux immeubles.
func garden(r: Rect2) -> void:
	_lawn(r, Plan.TOP + 0.02)
	var n := int(r.get_area() / 110.0)
	for k in n:
		_tree(_rng.randf_range(r.position.x + 2.0, r.end.x - 2.0), _rng.randf_range(r.position.y + 2.0, r.end.y - 2.0), _rng.randf_range(0.7, 1.05), Plan.TOP)


## Place de la République : fontaine, platanes, bancs, et la voiture dressée que la ville a offerte à ses mécaniciens.
func _square(p: Rect2) -> void:
	var m := Vector3(p.get_center().x, Plan.TOP, p.get_center().y)
	var rock: Material = world.material("stone")
	for step: Array in [[8.4, 0.18], [7.6, 0.62]]:
		_mb.cylinder(rock, m, step[0], step[1], 40)
	_mb.cylinder(world.material("water"), m + Vector3(0, 0.625, 0), 7.1, 0.012, 40)
	_mb.cylinder(rock, m, 2.3, 1.5, 24)
	_mb.cylinder(rock, m, 1.7, 2.3, 24)
	for k in 4:
		solid(m + Vector3(0, 0.35, 0), Vector3(14.6, 0.9, 6.0), PI * k / 4.0)
	_statue(m + Vector3(0, 2.3, 0))
	for k in 12:
		var a := TAU * k / 12.0
		var at := m + Vector3(cos(a) * 24.5, 0, sin(a) * 15.5)
		_tree(at.x, at.z, _rng.randf_range(0.75, 0.95), Plan.TOP)
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		var at := m + Vector3(cos(a) * 11.5, 0, sin(a) * 11.0)
		world.scenery.prop("painted_wooden_bench", at + Vector3(0, Plan.Y, 0), atan2(cos(a), sin(a)), Vector3.ZERO, 1.35, true)


func _statue(foot: Vector3) -> void:
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.36, 0.22, 0.10)
	bronze.metallic = 0.9
	bronze.roughness = 0.38
	var mi := MeshInstance3D.new()
	mi.mesh = CarModel.silhouettes()["moineau"]
	mi.material_override = bronze
	mi.basis = Basis(Vector3.UP, 0.6) * Basis(Vector3.RIGHT, -PI / 2 + 0.12)
	mi.position = foot + Vector3(0, 1.75, 0)
	add_child(mi)


## Parc Pasteur : pelouses, allées de gravier, bassin.
func _park(p: Rect2) -> void:
	_lawn(p, Plan.TOP + 0.01)
	var gravel: Material = world.material("gravel")
	var m := p.get_center()
	var path := func(r: Rect2, y: float) -> void:
		_mb.quad(gravel, Vector3(r.position.x, y, r.end.y), Vector3(r.end.x, y, r.end.y), Vector3(r.end.x, y, r.position.y), Vector3(r.position.x, y, r.position.y))
	path.call(Rect2(p.position.x, m.y - 1.6, p.size.x, 3.2), Plan.TOP + 0.022)
	path.call(Rect2(m.x - 1.6, p.position.y, 3.2, p.size.y), Plan.TOP + 0.028)
	var c := Vector3(m.x, Plan.TOP, m.y)
	_mb.cylinder(gravel, c, 10.5, 0.034, 36)
	_mb.cylinder(world.material("stone"), c, 6.4, 0.42, 32)
	_mb.cylinder(world.material("water"), c + Vector3(0, 0.425, 0), 5.9, 0.01, 32)
	for k in 3:
		solid(c + Vector3(0, 0.2, 0), Vector3(11.6, 0.5, 5.6), PI * k / 3.0)
	for k in 26:
		var x := _rng.randf_range(p.position.x + 3.0, p.end.x - 3.0)
		var z := _rng.randf_range(p.position.y + 3.0, p.end.y - 3.0)
		if absf(x - m.x) > 4.0 and absf(z - m.y) > 4.0 and Vector2(x, z).distance_to(m) > 14.0:
			_tree(x, z, _rng.randf_range(0.8, 1.35), Plan.TOP)
	for k in 6:
		var a := TAU * (k + 0.5) / 6.0
		world.scenery.prop("painted_wooden_bench", c + Vector3(cos(a) * 9.0, Plan.Y + 0.03, sin(a) * 9.0), atan2(-cos(a), -sin(a)) + PI, Vector3.ZERO, 1.35, true)


## Parking Gambetta : une nappe d'enrobé, des places en épi, le point de rendez-vous des coureurs de nuit.
func _car_park(p: Rect2) -> void:
	var a := RoadMesh._arrays()
	_slab(a, p, Plan.TOP + 0.004)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = world.region.road_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var y := Vector3(0, Plan.TOP + 0.004, 0)
	var n := int((p.size.x - 8.0) / 2.6)
	for row: Array in [[p.position.y + 0.6, 1.0], [p.end.y - 0.6, -1.0]]:
		for k in n + 1:
			if float(row[1]) < 0.0 and p.position.x + 4.0 + k * 2.6 < HALL_END:
				continue                          # le hall de la concession occupe ce coin
			_quad_on_road(Vector3(p.position.x + 4.0 + k * 2.6, 0, row[0]) + y, Vector3(0.1, 0, 0), Vector3(0, 0, 5.0 * row[1]))
			var kept := float(row[1]) < 0.0 and absf(p.position.x + 5.3 + k * 2.6 - 686.7) < 1.4    # un particulier y vend sa voiture
			if k < n and k % 3 != 1 and not kept:
				spots.append([Vector3(p.position.x + 5.3 + k * 2.6, Plan.Y + Plan.TOP, float(row[0]) + 2.5 * row[1]), 0.0 if row[1] > 0.0 else PI])
	var at := Vector3((HALL_END + p.end.x) * 0.5, Plan.TOP, p.get_center().y)
	_lamp_post(at, Vector3.BACK)
	_lamp_post(at + Vector3(0, 0, -0.3), Vector3.FORWARD)


## Reflets du décor sur les carrosseries, au cœur de la ville. Pas plus de huit zones dans tout le jeu : au-delà, le moteur s'arrête net.
func _probes() -> void:
	for spot: Array in [[Vector3(525, 6, 202), Vector3(46, 16, 150)], [Vector3(478, 6, 237), Vector3(72, 16, 52)]]:
		var probe := ReflectionProbe.new()
		probe.position = spot[0]
		probe.size = spot[1]
		probe.box_projection = true
		probe.enable_shadows = false
		probe.cull_mask = 1
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.blend_distance = 6.0
		probe.max_distance = 420.0
		add_child(probe)
