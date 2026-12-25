extends Node3D
## Planches de mouvements, sans le monde : -- <dossier> <mode> [arguments]
##   volant <voiture> <gabarit> <vues> [état]   gabarits : grand, moyen, petit, grande, moyenne, petite

const BODIES := {
	"grand": {"gender": 0, "outfit": 0, "shapes": {"taille": 1.0, "corpulence": 1.0, "ventre": 0.8, "muscles": 0.8, "epaules": 0.8}},
	"moyen": {"gender": 0, "outfit": 1, "top": 3, "shapes": {}},
	"petit": {"gender": 0, "outfit": 3, "shapes": {"taille": -1.0, "corpulence": -0.8}},
	"grande": {"gender": 1, "outfit": 2, "top": 1, "hair_style": 3, "shapes": {"taille": 1.0, "corpulence": 0.9}},
	"moyenne": {"gender": 1, "outfit": 0, "top": 1, "hair_style": 1, "shapes": {}},
	"petite": {"gender": 1, "outfit": 4, "shapes": {"taille": -1.0, "corpulence": -0.8}},
}

var cam: Camera3D
var args: PackedStringArray


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_4X
	args = OS.get_cmdline_user_args()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = load("res://assets/sky/sky.hdr")
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_energy = 1.4
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(-60), 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	add_child(sun)
	cam = Camera3D.new()
	cam.near = 0.03
	add_child(cam)
	await call("_do_" + args[1])
	get_tree().quit()


func ground() -> void:
	var plate := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	plate.mesh = plane
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.30, 0.30, 0.305)
	m.roughness = 0.9
	plate.material_override = m
	add_child(plate)


func new_model(id: String) -> CarModel:
	var model := CarModel.new()
	add_child(model)
	var slots := {}
	for slot in State.wreck_slots(id):
		slots[slot] = State.make_part(slot, "std", 1.0) if not slot in ["turbo", "spoiler"] else null
	var look := State.wreck_look(id)
	look.merge({"rust": 0.0, "dirt": 0.0, "age": 0.0, "moss": 0.0, "leaves": 0.0, "growth": 0.0}, true)
	model.setup(id, slots, look, [])
	model.add_static_wheels()
	return model


func shot(n: String) -> void:
	await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 2:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args[0] + "/" + n + ".png")
	RenderingServer.render_loop_enabled = false


func look(from: Vector3, to: Vector3, fov := 40.0) -> void:
	cam.fov = fov
	cam.look_at_from_position(from, to)


func _do_volant() -> void:
	ground()
	var id := args[2]
	var model := new_model(id)
	var state := args[5] if args.size() > 5 else ""
	for kind: String in args[3].split(","):
		var h := Humanoid.new()
		model.add_child(h)
		h.build(BODIES[kind])
		h.drive(model)
		match state:
			"frein":
				h.driving._right = 1.0
				h.driving.stop = 1.0
			"vitesse":
				h.driving.shift = 1.0
				h.driving.clutch = 1.0
			"gauche":
				h.driving.steer = 2.0
				h.driving.gas = 0.6
			"droite":
				h.driving.steer = -2.5
				h.driving.gas = 1.0
		if state != "":
			h.driving.pose()
			h.posture().apply()
		print(id, " ", kind, " ", h.driving.fit, " écart des mains ", snappedf(h.posture().gap, 0.001))
		var s: Vector3 = Vector3(h.driving.cockpit.x, 0.6, h.driving.cockpit.seat_z)
		for v in args[4].split(","):
			for n in model.nodes:
				if n in ["door_l", "body", "interior", "floor", "fender_l"]:
					model.nodes[n].visible = true
			match v:
				"cote":
					model.nodes["door_l"].visible = false
					look(s + Vector3(-2.3, 0.35, -0.25), s + Vector3(0, 0.12, -0.25))
				"biais":
					model.nodes["door_l"].visible = false
					look(s + Vector3(-1.7, 0.75, -1.3), s + Vector3(0, 0.08, -0.2))
				"pieds":
					model.nodes["door_l"].visible = false
					model.nodes["body"].visible = false
					model.nodes["fender_l"].visible = false
					look(s + Vector3(-0.95, 0.12, -0.35), s + Vector3(0.05, -0.17, -0.65), 48.0)
				"dessous":
					look(s + Vector3(-1.0, -0.52, -1.3), s + Vector3(0, -0.36, -0.55), 60.0)
				"interieur":
					look(model.info["eye"] + Vector3(0.28, 0.02, 0.18), s + Vector3(-0.02, -0.02, -0.62), 75.0)
				"face":
					model.nodes["body"].visible = false
					look(s + Vector3(0.0, 0.5, -2.6), s + Vector3(0, 0.12, 0), 34.0)
			await shot("%s_%s_%s%s" % [id, kind, v, "_" + state if state != "" else ""])
		h.free()
