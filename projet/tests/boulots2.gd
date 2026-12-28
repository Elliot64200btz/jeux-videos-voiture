extends "res://tests/boulots.gd"
## Les seize boulots de la 0.8, chacun joué du début à la fin par les commandes. Arguments : leurs noms (rien : tout).

const JobYard := preload("res://scripts/jobs/job_yard.gd")
const HoldJob := preload("res://scripts/jobs/hold_job.gd")
const HaulJob := preload("res://scripts/jobs/haul_job.gd")
const MowJob := preload("res://scripts/jobs/mow_job.gd")
const PumpJob := preload("res://scripts/jobs/pump_job.gd")
const RideJob := preload("res://scripts/jobs/ride_job.gd")
const DropJob := preload("res://scripts/jobs/drop_job.gd")
const FixJob := preload("res://scripts/jobs/fix_job.gd")
const GlassJob := preload("res://scripts/jobs/glass_job.gd")
const Plan := preload("res://scripts/world/city_plan.gd")
## Gain attendu quand le travail est bien fait : [au moins, au plus].
const GAINS := {"flowers": [35, 75], "posters": [30, 75], "litter": [35, 75], "mow": [25, 70], "bins": [25, 65], "windows": [50, 95], "market": [45, 90],
	"pizza": [35, 100], "moving": [45, 95], "wood": [45, 90], "site": [60, 110], "pump": [35, 90], "wash": [45, 95], "fix": [50, 95], "tower": [65, 130], "taxi": [40, 190], "express": [60, 125]}


func _ready() -> void:
	var todo := Array(OS.get_cmdline_user_args())
	await begin("user://test_boulots2_%s.json" % "_".join(todo).left(40))
	if todo.is_empty():
		todo = GAINS.keys()
	for id: String in todo:
		await one(id)
	print("--- %d échec(s) ---" % failures)
	OS.kill(OS.get_process_id())


func one(id: String) -> void:
	JobBook.next_day()
	while JobBook.rush() == id:
		JobBook.next_day()
	main.world.weather.set_hour(14.5)
	await wait(0.6)
	var boss: String = JobBook.JOBS[id]["boss"]
	var label: String = JobBook.JOBS[id]["title"]
	var money := State.money
	var rep := JobBook.rep(boss)
	if boss != "nadia":
		var post: Vector3 = JobYard.POSTS[boss][0]
		await go(post + Basis(Vector3.UP, JobYard.POSTS[boss][1]) * Vector3(0, 0, -1.6), 0.5)
		check(label + " : le patron parle", str(main._find_interaction()[0]).contains("Parler"), main._find_interaction()[0])
		await tap("interact")
		check(label + " : au menu", await press_button(label))
	else:
		jobs.brief(id)
	await press_button("C'est parti")
	await wait(0.3)
	var job := jobs.current
	check(label + " : commence", job != null and job.id == id, jobs.refusal(id))
	if job == null:
		return
	if job is GlassJob:
		await glass(job)
	elif job is HoldJob:
		await hold_work(job)
	elif job is HaulJob:
		await haul(job)
	elif job is MowJob:
		await mow(job)
	elif job is PumpJob:
		await pump(job)
	elif job is RideJob:
		await ride(job)
	elif job is DropJob:
		await drop(job)
	elif job is FixJob:
		await fix(job)
	release_all()
	await wait(0.3)
	var gain := State.money - money
	var taken: float = job.seconds if is_instance_valid(job) else -1.0
	if main.driving:
		main._set_driving(false)
	check(label + " : payé", jobs.current == null and gain >= GAINS[id][0] and gain <= GAINS[id][1] and JobBook.rep(boss) > rep, "%d €, confiance %.1f -> %.1f, %d s" % [gain, rep, JobBook.rep(boss), taken])
	await free_after(label)


func offered() -> String:
	return str(main._find_interaction()[0]).get_slice("] ", 1)


## Maintient la touche jusqu'à ce que la condition soit remplie.
func keep(until: Callable, most := 12.0) -> void:
	hold("interact", true)
	for i in int(most * 120.0):
		await get_tree().physics_frame
		if until.call():
			break
	hold("interact", false)
	await wait(0.08)


