extends Node3D
## Le début de l'histoire : le taxi me dépose à la casse, je choisis une épave, je la fais démarrer, je la ramène chez moi.
## L'étape est gardée dans State.story ; une partie sans histoire (anciennes parties, essais) n'a pas ce nœud.

const Arrival := preload("res://scripts/story/arrival.gd")
const Homes := preload("res://scripts/world/homes.gd")

const MONEY := 800
const HOUR := 8.4
## Les épaves à choisir, de gauche à droite : [modèle, prix, ce qu'en dit Gérard].
const ROW := [
	["fourgon", 300, "Un diesel : ça fume, ça traîne, mais ça repart toujours."],
	["citadine", 350, "Légère, simple, des pièces partout. Parfaite pour débuter."],
	["berline", 450, "La plus confortable. Il lui manque juste… un peu de tout."],
	["moineau", 550, "Un petit turbo méchant. Elle a mal vieilli, mais elle mord encore."],
	["coupe", 650, "Propulsion et turbo. Une vraie voiture de drift, sous la mousse."]]
const FIRST := Vector3(35.6, 0.05, -10.4)
const GAP := 3.15
const ENTRY := Vector3(41.0, 0.05, 1.6)
const BATTERY := Vector3(26.7, 0.014, -8.45)
const CAN := Vector3(24.6, 0.02, -7.2)
const TURN_ON := ["Le démarreur peine… Laisse-lui une seconde, et recommence.", "Elle a toussé ! Encore une fois !"]

var game: Node
var _heaps: Array = []                       # voitures de la rangée : ParkedCar, ou null pour la mienne
var _tags: Array = []
var _mine := -1                              # place de la voiture courante dans la rangée
var _arms: Node3D
var _busy := 0.0
var _then := Callable()
var _battery: Node3D
var _tries := 0
var _leaving := 0.0
var filming := false


# --- Étapes --------------------------------------------------------------------------------------------------------

func step() -> String:
	return str(State.story.get("step", ""))


func _go(next: String) -> void:
	State.story["step"] = next
	game._update_objective()
	game._save()


static func pending() -> bool:
	return str(State.story.get("step", "fini")) != "fini"


## Une partie toute neuve : l'épave se choisira à la casse. En attendant, la voiture courante est celle du milieu.
static func begin(look: Dictionary) -> void:
	State.set_aside()
	State.new_game("berline", look)
	State.money = MONEY
	State.clock = HOUR
	State.story = {"step": "taxi"}
	_ruin()
	var at := _spot(2)
	State.car_transform = [at.x, at.y, at.z, PI]
	State.save_game()


## Plus de batterie, réservoir à sec, bougies encrassées : aucune ne démarre toute seule.
static func _ruin() -> void:
	State.slots["battery"] = null
	(State.slots["spark_plugs"] as Dictionary)["cond"] = 0.06
	State.fuel = 0.0


static func _spot(i: int) -> Vector3:
	return FIRST + Vector3(GAP * i, 0, 0)


func setup(main: Node) -> void:
	game = main
	for i in ROW.size():
		if ROW[i][0] == State.car_id:
			_mine = i
	if step() in ["taxi", "choix"]:
		_line_up()
	elif step() in ["cle", "batterie", "bougies", "essence", "contact"]:
		_line_up()
		game.car.stubborn = 2
	if step() == "batterie" or step() == "cle":
		_lay_battery()


## Les épaves alignées face à l'entrée, chacune avec son prix sur le pare-brise.
func _line_up() -> void:
	for i in ROW.size():
		_heaps.append(null)
		_tags.append(null)
		if i != _mine:
			_park(i)
		_tag(i)


func _park(i: int) -> void:
	var id: String = ROW[i][0]
	var c := ParkedCar.new()
	add_child(c)
	c.setup(id, State.wreck_slots(id), State.wreck_look(id), State.wreck_impacts(id), [0.0, 0.3, -0.2, 0.0, 0.35][i])
	c.global_transform = Transform3D(Basis(Vector3.UP, PI + [0.05, -0.04, 0.0, 0.05, -0.06][i]), _spot(i))
	_heaps[i] = c


func _tag(i: int) -> void:
	if step() != "taxi" and step() != "choix":
		return
	var info: Dictionary = Data.CARS[ROW[i][0]]
	var at := _spot(i) + Vector3(0.0, float(info["cowl"][0]) + 0.16, -float(info["cowl"][1]) + 0.16)
	_tags[i] = JobProps.text(self, "%d €" % ROW[i][1], at, PI, 0.20, Color(0.98, 0.97, 0.92), 30.0, "large")


## La batterie d'occasion, posée devant le bureau.
func _lay_battery() -> void:
	_battery = _battery_box()
	add_child(_battery)
	_battery.global_position = BATTERY


