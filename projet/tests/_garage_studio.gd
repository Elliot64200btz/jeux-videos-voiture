extends Node
## Le garage de Marcel sans le reste du monde : photos et coût exact. -- <dossier> [heures…]
## Vues : nom, œil, point regardé, ouverture.
const VIEWS := [["banc", Vector3(-74.2, 1.75, 35.4), Vector3(-78.6, 0.95, 31.0), 65.0], ["banc_dos", Vector3(-81.4, 1.75, 28.0), Vector3(-78.0, 0.9, 32.0), 75.0], ["entree", Vector3(-80, 1.7, 45.5), Vector3(-80, 1.5, 26), 75.0], ["etabli", Vector3(-73.5, 1.7, 33.5), Vector3(-69.5, 1.3, 26), 65.0],
	["est", Vector3(-73, 1.7, 38), Vector3(-64, 1.2, 37), 75.0], ["fond", Vector3(-80.5, 1.7, 31.5), Vector3(-81, 1.6, 26), 75.0],
	["ouest", Vector3(-85, 1.7, 44), Vector3(-96, 1.4, 33), 70.0], ["devant", Vector3(-80, 2.0, 62), Vector3(-80, 2.0, 36), 65.0],
	["rue", Vector3(-80, 2.2, 88), Vector3(-80, 2.0, 36), 65.0], ["biais", Vector3(-60, 2.0, 74), Vector3(-80, 2.0, 36), 55.0],
	["sol", Vector3(-77.5, 1.7, 45), Vector3(-79, 0, 39), 65.0]]


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	var world := World.new()
	add_child(world)
	world._solid = StaticBody3D.new()
	world.add_child(world._solid)
	world.scenery = Scenery.new()
	world.add_child(world.scenery)
	world.scenery.setup(world)
	world.scenery.set_process(false)
	world.region = Region.new()
	world.region.world = world
	world.region.set_process(false)
	world._make_materials()
	world._sky_and_sun()
	if "ground" in world._mb:
		world._mb.set("ground", 0.02)
	world._garage()
	world._mb.commit(world)
	State.motor = {}                         # le banc moteur, tel que main.gd le pose (BancMoteur)
	var Stand := load("res://scripts/motor/motor_stand.gd")
	var stand: Node3D = Stand.new()
	stand.position = Stand.PLACE
	add_child(stand)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	for hour: String in args.slice(1):
		var dark := hour == "nuit"
		world.sun.visible = not dark
		world.environment.background_energy_multiplier = 0.03 if dark else 1.0
		world.environment.ambient_light_energy = 0.1 if dark else 1.0
		for v: Array in VIEWS:
			cam.fov = v[3]
			cam.look_at_from_position(v[1], v[2])
			RenderingServer.render_loop_enabled = true
			for i in 4:
				await RenderingServer.frame_post_draw
			print("VUE %s %s : %d appels, %d triangles" % [hour, v[0], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
			get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [args[0], hour, v[0]])
			RenderingServer.render_loop_enabled = false
	OS.kill(OS.get_process_id())
