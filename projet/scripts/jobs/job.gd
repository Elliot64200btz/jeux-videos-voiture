class_name Job
extends Node3D
## Un petit boulot en cours : base commune. Chaque boulot dit ce qu'on peut faire là où l'on est et ce qu'il reste à faire,
## compte ce qui est déjà gagné, et range le monde quand il s'arrête, quelle qu'en soit la raison.

const HANDS := Vector3(0, 1.02, -0.40)    # devant la poitrine, repère du personnage

var jobs: Jobs
var game: Node
var id := ""
var boss := ""
var dice := RandomNumberGenerator.new()  # le hasard du jour : mêmes clients si l'on ressort
var help := 2                            # 2 : tout est expliqué ; 1 : des rappels ; 0 : l'habitude
var seconds := 0.0
var limit := 0.0                         # temps donné ; 0 : on prend son temps
var arms: Node3D                         # ce qu'on porte, tenu devant soi
var carried := ""                        # nom de l'objet porté, montré aussi aux amis
var center := Vector3.ZERO               # trop loin d'ici, le boulot s'arrête
var reach := 45.0                        # 0 : le boulot suit la route, aussi loin qu'il faut
var wheels := false                      # le volant fait partie du travail


func setup(owner_: Jobs, job_id: String) -> void:
	jobs = owner_
	game = owner_.game
	id = job_id
	name = "Boulot"
	boss = JobBook.JOBS[id]["boss"]
	help = JobBook.help(id)
	dice = JobBook.dice(id)


func begin() -> void:
	pass


## Ce qu'on peut faire ici : [texte, action] ou [].
func offer(_at: Vector3) -> Array:
	return []


func tick(_delta: float) -> void:
	pass


## Liste affichée à droite : [texte, 0 à faire | 1 en cours | 2 fait].
func tasks() -> Array:
	return []


func note() -> String:
	return ""


## Une jauge sous la liste : [nom, valeur de 0 à 1, couleur] ou [].
func gauge() -> Array:
	return []


## Points à montrer sur la carte : [place, nom].
func goals() -> Array:
	return []


## Ce qui est déjà gagné si l'on s'arrête maintenant.
func due() -> int:
	return 0


## Le mot envoyé aux amis pour dire ce qu'on fait (voir RemotePlayer.DOINGS).
func doing() -> String:
	return "boulot"


## Range tout : appelé une seule fois, à la fin ou à l'abandon.
func tidy() -> void:
	put_down()
	stop_gesture()


# --- Aides ---------------------------------------------------------------------------------------------

func gesture(kind: String) -> void:
	var body: Humanoid = game.avatar.body
	if body.gesture_kind != kind:
		body.gesture(kind)


func stop_gesture() -> void:
	if game.avatar != null and game.avatar.body.gesture_kind != "":
		game.avatar.body.stop_gesture()


## Prend un objet dans les bras : on le voit, et il ralentit selon son poids (0 : rien, 1 : tout ce qu'on peut porter).
func carry(what: String, weight: float) -> Node3D:
	put_down()
	carried = what
	arms = Node3D.new()
	game.avatar.body.add_child(arms)
	arms.position = HANDS
	if JobProps.has(what):
		var m := JobProps.make(what)
		arms.add_child(m)
		m.position.y = grip(m)
	game.avatar.burden = weight
	gesture("porter")
	return arms


## Hauteur d'un objet tenu dans les mains : un carton par le bas, une chaise ou une plante par le milieu.
static func grip(m: MeshInstance3D) -> float:
	var box := m.mesh.get_aabb()
	return -box.position.y - 0.10 - maxf(0.0, box.size.y - 0.45) * 0.7


## Ce qu'on pousse devant soi (poubelle, tondeuse) : posé au sol, les mains sur la poignée.
func roll(at: Vector3, yaw: float) -> void:
	var m := arms.get_child(0) as Node3D
	m.position = at
	m.rotation.y = yaw
	gesture("pousser")


func put_down() -> void:
	if arms != null:
		arms.queue_free()
		arms = null
		carried = ""
		game.avatar.burden = 0.0
		stop_gesture()


func ground(x: float, z: float) -> Vector3:
	return Vector3(x, game.world.ground_at(x, z), z)


func pick(list: Array) -> Variant:
	return list[dice.randi() % list.size()]


## Tire "count" valeurs différentes de la liste.
func draw(list: Array, count: int) -> Array:
	var rest := list.duplicate()
	var out: Array = []
	while out.size() < count and not rest.is_empty():
		out.append(rest.pop_at(dice.randi() % rest.size()))
	return out


## La voiture d'un client : propre et entière, d'un modèle et d'une couleur tirés au sort.
func client_car(at: Vector3, yaw: float, only: Array = []) -> ParkedCar:
	var ids: Array = Data.CARS.keys() if only.is_empty() else only
	var model: String = pick(ids)
	var paints: Array = Data.PAINT_COLORS.values()
	var look := {"paint": paints[dice.randi() % paints.size()], "second": Color(0.82, 0.82, 0.80), "stripes": 0, "stickers": [],
		"finish": pick(["verni", "metal", "metal"]), "rim": Color(0.62, 0.63, 0.66), "rim_style": Data.CARS[model]["rim"],
		"seat": Color(0.10, 0.09, 0.09), "tint": 0.28, "rust": 0.0, "dirt": 0.0, "age": 0.12, "alignment": 0.0,
		"plate": CarModel.random_plate(), "growth": 0.0, "leaves": 0.0, "torn": 0.0, "windows": [], "stars": [], "lost_caps": [], "bent": [], "burst": []}
	var slots := {}
	for slot in Data.car_slots(model):
		slots[slot] = State.make_part(slot, "std", 0.9)
	if not Data.CARS[model].get("factory_turbo", false):
		slots["turbo"] = null
	if not Data.CARS[model].get("spoiler", false):
		slots["spoiler"] = null
	var car := ParkedCar.new()
	add_child(car)
	car.setup(model, slots, look)
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	return car


## Quelqu'un, avec son nom au-dessus de la tête.
func person(title: String, look: Dictionary, at: Vector3, yaw: float) -> NPC:
	var n := NPC.new()
	n.position = at
	n.rotation.y = yaw
	add_child(n)
	n.setup(look, title)
	n.player = game.avatar
	n.cars = [game.car]
	return n


## Une apparence tirée du hasard du jour : le même client a toujours la même tête.
func random_look() -> Dictionary:
	seed(dice.randi())
	var look := Humanoid.random_look()
	randomize()
	return look

