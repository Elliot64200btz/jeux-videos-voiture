class_name Jobs
extends Node3D
## Les petits boulots : gagner de l'argent à pied ou avec sa voiture. Tableau d'annonces devant le garage, patrons à leur
## poste, un boulot à la fois, arrêt propre quand on s'éloigne ou qu'une épreuve commence.

const JobYard := preload("res://scripts/jobs/job_yard.gd")
const ChoreJob := preload("res://scripts/jobs/chore_job.gd")
const HaulJob := preload("res://scripts/jobs/haul_job.gd")
const MowJob := preload("res://scripts/jobs/mow_job.gd")
const WashJob := preload("res://scripts/jobs/wash_job.gd")
const PumpJob := preload("res://scripts/jobs/pump_job.gd")
const RideJob := preload("res://scripts/jobs/ride_job.gd")
const DropJob := preload("res://scripts/jobs/drop_job.gd")
const FixJob := preload("res://scripts/jobs/fix_job.gd")
const GlassJob := preload("res://scripts/jobs/glass_job.gd")

const BOARD := Vector3(-62.4, 0.035, 53.2)
const BOARD_YAW := 1.85
const PAULETTE := Vector3(-18.3, 0.08, 41.6)
const LIFT := Vector3(-72.9, 0.045, 38.0)         # entre les deux colonnes du pont
## Où aller voir le patron quand ce n'est pas un de ceux de JobYard.POSTS.
const PLACES := {"garage": Vector3(-70.5, 0, 33.0), "scrap": Scrapyard.GERARD, "bread": PAULETTE, "parcels": PAULETTE}
const POSES := ["porter", "accroupi", "penche", "frotter", "ramasser", "pousser", "arroser"]

static var kinds := {"garage": GarageJob, "scrap": ScrapJob, "bread": DeliveryJob, "parcels": DeliveryJob,
	"flowers": ChoreJob, "posters": ChoreJob, "litter": ChoreJob, "windows": ChoreJob, "mow": MowJob, "wash": WashJob, "pump": PumpJob,
	"bins": HaulJob, "market": HaulJob, "moving": HaulJob, "wood": HaulJob, "site": HaulJob,
	"pizza": DropJob, "express": DropJob, "taxi": RideJob, "fix": FixJob, "tower": GlassJob}

const LOOKS := {
	"paulette": {"gender": 1, "skin": 1, "eyes": 1, "hair": 4, "hair_style": 1, "outfit": 1, "top": 3, "bottom": 0, "brows": 1, "beard": 0, "glasses": 1,
		"shapes": {"age": 0.82, "corpulence": 0.7, "ventre": 0.5, "joues": 0.9, "visage_large": 0.5, "bouche_large": 0.5, "nez_long": -0.3, "taille": -0.5}},
}
## Ce que dit chaque patron : bonjour (selon la réputation), fermé, plus rien aujourd'hui.
const HELLO := {
	"marcel": ["« Tu sais tenir une clé ? On va vite le savoir. »", "« Ah, te voilà. J'ai du monde, tombe la veste. »", "« Mon bras droit ! Les clients te réclament, figure-toi. »"],
	"gerard": ["« Le métal, ça se trie. Mélangé, ça vaut rien. »", "« Tiens, mon trieur. Fais gaffe aux doigts. »", "« Toi, je te laisserais les clés de la casse. Enfin… presque. »"],
	"paulette": ["« Mon livreur s'est fait une entorse. Tu as de bonnes jambes, toi ? »", "« Bonjour mon petit ! Le pain sort du four. »", "« Tout le village demande si c'est bien toi qui livres ! »"],
	"josiane": ["Paulette : « Josiane m'a laissé des colis pour le village. Elle te paie à la fin. »", "Paulette : « Les colis de Josiane sont là. Elle dit que tu es sérieux. »", "Paulette : « Josiane ne veut plus que toi pour ses colis ! »"],
	"solange": ["« Tu cherches du travail ? La commune en a plus que d'argent, mais on s'arrangera. »", "« Ah, mon employé municipal préféré ! C'est vrai, je n'en ai pas d'autre. »", "« Si tu te présentes aux élections, préviens-moi. J'aurai peur. »"],
	"lucien": ["« Un café ? Non ? Du travail, alors. J'en ai plus que de cafés. »", "« Te revoilà ! Assieds-toi. Non, en fait, reste debout, j'ai besoin de toi. »", "« Pour toi, le café est gratuit. Le travail, lui, est toujours payé. »"],
	"bernard": ["« Tu sais porter ? Alors tu sais tout faire. Enfile des gants. »", "« Encore toi ! Ton dos va bien ? On va arranger ça. »", "« Avec toi, on finira cette maison avant ma retraite. »"],
	"momo": ["« Bienvenue au Relais. Ici, on sent l'essence, mais on sourit. »", "« Salut, champion ! Il y a du monde aujourd'hui. »", "« Je pensais t'offrir une casquette. Puis j'ai vu le prix des casquettes. »"],
	"yanis": ["« Tu as le vertige ? Non ? Parfait. Oui ? On n'en parle à personne. »", "« Salut, l'acrobate ! Elles sont déjà sales. »", "« Toi, tu danses sur la nacelle. S'il te plaît, ne danse pas sur la nacelle. »"],
	"nadia": ["Nadia : « Centrale, j'écoute. Tu as une voiture et le permis ? Tu es pris. »", "Nadia : « Ah, ma voiture numéro sept ! J'ai du monde pour toi. »", "Nadia : « Les clients te demandent par ton prénom. C'est bon signe. »"],
}