func hold_work(job: HoldJob) -> void:
	for turn in job.spots.size() * 2 + 6:
		if jobs.current != job:
			return
		if job.count_done() == job.spots.size():
			break
		if job.uses > 0 and job.left <= 0:
			var from: Vector3 = job.refill_at
			await go(from + Vector3(0, 0, -(3.6 if job.id == "flowers" else 0.9)), 0.4)
			check("   le plein", offered() == job.refill, offered())
			await tap("interact")
			continue
		var i := -1
		for k in job.spots.size():
			if not job.spots[k]["done"] and job._ready_for(k):
				i = k
				break
		await go(job.spots[i]["at"], 0.5)
		if not offered().contains("maintiens"):
			check("   endroit %d" % i, false, [offered(), main.avatar.global_position, job.spots[i]["at"]])
			return
		await keep(func() -> bool: return job._busy < 0 and job.seconds > 0.0 and job.spots[i]["done"] or (job._swing > 0.0 and absf(job._needle() - 0.5) < 0.05))
	check("   tout est fait", job.count_done() == job.spots.size(), job.count_done())
	await go(job.boss_at + Basis(Vector3.UP, JobYard.POSTS[job.boss][1]) * Vector3(0, 0, -1.6), 0.5)
	await tap("interact")


func glass(job: GlassJob) -> void:
	await wait(2.6)
	for turn in 40:
		if job.count_done() == job.spots.size():
			break
		var a: PlayerAvatar = main.avatar
		if a.global_position.distance_to(job._cradle.global_position) > 3.6:
			check("   sur la nacelle", false, [a.global_position, job._cradle.global_position])
			return
		if offered().begins_with("Descendre"):
			await tap("interact")
			await wait(3.0)
			continue
		if job.left <= 0:
			await go(Vector3(job.refill_at.x, job._cradle.global_position.y + 0.05, job.refill_at.z), 0.5, a.global_position)
			check("   raclette", offered() == job.refill, offered())
			await tap("interact")
			continue
		var i := -1
		for k in job.spots.size():
			if not job.spots[k]["done"] and job._ready_for(k):
				i = k
				break
		await go(job.spots[i]["at"], 0.4, a.global_position)
		if not offered().contains("maintiens"):
			check("   vitre %d" % i, false, [offered(), a.global_position, job.spots[i]["at"]])
			return
		await keep(func() -> bool: return job._busy < 0 and job.spots[i]["done"])
	check("   tout est propre", job.count_done() == job.spots.size(), job.count_done())
	await wait(2.4)
	check("   revenu en bas", main.avatar.global_position.distance_to(job.boss_at) < 4.0, main.avatar.global_position)
	await go(job.boss_at + Vector3(0, 0, 1.6), 0.5, main.avatar.global_position)
	await tap("interact")


func haul(job: HaulJob) -> void:
	for n in job._loads.size():
		var i := -1
		for k in job._loads.size():
			if job._loads[k]["state"] == 0:
				i = k
				break
		var l: Dictionary = job._loads[i]
		await go(l["from"], 0.9)
		await tap("interact")
		await wait(0.1)
		if job._hand < 0:
			check("   prendre %s" % l["what"], false, [offered(), main.avatar.global_position, l["from"]])
			return
		var to: Vector3 = job._place_of(job._loads[job._hand])
		await go(to, 1.1, to + (main.avatar.global_position - to).normalized() * 2.4)
		if not (offered().begins_with("Poser ici") or offered().begins_with("Donner")):
			check("   poser %s" % l["what"], false, [offered(), main.avatar.global_position, to])
			return
		await tap("interact")
		await wait(0.1)


func mow(job: MowJob) -> void:
	await go(job._parked, 1.2)
	await tap("interact")
	await wait(0.2)
	check("   la tondeuse roule", job._rolling and job.game.avatar.body.gesture_kind == "pousser", offered())
	var a: PlayerAvatar = main.avatar
	var r: Rect2 = job._lawn
	var row := 0
	var z := r.position.y + 0.3
	while z < r.end.y + 0.2 and job.share() < 0.965:
		var right := row % 2 == 0
		var x := r.position.x - 1.5 if right else r.end.x + 1.5
		a.global_position = job.ground(x, z) + Vector3.UP * 0.05
		main.camera.yaw = -PI / 2 if right else PI / 2
		hold("move_forward", true)
		for k in 2400:
			await get_tree().physics_frame
			if (a.global_position.x > r.end.x - 0.9) if right else (a.global_position.x < r.position.x + 0.9):
				break
		hold("move_forward", false)
		z += 0.62
		row += 1
	check("   pelouse tondue", job.share() > 0.96, "%.2f en %d s" % [job.share(), job.seconds])
	await tap("interact")


