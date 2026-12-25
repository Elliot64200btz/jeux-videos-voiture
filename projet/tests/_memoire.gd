extends Node
## Mémoire occupée par le jeu, une partie en cours.
func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://memoire.json"
	DirAccess.remove_absolute(State.save_path)
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 4:
		await get_tree().process_frame
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	main._on_new_game("citadine", Humanoid.random_look())
	for i in 400:
		await get_tree().physics_frame
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await RenderingServer.frame_post_draw
	var mo := 1048576.0
	print("VIDEO %.0f Mo  textures %.0f Mo  tampons %.0f Mo  programme %.0f Mo (pointe %.0f Mo)" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / mo,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / mo,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / mo,
		OS.get_static_memory_usage() / mo, OS.get_static_memory_peak_usage() / mo])
	OS.kill(OS.get_process_id())
