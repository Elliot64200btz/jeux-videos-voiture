extends Node3D
## La vie de Grandval : des passants autour du joueur, qui traversent quand leur feu le permet, et les voitures garées.

const Plan := preload("res://scripts/world/city_plan.gd")

const PEOPLE := 9
const REACH := 130.0                       # au-delà, un passant est remplacé par un autre plus près
const EDGE := 2.75                         # distance entre la bordure et le chemin des passants
const MODELS := ["citadine", "berline", "kompakt", "sechs", "moineau", "fourgon"]
const FILLED := 0.40                       # part des places occupées
const CLOSE := 75.0                        # les silhouettes détaillées, puis les simples
const LOST := 330.0

var world: World
var people: Array = []
var village: Array = []                    # passants du village : ils se reposent quand on est en ville
var camera: Camera3D
var parked: Array = []                     # places occupées : [position, cap]

var _closed := false                      # rues fermées pour une course : personne ne traverse
var _here := false
var _turn := 0
var _coats := {}                           # matières des silhouettes garées


func setup(w: World) -> void:
	world = w
	_park_cars()


## Crée les passants ; ils restent cachés tant que personne n'est en ville.
func populate(host: Node) -> Array:
	for i in PEOPLE:
		var n := NPC.new()
		n.walk_speed = randf_range(1.15, 1.6)
		host.add_child(n)
		n.setup(Humanoid.random_look())
		people.append(n)
		_sleep(n, true)
	return people


func _sleep(n: NPC, on: bool) -> void:
	n.visible = not on
	n.set_process(not on)


func _process(_delta: float) -> void:
	if people.is_empty() or camera == null:
		return
	var p := camera.global_position
	var now := Plan.ZONE.grow(60.0).has_point(Vector2(p.x, p.z))
	if now != _here:
		_here = now
		for n: NPC in village:
			_sleep(n, now)
		for n: NPC in people:
			_sleep(n, not now)
			n.position = Vector3(0, -500, 0)
	if not _here:
		return
	# un seul par image : rien ne sert de se presser
	_turn = (_turn + 1) % people.size()
	var n: NPC = people[_turn]
	if n.global_position.distance_to(p) > REACH:
		_bring(n, p)


## Pendant une course en ville, les passants restent sur leur trottoir ; ceux qui traversaient disparaissent sous le rideau.
func clear_streets(on: bool) -> void:
	_closed = on
	if on:
		for n: NPC in people:
			n.position = Vector3(0, -500, 0)


## Fait apparaître un passant sur un trottoir voisin, hors de la vue.
func _bring(n: NPC, eye: Vector3) -> void:
	for attempt in 6:
		var c := randi() % 4
		var r := randi() % 4
		var path := route(c, r, 0 if _closed else randi() % 3)
		var i := randi() % path.size()
		var at := path[i].lerp(path[(i + 1) % path.size()], randf())
		var d := at.distance_to(eye)
		var k := Plan.crossing(at)
		if absf(at.x - Plan.XS[k.x]) < Plan.half(k.x) or absf(at.z - Plan.ZS[k.y]) < Plan.half(k.y):
			continue                          # pas au milieu d'un passage
		if d < 26.0 or d > REACH - 15.0 or (d < 70.0 and -camera.global_basis.z.dot((at - eye) / d) > 0.5):
			continue
		if randf() < 0.5:
			path.reverse()
			i = path.size() - 1 - (i + 1) % path.size()
		n.path = path
		n.crossing = false
		n.start_at(i)
		n.global_position = at
		n.hold = _may_cross.bind(n)
		n.reset_physics_interpolation()
		return


## Promenade : le tour d'un îlot, ou de deux îlots voisins en traversant la rue.
static func route(c: int, r: int, kind: int) -> PackedVector3Array:
	var a := Plan.block(c, r)
	if kind == 1 and c < 3:
		a = a.merge(Plan.block(c + 1, r))
	elif kind == 2 and r < 3:
		a = a.merge(Plan.block(c, r + 1))
	var b := a.grow(-EDGE)
	var out := PackedVector3Array()
	var xs: Array = [b.position.x]
	var zs: Array = [b.position.y]
	if kind == 1 and c < 3:
		xs.append_array([Plan.XS[c + 1] - Plan.half(c + 1) - 0.7, Plan.XS[c + 1] + Plan.half(c + 1) + 0.7])
	if kind == 2 and r < 3:
		zs.append_array([Plan.ZS[r + 1] - Plan.half(r + 1) - 0.7, Plan.ZS[r + 1] + Plan.half(r + 1) + 0.7])
	xs.append(b.end.x)
	zs.append(b.end.y)
	var y := Plan.Y + Plan.TOP
	for x: float in xs:
		out.append(Vector3(x, y, b.position.y))
	for z: float in zs.slice(1):
		out.append(Vector3(b.end.x, y, z))
	xs.reverse()
	zs.reverse()
	for x: float in xs.slice(1):
		out.append(Vector3(x, y, b.end.y))
	for z: float in zs.slice(1, zs.size() - 1):
		out.append(Vector3(b.position.x, y, z))
	return out


