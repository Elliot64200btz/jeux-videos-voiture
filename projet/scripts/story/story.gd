extends Node3D
## Le début de l'histoire : le taxi me dépose à la casse. Je fouille entre les montagnes de carcasses, j'examine ce que je trouve,
## j'essaie la clé, j'en prends une, je la répare un peu, elle démarre, et je la ramène chez moi.
## L'étape est gardée dans State.story ; une partie sans histoire (anciennes parties, essais) n'a pas ce nœud.

const Arrival := preload("res://scripts/story/arrival.gd")
const Homes := preload("res://scripts/world/homes.gd")

const MONEY := 800
const HOUR := 8.4
## Les voitures encore réparables, dispersées dans la casse : modèle, prix, x, z, orientation, pannes, ce qu'en dit Gérard.
const CARS := [
	["fourgon", 300, 122.0, 300.0, 0.5, ["batterie", "demarreur", "essence"], "Un diesel : ça fume, ça traîne, mais ça repart toujours."],
	["citadine", 350, 109.0, 256.0, 2.4, ["batterie", "bougies", "essence"], "Légère, simple, des pièces partout. Parfaite pour débuter."],
	["berline", 450, 146.0, 270.0, 1.9, ["batterie", "fils", "essence"], "La plus confortable. Il lui manque juste… un peu de tout."],
	["moineau", 550, 172.0, 259.0, -0.6, ["batterie", "bougies", "pneu"], "Un petit turbo méchant. Elle a mal vieilli, mais elle mord encore."],
	["coupe", 650, 213.0, 264.0, 2.2, ["batterie", "bougies", "essence"], "Propulsion et turbo. Une vraie voiture de drift, sous la mousse."],
	["kompakt", 400, 192.0, 303.0, -1.1, ["fils", "pneu", "essence"], "Du solide. Les souris y ont fait leur nid, c'est tout."],
	["griffe", 500, 116.0, 225.0, 0.9, ["batterie", "bougies", "pneu"], "Petite, légère, nerveuse. Celle-là, on me la demande souvent."],
	["levant", 700, 179.0, 227.0, 2.7, ["batterie", "demarreur", "essence"], "Une japonaise à propulsion. Je l'avais oubliée, au fond, là-bas."],
	["sechs", 750, 242.0, 262.0, 0.2, ["batterie", "fils", "bougies"], "Six cylindres ! La plus belle du tas. Et la plus loin de la sortie."]]
const ENTRY := Vector3(64.4, 0.33, 272.0)
## Les pannes, dans l'ordre où on les découvre : ce qu'on voit en examinant, ce que donne la clé, le geste, la durée, le son.
const FAULTS := {
	"batterie": ["Batterie : disparue, il ne reste que les cosses.", "Rien. Pas un voyant : elle n'a plus de batterie.", "Poser et brancher la batterie", "penche", 3.0, "cliquet"],
	"fils": ["Câbles : rongés par les souris, sous le volant.", "Les voyants clignotent, puis tout s'éteint : un faux contact.", "Réparer les fils rongés", "penche", 3.4, "tournevis"],
	"demarreur": ["Démarreur : collé par la rouille.", "Clac ! Le démarreur est bloqué, le moteur ne tourne pas.", "Débloquer le démarreur au marteau", "accroupi", 2.8, "marteau"],
	"bougies": ["Bougies : noires comme du charbon.", "Le moteur tourne, mais aucune étincelle : les bougies sont mortes.", "Démonter et nettoyer les bougies", "frotter", 3.6, "cliquet"],
	"pneu": ["Pneu avant droit : à plat.", "Le moteur tousse, elle n'est pas loin de partir !", "Regonfler le pneu", "accroupi", 3.2, "pompe"],
	"essence": ["Réservoir : à sec.", "Le moteur tourne, tourne… mais le réservoir est vide.", "Verser l'essence", "arroser", 3.4, "pompe"]}
