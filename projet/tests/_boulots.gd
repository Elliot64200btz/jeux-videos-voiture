extends "res://tests/boulots.gd"
## Photos des petits boulots. Arguments : dossier, puis « garage » ou « dehors ».

var out := ""


func _ready() -> void:
	var lots: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("/"):
			out = a
		else:
			lots.append_array(a.split(" "))
	RenderingServer.render_loop_enabled = false
	await begin("user://photos_boulots.json")
	main.world.weather.choose("clair", true)
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	State.money = 640
	State.tips_seen = ["welcome", "controls", "boulots", "junkyard", "bought", "garage"]
	if "garage" in lots:
		await garage_photos()
	if "garage2" in lots:
		await garage_photos_2()
	if "dehors" in lots:
		await outside_photos()
	OS.kill(OS.get_process_id())


func shot(n: String, settle := 0.3) -> void:
	await wait(settle)
	RenderingServer.render_loop_enabled = true
	for i in maxi(3, int(OS.get_environment("IMAGES"))):
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])
	RenderingServer.render_loop_enabled = false
	print("photo ", n)


## Avance jusqu'à l'étape voulue en appliquant l'effet des précédentes.
func advance(until: String) -> GarageScreen:
	var s: GarageScreen = jobs.screen
	while not str(s.step["title"]).begins_with(until):
		match s.step["k"]:
			"press": (s.step["do"] as Callable).call(1.0)
			"lift":
				s.lift = float(s.step["to"])
				s.garage.raise(s.lift)
			"nuts":
				for n: JobNut in s.nuts:
					n.stuck = 0.0
					n.out = {"free": 0.0, "off": 1.0, "on": 0.0, "set": 0.0}[s.step["mode"]]
					n.torque = n.goal if s.step["mode"] == "set" else 0.0
					n.place()
			"align":
				s._value = 0.0
				s._t = 1.0
				s._spin_wheel(0.0)
				s._make_wheel_nuts(false)
			"flip":
				s._flags = [true, true]
				s.busy = 0.0
				s._flip_button("put")
				s.busy = 0.0
				await wait(0.3)
				continue
		s._next()
		await wait(0.05)
	await wait(0.2)
	return s


func garage_photos() -> void:
	main.avatar.global_position = Vector3(-72, 0.1, 42)
	jobs._brief("garage")
	await shot("g00_explication")
	main.modal.close()
	find_day(["plaquettes"])
	jobs.start("garage")
	var s := await advance("Débloquer")
	point(s.seen((s.nuts[1] as JobNut).global_position))
	hold("interact", true)
	hold("left", true)
	await shot("g01_debloquer", 0.12)
	release_all()
	s = await advance("Dévisser l'étrier")
	point(s.seen((s.nuts[0] as JobNut).global_position))
	await shot("g02_etrier")
	s = await advance("Repousser")
	s._value = 0.5
	await shot("g03_piston", 0.02)
	s = await advance("Poser les plaquettes")
	await shot("g04_plaquettes")
	s = await advance("Aligner")
	await shot("g05_aligner")
	s = await advance("Serrer au couple")
	(s.nuts[0] as JobNut).torque = 108.0
	(s.nuts[2] as JobNut).torque = 86.0
	for n: JobNut in s.nuts:
		n.out = 0.0
	point(s.seen((s.nuts[2] as JobNut).global_position))
	hold("interact", true)
	await shot("g06_couple", 0.1)
	release_all()
	jobs.stop("quitte")


