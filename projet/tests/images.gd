extends Node3D
## Ambiance de l'image : étalonnage, halo, air éclairé, matières mesurées, lots d'arbres. Sans affichage, en quelques secondes.

const CityShowroom := preload("res://scripts/world/city_showroom.gd")
const Mood := preload("res://scripts/world/mood.gd")

var _failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
	print(("ok     " if ok else "ECHEC  ") + what)


func _ready() -> void:
	_grading()
	var world := World.new()
	add_child(world)
	world.build()
	_moods(world)
	_matters(world)
	_batches(world)
	print("--- %d échec(s) ---" % _failed)
	get_tree().quit(1 if _failed else 0)


func _grading() -> void:
	for id: String in Mood.LOOKS:
		var look: Dictionary = Mood.LOOKS[id]
		var black := Mood.grade(Vector3.ZERO, look)
		check(black.length() < 0.03, "%s : le noir reste noir (%.3f)" % [id, black.length()])
		var last := -1.0
		var rising := true
		for i in 33:
			var g := Mood.grade(Vector3.ONE * (i / 32.0), look)
			var l := g.dot(Vector3(0.2126, 0.7152, 0.0722))
			rising = rising and l >= last
			last = l
		check(rising, "%s : du sombre au clair, jamais de retour en arrière" % id)
		check(last > 0.93, "%s : le blanc reste blanc (%.2f)" % [id, last])
	for night in [0.0, 0.4, 1.0]:
		for dusk in [0.0, 0.7, 1.0]:
			for fog in [0.0004, 0.005, 0.012]:
				var sum := 0.0
				var low := 1.0
				for part: float in Mood.shares(night, dusk, 0.5, fog).values():
					sum += part
					low = minf(low, part)
				if absf(sum - 1.0) > 0.001 or low < 0.0:
					check(false, "parts d'ambiance fausses : nuit %.1f soir %.1f brume %.4f" % [night, dusk, fog])
	check(true, "les parts d'ambiance font toujours un tout")


func _moods(world: World) -> void:
	var env := world.environment
	var w := world.weather
	w.running = false
	check(env.adjustment_enabled and env.adjustment_color_correction is ImageTexture3D, "l'étalonnage est branché")
	var seen := {}
	for q: Array in [["clair", 14.0], ["clair", 23.0], ["brouillard", 7.0], ["pluie", 23.0]]:
		w.choose(q[0], true)
		w.set_hour(q[1])
		for i in 20:
			w._mood.step()
		seen[q] = [Graphics.halo, env.volumetric_fog_density, w._mood.beams.visible, w._mood.beams.amount]
	var day: Array = seen[["clair", 14.0]]
	var night: Array = seen[["clair", 23.0]]
	var fog: Array = seen[["brouillard", 7.0]]
	var rain: Array = seen[["pluie", 23.0]]
	check(night[0] > day[0], "le halo des lumières est plus fort la nuit")
	check(fog[1] > day[1] * 5.0, "le brouillard porte bien plus la lumière que l'air clair")
	check(not day[2] and night[2], "les cônes des lampadaires ne se dessinent qu'allumés")
	check(rain[3] > night[3], "les faisceaux se voient mieux sous la pluie")
	for level in 5:
		Graphics.set_screen_effects(env, level)
		check(env.volumetric_fog_enabled == (level <= Graphics.HIGH), "brume éclairée au niveau %d : %s" % [level, env.volumetric_fog_enabled])


func _matters(world: World) -> void:
	for id in ["sidewalk", "cobble", "concrete", "metal", "shoulder"]:
		var m := world._mats[id] as ShaderMaterial
		check(m != null and m.get_shader_parameter("pbr") is Texture2D, "« %s » a sa carte de relief et de brillance" % id)
	for id in ["plaster_cream", "stone", "roof"]:
		var m := world._mats[id] as ShaderMaterial
		check(m != null and m.get_shader_parameter("pbr") is Texture2D, "« %s » aussi" % id)


func _batches(world: World) -> void:
	var trees := 0
	var lots := 0
	for node: MultiMeshInstance3D in world.region.find_children("*", "MultiMeshInstance3D", true, false):
		if node.layers == 2 and node.multimesh.mesh.get_surface_count() == 1 and node.multimesh.use_custom_data:
			lots += 1
			trees += node.multimesh.instance_count
	check(trees > 30000 and lots <= 64, "%d arbres lointains en %d lots" % [trees, lots])
	check(get_tree().get_nodes_in_group("qualite").size() > 0, "les réglages de qualité sont suivis")
	# les reflets de pluie s'arrêtent aux murs de la concession : la même zone est écrite dans le code et dans la matière
	var room := CityShowroom.ROOM
	var dry := "vec4(%.1f, %.1f, %.1f, %.1f)" % [room.position.x, room.position.y, room.end.x, room.end.y]
	check(FileAccess.get_file_as_string("res://scripts/world/shelter.gdshaderinc").contains(dry), "la concession reste au sec : %s" % dry)
