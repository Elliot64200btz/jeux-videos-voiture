extends Node3D
## L'impasse des Tilleuls : huit maisons avec leur garage, une par joueur. Les murs sont posés par le village
## (build, un seul maillage pour tous) ; ce fichier garde les portes de garage, l'intérieur de MA maison et son nom.
##
## Repère d'une parcelle : l'origine au pied de la façade, +Z vers la rue, comme les autres maisons du village.

const STREET := "impasse des Tilleuls"
const ROAD_Z := -53.0
const ROAD := 5.6
const ENDS := [-107.0, -11.0]                    # bouts de l'impasse, d'ouest en est
const ZONE := Rect2(-109, -72.5, 97, 39.5)       # ni arbre ni buisson semé au hasard ici
const COUNT := 8
const HOUSE := Vector3(-2.1, 0.0, -4.0)          # centre de la maison
const HOUSE_SIZE := Vector2(8.6, 8.0)
const GARAGE := Vector3(4.45, 0.0, -4.3)         # centre du garage
const GARAGE_SIZE := Vector2(4.4, 7.2)
const GATE := Vector2(3.1, 2.3)                  # largeur et hauteur de l'ouverture
const TOP := 2.85                                # haut des murs du garage
const LOOKS := [["plaster_cream", "shutter_blue", 2], ["stone", "shutter_red", 1], ["plaster_pink", "shutter_green", 2], ["plaster_white", "shutter_grey", 1],
	["plaster_ochre", "shutter_green", 1], ["plaster_white", "shutter_blue", 2], ["stone", "shutter_grey", 2], ["plaster_cream", "shutter_red", 1]]
const DOORS := [Color(0.20, 0.30, 0.40), Color(0.36, 0.12, 0.09), Color(0.16, 0.28, 0.20), Color(0.52, 0.54, 0.54),
	Color(0.18, 0.30, 0.21), Color(0.24, 0.34, 0.46), Color(0.50, 0.51, 0.50), Color(0.38, 0.15, 0.12)]

var mine := -1                                   # ma maison
var world: Node3D

var _gates: Array = []                           # [pivot, obstacle, ouverture de 0 à 1]
var _wanted := {}                                # portes à garder ouvertes : numéro -> vrai
var _inside: Node3D
var _name: Label3D
var _lamp: OmniLight3D
var _tiles: Material
var _neighbours: Array = []


# --- Où est quoi ? ----------------------------------------------------------------------------------------------

## Repère de la parcelle : les quatre premières au nord de l'impasse, les autres en face.
static func plot(i: int) -> Transform3D:
	var x := -100.0 + 14.0 * (i % 4)
	return Transform3D(Basis(), Vector3(x, 0, -63.4)) if i < 4 else Transform3D(Basis(Vector3.UP, PI), Vector3(x + 0.6, 0, -42.6))


## La voiture rangée dans le garage, le nez vers le fond.
static func bay(i: int) -> Transform3D:
	return plot(i) * Transform3D(Basis(), Vector3(GARAGE.x, 0.10, -4.0))


## Une voiture devant la porte du garage.
static func drive(i: int) -> Transform3D:
	return plot(i) * Transform3D(Basis(), Vector3(GARAGE.x, 0.10, 3.4))


## Devant la porte de la maison.
static func doorstep(i: int) -> Vector3:
	return plot(i) * Vector3(HOUSE.x, 0.06, 0.85)


## Dans mon garage ou devant : [position dans le repère de la parcelle] est-elle chez moi ?
static func inside(i: int, p: Vector3) -> bool:
	if i < 0:
		return false
	var at := plot(i).affine_inverse() * p
	return absf(at.x - GARAGE.x) < GARAGE_SIZE.x * 0.5 and at.z < -0.4 and at.z > -8.0 and absf(at.y) < 3.0


static func around(i: int, p: Vector3) -> bool:
	if i < 0:
		return false
	var at := plot(i).affine_inverse() * p
	return at.x > -6.8 and at.x < 7.0 and at.z > -8.4 and at.z < 7.6 and absf(at.y) < 3.0


static func address(i: int) -> String:
	return "%d, %s" % [number(i), STREET]


