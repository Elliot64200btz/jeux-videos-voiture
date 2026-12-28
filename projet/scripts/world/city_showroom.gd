extends Node3D
## Le hall de la concession de Grandval, à l'ouest du parking Gambetta : vitrines, plateau tournant, accueil, salon.
## Les voitures et la vendeuse sont dans deal/dealership.gd. Positions en altitude réelle.

const Plan := preload("res://scripts/world/city_plan.gd")

const FLOOR := Plan.Y + Plan.TOP + 0.03
const ROOM := Rect2(631.0, 297.0, 32.0, 25.0)      # intérieur vitré (x, z)
const TALL := 5.2
const SHED := 5.0                                  # atelier fermé, derrière le mur de l'accueil
const GATE := 647.0                                # axe de l'entrée, côté parking
const GAP := 1.5
const FRONT := Vector3(GATE, Plan.Y + Plan.TOP, 295.2)
const STAGE := Vector3(640.3, FLOOR + 0.12, 304.4)
const DESK := Vector3(658.6, FLOOR, 303.4)
const MOTOR := Vector3(655.2, FLOOR, 312.6)        # moteur exposé, à côté du poteau
const NEAR := 95.0                                 # au-delà, l'intérieur n'est plus dessiné

var watched: Node3D                                # celui devant qui la porte s'ouvre

var _leaves: Array = []
var _open := 0.0
var _inside: Node3D


func _ready() -> void:
	_shell()
	_furnish()
	_light()


