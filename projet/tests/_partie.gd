extends Node
## Photographie une vraie partie reprise : à pied, au volant, vue intérieure, atelier.
var out := ""
func steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func shot(name: String) -> void:
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("photo ", name)

func _ready() -> void:
	out = OS.get_cmdline_user_args()[0]
	State.save_path = "user://save.json"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await steps(20)
	await shot("0_menu")
	main._on_resume()
	await steps(60)
	await shot("1_a_pied")
	main._set_driving(true)
	print("démarrage : ", main.car.start_engine())
	await steps(90)
	await shot("2_volant")
	print("pannes : ", main.hud.get("_warnings") if "_warnings" in main.hud else "")
	print("FIN")
	get_tree().quit()
