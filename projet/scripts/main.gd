extends Node3D
## Chef d'orchestre : accueil, partie, à pied ou au volant, PNJ, boutiques, course, conseils.

const MotorStand := preload("res://scripts/motor/motor_stand.gd")
const MotorBench := preload("res://scripts/ui/motor_bench.gd")
const Story := preload("res://scripts/story/story.gd")
const Homes := preload("res://scripts/world/homes.gd")
const Phone := preload("res://scripts/phone/phone.gd")
const CityPlan := preload("res://scripts/world/city_plan.gd")
const PhoneBook := preload("res://scripts/phone/phone_book.gd")
const FriendPost := preload("res://scripts/phone/friend_post.gd")
const Deals := preload("res://scripts/phone/deals.gd")
const Taxi := preload("res://scripts/phone/taxi.gd")
const Dealership := preload("res://scripts/dealer/dealership.gd")
const Trial := preload("res://scripts/dealer/trial.gd")
const Sellers := preload("res://scripts/dealer/sellers.gd")
const Finds := preload("res://scripts/dealer/finds.gd")
const CAR_START := Vector3(-75, 0.1, 58)
const SETTINGS_PATH := "user://settings.cfg"
## Ce que disent les passants, et de quel air.
const PASSERBY_LINES := {
	"Belle journée pour bricoler, non ?": "content",
	"Votre voiture fait un de ces bruits…": "etonne",
	"Gérard, à la casse, il a de tout. Il suffit de fouiller.": "content",
	"Kévin se vante encore au départ de la course. Quelqu'un devrait le calmer.": "amuse",
	"Doucement près de la place, il y a des enfants.": "serieux",
	"Ma première voiture, c'était une petite rouge. Rouillée aussi.": "content",
	"Marcel répare tout. Sauf sa cafetière.": "amuse",
}

var world: World
var camera: CameraRig
var view: View3D
var hud: HUD
var car: GameCar
var avatar: PlayerAvatar
var events: Events
var shops: Shops
var meet: Meet
var police: Police
var care: FireCare
var guide: Guide
var online: Online
var chat: Chat
var _destination: Array = []             # lieu choisi sur la carte : [nom, position], et le numéro du joueur si c'est un ami
var _guide_wait := 0.0
var _slow_time := 0.0                    # surveillance de la fluidité
var _frames := 0
var _sharpness := 1.0
var race: Race
var cars: Array = []                     # voitures dont les passants se méfient
var traffic: Traffic
var street: StreetCars
var _boarding := false                 # il va à la portière, monte ou descend
var entry: CarEntry                    # gestes de montée ou de descente en cours
var _at_wheel := false                 # vue du conducteur
var _seat_of: GameCar
var walkers: Array = []
var marcel: NPC
var story: Node                          # le début de l'histoire ; null une fois terminé
var stand: MotorStand                    # le banc moteur, dans le garage
var gerard: NPC
var _digging := false
var junk: Array = []
var debris: Array = []                   # pièces arrachées, à ramasser à pied
var modal: Modal
var playing := false
var driving := false

var _menu: StartMenu
var _modal_layer: CanvasLayer
var _preview: GameCar
var _previewed := ""                     # voiture montrée à l'accueil (vide : la mienne)
var _preview_person: NPC
var _donor := {}
var _donor_root: Node
var _donor_id := ""
var jobs: Jobs                           # petits boulots
var courier: FriendPost                  # numéro, amis et messages du téléphone
var deals: Deals                         # petites annonces en cours
var taxi: Taxi
var trial: Trial                         # essai d'une voiture prêtée
var dealership: Dealership
var finds: Finds                         # voitures oubliées dans les lieux abandonnés
var sellers: Sellers                     # voitures vendues entre particuliers
var _interaction := Callable()
var _autosave := 20.0
var _gearbox_auto := true
var _was_running := false
var _driver: Humanoid
var _quality := Plateforme.profile.quality
var _fps := Plateforme.profile.fps      # choix du joueur ; le jeu ralentit de lui-même quand il passe derrière
var _aid := 0
var _volume := 100
var _inside := 0.0
var _editing := false
var _away := false                       # une autre application est devant
var _name := ""                          # nom montré aux amis
var _badge := ""                         # numéro tiré au hasard, pour reconnaître cet ordinateur dans une partie
var _updater := Updater.new()
var _alone := true                       # les mises à jour s'installent toutes seules


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_fps = Plateforme.allowed_fps(int(cfg.get_value("video", "max_fps", _fps)))
		# jusqu'à la 0.4, il n'y avait que trois niveaux : « quality » 0 à 2
		_quality = clampi(int(cfg.get_value("video", "image", int(cfg.get_value("video", "quality", _quality - 1)) + 1)), 0, Graphics.NAMES.size() - 1)
		_aid = clampi(int(cfg.get_value("jeu", "aides", 0)), 0, 2)
		_volume = clampi(int(cfg.get_value("jeu", "volume", 100)), 0, 100)
		_name = str(cfg.get_value("amis", "nom", ""))
		_badge = str(cfg.get_value("amis", "carte", ""))
		_alone = bool(cfg.get_value("jeu", "maj_seules", true))
		_apply_volume()
	Engine.max_fps = _fps
	world = World.new()
	add_child(world)
	world.build()
	view = View3D.new()
	add_child(view)
	Graphics.apply(_quality, view, world.environment, world.sun)
	world.scenery.set_quality(_quality)
	camera = CameraRig.new()
	add_child(camera)
	world.weather.camera = camera.cam
	_modal_layer = CanvasLayer.new()
	_modal_layer.layer = 10
	add_child(_modal_layer)
	add_child(_updater)
	_updater.alone = _alone
	_updater.changed.connect(_on_update_changed)
	if get_tree().current_scene == self and DisplayServer.get_name() != "headless":
		_updater.check()
	# le film d'ouverture, au tout premier lancement (jamais pendant les essais automatiques, ni sur un téléphone :
	# dix voitures à la fois, c'est beaucoup de mémoire ; le bouton de l'accueil reste là pour qui veut le voir)
	if get_tree().current_scene == self and DisplayServer.get_name() != "headless" and not Plateforme.is_mobile() and not bool(cfg.get_value("jeu", "film_vu", false)):
		_watch_film()
	else:
		_open_menu()


## Le film d'ouverture, puis l'accueil.
func _watch_film() -> void:
	if _menu != null:
		_menu.queue_free()
		_menu = null
	if _preview != null:
		_preview.visible = false
	if _preview_person != null:
		_preview_person.visible = false
	Son.radio_on = false
	set_process(false)
	set_physics_process(false)
	camera.set_process(false)
	var cinema := Cinema.new(self)
	cinema.over.connect(func() -> void:
		var cfg := ConfigFile.new()
		cfg.load(SETTINGS_PATH)
		cfg.set_value("jeu", "film_vu", true)
		cfg.save(SETTINGS_PATH)
		set_process(true)
		set_physics_process(true)
		camera.set_process(true)
		camera.cam.current = true
		world.weather.camera = camera.cam
		if _preview != null:
			_preview.visible = true
		if _preview_person != null:
			_preview_person.visible = true
		_open_menu())
	add_child(cinema)


func _exit_tree() -> void:
	if _donor_root != null:
		_donor_root.free()
		_donor_root = null