var game: Node
var current: Job
var screen: JobScreen
var yard: JobYard
var _paulette: NPC
var _panel: JobPanel
var _check := 0.0
var _ending := false


func setup(owner_: Node) -> void:
	game = owner_
	_panel = JobPanel.new()
	game.hud.put_behind(_panel)
	var board := NoticeBoard.new()
	add_child(board)
	board.position = BOARD
	board.rotation.y = BOARD_YAW
	JobProps.solid(self, BOARD + Vector3(0, 1.0, 0), Vector3(1.75, 2.0, 0.18), BOARD_YAW)
	_paulette = _boss_at("Paulette", LOOKS["paulette"], PAULETTE, -PI / 2)
	ScrapJob.dress(self)
	yard = JobYard.new()
	add_child(yard)
	yard.setup(game)
	_day_check()


func _boss_at(title: String, look: Dictionary, at: Vector3, yaw: float) -> NPC:
	var n := NPC.new()
	n.position = at
	n.rotation.y = yaw
	add_child(n)
	n.setup(look, title)
	n.player = game.avatar
	return n


func hour() -> float:
	return game.world.weather.hour


# --- À chaque image ------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if game == null or not game.playing:
		return
	_check -= delta
	if _check <= 0.0:
		_check = 0.4
		_day_check()
		var me: Vector3 = game._player_position()
		_paulette.visible = JobBook.is_open("paulette", hour()) and me.distance_to(PAULETTE) < 90.0
		_paulette.process_mode = Node.PROCESS_MODE_INHERIT if _paulette.visible else Node.PROCESS_MODE_DISABLED
	if current == null:
		_panel.visible = false
		return
	if game.events.active():
		stop("epreuve")
	elif game.driving and not current.wheels:
		stop("voiture")
	elif current.reach > 0.0 and game.avatar.global_position.distance_to(current.center) > current.reach:
		stop("loin")
	else:
		current.seconds += delta
		current.tick(delta)
		if current != null and screen == null:
			_panel.show_job(current)
		else:
			_panel.visible = false


## Minuit passé, ou une nuit sur le canapé de Marcel : une nouvelle journée, de nouveaux clients.
func _day_check() -> void:
	var b := JobBook.book()
	var before: Variant = b.get("hour", -1.0)
	var now := hour()
	if before is float and float(before) >= 0.0 and now < float(before) - 1.0:
		JobBook.next_day()
		var hot := JobBook.rush()
		game.text_from(JobBook.BOSSES[JobBook.JOBS[hot]["boss"]]["name"], "J'ai un coup de feu aujourd'hui : %s, payé moitié plus. Tu viens ?" % str(JobBook.JOBS[hot]["title"]).to_lower())
	b["hour"] = now


