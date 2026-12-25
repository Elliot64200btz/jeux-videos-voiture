extends Node
## Photos pendant une épreuve : args "id,voiture,t1,t2,…" (secondes de course ; -1 = décompte)
var main: Node
var pilot: AIDriver

func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame

func _physics_process(_d: float) -> void:
	if main != null and main.race != null and main.race.state == "running":
		main.car.controlled = false

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var a := args[1].split(",")
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://eprvue.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	await wait(0.3)
	main._on_new_game(a[1], Humanoid.random_look())
	main.car.look["rust"] = 0.1
	main.car.refresh_look()
	main.world.weather.running = false
	main.world.weather.set_hour(17.0)
	main.world.weather.choose("clair", true)
	State.tips_seen = ["welcome", "controls"]
	main.hud._tip_queue.clear()
	var host: Vector3 = main.events.hosts[a[0]].npc.global_position
	main.car.teleport(Transform3D(Basis(), Vector3(host.x + 5, main.world.ground_at(host.x + 5, host.z + 5) + 0.2, host.z + 5)))
	main._set_driving(true)
	await wait(0.6)
	if a[2] == "i":
		main.events.invite(a[0])
		await _shot(out, a, "i")
		OS.kill(OS.get_process_id())
	main.events.launch(a[0])
	while main.race.state != "countdown" or main.events.busy:
		await get_tree().physics_frame
	var race: Race = main.race
	pilot = AIDriver.new()
	add_child(pilot)
	pilot.others = race.racers.map(func(r): return r.car)
	if a[0] == "arene":
		pilot.mode = "arene"
		pilot.arena = main.world.places.quarry_center
		pilot.car = main.car
	elif a[0] != "drift":
		pilot.setup(main.car, race.path, race.player.index, race.closed, race.road)
	for n in range(2, a.size()):
		var t := float(a[n])
		if t < 0.0:
			while race.countdown > 1.6:
				await get_tree().physics_frame
		else:
			while race.time < t and race.state != "done":
				pilot.active = race.state == "running" and a[0] != "drift"
				await get_tree().physics_frame
		await _shot(out, a, a[n])
	OS.kill(OS.get_process_id())

func _shot(out: String, a: PackedStringArray, tag: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/e_%s_%s.png" % [out, a[0], tag])
	RenderingServer.render_loop_enabled = false
	print("VUE ", a[0], " ", tag)