func _battery_box() -> Node3D:
	var box := Node3D.new()
	var mb := MeshBuilder.new()
	mb.box(JobProps.paint(Color(0.05, 0.05, 0.055), 0.5), Vector3(0, 0.085, 0), Vector3(0.24, 0.17, 0.17))
	mb.box(JobProps.paint(Color(0.10, 0.10, 0.11), 0.4), Vector3(0, 0.178, 0), Vector3(0.25, 0.02, 0.18))
	mb.box(JobProps.paint(Color(0.80, 0.70, 0.12), 0.5), Vector3(0, 0.09, 0.087), Vector3(0.16, 0.08, 0.004))
	for x: float in [-0.08, 0.08]:
		mb.cylinder(JobProps.paint(Color(0.55, 0.12, 0.10) if x > 0.0 else Color(0.35, 0.36, 0.38), 0.4), Vector3(x, 0.188, 0.04), 0.011, 0.022, 8)
	mb.commit(box)
	return box


# --- Le film de l'arrivée -----------------------------------------------------------------------------------------

## Le taxi, puis je me retrouve à pied devant la casse. « after » est appelé quand je peux jouer.
func open(after := Callable()) -> void:
	if step() != "taxi":
		_place()
		if after.is_valid():
			after.call()
		return
	filming = true
	var film := Arrival.new(game, self)
	film.over.connect(func() -> void:
		filming = false
		arrive()
		if after.is_valid():
			after.call())
	game.add_child(film)


func arrive() -> void:
	_go("choix")
	_place()
	say("Gérard", "Entre, entre ! Celles de la rangée sont à vendre. Elles ne roulent plus… mais il suffit parfois de pas grand-chose. Fais le tour, regarde les prix.")
	game._tip_once("a_pied", "À pied : %s %s %s %s pour marcher, la souris pour regarder. Approche-toi d'une voiture et appuie sur %s." % [Controls.label("throttle"), Controls.label("left"), Controls.label("brake"), Controls.label("right"), Controls.label("interact")])


## À pied, à l'entrée de la casse, face à la rangée.
func _place() -> void:
	if step() == "rentrer":
		return
	var avatar: PlayerAvatar = game.avatar
	avatar.global_position = ENTRY
	avatar.body.rotation.y = 0.0
	game.camera.yaw = 0.0
	game.camera.pitch = -0.12
	game.camera.snap()


func say(who: String, words: String) -> void:
	game.hud.tip(words, who)


# --- Ce qu'on peut faire ici --------------------------------------------------------------------------------------

## [texte, action], [] si l'histoire n'a rien à dire ici.
func offer(pos: Vector3, driving: bool) -> Array:
	if driving or filming:
		return []
	var key := "[%s] " % Controls.label("interact")
	if _busy > 0.0:
		return ["…", Callable()]
	var car: GameCar = game.car
	var near: bool = pos.distance_to(car.global_position) < float(car.info["half_length"]) + 1.3
	match step():
		"choix":
			var i := _closest(pos)
			if i >= 0:
				var row: Array = ROW[i]
				return [key + "Regarder la %s — %d €" % [Data.CARS[row[0]]["name"], row[1]], _show.bind(i)]
		"cle":
			if near:
				return [key + "Essayer la clé", _try_key]
		"batterie":
			if _arms == null and _battery != null and pos.distance_to(Vector3(BATTERY.x, pos.y, BATTERY.z)) < 1.9:
				return [key + "Prendre la batterie d'occasion", _take.bind("batterie")]
			if _arms != null and near:
				return [key + "Poser et brancher la batterie", _work.bind("penche", 3.2, "cliquet", _fit_battery)]
		"essence":
			if _arms == null and pos.distance_to(Vector3(CAN.x, pos.y, CAN.z)) < 1.9:
				return [key + "Prendre le jerrican", _take.bind("jerrican")]
			if _arms != null and near:
				return [key + "Verser l'essence", _work.bind("arroser", 3.6, "pompe", _pour)]
		"bougies":
			if near:
				return [key + "Démonter et nettoyer les bougies", _work.bind("frotter", 4.0, "cliquet", _clean_plugs)]
	if step() == "choix" or _arms != null or near and step() != "contact" and step() != "rentrer":
		return ["", Callable()]                           # pas d'atelier tant qu'on n'a pas fini
	return []


## Peut-on monter en voiture ? Sinon, pourquoi.
func refusal() -> String:
	match step():
		"taxi", "choix":
			return "Choisis d'abord ta voiture."
		"cle":
			return "Essaie d'abord la clé, avec %s." % Controls.label("interact")
		"batterie":
			return "Sans batterie, elle ne démarrera pas."
		"bougies":
			return "Nettoie d'abord les bougies."
		"essence":
			return "Le réservoir est vide."
	return ""


