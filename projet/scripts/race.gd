class_name Race
extends Node3D
## Épreuves : course, montée, drift, endurance, survie par élimination, arène.
## Tracé, grille, décompte, classement, essence, pannes et arrivée.

signal finished(result: Dictionary)
signal news(text: String)

const EVENTS := {
	"course": {"title": "Grand Prix de Valbrune", "host": "Kévin", "laps": 3, "prizes": [400, 200, 100, 40],
		"rules": "Trois tours du village contre trois pilotes. Tu pars au fond de la grille.",
		"tips": ["Freine en ligne droite, avant le virage, puis accélère en sortant : c'est là qu'on double."]},
	"montee": {"title": "Montée du Corbeau", "host": "Inès", "laps": 1, "prizes": [500, 250, 120, 50],
		"rules": "Du village au belvédère, 1,6 km de lacets. Le premier en haut gagne.",
		"tips": ["Dans une épingle, entre large, vise l'intérieur, puis laisse la voiture s'élargir."]},
	"drift": {"title": "Drift des Quatre-Vents", "host": "Sofia", "laps": 1, "prizes": [450, 220, 110, 40],
		"rules": "75 secondes de glisse sur le grand parking. Plus l'angle, la vitesse et la durée sont grands, plus tu marques.",
		"tips": ["Prends de l'élan, tourne, tire le frein à main, puis tiens la glisse à l'accélérateur en contrebraquant.",
			"Enchaîne sans te redresser : le multiplicateur monte. Un choc fait tout perdre."]},
	"endurance": {"title": "Endurance du Relais", "host": "Bernard", "laps": 2, "prizes": [900, 450, 220, 80],
		"rules": "Deux grandes boucles de 4,5 km, un seul plein. Il faudra s'arrêter au Relais 107.",
		"tips": ["Lever le pied dans les descentes économise l'essence.",
			"Pour ravitailler, entre dans la station et arrête-toi près des pompes : on fait le plein et on change tes pneus."]},
	"survie": {"title": "Le Dernier debout", "host": "Karim", "laps": 1, "prizes": [700, 300, 120, 50],
		"rules": "À chaque borne, le dernier est éliminé. Essence comptée, pannes au hasard, deux kits de réparation.",
		"tips": ["En panne ? Arrête-toi et garde %s appuyé pour réparer.",
			"Les bidons rouges au bord de la route redonnent de l'essence : passe tout près."]},
	"arene": {"title": "Casse-tôle de la Carrière", "host": "Momo", "laps": 1, "prizes": [650, 300, 150, 60],
		"rules": "Quatre voitures dans l'arène, la dernière qui roule gagne. Les chocs abîment vraiment ta voiture !",
		"tips": ["Frappe avec l'arrière : le radiateur est devant. Vise leurs portières et leurs roues."]},
	"grandval": {"title": "La Nuit de Grandval", "host": "Naïma", "laps": 3, "prizes": [1000, 500, 240, 90],
		"rules": "Trois tours de 1,1 km entre les tours, rues fermées. On part toujours à la nuit tombée.",
		"tips": ["Huit virages à angle droit : freine droit, vise l'angle du trottoir, accélère tôt.",
			"Les voitures garées ne bougent pas, elles. Garde-toi une marge."]},
}
const TROUBLES := {
	"crevaison": "Crevaison ! La voiture tire et n'accroche plus.",
	"surchauffe": "Durite percée ! Le moteur chauffe et n'a plus de force.",
	"fuite": "Fuite d'essence ! La jauge descend à vue d'œil.",
}


class Racer:
	var title := ""
	var car: GameCar
	var ai: AIDriver
	var index := 0
	var progress := 0
	var out := false
	var rank := 0
	var done := 0.0
	var health := 100.0
	var energy := 1.0
	var kits := 2
	var trouble := ""
	var repair := 0.0
	var next_trouble := 30.0
	var last := Vector3.ZERO
	var points := 0.0
	var lost := 0.0                      # secondes hors de la piste
	var power := 1.0                     # puissance réglée pour cette épreuve
	# entre amis
	var k := 0                           # place sur la grille : le même numéro chez tous
	var who := 0                         # joueur qui la conduit ; 0 : pilote
	var remote := false                  # calculée par un autre ordinateur
	var passed: Array = []               # heure de passage à chaque borne


var world: World
var traffic: Traffic
var id := ""
var spec := {}
var level := 0
var state := "idle"                      # idle, countdown, running, done
var path := PackedVector3Array()
var closed := true
var road := 8.0
var start_line := 0
var laps := 1
var goal := 0
var gates: Array = []
var countdown := 0.0
var time := 0.0
var off_track := false
var player: Racer
var shared: Contest                      # épreuve entre amis : départ, arbitre et nouvelles des autres
var racers: Array = []                   # joueur compris
var combo := 0.0
var combo_time := 0.0
var drift_angle := 0.0

var _set: Node3D
var _cans: Array = []
var _cones: Array = []
var _grace := 0.0
var _outside := 0.0
var _fill := 0.0
var _said := {}
var _burn := 0.0


# --- Tracés ------------------------------------------------------------------------------------

func _closest(points: PackedVector3Array, at: Vector3) -> int:
	var best := 0
	for i in points.size():
		if points[i].distance_squared_to(at) < points[best].distance_squared_to(at):
			best = i
	return best


