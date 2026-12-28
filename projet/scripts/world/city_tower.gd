extends Node3D
## Le belvédère de la tour Horizon : l'entrée sur l'avenue, l'ascenseur, la terrasse à 170 mètres et ses longues-vues.

const Plan := preload("res://scripts/world/city_plan.gd")

const PRICE := 5
const MIDDLE := Vector2(476.0, 165.5)      # axe de la tour (city_block.gd, « tours_a »)
const HALF := Vector2(15.5, 14.5)          # le dernier retrait, dont le toit porte la terrasse
const CUT := 4.0
const CORE := Vector2(11.0, 10.0)          # les cinq derniers étages, au milieu de la terrasse
const DECK := 169.62                       # au-dessus de la chaussée
const DOOR := Vector3(476.0, Plan.Y + Plan.TOP, 190.6)
const TOP := Vector3(476.0, Plan.Y + DECK, 177.6)
const ZOOM := 7.0

var game: Node                             # donné par main.gd
var looking := false                       # l'œil dans une longue-vue

var _glasses: Array = []                   # longues-vues : [position, cap]
var _riding := false
var _view := 0


func _ready() -> void:
	_entrance()
	_terrace()


func _holder(far: float) -> Node3D:
	var n := Node3D.new()
	n.set_meta("loin", far)
	add_child(n)
	return n


func _show(mb: MeshBuilder, holder: Node3D) -> void:
	mb.commit(holder)
	for m: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_end = holder.get_meta("loin")


func _entrance() -> void:
	var mb := MeshBuilder.new()
	var dark := JobProps.paint(Color(0.045, 0.047, 0.05), 0.35, 0.6)
	var brass := JobProps.paint(Color(0.62, 0.46, 0.20), 0.3, 0.9)
	var light := JobProps.paint(Color(1.0, 0.90, 0.74), 0.5, 0.0, 1.6)
	var at := Vector3(MIDDLE.x, Plan.Y + Plan.TOP, 189.0)
	for x: float in [-2.45, 2.45]:
		mb.box(dark, at + Vector3(x, 1.9, 0.18), Vector3(0.42, 3.8, 0.55))
	mb.box(dark, at + Vector3(0, 3.62, 0.18), Vector3(5.3, 0.5, 0.55))
	mb.box(dark, at + Vector3(0, 4.0, 1.15), Vector3(6.4, 0.26, 2.5))
	mb.box(light, at + Vector3(0, 3.862, 1.15), Vector3(5.6, 0.02, 1.7))
	var glass := JobProps.paint(Color(0.10, 0.12, 0.13), 0.06, 0.35)
	for x: float in [-1.12, 1.12]:
		mb.box(glass, at + Vector3(x, 1.68, 0.10), Vector3(2.2, 3.36, 0.06))
		mb.box(brass, at + Vector3(x * 0.16, 1.15, 0.20), Vector3(0.035, 1.3, 0.05))
	mb.box(dark, at + Vector3(0, 1.68, 0.12), Vector3(0.06, 3.36, 0.08))
	var h := _holder(150.0)
	_show(mb, h)
	JobProps.text(h, "HORIZON", at + Vector3(0, 4.44, 2.36), PI, 0.62, Color(1.0, 0.95, 0.84), 150.0, "large")
	JobProps.text(h, "Belvédère, 50e étage", at + Vector3(0, 3.62, 0.47), PI, 0.22, Color(1.0, 0.92, 0.76), 60.0, "large")


func _edge() -> PackedVector2Array:
	var h := HALF - Vector2(0.45, 0.45)
	return PackedVector2Array([Vector2(-h.x + CUT, -h.y), Vector2(h.x - CUT, -h.y), Vector2(h.x, -h.y + CUT), Vector2(h.x, h.y - CUT),
		Vector2(h.x - CUT, h.y), Vector2(-h.x + CUT, h.y), Vector2(-h.x, h.y - CUT), Vector2(-h.x, -h.y + CUT)])