## Place libre au sol : ni ma voiture, ni celle d'un ami ou d'un habitant.
func free_spot(at: Vector3, radius: float) -> bool:
	for car: Node3D in get_tree().get_nodes_in_group("roulants"):
		if car.is_visible_in_tree() and not is_ancestor_of(car) and car.global_position.distance_to(at) < radius:
			return false
	return game.car == null or game.car.global_position.distance_to(at) >= radius


# --- Commencer, finir, arrêter ----------------------------------------------------------------------------------

## Pourquoi on ne peut pas commencer ; vide si tout va bien.
func refusal(id: String) -> String:
	var boss: String = JobBook.JOBS[id]["boss"]
	if game.trial.active():
		return "Rends d'abord la voiture que tu essaies."
	if not JobBook.is_open(boss, hour()):
		return "C'est fermé. Reviens entre %s." % JobBook.hours_text(boss).replace(" à ", " et ")
	if JobBook.left(id) == 0:
		return "Plus rien pour aujourd'hui. Reviens demain."
	return kinds[id].hurdle(self)


func start(id: String) -> void:
	if current != null or (game.driving and not JobBook.by_car(id)) or game.events.active() or refusal(id) != "":
		return
	if game.modal != null:
		game.modal.close()
	current = kinds[id].new()
	add_child(current)
	current.setup(self, id)
	JobBook.take(id)
	current.begin()


func open_screen(s: JobScreen) -> void:
	screen = s
	s.closed.connect(_on_screen_closed.bind(s))
	game._open_modal(s)
	game.hud.visible = false


## L'écran s'est fermé sans que le travail soit fini : on s'arrête là.
func _on_screen_closed(s: JobScreen) -> void:
	if screen != s:
		return
	screen = null
	if current != null and not _ending:
		_screen_gone.call_deferred()       # une épreuve qui commence ferme d'abord la fenêtre : on attend de le savoir


func _screen_gone() -> void:
	stop("epreuve" if game.events.active() else "choix")


## Fin normale. lines : [ligne de paie, euros] ; remark : l'avis du patron.
func finish(quality: float, lines: Array, remark: String) -> void:
	if current == null or _ending:
		return
	var job := current
	var total := 0
	for l in lines:
		total += int(l[1])
	if job.id == JobBook.rush() and total > 1:
		lines = lines + [["Coup de feu du jour", total / 2]]
		total += total / 2
	total = maxi(0, total)
	State.add_money(total, JobBook.JOBS[job.id]["title"])
	JobBook.note_done(job.id, quality, total)
	var stars := JobBook.stars(job.boss)
	JobBook.add_rep(job.boss, 7.0 if quality >= 0.85 else (4.0 if quality >= 0.6 else (0.5 if quality >= 0.35 else -6.0)))
	_end()
	Son.play("ui_argent" if total > 0 else "ui_refus", -4.0, 1.0, "Interface")
	if game.modal != null:
		game.modal.close()
	game._open_modal(_result(job, quality, lines, total, remark, stars))
	game._save()


func _result(job: Job, quality: float, lines: Array, total: int, remark: String, stars: int) -> Modal:
	var m := Modal.new(JobBook.JOBS[job.id]["title"], "", 600.0, 330.0)
	var word: String = "Travail de pro !" if quality >= 0.85 else ("Bon travail." if quality >= 0.6 else ("Peut mieux faire." if quality >= 0.35 else "C'est raté…"))
	m.content.add_child(UIKit.label("%s   %d %%" % [word, int(round(quality * 100.0))], 22, Color(0.52, 0.86, 0.50) if quality >= 0.6 else Color(0.98, 0.60, 0.35)))
	m.add_text(remark, UIKit.TEXT)
	for l in lines:
		if int(l[1]) != 0:
			var row := HBoxContainer.new()
			var name_ := UIKit.label(l[0], 17, UIKit.MUTED)
			name_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(name_)
			row.add_child(UIKit.label("%+d €" % int(l[1]), 17, UIKit.TEXT if int(l[1]) > 0 else Color(0.98, 0.50, 0.38)))
			m.content.add_child(row)
	m.content.add_child(UIKit.label("Tu gagnes %d €" % total, 24, UIKit.ORANGE))
	var b: Dictionary = JobBook.BOSSES[job.boss]
	var now := JobBook.stars(job.boss)
	m.add_text("Confiance de %s : %s%s" % [b["name"], JobBook.stars_text(job.boss), "   une étoile de plus !" if now > stars else ("   une étoile perdue" if now < stars else "")])
	if now > stars and float(b["cut"]) > 0.0:
		m.add_text("Remise chez %s : %d %% sur les pièces." % [b["name"], int(round(JobBook.discount(job.boss) * 100.0))], UIKit.ORANGE)
	return m