## Ma maison : celle de ma partie, ou la voisine si un ami y habite déjà.
func home() -> int:
	return online.home if online != null and online.home >= 0 else State.home


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and playing:
		jobs.stop("quitte")
		_save()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_step_back(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_step_back(false)


## Une autre application passe devant : pause et ralenti, pour ne pas chauffer l'ordinateur pour rien.
func _step_back(away: bool) -> void:
	if not is_inside_tree() or get_tree().current_scene != self:
		return
	_away = away
	if together():                           # entre amis, le monde continue : ma voiture finit sa course en roue libre
		Engine.max_fps = 30 if away else _fps
		return
	if away and playing and modal == null and not (story != null and story.filming) and not _editing and not get_tree().paused:
		_open_pause()
	Engine.max_fps = 10 if away else _fps


# --- Accueil ----------------------------------------------------------------------------

## Le téléchargement s'est terminé pendant la partie.
func _on_update_changed() -> void:
	if _updater.state == Updater.READY and _menu == null and hud != null:
		hud.toast("La mise à jour %s est prête : elle s'ouvrira au prochain lancement du jeu." % _updater.latest)


func _open_menu() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	camera.menu_center = CAR_START
	camera.mode = "menu"
	_menu = StartMenu.new()
	_menu.updater = _updater
	_menu.mine = State.has_save() and State.load_game()
	_menu.selection_changed.connect(_show_preview)
	_menu.new_game.connect(_begin_story)
	_menu.resume_game.connect(_on_resume)
	_menu.with_friends.connect(_on_with_friends)
	_menu.quit_game.connect(func(): get_tree().quit())
	_menu.other_game.connect(func() -> void:
		if State.swap_games():
			get_tree().reload_current_scene())
	_menu.edit_person.connect(_edit_in_menu)
	_menu.person_changed.connect(func(edited: Dictionary) -> void:
		State.character = edited.duplicate(true)
		State.save_game())
	_menu.watch_film.connect(_watch_film)
	add_child(_menu)
	Son.radio_on = false


## La voiture et le personnage de l'accueil. id vide : ma voiture, comme je l'ai laissée ; sinon une épave à choisir.
func _show_preview(id: String, look: Dictionary) -> void:
	if _preview == null or _previewed != id:
		if _preview != null:
			_preview.queue_free()
		var where := Transform3D(Basis(Vector3.UP, PI), CAR_START)
		if id == "":
			_preview = _make_car(State.car_id, State.slots.duplicate(true), _appearance().duplicate(true), where, State.impacts.duplicate(true))
		else:
			_preview = _make_car(id, State.wreck_slots(id), State.wreck_look(id), where, State.wreck_impacts(id))
		_preview.damage_enabled = false
		_previewed = id
	if _preview_person == null:
		_preview_person = NPC.new()
		_preview_person.position = CAR_START + Vector3(1.75, -0.08, 1.3)
		_preview_person.rotation.y = PI
		add_child(_preview_person)
		_preview_person.setup(look)
	else:
		_preview_person.body.build(look)


## Éditeur de personnage depuis l'accueil.
func _edit_in_menu(look: Dictionary) -> void:
	_preview_person.set_process(false)
	_preview_person.body.rotation.y = 0.0
	var editor := CharacterEditor.new(look, _preview_person.body, camera)
	editor.done.connect(func(edited: Dictionary) -> void:
		_preview_person.set_process(true)
		_menu.set_look(edited))
	_modal_layer.add_child(editor)


## Se changer en cours de partie : dehors ou devant le miroir du garage, à pied.
func _edit_person() -> void:
	if modal != null:
		modal.close()
	get_tree().paused = not together()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.visible = false
	avatar.enabled = false
	avatar.body.visible = true
	var editor := CharacterEditor.new(State.character, avatar.body, camera)
	_editing = true
	editor.done.connect(func(edited: Dictionary) -> void:
		_editing = false
		State.character = edited
		if _driver != null:
			_driver.queue_free()
		_driver = _add_driver(car, State.character)
		get_tree().paused = false
		hud.visible = true
		avatar.enabled = true
		_capture_mouse()
		_save())
	_modal_layer.add_child(editor)


## Nouvelle partie : je crée mon personnage, puis le taxi me dépose à la casse.
func _begin_story(look: Dictionary, after := Callable()) -> void:
	_preview_person.set_process(false)
	_preview_person.body.rotation.y = 0.0
	var editor := CharacterEditor.new(look, _preview_person.body, camera)
	editor.done.connect(func(edited: Dictionary) -> void:
		Story.begin(edited)
		_start_game(after))
	_modal_layer.add_child(editor)


## Commence tout de suite, au volant d'une épave déjà en marche, sans histoire (essais).
func _on_new_game(id: String, look: Dictionary) -> void:
	State.new_game(id, look)
	_start_game()


func _on_resume() -> void:
	if State.load_game():
		_start_game()


## « Jouer avec des amis » depuis l'accueil : ma partie s'ouvre (ou commence), puis l'écran des amis.
func _on_with_friends(look: Dictionary) -> void:
	if not _menu.mine:
		_begin_story(look, _open_online)
		return
	if State.load_game():
		_start_game(_open_online)


# --- Mise en place de la partie ------------------------------------------------------------

func _appearance() -> Dictionary:
	return State.look()


func _saved_transform() -> Transform3D:
	var t: Array = State.car_transform
	if t.size() == 4:
		var where := Transform3D(Basis(Vector3.UP, float(t[3])), Vector3(float(t[0]), float(t[1]) + 0.1, float(t[2])))
		return where if not World.GarageDecor.blocks(where) else Transform3D(Basis(Vector3.UP, PI), Vector3(-80, 0.12, 40))
	return Transform3D(Basis(Vector3.UP, PI), CAR_START)


func _make_car(id: String, slots: Dictionary, look: Dictionary, where: Transform3D, dents := []) -> GameCar:
	var c := GameCar.new()
	c.configure(id, slots, look, dents)
	add_child(c)
	c.teleport(where)
	c.park()
	c.part_lost.connect(_on_part_lost)
	return c


## Une pièce arrachée reste sur la route : on peut descendre la ramasser.
func _on_part_lost(_slot: String, part: Dictionary, body: RigidBody3D) -> void:
	part["cond"] = maxf(float(part["cond"]), 0.05)
	debris.append({"part": part, "body": body})
	if debris.size() > 12:
		var first: Dictionary = debris.pop_front()
		if is_instance_valid(first["body"]):
			first["body"].queue_free()
	if playing and driving and body.global_position.distance_to(car.global_position) < 6.0:
		hud.toast("Tu as perdu une pièce : %s !" % Data.PARTS[part["type"]]["name"].to_lower())
		_tip_once("debris", "Une pièce arrachée ? Arrête-toi, descends et ramasse-la : redressée, elle peut resservir.")


func _pick_up(entry: Dictionary) -> void:
	avatar.body.gesture("ramasser", 1.2)
	debris.erase(entry)
	if is_instance_valid(entry["body"]):
		entry["body"].queue_free()
	State.add_to_inventory(entry["part"])
	Son.play("morceau", -8.0)
	hud.toast("%s : ramassé, dans ton coffre." % Data.PARTS[entry["part"]["type"]]["name"])
	_save()


func _add_driver(target: GameCar, look: Dictionary) -> Humanoid:
	var h := Humanoid.new()
	target.add_child(h)
	h.build(look)
	h.drive(target.model, target)
	Graphics.set_inside(h)
	return h


## « after » est appelé quand le joueur a la main (après le film de l'arrivée s'il y en a un).
func _start_game(after := Callable()) -> void:
	_menu.queue_free()
	_menu = null
	if _preview != null:
		_preview.queue_free()
		_preview = null
	if _preview_person != null:
		_preview_person.queue_free()
		_preview_person = null

	hud = HUD.new()
	add_child(hud)
	Plateforme.follow(self)
	if not Son.radio_changed.is_connected(_on_radio):
		Son.radio_changed.connect(_on_radio)
	hud.minimap.load_world(world)

	_put_player_car(_saved_transform())

	avatar = PlayerAvatar.new()
	add_child(avatar)
	avatar.setup(State.character)

	_spawn_people()
	world.city.tower.game = self
	world.city.life.village = walkers.duplicate()
	world.city.life.camera = camera.cam
	walkers.append_array(world.city.life.populate(self))
	world.city.shared = func() -> float: return online.clock * 0.001 if online.active() else -1.0
	_spawn_traffic()
	_spawn_junk()
	for w in walkers:
		w.cars = cars
		w.player = avatar
		w.neighbours = walkers
	for npc in [marcel, gerard]:
		npc.player = avatar
	traffic.player_car = car
	traffic.avatar = avatar
	traffic.walkers = walkers
	traffic.camera = camera.cam
	traffic.fill()
	street = StreetCars.new()
	add_child(street)
	street.setup(world)
	street.player = car
	street.knocked.connect(_on_street_car)
	traffic.parked = street.cars

	events = Events.new()
	add_child(events)
	events.setup(self)
	race = events.race
	shops = Shops.new()
	add_child(shops)
	shops.setup(self)
	meet = Meet.new()
	add_child(meet)
	meet.setup(self)
	care = FireCare.new()
	care.setup(self)
	add_child(care)
	police = Police.new()
	add_child(police)
	police.setup(self)
	guide = Guide.new(world)
	online = Online.new()
	add_child(online)
	online.setup(self)
	jobs = Jobs.new()
	add_child(jobs)
	jobs.setup(self)
	courier = FriendPost.new()
	courier.pseudo = _name
	courier.news.connect(_on_phone_news)
	add_child(courier)
	deals = Deals.new()
	add_child(deals)
	deals.setup(self)
	taxi = Taxi.new()
	add_child(taxi)
	taxi.setup(self)
	trial = Trial.new()
	add_child(trial)
	trial.setup(self)
	dealership = Dealership.new()
	add_child(dealership)
	dealership.setup(self, world.city.showroom)
	sellers = Sellers.new()
	add_child(sellers)
	sellers.setup(self)
	finds = Finds.new()
	add_child(finds)
	finds.setup(self)
	online.pseudo = _name
	online.badge = _badge
	hud.put_behind(NameTags.new(online))
	chat = Chat.new(online)
	add_child(chat)

	world.weather.running = true
	world.weather.set_hour(State.clock)
	world.weather.changed.connect(func(text: String): hud.toast("Météo : " + text.to_lower()))
	playing = true
	driving = true
	_set_driving(false)
	_capture_mouse()
	_settle_home()
	if Story.pending():
		story = Story.new()
		add_child(story)
		story.setup(self)
	else:
		_welcome()
	_update_objective()
	if story != null:
		story.open(after)
	elif after.is_valid():
		after.call()


## Met la voiture courante du joueur sur la carte, à la place de la précédente.
func _put_player_car(where: Transform3D) -> void:
	var old := car
	car = _make_car(State.car_id, State.slots, _appearance(), where, State.impacts)
	car.is_player = true
	car.audio.detail = true
	car.use_fuel = true
	car.thirst = Shops.THIRST
	car.aid = AIDS[_aid][1]
	car.fuel = State.fuel
	car.impact.connect(_on_impact)
	car.struck.connect(_on_struck)
	car.tire_burst.connect(_on_tire_burst)
	_gearbox_auto = not car.manual_gearbox
	_driver = _add_driver(car, State.character)
	camera.car = car
	list_cars()
	if traffic != null:
		traffic.player_car = car
	if street != null:
		street.player = car
	if old != null:
		old.queue_free()


## Voitures dont les passants se méfient : la mienne, celles des amis, et mes adversaires pendant une épreuve.
func list_cars(rivals: Array = []) -> void:
	cars.clear()
	cars.append(car)
	cars.append_array(rivals)
	if online != null:
		for p: RemotePlayer in online.players.values():
			if p.car != null:
				cars.append(p.car)


## Prend une autre voiture du garage ; celle qu'on laisse y retourne.
func change_car(index: int, where: Transform3D) -> void:
	_pack()
	State.switch_car(index)
	if driving:
		_set_driving(false)
	_put_player_car(where)
	_set_driving(true)
	_update_objective()
	_save()


func _npc(title: String, look: Dictionary, pos: Vector3, angle: float) -> NPC:
	var n := NPC.new()
	n.position = pos
	n.rotation.y = angle
	add_child(n)
	n.setup(look, title)
	return n


func _spawn_people() -> void:
	stand = MotorStand.new()
	stand.position = MotorStand.PLACE
	add_child(stand)
	marcel = _npc("Marcel", Humanoid.known("Marcel"), Vector3(-69, 0.05, 30.2), PI)
	gerard = _npc("Gérard", Humanoid.known("Gérard"), Scrapyard.GERARD, 0.0)
	for i in world.walk_paths.size():
		var path: PackedVector3Array = world.walk_paths[i]
		for k in 2:
			var w := NPC.new()
			w.path = path
			w.walk_speed = randf_range(1.0, 1.45)
			add_child(w)
			w.setup(Humanoid.random_look())
			w.start_at((k * path.size() / 2 + i) % path.size())
			walkers.append(w)


func _spawn_traffic() -> void:
	traffic = Traffic.new()
	add_child(traffic)
	traffic.setup(world)
	traffic.bumped.connect(_on_bumped)


const ANGRY := ["« Mais t'as eu ton permis où ?! »", "« Ma voiture ! Elle sortait du garage ! »", "« Oh ! Les freins, tu connais ? »",
	"« Bravo, champion. Et le constat, on le fait quand ? »", "« T'as rien de cassé ? … Moi si. »"]


## Accrochage avec un automobiliste : il descend la vitre, et le constat coûte cher.
func _on_bumped(_other: TrafficCar, strength: float) -> void:
	if not driving or race.state != "idle":
		return
	if strength > 2.0:
		var cost := mini(State.money, int(clampf(strength * 6.0, 10.0, 120.0)))
		if cost > 0:
			State.add_money(-cost, "Constat d'accident")
		hud.toast("%s%s" % [ANGRY[randi() % ANGRY.size()], "      Constat : −%d €" % cost if cost > 0 else ""])


const NEIGHBOURS := ["« Hé ! C'est la voiture de ma belle-mère ! »", "« J'ai tout vu depuis la fenêtre, hein. »",
	"« Elle bougeait même pas, comment t'as fait ? »", "« Trente ans qu'elle est garée là. Trente ans. »"]


## Une voiture garée vient d'être emboutie : un voisin a forcément tout vu.
func _on_street_car(_who: Node3D, strength: float) -> void:
	if not driving or race.state != "idle":
		return
	var cost := mini(State.money, int(clampf(strength * 7.0, 10.0, 140.0)))
	if cost > 0:
		State.add_money(-cost, "Constat d'accident")
	hud.toast("%s%s" % [NEIGHBOURS[randi() % NEIGHBOURS.size()], "      Constat : −%d €" % cost if cost > 0 else ""])


# --- Casse : pièces à fouiller dans les tas ---------------------------------------------------

const HEAP_NAMES := ["en face de l'entrée", "près des bennes", "à gauche du portail", "au milieu de l'allée", "plus loin dans l'allée", "tout au fond"]

func _spawn_junk() -> void:
	for entry in junk:
		if entry["node"] != null:
			entry["node"].queue_free()
	junk.clear()
	var types: Array = ["headlight_r", "spark_plugs", "air_filter", "battery"]
	var others: Array = ["exhaust", "alternator", "radiator", "headlight_l", "hood", "bumper_f", "bumper_r",
		"tires", "brakes", "suspension", "turbo", "engine"]
	others.shuffle()
	# Gérard met de côté ce qui manque à ta voiture
	for slot in Data.car_slots(State.car_id):
		if State.slots.get(slot) == null and not slot in ["turbo", "spoiler"] and not slot in types:
			types.append(slot)
			others.erase(slot)
	types.append_array(others)
	# une pièce est visible au pied de chaque tas (d'abord ce qui manque à ta voiture), les autres sont dessous
	var tops: Array = []
	var under: Array = []
	for i in world.yard.spots.size():
		(under if i % 4 else tops).append(i)
	tops.shuffle()
	under.shuffle()
	var order := tops + under
	for i in order.size():
		var type: String = types[i % types.size()]
		var sport: bool = randf() < 0.18 and Data.PARTS[type].has("sport")
		var cond := randf_range(0.6, 0.9) if type == "headlight_r" else randf_range(0.3, 0.92)
		var part := State.make_part(type, "sport" if sport else "std", cond)
		if type in CarModel.PAINTED:              # elle vient d'une autre voiture : autre teinte, autre rouille
			part["paint"] = (Data.PAINT_COLORS.values().pick_random() as Color).to_html(false)
			part["rust"] = snappedf(randf_range(0.10, 0.62), 0.01)
		var price := Data.part_price(type, part["tier"], part["cond"])
		junk.append({"part": part, "price": price, "node": null, "at": world.yard.spots[order[i]], "heap": world.yard.heap_of[order[i]]})
		if i < tops.size():
			_unearth(junk[-1])


func _unearth(entry: Dictionary) -> void:
	var node := _part_visual(entry["part"], entry["price"])
	node.position = entry["at"]
	add_child(node)
	entry["node"] = node


## Le tas de pièces à portée de main, -1 sinon.
func _heap_near(pos: Vector3, reach: float) -> int:
	for i in Scrapyard.HEAPS.size():
		var h: Array = Scrapyard.HEAPS[i]
		if Vector2(pos.x - h[0], pos.z - h[1]).length() < float(h[2]) + reach:
			return i
	return -1


func _dig(heap: int) -> void:
	if _digging:
		return
	_digging = true
	var h: Array = Scrapyard.HEAPS[heap]
	avatar.enabled = false
	avatar.body.rotation.y = atan2(avatar.global_position.x - h[0], avatar.global_position.z - h[1])
	avatar.body.gesture("accroupi", 2.4)
	Son.play("frottement", -8.0)
	get_tree().create_timer(1.1).timeout.connect(Son.play.bind("vis_tombe", -8.0))
	await get_tree().create_timer(2.4).timeout
	_digging = false
	avatar.body.stop_gesture()
	avatar.enabled = modal == null and not driving
	var hidden := junk.filter(func(e: Dictionary) -> bool: return e["heap"] == heap and e["node"] == null)
	if hidden.is_empty():
		return
	var found: Dictionary = hidden[0]
	_unearth(found)
	Son.play("choc_leger_0", -6.0)
	hud.toast("Trouvé : %s (%s), %d €" % [Data.part_label(found["part"]).to_lower(), Data.condition_word(found["part"]["cond"]), JobBook.price("gerard", found["price"])])


func _donor_mesh(part_name: String) -> MeshInstance3D:
	if _donor_root != null and _donor_id != State.car_id:
		_donor_root.free()
		_donor_root = null
		_donor.clear()
	if _donor_root == null:
		_donor_id = State.car_id
		_donor_root = load("res://assets/cars/%s.glb" % _donor_id).instantiate()
		for m in _donor_root.find_children("*", "MeshInstance3D", true, false):
			_donor[str(m.name)] = m
	return _donor.get(part_name)


## Une pièce à vendre et son étiquette. « room » : place disponible, en mètres (au-delà, la pièce est réduite).
func _part_visual(part: Dictionary, price: int, room := 9.0) -> Node3D:
	var holder := Node3D.new()
	var type: String = part["type"]
	var donor := _donor_mesh(type)
	if donor != null:
		var mi: MeshInstance3D = donor.duplicate()
		var box := mi.mesh.get_aabb()
		# portières et ailes couchées face vers le haut, hayon à plat, pot en travers
		var lay := Basis()
		if type.begins_with("door") or type.begins_with("fender"):
			lay = Basis(Vector3.BACK, -PI / 2 if type.ends_with("l") else PI / 2)
		elif type == "exhaust":
			lay = Basis(Vector3.UP, PI / 2)
		elif type == "trunk" and box.size.y > box.size.z:
			lay = Basis(Vector3.RIGHT, -PI / 2)
		box = Transform3D(lay, Vector3.ZERO) * box
		var s := minf(1.0, room / maxf(box.size.x, box.size.z))
		mi.transform = Transform3D(lay.scaled(Vector3.ONE * s), -box.get_center() * s + Vector3(0, box.size.y * s * 0.5 + 0.01, 0))
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, CarModel.loose(mi.mesh.surface_get_material(i)))
		if type in CarModel.PAINTED:
			mi.set_instance_shader_parameter("panel_color", Color(Color.html(part.get("paint", "8c8f92")), 1.0))
			mi.set_instance_shader_parameter("panel_rust", float(part.get("rust", 0.1)))
		mi.set_instance_shader_parameter("part_offset", donor.position)
		var cond := float(part["cond"])
		mi.set_instance_shader_parameter("part_worn", clampf((0.42 - cond) / 0.42 if type.contains("light") else (0.95 - cond) * 0.9, 0.0, 0.85))
		mi.set_instance_shader_parameter("part_glow", 0.0)
		holder.add_child(mi)
	else:
		LooseParts.build(holder, part, _donor_id, _donor)
	for mi: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 38.0
		mi.lod_bias = 0.5
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var label := Label3D.new()
	label.text = "%s\n%s · %d €" % [Data.part_label(part), Data.condition_word(part["cond"]), price]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.pixel_size = 0.0042
	label.outline_size = 16
	label.position.y = 0.78
	label.visibility_range_end = 9.0
	holder.add_child(label)
	return holder


