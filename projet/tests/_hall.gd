extends Node3D
## Photos rapides du hall de la concession, sans le reste du monde. Arguments : dossier, puis dehors, entree, accueil, salon, podium, podium2, nuit.
## REFLETS : effets d'écran d'un niveau de qualité (0 Ultra, 1 Élevée).
## SEUIL : simplification des modèles, en points d'image (1 en « Équilibrée » sur 1280 de large).

const Showroom := preload("res://scripts/world/city_showroom.gd")
const VIEWS := {"dehors": [Vector3(640, 6.0, 276), Vector3(648, 6.4, 300), 62.0], "entree": [Vector3(647, 5.8, 299.0), Vector3(647, 5.2, 315), 72.0],
	"accueil": [Vector3(650.5, 5.8, 307.0), Vector3(662, 5.8, 303.4), 62.0], "salon": [Vector3(651.5, 5.8, 311.5), Vector3(661, 5.2, 318.5), 62.0],
	"podium": [Vector3(645.4, 5.15, 301.8), Vector3(640.3, 4.75, 304.4), 52.0], "podium2": [Vector3(648.6, 5.5, 299.8), Vector3(640.3, 4.75, 304.4), 52.0],
	"rue": [Vector3(612, 6.0, 330), Vector3(645, 7.0, 310), 60.0], "nuit": [Vector3(638, 6.0, 274), Vector3(650, 6.4, 300), 62.0]}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if OS.get_environment("SEUIL") != "":
		get_viewport().mesh_lod_threshold = float(OS.get_environment("SEUIL"))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = Sky.new()
	env.environment.sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.environment.ssao_enabled = true
	if OS.get_environment("REFLETS") != "":
		Graphics.set_screen_effects(env.environment, int(OS.get_environment("REFLETS")))
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 2.4, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.4
	add_child(sun)
	var ground := MeshBuilder.new()
	ground.box(JobProps.paint(Color(0.16, 0.16, 0.16), 0.9), Vector3(650, Showroom.FLOOR - 0.53, 300), Vector3(200, 1.0, 200))
	ground.commit(self)
	var hall := Showroom.new()
	add_child(hall)
	var spots := [["raiju", Showroom.STAGE, 2.5], ["pivert", Vector3(639.0, Showroom.FLOOR, 314.5), 2.2], ["levant2", Vector3(649.5, Showroom.FLOOR, 315.5), -2.5]]
	for spot: Array in spots:
		var c := ParkedCar.new()
		add_child(c)
		var e: Dictionary = State.used_car(spot[0], 1.0)
		e.merge({"rust": 0.0, "dirt": 0.0, "age": 0.0, "stickers": [], "paint": (Data.CARS[spot[0]]["paint"] as Color).to_html()}, true)
		c.setup(spot[0], e["slots"], State.entry_look(e))
		c.position = spot[1]
		c.rotation.y = spot[2]
	var eye := Camera3D.new()
	add_child(eye)
	for what in args.slice(1):
		var v: Array = VIEWS[what]
		if what == "nuit":
			sun.visible = false
			env.environment.background_energy_multiplier = 0.02
		eye.fov = v[2]
		eye.look_at_from_position(v[0], v[1])
		for i in 8:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args[0], what])
		print("VUE ", what)
	OS.kill(OS.get_process_id())