## Arrêt en route. Ce qui est déjà gagné est payé, et rien ne reste coincé.
func stop(reason: String) -> void:
	if current == null or _ending:
		return
	var job := current
	var due := maxi(0, job.due())
	if due > 0:
		State.add_money(due, JobBook.JOBS[job.id]["title"])
		JobBook.book()["earned"] = int(JobBook.book()["earned"]) + due
	var blame := reason in ["choix", "loin", "voiture"]
	if blame:
		JobBook.add_rep(job.boss, -3.0)
	_end()
	var why: String = {"loin": "Tu t'es éloigné : le boulot s'arrête là.", "voiture": "Tu prends le volant : le boulot s'arrête là.",
		"epreuve": "L'épreuve d'abord ! Le boulot est mis de côté.", "choix": "Tu arrêtes le travail en route."}.get(reason, "Le boulot s'arrête là.")
	if game.hud != null:
		game.hud.toast(why + ("  Déjà gagné : %d €." % due if due > 0 else ""))
	game._save()


func _end() -> void:
	_ending = true
	var job := current
	current = null
	job.tidy()
	if screen != null:
		var s := screen
		screen = null
		s.close()
	job.queue_free()
	game.avatar.burden = 0.0
	_panel.visible = false
	_ending = false


# --- Ce qu'on peut faire ici --------------------------------------------------------------------------------------

## À pied : [texte, action] ou [].
func offer(at: Vector3) -> Array:
	if current != null:
		return current.offer(at)
	if _paulette.visible and at.distance_to(PAULETTE) < 2.6:
		return ["Parler à Paulette, la boulangère", talk]
	if at.distance_to(BOARD) < 2.5:
		return ["Lire le tableau d'annonces", open_board]
	var who := yard.boss_near(at)
	if who != "":
		return ["Parler à %s" % JobYard.POSTS[who][2], talk_to.bind(who)]
	return []


func talk_to(who: String) -> void:
	yard.greet(who)
	var m := Modal.new(JobYard.POSTS[who][2], "", 640.0, 330.0)
	game._open_modal(m)
	work_menu(m, who)


## L'endroit où l'on prend ce travail ; pour la centrale, le téléphone suffit.
static func place_of(id: String) -> Vector3:
	return PLACES[id] if PLACES.has(id) else JobYard.POSTS[JobBook.JOBS[id]["boss"]][0]


func talk() -> void:
	_paulette.converse(3.0, "content")
	var m := Modal.new("Paulette, la boulangère", "", 640.0, 330.0)
	game._open_modal(m)
	work_menu(m, "paulette")
	work_menu(m, "josiane")


## Page « petits boulots » dans la fenêtre d'un patron déjà ouverte (Marcel, Gérard).
func boss_page(m: Modal, boss: String, back: Callable) -> void:
	m.clear()
	m.set_subtitle("Argent : %d €" % State.money)
	work_menu(m, boss)
	m.add_button("← Retour", back)


static func greeting(boss: String) -> String:
	var n := JobBook.stars(boss)
	return HELLO[boss][0 if JobBook.rep(boss) < 1.0 else (1 if n < 3 else 2)]


## Les boulots d'un patron, dans sa fenêtre à lui ou dans une fenêtre déjà ouverte (Marcel, Gérard).
func work_menu(m: Modal, boss: String) -> void:
	m.add_text(greeting(boss), UIKit.TEXT)
	for id: String in JobBook.ORDER:
		var j: Dictionary = JobBook.JOBS[id]
		if j["boss"] != boss:
			continue
		var why := refusal(id)
		m.add_button("%s : %s" % [j["title"], j["gain"]] if why == "" else j["title"], brief.bind(id), why == "" and (not game.driving or JobBook.by_car(id)))
		if why != "":
			m.add_text(why)
	if game.driving and not JobBook.ORDER.any(func(id: String) -> bool: return JobBook.JOBS[id]["boss"] == boss and JobBook.by_car(id)):
		m.add_text("Descends d'abord de voiture : ici, on travaille à pied.", UIKit.ORANGE)
	if HELLO.has(boss):
		m.add_text("Confiance : %s" % JobBook.stars_text(boss))