func _shell() -> void:
	var mb := MeshBuilder.new()
	var dark := JobProps.paint(Color(0.040, 0.043, 0.048), 0.35, 0.5)
	var white := JobProps.paint(Color(0.78, 0.78, 0.77), 0.5)
	var ceiling := JobProps.paint(Color(0.72, 0.72, 0.70), 0.9, 0.0, 0.22)
	var grey := JobProps.paint(Color(0.20, 0.21, 0.22), 0.6, 0.2)
	var a := ROOM.position
	var b := ROOM.end
	var mid := ROOM.get_center()
	# toit débordant, bandeau d'enseigne, plafond
	mb.box(dark, Vector3(mid.x, FLOOR + TALL + 0.45, mid.y), Vector3(ROOM.size.x + 2.0, 0.9, ROOM.size.y + 2.0))
	mb.box(grey, Vector3(mid.x, FLOOR + TALL + 0.93, mid.y), Vector3(ROOM.size.x + 1.4, 0.06, ROOM.size.y + 1.4))
	mb.box(ceiling, Vector3(mid.x, FLOOR + TALL - 0.02, mid.y), Vector3(ROOM.size.x, 0.04, ROOM.size.y))
	for k in 3:
		mb.box(grey, Vector3(a.x + 7.0 + k * 8.0, FLOOR + TALL + 1.4, mid.y - 3.0 + k * 3.0), Vector3(2.4, 0.95, 1.6))
	# atelier fermé, avec son rideau de livraison
	var shed := Vector3(b.x + SHED * 0.5, FLOOR + 2.5, mid.y)
	mb.box(grey, shed, Vector3(SHED, 5.06, ROOM.size.y))
	mb.box(dark, shed + Vector3(0, 2.62, 0), Vector3(SHED + 0.3, 0.25, ROOM.size.y + 0.3))
	for k in 14:
		mb.box(white, Vector3(shed.x, FLOOR + 0.12 + k * 0.24, a.y - 0.03), Vector3(3.2, 0.22, 0.06))
	mb.box(dark, Vector3(shed.x, FLOOR + 3.52, a.y - 0.05), Vector3(3.5, 0.18, 0.12))
	# muret, montants et traverses des trois façades vitrées
	for side: Array in [[Vector3(a.x, 0, a.y), Vector3(b.x, 0, a.y), true], [Vector3(a.x, 0, a.y), Vector3(a.x, 0, b.y), false], [Vector3(a.x, 0, b.y), Vector3(b.x, 0, b.y), false]]:
		var from: Vector3 = side[0]
		var way: Vector3 = side[1] - from
		var yaw := atan2(-way.z, way.x)
		var n := int(round(way.length() / 2.0))
		for k in n + 1:
			var p := from + way * (float(k) / n)
			if side[2] and absf(p.x - GATE) < 0.5:
				continue
			mb.box(dark, p + Vector3(0, FLOOR + TALL * 0.5, 0), Vector3(0.07, TALL, 0.16), yaw)
		for run: Vector2 in ([Vector2(0, GATE - GAP * 0.5 - a.x), Vector2(GATE + GAP * 0.5 - a.x, way.length())] if side[2] else [Vector2(0, way.length())]):
			var m := from + way.normalized() * (run.x + run.y) * 0.5
			mb.box(dark, m + Vector3(0, FLOOR + 0.08, 0), Vector3(run.y - run.x, 0.20, 0.18), yaw)
			mb.box(_pane(), m + Vector3(0, FLOOR + TALL * 0.5, 0), Vector3(run.y - run.x, TALL, 0.02), yaw)
			JobProps.solid(self, m + Vector3(0, FLOOR + TALL * 0.5, 0), Vector3(run.y - run.x, TALL, 0.16), yaw)
		mb.box(dark, from + way * 0.5 + Vector3(0, FLOOR + 3.0, 0), Vector3(way.length(), 0.08, 0.12), yaw)
	# l'entrée
	mb.box(_pane(), Vector3(GATE, FLOOR + 4.1, a.y), Vector3(GAP, 2.2, 0.02))
	for x: float in [-1.0, 1.0]:
		mb.box(dark, Vector3(GATE + x * (GAP * 0.5 + 0.03), FLOOR + 1.5, a.y), Vector3(0.09, 3.0, 0.2))
	mb.box(grey, Vector3(GATE, Plan.Y + Plan.TOP + 0.012, a.y - 1.3), Vector3(3.0, 0.02, 2.0))
	mb.commit(self)
	JobProps.solid(self, Vector3(mid.x, FLOOR + TALL + 0.5, mid.y), Vector3(ROOM.size.x + 2.0, 1.0, ROOM.size.y + 2.0))
	JobProps.solid(self, shed, Vector3(SHED, 5.06, ROOM.size.y))
	JobProps.solid(self, Vector3(mid.x, FLOOR - 0.5, mid.y), Vector3(ROOM.size.x, 1.0, ROOM.size.y))
	for side: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		var panel := MeshBuilder.new()
		panel.box(_pane(), Vector3(0, 1.48, 0), Vector3(GAP * 0.5 - 0.02, 2.96, 0.02))
		for x: float in [-1.0, 1.0]:
			panel.box(dark, Vector3(x * (GAP * 0.25 - 0.02), 1.48, 0), Vector3(0.04, 2.96, 0.05))
		panel.commit(leaf)
		leaf.set_meta("side", side)
		add_child(leaf)
		_leaves.append(leaf)
	_slide()
	var sign_ := Color(0.95, 0.96, 0.98)
	JobProps.text(self, "GRANDVAL AUTOMOBILES", Vector3(mid.x, FLOOR + TALL + 0.45, a.y - 1.02), 0.0, 0.72, sign_, 220.0, "large").shaded = false
	JobProps.text(self, "GRANDVAL AUTOMOBILES", Vector3(mid.x, FLOOR + TALL + 0.45, b.y + 1.02), PI, 0.72, sign_, 220.0, "large").shaded = false
	JobProps.text(self, "GRANDVAL AUTOMOBILES", Vector3(a.x - 1.02, FLOOR + TALL + 0.45, mid.y), PI / 2, 0.66, sign_, 220.0, "large").shaded = false
	JobProps.text(self, "LIVRAISON", Vector3(shed.x, FLOOR + 3.95, a.y - 0.04), 0.0, 0.34, sign_, 60.0, "large")
	JobProps.text(self, "neuf   ·   essai   ·   reprise", Vector3(GATE, FLOOR + 3.18, a.y - 0.10), 0.0, 0.17, sign_, 45.0, "large")


static func _pane() -> StandardMaterial3D:
	var m := JobProps.paint(Color(0.70, 0.80, 0.82, 0.13), 0.04)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic_specular = 0.7
	return m