## Pairs d'un côté, impairs de l'autre, comme dans toutes les rues de France.
static func number(i: int) -> int:
	return (i % 4) * 2 + (1 if i < 4 else 2)


# --- Construction (appelée par le village) -----------------------------------------------------------------------

func build(village: Node3D) -> void:
	world = village
	var mb: MeshBuilder = world._mb
	var mats: Dictionary = world._mats
	_tiles = world._wall("roof", 0.3, Color(0.60, 0.78, 0.92), 0.8, 0.9)
	world._street(Vector3(ENDS[0], 0, ROAD_Z), Vector3(ENDS[1], 0, ROAD_Z), ROAD, 0.022, false)
	for i in COUNT:
		var p := plot(i)
		var yaw := p.basis.get_euler().y
		var look: Array = LOOKS[i]
		world._house(p * HOUSE, HOUSE_SIZE.x, HOUSE_SIZE.y, look[2], yaw, look[0], look[1])
		_garage(i, p, yaw, look[0], mb, mats)
		_yard(i, p, yaw, mb, mats)
		_gate(i, p)
	# le bout de l'impasse et son entrée
	world.scenery.hedge(Vector3(-108.2, 0, -57.5), Vector3(-108.2, 0, -48.6))
	for spot: Vector3 in [Vector3(-42, 0, -58.8), Vector3(-34, 0, -58.4), Vector3(-41, 0, -46.4), Vector3(-32, 0, -46.4), Vector3(-23, 0, -46.4)]:
		world.scenery.tree("tree_b", spot, 0.85)
	_plaque(mb, mats)
	for spot: Array in [[Vector3(-93.0, 0, -49.6), PI], [Vector3(-65.0, 0, -49.6), PI], [Vector3(-36.5, 0, -49.6), PI]]:
		world._lamp_post(spot[0], spot[1])


func _garage(_i: int, p: Transform3D, yaw: float, wall: String, mb: MeshBuilder, mats: Dictionary) -> void:
	var w := GARAGE_SIZE.x
	var d := GARAGE_SIZE.y
	var thick := 0.18
	var at := func(x: float, y: float, z: float) -> Vector3: return p * (GARAGE + Vector3(x, y, z))
	var front := d * 0.5 - thick * 0.5
	var pier := (w - GATE.x) * 0.5
	world._block(wall, at.call(-w * 0.5 + thick * 0.5, TOP * 0.5, 0), Vector3(thick, TOP, d), yaw)
	world._block(wall, at.call(w * 0.5 - thick * 0.5, TOP * 0.5, 0), Vector3(thick, TOP, d), yaw)
	world._block(wall, at.call(0, TOP * 0.5, -front), Vector3(w - thick * 2.0, TOP, thick), yaw)
	for side: float in [-1.0, 1.0]:
		world._block(wall, at.call(side * (w * 0.5 - pier * 0.5), TOP * 0.5, front), Vector3(pier, TOP, thick), yaw)
	world._block(wall, at.call(0, (GATE.y + TOP) * 0.5, front), Vector3(GATE.x, TOP - GATE.y, thick), yaw, false)
	# encadrement de bois autour de la porte
	for side: float in [-1.0, 1.0]:
		mb.box(mats["frame"], at.call(side * (GATE.x * 0.5 - 0.04), GATE.y * 0.5, front + 0.07), Vector3(0.08, GATE.y, 0.12), yaw)
	mb.box(mats["frame"], at.call(0, GATE.y - 0.03, front + 0.07), Vector3(GATE.x, 0.08, 0.12), yaw)
	mb.box(mats["ceiling"], at.call(0, TOP - 0.03, 0), Vector3(w - thick, 0.05, d - thick), yaw)
	# le toit : faîtage dans la longueur, pignon sur la rue
	mb.gable_roof(_tiles, mats[wall], at.call(0, TOP, 0), d, w, 0.95, yaw + PI / 2)
	var c: Vector3 = p * GARAGE
	var half := Vector2(w, d) * 0.5
	world._slab("concrete", c.x - half.x + 0.05, c.x + half.x - 0.05, c.z - half.y + 0.05, c.z + half.y - 0.02, 0.055)


