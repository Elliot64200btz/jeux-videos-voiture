extends Node
## De vrais accidents, photographiés. Arguments : <dossier> <voiture> <scène:km/h[:vue,vue]> … [epave]
## Scènes : mur, coin (mur touché d'un tiers), poteau, flanc (poteau sur le côté), arriere, toit, trottoir
var main: Node
var cam: Camera3D
var lost: Array = []
const HOME := Vector3(-75, 0.1, 58)


func _wait(s: float) -> void:
	for i in int(s * 120.0):
		await get_tree().physics_frame


func _shot(path: String) -> void:
	await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	RenderingServer.render_loop_enabled = false


func _block(size: Vector3, at: Vector3, round_ := false) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var mi := MeshInstance3D.new()
	if round_:
		var c := CylinderShape3D.new()
		c.radius = size.x * 0.5
		c.height = size.y
		cs.shape = c
		var m := CylinderMesh.new()
		m.top_radius = size.x * 0.5
		m.bottom_radius = size.x * 0.5
		m.height = size.y
		mi.mesh = m
	else:
		var b := BoxShape3D.new()
		b.size = size
		cs.shape = b
		var m := BoxMesh.new()
		m.size = size
		mi.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.44, 0.42)
	mat.roughness = 0.9
	mi.material_override = mat
	body.add_child(cs)
	body.add_child(mi)
	add_child(body)
	body.global_position = at
	return body


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var id: String = args[1]
	State.save_path = "user://test_accident_%s.json" % id
	DirAccess.remove_absolute(State.save_path)
	cam = Camera3D.new()
	cam.fov = 42.0
	add_child(cam)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait(0.4)
	main._on_new_game(id, {"gender": 0, "skin": 1, "hair": 1, "hair_style": 0, "outfit": 0, "top": 0, "bottom": 0})
	await _wait(0.5)
	main.view.sub.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	main.view.sub.scaling_3d_scale = 1.0
	main.view.sub.msaa_3d = Viewport.MSAA_4X
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	var car: GameCar = main.car
	main.avatar.visible = false
	main.avatar.global_position = Vector3(-60, 0.2, 40)
	main.hud.visible = false
	car.part_lost.connect(func(slot: String, _p: Dictionary, _b: Node) -> void: lost.append(slot))
	car.impact.connect(func(kind: String, s: float) -> void: print("  choc %s %.1f m/s" % [kind, s]))
	for scene in args.slice(2):
		if scene == "epave":
			continue
		var q: PackedStringArray = scene.split(":")
		if not args.has("epave"):
			for slot in car.slots:
				if car.slots[slot] != null or not (slot in ["turbo", "spoiler"]):
					car.slots[slot] = State.make_part(slot, "std", 1.0)
			for key in {"rust": 0.0, "dirt": 0.1, "age": 0.05, "growth": 0.0, "torn": 0.0, "alignment": 0.0}:
				car.look[key] = {"rust": 0.0, "dirt": 0.1, "age": 0.05, "growth": 0.0, "torn": 0.0, "alignment": 0.0}[key]
			for key in ["windows", "stars", "lost_caps", "bent"]:
				car.look[key] = []
		car.clear_impacts()
		car.refresh_look()
		car.refresh_parts()
		car.retune()
		lost.clear()
		var speed := float(q[1]) / 3.6
		var h: float = car.info["half_length"]
		var w: float = float(car.info["width"]) * 0.5
		var turn := Basis(Vector3.UP, -PI * 0.78)
		var home := Transform3D(turn, HOME)
		var way := Vector3.FORWARD
		var wall: StaticBody3D = null
		match q[0]:
			"mur": wall = _block(Vector3(6, 1.2, 0.8), home * Vector3(0, 0.5, -h - 3.4))
			"coin": wall = _block(Vector3(3, 1.2, 0.8), home * Vector3(1.5 + w * 0.35, 0.5, -h - 3.4))
			"poteau": wall = _block(Vector3(0.28, 3.0, 0.28), home * Vector3(0.18, 1.4, -h - 3.1), true)
			"flanc":
				wall = _block(Vector3(0.28, 3.0, 0.28), home * Vector3(-w - 2.0, 1.4, -0.1), true)
				way = Vector3.LEFT
			"arriere":
				wall = _block(Vector3(6, 1.2, 0.8), home * Vector3(0, 0.5, h + 3.4))
				way = Vector3.BACK
		if wall != null:
			wall.global_basis = turn
		if q[0] == "toit":
			car.teleport(Transform3D(turn * Basis(Vector3.BACK, PI * 0.93), HOME + Vector3(0, 2.6, 0)))
			await _wait(0.05)
			car._damage_cooldown = 0.0
			car.linear_velocity = turn * Vector3(0, -speed * 0.4, -speed)
		else:
			car.teleport(Transform3D(turn, HOME))
			await _wait(0.7)
			car.linear_velocity = turn * way * speed
		var count: int = car.impacts.size()
		for i in 240:
			await get_tree().physics_frame
			if car.impacts.size() > count:
				break
		await _wait(0.10)
		cam.current = true
		var base := car.global_transform
		var side := 1.0 if q[0] != "flanc" else -1.0
		var back := q[0] == "arriere"
		cam.global_position = base * Vector3(3.6 * side, 1.45, (h - 1.6) if back else (-h + 1.9))
		cam.look_at(base * Vector3(0.3 * side, 0.55, (h * 0.95) if back else (-h * 0.95)))
		if q.size() > 2 and "vol" in q[2]:
			await _shot("%s/%s_%s_0.png" % [out, id, q[0]])
		await _wait(2.4)
		base = Transform3D(Basis(Vector3.UP, car.global_rotation.y), car.global_position) if q[0] != "toit" else car.global_transform
		print("%s %s : perdues %s ; vitres %s ; roues %s ; plis %s ; pneu %s ; état %s" % [q[0], q[1], lost, car.look.get("windows", []), car.look.get("bent", []),
			[car.slots["hood"].get("fold", 0.0) if car.slots["hood"] != null else "-", car.slots["trunk"].get("fold", 0.0) if car.slots["trunk"] != null else "-"], car.flat,
			["hood", "bumper_f", "headlight_l", "headlight_r", "radiator", "fender_l", "fender_r", "door_l", "door_r", "trunk", "bumper_r"].map(func(s: String) -> String: return "%s %.2f" % [s, car.cond(s)])])
		if q[0] == "toit":
			car.teleport(Transform3D(turn, HOME))
			await _wait(1.0)
			base = car.global_transform
		if wall != null:
			wall.visible = false
		var views := {"av": [Vector3(2.6, 1.5, -h - 2.0), Vector3(0.1, 0.55, -h * 0.55)], "avg": [Vector3(-2.6, 1.5, -h - 2.0), Vector3(-0.1, 0.55, -h * 0.55)],
			"ar": [Vector3(-2.6, 1.6, h + 2.0), Vector3(0, 0.6, h * 0.5)], "fl": [Vector3(-3.6, 1.35, -0.4), Vector3(0, 0.6, 0)], "haut": [Vector3(-1.8, 3.2, -h - 0.6), Vector3(0, 0.7, -0.5)],
			"pres": [Vector3(0.9, 1.35, -h - 1.0), Vector3(0.1, 0.62, -h + 0.35)], "sol": [Vector3(1.6, 1.2, -h - 1.8), Vector3(0.6, 0.0, -h - 0.4)]}
		for v in (q[2].split(",") if q.size() > 2 else PackedStringArray(["av"])):
			if v == "vol":
				continue
			cam.global_position = base * views[v][0]
			cam.look_at(base * views[v][1])
			await _shot("%s/%s_%s_%s.png" % [out, id, q[0], v])
		if wall != null:
			wall.queue_free()
	print("photos ", id)
	OS.kill(OS.get_process_id())
