extends "res://scripts/jobs/hold_job.gd"
## Entretien du village : arroser les jardinières, coller les affiches de la fête, ramasser les déchets, laver les vitrines.

const Village := preload("res://scripts/jobs/village.gd")
const JobYard := preload("res://scripts/jobs/job_yard.gd")
const TRASH := ["gobelet", "papier_gras", "bouteille", "canette"]
## Coins du village où le vent pousse les papiers.
const CORNERS := [[-1.0, 21.5], [4.5, 27.0], [9.5, 25.5], [19.0, 26.5], [29.5, 22.0], [32.0, 30.0], [31.0, 38.0], [24.5, 43.0], [16.0, 38.5], [6.5, 43.5],
	[-1.0, 36.5], [10.0, 21.0], [27.0, 33.5], [2.5, 33.0], [13.0, 45.0], [-15.0, 20.5], [-15.2, 31.5], [-14.8, 44.0], [-12.9, 28.0], [-12.9, 38.0],
	[-3.0, 24.0], [-3.0, 40.0], [20.0, 17.0], [34.0, 17.0], [-22.0, 17.0], [36.0, 36.5]]
const PANES := [22.0, 27.9, 36.0, 41.9]    # le long des deux commerces (z), une grande vitre de chaque côté de la porte

var _spray: CPUParticles3D


static func lesson(id: String) -> Array:
	var hold_text := "Mets-toi devant et maintiens %s jusqu'au bout." % Controls.label("interact")
	match id:
		"flowers":
			return ["Solange : « Trois semaines sans pluie, et le jury des villages fleuris passe samedi ! »",
				"Les jardinières sèches sont sur la petite carte. " + hold_text, "L'arrosoir suffit pour trois jardinières. Ensuite, remplis-le à la fontaine."]
		"posters":
			return ["Solange : « La fête mécanique, c'est dimanche, et personne n'est au courant ! »",
				"Une affiche par maison marquée sur la petite carte. " + hold_text, "Une fois collée, l'affiche balance : relâche quand elle est bien droite, au milieu de la jauge."]
		"litter":
			return ["Solange : « Après le marché, on dirait qu'il a neigé des gobelets. »",
				"Les papiers sont sur la petite carte. " + hold_text, "Le sac est plein au bout de six : vide-le dans les bacs verts devant la mairie."]
	return ["Lucien : « On ne voit plus mes gâteaux, tellement la vitre est sale. »", hold_text,
		"La raclette se salit : trempe-la dans le seau toutes les deux vitres."]


static func hurdle(j: Jobs) -> String:
	return "Il pleut : ça ne servirait à rien aujourd'hui." if j.game.world.weather.wet > 0.35 and not j.game.world.weather.kind in ["clair", "nuages"] else ""


func begin() -> void:
	center = Vector3(5, 0, 32)
	reach = 95.0
	boss_at = JobYard.POSTS[boss][0]
	match id:
		"flowers": _flowers()
		"posters": _posters()
		"litter": _litter()
		"windows": _windows()


func _hold_tool(what: String, weight: float) -> void:
	carry(what, weight)


# --- Fleurs --------------------------------------------------------------------------------------------------

func _flowers() -> void:
	verb = "Arroser"
	work = "arroser"
	hold = 1.8
	uses = 3
	left = 3
	pay = 6.0
	limit = 210.0
	refill_at = JobYard.FOUNTAIN
	refill_reach = 4.6                      # le bassin fait trois mètres de rayon
	near = 1.7
	refill = "Remplir l'arrosoir à la fontaine"
	empty = "L'arrosoir est vide : va à la fontaine"
	for i in JobYard.FLOWERS.size():
		var at: Vector3 = JobYard.FLOWERS[i][0]
		add_spot(at, at)
		jobs.yard.water(i, false)
	said = "Commence par la jardinière la plus proche."
	_hold_tool("arrosoir", 0.25)
	_spray = _drops()


func _drops() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = 40
	p.lifetime = 0.45
	p.local_coords = false
	p.direction = Vector3(0, -0.35, -1)
	p.spread = 9.0
	p.initial_velocity_min = 1.4
	p.initial_velocity_max = 2.0
	var drop := BoxMesh.new()
	drop.size = Vector3(0.006, 0.035, 0.006)
	p.mesh = drop
	p.material_override = JobProps.paint(Color(0.75, 0.86, 0.95), 0.05)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.avatar.body.add_child(p)
	p.position = Vector3(0, 1.10, -0.75)
	return p