func _yard(i: int, p: Transform3D, yaw: float, mb: MeshBuilder, mats: Dictionary) -> void:
	# l'allée de la voiture, celle de la porte
	var quad := func(mat: String, x0: float, x1: float, z0: float, z1: float, y: float) -> void:
		var a := p * Vector3(x0, 0, z0)
		var b := p * Vector3(x1, 0, z1)
		world._slab(mat, minf(a.x, b.x), maxf(a.x, b.x), minf(a.z, b.z), maxf(a.z, b.z), y)
	var deep := absf((p.origin.z - ROAD_Z)) - ROAD * 0.5 + 0.25
	quad.call("concrete", GARAGE.x - 1.75, GARAGE.x + 1.75, GARAGE.z + GARAGE_SIZE.y * 0.5 - 0.1, deep, 0.032)
	quad.call("sidewalk", HOUSE.x - 0.75, HOUSE.x + 0.75, 0.0, deep, 0.030)
	# muret et haie sur la rue, haie entre voisins
	for run: Array in [[-6.3, HOUSE.x - 1.0], [HOUSE.x + 1.0, GARAGE.x - 2.0]]:
		world.scenery.hedge(p * Vector3(run[0], 0, deep - 0.9), p * Vector3(run[1], 0, deep - 0.9), 0.8)
	world.scenery.hedge(p * Vector3(-6.75, 0, -0.4), p * Vector3(-6.75, 0, deep - 1.2), 0.9)
	for spot: Vector2 in [Vector2(-5.6, 0.7), Vector2(-4.3, 0.6), Vector2(0.1, 0.6), Vector2(1.6, 0.8), Vector2(-5.4, 3.6), Vector2(1.3, 3.9)]:
		world._shrub(p * Vector3(spot.x, 0, spot.y), 0.5 + fposmod(spot.x * 7.3 + i * 0.37, 0.35))
	# boîte aux lettres
	var box := p * Vector3(HOUSE.x + 1.25, 0, deep - 0.35)
	mb.box(mats["steel"], box + Vector3(0, 0.45, 0), Vector3(0.06, 0.9, 0.06), yaw)
	mb.box(mats[LOOKS[i][1]], box + Vector3(0, 1.02, 0), Vector3(0.34, 0.26, 0.40), yaw)
	world._solid_box(box + Vector3(0, 0.6, 0), Vector3(0.3, 1.2, 0.3), yaw)
	JobProps.text(self, str(number(i)), p * Vector3(HOUSE.x + 0.95, 1.72, 0.03), yaw + PI, 0.17, Color(0.95, 0.96, 0.97), 34.0, "large")
	mb.box(mats["blue"], p * Vector3(HOUSE.x + 0.95, 1.72, 0.012), Vector3(0.25, 0.20, 0.02), yaw)


## Porte basculante : elle se lève et se range sous le plafond.
func _gate(i: int, p: Transform3D) -> void:
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.transform = p * Transform3D(Basis(), Vector3(GARAGE.x, 0, GARAGE.z + GARAGE_SIZE.y * 0.5 - 0.10))
	var leaf := Node3D.new()
	pivot.add_child(leaf)
	var paint := JobProps.paint(DOORS[i], 0.55)
	var dark := JobProps.paint(Color(0.03, 0.03, 0.03), 0.6)
	var mb := MeshBuilder.new()
	var w := GATE.x - 0.14
	var h := GATE.y - 0.08
	mb.box(paint, Vector3(0, h * 0.5 + 0.06, 0), Vector3(w, h, 0.035))
	for k in 14:                                  # lames verticales
		mb.box(paint, Vector3(-w * 0.5 + w * (k + 0.5) / 14.0, h * 0.5 + 0.06, 0.024), Vector3(w / 14.0 - 0.022, h - 0.10, 0.016))
	mb.box(dark, Vector3(0, 1.02, 0.045), Vector3(0.16, 0.05, 0.035))
	mb.commit(leaf)
	for m: MeshInstance3D in leaf.get_children():
		m.visibility_range_end = 170.0
	var body := JobProps.solid(pivot, Vector3(0, h * 0.5, 0), Vector3(w, h, 0.08))
	_gates.append([leaf, body, 0.0])