## La première fois, le patron explique tout ; ensuite on y va directement.
func brief(id: String) -> void:
	if JobBook.help(id) < 2:
		start(id)
		return
	var m := Modal.new(JobBook.JOBS[id]["title"], "", 660.0, 340.0)
	game._open_modal(m)
	for line: String in kinds[id].lesson(id):
		m.add_text(line, UIKit.TEXT if line.begins_with("«") or line.contains(" : «") else UIKit.MUTED)
	m.add_button("C'est parti !", start.bind(id))


# --- Tableau d'annonces et carte ------------------------------------------------------------------------------------

func open_board() -> void:
	var m := Modal.new("Petits boulots", "Vingt et une façons de gagner sa vie. Choisis une annonce : la petite carte t'y emmène. Elles sont aussi dans ton téléphone.", 760.0, 520.0)
	game._open_modal(m)
	for id: String in JobBook.ORDER:
		var j: Dictionary = JobBook.JOBS[id]
		var boss: String = j["boss"]
		var why := refusal(id)
		m.add_button("%s   ·   %s   ·   %s" % [j["title"], j["gain"], JobBook.stars_text(boss)], _go_to.bind(m, id))
		m.add_text("%s %s, de %s. %s" % [JobBook.BOSSES[boss]["name"], JobBook.BOSSES[boss]["place"], JobBook.hours_text(boss),
			j["about"] if why == "" else why], UIKit.MUTED if why == "" else Color(0.98, 0.66, 0.40))
	var earned := int(JobBook.book()["earned"])
	if earned > 0:
		m.add_text("Gagné avec les petits boulots : %d €." % earned, UIKit.ORANGE)


func _go_to(m: Modal, id: String) -> void:
	m.close()
	if JobBook.JOBS[id]["boss"] == "nadia":
		brief(id)
		return
	var p := place_of(id)
	game._on_place_chosen([JobBook.JOBS[id]["title"], Vector2(p.x, p.z)])


func markers() -> Array:
	if current != null:
		return current.goals().map(func(g: Array) -> Array: return [g[0], Color(0.52, 0.92, 0.80), g[1], "•", true])
	return [[Vector2(BOARD.x, BOARD.z), Color(0.52, 0.92, 0.80), "Petits boulots", "B"],
		[Vector2(PAULETTE.x, PAULETTE.z), Color(0.98, 0.80, 0.52), "Boulangerie", "L"],
		[Vector2(JobYard.POSTS["solange"][0].x, JobYard.POSTS["solange"][0].z), Color(0.98, 0.80, 0.52), "Mairie", "S"],
		[Vector2(JobYard.SITE.x, JobYard.SITE.z), Color(0.98, 0.80, 0.52), "Chantier", "H"]]


## Ce que voient les amis au-dessus de ma tête.
func doing() -> String:
	return current.doing() if current != null else ""


## Mon geste et ce que je porte, pour les amis : « porter:cagette ».
func pose() -> String:
	var kind: String = game.avatar.body.gesture_kind if current != null else ""
	return "%s:%s" % [kind, current.carried] if kind != "" else ""


## Le geste d'un ami au travail. Tout est contrôlé : rien d'inconnu n'est joué ni montré.
static func show_on(body: Humanoid, text: String) -> void:
	if body == null:
		return
	var old := body.get_node_or_null("Porte")
	if old != null:
		old.free()
	var words := text.split(":")
	if not words[0] in POSES:
		if body.gesture_kind != "":
			body.stop_gesture()
		return
	body.gesture(words[0])
	if words.size() > 1 and words[1] != "" and JobProps.has(words[1]):
		var m := JobProps.make(words[1])
		m.name = "Porte"
		body.add_child(m)
		m.position = Job.HANDS + Vector3(0, Job.grip(m), 0)
		if words[0] == "pousser":                # au sol, devant lui
			m.position = Vector3(0, 0.02, -0.82 if words[1] == "poubelle" else -1.2)
