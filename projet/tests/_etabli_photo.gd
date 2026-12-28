extends Node3D
## Photos de l'écran de l'établi, dans un studio vide. -- <dossier> <largeur>x<hauteur> étape…
## Étapes : page:Régler  monte:<n> (n pièces montées d'avance)  choisit:<pièce>  pose:<pièce>  serre:<force>  cale  vue:coupe  attend:<secondes>  photo:<nom>
const Stand := preload("res://scripts/motor/motor_stand.gd")
const Yard := preload("res://scripts/motor/motor_yard.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
const Bench := preload("res://scripts/ui/motor_bench.gd")
const Studio := preload("res://tests/_montage_photo.gd")

var bench: Bench
var stand: Stand
var auto: GameCar


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	var wide := args[1].split("x")
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(int(wide[0]), int(wide[1]))
	if int(wide[0]) > 2000:                  # écran de téléphone : l'interface seule compte
		get_viewport().scaling_3d_scale = 0.35
	add_child(Studio.studio())
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(14, 14)
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.20, 0.20, 0.21)
	ink.roughness = 0.75
	plane.material = ink
	ground.mesh = plane
	add_child(ground)
	State.motor = {}
	State.money = 6400
	stand = Stand.new()
	add_child(stand)
	var rig := CameraRig.new()
	add_child(rig)
	var layer := CanvasLayer.new()
	add_child(layer)
	for word: String in args.slice(2):
		var w := word.split(":")
		if w[0] == "moteur":                 # avant d'ouvrir : un moteur complet, tout fait
			var b := Build.fresh(w[1], 0.9)
			for o: String in (w[2].split("+") if w.size() > 2 else PackedStringArray()):
				var kv := o.split("=")
				b["parts"][kv[0]] = Build.new_part(b, kv[0], kv[1])
			Yard.add_engine(b)
			stand.show_engine(b)
			continue
		if w[0] == "voiture":                # une voiture garée hors du cadre, avec ou sans moteur construit : voiture:citadine[:sr20det]
			var car := GameCar.new()
			var look := State.wreck_look(w[1])
			var slots := State.stock_slots(w[1], 0.7)
			if w.size() > 2:
				preload("res://scripts/motor/motor_fit.gd").put_in(slots, look, Build.fresh(w[2], 0.9))
			car.configure(w[1], slots, look)
			car.freeze = true
			car.position = Vector3(0, -50, 0)
			add_child(car)
			auto = car
			continue
		if bench == null:
			bench = Bench.new(stand, rig)
			bench.car = auto
			layer.add_child(bench)
			await _wait(1.2)
		match w[0]:
			"page":
				bench.go(w[1])
			"monte":
				for i in (int(w[1]) if w[1].is_valid_int() else 40):      # un nombre de pièces, ou « jusqu'à pouvoir poser celle-ci »
					if Yard.ready_slots(stand.b).has(w[1]):
						break
					var open_ := Yard.ready_slots(stand.b).filter(func(id: String) -> bool: return not Yard.spares(stand.b, id).is_empty())
					if open_.is_empty():
						break
					var p := Yard.take(Yard.spares(stand.b, open_[0])[0])
					Yard.mount(stand.b, open_[0], p)
				bench.rebuilt()
				bench.page.call("_choose_next")
				bench.refresh()
			"choisit":
				bench.page.call("pick", w[1])
			"pose":
				bench.page.call("_mount_spare", w[1], Yard.spares(stand.b, w[1])[0])
			"serre":
				bench.page.get("_job")["turn"] = float(w[1])
				bench.page.get("_job")["clic"] = float(w[1]) >= 1.0
			"vue":
				bench.look(w[1] if w.size() > 1 else "")
			"appelle":
				bench.page.callv(w[1], Array(w.slice(2)))
			"demarre":
				print("départ : « %s »" % stand.start_engine())
			"avance":                        # fait vivre le moteur sans dessiner : secondes simulées
				stand.set_process(false)
				for i in int(float(w[1]) * 60.0):
					stand._process(1.0 / 60.0)
					bench.page.tick(1.0 / 60.0)
				stand.set_process(true)
			"attend":
				await _wait(float(w[1]))
			"photo":
				await _shot("%s/%s.jpg" % [args[0], w[1]])
	OS.kill(OS.get_process_id())


func _wait(seconds: float) -> void:
	var until := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame


func _shot(path: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(path, 0.92)
	RenderingServer.render_loop_enabled = false