# --- Boucle de jeu -----------------------------------------------------------------------

func _process(delta: float) -> void:
	if not playing:
		return
	_watch_fluidity(delta)
	_autosave -= delta
	if _autosave <= 0.0:
		_autosave = 20.0
		_save()
	var found := _find_interaction()
	_interaction = found[1]
	var prompt: String = found[0]
	if race.state == "running":
		prompt = race.hint()
	elif events.watching:
		prompt = "[%s] Voir le classement      [%s] Suivre quelqu'un d'autre" % [Controls.label("interact"), Controls.label("camera")]
		_interaction = events.stop_watching
	hud.set_prompt(prompt if modal == null else "")
	hud.set_money(State.money)
	_update_dash()
	care.update(delta)
	events.update_hud()
	_update_minimap()
	_context_tips()
	_mind_gates()
	_update_lights()
	_update_sound(delta)
	if entry != null:
		_follow_entry(delta)
	var own_eyes := camera.mode == "foot" and camera.foot_view == 1 and entry != null and (entry.boarding or entry.clock > 0.7)
	_driver.visible = (driving or entry != null) and not own_eyes and not (camera.mode == "car" and camera.car_view == 3 and not camera.gliding()) and not modal is Workshop
	var at_wheel: bool = driving and camera.mode == "car" and camera.car_view == 3 and not modal is Workshop
	if at_wheel != _at_wheel or _seat_of != car:
		_at_wheel = at_wheel
		_seat_of = car
		car.model.set_cockpit(at_wheel)

	if car.manual_gearbox == _gearbox_auto:
		_gearbox_auto = not car.manual_gearbox
		hud.toast("Boîte automatique" if _gearbox_auto else
			"Boîte manuelle : %s pour monter, %s pour descendre" % [Controls.label("shift_up"), Controls.label("shift_down")])
	if meet.opened and not events.active() and State.races > 0:
		_tip_once("meet", "Ce soir, rassemblement au Relais 107, la lettre R sur la carte : garage ouvert, pièces d'occasion et concours de la plus belle voiture !")
	if driving and _was_running and not car.engine_running:
		hud.toast("Le moteur a calé ! Appuie sur %s pour relancer." % Controls.label("throttle"))
	_was_running = car.engine_running
	if driving:
		State.odometer += car.linear_velocity.length() * delta * 0.001
		if car.fuel < 5.0 and not events.active():
			_tip_once("fuel", "Tu roules sur la réserve ! Le Relais 107 est sur la nationale, au sud-est : la lettre E sur la carte.")
	if driving and not car.engine_running and modal == null and Input.is_action_just_pressed("throttle"):
		var error := car.start_engine()
		if error != "":
			hud.toast(error)
	if car.global_position.y < world.region.height(car.global_position.x, car.global_position.z) - 6.0:
		_reset_car()


func _physics_process(_delta: float) -> void:
	if playing:
		world.region.track(_player_position())


func _on_radio(text: String) -> void:
	if hud != null:
		hud.toast("♪  " + text)


## Conducteurs prudents : feux allumés la nuit, sous la pluie et dans le brouillard.
func _update_lights() -> void:
	var dim := world.night > 0.35 or world.rain > 0.2 or world.weather.fog > 0.004
	traffic.lights = dim
	traffic.wet = world.weather.wet
	for other in cars:
		if other != car and is_instance_valid(other) and other.follower == null and other.lights_on != dim:
			other.set_lights(dim)
	if driving and world.night > 0.5 and not car.lights_on:
		_tip_once("lights", "Il fait nuit : allume tes phares avec %s." % Controls.label("lights"))


func _update_sound(delta: float) -> void:
	var inside := 1.0 if driving and camera.mode == "car" and camera.car_view == 3 else 0.0
	_inside = move_toward(_inside, inside, delta * 4.0)
	Son.set_scene(_inside, world.night, world.rain)
	Son.place_radio(driving, camera.cam.global_position.distance_to(car.global_position), car.cond("battery") > 0.08, delta)


