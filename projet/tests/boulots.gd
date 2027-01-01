extends Node
## Petits boulots : chacun du début à la fin par les commandes, bien fait, mal fait, abandonné.
## Argent, réputation, limites du jour, sauvegarde et reprise. Arguments : garage, tri, livraison (rien : tout).

var main: Node
var jobs: Jobs
var failures := 0
var _down := {}


func _ready() -> void:
	var todo := OS.get_cmdline_user_args()
	await begin("user://test_boulots.json")
	if todo.is_empty():
		todo = PackedStringArray(["garage", "tri", "livraison"])
	if "garage" in todo:
		await board_and_hours()
		await garage()
	if "tri" in todo:
		await scrap()
	if "livraison" in todo:
		await delivery()
		await leftovers()
	print("--- %d échec(s) ---" % failures)
	OS.kill(OS.get_process_id())


func begin(path: String) -> void:
	State.save_path = path
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(0.2)
	main._on_new_game("citadine", Humanoid.random_look())
	await wait(0.8)
	jobs = main.jobs
	main.world.weather.running = false
	main.world.weather.set_hour(14.5)
	await wait(0.6)
	if main.driving:
		main._set_driving(false)


func check(label: String, ok: bool, detail: Variant = "") -> void:
	if not ok:
		failures += 1
	print("%s %s  %s" % ["ok    " if ok else "ECHEC ", label, detail])


# --- Commandes simulées ------------------------------------------------------------------------------------------------

func wait(seconds: float) -> void:
	for i in maxi(1, int(seconds * 120.0)):
		await get_tree().physics_frame