# --- Affiches ------------------------------------------------------------------------------------------------

func _posters() -> void:
	verb = "Coller une affiche"
	work = "frotter"
	hold = 1.4
	aim = true
	pay = 6.0
	limit = 260.0
	var doors: Array = Village.doors(game.world).filter(func(d: Dictionary) -> bool: return d["at"].distance_to(center) < 78.0)
	var chosen := draw(doors, 7)
	chosen.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"].x + a["at"].z * 2.0 < b["at"].x + b["at"].z * 2.0)
	for d: Dictionary in chosen:
		var face := Basis(Vector3.UP, d["yaw"])
		add_spot(d["at"] + face * Vector3(1.28, 0, -0.1), d["sill"] + face * Vector3(1.28, 1.2, 0), {"yaw": d["yaw"], "wall": d["sill"] + face * Vector3(1.28, 0.95, 0.03)})
	said = "Première affiche : suis la petite carte."
	_hold_tool("rouleau_affiches", 0.1)


# --- Déchets -------------------------------------------------------------------------------------------------

func _litter() -> void:
	verb = "Ramasser"
	work = "ramasser"
	hold = 0.75
	near = 1.35
	uses = 6
	left = 6
	pay = 2.6
	limit = 230.0
	refill_at = JobYard.BINS
	refill = "Vider le sac dans le bac"
	empty = "Le sac est plein : vide-le devant la mairie"
	for c: Array in draw(CORNERS, 18):
		var at := ground(c[0], c[1])
		add_spot(at, at, {"node": JobProps.put(self, pick(TRASH), at + Vector3(0, 0.01, 0), dice.randf() * TAU, 60.0)})
	said = "Dix-huit cochonneries, un sac. Bon courage !"
	_hold_tool("sac_poubelle", 0.12)


# --- Vitrines ------------------------------------------------------------------------------------------------

func _windows() -> void:
	verb = "Nettoyer la vitre"
	hold = 2.4
	uses = 2
	left = 2
	pay = 8.0
	limit = 130.0
	near = 1.3
	var bucket := Vector3(-18.0, 0.08, 32.0)
	refill_at = bucket
	refill = "Rincer la raclette dans le seau"
	empty = "La raclette est sale : rince-la dans le seau"
	JobProps.put(self, "seau_mousse", bucket)
	for z: float in PANES:
		var mud := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(2.7, 1.75)
		mud.mesh = quad
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = _smears()
		m.albedo_color = Color(0.62, 0.58, 0.50, 0.92)
		m.roughness = 0.95
		mud.material_override = m
		mud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mud.layers = 2
		add_child(mud)
		mud.position = Vector3(-19.86, 1.32, z)
		mud.rotation.y = PI / 2
		for side: float in [-0.68, 0.68]:
			add_spot(Vector3(-19.0, 0.08, z + side), Vector3(-20.0, 1.2, z + side), {"mud": m})
	said = "Quatre vitrines, une moitié à la fois."
	_hold_tool("raclette", 0.0)


static var _smear: ImageTexture


## Traces de doigts, poussière et coulures : du bruit, plus dense en bas.
static func _smears() -> ImageTexture:
	if _smear == null:
		var n := FastNoiseLite.new()
		n.seed = 4
		n.frequency = 0.03
		n.fractal_octaves = 4
		var img := Image.create(128, 84, false, Image.FORMAT_RGBA8)
		for y in 84:
			for x in 128:
				var v := 0.5 + n.get_noise_2d(x * 1.6, y * 0.55)
				var edge := minf(minf(x, 127 - x), minf(y, 83 - y)) / 7.0
				img.set_pixel(x, y, Color(1, 1, 1, clampf(v * 0.75 + float(y) / 83.0 * 0.28 - 0.12, 0.0, 0.9) * minf(1.0, edge)))
		_smear = ImageTexture.create_from_image(img)
	return _smear


# --- Pendant et après -------------------------------------------------------------------------------------------