func garage_photos_2() -> void:
	main.avatar.global_position = Vector3(-72, 0.1, 42)
	find_day(["roue"])
	jobs.start("garage")
	var s: GarageScreen = jobs.screen
	point(s.seen((s.nuts[1] as JobNut).global_position))
	hold("interact", true)
	hold("left", true)
	await shot("g07_debloquer", 0.25)
	release_all()
	s.garage.marks = [[0.95, 1.0]]
	s.garage.done()
	await shot("g07b_paie")
	main.modal.close()
	find_day(["vidange"])
	jobs.start("garage")
	s = await advance("Dévisser le bouchon")
	point(s.seen((s.nuts[0] as JobNut).global_position))
	hold("interact", true)
	hold("left", true)
	await shot("g08_bouchon", 0.12)
	release_all()
	s = await advance("Garder le bac")
	for i in 150:
		point(s.seen(s.car.global_transform * Vector3(s._fall.x + 0.12, s._pan.y + 0.10, s._fall.z)))
		await get_tree().process_frame
	await shot("g09_vidange", 0.02)
	s = await advance("Remplir")
	hold("interact", true)
	await wait(1.8)
	await shot("g10_huile", 0.02)
	release_all()
	jobs.stop("quitte")
	find_day(["batterie", "roue"])
	jobs.start("garage")
	s = await advance("Débrancher")
	point(s.seen((s.nuts[0] as JobNut).global_position))
	await shot("g11_cosses")
	s = await advance("Brosser")
	await shot("g12_brosser")
	s = await advance("Poser la batterie")
	await shot("g13_batterie")


func look_at_point(from: Vector3, to: Vector3, pitch := -0.08) -> void:
	main.avatar.global_position = from + Vector3.UP * 0.05
	var d := to - from
	main.avatar.body.rotation.y = atan2(-d.x, -d.z)
	main.camera.yaw = atan2(-d.x, -d.z)
	main.camera.pitch = pitch
	main.camera.snap()


func outside_photos() -> void:
	look_at_point(Jobs.BOARD + Basis(Vector3.UP, Jobs.BOARD_YAW) * Vector3(-0.9, 0, -2.2), Jobs.BOARD)
	await shot("d01_tableau", 0.6)
	jobs.open_board()
	await shot("d02_annonces")
	main.modal.close()
	look_at_point(Jobs.PAULETTE + Vector3(2.2, 0, 1.2), Jobs.PAULETTE)
	await shot("d03_paulette", 0.8)
	jobs.talk()
	await shot("d04_menu_paulette")
	main.modal.close()
	jobs.start("bread")
	var job := jobs.current as DeliveryJob
	look_at_point(Vector3(-12, 0, 47), Vector3(-30, 0, 40))
	main.camera.yaw += 2.4
	hold("move_forward", true)
	await wait(0.7)
	await shot("d05_cagette", 0.02)
	release_all()
	var s: Dictionary = job._stops[0]
	for o: Dictionary in job._stops:
		if o["door"]["who"][3] == "":
			s = o
			break
	var d: Dictionary = s["door"]
	var face := Basis(Vector3.UP, d["yaw"])
	look_at_point(d["at"] + face * Vector3(0.5, 0, 0.6), d["sill"])
	await wait(0.3)
	await tap("interact")
	await wait(3.0)
	look_at_point(d["at"] + face * Vector3(0.9, 0, 1.0), d["sill"])
	await shot("d06_porte", 0.6)
	job._give()
	await shot("d07_donner")
	main.modal.close()
	jobs.stop("quitte")
	jobs.start("parcels")
	look_at_point(Vector3(-12, 0, 47), Vector3(-30, 0, 40))
	main.camera.yaw += 2.4
	await shot("d08_colis")
	jobs.stop("quitte")
	jobs.start("scrap")
	var sj := jobs.current as ScrapJob
	look_at_point(Vector3(87.6, 0.3, 285.5), Vector3(87.0, 0.3, 291.0), -0.12)
	await shot("d09_bennes", 0.5)
	var at: Vector3 = sj._items[0]["at"]
	look_at_point(at + Vector3(1.1, 0, 0.4), at, -0.35)
	await shot("d10_objet", 0.5)
	sj._take(0)
	look_at_point(Vector3(ScrapJob.BIN_X["alu"], 0, -5.7), Vector3(ScrapJob.BIN_X["alu"], 0, -3.5), -0.12)
	main.camera.yaw += 0.5
	await wait(0.4)
	press("interact", true)
	await wait(0.62)
	await shot("d11_lancer", 0.02)
	press("interact", false)
	await wait(0.9)
	look_at_point(ScrapJob.SCALE + Vector3(1.0, 0, -2.0), ScrapJob.SCALE, -0.12)
	await shot("d12_balance", 0.4)
	jobs.stop("quitte")
	main._open_map()
	await shot("d13_carte", 0.4)