## Prépare le tracé, le décor de l'épreuve et la grille. Renvoie les places de départ, joueur en dernier.
func prepare(event_id: String, difficulty: int, count := 4) -> Array:
	id = event_id
	spec = EVENTS[id]
	level = difficulty
	laps = spec.laps
	closed = true
	gates = []
	var used: Array = []
	match id:
		"course":
			path = world.race_path
			road = 9.0
			start_line = world.start_index
			used = ["tour_0", "tour_1", "tour_2", "tour_3", "tour_4", "tour_5"]
		"montee":
			var col: PackedVector3Array = world.region.roads["col"].points
			var top := _closest(col, Vector3(-429, 121, -896))
			path = col.slice(2, top + 45)
			closed = false
			road = 6.4
			start_line = 14
			goal = top - 3 - start_line
			used = ["col"]
		"endurance":
			path = traffic.circuit([["nat_1c", false], ["nat_1b", false], ["nat_1", false], ["parc", false], ["zone_2", false], ["zone_1b", false], ["zone_1", false], ["rue_e", false], ["rue_o", false], ["nat_2", false]])
			road = 7.4
			start_line = _closest(path, Vector3(236, 0.5, 401))
			used = ["nat_1", "nat_1b", "nat_1c", "parc", "zone_2", "zone_1", "zone_1b", "rue_e", "rue_o", "nat_2"]
		"survie":
			path = traffic.circuit([["zone_1", true], ["zone_1b", true], ["col", false], ["tour_3", false], ["tour_2", false]])
			road = 6.6
			start_line = _closest(path, traffic.edges["zone_1"].points[18])
			used = ["zone_1", "zone_1b", "col", "tour_3", "tour_2"]
			# une borne par élimination
			var stops := maxi(count - 1, 1)
			for k in stops:
				var share: float = [0.30, 0.60, 0.92][k] if stops == 3 else (0.92 if stops == 1 else lerpf(0.45 if stops == 2 else 0.18, 0.92, float(k) / (stops - 1)))
				gates.append(int(path.size() * share))
		"grandval":
			var way: Array = []
			var stops := [[1, 2], [2, 2], [2, 3], [3, 3], [4, 3], [4, 2], [4, 1], [4, 0], [3, 0], [2, 0], [1, 0], [1, 1], [0, 1], [0, 2]]
			for k in stops.size():
				var a := "g%d%d" % stops[k]
				var b := "g%d%d" % stops[(k + 1) % stops.size()]
				way.append([a + b, true] if traffic.edges.has(a + b) else [b + a, false])
				used.append(way[-1][0])
			path = traffic.circuit(way)
			road = 7.6
			start_line = _closest(path, Vector3(486, 4, 202))
			world.city.life.clear_streets(true)
		_:
			path = PackedVector3Array()
	if closed:
		goal = laps * path.size()
	if id == "survie":
		goal = gates[-1]
	_dress(used)
	var out: Array = []
	for k in count:
		out.append(_place(k, count))
	return out


func _place(k: int, count: int) -> Transform3D:
	if id == "drift":
		return Transform3D(Basis(Vector3.UP, PI * 0.5), world.places.drift_center + Vector3(48 + (k / 4) * 8.0, 0.15, 30 - (k % 4) * 5.0))
	if id == "arene":
		var a := TAU * k / count + PI * 0.25
		var p := world.places.quarry_center + Vector3(cos(a), 0, sin(a)) * 24.0
		p.y = world.ground_at(p.x, p.z) + 0.2
		return Transform3D(Basis.looking_at(Vector3(-cos(a), 0, -sin(a)), Vector3.UP), p)
	var i := start_line - 2 - (k / 2) * 3
	var n := path.size()
	var here := path[posmod(i, n)]
	var forward := (path[posmod(i + 1, n)] - path[posmod(i - 1, n)]).normalized()
	var side := road * 0.24 * (1.0 if k % 2 == 0 else -1.0)
	return Transform3D(Basis.looking_at(forward, Vector3.UP), here + forward.cross(Vector3.UP).normalized() * side + Vector3.UP * 0.15)


## Où replacer le joueur dans une épreuve sans tracé.
func reset_spot() -> Transform3D:
	if id == "arene":
		var c := world.places.quarry_center
		var p := player.car.global_position - c
		p.y = 0.0
		p = c + p.limit_length(26.0)
		p.y = world.ground_at(p.x, p.z) + 0.2
		return Transform3D(Basis(Vector3.UP, player.car.global_rotation.y), p)
	return _place(0, 1)


func grid_offset(k: int) -> int:
	return -2 - (k / 2) * 3


## Barrières, panneaux fléchés, arche de départ, bidons, plots.
func _dress(used: Array) -> void:
	_set = Node3D.new()
	add_child(_set)
	_cans.clear()
	_cones.clear()
	if not used.is_empty():
		for n in traffic.nodes:
			var node: Dictionary = traffic.nodes[n]
			var on_route := false
			for e in node.edges:
				on_route = on_route or e in used
			if not on_route:
				continue
			for e in node.edges:
				if not e in used:
					_close_road(e, n)
		if id != "course":                    # la ligne du village a déjà son portique
			_arch(start_line, "DÉPART" if not closed else "DÉPART · ARRIVÉE")
		if not closed:
			_arch(start_line + goal, "ARRIVÉE")
		_arrows()
	for k in gates.size():
		_arch(start_line + gates[k], "BORNE %d" % (k + 1) if k < gates.size() - 1 else "ARRIVÉE")
	if id == "arene":
		_ring(world.places.quarry_center, 33.9)
	if id == "survie":
		for share in [0.16, 0.36, 0.52, 0.74]:
			_can(start_line + int(path.size() * share))
	if id == "drift":
		for p in [Vector3(-30, 0, -14), Vector3(30, 0, 14), Vector3(0, 0, -2), Vector3(-34, 0, 26), Vector3(34, 0, -26)]:
			for k in 6:
				var a := TAU * k / 6.0
				_cone(world.places.drift_center + p + Vector3(cos(a), 0, sin(a)) * 0.9)
			_cones.append({"at": world.places.drift_center + p, "wait": 0.0})


static var _barrier_mesh: ArrayMesh
static var _paints := {}


static func _paint(color: Color, glow := 0.0) -> StandardMaterial3D:
	var key := "%s%.2f" % [color.to_html(), glow]
	if not _paints.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.6
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = glow
		_paints[key] = m
	return _paints[key]