func label_of(i: int) -> String:
	return "Ramasser : %s" % {"gobelet": "un gobelet", "papier_gras": "un papier gras", "bouteille": "une bouteille", "canette": "une canette"}[_trash(i)] if id == "litter" else verb


func _trash(i: int) -> String:
	for t: String in TRASH:
		if (spots[i]["node"] as MeshInstance3D).mesh == JobProps.mesh(t):
			return t
	return TRASH[0]


func working(i: int, _delta: float) -> void:
	if id == "flowers":
		_spray.emitting = true
	elif id == "windows":
		var m: StandardMaterial3D = spots[i]["mud"]
		var share := 0.0
		for s in spots:
			if s["mud"] == m:
				share += float(s["part"]) * 0.5
		m.albedo_color.a = 0.92 * (1.0 - share)


func tick(delta: float) -> void:
	super(delta)
	if _spray != null and _busy < 0:
		_spray.emitting = false


func completed(i: int) -> void:
	match id:
		"flowers":
			jobs.yard.water(i, true)
			said = "Elles relèvent déjà la tête." if left > 0 else "L'arrosoir est vide. Direction la fontaine !"
		"posters":
			var s: Dictionary = spots[i]
			var sheet := JobProps.put(self, "affiche", s["wall"], float(s["yaw"]) + PI, 60.0)
			var off := 1.0 - float(s["mark"])
			sheet.rotate_object_local(Vector3.BACK, off * (0.35 if i % 2 == 0 else -0.35))
			said = "Droite comme un i." if off < 0.1 else ("Un peu de travers, mais on lit la date." if off < 0.5 else "Il faudra pencher la tête pour la lire…")
		"litter":
			(spots[i]["node"] as Node3D).visible = false
			said = "Encore %d." % (spots.size() - count_done()) if left > 0 else "Le sac est plein. Les bacs verts sont devant la mairie."
		"windows":
			said = "On voit de nouveau à travers !" if left > 0 else "La raclette laisse des traces. Rince-la dans le seau."


func refilled() -> void:
	match id:
		"flowers":
			Son.play("pompe", -12.0, 1.3)
			said = "Plein à ras bord. Ça pèse !"
		"litter":
			Son.play("choc_leger_1", -8.0, 0.7)
			said = "Sac vidé."
		"windows":
			said = "Raclette propre."
	if arms != null:
		get_tree().create_timer(0.9).timeout.connect(func() -> void:
			if arms != null and _busy < 0:
				gesture("porter"))


func tasks() -> Array:
	var n := count_done()
	var what: String = {"flowers": "Jardinières arrosées", "posters": "Affiches collées", "litter": "Déchets ramassés", "windows": "Vitres propres"}[id]
	var rows: Array = [["%s : %d sur %d" % [what, n, spots.size()], 2 if n == spots.size() else 1]]
	match id:
		"flowers": rows.append(["Arrosoir : %d plein%s" % [left, "s" if left > 1 else ""] if left > 0 else "Arrosoir vide", 1])
		"litter": rows.append(["Place dans le sac : %d" % left, 1])
		"windows": rows.append(["Raclette propre" if left > 0 else "Raclette sale", 1])
	rows.append(["Te faire payer", 1 if n == spots.size() else 0])
	return rows


func verdict(q: float) -> String:
	var good := q >= 0.8
	match id:
		"flowers": return "« Magnifique ! Si on gagne, je mets ton nom sur le panneau. En petit. »" if good else "« Il en reste qui piquent du nez… Tant pis pour le jury. »"
		"posters": return "« Bien droites ! On dirait que c'est un métier. »" if good else "« C'est… artistique. Les gens vont croire que la fête est penchée. »"
		"litter": return "« On pourrait manger par terre. Mais ne le fais pas. »" if good else "« J'ai encore marché sur une canette en venant. »"
	return "« Tellement propre qu'un pigeon vient de s'assommer. Il va bien ! »" if good else "« Il reste des traces… On dira que c'est du verre ancien. »"


func doing() -> String:
	return {"flowers": "boulot_fleurs", "posters": "boulot_affiches", "litter": "boulot_dechets", "windows": "boulot_vitres"}[id]


func tidy() -> void:
	if id == "flowers":
		for i in JobYard.FLOWERS.size():
			jobs.yard.water(i, true)
	if _spray != null:
		_spray.queue_free()
		_spray = null
	super()