func _player_position() -> Vector3:
	return car.global_position if driving else avatar.global_position


func _car_in_garage() -> bool:
	return meet.has_car() or World.GARAGE_ZONE.has_point(Vector2(car.global_position.x, car.global_position.z))


func _find_interaction() -> Array:
	var none := ["", Callable()]
	if modal != null or events.active():
		return none
	if story != null:
		var next: Array = story.offer(_player_position(), driving)
		if not next.is_empty():
			return next
	var key := "[%s] " % Controls.label("interact")
	if driving:
		if car.blaze.alight:
			return ["[%s] Sortir vite !" % Controls.label("enter"), Callable()]
		if trial.active():
			var back := trial.offer()
			return [key + str(back[0]), back[1]] if back[0] != "" else none
		if car.linear_velocity.length() > 3.0:
			return none
		var ride := events.offer(car.global_position, 13.0)
		if not ride.is_empty():
			return [key + ride[0], ride[1]]
		var gathering := meet.offer(car.global_position, true)
		if not gathering.is_empty():
			return [key + gathering[0], gathering[1]]
		var service := shops.offer(car.global_position, true)
		if not service.is_empty():
			return [key + service[0], service[1]]
		if car.global_position.distance_to(marcel.global_position) < 9.0:
			return [key + "Parler à Marcel", _open_garage]
		if story == null and (car.global_position.distance_to(gerard.global_position) < 11.0 or _heap_near(car.global_position, 6.0) >= 0):
			return ["[%s] Descendre pour fouiller la casse" % Controls.label("enter"), Callable()]
		return none
	var pos := avatar.global_position
	var flames := care.offer(pos)
	if flames != "":
		return [flames, Callable()]
	var work := jobs.offer(pos)
	if work.is_empty() and jobs.current == null:
		work = deals.offer(pos)
	if not work.is_empty():
		return [key + work[0], work[1]]
	var lift: Array = world.city.tower.offer(pos) if jobs.current == null else []
	if not lift.is_empty():
		return [key + lift[0], lift[1]]
	var sale := dealership.offer(pos) if jobs.current == null else []
	if sale.is_empty() and jobs.current == null:
		sale = sellers.offer(pos)
		if sale.is_empty():
			sale = finds.offer(pos)
	if not sale.is_empty():
		return [key + sale[0], sale[1]]
	var best: Dictionary = {}
	var best_d := 1.9
	for entry in junk:
		if entry["node"] == null:
			continue
		var node: Node3D = entry["node"]
		var d := Vector2(pos.x - node.position.x, pos.z - node.position.z).length()
		if d < best_d:
			best = entry
			best_d = d
	if not best.is_empty():
		var part: Dictionary = best["part"]
		return [key + "Acheter : %s (%s) — %d €" % [Data.part_label(part), Data.condition_word(part["cond"]), JobBook.price("gerard", best["price"])],
			_buy_junk.bind(best)]
	var heap := _heap_near(pos, 1.7)
	if heap >= 0:
		if _digging:
			return ["…", Callable()]
		if junk.any(func(e: Dictionary) -> bool: return e["heap"] == heap and e["node"] == null):
			return [key + "Fouiller le tas", _dig.bind(heap)]
		return ["Plus rien d'utile dans ce tas pour l'instant", Callable()]
	if home() >= 0 and pos.distance_to(Homes.doorstep(home())) < 1.8:
		return [key + "Rentrer chez toi", _open_home]
	if pos.distance_to(marcel.global_position) < 2.6:
		return [key + "Parler à Marcel", _open_garage]
	if pos.distance_to(stand.global_position) < 2.5:
		return [key + "Travailler sur le moteur du banc", _open_bench]
	if pos.distance_to(gerard.global_position) < 2.6:
		return [key + "Parler à Gérard", _open_junk_dealer]
	var host := events.offer(pos, 2.8)
	if not host.is_empty():
		return [key + host[0], host[1]]
	for entry in debris:
		if is_instance_valid(entry["body"]) and pos.distance_to(entry["body"].global_position) < 2.0:
			return [key + "Ramasser : %s" % Data.PARTS[entry["part"]["type"]]["name"].to_lower(), _pick_up.bind(entry)]
	var gathering := meet.offer(pos, false)
	if not gathering.is_empty():
		return [key + gathering[0], gathering[1]]
	var shop := shops.offer(pos, false)
	if not shop.is_empty():
		return [key + shop[0], shop[1]]
	for p: RemotePlayer in online.players.values():
		if p.body != null and p.body.visible and pos.distance_to(p.body.global_position) < 2.6:
			return [key + "Saluer %s" % p.title, _greet]
	if pos.distance_to(car.global_position) < float(car.info["half_length"]) + 1.4:
		return [key + "Bricoler la voiture      [%s] Monter" % Controls.label("enter"), _open_workshop]
	for w in walkers:
		if pos.distance_to(w.global_position) < 1.8:
			return [key + "Discuter", _talk.bind(w)]
	return none


func _unhandled_input(event: InputEvent) -> void:
	if not playing or modal != null or _editing:
		return
	if event is InputEventMouseButton and event.pressed:
		_capture_mouse()
	if event.is_action_pressed("pause"):
		_open_pause()
	elif event.is_action_pressed("map"):
		_open_map()
	elif event.is_action_pressed("players"):
		_open_online()
	elif event.is_action_pressed("enter"):
		_toggle_vehicle()
	elif event.is_action_pressed("interact"):
		if _interaction.is_valid():
			_interaction.call()
	elif event.is_action_pressed("camera"):
		if events.watching:
			events.next_watched()
		else:
			camera.next_view()
	elif event.is_action_pressed("reset") and driving and not events.watching:
		_reset_car()
	elif event.is_action_pressed("phone") and not (driving and event is InputEventJoypadButton):
		open_phone()
	elif event.is_action_pressed("lights") and driving:
		car.toggle_lights()
		Son.play("clignotant_tic", -6.0)
	elif event.is_action_pressed("radio") and driving:
		Son.next_station()
	elif event.is_action_pressed("blink_left") and driving:
		car.blink(-1)
	elif event.is_action_pressed("blink_right") and driving:
		car.blink(1)


func _capture_mouse() -> void:
	if not Plateforme.profile.touch:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# --- Monter et descendre ------------------------------------------------------------------

func _toggle_vehicle() -> void:
	if _boarding:
		_hurry()
	elif story != null and not driving and story.refusal() != "":
		hud.toast(story.refusal())
	elif events.active():
		hud.toast("Pas pendant l'épreuve !")
	elif trial.active():
		trial.finish()
	elif driving:
		if car.linear_velocity.length() > (6.0 if car.blaze.alight else 2.0):
			hud.toast("Arrête-toi avant de descendre.")
		else:
			_alight()
	elif avatar.global_position.distance_to(car.global_position) < float(car.info["half_length"]) + 1.6:
		_board()


## Nouvel appui pendant qu'il monte ou descend : il se dépêche.
func _hurry() -> void:
	if entry != null:
		entry.rate = 2.2
	elif avatar.going():
		avatar.stop(PlayerAvatar.BLOCKED)


## Côté conducteur, à hauteur de poignée.
func _door_side() -> Vector3:
	return car.global_transform * Vector3(-float(car.info["width"]) * 0.5 - 0.1, 0.85, 0.1)


## Il va à la portière, l'ouvre, s'installe, referme et met le contact. Se rappelle depuis un script : await main._board().
func _board() -> void:
	_boarding = true
	var mine := car
	var side := _free_side()
	if side == 0 or car.rolled_over():
		_jump_in()
		return
	var seat := CarEntry.stand(car.model, side < 0)
	avatar.body.stop_gesture()
	avatar.go_along(_way_to(seat), true, 3.2)
	var how: int = await avatar.arrived
	if mine != car or driving or modal != null or not _boarding:
		_boarding = false
		return
	if how == PlayerAvatar.GAVE_UP:
		_boarding = false
		return
	var goal := car.global_transform * seat
	if how == PlayerAvatar.BLOCKED and Vector2(goal.x - avatar.global_position.x, goal.z - avatar.global_position.z).length() > 1.2:
		_jump_in()
		return
	var from := Gait.moved(avatar.body.posture().read(Transform3D.IDENTITY), car.global_transform.affine_inverse() * avatar.body.global_transform)
	entry = CarEntry.new(_driver, car.model, true, side < 0, _ground_beside(seat), from)
	entry.rate = 2.2 if how == PlayerAvatar.BLOCKED else 1.0
	avatar.set_active(false)


## Au volant tout de suite, sans gestes.
func _jump_in() -> void:
	camera.glide(0.5)
	_switch(true, Vector3.ZERO)
	_boarding = false


## Il ouvre, sort une jambe puis l'autre, se redresse et referme.
func _alight(fast := false) -> void:
	_boarding = true
	var side := _free_side()
	camera.glide(1.1 if not fast else 0.6)
	if side == 0 or car.rolled_over():
		_switch(false, _exit_spot())
		if car.rolled_over():
			avatar.crawl_out()
		_boarding = false
		return
	var spot := CarEntry.stand(car.model, side < 0)
	spot.y = _ground_beside(spot)
	_switch(false, car.global_transform * spot + Vector3.UP * 0.03)
	avatar.set_active(false)
	entry = CarEntry.new(_driver, car.model, false, side < 0, spot.y)
	entry.shut = not fast
	entry.rate = 2.0 if fast else 1.0


## Sortir en vitesse d'une voiture en flammes : portière laissée ouverte, puis il court se mettre à l'abri.
func leave_fast(away := 7.0) -> void:
	if _boarding or not driving or modal != null:
		return
	_alight(true)
	while entry != null:
		await get_tree().process_frame
	if driving:
		return
	var out := avatar.global_position - car.global_position
	out.y = 0.0
	avatar.go_to(avatar.global_position + out.normalized() * away - car.global_basis.z * -1.5, true, 2.5)
	await avatar.arrived


## Fait avancer la montée ou la descente en cours.
func _follow_entry(delta: float) -> void:
	if modal is Workshop:
		_drop_entry()
		if not driving:
			avatar.set_active(true)
			avatar.global_position = _exit_spot()
		return
	entry.advance(delta)
	if not entry.boarding:
		if entry.done():
			_step_out()
		return
	avatar.global_position = car.global_transform * entry.place()
	if entry.clock > (0.55 if camera.car_view != 3 else 1.15) and camera.mode == "foot":
		camera.glide((1.15 if camera.car_view != 3 else 0.5) / entry.rate)
		camera.mode = "car"
		camera.car = car
	if entry.clock > CarEntry.SEATED and not driving:
		_switch(true, Vector3.ZERO)
	if entry.done():
		entry.settle()
		entry = null
		_boarding = false