## Avant de quitter le trottoir : le feu des voitures est-il rouge, et pour assez longtemps ?
func _may_cross(from: Vector3, to: Vector3, n: NPC) -> bool:
	var m := (from + to) * 0.5
	var k := Plan.crossing(m)
	var over_x: bool = absf(m.x - Plan.XS[k.x]) < 1.0 and absf(from.x - to.x) > 6.0      # traverse une rue nord-sud
	var over_z: bool = absf(m.z - Plan.ZS[k.y]) < 1.0 and absf(from.z - to.z) > 6.0
	if not (over_x or over_z) or from.distance_to(to) > 20.0:
		return true
	if not Plan.has_lights(k.x, k.y):
		n.crossing = true
		return true
	if _closed:
		return false
	var need := from.distance_to(to) / n.walk_speed
	var clock: float = world.city.clock
	n.crossing = Plan.light(k.x, k.y, over_x, clock) == 2 and Plan.light(k.x, k.y, over_x, clock + need) == 2
	return n.crossing


# --- Voitures garées ---------------------------------------------------------------------------------------------

## Deux silhouettes par voiture, détaillée de près et simple de loin, regroupées par îlot et par modèle.
func _park_cars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7707
	var meshes := CarModel.silhouettes()
	var groups := {}
	for spot: Array in world.city.spots:
		if rng.randf() > FILLED:
			continue
		var at: Vector3 = spot[0]
		var k := Vector2i(int((at.x - Plan.XS[0]) / 88.0), int((at.z - Plan.ZS[0]) / 68.0))
		var id: String = MODELS[(k.x * 5 + k.y * 3 + rng.randi() % 2) % MODELS.size()]
		var key := [k, id]
		if not groups.has(key):
			groups[key] = []
		var turn: float = spot[1] + (PI if rng.randf() < 0.08 else 0.0) + rng.randf_range(-0.025, 0.025)
		var place := Transform3D(Basis(Vector3.UP, turn), at + Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12)))
		groups[key].append([place, Traffic.COLORS[rng.randi() % Traffic.COLORS.size()]])
		parked.append([place.origin, turn])
		var info: Dictionary = Data.CARS[id]
		world._solid_box(place * Vector3(0, 0.7, 0), Vector3(float(info["width"]) - 0.1, 1.3, float(info["half_length"]) * 2.0 - 0.1), turn)
	for key: Array in groups:
		for far: bool in [false, true]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = _dressed(meshes[key[1] + ("_fond" if far else "")])
			mm.instance_count = groups[key].size()
			var middle := Vector3.ZERO
			for g: Array in groups[key]:
				middle += (g[0] as Transform3D).origin / groups[key].size()
			for i in mm.instance_count:
				var t: Transform3D = groups[key][i][0]
				t.origin -= middle
				mm.set_instance_transform(i, t)
				mm.set_instance_custom_data(i, groups[key][i][1])
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.position = middle
			mi.visibility_range_begin = CLOSE if far else 0.0
			mi.visibility_range_end = LOST if far else CLOSE
			if far:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)


## Copie d'une silhouette, habillée de matières qui se dessinent par paquets.
func _dressed(mesh: ArrayMesh) -> ArrayMesh:
	var out: ArrayMesh = mesh.duplicate()
	for i in out.get_surface_count():
		var paint := mesh.surface_get_material(i).resource_name == "paint"
		if not _coats.has(paint):
			var m := ShaderMaterial.new()
			m.shader = load("res://scripts/world/city_parked.gdshader")
			m.set_shader_parameter("body", paint)
			m.set_shader_parameter("noise_texture", world.scenery.noise())
			_coats[paint] = m
		out.surface_set_material(i, _coats[paint])
	return out
