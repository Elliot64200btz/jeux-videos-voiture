extends "res://tests/_ville.gd"
## Photos de la concession en jeu. Arguments : dossier, puis dehors, hall, choix, jantes, bon, livre, nuit.

const Showroom := preload("res://scripts/world/city_showroom.gd")
const Order := preload("res://scripts/dealer/order.gd")


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://vue_vente.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(0.2)
	main._on_new_game("citadine", Humanoid.known("Kévin"))
	await wait(0.4)
	main._set_driving(false)
	var w: Weather = main.world.weather
	w.running = false
	w.choose("clair", true)
	w.set_hour(16.0)
	State.money = 31000
	eye = Camera3D.new()
	eye.far = 9000.0
	add_child(eye)
	main.car.teleport(Transform3D(Basis(Vector3.UP, 1.2), Vector3(652, 4.3, 291.5)))
	main.avatar.global_position = Vector3(647, Showroom.FLOOR + 0.1, 299.5)
	main.avatar.body.rotation.y = PI
	main.camera.yaw = PI
	var place: Node = main.dealership
	for i in 60:
		if place._motor == null:
			await wait(0.3)
	main.hud.visible = false
	for what in args.slice(1):
		match what:
			"dehors":
				await shot(what, Vector3(626, 7.0, 279), Vector3(648, 6.2, 303), 62.0)
			"hall":
				await shot(what, Vector3(646.5, 5.8, 299.3), Vector3(650.5, 5.1, 312.5), 74.0)
			"accueil":
				await shot(what, Vector3(655.6, 5.7, 306.5), Vector3(660.4, 5.4, 304.0), 60.0)
			"moteur":
				await shot(what, Vector3(652.6, 5.5, 309.4), Vector3(658.5, 5.2, 312.6), 58.0)
			"choix":
				place.configure("pivert", {"paint": Data.PAINT_COLORS["Bleu électrique"], "finish": "nacre"})
				await wait(1.5)
				await shot(what)
			"jantes":
				place.configure("raiju", {"rim_style": "nid"})
				main.modal._go("Jantes")
				await wait(1.5)
				await shot(what)
			"bon":
				place.configure("pivert", {"finish": "nacre", "packs": ["pneus", "becquet"]})
				main.modal._checkout()
				await wait(0.5)
				await shot(what)
			"livre":
				if main.modal != null:
					main.modal.close()
				place.buy(Order.plain("pivert"), -1, true)
				await wait(2.0)
				await shot(what)
			"nuit":
				w.set_hour(22.5)
				await wait(1.0)
				await shot(what, Vector3(636, 6.0, 276), Vector3(650, 6.2, 303), 62.0)
	OS.kill(OS.get_process_id())
