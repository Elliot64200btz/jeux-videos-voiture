extends "res://tests/boulots2.gd"
## Photos des boulots de la 0.8 en plein travail. Arguments : dossier, puis leurs noms.

var out := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	RenderingServer.render_loop_enabled = false
	get_tree().node_added.connect(func(n: Node) -> void:
		if n is World:
			(n as World).visible = false)      # le décor n'est montré que pour la photo : sinon chaque image prend une seconde
	await begin("user://photos_boulots2_%s.json" % args[1])
	Graphics.apply(Graphics.BALANCED, main.view, main.world.environment, main.world.sun)
	main.world.weather.choose("clair", true)
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	State.tips_seen = ["welcome", "controls", "boulots", "junkyard", "bought", "garage"]
	print("prêt ", Time.get_ticks_msec())
	for i in range(1, args.size()):
		await picture(args[i])
	OS.kill(OS.get_process_id())


## La caméra du jeu, tournée vers ce que fait le personnage. yaw : par rapport à son regard.
func snap(n: String, side := 0.7, pitch := -0.18) -> void:
	main.camera.yaw = main.avatar.body.rotation.y + side
	main.camera.pitch = pitch
	main.camera.snap()
	await wait(0.15)
	main.world.visible = true
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, n], 0.92)
	RenderingServer.render_loop_enabled = false
	main.world.visible = false
	print("photo ", n, " ", Time.get_ticks_msec())


func picture(id: String) -> void:
	main.avatar.global_position = JobYard.POSTS[JobBook.JOBS[id]["boss"]][0] + Vector3(-1.5, 0.1, 0)
	JobBook.next_day()
	jobs.start(id)
	await wait(0.3)
	var job := jobs.current
	if job == null:
		print("PAS COMMENCÉ ", id, " ", jobs.refusal(id))
		return
	if job is HoldJob:
		var h := job as HoldJob
		for k in (2 if id != "wash" else 6):
			await go(h.spots[k]["at"], 0.5)
			await keep(func() -> bool: return h.spots[k]["done"] or h._swing > 0.4)
		await go(h.spots[2 if id != "wash" else 6]["at"], 0.5)
		hold("interact", true)
		await wait(0.9)
		await snap(id)
	elif job is HaulJob:
		var h := job as HaulJob
		var last := mini(5, h._loads.size() - 1)
		for k in last:
			await go(h._loads[k]["from"], 0.9)
			await tap("interact")
			var to: Vector3 = h._place_of(h._loads[h._hand])
			await go(to, 1.1, to + (main.avatar.global_position - to).normalized() * 2.4)
			await tap("interact")
		await go(h._loads[last]["from"], 0.9)
		await snap(id + "_tas", 0.4, -0.3)
		await tap("interact")
		var goal: Vector3 = h._place_of(h._loads[h._hand])
		await go(goal, 1.6, goal + (main.avatar.global_position - goal).normalized() * 3.4)
		await wait(0.4)
		await snap(id, 0.8, -0.25)
	elif job is MowJob:
		var m := job as MowJob
		await go(m._parked, 1.2)
		await tap("interact")
		for row in 4:
			main.avatar.global_position = m.ground(m._lawn.position.x - 1.5, m._lawn.position.y + 0.3 + row * 0.62) + Vector3.UP * 0.05
			main.camera.yaw = -PI / 2
			hold("move_forward", true)
			for k in 900:
				await get_tree().physics_frame
				if main.avatar.global_position.x > m._lawn.end.x - (0.9 if row < 3 else 7.0):
					break
		await snap(id, 0.9, -0.3)
	elif job is PumpJob:
		var p := job as PumpJob
		while p._state != "sert":
			await wait(0.3)
		await go(p._tail(), 0.6, p._tail() + Vector3(0, 0.1, 0.8))
		p._nozzle = p._client["fuel"]
		hold("interact", true)
		await wait(1.2)
		await snap(id, 0.9, -0.12)
	elif job is RideJob:
		var r := job as RideJob
		await park(r._spot(r._ride()["from"]) + Vector3(3.4, 0, 0))
		main.camera.snap()
		await snap_car(id + "_attend", 0.9)
		await wait(4.0)
		await snap_car(id + "_bord", 2.4)
	elif job is DropJob:
		var d := job as DropJob
		await go(d._start, 1.2)
		await tap("interact")
		var s: Dictionary = d._stops[0]
		await park(s["at"] + Vector3(6.0, 0, 6.0))
		main._set_driving(false)
		await go(s["at"], 0.9)
		await wait(0.3)
		await tap("interact")
		await wait(0.9)
		await snap(id, 0.6)
	elif job is FixJob:
		var f := job as FixJob
		var c: Dictionary = f._calls[0]
		await park(c["at"] + Basis(Vector3.UP, c["yaw"]) * Vector3(0, 0, 14.0), c["yaw"])
		main._set_driving(false)
		await go(f._npc.global_position, 1.6)
		await tap("interact")
		await snap(id, 0.5, -0.2)
	release_all()
	jobs.stop("epreuve")
	if main.driving:
		main._set_driving(false)
	await wait(0.2)


func snap_car(n: String, side: float) -> void:
	main.camera.set_process(false)
	var lens: Camera3D = main.camera.cam
	var c: GameCar = main.car
	lens.global_position = c.global_position + Basis(Vector3.UP, side) * Vector3(0, 1.7, 5.2)
	lens.look_at(c.global_position + Vector3.UP * 0.8)
	await wait(0.1)
	main.world.visible = true
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, n], 0.92)
	RenderingServer.render_loop_enabled = false
	main.world.visible = false
	main.camera.set_process(true)
	print("photo ", n, " ", Time.get_ticks_msec())