## Ce que dit Gérard quand on en arrive à cette panne.
const HINTS := {
	"batterie": "Je t'ai posé une batterie d'occasion à côté. Prends-la et branche-la : cadeau de la maison.",
	"fils": "Les souris ont mangé les fils, sous le volant. Un peu de ruban adhésif et ça repart.",
	"demarreur": "Le démarreur est collé. Un petit coup de marteau dessus, pas trop fort, et il se réveille.",
	"bougies": "Maintenant les bougies. Après dix ans, elles sont noires : démonte-les et frotte-les.",
	"pneu": "Et tu comptes rouler avec un pneu à plat ? Voilà la pompe à pied. Allez, du nerf !",
	"essence": "Et dans le réservoir ? Je t'ai laissé un jerrican vert à côté. Verse, c'est du bon."}
## Les carcasses trop abîmées : elles ne repartiront jamais.
const DEAD := ["Plus de moteur, plus de boîte : il ne reste que la coquille.", "Le plancher est percé, elle se casserait en deux.", "Le châssis est plié. Bonne pour la presse.",
	"Le moteur est soudé par la rouille. Rien à en tirer.", "Quelqu'un est déjà passé : tout a été démonté."]
const TURN_ON := ["Le démarreur peine… Laisse-lui une seconde, et recommence.", "Elle a toussé ! Encore une fois !"]

var game: Node
var _heaps: Array = []                       # les voitures à trouver : ParkedCar, ou null pour la mienne
var _mine := -1                              # numéro de la voiture courante dans CARS
var _arms: Node3D
var _busy := 0.0
var _then := Callable()
var _goods := {}                             # batterie et jerrican posés près de ma voiture : nom -> objet
var _tries := 0
var _leaving := 0.0
var _glance := 0.0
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


## Une partie toute neuve : l'épave se choisira à la casse. En attendant, la voiture courante est l'une d'elles.
static func begin(look: Dictionary) -> void:
	State.set_aside()
	State.new_game("berline", look)
	State.money = MONEY
	State.clock = HOUR
	State.story = {"step": "taxi", "seen": [], "tried": []}
	_ruin(2)
	var at := _place_of(2)
	State.car_transform = [at.origin.x, at.origin.y, at.origin.z, CARS[2][4]]
	State.save_game()


## Applique les pannes : aucune ne démarre toute seule.
static func _ruin(i: int) -> void:
	var todo: Array = CARS[i][5]
	if "batterie" in todo:
		State.slots["battery"] = null
	if "bougies" in todo:
		(State.slots["spark_plugs"] as Dictionary)["cond"] = 0.06
	if "pneu" in todo:
		State.burst = [1]
	State.fuel = 0.0 if "essence" in todo else 9.0


static func _place_of(i: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, CARS[i][4]), Vector3(CARS[i][2], Scrapyard.Y + 0.04, CARS[i][3]))


func _todo() -> Array:
	return State.story.get("todo", [])


func setup(main: Node) -> void:
	game = main
	for i in CARS.size():
		if CARS[i][0] == State.car_id:
			_mine = i
	if step() in ["taxi", "choix", "reparer", "contact"]:
		for i in CARS.size():
			_heaps.append(null)
			if i != _mine:
				_park(i)
	if step() in ["reparer", "contact"]:
		game.car.stubborn = 2
		_lay_goods()


func _park(i: int) -> void:
	var id: String = CARS[i][0]
	var c := ParkedCar.new()
	add_child(c)
	var look: Dictionary = State.wreck_look(id)
	if "pneu" in CARS[i][5]:
		look["burst"] = [1]
	c.setup(id, State.wreck_slots(id), look, State.wreck_impacts(id), [0.0, 0.3, -0.2][i % 3])
	c.global_transform = _place_of(i)
	_heaps[i] = c


