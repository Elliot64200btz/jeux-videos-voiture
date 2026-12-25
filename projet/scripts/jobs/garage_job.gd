class_name GarageJob
extends Job
## Coup de main chez Marcel : la voiture d'un client est sur le pont. Roue, plaquettes, vidange ou batterie,
## avec les vrais gestes et dans le bon ordre. Payé selon la qualité.

const TASKS := {
	"roue": {"title": "Changer la roue crevée", "pay": 52},
	"plaquettes": {"title": "Remplacer les plaquettes de frein", "pay": 92},
	"vidange": {"title": "Faire la vidange", "pay": 72},
	"batterie": {"title": "Changer la batterie", "pay": 50},
}
const DAYS := [["roue"], ["batterie"], ["vidange"], ["plaquettes"], ["batterie", "roue"], ["vidange"], ["plaquettes"]]
const CLIENTS := [
	["Mme Lopez", "a crevé devant l'école. Elle repasse après la réunion."], ["M. Berthier", "entend un bruit. Lui, il dit « un cliquetis »."],
	["Le facteur", "a sa tournée dans une heure. On ne traîne pas."], ["Mme Kaddour", "part voir sa fille à Montval demain matin."],
	["M. Oustalet", "surveille par la fenêtre du café. Fais propre."], ["La prof de sport", "roule beaucoup, freine tard."],
	["Le boulanger", "livre le pain avec. C'est sacré."], ["M. Vidal", "ne l'a pas fait réviser depuis dix ans. Bon courage."]]

var car: ParkedCar
var orders: Array = []
var client: Array = []
var paid := 0                            # travaux déjà finis, payés même si l'on s'arrête
var marks: Array = []                    # [note de 0 à 1, poids]
var remarks: Array = []
var broken := 0                          # pièces cassées, retenues sur la paie
var _arms: Array = []


static func lesson(_id: String) -> Array:
	return ["Marcel : « Un client, c'est de la confiance. On suit l'ordre, et on ne force jamais. »",
		"À gauche on dévisse, à droite on visse. Les vis d'une roue se débloquent au sol, et se serrent en étoile : jamais deux voisines à la suite.",
		"La clé dynamométrique fait « clic » au bon couple. Au clic, on s'arrête : trop fort, la vis casse ; pas assez, elle se desserre en roulant.",
		"Maintiens %s (ou le clic, ou le doigt) sur une vis, puis tourne : la souris ou le doigt en rond, le stick en rond, ou %s et %s au clavier." % [
			Controls.label("interact"), Controls.label("left"), Controls.label("right")]]


static func hurdle(j: Jobs) -> String:
	return "" if j.free_spot(Jobs.LIFT, 3.4) else "Il y a une voiture sur le pont. Pousse-la d'abord."


func begin() -> void:
	center = Jobs.LIFT
	reach = 0.0                            # l'écran de travail tient le joueur sur place
	client = pick(CLIENTS)
	orders = ["roue"] if JobBook.done(id) == 0 else pick(DAYS).duplicate()
	var small: Array = Data.CARS.keys().filter(func(c: String) -> bool: return not c in ["tempesta", "zenith", "fourgon"])
	car = client_car(Jobs.LIFT, 0.0, small)
	_build_arms()
	jobs.open_screen(GarageScreen.new(self))


## Quatre bras jaunes entre les colonnes et les bas de caisse.
func _build_arms() -> void:
	var yellow := JobProps.paint(Color(0.78, 0.50, 0.03), 0.5)
	var black := JobProps.paint(Color(0.02, 0.02, 0.02), 0.8)
	var half := float(car.info["width"]) * 0.5 - 0.22
	for side in [-1.0, 1.0]:
		var post := Vector3(-3.1 + 0.15 if side < 0.0 else 3.1 - 0.15, 0.0, 0.0)
		var holder := Node3D.new()
		add_child(holder)
		var mb := MeshBuilder.new()
		mb.box(yellow, post + Vector3(-side * 0.02, 0.34, 0), Vector3(0.24, 0.62, 0.46))
		for front in [-1.0, 1.0]:
			var pad := Vector3(side * half, 0.10, front * 0.78)
			mb.beam(yellow, post + Vector3(-side * 0.08, 0.10, front * 0.14), pad, 0.085)
			mb.cylinder(black, pad - Vector3(0, 0.02, 0), 0.062, 0.075, 12)
		mb.commit(holder)
		_arms.append(holder)
	raise(0.0)


func raise(height: float) -> void:
	car.global_position = Jobs.LIFT + Vector3.UP * height
	for a: Node3D in _arms:
		a.global_position = Jobs.LIFT + Vector3.UP * maxf(height, 0.0)


func due() -> int:
	return paid


func doing() -> String:
	return "boulot_garage"


## Un des travaux est fini : il compte même si l'on s'arrête ensuite.
func task_done(task: String) -> void:
	paid += int(TASKS[task]["pay"] * 0.6)


func quality() -> float:
	var sum := 0.0
	var weight := 0.0
	for m in marks:
		sum += m[0] * m[1]
		weight += m[1]
	return clampf(sum / maxf(weight, 0.001), 0.0, 1.0)


func done() -> void:
	var q := quality()
	var raise_ := JobBook.raise(boss)
	var lines: Array = []
	for t in orders:
		lines.append([TASKS[t]["title"], int(round(TASKS[t]["pay"] * raise_ * (lerpf(0.45, 1.0, q) if q >= 0.35 else 0.25)))])
	if broken > 0:
		lines.append(["Vis cassées à remplacer (%d)" % broken, -9 * broken])
	if q >= 0.9:
		lines.append(["Pourboire de %s" % client[0], dice.randi_range(6, 14)])
	var said: String
	if q >= 0.9:
		said = pick(["Marcel : « Rien à redire. Et je cherche, pourtant. »", "Marcel : « Propre, net, serré comme il faut. Tu finiras par me piquer ma place. »", "Marcel : « Ça, c'est du boulot. Le client n'entendra plus parler de moi avant l'année prochaine. »"])
	elif q >= 0.6:
		said = pick(["Marcel : « Ça roule. J'ai juste repris deux bricoles derrière toi. »", "Marcel : « Pas mal. On sent que ça vient. »"])
	elif q >= 0.35:
		said = pick(["Marcel : « Bon… je vais repasser derrière. Tout. »", "Marcel : « On apprend en ratant. Là, tu as beaucoup appris. »"])
	else:
		said = "Marcel : « Si je laisse partir la voiture comme ça, elle revient sur trois roues. Je la reprends. »"
	if not remarks.is_empty():
		said += "\n" + "  ".join(remarks.slice(0, 3))
	jobs.finish(q, lines, said)