## Debout dehors : le personnage à pied reprend exactement la pose du conducteur.
func _step_out() -> void:
	var from := entry.last
	var turn := entry.heading()
	entry.settle()
	entry = null
	_boarding = false
	avatar.set_active(true)
	avatar.body.rotation.y = car.global_rotation.y + turn
	if not from.is_empty():
		avatar.body.gait.link(from, car.global_transform, 0.30)


## La montée ou la descente s'arrête net : une épreuve commence, la voiture change.
func _drop_entry() -> void:
	if entry != null:
		entry.settle()
		entry = null
	_boarding = false


## Côté par lequel on peut passer : -1 celui du conducteur, 1 l'autre, 0 aucun.
func _free_side() -> int:
	var shape := SphereShape3D.new()
	shape.radius = 0.30
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1 | 2
	q.exclude = [car.get_rid(), avatar.get_rid()]
	for side: int in [-1, 1]:
		var p := car.global_transform * CarEntry.stand(car.model, side < 0)
		q.transform = Transform3D(Basis(), p + Vector3.UP * 0.85)
		if get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			return side
	return 0


## Hauteur du sol à côté de la voiture (repère de la voiture) : trottoir, bas-côté.
func _ground_beside(at: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(car.global_transform * (at + Vector3.UP * 0.7), car.global_transform * (at + Vector3.DOWN * 0.6), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return (car.global_transform.affine_inverse() * (hit["position"] as Vector3)).y if hit else 0.0


## Chemin à pied jusqu'à la portière, en contournant la voiture par le bout le plus proche.
func _way_to(at: Vector3) -> Array[Vector3]:
	var here := car.global_transform.affine_inverse() * avatar.global_position
	var way := signf(at.x)
	var x: float = float(car.info["width"]) * 0.5 + 0.48
	var z: float = float(car.info["half_length"]) + 0.42
	var points: Array[Vector3] = []
	if here.x * way < x - 0.25:
		var end := signf(here.z) if absf(here.z) > z - 0.45 else (-1.0 if here.z < at.z * 0.5 else 1.0)
		if absf(here.z) < z - 0.25:
			points.append(car.global_transform * Vector3(-way * maxf(x, -here.x * way), 0, end * z))
		points.append(car.global_transform * Vector3(way * x, 0, end * z))
	points.append(car.global_transform * at)
	return points


func _exit_spot() -> Vector3:
	var space := get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = 0.32
	for side in [-1.0, 1.0]:
		var p: Vector3 = car.global_transform * Vector3(side * 1.5, 0.0, 0.1)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.transform = Transform3D(Basis(), p + Vector3.UP * 0.9)
		q.collision_mask = 1 | 2
		q.exclude = [car.get_rid()]
		if space.intersect_shape(q, 1).is_empty():
			return Vector3(p.x, car.global_position.y + 0.1, p.z)
	return car.global_position + Vector3.UP * 1.8


## Tout de suite au volant ou à pied, sans gestes.
func _set_driving(on: bool) -> void:
	_drop_entry()
	_switch(on, Vector3.ZERO if on else _exit_spot())


func _switch(on: bool, spot: Vector3) -> void:
	driving = on
	if on:
		avatar.set_active(false)
		car.controlled = true
		camera.mode = "car"
		camera.car = car
		var error := car.start_engine()
		if error != "":
			hud.toast(error)
	else:
		car.controlled = false
		car.park()
		car.engine_running = false
		car.audio.horn(false)
		avatar.set_active(true)
		avatar.global_position = spot
		avatar.body.rotation.y = car.global_rotation.y
		camera.mode = "foot"
		camera.person = avatar
		camera.car = car
		camera.yaw = car.global_rotation.y
		camera.pitch = -0.2
	_was_running = car.engine_running
	camera.snap()


## Deux voitures au même endroit quand un ami arrive : la mienne se range à côté.
func make_room(other: GameCar) -> void:
	if events.active() or _boarding or car.speed > 2.0:
		return
	if car.global_position.distance_to(other.global_position) > float(car.info["half_length"]) + float(other.info["half_length"]) * 0.6:
		return
	car.teleport(_free_spot(car.global_transform))
	if not driving:
		avatar.global_position = _exit_spot()
	camera.snap()


## La place libre la plus proche : d'abord à côté, puis devant et derrière.
func _free_spot(from: Transform3D) -> Transform3D:
	var space := get_world_3d().direct_space_state
	var shape := BoxShape3D.new()
	shape.size = Vector3(float(car.info["width"]) + 0.3, 1.1, float(car.info["half_length"]) * 2.0 + 0.3)
	var flat := Basis(Vector3.UP, from.basis.get_euler().y)
	for back: float in [0.0, 6.0, -6.0, 12.0, -12.0]:
		for side: float in [3.0, -3.0, 6.0, -6.0, 9.0, -9.0, 0.0]:
			var p := from.origin + flat * Vector3(side, 0.0, back)
			p.y = world.ground_at(p.x, p.z) + 0.12
			if cars.any(func(c: Node3D) -> bool: return is_instance_valid(c) and c != car and c.global_position.distance_to(p) < 2.7):
				continue
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = shape
			q.transform = Transform3D(flat, p + Vector3.UP * 0.95)
			q.collision_mask = 1 | 2
			q.exclude = [car.get_rid()]
			if space.intersect_shape(q, 1).is_empty():
				return Transform3D(flat, p)
	return Transform3D(flat, from.origin + Vector3.UP * 0.3)


## Une autre voiture occupe-t-elle déjà cet endroit ?
func _taken(at: Vector3) -> bool:
	for other: Node3D in traffic.cars + traffic.parked + cars:
		if is_instance_valid(other) and other != car and other.is_visible_in_tree() and other.global_position.distance_to(at) < 6.0:
			return true
	return false


## Repose la voiture sur la route la plus proche ("near" : ailleurs que là où elle est, pour rejoindre un ami).
func _reset_car(near := Vector3.INF) -> void:
	var from := car.global_position if near == Vector3.INF else near
	if events.active() and race.path.is_empty():
		var spot := race.reset_spot()
		for i in 8:
			if not _taken(spot.origin):
				break
			spot.origin += Vector3(-6.5, 0, 0) if i % 4 < 2 else Vector3(0, 0, 6.5)
			spot.origin.y = world.ground_at(spot.origin.x, spot.origin.z) + 0.2
		car.teleport(spot)
		camera.snap()
		return
	var paths: Array = [race.path] if race.state != "idle" else [world.race_path]
	if race.state == "idle":
		paths.append(world.traffic_path)
		for id in world.region.roads:
			paths.append(world.region.roads[id].points)
		if CityPlan.inside(from.x, from.z):
			for id: String in traffic.edges:
				if id.begins_with("g"):
					paths.append(traffic.edges[id].points)
	var best := Vector3.ZERO
	var dir := Vector3.FORWARD
	var best_d := INF
	var road := PackedVector3Array()
	var step := 0
	for path in paths:
		var n: int = path.size()
		for i in n - 1:
			var p: Vector3 = path[i]
			var d := from.distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = p
				dir = (path[i + 1] - p).normalized()
				road = path
				step = i
	# on garde le sens dans lequel on roulait, sur la voie de droite
	if race.state == "idle" and dir.dot(-car.global_basis.z) < 0.0:
		dir = -dir
	var side := 1.7 if race.state == "idle" else 0.0
	var back := -1 if dir.dot(road[mini(step + 1, road.size() - 1)] - road[step]) > 0.0 else 1
	best += dir.cross(Vector3.UP).normalized() * side
	# jamais sur une autre voiture : on recule le long de la route jusqu'à une place libre
	var loop := road[0].distance_to(road[-1]) < 12.0
	for i in 40:
		if not _taken(best):
			break
		step = posmod(step + back, road.size()) if loop else clampi(step + back, 1, road.size() - 2)
		var ahead := road[posmod(step - back, road.size())] - road[step]
		if ahead.length() > 0.1:
			dir = ahead.normalized()
		best = road[step] + dir.cross(Vector3.UP).normalized() * side
	if near != Vector3.INF:
		world.region.track(best)
	elif best_d > 30.0 * 30.0 and car.global_position.y > -2.0:
		car.teleport(Transform3D(Basis(Vector3.UP, car.global_rotation.y), car.global_position + Vector3.UP * 0.6))
		camera.snap()
		return
	car.teleport(Transform3D(Basis.looking_at(dir, Vector3.UP), best + Vector3.UP * 0.2))
	camera.snap()


# --- Fenêtres -----------------------------------------------------------------------------

## Lâche les commandes sans s'arrêter : la voiture continue sur son élan.
func hands_off() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	avatar.enabled = false
	if driving and car.controlled:
		car.controlled = false
		car.park()
		if car.speed > 1.0:
			car.brake_input = 0.0
			car.handbrake_input = 0.0


func hands_on() -> void:
	avatar.enabled = true
	if driving and race.state != "countdown" and not events.busy and not events.watching:
		car.controlled = true
	_capture_mouse()


func _open_modal(m: Modal) -> void:
	if chat != null:
		chat.close()
	if modal != null:
		modal.close()
	modal = m
	m.closed.connect(_on_modal_closed.bind(m))
	_modal_layer.add_child(m)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	avatar.enabled = false
	if driving and race.state != "running":
		car.controlled = false
		car.park()


func _on_modal_closed(m: Modal) -> void:
	if modal != m:
		return
	modal = null
	get_tree().paused = false
	hud.visible = true
	avatar.body.visible = not driving
	if avatar.body.gesture_kind == "telephone":
		avatar.body.stop_gesture()
	hands_on()
	if race.state == "done" and not events.watching:
		events.clear()
	_save()
	_update_objective()


## L'établi des moteurs, chez Marcel.
func _open_bench() -> void:
	var m := MotorBench.new(stand, camera)
	if car.global_position.distance_to(stand.global_position) < 24.0:
		m.car = car
	m.kept.connect(_save)
	m.record.connect(online.tell_bench)
	_open_modal(m)
	hud.visible = false
	avatar.body.visible = false


## Atelier autour de la voiture : dehors avec ses outils, ou chez Marcel avec tout le matériel.
func _open_workshop(first := "Moteur") -> void:
	var m := Workshop.new(car, _car_in_garage(), camera, first)
	if meet.has_car():
		m.rate = 0.5
		m.refresh.call_deferred()
	m.part_installed.connect(_on_part_installed)
	_open_modal(m)
	hud.visible = false
	avatar.body.visible = false


func _talk(walker: NPC) -> void:
	var line: String = PASSERBY_LINES.keys().pick_random()
	walker.converse(4.0, PASSERBY_LINES[line])
	hud.toast("Passant : « %s »" % line)


func _buy_junk(entry: Dictionary) -> void:
	if not junk.has(entry):
		return
	var price := JobBook.price("gerard", entry["price"])
	if State.money < price:
		hud.toast("Il te manque %d €." % (price - State.money))
		return
	var part: Dictionary = entry["part"]
	State.add_money(-price, "Pièces de la casse")
	State.add_to_inventory(part)
	entry["node"].queue_free()
	junk.erase(entry)
	hud.toast("%s : acheté et rangé dans ton coffre." % Data.part_label(part))
	_tip_once("bought", "Bien. Reviens près de ta voiture, à pied, et appuie sur %s pour monter la pièce." % Controls.label("interact"))
	_save()
	_update_objective()


# --- Garage et casse -----------------------------------------------------------------------

func _open_garage() -> void:
	marcel.converse(3.5, "content")
	var m := Modal.new("Garage Marcel", "", 640.0, 440.0)
	_open_modal(m)
	_garage_home(m)


func _garage_home(m: Modal) -> void:
	var inside := _car_in_garage()
	m.clear()
	m.set_subtitle("Marcel : « Qu'est-ce qu'on lui fait, à ta titine ? »      Argent : %d €" % State.money)
	if not State.garage.is_empty():
		m.add_button("Changer de voiture (%d au garage)" % State.garage.size(), _garage_cars.bind(m, _garage_home.bind(m), Transform3D(Basis(Vector3.UP, PI), Vector3(-80, 0.12, 40))))
	if inside:
		m.add_button("Atelier : pièces, peinture, jantes, carrosserie, entretien", _open_workshop)
	else:
		m.add_text("Amène ta voiture dans le garage pour l'atelier, la peinture et les réglages.", UIKit.ORANGE)
	m.add_button("Établi des moteurs : construire, régler, essayer au banc", _open_bench)
	m.add_button("Boutique de pièces neuves", _garage_shop.bind(m))
	m.add_button("Outils pour bricoler dehors", _garage_tools.bind(m))
	m.add_button("Vendre des pièces de ton coffre (moitié prix)", _sell_menu.bind(m, 0.5, _garage_home.bind(m)))
	if online.guest():
		m.add_text("Vous partagez la même heure : seul %s, qui a ouvert la partie, peut la faire passer." % online.name_of(NetLink.HOST))
	else:
		m.add_button("Faire une pause et laisser passer les heures", _rest_menu.bind(m, "Marcel : « Le canapé est au fond. Fais comme chez toi. »", _garage_home.bind(m)))
	m.add_button("Petits boulots : donner un coup de main au garage", jobs.boss_page.bind(m, "marcel", _garage_home.bind(m)))
	if not driving:
		m.add_button("Te changer devant le miroir", _edit_person)


## Le canapé de Marcel ou mon lit : on choisit l'heure du réveil.
func _rest_menu(m: Modal, words: String, back: Callable) -> void:
	m.clear()
	m.set_subtitle("Il est %d h %02d. %s" % [int(world.weather.hour), int(fmod(world.weather.hour, 1.0) * 60.0), words])
	m.add_button("← Retour", back)
	for choice in [[8.0, "8 h : au matin"], [14.0, "14 h : en plein après-midi"], [18.1, "18 h : pour le rassemblement du Relais 107"], [22.0, "22 h : rouler de nuit"]]:
		m.add_button(choice[1], _rest.bind(m, choice[0]))


func _rest(m: Modal, hour: float) -> void:
	world.weather.set_hour(hour)
	online.sky_now()
	State.clock = hour
	m.close()
	hud.toast("Il est %d heures. En route !" % int(hour))


func _garage_shop(m: Modal) -> void:
	m.clear()
	m.set_subtitle("Pièces neuves de série. Pour le sport, va voir Josiane à la zone.      Argent : %d €" % State.money)
	m.add_button("← Retour", _garage_home.bind(m))
	for g in Shops.GROUPS:
		m.add_button(g, shops.parts_menu.bind(m, g, ["std"], _garage_shop.bind(m)))


# --- Chez moi --------------------------------------------------------------------------------

## Mon nom sur la boîte aux lettres, et celui des amis sur la leur.
func _settle_home() -> void:
	world.homes.settle(home(), _name)
	world.homes.name_neighbours(online.neighbours())


## Les portes de garage se lèvent quand leur propriétaire arrive, et jamais ne se referment sur une voiture.
func _mind_gates() -> void:
	var wanted := {}
	var mine := home()
	if mine >= 0:
		wanted[mine] = Homes.around(mine, _player_position()) or Homes.under_gate(mine, car.global_position, float(car.info["half_length"]))
	for p: RemotePlayer in online.players.values():
		if p.home >= 0 and p.home != mine and p.car != null:
			wanted[p.home] = Homes.around(p.home, p.place()) or Homes.under_gate(p.home, p.car.global_position, float(p.car.info["half_length"]))
	world.homes.hold(wanted)


func _open_home() -> void:
	var m := Modal.new("Chez toi", "", 620.0, 380.0)
	_open_modal(m)
	_home_page(m)


func _home_page(m: Modal) -> void:
	m.clear()
	m.set_subtitle("%s. Il est %d h %02d.      Argent : %d €" % [Homes.address(home()), int(world.weather.hour), int(fmod(world.weather.hour, 1.0) * 60.0), State.money])
	if online.guest():
		m.add_text("Vous partagez la même heure : seul %s, qui a ouvert la partie, peut la faire passer." % online.name_of(NetLink.HOST))
	else:
		m.add_button("Dormir", _rest_menu.bind(m, "Ton lit t'attend.", _home_page.bind(m)))
	m.add_button("Te changer : visage, silhouette, tenue", _edit_person)
	if not State.garage.is_empty():
		m.add_button("Prendre une autre voiture (%d au garage)" % State.garage.size(), _garage_cars.bind(m, _home_page.bind(m), Homes.drive(home())))
	m.add_button("Ressortir", m.close)


## Les autres voitures du joueur, rangées chez Marcel ou chez lui. « where » : où elle attend.
func _garage_cars(m: Modal, back: Callable, where: Transform3D) -> void:
	m.clear()
	m.set_subtitle("Tes autres voitures")
	m.add_button("← Retour", back)
	for i in State.garage.size():
		var entry: Dictionary = State.garage[i]
		m.content.add_child(UIKit.label(Data.CARS[entry["car_id"]]["name"], 20, UIKit.ORANGE))
		Shops.describe(m, entry)
		m.add_button("La prendre", _take_car.bind(m, i, where))
		var value := int(State.car_value(entry) * 0.6 / 10.0) * 10
		m.add_button("La vendre à Marcel — %d €" % value, _sell_car.bind(m, i, value))


func _take_car(m: Modal, index: int, where: Transform3D) -> void:
	m.close()
	change_car(index, where)
	hud.toast("Les clés sont sur le contact.")


func _sell_car(m: Modal, index: int, value: int) -> void:
	State.garage.remove_at(index)
	State.add_money(value, "Vente d'une voiture")
	Son.play("ui_argent", -4.0)
	_save()
	_garage_home(m)


## Dépannage : Marcel ramène la voiture au garage, avec un fond d'essence.
func _tow(free := false) -> void:
	var cost := 0 if free else mini(40, State.money)
	State.add_money(-cost, "Dépannage de Marcel")
	car.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(-80, 0.12, 40)))
	car.fuel = maxf(car.fuel, 6.0)
	if not driving:
		avatar.global_position = Vector3(-76.5, 0.1, 41)
	hud.toast("Marcel t'a ramené au garage%s." % (" (%d €)" % cost if cost > 0 else ", gratis pour cette fois"))
	camera.snap()