func _solid(at: Transform3D, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.add_to_group("Road")
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	_set.add_child(body)
	body.global_transform = at


## Blocs de béton entre les pneus : personne ne sort de l'arène pendant l'épreuve.
func _ring(center: Vector3, radius: float) -> void:
	var mb := MeshBuilder.new()
	var gray := _paint(Color(0.52, 0.51, 0.48))
	var red := _paint(Color(0.62, 0.05, 0.03))
	var count := 30
	var side := 2.0 * radius * tan(PI / count)
	for k in count:
		var a := TAU * (k + 0.5) / count
		var out := Vector3(cos(a), 0, sin(a))
		var yaw := atan2(out.x, out.z)
		for b in 3:
			var along := Basis(Vector3.UP, yaw) * Vector3((b - 1) * (side - 0.9) / 3.0, 0, 0)
			var at := out * radius + along
			mb.box(gray, at + Vector3(0, 0.12, 0), Vector3(side / 3.0 - 0.38, 0.24, 0.62), yaw)
			mb.box(red if (k * 3 + b) % 4 == 0 else gray, at + Vector3(0, 0.50, 0), Vector3(side / 3.0 - 0.40, 0.56, 0.30), yaw)
		_solid(Transform3D(Basis(Vector3.UP, yaw), center + out * radius + Vector3(0, 0.7, 0)), Vector3(side + 0.2, 1.4, 0.55))
	var holder := Node3D.new()
	_set.add_child(holder)
	mb.commit(holder)
	holder.global_position = center - Vector3(0, 0.03, 0)


func _close_road(edge_id: String, node: String) -> void:
	var e: Dictionary = traffic.edges[edge_id]
	var pts: PackedVector3Array = e.points
	if e.b == node:
		pts = pts.duplicate()
		pts.reverse()
	var walked := 0.0
	var i := 0
	while i < pts.size() - 2 and walked < 15.0:
		walked += pts[i].distance_to(pts[i + 1])
		i += 1
	var way := (pts[i + 1] - pts[i]).normalized()
	var basis := Basis.looking_at(-way, Vector3.UP)
	if _barrier_mesh == null:
		var mb := MeshBuilder.new()
		var white := _paint(Color(0.9, 0.9, 0.88))
		var red := _paint(Color(0.75, 0.03, 0.02))
		for k in 5:
			for y in [0.55, 0.90]:
				mb.box(red if (k + int(y > 0.7)) % 2 == 0 else white, Vector3(-0.96 + k * 0.48, y, 0), Vector3(0.48, 0.20, 0.05))
		for x in [-0.95, 0.95]:
			mb.box(white, Vector3(x, 0.5, 0), Vector3(0.06, 1.0, 0.06))
			mb.box(_paint(Color(0.08, 0.08, 0.08)), Vector3(x, 0.05, 0), Vector3(0.12, 0.10, 0.75))
		var holder := Node3D.new()
		mb.commit(holder)
		_barrier_mesh = (holder.get_child(0) as MeshInstance3D).mesh
		holder.free()
	var half: float = float(e.width) * 0.5
	var count := int(ceil(float(e.width) / 2.5))
	for k in count:
		var x := -half + float(e.width) * (k + 0.5) / count
		var mi := MeshInstance3D.new()
		mi.mesh = _barrier_mesh
		_set.add_child(mi)
		mi.global_transform = Transform3D(basis, pts[i] + basis.x * x)
	_solid(Transform3D(basis, pts[i] + Vector3.UP * 0.5), Vector3(float(e.width), 1.0, 0.4))


func _arch(at_index: int, text: String) -> void:
	var n := path.size()
	var here := path[posmod(at_index, n)]
	var way := (path[posmod(at_index + 1, n)] - path[posmod(at_index - 1, n)])
	way.y = 0.0
	var basis := Basis.looking_at(way.normalized(), Vector3.UP)
	var half := road * 0.5 + 1.3
	var mb := MeshBuilder.new()
	var orange := _paint(Color(0.95, 0.38, 0.02), 0.03)          # à peine : la nuit, l'image est éclaircie
	for x in [-half, half]:
		mb.cylinder(orange, Vector3(x, -0.4, 0), 0.34, 5.2, 14)
	mb.box(_paint(Color(0.03, 0.032, 0.036)), Vector3(0, 4.95, 0), Vector3(half * 2.0 + 0.7, 0.95, 0.68))
	var holder := Node3D.new()
	_set.add_child(holder)
	mb.commit(holder)
	holder.global_transform = Transform3D(basis, here)
	for face in [-1.0, 1.0]:
		var label := Label3D.new()
		label.text = text
		label.font_size = 160
		label.pixel_size = 0.0042
		label.outline_size = 0
		label.modulate = Color(1, 1, 1)
		label.shaded = false
		label.position = Vector3(0, 4.95, 0.36 * face)
		label.rotation.y = 0.0 if face > 0.0 else PI
		holder.add_child(label)
	for x in [-half, half]:
		_solid(Transform3D(basis, here + basis.x * x + Vector3.UP), Vector3(0.6, 2.4, 0.6))


## Panneaux à chevrons à l'extérieur des virages serrés.
func _arrows() -> void:
	var n := path.size()
	var last := -20
	for j in range(4, n - 4):
		var a := path[j - 4]
		var b := path[j]
		var c := path[j + 4]
		var turn := (b - a).cross(c - b).y
		var area := absf(turn) * 0.5
		if area < 2.0 or j - last < 7:
			continue
		var radius := a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (4.0 * area)
		if radius > 24.0:
			continue
		last = j
		var left := turn > 0.0
		var way := (c - a).normalized()
		var out := way.cross(Vector3.UP).normalized() * (1.0 if left else -1.0)
		var at := b + out * (road * 0.5 + 1.6)
		var quad := QuadMesh.new()
		quad.size = Vector2(1.5, 0.75)
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/panneaux/virage_%s.png" % ("gauche" if left else "droite"))
		m.emission_enabled = true
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = 0.35
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		quad.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		_set.add_child(mi)
		var face := (a - way * 14.0 - at)
		face.y = 0.0
		mi.global_transform = Transform3D(Basis.looking_at(-face.normalized(), Vector3.UP), at + Vector3.UP * 0.85)


func _can(at_index: int) -> void:
	var j := posmod(at_index, path.size())
	var way := (path[(j + 1) % path.size()] - path[j]).normalized()
	var right := way.cross(Vector3.UP).normalized()
	var at := path[j] + right * (road * 0.5 - 0.6)
	var mb := MeshBuilder.new()
	var red := _paint(Color(0.72, 0.03, 0.02), 0.2)
	for k in 2:
		mb.box(red, Vector3(k * 0.42 - 0.2, 0.28, 0), Vector3(0.18, 0.46, 0.36))
		mb.box(_paint(Color(0.05, 0.05, 0.05)), Vector3(k * 0.42 - 0.2, 0.54, -0.08), Vector3(0.04, 0.06, 0.2))
	mb.box(_paint(Color(0.35, 0.25, 0.14)), Vector3(0, 0.03, 0), Vector3(1.0, 0.06, 0.6))
	mb.cylinder(_paint(Color(0.9, 0.9, 0.9)), Vector3(0.62, 0, 0), 0.025, 2.4, 8)
	mb.box(_paint(Color(0.95, 0.35, 0.02), 1.2), Vector3(0.62, 2.25, 0), Vector3(0.5, 0.32, 0.03))
	var holder := Node3D.new()
	_set.add_child(holder)
	mb.commit(holder)
	holder.global_transform = Transform3D(Basis.looking_at(way, Vector3.UP), at)
	_cans.append({"node": holder, "at": at, "taken": false})


func _cone(at: Vector3) -> void:
	var body := RigidBody3D.new()
	body.mass = 2.0
	body.collision_layer = 2
	body.collision_mask = 1 | 2
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.15
	shape.height = 0.46
	cs.shape = shape
	cs.position.y = 0.23
	body.add_child(cs)
	var mb := MeshBuilder.new()
	mb.box(_paint(Color(0.9, 0.22, 0.01)), Vector3(0, 0.02, 0), Vector3(0.34, 0.04, 0.34))
	for k in 5:
		mb.cylinder(_paint(Color(0.92, 0.92, 0.9)) if k == 2 else _paint(Color(0.9, 0.22, 0.01)), Vector3(0, 0.04 + k * 0.09, 0), 0.125 - k * 0.021, 0.092, 12)
	mb.commit(body)
	_set.add_child(body)
	body.global_position = Vector3(at.x, world.ground_at(at.x, at.z) + 0.05, at.z)


# --- Départ --------------------------------------------------------------------------------------

## racers : [{title, car, ai}], le joueur (sans ai) compris, dans l'ordre de la grille.
## Entre amis s'ajoutent : k (place sur la grille), who (joueur), remote (calculée ailleurs), power.
func start(entries: Array) -> void:
	racers.clear()
	_said.clear()
	time = 0.0
	countdown = 3.0
	combo = 0.0
	combo_time = 0.0
	_grace = 0.0
	_outside = 0.0
	_burn = 0.0
	off_track = false
	var cars: Array = []
	for k in entries.size():
		var e: Dictionary = entries[k]
		var r := Racer.new()
		r.title = e.title
		r.car = e.car
		r.ai = e.get("ai")
		r.k = e.get("k", k)
		r.who = e.get("who", 0)
		r.remote = e.get("remote", false)
		r.power = e.get("power", 1.0)
		r.progress = grid_offset(r.k)
		r.last = r.car.global_position
		r.next_trouble = randf_range(20.0, 40.0)
		if not path.is_empty():
			r.index = posmod(start_line + r.progress, path.size())
		if r.ai == null and not r.remote:
			player = r
			r.car.power_scale = r.power
		r.car.set_meta("en_vie", true)
		# un rival trop cabossé peut prendre feu : il est hors de combat (jamais le joueur, qui ne pourrait pas sortir)
		r.car.burns = id in ["survie", "arene"] and r.ai != null and not r.remote
		if r.car.burns:
			r.car.blaze.started.connect(func(_why: String) -> void: _knock_out(r))
		r.car.fade = 1.0
		cars.append(r.car)
		racers.append(r)
	for r in racers:
		if r.ai != null:
			_instruct(r, cars)
	if not player.car.impact.is_connected(_on_hit.bind(player)):
		player.car.impact.connect(_on_hit.bind(player))
	player.car.controlled = false
	player.car.free_slide = id == "drift"
	state = "countdown"


## Donne ses consignes à un pilote : trajectoire, adhérence, arrêt au stand.
func _instruct(r: Racer, cars: Array) -> void:
	var grip: float = r.car.grip_value() * 9.81
	var skill := minf(0.80 + 0.04 * level, 1.0)
	if id == "arene":
		r.ai.mode = "arene"
		r.ai.arena = world.places.quarry_center
		r.ai.pace = 0.85 + 0.06 * level
		r.ai.car = r.car
	elif not path.is_empty():
		r.ai.setup(r.car, path, r.index, closed, road)
		r.ai.progress = r.progress
		r.ai.a_lat = grip * skill * randf_range(0.95, 1.02)
		r.ai.a_brake = grip * skill * 0.78
		r.ai.lane = randf_range(-0.3, 0.3)
		if id == "endurance":
			r.ai.pit_index = _closest(path, Vector3(320, 0.6, 401))
			r.ai.pit_time = 0.0          # activé à la fin du premier tour
			r.ai.pit_side = 0.0
	r.ai.others = cars
	r.ai.active = false
	if not r.car.impact.is_connected(_on_hit.bind(r)):
		r.car.impact.connect(_on_hit.bind(r))


## L'ordinateur qui conduisait ce pilote est parti : il continue ici, d'où il en était.
func hand_over(r: Racer, ai: AIDriver) -> void:
	r.remote = false
	r.ai = ai
	_instruct(r, racers.filter(func(o: Racer) -> bool: return is_instance_valid(o.car)).map(func(o: Racer) -> GameCar: return o.car))
	ai.active = state in ["running", "done"] and not r.out
	if r.done > 0.0:
		ai.max_speed = 9.0


func abort() -> void:
	state = "idle"
	shared = null
	for r in racers:
		if is_instance_valid(r.car):
			r.car.fade = 1.0
			r.car.power_scale = 1.0
			r.car.free_slide = false
			r.car.set_meta("en_vie", true)
			for c in r.car.impact.get_connections():
				if c.callable.get_object() == self:
					r.car.impact.disconnect(c.callable)
	racers.clear()
	player = null
	if _set != null:
		_set.queue_free()
		_set = null
		world.city.life.clear_streets(false)
	_cans.clear()
	_cones.clear()


# --- Suivi ------------------------------------------------------------------------------------------

func _tell(key: String, text: String) -> void:
	if not _said.has(key):
		_said[key] = true
		news.emit(text)


func _follow(r: Racer) -> void:
	if r.ai != null:
		r.index = r.ai.index
		r.progress = r.ai.progress
		return
	var n := path.size()
	var pos := r.car.global_position
	var best := r.index
	var best_d := pos.distance_squared_to(path[r.index])
	# plus on est resté dehors, plus on cherche loin devant
	for k in range(-6, 16 + int(minf(r.lost, 6.0) * 9.0)):
		var j := posmod(r.index + k, n) if closed else clampi(r.index + k, 0, n - 1)
		var d := pos.distance_squared_to(path[j])
		if d < best_d:
			best_d = d
			best = j
	var off := best_d > pow(road * 0.5 + 9.0, 2.0)
	if r == player:
		off_track = off
	if off:
		r.lost += 1.0 / Engine.physics_ticks_per_second
		return
	r.lost = 0.0
	var advance := best - r.index
	if closed:
		advance = posmod(advance, n)
		if advance > n / 2:
			advance -= n
	r.progress += advance
	r.index = best


## Avance exacte, pour départager deux voitures côte à côte.
func _exact(r: Racer) -> float:
	if path.is_empty():
		return r.health
	if not is_instance_valid(r.car):
		return r.progress
	var n := path.size()
	var way := path[posmod(r.index + 1, n)] - path[r.index]
	return r.progress + clampf((r.car.global_position - path[r.index]).dot(way) / maxf(way.length_squared(), 0.1), -1.0, 1.0)


func standings() -> Array:
	var list := racers.duplicate()
	list.sort_custom(func(a, b):
		if a.out != b.out:
			return not a.out
		if a.out:
			return a.rank < b.rank
		if (a.done > 0.0) != (b.done > 0.0):
			return a.done > 0.0
		if a.done > 0.0:
			return a.done < b.done
		return _exact(a) > _exact(b))
	return list


func position_of_player() -> int:
	return standings().find(player) + 1


func lap() -> int:
	return clampi(int(floorf(float(maxi(0, player.progress)) / maxf(path.size(), 1.0))) + 1, 1, laps)


func alive() -> int:
	var count := 0
	for r in racers:
		if not r.out:
			count += 1
	return count


func _physics_process(delta: float) -> void:
	match state:
		"countdown":
			countdown = shared.time_to_go() if shared != null else countdown - delta
			# Moteur libre : on peut faire monter le régime avant le départ
			player.car.throttle_input = Input.get_action_strength("throttle")
			player.car.brake_input = 0.0
			player.car.steering_input = 0.0
			player.car.handbrake_input = 1.0
			player.car.clutch_input = 1.0
			if countdown <= 0.0:
				state = "running"
				player.car.controlled = true
				for r in racers:
					if r.ai != null:
						r.ai.active = true
		"running":
			time = shared.race_time() if shared != null else time + delta
			match id:
				"drift":
					_drift(delta)
				"arene":
					_arena(delta)
				_:
					_run(delta)
		"done":
			if shared != null:
				_aftermath(delta)


## Où en est chacun, et qui vient de finir.
func _advance() -> void:
	for r in racers:
		if r.out or not is_instance_valid(r.car):
			continue
		_follow(r)
		if r.done == 0.0 and r.progress >= goal and id != "survie" and not r.remote:
			r.done = time
			if shared != null:
				shared.tell(r, {"fini": time})
			if r.ai != null:
				r.ai.max_speed = 9.0
				news.emit("%s passe la ligne d'arrivée." % r.title)
	# les rivaux distancés se battent, ceux qui s'échappent se relâchent un peu
	var pack := _pack()
	for r in racers:
		if r.ai != null and not r.out:
			var gap: float = r.progress - pack
			r.ai.pace = clampf(1.0 - gap * 0.0016, 0.90, 1.08)


## Avance du joueur ; entre amis, la moyenne de ceux qui courent encore.
func _pack() -> float:
	if shared == null:
		return player.progress
	var sum := 0.0
	var count := 0
	for r in racers:
		if r.who > 0 and not r.out and r.done == 0.0:
			sum += r.progress
			count += 1
	return sum / count if count > 0 else float(goal)


func _run(delta: float) -> void:
	_advance()
	if id == "endurance":
		_endurance(delta)
	elif id == "survie":
		_survive(delta)
	if state != "running":
		return
	if player.done > 0.0:
		if shared == null or time > player.done + Contest.SETTLE:
			_end()
	else:
		var others_home := racers.all(func(r): return r == player or r.done > 0.0 or r.out) and racers.any(func(r): return r != player and r.done > 0.0)
		if others_home and id != "survie":
			_burn += delta
			if _burn > 5.0:
				_tell("presse", "Tout le monde est arrivé : il te reste 40 secondes.")
			if _burn > 45.0:
				if shared != null:
					shared.ask_out(player)
					return
				player.out = true
				player.rank = racers.size()
				_end()


## J'ai fini, mais d'autres courent encore : leurs places continuent de se jouer.
func _aftermath(delta: float) -> void:
	time = shared.race_time()
	match id:
		"drift":
			return
		"arene":
			if time > 180.0 and shared.referee():
				_call_time()
		_:
			_advance()
			if id == "endurance":
				_pit_stops()
			elif id == "survie":
				_mishaps(delta)
				_gates(delta)


## Un autre ordinateur annonce ce qui arrive à l'un de ses coureurs.
func learn(r: Racer, facts: Dictionary) -> void:
	if facts.has("fini") and r.done == 0.0 and not r.out:
		r.done = NetTidy.number(facts["fini"], 0.01, 36000.0, maxf(time, 0.01))
		if id != "drift":
			news.emit("%s passe la ligne d'arrivée." % r.title)
	if facts.has("points"):
		r.points = NetTidy.number(facts["points"], 0.0, 1.0e6, r.points)
	if facts.has("sante"):
		r.health = NetTidy.number(facts["sante"], 0.0, 100.0, r.health)
	if facts.has("bornes"):
		r.passed = NetTidy.numbers(facts["bornes"], 8, 0.0, 36000.0)
	if facts.has("panne") and facts["panne"] is String and SHORT_TROUBLES.has(facts["panne"]):
		news.emit("%s s'arrête : %s !" % [r.title, SHORT_TROUBLES[facts["panne"]]])


func _thirst(delta: float, laps_per_tank: float) -> void:
	var length := path.size() * 4.0
	var moved := player.car.global_position.distance_to(player.last)
	player.last = player.car.global_position
	if moved < 5.0:
		player.energy -= moved / (length * laps_per_tank) * (0.45 + 0.95 * absf(player.car.throttle_amount))
	if player.trouble == "fuite":
		player.energy -= 0.007 * delta
	player.energy = maxf(0.0, player.energy)
	if player.energy < 0.25:
		_tell("reserve", "Tu es sur la réserve !")
	if player.energy <= 0.0:
		player.car.engine_running = false
		if player.car.linear_velocity.length() < 1.0:
			_tell("seche", "Panne sèche… L'épreuve s'arrête là.")
			_knock_out(player)


func _endurance(delta: float) -> void:
	_thirst(delta, 1.30)
	player.car.fade = maxf(0.82, player.car.fade - delta * 0.0007)
	_pit_stops()
	var p := player.car.global_position
	_fill = 0.0
	if Rect2(272, 404, 96, 54).has_point(Vector2(p.x, p.z)):
		_tell("station", "Arrête-toi : l'équipe de Bernard fait le plein.")
		if player.car.linear_velocity.length() < 1.2 and (player.energy < 1.0 or player.car.fade < 1.0):
			_fill = 1.0
			player.energy = minf(1.0, player.energy + delta * 0.13)
			player.car.fade = minf(1.0, player.car.fade + delta * 0.03)
			if player.energy > 0.05 and not player.car.engine_running and player.energy > 0.99:
				player.car.start_engine()


## Les pilotes aussi doivent passer à la pompe.
func _pit_stops() -> void:
	for r in racers:
		if r.ai != null and r.ai.pit_time <= 0.0 and r.ai.pit_index >= 0 and r.progress > path.size() - 60 and r.progress < path.size() + 10:
			r.ai.pit_time = randf_range(7.0, 9.5) - level * 0.4
			r.ai.pit_side = 12.5


func _survive(delta: float) -> void:
	_thirst(delta, 0.62)
	var p := player.car.global_position
	for can in _cans:
		if not can.taken and p.distance_to(can.at) < 3.6:
			can.taken = true
			can.node.visible = false
			player.energy = minf(1.0, player.energy + 0.32)
			Son.play("ui_succes", -6.0)
			news.emit("Bidon ramassé : +32 % d'essence.")
	_mishaps(delta)
	_repair(delta)
	_gates(delta)


## Les pannes tombent au hasard.
func _mishaps(delta: float) -> void:
	for r in racers:
		if r.out or r.done > 0.0 or r.remote:
			continue
		r.next_trouble -= delta
		if r.next_trouble <= 0.0:
			r.next_trouble = randf_range(38.0, 60.0)
			_break_down(r)


## Bornes : dès que tous les autres sont passés, le dernier est éliminé.
func _gates(delta: float) -> void:
	var passed := racers.size() - alive()
	if shared != null:
		for r in racers:
			if not r.remote and not r.out and r.passed.size() < gates.size() and r.progress >= gates[r.passed.size()]:
				r.passed.append(time)
				shared.tell(r, {"bornes": r.passed})
		if passed < gates.size() and shared.referee():
			shared.judge_gate(passed, delta)
		return
	if passed < gates.size():
		var gate: int = gates[passed]
		var late: Array = []
		for r in racers:
			if not r.out and r.progress < gate:
				late.append(r)
		if late.size() == 1:
			var loser: Racer = late[0]
			news.emit("Borne %d : %s éliminé%s." % [passed + 1, "tu es" if loser == player else loser.title + " est", "" if loser != player else ""])
			_knock_out(loser)


## Un coureur est éliminé. Entre amis, c'est l'arbitre qui fixe sa place.
func _knock_out(r: Racer) -> void:
	if id in ["survie", "arene"] and alive() <= 1:
		return                                   # le dernier debout a gagné, même s'il casse juste après
	if shared != null:
		shared.ask_out(r)
	else:
		knock(r, alive())


func knock(r: Racer, rank: int) -> void:
	r.rank = rank
	r.out = true
	if is_instance_valid(r.car):
		r.car.set_meta("en_vie", false)
	if shared != null and r != player:
		news.emit(("C'est fini pour %s." if id in ["survie", "arene"] else "%s abandonne.") % r.title)
	if r.ai != null:
		r.ai.hold = 9999.0
		if id == "arene":
			r.ai.active = false
			r.car.engine_running = false
	if r == player:
		_end()
	elif alive() == 1 and not player.out and (shared == null or id in ["survie", "arene"]):
		_end()


const SHORT_TROUBLES := {"crevaison": "crevaison", "surchauffe": "durite percée", "fuite": "fuite d'essence"}


func _break_down(r: Racer) -> void:
	var kinds: Array = TROUBLES.keys()
	var kind: String = kinds[randi() % kinds.size()]
	if r.ai == null and (r.trouble != "" or state != "running"):
		return
	if shared != null:
		shared.tell(r, {"panne": kind})
	if r.ai != null:
		r.ai.hold = randf_range(4.0, 7.5) - level * 0.4
		news.emit("%s s'arrête : %s !" % [r.title, SHORT_TROUBLES[kind]])
		return
	r.trouble = kind
	r.repair = 0.0
	Son.play("choc_moyen_0", -4.0)
	news.emit(TROUBLES[kind])
	match kind:
		"crevaison":
			r.car.fade = 0.62
			r.car.flat = 1.0 if randf() < 0.5 else -1.0
		"surchauffe":
			r.car.power_scale = 0.38 * r.power
			r.car.temperature = 122.0


func _repair(delta: float) -> void:
	if player.trouble == "":
		return
	if player.car.linear_velocity.length() < 1.0 and Input.is_action_pressed("interact"):
		player.repair += delta / (3.5 if player.kits > 0 else 9.0)
		if player.repair >= 1.0:
			player.kits = maxi(0, player.kits - 1)
			player.car.fade = 1.0
			player.car.flat = 0.0
			player.car.power_scale = player.power
			player.car.temperature = 88.0
			player.trouble = ""
			Son.play("cliquet", -4.0)
			news.emit("Réparé ! Kits restants : %d." % player.kits)


# --- Arène ---------------------------------------------------------------------------------------------

func _on_hit(kind: String, strength: float, r: Racer) -> void:
	if state != "running" and (shared == null or state != "done"):
		return
	if id == "drift" and r == player and strength > 3.0:
		if combo > 0.0:
			news.emit("Choc ! Série perdue.")
		combo = 0.0
		combo_time = 0.0
	if id != "arene" or r.out:
		return
	r.health -= minf(38.0, (strength - 1.5) * {"front": 2.3, "rear": 1.3, "left": 3.2, "right": 3.2}[kind])
	if r.health <= 0.0:
		r.health = 0.0
		if r == player:
			_tell("usage", "Ta voiture est hors d'usage !")
		elif shared == null:
			news.emit("%s est hors-jeu !" % r.title)
		_knock_out(r)


func _arena(delta: float) -> void:
	var c := world.places.quarry_center
	var p := player.car.global_position
	if Vector2(p.x - c.x, p.z - c.z).length() > 37.0:
		_outside += delta
		off_track = true
		if _outside > 6.0:
			_tell("dehors", "Hors de l'arène trop longtemps : éliminé.")
			_knock_out(player)
			return
	else:
		_outside = 0.0
		off_track = false
	if time > 180.0 and shared != null:
		if shared.referee():
			_call_time()
	elif time > 180.0:
		var list := racers.filter(func(r): return not r.out)
		list.sort_custom(func(a, b): return a.health > b.health)
		for k in range(list.size() - 1, 0, -1):
			list[k].rank = k + 1
			list[k].out = true
		_end()


## Trois minutes : la voiture la moins abîmée gagne.
func _call_time() -> void:
	var list := racers.filter(func(r): return not r.out)
	list.sort_custom(func(a, b): return a.health > b.health)
	for k in range(list.size() - 1, 0, -1):
		shared.declare(list[k])


# --- Drift ----------------------------------------------------------------------------------------------

const DRIFT_TIME := 75.0


func rival_scores() -> Array:
	var k := 1.0 + 0.16 * level
	return [int(1500 * k), int(3200 * k), int(5500 * k)]


func multiplier() -> float:
	return minf(1.0 + floorf(combo_time / 2.0) * 0.5, 5.0)


func _drift(delta: float) -> void:
	if time >= DRIFT_TIME and shared != null:
		# la dernière série compte, puis on attend le score des autres
		if player.done == 0.0:
			_bank()
			player.done = time
			shared.tell(player, {"points": int(player.points), "fini": time})
		if time > DRIFT_TIME + Contest.SETTLE:
			_end()
		return
	var car := player.car
	var v := car.linear_velocity
	v.y = 0.0
	var speed := v.length()
	var f := -car.global_basis.z
	f.y = 0.0
	drift_angle = rad_to_deg(f.normalized().angle_to(v.normalized())) if speed > 4.0 else 0.0
	var p := car.global_position
	off_track = not Rect2(706, -546, 178, 92).has_point(Vector2(p.x, p.z))
	var sliding := speed > 6.5 and drift_angle > 11.0 and drift_angle < 115.0 and not off_track
	if sliding:
		_grace = 1.0
		combo_time += delta
		combo += speed * 3.6 * minf(drift_angle, 65.0) * 0.032 * delta
		for c in _cones:
			c.wait -= delta
			if c.wait <= 0.0 and p.distance_to(c.at) < 5.0:
				c.wait = 5.0
				combo += 150.0
				news.emit("Plots frôlés : +150")
	else:
		_grace -= delta
		if _grace <= 0.0 and combo > 0.0:
			_bank()
	if time >= DRIFT_TIME:
		_bank()
		_end()


func _bank() -> void:
	var gain := combo * multiplier()
	player.points += gain
	if gain > 400.0:
		news.emit("Série encaissée : +%d" % int(gain))
	combo = 0.0
	combo_time = 0.0


# --- Fin -------------------------------------------------------------------------------------------------

## Notes du drift, joueurs et pilotes, de la meilleure à la moins bonne : [nom, points, moi ?, joueur].
func _scores() -> Array:
	var rows: Array = []
	for r in racers:
		rows.append(["Toi" if r == player else r.title, int(r.points), r == player, r.who])
	if shared == null or shared.deal["comble"]:
		var names: Array = [spec.host, "Théo", "Nadia"]
		var scores := rival_scores()
		for i in clampi(4 - rows.size(), 0, 3):
			rows.append([names[i], scores[2 - i], false, 0])
	rows.sort_custom(func(a, b): return a[1] > b[1] or a[1] == b[1] and a[3] < b[3])
	return rows


## Le mieux classé des joueurs ; 0 tant que ce n'est pas joué.
func first_player() -> int:
	for row in table():
		if row[3] > 0:
			var sure := not racing() or racers.any(func(r: Racer) -> bool: return r.who == row[3] and (r.done > 0.0 or r == player))
			return row[3] if sure else 0
	return 0


## Classement du moment : [rang et nom, précision, moi ?, joueur (0 : pilote)].
func table() -> Array:
	var out: Array = []
	if id == "drift":
		var rows := _scores()
		for i in rows.size():
			out.append(["%d.  %s" % [i + 1, rows[i][0]], "%d points" % rows[i][1], rows[i][2], rows[i][3]])
		return out
	var list := standings()
	var standing := list.filter(func(r: Racer) -> bool: return not r.out).size()
	for i in list.size():
		var r: Racer = list[i]
		var info := ""
		if r.done > 0.0:
			info = clock(r.done)
		elif r.out:
			info = "éliminé" if id in ["survie", "arene"] else "abandon"
		elif id in ["survie", "arene"]:
			info = "dernier debout" if standing == 1 else "encore en piste"
		elif shared != null:
			info = "en course"
		else:
			# encore en piste : son temps d'arrivée à cette allure
			info = clock(maxf(time + 0.12 * i, time * goal / maxf(1.0, _exact(r))))
		out.append(["%d.  %s" % [i + 1, "Toi" if r == player else r.title], info, r == player, r.who])
	return out


## Reste-t-il quelqu'un en piste ?
func racing() -> bool:
	if id == "drift":
		return false
	if id in ["survie", "arene"]:
		return alive() > 1
	return racers.any(func(r: Racer) -> bool: return not r.out and r.done == 0.0)


func _end() -> void:
	if state == "done":
		return
	state = "done"
	var rows := table()
	var place := rows.find_custom(func(row: Array) -> bool: return row[2]) + 1
	if shared != null:
		player.car.set_ghost(true)               # ma voiture ne gêne plus ceux qui courent encore
	for r in racers:
		if r.ai == null or shared != null:
			continue                             # entre amis, les pilotes continuent pour ceux qui courent encore
		if id == "arene":
			r.ai.active = false
		else:
			r.ai.max_speed = minf(r.ai.max_speed, 12.0)
	finished.emit({"id": id, "place": place, "won": place == 1, "time": time, "score": int(player.points), "table": rows,
		"prize": int(spec.prizes[mini(place, spec.prizes.size()) - 1])})


static func clock(t: float) -> String:
	return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]