func press(action: String, on: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = on
	e.strength = 1.0 if on else 0.0
	Input.parse_input_event(e)


func hold(action: String, on: bool) -> void:
	if _down.get(action, false) != on:
		_down[action] = on
		press(action, on)


func release_all() -> void:
	for a: String in _down:
		hold(a, false)


func tap(action: String) -> void:
	press(action, true)
	for i in 3:
		await get_tree().process_frame
	press(action, false)
	for i in 3:
		await get_tree().process_frame


func point(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	get_viewport().push_input(e, true)


func press_button(start: String) -> bool:
	if main.modal == null:
		return false
	for b: Button in main.modal.find_children("*", "Button", true, false):
		if b.text.begins_with(start) and not b.disabled:
			b.pressed.emit()
			await wait(0.05)
			return true
	return false


## À pied jusqu'à un point ; les longs trajets sont raccourcis.
func go(to: Vector3, near: float, from := Vector3.INF) -> void:
	var a: PlayerAvatar = main.avatar
	if a.global_position.distance_to(to) > 4.0:
		a.global_position = from if from != Vector3.INF else to + ((a.global_position - to) * Vector3(1, 0, 1)).normalized() * 2.6 + Vector3.UP * 0.1
		a.velocity = Vector3.ZERO
	for i in 160:
		var d := (to - a.global_position) * Vector3(1, 0, 1)
		if d.length() < near:
			break
		main.camera.yaw = atan2(-d.x, -d.z)
		hold("move_forward", true)
		await get_tree().physics_frame
		await get_tree().physics_frame
	hold("move_forward", false)
	if ((to - a.global_position) * Vector3(1, 0, 1)).length() > near + 0.4:
		a.global_position = to + Vector3.UP * 0.05
	await wait(0.12)


func free_after(label: String) -> void:
	release_all()
	await wait(0.1)
	if main.modal != null:
		main.modal.close()
	await wait(0.15)
	var a: PlayerAvatar = main.avatar
	check(label + " : rien ne reste coincé", jobs.current == null and jobs.screen == null and a.enabled and a.burden == 0.0
		and a.body.gesture_kind == "" and main.camera.mode == "foot" and main.hud.visible and jobs.find_child("Boulot*", false, false) == null,
		[jobs.current, a.enabled, a.burden, a.body.gesture_kind, main.camera.mode, main.hud.visible])


## Le jour où le client demande ces travaux-là.
func find_day(orders: Array) -> void:
	JobBook.book()["done"]["garage"] = maxi(1, JobBook.done("garage"))
	JobBook.book()["today"] = {}
	for d in 400:
		JobBook.book()["day"] = d
		var r := JobBook.dice("garage")
		r.randi()
		if GarageJob.DAYS[r.randi() % GarageJob.DAYS.size()] == orders:
			return


# --- Tableau, horaires, limites ----------------------------------------------------------------------------------------------

func board_and_hours() -> void:
	await go(Jobs.BOARD + Basis(Vector3.UP, Jobs.BOARD_YAW) * Vector3(0, 0, -1.5), 0.5)
	check("le tableau se lit", str(main._find_interaction()[0]).contains("tableau"), main._find_interaction()[0])
	await tap("interact")
	check("le tableau s'ouvre", main.modal != null and main.modal.find_children("*", "Button", true, false).size() >= 4)
	await press_button("Tri des métaux")
	check("l'annonce guide sur la carte", main.modal == null)
	main.world.weather.set_hour(3.0)
	await wait(0.5)
	check("la nuit, tout est fermé", JobBook.ORDER.all(func(id: String) -> bool: return jobs.refusal(id) != ""))
	main.world.weather.set_hour(14.5)
	JobBook.next_day()
	await wait(0.5)
	check("l'après-midi, tout est ouvert", JobBook.ORDER.all(func(id: String) -> bool: return jobs.refusal(id) == ""), JobBook.ORDER.map(jobs.refusal))
	for i in 3:
		JobBook.take("garage")
	check("trois clients par jour au garage", jobs.refusal("garage").contains("demain"), jobs.refusal("garage"))
	jobs.start("garage")
	check("rien ne démarre quand il n'y a plus de client", jobs.current == null)
	JobBook.next_day()
	check("le lendemain, on recommence", jobs.refusal("garage") == "")


# --- Garage ----------------------------------------------------------------------------------------------------------------------

func garage() -> void:
	var first := true
	for orders: Array in [["roue"], ["plaquettes"], ["vidange"], ["batterie", "roue"]]:
		if first:
			JobBook.book()["done"] = {}
			JobBook.book()["today"] = {}
		else:
			find_day(orders)
		first = false
		await one_garage(orders, true)
	find_day(["plaquettes"])
	await one_garage(["plaquettes"], false)
	find_day(["vidange"])
	await one_garage(["vidange"], false)
	# abandon : la touche pause ferme l'écran, rien n'est perdu
	find_day(["roue"])
	var money := State.money
	var rep := JobBook.rep("marcel")
	jobs.start("garage")
	await wait(0.4)
	await tap("pause")
	await wait(0.3)
	check("garage abandonné", jobs.current == null and State.money == money and JobBook.rep("marcel") < rep, [JobBook.rep("marcel"), rep])
	await free_after("garage abandonné")
	# une voiture sur le pont
	main.car.teleport(Transform3D(Basis(), Jobs.LIFT))
	await wait(0.3)
	check("pont occupé : on le dit", jobs.refusal("garage").contains("pont"), jobs.refusal("garage"))
	main.car.teleport(Transform3D(Basis(), main.CAR_START if "CAR_START" in main else Vector3(-75, 0.1, 58)))


func one_garage(orders: Array, well: bool) -> void:
	var label := "garage %s, %s" % [" et ".join(orders), "bien fait" if well else "mal fait"]
	var money := State.money
	var rep := JobBook.rep("marcel")
	jobs.start("garage")
	var job := jobs.current as GarageJob
	check(label + " : commence", job != null and jobs.screen != null and job.orders == orders, job.orders if job != null else jobs.refusal("garage"))
	if job == null:
		return
	var frame := 0
	while is_instance_valid(job) and jobs.current == job and frame < 16000:
		frame += 1
		if jobs.screen is GarageScreen:
			_play(jobs.screen, well, frame)
		await get_tree().process_frame
	release_all()
	await wait(0.2)
	var gain := State.money - money
	var at := "étape -"
	if jobs.screen is GarageScreen:
		var g: GarageScreen = jobs.screen
		at = "étape %s, tenu %s, repère %s, écrou %d, état %s, sous la souris %s" % [g.step.get("title"), g.held, g.spot, g.grip, g._flags, get_viewport().gui_get_hovered_control()]
	check(label + " : fini et payé", jobs.current == null and main.modal != null, at)
	if well:
		check(label + " : bonne paie", gain >= 40 and gain <= (225 if JobBook.rush() == "garage" else 150) and JobBook.rep("marcel") > rep, "%d € en %d s de robot, confiance %.1f" % [gain, frame / 60, JobBook.rep("marcel")])
	else:
		check(label + " : mal payé", gain < 60 and JobBook.rep("marcel") <= rep + 0.5, "%d €, confiance %.1f -> %.1f" % [gain, rep, JobBook.rep("marcel")])
	print("GAIN %s : %d € en %d s" % [label, gain, frame / 60])
	await free_after(label)


## Le robot mécano : une décision par image.
func _play(s: GarageScreen, well: bool, frame: int) -> void:
	if s.step.is_empty() or s.index >= s.plan.size() or not s.held and s._before:
		return
	match s.step["k"]:
		"nuts": _play_nuts(s, well)
		"lift": hold("interact", true)
		"press": hold("interact", s._t == 0.0 and (frame / 5) % 2 == 0)
		"align":
			var pitch := TAU / s._count()
			var off := wrapf(s._value, -pitch * 0.5, pitch * 0.5)
			var go_on := s._t == 0.0 and absf(off) > 0.03
			hold("interact", go_on)
			hold("right", go_on and s.held and off * s._side > 0.0)
			hold("left", go_on and s.held and off * s._side < 0.0)
		"zone": hold("interact", s._value < 0.55 if well else (s._value < 0.4 or (_down.get("interact", false) and s._value < 0.98)))
		"flip":
			if s.busy <= 0.0:
				var right_way: bool = s._flags[int(s._value)] == well
				hold("left", not right_way and (frame / 4) % 2 == 0)
				hold("interact", right_way and (frame / 4) % 2 == 0)
		"stream":
			if well:
				point(s.seen(s.car.global_transform * Vector3(s._fall.x, s._pan.y + 0.10, s._fall.z)))
		"pour":
			hold("interact", s._value < (0.71 if well else 1.04))
			hold("handbrake", not s.held and s._value >= (0.70 if well else 1.0) and (frame / 4) % 2 == 0)
		"rub":
			for k in 2:
				if float(s._flags[k]) > 0.0:
					point(s.seen((s._things["cosse%d" % k] as Node3D).global_position) + Vector2(28.0 * sin(frame * 0.6), 0))
					hold("interact", true)
					break


func _play_nuts(s: GarageScreen, well: bool) -> void:
	var mode: String = s.step["mode"]
	var order: Array = range(s.nuts.size())
	if s.nuts.size() >= 4 and well:
		order = [0, 2, 4, 1, 3] if s.nuts.size() == 5 else [0, 2, 1, 3]
	if s.step.has("first"):
		order = [s.step["first"], 1 - int(s.step["first"])] if well else [1 - int(s.step["first"]), s.step["first"]]
	var target := -1
	for i: int in order:
		var n: JobNut = s.nuts[i]
		if s._pending(i) or (mode == "set" and not n.broken and n.torque < n.goal * (1.0 if well else 1.7)):
			target = i
			break
	var turning: bool = target >= 0 and s.held and s.grip == target
	hold("left", turning and mode in ["free", "off"])
	hold("right", turning and not mode in ["free", "off"])
	if turning:
		return
	if s.held or target < 0:
		hold("interact", false)
	else:
		point(s.seen((s.nuts[target] as JobNut).global_position))
		hold("interact", true)


# --- Tri ----------------------------------------------------------------------------------------------------------------------------

func scrap() -> void:
	for well in [true, false]:
		JobBook.next_day()
		var label := "tri, %s" % ("bien fait" if well else "mal fait")
		var most := 225 if JobBook.rush() == "scrap" else 150      # une fois sur vingt, c'est le boulot qui paie moitié plus
		var money := State.money
		var rep := JobBook.rep("gerard")
		jobs.start("scrap")
		var job := jobs.current as ScrapJob
		check(label + " : commence", job != null and job._items.size() >= 9, job._items.size() if job != null else jobs.refusal("scrap"))
		if job == null:
			return
		for i in job._items.size():
			await go(job._items[i]["at"], 0.9)
			if i == 0:
				await tap("handbrake")
				check("l'aimant répond", job.note().begins_with("L'aimant"), job.note())
			await tap("interact")
			if job._hand < 0:
				check("ramasser %s" % job._items[i]["id"], false, main._find_interaction()[0])
				continue
			var kind: String = ScrapJob.THINGS[job._items[i]["id"]][1]
			if not well and i % 2 == 0:
				kind = "rebut" if kind != "rebut" else "alu"
			if i == 1:
				check("ce qu'on porte se voit et pèse", job.arms != null and main.avatar.burden > 0.1 and main.avatar.body.gesture_kind == "porter")
			for attempt in 3:
				await go(Vector3(ScrapJob.BIN_X[kind], Scrapyard.Y, ScrapJob.BIN_Z - 2.1), 0.35, Vector3(ScrapJob.BIN_X[kind], Scrapyard.Y + 0.1, ScrapJob.BIN_Z - 3.5))
				if job._hand < 0:
					await tap("interact")
				await _throw(job, well or attempt > 0)
				if job._items[i]["state"] == 2:
					break
				await go(job._items[i]["at"], 0.8)
				await tap("interact")
		check(label + " : tout est jeté", job._thrown() == job._items.size(), "%d sur %d" % [job._thrown(), job._items.size()])
		await go(ScrapJob.SCALE + Vector3(0, 0, -1.2), 0.5, ScrapJob.SCALE + Vector3(0, 0.1, -2.6))
		await tap("interact")
		await wait(0.2)
		var gain := State.money - money
		check(label + " : payé", jobs.current == null and (gain >= 50 and gain <= most and JobBook.rep("gerard") > rep if well else gain < 60 and JobBook.rep("gerard") <= rep + 0.5), "%d €, confiance %.1f -> %.1f" % [gain, rep, JobBook.rep("gerard")])
		print("GAIN %s : %d €" % [label, gain])
		await free_after(label)
	# trop loin : arrêt, ce qui est trié est payé
	JobBook.next_day()
	jobs.start("scrap")
	await wait(0.2)
	var j := jobs.current as ScrapJob
	await go(j._items[0]["at"], 0.9)
	await tap("interact")
	main.avatar.global_position = Vector3(-200, 1, 60)
	await wait(0.3)
	check("trop loin : le tri s'arrête", jobs.current == null)
	await free_after("tri abandonné")


func _throw(job: ScrapJob, good: bool) -> void:
	if job._hand < 0:
		return
	var zone := job._aim()
	press("interact", true)
	await wait(0.04)
	for i in 900:
		if job._swing < 0.0 or job._swing_up and job._swing >= (lerpf(zone.x, zone.y, 0.4) if good else 0.03):
			break
		await get_tree().physics_frame
	press("interact", false)
	await wait(0.85)


# --- Livraisons ------------------------------------------------------------------------------------------------------------------------

func delivery() -> void:
	for round_ in [["bread", true], ["parcels", true], ["parcels", false]]:
		var id: String = round_[0]
		var well: bool = round_[1]
		JobBook.next_day()
		var label := "%s, %s" % [JobBook.JOBS[id]["title"], "bien fait" if well else "mal fait"]
		var boss: String = JobBook.JOBS[id]["boss"]
		var money := State.money
		var rep := JobBook.rep(boss)
		await go(Jobs.PAULETTE + Vector3(1.4, 0, 0.3), 0.6)
		if well:
			check("Paulette parle", str(main._find_interaction()[0]).contains("Paulette"), main._find_interaction()[0])
			await tap("interact")
			await press_button(JobBook.JOBS[id]["title"])
			await press_button("C'est parti")
		else:
			jobs.start(id)
		await wait(0.2)
		var job := jobs.current as DeliveryJob
		check(label + " : commence", job != null and job.arms != null and job._stops.size() >= 4, jobs.refusal(id))
		if job == null:
			return
		print("   ", job._doors.size(), " portes, ", job.limit, " s, ", job._stops.map(func(s: Dictionary) -> String: return "%d %s" % [s["door"]["number"], s["door"]["street"]]))
		for s: Dictionary in job._stops:
			var d: Dictionary = s["door"]
			var out := Basis(Vector3.UP, d["yaw"]) * Vector3(0.35, 0, 2.0)
			await go(d["at"] + Basis(Vector3.UP, d["yaw"]) * Vector3(0.25, 0, 0.1), 0.5, d["at"] + out + Vector3.UP * 0.1)
			for i in 14:
				if job._open.get("door") == d:
					break
				await tap("interact")
				await wait(1.0)
			check("on ouvre au %d %s (%s)" % [d["number"], d["street"], d["who"][0]], job._open.get("door") == d, main._find_interaction()[0])
			await wait(0.3)
			await tap("interact")
			if main.modal == null:
				check("la fenêtre pour donner s'ouvre", false, main._find_interaction()[0])
				continue
			var gave := false
			for g: String in s["order"]:
				for n in int(s["order"][g]):
					if well:
						gave = await press_button("+ " + JobProps.title(DeliveryJob.GOODS[g][0]))
			if not well:
				for g: String in job._bag:
					if int(job._bag[g]) > 0 and not s["order"].has(g):
						gave = await press_button("+ " + JobProps.title(DeliveryJob.GOODS[g][0]))
						break
				if not gave:
					await press_button("+")
			await press_button("Voilà")
			await wait(2.2)
		await go(Jobs.PAULETTE + Vector3(1.4, 0, 0.3), 0.6)
		var taken: float = job.seconds
		await tap("interact")
		await wait(0.2)
		var gain := State.money - money
		check(label + " : payé", jobs.current == null and (gain >= 40 and gain <= 120 and JobBook.rep(boss) > rep if well else gain < 45 and JobBook.rep(boss) <= rep + 4.0), "%d €, confiance %.1f -> %.1f" % [gain, rep, JobBook.rep(boss)])
		print("GAIN %s : %d €, %d s de robot" % [label, gain, taken])
		await free_after(label)


# --- Secousses, voiture, épreuve, sauvegarde ----------------------------------------------------------------------------------------------

func leftovers() -> void:
	JobBook.next_day()
	jobs.start("bread")
	await wait(0.2)
	var job := jobs.current as DeliveryJob
	var had := job._left()
	main.avatar.global_position = Vector3(-10, 0.1, 50)
	for i in 14:
		main.camera.yaw = 0.0 if i % 2 == 0 else PI
		hold("run", true)
		hold("move_forward", true)
		await wait(0.55)
		if not job._fallen.is_empty():
			break
	release_all()
	check("courir en zigzag fait tomber le pain", job._fallen.size() == 1 and job._left() == had - 1, job._wobble)
	if not job._fallen.is_empty():
		await wait(2.2)                      # le temps que tout se calme, sinon un deuxième tombe en chemin
		await go((job._fallen[0][0] as Node3D).global_position, 0.7)
		await tap("interact")
		check("on le ramasse", job._fallen.is_empty() and job._left() == had)
	main.car.teleport(Transform3D(Basis(), Vector3(-4, 0.1, 52)))
	main._set_driving(true)
	await wait(0.2)
	check("au volant, la livraison s'arrête", jobs.current == null)
	main._set_driving(false)
	await wait(0.2)
	await free_after("livraison abandonnée")
	JobBook.next_day()
	var rep := JobBook.rep("gerard")
	jobs.start("scrap")
	await wait(0.1)
	jobs.stop("epreuve")
	check("une épreuve n'enlève pas de confiance", JobBook.rep("gerard") == rep and jobs.current == null)
	await free_after("mis de côté")
	# pendant un boulot, une sauvegarde garde tout
	JobBook.add_rep("marcel", 45.0)
	JobBook.note_done("garage", 0.9, 60)
	jobs.start("scrap")
	main._save()
	var money := State.money
	var before := State.jobs.duplicate(true)
	jobs.stop("quitte")
	State.jobs = {}
	State.money = 0
	check("la partie se relit", State.load_game() != false)
	check("argent et confiance retrouvés", State.money == money and is_equal_approx(JobBook.rep("marcel"), float(before["rep"]["marcel"])) and JobBook.done("garage") == int(before["done"]["garage"]), [State.money, money, JobBook.rep("marcel")])
	check("la remise suit la confiance", JobBook.price("marcel", 100) < 100, JobBook.price("marcel", 100))
	for odd: Variant in [null, [], {"rep": 3, "today": "x", "day": "lundi"}, {"rep": {"marcel": "beaucoup"}}]:
		State.jobs = odd if odd is Dictionary else {}
		check("carnet abîmé accepté", JobBook.rep("marcel") == 0.0 and JobBook.left("garage") == 3 and JobBook.day() == 0)
	var friend := Humanoid.new()
	add_child(friend)
	friend.build(Humanoid.random_look())
	Jobs.show_on(friend, "porter:cagette")
	check("un ami porte sa cagette", friend.gesture_kind == "porter" and friend.get_node_or_null("Porte") != null)
	Jobs.show_on(friend, "danser:../../x")
	check("un geste inconnu est ignoré", friend.gesture_kind == "" and friend.get_node_or_null("Porte") == null)
	friend.queue_free()