func _garage_tools(m: Modal) -> void:
	m.clear()
	m.set_subtitle("Outils pour bricoler dehors      Argent : %d €" % State.money)
	m.add_button("← Retour", _garage_home.bind(m))
	for id in Data.TOOLS:
		var tool_info: Dictionary = Data.TOOLS[id]
		if State.tools.has(id):
			m.add_text("✓ %s (tu l'as)" % tool_info["name"], UIKit.TEXT)
		else:
			m.add_button("%s — %d €" % [tool_info["name"], tool_info["price"]], _buy_tool.bind(m, id), State.money >= int(tool_info["price"]))


func _buy_tool(m: Modal, id: String) -> void:
	var price: int = Data.TOOLS[id]["price"]
	if State.money < price or State.tools.has(id):
		return
	State.add_money(-price, "Outils")
	State.tools.append(id)
	_save()
	_garage_tools(m)


func _sell_menu(m: Modal, rate: float, back: Callable) -> void:
	m.clear()
	m.set_subtitle("Vendre      Argent : %d €" % State.money)
	m.add_button("← Retour", back)
	if State.inventory.is_empty():
		m.add_text("Ton coffre est vide.")
	for i in State.inventory.size():
		var part: Dictionary = State.inventory[i]
		var price := maxi(1, int(Data.part_price(part["type"], part["tier"], part["cond"]) * rate))
		m.add_button("%s (%s) — %d €" % [Data.part_label(part), Data.condition_word(part["cond"]), price],
			_sell.bind(m, i, price, rate, back))


func _sell(m: Modal, index: int, price: int, rate: float, back: Callable) -> void:
	if index >= State.inventory.size():
		return
	State.take_part(index)
	State.add_money(price, "Vente de pièces")
	_save()
	_sell_menu(m, rate, back)


func _open_junk_dealer() -> void:
	gerard.converse(3.5, "amuse")
	var m := Modal.new("Casse Gérard", "", 620.0, 360.0)
	_open_modal(m)
	_junk_home(m)


func _junk_home(m: Modal) -> void:
	m.clear()
	m.set_subtitle("Argent : %d €" % State.money)
	m.add_text("Gérard : « Les pièces sont dans les gros tas. Fouille, le prix est marqué dessus. L'occasion, c'est moins cher, mais ça a vécu. »", UIKit.TEXT)
	var lost: Array = []
	for entry in junk:
		var type: String = entry["part"]["type"]
		if not car.has_part(type) and Data.car_slots(State.car_id).has(type) and not type in ["turbo", "spoiler"] and lost.size() < 3:
			var word := "%s : tas %s" % [(Data.PARTS[type]["name"] as String).to_lower(), HEAP_NAMES[entry["heap"]]]
			if not word in lost:
				lost.append(word)
	if not lost.is_empty():
		m.add_text("« Pour ta voiture, j'ai vu passer ça : %s. »" % ", ".join(lost), UIKit.ORANGE)
	m.add_button("Vendre des pièces de ton coffre (un tiers du prix)", _sell_menu.bind(m, 0.35, _junk_home.bind(m)))
	m.add_button("Petits boulots : trier les métaux", jobs.boss_page.bind(m, "gerard", _junk_home.bind(m)))


# --- Pause ------------------------------------------------------------------------------------

func _open_pause() -> void:
	var m := Modal.new("Pause", "Permis de conduire : %d points sur 12." % State.points, 600.0, 450.0)
	_open_modal(m)
	_pause_home(m)
	get_tree().paused = not together()


