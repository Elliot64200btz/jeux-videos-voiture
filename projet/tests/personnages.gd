extends Node3D
## Essai des personnages : chaque tenue et chaque coiffure des deux sexes se construit, la coque légère remplace les mèches au
## loin, une expression passe puis s'efface, et le poids reste dans les bornes. Finit par « --- N échec(s) --- ».

var failed := 0
var camera: Camera3D


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
		print("ECHEC ", what)


## Triangles et appels d'affichage d'un personnage vu à « far » mètres (sans les ombres).
func weight(body: Humanoid, far: float) -> Vector2i:
	var sum := Vector2i.ZERO
	for child in body.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = child
		var hidden := far < part.visibility_range_begin or (part.visibility_range_end > 0.0 and far > part.visibility_range_end)
		if hidden or not part.visible or part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var mesh: ArrayMesh = part.mesh
		for s in mesh.get_surface_count():
			sum += Vector2i(int(mesh.surface_get_array_index_len(s) / 3.0), 1)
	return sum


func person(look: Dictionary) -> Humanoid:
	var body := Humanoid.new()
	add_child(body)
	body.build(look)
	return body


func _ready() -> void:
	camera = Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0, 1.6, -1.2)
	camera.rotation.y = PI
	Graphics.level = Graphics.BALANCED
	var worst := 0.0
	for g in 2:
		var gender: String = Humanoid.GENDERS[g]
		for i in Humanoid.OUTFITS[gender].size():
			var outfit: String = Humanoid.OUTFITS[gender][i]
			var body := person({"gender": g, "outfit": i, "hair_style": 0, "top": i % 6, "bottom": i % 4})
			check(body._skeleton.has_node("outfit_" + ("pilote" if outfit == "pilote" else str(Humanoid.CUT.get(outfit, outfit)))), "tenue absente : %s %s" % [gender, outfit])
			body.free()
		for i in Humanoid.HAIR_STYLES[gender].size():
			var body := person({"gender": g, "outfit": 0, "hair_style": i, "beard": 4 if g == 0 else 0})
			var bones: Skeleton3D = body._skeleton
			var title := "%s %s" % [gender, Humanoid.HAIR_STYLES[gender][i]]
			check(bones.has_node("poils_sourcils"), "sourcils absents : " + title)
			if i == Humanoid.HELMET:
				check(bones.has_node("casque") and bones.has_node("casque_visiere"), "casque absent : " + title)
			elif i != Humanoid.SHAVED:
				check(bones.has_node("meches_pres") and bones.has_node("meches_moyen"), "mèches absentes : " + title)
			var near := weight(body, 1.5)
			var far := weight(body, 12.0)
			var before := far.x + 368          # l'ancien personnage : ce qu'on voit encore au loin, plus ses cils
			worst = maxf(worst, float(near.x) / before)
			print("%-28s de près %d triangles, %d appels ; à 12 m %d, %d" % [title, near.x, near.y, far.x, far.y])
			check(near.x <= before * 1.32, "trop lourd de près : %s (%.2f)" % [title, float(near.x) / before])
			check(far.y <= 9, "trop d'appels au loin : " + title)
			body.free()
	print("poids de près : au plus %.2f fois l'ancien" % worst)
	var pilot := person(Humanoid.racer({"gender": 1, "outfit": 1, "hair_style": 2, "top": 3}, 1, true))
	check(pilot._skeleton.has_node("casque_visiere_haute") and pilot._skeleton.has_node("outfit_pilote"), "pilote mal habillé")
	pilot.free()
	var clean := NetTidy.person({"gender": 0, "outfit": 7, "hair_style": 9, "visor": 1, "top": 99})
	check(int(clean["outfit"]) == 7 and int(clean["hair_style"]) == 9 and int(clean["visor"]) == 1 and int(clean["top"]) <= 5, "le réseau refuse la tenue de pilote")
	# expressions : le curseur monte, puis revient où il était
	var body := person({"gender": 0, "shapes": {"sourcils": 0.2}})
	body.expression("etonne", 0.8)
	var skin: MeshInstance3D = body._skeleton.get_node("body")
	var slot := skin.find_blend_shape_by_name("sourcils")
	await get_tree().create_timer(0.6).timeout
	check(skin.get_blend_shape_value(slot) > 0.9, "l'étonnement ne se voit pas (%.2f)" % skin.get_blend_shape_value(slot))
	await get_tree().create_timer(1.2).timeout
	check(absf(skin.get_blend_shape_value(slot) - 0.2) < 0.02, "le visage ne revient pas au repos (%.2f)" % skin.get_blend_shape_value(slot))
	for nom: String in FaceLife.FEELINGS:
		for shape: String in FaceLife.FEELINGS[nom]:
			check(skin.find_blend_shape_by_name(shape) >= 0, "curseur manquant : " + shape)
	print("--- %d échec(s) ---" % failed)
	get_tree().quit(mini(failed, 1))