## Gérard apporte la batterie et le jerrican : posés à côté de ma voiture, là où il y a de la place.
func _lay_goods() -> void:
	var car: GameCar = game.car
	var long: float = car.info["half_length"]
	var spots: Array = []
	for local: Vector3 in [Vector3(1.75, 0, -0.9), Vector3(1.75, 0, 0.2), Vector3(-1.9, 0, -1.2), Vector3(-1.9, 0, 1.4), Vector3(0.5, 0, -long - 0.8), Vector3(-0.5, 0, -long - 0.8),
			Vector3(0.5, 0, long + 0.8), Vector3(-0.5, 0, long + 0.8)]:
		var at := car.global_transform * local
		if Scrapyard.open_at(at.x, at.z, 0.35):
			spots.append(Vector3(at.x, Scrapyard.Y + 0.004, at.z))
	for what: String in ["batterie", "essence"]:
		if what in _todo() and not spots.is_empty():
			var thing := _battery_box() if what == "batterie" else _can()
			add_child(thing)
			thing.global_position = spots.pop_front()
			thing.rotation.y = car.rotation.y + 0.4
			_goods[what] = thing


func _can() -> Node3D:
	var can: Node3D = game.world.scenery.prop("metal_jerrycan_green", Vector3.ZERO, 0.0)
	can.get_parent().remove_child(can)
	return can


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
	say("Gérard", "Entre, entre ! Là-dedans, il reste %d voitures qu'on peut encore sauver, cachées entre les tas. Trouve-les, examine-les, essaie la clé. Celle qui te plaît, on en parle." % CARS.size())
	game._tip_once("a_pied", "À pied : %s %s %s %s pour marcher, la souris pour regarder. Approche-toi d'une voiture et appuie sur %s pour l'examiner." % [Controls.label("throttle"), Controls.label("left"), Controls.label("brake"), Controls.label("right"), Controls.label("interact")])


## À pied : au portail, ou près de ma voiture si je l'ai déjà choisie.
func _place() -> void:
	if step() == "rentrer":
		return
	var avatar: PlayerAvatar = game.avatar
	var yaw := -PI / 2
	avatar.global_position = ENTRY
	if step() in ["reparer", "contact"]:
		avatar.global_position = game._exit_spot()
		var to: Vector3 = game.car.global_position - avatar.global_position
		yaw = atan2(-to.x, -to.z)
	avatar.body.rotation.y = yaw
	game.camera.yaw = yaw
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
	match step():
		"choix":
			var i := _closest(pos)
			if i >= 0:
				var known: bool = _in("seen", i)
				return [key + ("Revoir la fiche : %s" if known else "Examiner la voiture : %s") % Data.CARS[CARS[i][0]]["name"], _show.bind(i) if known else _examine.bind(i)]
			for k in Scrapyard.LOOSE.size():
				var spot: Array = Scrapyard.LOOSE[k]
				if Vector2(pos.x - spot[0], pos.z - spot[1]).length() < 2.9:
					return [key + "Examiner cette carcasse", _dead.bind(k)]
			return ["", Callable()]
		"reparer":
			var car: GameCar = game.car
			var next: String = _todo()[0]
			if _arms == null and _goods.has(next):
				var o: Vector3 = _goods[next].global_position
				if Vector2(pos.x - o.x, pos.z - o.z).length() < 1.7:
					return [key + ("Prendre la batterie" if next == "batterie" else "Prendre le jerrican"), _take.bind(next)]
			if pos.distance_to(car.global_position) < float(car.info["half_length"]) + 1.3:
				if _goods.has(next):
					return ["La batterie est posée à côté" if next == "batterie" else "Le jerrican est posé à côté", Callable()]
				var how: Array = FAULTS[next]
				return [key + str(how[2]), _work.bind(how[3], how[4], how[5], _fixed.bind(next), car.global_position)]
			return ["", Callable()]
	return []


## Peut-on monter en voiture ? Sinon, pourquoi.
func refusal() -> String:
	match step():
		"taxi", "choix":
			return "Trouve d'abord une voiture à réparer."
		"reparer":
			return "Elle n'est pas prête : %s" % objective().to_lower()
	return ""


func _in(list: String, i: int) -> bool:
	return (State.story.get(list, []) as Array).any(func(k: Variant) -> bool: return int(k) == i)