func _closest(pos: Vector3) -> int:
	var best := -1
	var far := 3.4
	for i in ROW.size():
		var d := Vector2(pos.x - _spot(i).x, (pos.z - _spot(i).z) * 0.62).length()
		if d < far:
			far = d
			best = i
	return best


# --- Choisir ------------------------------------------------------------------------------------------------------

func _show(i: int) -> void:
	var row: Array = ROW[i]
	var info: Dictionary = Data.CARS[row[0]]
	var m := Modal.new(info["name"], "", 600.0, 330.0)
	game._open_modal(m)
	m.set_subtitle("Gérard : « %s »" % row[2])
	m.add_text("%s · %d ch quand elle était neuve · %d kg" % [info["kind"], info["power"], int(info["mass"])])
	m.add_text(info["desc"])
	var gone: Array = (State.WRECKS.get(row[0], {}).get("gone", []) as Array).map(func(slot: String) -> String: return (Data.PARTS[slot]["name"] as String).to_lower())
	m.add_text("Il lui manque : %s, la batterie et de l'essence." % ", ".join(gone), UIKit.ORANGE)
	m.add_text("Prix : %d €. Il te restera %d €." % [row[1], State.money - int(row[1])])
	m.add_button("C'est elle ! L'acheter %d €" % row[1], _choose.bind(m, i))
	m.add_button("Regarder les autres", m.close)


func _choose(m: Modal, i: int) -> void:
	m.close()
	take(i)


func take(i: int) -> void:
	if step() != "choix":
		return
	var id: String = ROW[i][0]
	if i != _mine:
		var old := _mine
		State.take_wreck(id)
		_ruin()
		_heaps[i].queue_free()
		_heaps[i] = null
		_mine = i
		game._put_player_car(Transform3D(Basis(Vector3.UP, PI), _spot(i)))
		_park(old)
	for t: Variant in _tags:
		if t != null:
			(t as Node).queue_free()
	_tags.clear()
	State.add_money(-int(ROW[i][1]))
	Son.play("ui_argent", -4.0)
	game.car.stubborn = 2
	_lay_battery()
	_go("cle")
	game._spawn_junk()
	say("Gérard", "Tope là ! Elle dort ici depuis dix ans, hein. Tiens, voilà la clé : essaie toujours.")


# --- La faire démarrer --------------------------------------------------------------------------------------------

func _try_key() -> void:
	_work("penche", 1.6, "clignotant_tic", func() -> void:
		_go("batterie")
		say("Gérard", "Pas un bruit ? Normal, on lui a pris sa batterie. J'en ai une d'occasion devant le bureau bleu, sur la caisse. Cadeau de la maison."))


func _take(what: String) -> void:
	_drop()
	_arms = Node3D.new()
	game.avatar.body.add_child(_arms)
	_arms.position = Job.HANDS
	if what == "batterie":
		var box := _battery_box()
		box.position.y = -0.10
		_arms.add_child(box)
		if _battery != null:
			_battery.queue_free()
			_battery = null
	else:
		var can: Node3D = game.world.scenery.prop("metal_jerrycan_green", Vector3.ZERO, 0.0)
		can.reparent(_arms, false)
		can.position = Vector3(0, -0.26, 0)
	game.avatar.burden = 0.45
	game.avatar.body.gesture("porter")
	Son.play("vis_tombe", -8.0)


func _drop() -> void:
	if _arms != null:
		_arms.queue_free()
		_arms = null
	game.avatar.burden = 0.0
	game.avatar.body.stop_gesture()


## Un geste qui prend quelques secondes, puis son effet.
func _work(kind: String, seconds: float, sound: String, done: Callable) -> void:
	if _busy > 0.0:
		return
	_drop()
	var avatar: PlayerAvatar = game.avatar
	var to: Vector3 = game.car.global_position - avatar.global_position
	avatar.body.rotation.y = atan2(-to.x, -to.z)
	avatar.enabled = false
	avatar.body.gesture(kind, seconds)
	Son.play(sound, -6.0)
	_busy = seconds
	_then = done


func _fit_battery() -> void:
	var car: GameCar = game.car
	car.slots["battery"] = State.make_part("battery", "std", 0.42)
	car.refresh_parts()
	Son.play("tournevis", -4.0)
	_go("bougies")
	say("Gérard", "Voilà du courant ! Maintenant les bougies. Après dix ans, elles sont noires comme du charbon : démonte-les et frotte-les.")