## Texte du panneau de course.
func board() -> String:
	if state == "countdown":
		return spec.title
	if shared != null:
		return _board_together()
	var lines: Array = []
	match id:
		"drift":
			lines.append("%d s" % int(ceilf(maxf(0.0, DRIFT_TIME - time))))
			lines.append("Score  %d" % int(player.points))
			var scores := rival_scores()
			lines.append("À battre : %d · %d · %d" % [scores[0], scores[1], scores[2]])
		"arene":
			lines.append(clock(time))
			for r in racers:
				lines.append("%s  %s" % ["Toi" if r == player else r.title, "KO" if r.out else "%d %%" % ceili(r.health)])
		"survie":
			var passed := racers.size() - alive()
			if passed < gates.size():
				lines.append("Borne %d/%d dans %d m" % [passed + 1, gates.size(), maxi(0, (gates[passed] - player.progress) * 4)])
			lines.append("Position %d/%d" % [position_of_player(), alive()])
			lines.append("Kits de réparation : %d" % player.kits)
		_:
			if laps > 1:
				lines.append("Tour %d/%d" % [lap(), laps])
			else:
				lines.append("Arrivée dans %d m" % maxi(0, (goal - player.progress) * 4))
			lines.append("Position %d/%d" % [position_of_player(), racers.size()])
			lines.append(clock(time))
	return "\n".join(lines)


