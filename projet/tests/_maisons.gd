extends Node3D
## Le village sans la région, pour juger vite les maisons et la lumière.
## Arguments : <dossier> puis des vues « x,y,z,cap,plongée,champ,heure,temps » ; variable MAISONS=seules pour quatre maisons d'essai.
var world: World
var cam: Camera3D


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	get_viewport().msaa_3d = Viewport.MSAA_4X
	world = World.new()
	add_child(world)
	_partial(world)
	cam = Camera3D.new()
	cam.near = 0.1
	cam.far = 900.0
	add_child(cam)
	cam.make_current()

	get_viewport().scaling_3d_scale = 1.0
	world.weather.camera = cam
	var start := Time.get_ticks_msec()
	for n in range(1, args.size()):
		var a := args[n].split(",")
		cam.position = Vector3(float(a[0]), float(a[1]), float(a[2]))
		cam.rotation_degrees = Vector3(-float(a[4]), float(a[3]), 0)
		cam.fov = float(a[5])
		world.weather.running = false
		world.weather.set_hour(float(a[6]))
		world.weather.choose(a[7], true)
		await _shoot("%s/m%d.png" % [args[0], n], Graphics.BALANCED)
		print("VUE ", args[n], " appels ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			" triangles ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " ms ", Time.get_ticks_msec() - start)
		if a[7] == "pluie":
			await _shoot("%s/m%d_ultra.png" % [args[0], n], Graphics.ULTRA)      # les reflets de l'écran
	get_tree().quit()


func _shoot(path: String, level: int) -> void:
	Graphics.level = level
	Graphics.set_screen_effects(world.environment, level)
	world.houses.set_quality(level)
	for i in 4:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in int(OS.get_environment("IMAGES")) if OS.get_environment("IMAGES") != "" else 12:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	RenderingServer.render_loop_enabled = false


## Les étapes de World.build, sans la région ni les lieux éloignés.
func _partial(w: World) -> void:
	w._rng.seed = 2024
	w._solid = StaticBody3D.new()
	w.add_child(w._solid)
	w._deco.seed = 31
	w.scenery = Scenery.new()
	w.add_child(w.scenery)
	w.scenery.setup(w)
	w.region = Region.new()
	w.region.world = w
	w._make_materials()
	w.houses = Houses.new()
	w.add_child(w.houses)
	w.houses.setup(w.scenery.noise())
	w.streets = Streets.new()
	w.add_child(w.streets)
	w._sky_and_sun()
	w._slab("grass", -220, 220, -170, 170, 0.0, "none")
	w._roads()
	w._village()
	w._square()
	w._garage()
	w._lamps()
	w._reflections()
	w.places = Places.new()
	w.add_child(w.places)
	w._mb.commit(w)
	w.streets.finish(w.houses.wall_material())
	w.houses.finish()
	w.weather = Weather.new()
	w.add_child(w.weather)
	w.weather.setup(w)
