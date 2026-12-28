extends Node
## Les voitures oubliées dans leur décor : -- <dossier> numéro[r] … ; r : avec ses ronces.
const Finds := preload("res://scripts/dealer/finds.gd")
var finds: Finds
var world: World
func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	var t0 := Time.get_ticks_msec()
	world = World.new()
	add_child(world)
	world.build()
	for probe in world.find_children("*", "ReflectionProbe", true, false):
		probe.free()                     # inutiles pour juger le paysage, et très lents ici
	print("MONDE construit en %d ms" % (Time.get_ticks_msec() - t0))
	var view := View3D.new()
	add_child(view)
	Graphics.apply(Graphics.BALANCED, view, world.environment, world.sun)
	world.scenery.set_quality(Graphics.BALANCED)
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.far = 9000.0
	cam.current = true
	add_child(cam)
	await get_tree().physics_frame
	await get_tree().physics_frame
	State.plate = "AB-123-CD"
	finds = Finds.new()
	add_child(finds)
	finds.set_process(false)
	finds.game = self
	for k in range(1, args.size()):
		var i := int(args[k])
		State.finds[str(i)] = Finds.HIDDEN if args[k].ends_with("r") else Finds.SEEN
		finds._put(i)
		var row: Array = Finds.CARS[i]
		var b := Basis(Vector3.UP, row[3])
		cam.global_position = row[2] + b * Vector3(-2.6, 1.75, -4.6)
		cam.look_at(row[2] + Vector3(0, 0.6, 0))
		for w in 6:
			await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		for w in 3:
			await RenderingServer.frame_post_draw
		print("VUE ", args[k])
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args[0], args[k]])
		RenderingServer.render_loop_enabled = false
	get_tree().quit()