func _note(list: String, i: int) -> void:
	if not _in(list, i):
		State.story[list] = (State.story.get(list, []) as Array) + [i]
		game._save()


func _closest(pos: Vector3) -> int:
	var best := -1
	var far := 3.4
	for i in CARS.size():
		var local := _place_of(i).affine_inverse() * pos
		var d := Vector2(local.x, local.z * 0.62).length()
		if d < far:
			far = d
			best = i
	return best


# --- Examiner, essayer la clé, choisir ----------------------------------------------------------------------------

func _examine(i: int) -> void:
	_work("penche", 2.2, "frottement", func() -> void:
		_note("seen", i)
		game._update_objective()
		_show(i), _place_of(i).origin)


func _dead(k: int) -> void:
	var spot: Array = Scrapyard.LOOSE[k]
	_work("penche", 1.4, "choc_leger_1", func() -> void: game.hud.toast(DEAD[k % DEAD.size()]), Vector3(spot[0], 0, spot[1]))


func _show(i: int) -> void:
	var row: Array = CARS[i]
	var info: Dictionary = Data.CARS[row[0]]
	var todo: Array = row[5]
	var good := Color(0.55, 0.88, 0.58)
	var m := Modal.new(info["name"], "", 660.0, 470.0)
	game._open_modal(m)
	m.set_subtitle("%s · %d ch quand elle était neuve · %d kg" % [info["kind"], info["power"], int(info["mass"])])
	m.add_text("Moteur : il tourne à la main, il n'est pas grippé.", good)
	m.add_text("Châssis : de la rouille, mais il est droit.", good)
	for id: String in FAULTS:
		if id in todo:
			m.add_text(FAULTS[id][0], UIKit.ORANGE)
	var gone: Array = (State.WRECKS.get(row[0], {}).get("gone", []) as Array).map(func(slot: String) -> String: return (Data.PARTS[slot]["name"] as String).to_lower())
	m.add_text("Carrosserie : il manque %s." % ", ".join(gone), UIKit.ORANGE)
	if _in("tried", i):
		m.add_text("Essai de la clé : %s" % _symptom(todo))
	m.add_text("Gérard en veut %d €. « %s »" % [row[1], row[6]])
	if not _in("tried", i):
		m.add_button("Essayer la clé", _try_key.bind(m, i))
	m.add_button("La prendre pour %d € (il te restera %d €)" % [row[1], State.money - int(row[1])], _choose.bind(m, i))
	m.add_button("Chercher encore", m.close)


## Ce que répond la voiture au premier tour de clé : la première panne qui l'arrête.
static func _symptom(todo: Array) -> String:
	for id: String in FAULTS:
		if id in todo:
			return FAULTS[id][1]
	return ""


func _try_key(m: Modal, i: int) -> void:
	m.close()
	var at := _place_of(i).origin
	var todo: Array = CARS[i][5]
	var sound := "clignotant_tic"
	if not "batterie" in todo and not "fils" in todo:
		sound = "choc_leger_0" if "demarreur" in todo else "demarreur_faible"
	Son.play_at(sound, at + Vector3.UP * 0.6, 2.0)
	_work("penche", 1.6, "ui_survol", func() -> void:
		_note("tried", i)
		game.hud.toast(_symptom(todo))
		_show(i), at)


func _choose(m: Modal, i: int) -> void:
	m.close()
	take(i)


func take(i: int) -> void:
	if step() != "choix":
		return
	var id: String = CARS[i][0]
	if i != _mine:
		var old := _mine
		State.take_wreck(id)
		_ruin(i)
		_heaps[i].queue_free()
		_heaps[i] = null
		_mine = i
		game._put_player_car(_place_of(i))
		_park(old)
	State.add_money(-int(CARS[i][1]), "Voiture de la casse")
	Son.play("ui_argent", -4.0)
	game.car.stubborn = 2
	State.story["todo"] = FAULTS.keys().filter(func(f: String) -> bool: return f in CARS[i][5])
	_lay_goods()
	_go("reparer")
	game._spawn_junk()
	say("Gérard", "Tope là, elle est à toi ! Dix ans qu'elle dort ici. %s" % HINTS[_todo()[0]])