func _plaque(mb: MeshBuilder, mats: Dictionary) -> void:
	var at := Vector3(-14.6, 0, -57.2)
	for x: float in [-0.75, 0.75]:
		mb.cylinder(mats["steel"], at + Vector3(0, 0, x), 0.03, 1.25, 8)
	mb.box(mats["blue"], at + Vector3(0, 1.1, 0), Vector3(0.03, 0.36, 1.75))
	JobProps.text(self, "Impasse des Tilleuls", at + Vector3(0.022, 1.1, 0), PI / 2 + PI, 0.15, Color(0.95, 0.96, 0.97), 60.0, "large")
	world._solid_box(at + Vector3(0, 0.6, 0), Vector3(0.1, 1.2, 1.8))


# --- Ma maison ---------------------------------------------------------------------------------------------------

## Cette maison devient la mienne : mon nom sur la boîte, le garage aménagé.
func settle(i: int, title := "") -> void:
	if i != mine:
		mine = i
		if _inside != null:
			_inside.queue_free()
			_inside = null
		if i >= 0:
			_furnish(i)
	if _name != null:
		_name.text = title.left(14) if title != "" else "Chez moi"


func _furnish(i: int) -> void:
	_inside = Node3D.new()
	add_child(_inside)
	_inside.transform = plot(i) * Transform3D(Basis(), GARAGE)
	var mats: Dictionary = world._mats
	var half := GARAGE_SIZE * 0.5 - Vector2(0.18, 0.18)
	var mb := MeshBuilder.new()
	# établi au fond, étagère à droite, panneau d'outils
	mb.box(mats["wood"], Vector3(0.55, 0.92, -half.y + 0.24), Vector3(2.5, 0.07, 0.46))
	for x: float in [-0.62, 1.72]:
		mb.box(mats["wood"], Vector3(x, 0.47, -half.y + 0.24), Vector3(0.08, 0.86, 0.40))
	mb.box(mats["wood"], Vector3(0.55, 0.28, -half.y + 0.24), Vector3(2.3, 0.04, 0.40))
	mb.box(mats["wood"], Vector3(0.55, 1.62, -half.y + 0.025), Vector3(2.2, 0.95, 0.03))
	for k in 7:                                   # clés plates, de la plus grande à la plus petite
		var long := 0.34 - k * 0.028
		mb.box(mats["steel"], Vector3(-0.32 + k * 0.13, 1.92 - long * 0.5, -half.y + 0.05), Vector3(0.028, long, 0.012))
		mb.box(mats["steel"], Vector3(-0.32 + k * 0.13, 1.92, -half.y + 0.05), Vector3(0.058, 0.05, 0.014))
	mb.box(mats["steel"], Vector3(1.10, 1.74, -half.y + 0.05), Vector3(0.05, 0.30, 0.02))
	mb.box(mats["red"], Vector3(1.10, 1.52, -half.y + 0.05), Vector3(0.05, 0.16, 0.03))
	mb.box(mats["wood"], Vector3(1.40, 1.68, -half.y + 0.05), Vector3(0.035, 0.34, 0.03))
	mb.box(mats["black"], Vector3(1.40, 1.88, -half.y + 0.055), Vector3(0.14, 0.05, 0.05))
	# boîtes et bidons sous l'établi
	for spec: Array in [["red", -0.30, 0.22, 0.30], ["yellow", 0.10, 0.18, 0.26], ["blue", 0.62, 0.30, 0.20], ["steel", 1.20, 0.34, 0.24]]:
		mb.box(mats[spec[0]], Vector3(spec[1], 0.30 + spec[3] * 0.5, -half.y + 0.24), Vector3(spec[2], spec[3], 0.24))
	# tube au plafond
	mb.box(mats["neon"], Vector3(0, TOP - 0.10, -0.4), Vector3(0.10, 0.05, 1.3))
	mb.commit(_inside)
	for m: MeshInstance3D in _inside.get_children():
		m.visibility_range_end = 60.0
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lamp = OmniLight3D.new()
	_lamp.position = Vector3(0, TOP - 0.55, -0.4)
	_lamp.omni_range = 5.5
	_lamp.light_energy = 1.1
	_lamp.light_color = Color(0.95, 0.97, 1.0)
	_lamp.visible = false
	_inside.add_child(_lamp)
	var basis_ := _inside.global_transform
	for thing: Array in [["old_tyre", Vector3(-half.x + 0.36, 0.09, -half.y + 0.40), 0.4, Vector3(PI / 2, 0, 0)], ["old_tyre", Vector3(-half.x + 0.38, 0.27, -half.y + 0.42), 1.7, Vector3(PI / 2, 0, 0)],
			["old_tyre", Vector3(-half.x + 0.36, 0.45, -half.y + 0.40), 2.9, Vector3(PI / 2, 0, 0)], ["metal_jerrycan_green", Vector3(-half.x + 0.95, 0.055, -half.y + 0.24), 0.3, Vector3.ZERO],
			["bench_vice_01", Vector3(1.45, 0.955, -half.y + 0.26), PI, Vector3.ZERO]]:
		var prop: Node3D = world.scenery.prop(thing[0], Vector3.ZERO, thing[2], thing[3], 1.0)
		prop.reparent(_inside, false)
		prop.position = thing[1]
		for m: MeshInstance3D in prop.find_children("*", "MeshInstance3D", true, false):
			m.visibility_range_end = 26.0
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bench := JobProps.solid(_inside, Vector3(0.55, 0.47, -half.y + 0.24), Vector3(2.5, 0.94, 0.48))
	bench.name = "Etabli"
	var p := plot(i)
	_name = JobProps.text(_inside, "Chez moi", basis_.affine_inverse() * (p * _box_front(p)), PI, 0.055, Color(0.96, 0.95, 0.90), 12.0, "large")