func _furnish() -> void:
	_inside = Node3D.new()
	add_child(_inside)
	var mb := MeshBuilder.new()
	var a := ROOM.position
	var b := ROOM.end
	var tile := JobProps.paint(Color(0.50, 0.50, 0.49), 0.14)
	var joint := JobProps.paint(Color(0.38, 0.38, 0.38), 0.5)
	var white := JobProps.paint(Color(0.80, 0.80, 0.79), 0.35)
	var wood := JobProps.paint(Color(0.30, 0.18, 0.095), 0.5)
	var slate := JobProps.paint(Color(0.085, 0.092, 0.10), 0.6)
	var steel := JobProps.paint(Color(0.55, 0.56, 0.58), 0.25, 0.9)
	var glow := JobProps.paint(Color(1.0, 0.97, 0.92), 0.5, 0.0, 2.2)
	var red := JobProps.paint(Color(0.50, 0.03, 0.02), 0.4)
	mb.box(tile, Vector3(ROOM.get_center().x, FLOOR - 0.01, ROOM.get_center().y), Vector3(ROOM.size.x, 0.02, ROOM.size.y))
	for k in range(1, 16):
		mb.box(joint, Vector3(a.x + k * 2.0, FLOOR, ROOM.get_center().y), Vector3(0.012, 0.006, ROOM.size.y))
	for k in range(1, 13):
		mb.box(joint, Vector3(ROOM.get_center().x, FLOOR, a.y + k * 2.0), Vector3(ROOM.size.x, 0.006, 0.012))
	# rampes de lumière et poteaux ronds
	for x: float in [636.0, 644.5, 653.0]:
		for z: float in [303.0, 309.5, 316.0]:
			mb.box(slate, Vector3(x, FLOOR + TALL - 0.09, z), Vector3(4.4, 0.10, 0.20))
			mb.box(glow, Vector3(x, FLOOR + TALL - 0.15, z), Vector3(4.2, 0.03, 0.13))
	for p: Vector2 in [Vector2(645.4, 309.5), Vector2(655.0, 309.5)]:
		mb.cylinder(white, Vector3(p.x, FLOOR, p.y), 0.19, TALL, 20)
		JobProps.solid(self, Vector3(p.x, FLOOR + 1.5, p.y), Vector3(0.36, 3.0, 0.36))
	# plateau d'exposition
	mb.cylinder(slate, Vector3(STAGE.x, FLOOR, STAGE.z), 2.95, 0.12, 48)
	mb.cylinder(steel, Vector3(STAGE.x, FLOOR, STAGE.z), 3.0, 0.05, 48)
	# mur de l'accueil : bois, marques, étagère de jantes
	mb.box(wood, Vector3(b.x - 0.06, FLOOR + TALL * 0.5, a.y + 6.4), Vector3(0.12, TALL, 12.8))
	mb.box(white, Vector3(b.x - 0.05, FLOOR + TALL * 0.5, b.y - 6.1), Vector3(0.10, TALL, 12.2))
	for k in 25:
		mb.box(slate, Vector3(b.x - 0.13, FLOOR + TALL * 0.5, a.y + 0.3 + k * 0.51), Vector3(0.03, TALL, 0.03))
	# comptoir, écran, chaises
	mb.box(white, DESK + Vector3(0, 0.52, 0), Vector3(0.75, 1.04, 3.2))
	mb.box(wood, DESK + Vector3(-0.05, 1.06, 0), Vector3(0.95, 0.05, 3.4))
	mb.box(red, DESK + Vector3(-0.39, 0.86, 0), Vector3(0.02, 0.06, 3.2))
	mb.box(slate, DESK + Vector3(0.10, 1.32, 0.85), Vector3(0.03, 0.34, 0.56), 0.12)
	mb.box(steel, DESK + Vector3(0.12, 1.12, 0.85), Vector3(0.05, 0.12, 0.05))
	JobProps.solid(self, DESK + Vector3(0, 0.55, 0), Vector3(0.95, 1.1, 3.4))
	# socle du moteur exposé, présentoir de jantes
	mb.box(slate, MOTOR + Vector3(0, 0.22, 0), Vector3(1.3, 0.44, 1.3))
	mb.box(steel, MOTOR + Vector3(0, 0.45, 0), Vector3(1.34, 0.02, 1.34))
	JobProps.solid(self, MOTOR + Vector3(0, 0.6, 0), Vector3(1.4, 1.2, 1.4))
	for y: float in [1.05, 1.95]:
		mb.box(steel, Vector3(b.x - 0.13, FLOOR + y, 311.4), Vector3(0.05, 0.03, 3.6))
	# salon : tapis, table basse
	mb.box(slate, Vector3(658.8, FLOOR + 0.008, 317.0), Vector3(4.6, 0.016, 4.4))
	mb.box(wood, Vector3(658.8, FLOOR + 0.40, 317.0), Vector3(1.1, 0.05, 0.7))
	for x: float in [-0.45, 0.45]:
		mb.box(steel, Vector3(658.8 + x, FLOOR + 0.19, 317.0), Vector3(0.04, 0.38, 0.5))
	mb.box(slate, Vector3(b.x - 0.14, FLOOR + 1.75, 317.0), Vector3(0.06, 1.3, 2.3))
	mb.commit(_inside)
	for m: MeshInstance3D in _inside.get_children():
		m.visibility_range_end = NEAR
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for spot: Array in [["canape", Vector3(658.8, FLOOR, 319.2), 0.0], ["canape", Vector3(656.2, FLOOR, 317.0), -PI / 2], ["plante", Vector3(661.9, FLOOR, 320.8), 0.4], ["plante", Vector3(632.2, FLOOR, 320.9), 1.9],
			["plante", Vector3(661.9, FLOOR, 298.2), 2.6], ["plante", Vector3(649.4, FLOOR, 298.0), 0.9], ["chaise", Vector3(657.2, FLOOR, 302.4), -PI / 2], ["chaise", Vector3(657.2, FLOOR, 304.2), -PI / 2 - 0.3]]:
		JobProps.put(_inside, spot[0], spot[1], spot[2], 60.0)
	JobProps.solid(self, Vector3(658.8, FLOOR + 0.4, 319.2), Vector3(2.0, 0.8, 0.9))
	JobProps.solid(self, Vector3(656.2, FLOOR + 0.4, 317.0), Vector3(0.9, 0.8, 2.0))
	var k := 0
	for style: String in ["cinq", "batons", "etoile", "nid", "turbine", "enjoliveur"]:
		var rim := MeshInstance3D.new()
		rim.mesh = CarModel.rim_mesh(style)
		rim.scale = Vector3(0.20, 0.23, 0.23)
		rim.material_override = JobProps.paint([Color(0.62, 0.63, 0.66), Color(0.05, 0.05, 0.055), Color(0.36, 0.22, 0.12)][k % 3], 0.28, 0.85)
		rim.visibility_range_end = 40.0
		rim.layers = 2
		_inside.add_child(rim)
		rim.position = Vector3(b.x - 0.22, FLOOR + 1.35 + 0.9 * (k / 3), 310.2 + 1.2 * (k % 3))
		rim.rotation.y = PI
		k += 1
	var letters := Color(0.94, 0.93, 0.90)
	JobProps.text(_inside, "LORIVAL", Vector3(b.x - 0.17, FLOOR + 3.7, a.y + 4.0), PI / 2, 0.62, letters, 60.0, "large")
	JobProps.text(_inside, "TOKARA", Vector3(b.x - 0.17, FLOOR + 3.7, a.y + 9.0), PI / 2, 0.62, letters, 60.0, "large")
	JobProps.text(_inside, "Accueil", Vector3(b.x - 0.17, FLOOR + 2.7, DESK.z), PI / 2, 0.30, letters, 40.0, "large")
	JobProps.text(_inside, "La Raiju GT-Quatre.\nTrois cylindres, 261 chevaux.", Vector3(b.x - 0.18, FLOOR + 1.75, 317.0), PI / 2, 0.12, letters, 40.0, "large").shaded = false


