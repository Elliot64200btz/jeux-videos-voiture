extends Node
## Vues du monde seul : -- <dossier> vue vue... ; vue = route:mètres[:hauteur[:cap]] ou x,y,z,x,y,z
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
	for k in range(1, args.size()):
		var v := args[k]
		if "," in v:
			var f := v.split_floats(",")
			cam.global_position = Vector3(f[0], f[1], f[2])
			cam.look_at(Vector3(f[3], f[4], f[5]))
		else:
			var q := v.split(":")
			var road: Dictionary = world.region.roads[q[0]]
			var i := clampi(int(float(q[1]) / 4.0), 0, road.points.size() - 6)
			var up := float(q[2]) if q.size() > 2 else 1.35
			var turn := float(q[3]) if q.size() > 3 else 0.0
			var a: Vector3 = road.points[i]
			var b: Vector3 = road.points[i + 5]
			var d := (b - a).normalized().rotated(Vector3.UP, deg_to_rad(turn))
			cam.global_position = a + Vector3(0, up, 0) + d.cross(Vector3.UP) * road.width * 0.24
			cam.look_at(cam.global_position + d * 20.0 + Vector3(0, -up * 0.25 if up > 5.0 else 0.0, 0))
			print("SOL %s physique %.3f calcul %.3f" % [v, world.ground_at(a.x, a.z), a.y])
		await get_tree().process_frame
		await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		var t1 := Time.get_ticks_msec()
		for i in 3:
			await RenderingServer.frame_post_draw
		print("VUE %s : objets %d, appels %d, triangles %d, vidéo %.0f Mo, %d ms" % [v,
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Time.get_ticks_msec() - t1])
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args[0], ("v" + v).replace(":", "_").replace(",", "_").replace("-", "m")])
		RenderingServer.render_loop_enabled = false
	get_tree().quit()