## Une voiture sous la porte ? Elle ne doit pas se refermer dessus.
static func under_gate(i: int, p: Vector3, half: float) -> bool:
	var at := plot(i).affine_inverse() * p
	return absf(at.x - GARAGE.x) < 2.2 and absf(at.z + 0.75) < half + 0.35


## Les noms des amis sur leur boîte aux lettres : maison -> nom.
func name_neighbours(names: Dictionary) -> void:
	for l: Node in _neighbours:
		l.queue_free()
	_neighbours.clear()
	for i: int in names:
		if i != mine:
			var p := plot(i)
			_neighbours.append(JobProps.text(self, str(names[i]).left(14), p * _box_front(p), p.basis.get_euler().y + PI, 0.055, Color(0.96, 0.95, 0.90), 12.0, "large"))


static func _box_front(p: Transform3D) -> Vector3:
	return Vector3(HOUSE.x + 1.25, 1.05, absf(p.origin.z - ROAD_Z) - ROAD * 0.5 + 0.25 - 0.14)


## Portes à garder ouvertes, toutes à la fois.
func hold(wanted: Dictionary) -> void:
	_wanted = wanted


## Garde ma porte ouverte (le joueur est tout près) ou la laisse redescendre.
func hold_open(i: int, on: bool) -> void:
	_wanted[i] = on


func is_open(i: int) -> bool:
	return i >= 0 and float(_gates[i][2]) > 0.9


func _process(delta: float) -> void:
	for i in _gates.size():
		var g: Array = _gates[i]
		var goal := 1.0 if _wanted.get(i, false) else 0.0
		if g[2] == goal:
			continue
		if (g[2] == 0.0 or g[2] == 1.0):
			Son.play_at("porte_ouvre" if goal > 0.0 else "porte_ferme", (g[0] as Node3D).global_position + Vector3.UP, -4.0, 0.7)
		g[2] = move_toward(g[2], goal, delta / 1.5)
		var t := smoothstep(0.0, 1.0, float(g[2]))
		var leaf: Node3D = g[0]
		# le haut recule sur son rail pendant que le bas monte
		leaf.transform = Transform3D(Basis(Vector3.RIGHT, t * PI * 0.5), Vector3(0, t * (GATE.y + 0.02), t * -GATE.y - t * 0.05))
		(g[1] as StaticBody3D).collision_layer = 0 if g[2] > 0.15 else 1
		if i == mine and _lamp != null:
			_lamp.visible = g[2] > 0.05