func _light() -> void:
	for p: Vector2 in [Vector2(639.0, 309.5), Vector2(654.5, 309.5)]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(p.x, FLOOR + 4.3, p.y)
		lamp.omni_range = 15.0
		lamp.omni_attenuation = 0.8
		lamp.light_energy = 1.5
		lamp.light_color = Color(1.0, 0.97, 0.92)
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 90.0
		lamp.distance_fade_length = 40.0
		add_child(lamp)
	var probe := ReflectionProbe.new()
	probe.position = Vector3(ROOM.get_center().x, FLOOR + 2.4, ROOM.get_center().y)
	probe.size = Vector3(ROOM.size.x + 0.6, TALL + 0.4, ROOM.size.y + 0.6)
	probe.origin_offset = Vector3(0, -0.6, 0)
	probe.box_projection = true
	probe.interior = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.70, 0.70, 0.70)
	probe.ambient_color_energy = 0.9
	probe.cull_mask = 1
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.blend_distance = 0.6
	probe.max_distance = 160.0
	add_child(probe)


## Les portes vitrées glissent dès qu'on approche.
func _process(delta: float) -> void:
	if watched == null or not is_instance_valid(watched):
		return
	var p := watched.global_position
	var wanted := 1.0 if Vector2(p.x - GATE, p.z - ROOM.position.y).length() < 3.2 and absf(p.y - FLOOR) < 3.0 else 0.0
	if absf(_open - wanted) < 0.001:
		return
	_open = move_toward(_open, wanted, delta * 2.2)
	_slide()


func _slide() -> void:
	for leaf: Node3D in _leaves:
		var side: float = leaf.get_meta("side")
		leaf.position = Vector3(GATE + side * GAP * (0.25 + 0.46 * _open), FLOOR, ROOM.position.y + 0.07)
