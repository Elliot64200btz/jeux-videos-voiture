extends Node
## Vue de dessus : args "x,z,taille"
func _ready() -> void:
	var world := World.new()
	add_child(world)
	world.build()
	var view := View3D.new()
	add_child(view)
	Graphics.apply(Graphics.HIGH, view, world.environment, world.sun)
	world.scenery.set_quality(Graphics.HIGH)
	world.environment.fog_enabled = false
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.far = 400.0
	add_child(cam)
	cam.make_current()
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	for probe in world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	for n in range(1, args.size()):
		var a := args[n]
		var v := a.split(",")
		var x := float(v[0])
		var z := float(v[1])
		cam.size = float(v[2])
		cam.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(x, world.region.height(x, z) + 120.0, z))
		world.region.track(Vector3(x, 0, z))
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out + "/haut_%s.png" % a.replace(",", "_"))
		print("VUE ", a)
	OS.kill(OS.get_process_id())