# --- La faire démarrer --------------------------------------------------------------------------------------------

func _take(what: String) -> void:
	_drop()
	_arms = Node3D.new()
	game.avatar.body.add_child(_arms)
	_arms.position = Job.HANDS
	var thing: Node3D = _goods[what]
	_goods.erase(what)
	thing.reparent(_arms, false)
	thing.transform = Transform3D(Basis(), Vector3(0, -0.10 if what == "batterie" else -0.26, 0))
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
func _work(kind: String, seconds: float, sound: String, done: Callable, at: Vector3) -> void:
	if _busy > 0.0:
		return
	_drop()
	var avatar: PlayerAvatar = game.avatar
	var to := at - avatar.global_position
	avatar.body.rotation.y = atan2(-to.x, -to.z)
	avatar.enabled = false
	avatar.body.gesture(kind, seconds)
	Son.play(sound, -6.0)
	_busy = seconds
	_then = done


## Une panne de moins : son effet sur la voiture, puis la suivante.
func _fixed(what: String) -> void:
	var car: GameCar = game.car
	match what:
		"batterie":
			car.slots["battery"] = State.make_part("battery", "std", 0.42)
			car.refresh_parts()
		"bougies":
			(car.slots["spark_plugs"] as Dictionary)["cond"] = 0.38
			car.refresh_parts()
		"pneu":
			car.fix_tires()
		"essence":
			car.fuel = 12.0
			State.fuel = 12.0
	var left := _todo().duplicate()
	left.erase(what)
	State.story["todo"] = left
	Son.play("tournevis", -6.0)
	if not left.is_empty():
		_go("reparer")
		say("Gérard", HINTS[left[0]])
		return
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
	_glance -= delta
	if _glance <= 0.0 and not _heaps.is_empty():     # derrière les montagnes, on ne les voit pas : inutile de les dessiner
		_glance = 0.4
		var eye: Vector3 = game._player_position()
		for c: Variant in _heaps:
			if c != null:
				(c as Node3D).visible = eye.distance_to((c as Node3D).global_position) < 62.0
	match step():
		"contact":
			if 2 - car.stubborn > _tries:
				_tries = 2 - car.stubborn
				game.hud.toast(TURN_ON[mini(_tries, TURN_ON.size()) - 1])
			if car.engine_running:
				_alive()
		"rentrer":
			if not _heaps.is_empty() and not Scrapyard.ZONE.grow(40.0).has_point(Vector2(car.global_position.x, car.global_position.z)):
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
		"reparer", "contact":
			var o: Vector3 = game.car.global_position
			return ["Ta voiture", Vector2(o.x, o.z)]
		"rentrer":
			var at := Homes.bay(game.home()).origin
			return ["Chez toi", Vector2(at.x, at.z)]
	return []


func objective() -> String:
	match step():
		"choix":
			var seen: int = (State.story.get("seen", []) as Array).size()
			return "Fouille la casse et examine les voitures avec %s : %s." % [Controls.label("interact"), "%d encore réparables, cachées entre les tas" % CARS.size() if seen == 0 else "%d réparable%s trouvée%s sur %d" % [seen, "s" if seen > 1 else "", "s" if seen > 1 else "", CARS.size()]]
		"reparer":
			return {"batterie": "Prends la batterie posée près de ta voiture et branche-la.", "fils": "Répare les fils rongés de ta voiture.", "demarreur": "Débloque le démarreur de ta voiture.",
				"bougies": "Nettoie les bougies de ta voiture.", "pneu": "Regonfle le pneu de ta voiture.", "essence": "Verse le jerrican dans le réservoir."}[_todo()[0]]
		"contact":
			return "Monte avec %s et démarre avec %s. Insiste !" % [Controls.label("enter"), Controls.label("throttle")]
		"rentrer":
			return "Ramène ta voiture chez toi, au %s, et rentre-la dans le garage." % Homes.address(game.home())
	return ""