func _pause_home(m: Modal) -> void:
	m.clear()
	m.add_button("Reprendre", m.close)
	m.add_button("Partie entre amis : joueurs et code" if together() else "Jouer avec des amis", _open_online)
	m.add_button("Sortir mon téléphone", open_phone)
	m.add_button("Voir les commandes", _pause_controls.bind(m))
	m.add_button("Images par seconde : %s (clique pour changer)" % ("30, mode économie" if _fps == 30 else str(_fps)), _toggle_fps.bind(m))
	m.add_button("Qualité de l'image : %s (clique pour changer)" % Graphics.NAMES[_quality].to_lower(), _next_quality.bind(m))
	m.add_button("Aides à la conduite : %s (clique pour changer)" % AIDS[_aid][0], _next_aid.bind(m))
	m.add_button("Volume : %d %% (clique pour changer)" % _volume, _next_volume.bind(m))
	Plateforme.fill_pause(m, _pause_home.bind(m))
	if events.active():
		m.add_button("Abandonner l'épreuve", _pause_action.bind(m, events.abandon))
	else:
		m.add_button("Remettre ma voiture sur la route", _pause_action.bind(m, _reset_car))
		m.add_button("Appeler Marcel : dépannage jusqu'au garage (40 €)", _pause_action.bind(m, _tow))
	if not driving:
		m.add_button("Changer mon personnage", _edit_person)
	if Plateforme.profile.updates and not Plateforme.service.updates():
		m.add_button("Mises à jour : %s (clique pour changer)" % ("toutes seules" if _alone else "me demander"), _toggle_alone.bind(m))
	m.add_button("Retour à l'accueil", _back_to_menu)
	if Plateforme.profile.can_quit:
		m.add_button("Sauvegarder et quitter", _quit)


func _pause_action(m: Modal, action: Callable) -> void:
	action.call()
	m.close()


func _pause_controls(m: Modal) -> void:
	m.clear()
	m.add_button("← Retour", _pause_home.bind(m))
	if Plateforme.input != Profil.SOURIS:
		for line: String in Plateforme.help():
			m.add_text(line, UIKit.TEXT)
		return
	var c := func(action: String) -> String: return Controls.label(action)
	for line in [
			"Conduire ou marcher : %s %s %s %s, ou les flèches" % [c.call("throttle"), c.call("left"), c.call("brake"), c.call("right")],
			"Frein à main (pour drifter) : %s" % c.call("handbrake"),
			"Sauter, grimper (à pied) : %s" % c.call("jump"),
			"Monter ou descendre : %s      Interagir : %s" % [c.call("enter"), c.call("interact")],
			"Caméra : %s      Phares : %s      Klaxon : %s" % [c.call("camera"), c.call("lights"), c.call("horn")],
			"Carte et GPS : %s      Radio : %s      Clignotants : %s et %s" % [c.call("map"), c.call("radio"), c.call("blink_left"), c.call("blink_right")],
			"Boîte manuelle : %s, puis %s et %s      Remettre sur la route : %s" % [c.call("gearbox"), c.call("shift_up"), c.call("shift_down"), c.call("reset")],
			"Courir à pied : %s      Téléphone : %s      Pause : %s" % [c.call("run"), c.call("phone"), c.call("pause")],
			"Manette : stick gauche pour tourner et marcher, gâchettes pour accélérer et freiner, B frein à main, Y monter, A interagir."]:
		m.add_text(line, UIKit.TEXT)


func _toggle_fps(m: Modal) -> void:
	_fps = Plateforme.next_fps(_fps)
	Engine.max_fps = _fps
	_save_settings()
	_pause_home(m)


func _next_quality(m: Modal) -> void:
	_quality = Plateforme.next_quality(_quality)
	_sharpness = 1.0
	Graphics.apply(_quality, view, world.environment, world.sun)
	world.scenery.set_quality(_quality)
	_save_settings()
	_pause_home(m)


const AIDS := [["complètes", 1.0], ["légères", 0.5], ["aucune", 0.0]]


func _next_aid(m: Modal) -> void:
	_aid = (_aid + 1) % AIDS.size()
	car.aid = AIDS[_aid][1]
	_save_settings()
	_pause_home(m)


func _next_volume(m: Modal) -> void:
	_volume = 0 if _volume >= 100 else _volume + 20
	_apply_volume()
	Son.play("ui_clic", -6.0)
	_save_settings()
	_pause_home(m)


func _toggle_alone(m: Modal) -> void:
	_alone = not _alone
	_updater.alone = _alone
	if _alone and _updater.state == Updater.OFFER and _updater.weight <= Updater.SMALL:
		_updater.install()
	_save_settings()
	_pause_home(m)


func _apply_volume() -> void:
	Son.volumes["Master"] = _volume / 100.0
	Son.apply_volumes()


## Si l'ordinateur peine pendant plusieurs secondes, on calcule une image un peu plus petite.
func _watch_fluidity(delta: float) -> void:
	if get_tree().current_scene != self or get_tree().paused or delta > 0.5 or DisplayServer.get_name() == "headless":
		return
	_slow_time += delta
	_frames += 1
	if _slow_time < 5.0:
		return
	var fps := _frames / _slow_time
	_slow_time = 0.0
	_frames = 0
	if fps > _fps * 0.90 or not DisplayServer.window_is_focused():
		return
	if _sharpness > 0.80:
		_sharpness -= 0.08
		view.sub.scaling_3d_scale = Plateforme.scale_of(_quality) * _sharpness
	elif _quality < Graphics.NAMES.size() - 1:
		_quality += 1
		_sharpness = 1.0
		Graphics.apply(_quality, view, world.environment, world.sun)
		world.scenery.set_quality(_quality)
		hud.toast("Image allégée pour rester fluide : qualité « %s »." % Graphics.NAMES[_quality].to_lower())


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)                  # garde le reste, dont « film déjà vu »
	cfg.set_value("jeu", "aides", _aid)
	cfg.set_value("jeu", "volume", _volume)
	cfg.set_value("jeu", "maj_seules", _alone)
	cfg.set_value("video", "max_fps", _fps)
	cfg.set_value("video", "image", _quality)
	cfg.set_value("amis", "nom", _name)
	cfg.set_value("amis", "carte", _badge)
	cfg.save(SETTINGS_PATH)


func _back_to_menu() -> void:
	jobs.stop("quitte")
	_save()
	await _say_goodbye()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _quit() -> void:
	jobs.stop("quitte")
	_save()
	await _say_goodbye()
	get_tree().quit()


## Avant de partir : les amis sont prévenus tout de suite, et mon code ne vaut plus rien.
func _say_goodbye() -> void:
	var host: bool = online.hosting() and online.code() != ""
	online.quit()
	if courier.goodbye() or host:
		await get_tree().create_timer(0.8, true, false, true).timeout


# --- Entre amis --------------------------------------------------------------------------------------

## Le téléphone du joueur. first : l'appli à ouvrir.
func open_phone(first := "") -> void:
	if events.active() or taxi.riding or (story != null and story.step() == "taxi"):
		hud.toast("Pas maintenant.")
		return
	if driving and car.linear_velocity.length() > 1.0:
		hud.toast("Pas de téléphone au volant ! Arrête-toi d'abord.")
		return
	get_tree().paused = false
	_open_modal(Phone.new(self, first))
	if not driving:
		avatar.body.gesture("telephone")


## Un message d'un habitant : il sonne, et reste dans le téléphone.
func text_from(who: String, text: String) -> void:
	PhoneBook.note_text(who, text)
	_on_phone_news(who, text)


func _on_phone_news(title: String, text: String) -> void:
	Son.play("sonnette", -16.0, 1.6, "Interface")
	hud.toast("%s %s : %s" % [Dessins.icon("telephone"), title, text if text.length() < 90 else text.left(88) + "…"])
	if modal is Phone:
		(modal as Phone).redraw()


func together() -> bool:
	return online != null and online.active()


func _open_online() -> void:
	_open_modal(OnlineMenu.new(online, self))
	get_tree().paused = not together()


## Proposer une épreuve à ses amis ("like" : les réglages d'une revanche).
func open_contest(id := "", like := {}) -> void:
	if not together() or events.active():
		return
	_open_modal(ContestMenu.new(online.contest, id, like))


## Nom choisi dans l'écran des amis ; le numéro de cet ordinateur est tiré à ce moment-là.
func set_player_name(text: String) -> void:
	_name = NetTidy.text(text, NetTidy.MAX_NAME)
	if _badge == "":
		_badge = Crypto.new().generate_random_bytes(8).hex_encode()
	online.pseudo = _name
	online.badge = _badge
	courier.pseudo = _name
	online.link.update_card({"nom": NetTidy.player_name(_name)})
	_save_settings()


## La partie commune commence ou s'arrête.
func on_online(on: bool, text: String) -> void:
	world.weather.led = online.guest()
	if on:
		get_tree().paused = false
	Engine.max_fps = _fps if not _away else (30 if on else 10)
	if _destination.size() > 2:
		_destination = []
	if text != "":
		hud.toast(text)


## Ce que mes amis peuvent lire au-dessus de moi quand je ne conduis pas.
func doing() -> String:
	if _editing:
		return "personnage"
	if events.active() or race.state == "done":
		return "epreuve"
	if jobs.current != null:
		return jobs.doing()
	if modal is Workshop:
		return "bricole"
	if modal is BigMap:
		return "carte"
	if modal is Phone:
		return "telephone"
	if _away:
		return "absent"
	return "menu" if modal != null else ""


func _on_struck(at: Vector3, push: Vector3, strength: float, lost: Array) -> void:
	if online != null:
		online.tell_hit(at, push, strength, lost)


func _greet() -> void:
	avatar.body.wave()
	online.greet()


## Me poser sur la route, tout près d'un ami.
func go_to_friend(id: int) -> void:
	if events.active() or not online.players.has(id) or not online.players[id].here():
		return
	if modal != null:
		modal.close()
	_reset_car(online.players[id].place())
	if not driving:
		avatar.global_position = _exit_spot()
		camera.snap()


# --- Tableau de bord, carte, conseils, sauvegarde ------------------------------------------------

func _update_dash() -> void:
	hud.set_clock("%02d:%02d" % [int(world.weather.hour), int(fmod(world.weather.hour, 1.0) * 60.0)])
	courier.room = online.code() if online.hosting() else ""
	courier.crowd = online.players.size() + 1
	hud.set_letters(courier.waiting() + PhoneBook.unread())
	if not driving:
		hud.set_dash(null)
		return
	var warnings: Array = []
	if not (car.look.get("burst", []) as Array).is_empty():
		warnings.append("Pneu crevé")
	if car.cond("tires") < 0.35:
		warnings.append("Pneus lisses")
	if car.cond("brakes") < 0.4:
		warnings.append("Freins fatigués")
	if car.cond("radiator") < 0.3:
		warnings.append("Radiateur percé")
	if car.cond("battery") < 0.2 or car.cond("alternator") < 0.25:
		warnings.append("Batterie faible")
	warnings.append_array(care.warnings())
	if absf(float(car.look["alignment"])) > 0.3:
		warnings.append("La direction tire")
	if race.state in ["countdown", "running"] and race.id in ["endurance", "survie"]:
		hud.set_fuel(race.player.energy)
	else:
		hud.set_fuel(car.fuel / float(car.info.get("tank", 50.0)), car.fuel)
	hud.set_dash(car, " · ".join(warnings))


