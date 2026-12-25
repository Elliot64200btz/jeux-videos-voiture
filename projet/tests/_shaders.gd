extends Node3D
## Compile tous les shaders du jeu (avec affichage), où qu'ils soient rangés : les erreurs sortent dans la console.

func _ready() -> void:
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 5)
	add_child(cam)
	var n := 0
	var todo := ["res://shaders", "res://scripts"]
	while not todo.is_empty():
		var d: String = todo.pop_back()
		for sub in DirAccess.get_directories_at(d):
			todo.append(d + "/" + sub)
		for f in DirAccess.get_files_at(d):
			if not f.ends_with(".gdshader"):
				continue
			var m := ShaderMaterial.new()
			m.shader = load(d + "/" + f)
			n += 1
			match m.shader.get_mode():
				Shader.MODE_SPATIAL:
					var mi := MeshInstance3D.new()
					mi.mesh = QuadMesh.new()
					mi.material_override = m
					mi.position = Vector3(n % 9 - 4.0, n / 9 - 3.0, 0) * 0.5
					add_child(mi)
				Shader.MODE_CANVAS_ITEM:
					var r := ColorRect.new()
					r.material = m
					r.size = Vector2(8, 8)
					add_child(r)
				Shader.MODE_SKY:
					var sky := Sky.new()
					sky.sky_material = m
					var e := WorldEnvironment.new()
					e.environment = Environment.new()
					e.environment.background_mode = Environment.BG_SKY
					e.environment.sky = sky
					add_child(e)
	for i in 4:
		await RenderingServer.frame_post_draw
	print("shaders : ", n)
	OS.kill(OS.get_process_id())