func _clean_plugs() -> void:
	var car: GameCar = game.car
	(car.slots["spark_plugs"] as Dictionary)["cond"] = 0.38
	car.refresh_parts()
	_go("essence")
	say("Gérard", "Presque propre. Et dans le réservoir ? Il y a un jerrican vert à côté du bureau. Prends-le, c'est du bon.")


func _pour() -> void:
	game.car.fuel = 12.0
	State.fuel = 12.0
	_tries = 0
	_go("contact")
	say("Gérard", "C'est le moment de vérité. Monte avec %s, et insiste avec %s si elle se fait prier !" % [Controls.label("enter"), Controls.label("throttle")])


# --- La ramener ---------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if filming or game == null or not game.playing:
		return
	if _busy > 0.0:
		_busy -= delta
		if _busy <= 0.0:
			game.avatar.enabled = game.modal == null
			game.avatar.body.stop_gesture()
			var done := _then
			_then = Callable()
			if done.is_valid():
				done.call()
	var car: GameCar = game.car
	match step():
		"contact":
			if 2 - car.stubborn > _tries:
				_tries = 2 - car.stubborn
				game.hud.toast(TURN_ON[mini(_tries, TURN_ON.size()) - 1])
			if car.engine_running:
				_alive()
		"rentrer":
			if not _heaps.is_empty() and car.global_position.distance_to(_spot(2)) > 75.0:
				for c: Variant in _heaps:
					if c != null:
						(c as Node).queue_free()
				_heaps.clear()
			if game.driving and Homes.inside(game.home(), car.global_position) and car.linear_velocity.length() < 0.6:
				_leaving += delta
				if _leaving > 0.5:
					finish()
			else:
				_leaving = 0.0


## Elle démarre dans un nuage de fumée.
func _alive() -> void:
	var car: GameCar = game.car
	Son.play("ui_succes", -4.0)
	for x: float in [-0.35, 0.35]:
		var p := car._smoke(Color(0.60, 0.61, 0.64, 0.55), 2.2)
		p.position = Vector3(x, 0.32, float(car.info["half_length"]) - 0.05)
		if p.get_parent() == null:
			car.add_child(p)
		p.one_shot = true
		p.lifetime = 2.6
		p.emitting = true
		get_tree().create_timer(8.0).timeout.connect(p.queue_free)
	_go("rentrer")
	say("Gérard", "Elle tourne ! Dix ans qu'on ne l'avait pas entendue. Allez, ramène-la chez toi, doucement : les freins ont le même âge que le reste.")
	say("Marcel", "Salut, moi c'est Marcel, le garagiste. Ta grand-mère m'a parlé de toi. Sa maison est au %s : suis la ligne orange sur la petite carte." % Homes.address(game.home()))
	game._tip_once("controls", "Au volant : %s %s %s %s, %s pour le frein à main, %s pour changer de caméra." % [Controls.label("throttle"), Controls.label("left"), Controls.label("brake"), Controls.label("right"), Controls.label("handbrake"), Controls.label("camera")])


func finish() -> void:
	State.tips_seen.append_array(["welcome", "maison"])
	_go("fini")
	Son.play("ui_succes", -2.0)
	game.hud.toast("Bienvenue chez toi !")
	say("Marcel", "Te voilà chez toi ! Descends avec %s. La porte de la maison sert à dormir et à te changer. Tes voitures t'attendent toujours ici." % Controls.label("enter"))
	say("Marcel", "Il te reste %d €. Pour en gagner, lis le tableau des petits boulots devant mon garage, le G sur la carte. Et chez Gérard, tu trouveras le phare qui lui manque." % State.money)
	game.story = null
	queue_free()


## Où mène le GPS.
func target() -> Array:
	match step():
		"cle", "bougies", "contact":
			var o: Vector3 = game.car.global_position
			return ["Ta voiture", Vector2(o.x, o.z)]
		"batterie", "essence":
			return ["Le bureau de Gérard", Vector2(25.5, -8.4)]
		"rentrer":
			var at := Homes.bay(game.home()).origin
			return ["Chez toi", Vector2(at.x, at.z)]
	return []


func objective() -> String:
	match step():
		"choix":
			return "Choisis ton épave dans la rangée, avec %s." % Controls.label("interact")
		"cle":
			return "Approche-toi de ta voiture et essaie la clé."
		"batterie":
			return "Prends la batterie d'occasion devant le bureau bleu et pose-la dans ta voiture."
		"bougies":
			return "Nettoie les bougies de ta voiture."
		"essence":
			return "Prends le jerrican vert à côté du bureau et verse-le dans le réservoir."
		"contact":
			return "Monte avec %s et démarre avec %s. Insiste !" % [Controls.label("enter"), Controls.label("throttle")]
		"rentrer":
			return "Ramène ta voiture chez toi, au %s, et rentre-la dans le garage." % Homes.address(game.home())
	return ""