func pump(job: PumpJob) -> void:
	for c in 4:
		for k in 60:
			if job._state == "sert":
				break
			await wait(0.5)
		if job._state != "sert":
			check("   client %d arrive" % c, false, [job._state, job._car.global_position if job._car != null else null, job._far])
			return
		await go(job._tail(), 0.6, job._tail() + Vector3(0, 0.1, 0.8))
		if job._nozzle != job._client["fuel"]:
			await tap("handbrake")
		check("   bon pistolet", job._nozzle == job._client["fuel"] and offered().begins_with("Servir"), offered())
		await keep(func() -> bool: return job._amount >= float(job._client["ask"]) - 0.05)
		if job._client["clean"]:
			await go(job._nose(), 0.5, job._nose() + Vector3(0, 0.1, 0.6))
			await keep(func() -> bool: return job._wiped, 4.0)
			check("   pare-brise", job._wiped, offered())
			await go(job._tail(), 0.6, job._tail() + Vector3(0, 0.1, 0.8))
			main.avatar.global_position = job._car.global_position + job._car.global_basis * Vector3(1.9 * signf(job._car.to_local(job._tail()).x), 0.1, 2.9)
			await wait(0.1)
		else:
			await wait(0.1)
		check("   encaisser", offered() == "Encaisser", offered())
		await tap("interact")
		main.avatar.global_position = Vector3(320.0, 0.6, 432.0)
	for k in 40:
		if jobs.current != job:
			return
		await wait(0.5)


## La voiture, arrêtée à cet endroit-là.
func park(at: Vector3, yaw := 0.0) -> void:
	if not main.driving:
		main._set_driving(true)
	main.car.teleport(Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * 0.5))
	await wait(0.5)


## Devant quelqu'un : au bord de la route, ou en ville sur la file la plus proche, dans le bon sens.
func pull_up(at: Vector3) -> void:
	for n in 300:                          # pas sous le nez de quelqu'un
		if main.traffic.cars.all(func(c: Node3D) -> bool: return c.global_position.distance_to(at) > 28.0):
			break
		await wait(0.1)
	if not Plan.inside(at.x, at.z):
		await park(at + Vector3(3.4, 0, 0))
		return
	var k := Plan.crossing(at)
	var x := at.x - float(Plan.XS[k.x])
	var z := at.z - float(Plan.ZS[k.y])
	if absf(x) < absf(z):
		await park(Vector3(Plan.XS[k.x] + 2.4 * signf(x), at.y, at.z), 0.0 if x > 0.0 else PI)
	else:
		await park(Vector3(at.x, at.y, Plan.ZS[k.y] + 2.4 * signf(z)), -PI * 0.5 if z > 0.0 else PI * 0.5)


func ride(job: RideJob) -> void:
	for n in 3:
		var r: Dictionary = job._ride()
		var from: Vector3 = job._spot(r["from"])
		await pull_up(from)
		for k in 24:
			await wait(0.25)
			if r["state"] == 1:
				break
		check("   client %d monte (%s)" % [n + 1, RideJob.STOPS[r["from"]][0]], r["state"] == 1 and job._seated != null, [main.car.global_position, from, main.car.linear_velocity.length()])
		if r["state"] != 1:
			return
		await wait(1.0)
		var to: Vector3 = job._spot(r["to"])
		await pull_up(to)
		for k in 24:
			await wait(0.25)
			if r["state"] == 2:
				break
		check("   et descend (%s)" % RideJob.STOPS[r["to"]][0], r["state"] == 2, [main.car.global_position, to, r["calm"]])
		if r["state"] != 2:
			return


func drop(job: DropJob) -> void:
	await go(job._start, 1.2)
	check("   le chargement", offered().begins_with("Prendre les"), offered())
	await tap("interact")
	for s: Dictionary in job._stops:
		await park(s["at"] + Vector3(6.0, 0, 6.0))
		main._set_driving(false)
		await go(s["at"], 0.9)
		await wait(0.15)
		check("   chez %s" % s["title"], (offered().begins_with("Sonner") or offered().begins_with("Remettre")) and job.carried != "", [offered(), job.carried, main.avatar.global_position, s["at"]])
		await tap("interact")
		await wait(0.4)
		check("   livré", s["done"], job.said)
	await wait(3.0)


func fix(job: FixJob) -> void:
	for n in 2:
		var c: Dictionary = job._calls[job._now]
		await park(c["at"] + Basis(Vector3.UP, c["yaw"]) * Vector3(0, 0, 14.0), c["yaw"])
		main._set_driving(false)
		await go(job._npc.global_position, 1.6)
		check("   %s, %s" % [c["trouble"], c["who"][0]], offered().begins_with("Demander"), [offered(), c["at"]])
		await tap("interact")
		await go(job._boot(), 0.7)
		check("   le coffre", offered().contains("coffre"), offered())
		await tap("interact")
		check("   le matériel", await press_button(FixJob.TOOLS[FixJob.TROUBLES[c["trouble"]][0]]))
		await go(job._work_place(), 0.6)
		check("   au bon endroit", offered().contains("maintiens"), [offered(), main.avatar.global_position, job._work_place()])
		await keep(func() -> bool: return c["done"], 7.0)
		check("   réparé", c["done"], job._part)
		await wait(5.4)