## Entre amis : le classement avec les noms.
func _board_together() -> String:
	var lines: Array = []
	match id:
		"drift":
			lines.append("%d s" % int(ceilf(maxf(0.0, DRIFT_TIME - time))))
			for row in _scores():
				lines.append("%s  %d" % [row[0], row[1]])
			return "\n".join(lines)
		"arene":
			lines.append(clock(time))
		"survie":
			var passed := racers.size() - alive()
			if passed < gates.size():
				lines.append("Borne %d/%d dans %d m" % [passed + 1, gates.size(), maxi(0, (gates[passed] - player.progress) * 4)])
			lines.append("Kits de réparation : %d" % player.kits)
		_:
			lines.append(("Tour %d/%d      %s" % [lap(), laps, clock(time)]) if laps > 1 else "Arrivée dans %d m" % maxi(0, (goal - player.progress) * 4))
	var list := standings()
	for i in list.size():
		var r: Racer = list[i]
		var tail := ""
		if id == "arene":
			tail = "  KO" if r.out else "  %d %%" % ceili(r.health)
		elif r.out:
			tail = "  sorti"
		elif r.done > 0.0:
			tail = "  arrivé"
		lines.append("%d  %s%s" % [i + 1, "Toi" if r == player else r.title, tail])
	return "\n".join(lines)


## Consigne affichée en bas de l'écran.
func hint() -> String:
	if state != "running":
		return ""
	if off_track:
		return {"drift": "Reviens sur le parking !", "arene": "Reviens dans l'arène !"}.get(id, "Reviens sur la piste !      [%s] te replacer" % Controls.label("reset"))
	if player.trouble != "":
		if player.car.linear_velocity.length() < 1.0:
			return "Garde [%s] appuyé pour réparer   %d %%" % [Controls.label("interact"), int(player.repair * 100)]
		return TROUBLES[player.trouble] + "  Arrête-toi pour réparer."
	if _fill > 0.0:
		return "Plein et pneus en cours…   %d %%" % int(player.energy * 100)
	if id == "endurance" and player.energy < 0.3:
		return "Arrête-toi au Relais 107 pour faire le plein"
	if id == "drift" and combo > 0.0:
		return "%d°      %d × %.1f" % [int(drift_angle), int(combo), multiplier()]
	return ""