func _terrace() -> void:
	var mb := MeshBuilder.new()
	var y := Plan.Y + DECK
	var middle := Vector3(MIDDLE.x, y, MIDDLE.y)
	var planks := [JobProps.paint(Color(0.30, 0.22, 0.155), 0.8), JobProps.paint(Color(0.265, 0.195, 0.14), 0.8), JobProps.paint(Color(0.33, 0.245, 0.175), 0.8)]
	var steel := JobProps.paint(Color(0.34, 0.35, 0.37), 0.35, 0.8)
	var pane := StandardMaterial3D.new()
	pane.albedo_color = Color(0.62, 0.74, 0.76, 0.16)
	pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pane.roughness = 0.05
	pane.metallic_specular = 0.8
	# lames du platelage : elles s'arrêtent aux coins coupés
	var wide := 0.42
	var rows := int(HALF.y * 2.0 / wide)
	for k in rows:
		var z := -HALF.y + wide * (k + 0.5)
		var half := HALF.x - 0.1 - maxf(0.0, absf(z) - (HALF.y - CUT))
		var wood: Material = planks[(k * 7) % 3]
		if absf(z) < CORE.y:
			for side: float in [-1.0, 1.0]:
				var w := half - CORE.x
				mb.box(wood, middle + Vector3(side * (CORE.x + w * 0.5), -0.03, z), Vector3(w, 0.06, wide - 0.012))
		else:
			mb.box(wood, middle + Vector3(0, -0.03, z), Vector3(half * 2.0, 0.06, wide - 0.012))
	var body := StaticBody3D.new()
	body.collision_layer = 1
	add_child(body)
	_slab(body, middle + Vector3(0, -0.5, 0), Vector3(HALF.x * 2.0, 1.0, HALF.y * 2.0), 0.0)
	# garde-corps de verre, main courante, poteaux ; la collision monte plus haut que tout saut
	var ring := _edge()
	for k in ring.size():
		var a := middle + Vector3(ring[k].x, 0, ring[k].y)
		var b := middle + Vector3(ring[(k + 1) % ring.size()].x, 0, ring[(k + 1) % ring.size()].y)
		var way := b - a
		var yaw := atan2(-way.z, way.x)
		mb.box(steel, (a + b) * 0.5 + Vector3(0, 1.36, 0), Vector3(way.length() + 0.04, 0.05, 0.08), yaw)
		var n := maxi(1, int(round(way.length() / 1.9)))
		for i in n:
			mb.box(steel, a + way * (float(i) / n) + Vector3(0, 0.68, 0), Vector3(0.05, 1.36, 0.05), yaw)
			mb.box(pane, a + way * ((i + 0.5) / n) + Vector3(0, 0.70, 0), Vector3(way.length() / n - 0.10, 1.16, 0.018), yaw)
		_slab(body, (a + b) * 0.5 + Vector3(0, 2.0, 0), Vector3(way.length(), 4.0, 0.12), yaw)
	# porte de l'ascenseur, face au sud
	var door := middle + Vector3(0, 0, CORE.y)
	mb.box(JobProps.paint(Color(0.045, 0.047, 0.05), 0.35, 0.6), door + Vector3(0, 1.25, 0.10), Vector3(2.5, 2.5, 0.24))
	for x: float in [-0.51, 0.51]:
		mb.box(steel, door + Vector3(x, 1.10, 0.23), Vector3(1.0, 2.2, 0.03))
	mb.box(JobProps.paint(Color(1.0, 0.72, 0.30), 0.5, 0.0, 2.0), door + Vector3(0, 2.34, 0.23), Vector3(0.36, 0.10, 0.03))
	for side: Vector2 in [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)]:
		for shift: float in [-4.5, 4.5]:
			var across := Vector2(-side.y, side.x) * shift
			var spot := side * (HALF - Vector2(1.05, 1.05)) + across
			_telescope(mb, middle + Vector3(spot.x, 0, spot.y), atan2(-side.x, -side.y))
	var h := _holder(120.0)
	_show(mb, h)
	JobProps.text(h, "170 m", door + Vector3(1.9, 1.7, 0.08), PI, 0.34, Color(1.0, 0.95, 0.86), 30.0, "large")


func _slab(body: StaticBody3D, at: Vector3, size: Vector3, yaw: float) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = at
	cs.rotation.y = yaw
	body.add_child(cs)


func _telescope(mb: MeshBuilder, at: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var green := JobProps.paint(Color(0.05, 0.16, 0.13), 0.35, 0.5)
	var black := JobProps.paint(Color(0.03, 0.03, 0.032), 0.4)
	mb.cylinder(green, at, 0.17, 0.05, 14)
	mb.cylinder(green, at, 0.055, 1.18, 10)
	mb.box(green, at + b * Vector3(0, 1.34, 0.02), Vector3(0.24, 0.26, 0.42), yaw)
	for x: float in [-0.06, 0.06]:
		mb.beam(black, at + b * Vector3(x, 1.38, -0.42), at + b * Vector3(x, 1.38, 0.32), 0.085)
	_glasses.append([at, yaw])


# --- Monter, descendre, regarder -------------------------------------------------------------------------------------

## Ce qu'on peut faire ici, à pied : [texte, action] ou [].
func offer(at: Vector3) -> Array:
	if _riding:
		return ["…", Callable()]
	if looking:
		return ["Quitter la longue-vue", stop_looking]
	if at.distance_to(DOOR) < 2.4:
		if State.money < PRICE:
			return ["Le belvédère : %d €, et tu ne les as pas" % PRICE, Callable()]
		return ["Monter au belvédère (%d €)" % PRICE, go.bind(true)]
	if absf(at.y - TOP.y) > 3.0:
		return []
	if at.distance_to(TOP) < 2.0:
		return ["Redescendre", go.bind(false)]
	for g: Array in _glasses:
		if at.distance_to(g[0]) < 1.3:
			return ["Regarder dans la longue-vue", _look.bind(g)]
	return []


func go(up: bool) -> void:
	if _riding:
		return
	_riding = true
	if up:
		State.add_money(-PRICE, "Belvédère de la tour Horizon")
	game.hands_off()
	await game.taxi.darken()
	Son.play("porte_ferme", -14.0, 0.8)
	set_down(TOP if up else DOOR, PI)
	await get_tree().create_timer(0.8).timeout
	await game.taxi.lighten()
	_riding = false
	if game.modal == null:
		game.hands_on()


func set_down(at: Vector3, yaw: float) -> void:
	game.avatar.velocity = Vector3.ZERO
	game.avatar.global_position = at + Vector3(0, 0.05, 0)
	game.avatar.reset_physics_interpolation()
	game.camera.yaw = yaw
	game.camera.pitch = -0.08
	game.camera.snap()


func _look(g: Array) -> void:
	looking = true
	_view = game.camera.foot_view
	game.avatar.enabled = false
	game.camera.foot_view = 1
	game.camera.yaw = g[1]
	game.camera.pitch = -0.10
	game.camera.zoom = ZOOM


func stop_looking() -> void:
	if not looking:
		return
	looking = false
	game.camera.zoom = 1.0
	game.camera.foot_view = _view
	game.avatar.enabled = game.modal == null


## Un message, une épreuve, un pas de côté : on lâche la longue-vue.
func _process(_delta: float) -> void:
	if looking and (game.modal != null or game.driving or game.events.active() or absf(game.avatar.global_position.y - TOP.y) > 3.0
			or Input.is_action_just_pressed("move_forward") or Input.is_action_just_pressed("move_back")):
		stop_looking()