func _markers() -> Array:
	var out: Array = [
		[Vector2(-80, 40), Color(0.45, 0.70, 1.0), "Garage de Marcel", "G", true],
		[Vector2(84, 272), Color(1.0, 0.62, 0.20), "Casse de Gérard", "C", true],
		[Vector2(320, 426), Color(0.95, 0.90, 0.40), "Relais 107", "E"],
		[Vector2(738, -384), Color(0.80, 0.62, 1.0), "Auto-Pièces 107 et occasions", "P"],
		[Vector2(476, 191), Color(0.62, 0.86, 1.0), "Tour Horizon, belvédère", "H"],
		[Vector2(647, 296), Color(0.98, 0.55, 0.45), "Concession de Grandval", "N"],
	]
	if home() >= 0:
		var house := Homes.plot(home()).origin
		out.append([Vector2(house.x, house.z), Color(0.55, 0.95, 0.70), "Chez toi", "M", true])
	if State.barn == 0:
		out.append([Vector2(-655, 71), Color(0.85, 0.85, 0.85), "Les Granges", "?"])
	for id in Events.CAST:
		var c: Dictionary = Events.CAST[id]
		var won := int(State.records.get(id, {}).get("wins", 0)) > 0
		out.append([Vector2(c.at.x, c.at.z), Color(0.98, 0.82, 0.25) if won else Color(0.35, 0.92, 0.45), c.map, "★" if won else "!"])
	if meet.hour_open():
		out.append([Vector2(Meet.CENTER.x, Meet.CENTER.z), Color(1.0, 0.45, 0.70), "Rassemblement", "R"])
	if not driving and (story == null or story.step() != "choix"):
		out.append([Vector2(car.global_position.x, car.global_position.z), Color(1.0, 0.85, 0.2), "Ta voiture", "", true])
	return out + jobs.markers() + deals.markers() + sellers.markers() + finds.markers() + _friends_on_map(online.players.keys())


func _friends_on_map(ids: Array) -> Array:
	var out: Array = []
	for p: RemotePlayer in online.players.values():
		if p.here() and p.id in ids:
			out.append([Vector2(p.place().x, p.place().z), p.color, p.title, p.title.left(1).to_upper(), true, p.id])
	return out


func _update_minimap() -> void:
	var p := _player_position()
	var map: RoadMap = hud.minimap
	map.player = Vector2(p.x, p.z)
	map.heading = car.global_rotation.y if driving else camera.yaw
	map.zoom = lerpf(map.zoom, clampf(0.78 - car.linear_velocity.length() * 0.010, 0.42, 0.78) if driving else 0.95, 0.03)
	if events.active():
		map.markers = _friends_on_map(race.shared.party) if race.shared != null else []
		map.others = events.rivals_on_map()
		_guide_wait = 0.0
		return
	map.markers = _markers()
	map.others = []
	_guide_wait -= get_process_delta_time()
	if _guide_wait > 0.0:
		return
	_guide_wait = 0.6
	var target := _target()
	if target.is_empty() or map.player.distance_to(target[1]) < 26.0:
		map.goal = Vector2.INF
		map.route = PackedVector2Array()
		if not _destination.is_empty():
			hud.toast("Tu es arrivé : %s." % _destination[0])
			_destination = []
	else:
		map.goal = target[1]
		map.route = guide.way(map.player, target[1]) if driving else PackedVector2Array()


## Où mène le GPS : le lieu choisi sur la carte, sinon l'objectif du moment.
func _target() -> Array:
	if _destination.size() > 2:                       # un ami : le GPS le suit
		var friend: RemotePlayer = online.players.get(_destination[2])
		if friend == null or not friend.here():
			_destination = []
		else:
			_destination[1] = Vector2(friend.place().x, friend.place().z)
	if not _destination.is_empty():
		return _destination
	if story != null:
		return story.target()
	if State.races == 0:
		if car.has_part("headlight_r"):
			return ["Kévin", Vector2(Events.CAST["course"].at.x, Events.CAST["course"].at.z)]
		if not State.inventory.any(func(p): return p["type"] == "headlight_r"):
			return ["Casse de Gérard", Vector2(80.0, 280.0)]
		return []
	for id in Events.CAST:
		if int(State.records.get(id, {}).get("wins", 0)) == 0:
			var c: Dictionary = Events.CAST[id]
			return [c.name, Vector2(c.at.x, c.at.z)]
	return []


func _open_map() -> void:
	if events.active():
		return
	var p := _player_position()
	var sky: String = {"clair": "temps clair", "voile": "ciel voilé", "couvert": "ciel couvert", "pluie": "pluie", "orage": "orage",
		"brouillard": "brouillard"}.get(world.weather.kind, "")
	var m := BigMap.new(world, _markers(), Vector2(p.x, p.z), car.global_rotation.y if driving else camera.yaw,
		"Il est %d h %02d, %s." % [int(world.weather.hour), int(fmod(world.weather.hour, 1.0) * 60.0), sky], _target(), guide)
	m.chosen.connect(_on_place_chosen)
	_open_modal(m)
	get_tree().paused = not together()


func _on_place_chosen(place: Array) -> void:
	_destination = place
	_guide_wait = 0.0
	if not place.is_empty():
		hud.toast("GPS : %s. Suis la ligne orange sur la petite carte." % place[0])

func _tip_once(id: String, text: String) -> void:
	if State.tips_seen.has(id):
		return
	State.tips_seen.append(id)
	hud.tip(text)
	PhoneBook.note_text("Marcel", text, false)


func _welcome() -> void:
	_tip_once("welcome", "Salut, moi c'est Marcel. Voilà ton épave : dix ans dans un pré, et elle roule encore, de justesse ! Monte avec %s. À pied, appuie sur %s près d'elle pour bricoler." % [Controls.label("enter"), Controls.label("interact")])
	_tip_once("controls", "Au volant : %s %s %s %s, %s pour le frein à main, %s pour changer de caméra." % [Controls.label("throttle"), Controls.label("left"), Controls.label("brake"), Controls.label("right"), Controls.label("handbrake"), Controls.label("camera")])


func _context_tips() -> void:
	if story != null:
		return
	var p := _player_position()
	if State.races > 0 or State.tips_seen.has("welcome"):
		_tip_once("maison", "Au fait, tu as une maison ! Elle est au %s, la lettre M sur la carte. Tu peux y dormir, t'y changer et garer ta voiture au garage." % Homes.address(home()))
	if not driving and p.distance_to(Jobs.BOARD) < 8.0:
		_tip_once("boulots", "À court d'argent ? Vingt et un petits boulots t'attendent, à pied ou en voiture. Lis ce tableau avec %s, ou ouvre ton téléphone avec %s." % [Controls.label("interact"), Controls.label("phone")])
	if World.JUNKYARD_ZONE.has_point(Vector2(p.x, p.z)) and not driving:
		_tip_once("junkyard", "Les pièces de Gérard sont dans les gros tas : fouille-les avec %s, il y en a toujours sous les autres. Une pièce usée coûte moins cher, mais elle rend moins bien." % Controls.label("interact"))
	if driving and not State.tips_seen.has("radar") and police.radar_ahead(car):
		_tip_once("radar", "Attention, radar ! Au-dessus de la limite, c'est une amende et des points de permis en moins. Les gendarmes, eux, changent de place.")
	if driving and World.GARAGE_ZONE.has_point(Vector2(p.x, p.z)) and State.tips_seen.has("bought"):
		_tip_once("garage", "Ici, tu as tous mes outils, et ça va deux fois plus vite. Commence par arracher l'herbe et la mousse, c'est gratuit ! Ensuite on lave, on ponce et on repeint.")
	if driving and car.temperature > 104.0:
		_tip_once("heat", "Ça chauffe ! Le radiateur fatigue. Lève un peu le pied, ou change-le.")


func _on_part_installed(slot: String) -> void:
	Plateforme.trophies.add("pieces")
	if slot == "headlight_r":
		_tip_once("headlight_done", "Joli montage ! Les bougies et le filtre à air redonnent du souffle au moteur. Pour les bougies, il faut la clé à bougie.")
	_update_objective()


func _on_tire_burst(wheel: int) -> void:
	hud.toast("Pneu éclaté %s !" % ["à l'avant gauche", "à l'avant droit", "à l'arrière gauche", "à l'arrière droit"][wheel])
	_tip_once("burst", "Pneu à plat : la voiture traîne et tire d'un côté. Arrête-toi, descends, %s près de la voiture, puis Entretien : tu changes la roue au bord de la route." % Controls.label("interact"))


func _on_impact(_kind: String, strength: float) -> void:
	if strength > 4.0:
		_tip_once("damage", "Aïe ! Les chocs abîment pare-chocs, phares, radiateur, et la direction peut se mettre à tirer.")
	_save()


func _update_objective() -> void:
	if story != null:
		hud.set_objective(story.objective())
		return
	var text := ""
	if State.races == 0:
		if car.has_part("headlight_r"):
			text = "Objectif : défie Kévin à la ligne de départ, au sud du village (point vert « Course »)."
		elif State.inventory.any(func(p): return p["type"] == "headlight_r"):
			text = "Objectif : monte le phare droit (près de ta voiture, à pied, %s)." % Controls.label("interact")
		else:
			text = "Objectif : trouve un phare droit à la casse de Gérard (point orange)."
	elif State.wins == 0:
		var gone: Array = Data.car_slots(State.car_id).filter(func(slot): return not car.has_part(slot) and not slot in ["turbo", "spoiler"])
		text = "Objectif : améliore ta voiture et remporte ta première épreuve."
		if not gone.is_empty():
			text += " Il lui manque encore : %s." % ", ".join(gone.slice(0, 3).map(func(slot): return (Data.PARTS[slot]["name"] as String).to_lower()))
	else:
		var left: Array = Events.CAST.keys().filter(func(id): return int(State.records.get(id, {}).get("wins", 0)) == 0)
		if not left.is_empty():
			var c: Dictionary = Events.CAST[left[0]]
			text = "Épreuves gagnées : %d sur %d. Prochaine rencontre : %s (« %s » sur la carte)." % [Events.CAST.size() - left.size(), Events.CAST.size(), c.name, c.map]
	hud.set_objective(text)


## Reporte l'état de la voiture conduite dans la sauvegarde.
func _pack() -> void:
	State.set_look(car.look)
	State.impacts = car.impacts
	State.fuel = car.fuel


func _save() -> void:
	if car == null:
		return
	_pack()
	if online == null or not online.guest():
		State.clock = world.weather.hour
	var o := car.global_position
	State.car_transform = [o.x, o.y, o.z, car.global_rotation.y]
	State.save_game()
