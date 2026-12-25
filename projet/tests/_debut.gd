extends Node
## Les premières minutes, telles que le joueur les voit : accueil, arrivée, premiers pas, premier départ.
var main: Node
var out := ""

func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame

func shot(name_: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 10:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name_])
	print("photo ", name_)
	RenderingServer.render_loop_enabled = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	out = OS.get_cmdline_user_args()[0]
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://debut.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(1.0)
	await shot("1_accueil")
	main._on_new_game("citadine", {"gender": 0, "skin": 1, "eyes": 0, "hair": 1, "hair_style": 0, "outfit": 0, "top": 0, "bottom": 0})
	await wait(1.6)
	await shot("2_arrivee")
	Input.action_press("throttle")
	await wait(1.4)
	Input.action_release("throttle")
	await wait(0.3)
	await shot("3_a_pied")
	main._set_driving(true)
	main.car.start_engine()
	await wait(0.4)
	Input.action_press("throttle")
	await wait(3.0)
	await shot("4_premier_depart")
	Input.action_release("throttle")
	OS.kill(OS.get_process_id())
