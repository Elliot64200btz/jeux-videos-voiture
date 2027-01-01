extends Node3D
## Essai du regard : les yeux visent le point regardé, tous les deux, et la tête suit ; une expression passe pendant qu'on parle
## puis s'efface ; le regard revient au repos ; de loin, rien ne bouge. Avec « piege », les yeux sont retournés exprès : l'essai
## doit échouer. Finit par « --- N échec(s) --- ».

const SPOTS := {"gauche": Vector3(-0.75, 0, -1.4), "droite": Vector3(0.75, 0, -1.4), "haut": Vector3(0, 0.55, -1.4), "bas": Vector3(0, -0.65, -1.4)}

var failed := 0
var camera: Camera3D
var trap := false


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
		print("ECHEC ", what)


## Où va l'iris de chaque œil quand on décale l'image comme le fait eye.gdshader : angle vers la gauche et vers le haut, depuis
## le centre de l'œil, en radians. Lu sur le maillage lui-même.
func sights(body: Humanoid) -> Array[Vector2]:
	var eyes: MeshInstance3D = body._life._eyes
	var gaze: Vector2 = eyes.get_instance_shader_parameter("gaze") if eyes.get_instance_shader_parameter("gaze") != null else Vector2.ZERO
	if trap:
		gaze.x = -gaze.x
	var out: Array[Vector2] = []
	var data := eyes.mesh.surface_get_arrays(0)
	var at: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var tangents: PackedFloat32Array = data[Mesh.ARRAY_TANGENT]
	for side: float in [1.0, -1.0]:
		var low := Vector3.INF
		var high := -Vector3.INF
		var hand := 0.0
		for i in at.size():
			if at[i].x * side > 0.0:
				low = low.min(at[i])
				high = high.max(at[i])
				hand += tangents[i * 4 + 3]
		var spot := Vector2(0.5, 0.498) + Vector2(gaze.x * signf(hand), gaze.y)
		# point du maillage à cet endroit de l'image : moyenne des sommets proches, pesée par la distance
		var sum := Vector3.ZERO
		var heavy := 0.0
		var rest := Vector3.ZERO
		var rest_heavy := 0.0
		for i in at.size():
			if at[i].x * side > 0.0:
				var k := 1.0 / (pow(uv[i].distance_to(spot), 4.0) + 0.00001)
				var k0 := 1.0 / (pow(uv[i].distance_to(Vector2(0.5, 0.498)), 4.0) + 0.00001)
				sum += at[i] * k
				heavy += k
				rest += at[i] * k0
				rest_heavy += k0
		var shift := (sum / heavy - rest / rest_heavy) / ((high.x - low.x) * 0.5)
		out.append(Vector2(asin(clampf(shift.x, -1, 1)), asin(clampf(shift.y, -1, 1))))
	return out


func wait(body: Humanoid, seconds: float, point := Vector3.INF) -> void:
	for i in int(seconds * 60.0):
		if point != Vector3.INF:
			body.look_toward(point, 1.0 / 60.0)
			body._life._away = false
			body._life._aside = Vector2.ZERO       # sans les petites saccades : on mesure la visée
			body._life._hold = 9.0
		await get_tree().process_frame


func person() -> Humanoid:
	var body := Humanoid.new()
	add_child(body)
	body.build(Humanoid.known("Solène"))
	body.stand_still()
	return body


func _ready() -> void:
	trap = "piege" in OS.get_cmdline_user_args()
	seed(3)
	camera = Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0, 1.6, -1.4)
	camera.rotation.y = PI
	for nom: String in SPOTS:
		await aim(nom)
	await rest()
	await mood()
	await distance()
	await edited()
	await startled()
	await chatting()
	print("--- %d échec(s) ---" % failed)
	get_tree().quit(mini(failed, 1))


func aim(nom: String) -> void:
	var body := person()
	await wait(body, 0.5, Vector3(0, body.eye_height(), -1.4))
	var point: Vector3 = SPOTS[nom] + Vector3(0, body.eye_height(), 0)
	await wait(body, 0.13, point)
	# la tête est à peine partie : les yeux y sont déjà
	var two := sights(body)
	print("%-7s yeux (%.0f°, %.0f°) et (%.0f°, %.0f°), tête %.0f°" % [nom, rad_to_deg(two[0].x), rad_to_deg(two[0].y), rad_to_deg(two[1].x), rad_to_deg(two[1].y), rad_to_deg(body._turn.yaw)])
	check(two[0].distance_to(two[1]) < 0.12, nom + " : les deux yeux ne sont pas d'accord")
	var wanted: Vector2 = {"gauche": Vector2(1, 0), "droite": Vector2(-1, 0), "haut": Vector2(0, 1), "bas": Vector2(0, -1)}[nom]
	for eye in two:
		check(eye.dot(wanted) > 0.13, nom + " : un œil ne vise pas de ce côté")
		check(eye.length() < 0.55, nom + " : un œil sort de son orbite")
	# la tête a rejoint le point : tête et yeux ensemble tombent dessus
	await wait(body, 2.0, point)
	two = sights(body)
	var life: FaceLife = body._life
	var mid := (two[0] + two[1]) * 0.5
	var ray := body._turn.facing * Vector3(sin(mid.x) * cos(mid.y), sin(mid.y), cos(mid.x) * cos(mid.y))
	var to := (life._skeleton.global_transform.affine_inverse() * point - body._turn.eyes).normalized()
	print("        ensuite : écart avec le point %.1f°, tête %.0f°" % [rad_to_deg(ray.angle_to(to)), rad_to_deg(body._turn.yaw)])
	check(ray.angle_to(to) < 0.10, nom + " : le regard passe à côté (%.1f°)" % rad_to_deg(ray.angle_to(to)))
	body.free()


## Plus personne à regarder : les yeux ne restent pas collés sur l'ancien point.
func rest() -> void:
	var body := person()
	await wait(body, 0.3, SPOTS["gauche"] + Vector3(0, 1.6, 0))
	check(body._life._gaze.length() > 0.08, "le regard n'était pas parti")
	body._life._hold = 0.3
	await wait(body, 1.2)
	check(body._life._gaze.length() <= FaceLife.IDLE_REACH * 1.2, "le regard ne revient pas au repos (%.3f)" % body._life._gaze.length())
	body.free()


func mood() -> void:
	var npc := NPC.new()
	add_child(npc)
	npc.setup(Humanoid.known("Marcel"))
	npc.converse(1.5, "inquiet")
	var skin: MeshInstance3D = npc.body._skeleton.get_node("body")
	var worried := skin.find_blend_shape_by_name("inquiet")
	var lips := skin.find_blend_shape_by_name("parle")
	var before := skin.get_blend_shape_value(worried)
	var widest := 0.0
	var closed := 1.0
	for i in 78:
		await get_tree().process_frame
		if i > 20:
			widest = maxf(widest, skin.get_blend_shape_value(lips))
			closed = minf(closed, skin.get_blend_shape_value(lips))
	check(skin.get_blend_shape_value(worried) > before + 0.9 * float(FaceLife.FEELINGS["inquiet"]["inquiet"]), "converse ne change pas l'expression (%.2f)" % skin.get_blend_shape_value(worried))
	check(widest > 0.15 and closed < 0.1, "la bouche ne parle pas (de %.2f à %.2f)" % [closed, widest])
	await wait(npc.body, 4.0)
	check(absf(skin.get_blend_shape_value(worried) - before) < 0.02, "l'expression ne s'efface pas (%.2f)" % skin.get_blend_shape_value(worried))
	check(skin.get_blend_shape_value(lips) < 0.05, "la bouche reste ouverte (%.2f)" % skin.get_blend_shape_value(lips))
	for nom: String in FaceLife.FEELINGS:
		for shape: String in FaceLife.FEELINGS[nom]:
			check(skin.find_blend_shape_by_name(shape) >= 0, "curseur manquant : " + shape)
	npc.free()


func distance() -> void:
	var body := person()
	camera.position.z = -25.0
	await wait(body, 0.1)
	var skin: MeshInstance3D = body._skeleton.get_node("body")
	var brows := skin.find_blend_shape_by_name("sourcils")
	var before := skin.get_blend_shape_value(brows)
	var gaze: Vector2 = body._life._gaze
	body.expression("etonne", 0.5)
	await wait(body, 0.4, SPOTS["gauche"] + Vector3(0, 1.6, 0))
	check(body._life._gaze == gaze and skin.get_blend_shape_value(brows) == before and not body._turn.followed, "de loin, le visage travaille encore")
	camera.position.z = -1.4
	await wait(body, 1.0)
	check(absf(skin.get_blend_shape_value(brows) - before) < 0.02, "une expression périmée reste sur le visage")
	body.free()


func value(body: Humanoid, shape: String) -> float:
	var skin: MeshInstance3D = body._skeleton.get_node("body")
	return skin.get_blend_shape_value(skin.find_blend_shape_by_name(shape))


## Éditeur de personnage : un curseur bouge, puis tout le personnage est refait, pendant une expression.
func edited() -> void:
	var body := person()
	var look := {"gender": 1, "shapes": {"sourcils": 0.4, "paupieres": 0.3, "yeux_taille": -0.2}}
	body.expression("etonne", 1.5)
	await wait(body, 1.0)
	body.reshape(look)
	await wait(body, 0.1)
	check(absf(value(body, "sourcils") - 1.5) < 0.05, "un curseur déplacé efface l'expression en cours (%.2f)" % value(body, "sourcils"))
	await wait(body, 2.0)
	for shape: String in look["shapes"]:
		check(absf(value(body, shape) - float(look["shapes"][shape])) < 0.02, "après un curseur déplacé, mauvais repos : %s (%.2f)" % [shape, value(body, shape)])
	for g in [0, 1]:
		look.merge({"gender": g, "hair_style": 3 + g}, true)
		body.expression("inquiet", 3.0)
		body.talk(3.0)
		await wait(body, 0.6, camera.position)
		body.build(look)
		body.stand_still()
		await wait(body, 0.15, camera.position + Vector3.RIGHT * 0.5)
		check(body._life._gaze.length() > 0.05, "personnage refait : il ne suit plus la caméra des yeux")
		await wait(body, 0.5)
		for shape: String in look["shapes"]:
			check(absf(value(body, shape) - float(look["shapes"][shape])) < 0.02, "personnage refait : mauvais repos : %s (%.2f)" % [shape, value(body, shape)])
		check(value(body, "inquiet") < 0.02 and value(body, "parle") < 0.05, "personnage refait : l'ancienne expression reste")
	body.free()


func walker(from: Vector3, to: Vector3) -> NPC:
	var npc := NPC.new()
	add_child(npc)
	npc.setup(Humanoid.known("Marcel"))
	npc.path = PackedVector3Array([from, to])
	npc.start_at(0)
	return npc


## Il parle au joueur, une voiture arrive : il saute de côté, puis reprend son chemin en regardant devant lui. Le joueur, lui,
## monte en voiture, ou disparaît.
func startled() -> void:
	var player := PlayerAvatar.new()
	add_child(player)
	player.setup(Humanoid.known("Karim"))
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.position = Vector3(0, 0, 1.5)
	var npc := walker(Vector3.ZERO, Vector3(0, 0, -40))
	npc.player = player
	npc.converse(6.0, "content")
	for i in 40:
		await get_tree().process_frame
	var ahead := -npc.body.global_basis.z
	check(ahead.dot(Vector3.BACK) > 0.8, "il ne se tourne pas vers le joueur qui lui parle")
	var car := RigidBody3D.new()
	car.gravity_scale = 0.0
	add_child(car)
	car.position = Vector3(-6, 0, 0.2)
	car.linear_velocity = Vector3(12, 0, 0)
	npc.cars = [car]
	await get_tree().process_frame
	check(npc._flee > 0.0, "il ne fuit pas la voiture")
	npc.cars = []
	car.free()
	var worst := 2.0
	for i in 300:
		var before := npc.global_position
		await get_tree().process_frame
		var step := npc.global_position - before
		if i > 180 and step.length() > 0.01:
			worst = minf(worst, step.normalized().dot(-npc.body.global_basis.z))
	check(worst < 1.5 and worst > 0.9, "après la voiture, il marche de travers (%.2f)" % worst)
	player.position = npc.global_position + Vector3(1.2, 0, 0)
	npc.converse(3.0, "amuse")
	await wait(npc.body, 0.3)
	player.visible = false
	await wait(npc.body, 0.3)
	npc.player = null
	player.free()
	await wait(npc.body, 0.5)
	var from := npc.global_position
	await wait(npc.body, 3.5)
	check(from.distance_to(npc.global_position) > 0.5, "il ne repart pas quand le joueur a disparu")
	npc.free()


## Deux passants discutent : l'un répond à l'autre, puis chacun repart. Si l'un s'en va, l'autre ne parle pas tout seul.
func chatting() -> void:
	for event in ["fin", "joueur", "disparu"]:
		var one := walker(Vector3.ZERO, Vector3(0, 0, -40))
		var two := walker(Vector3(0, 0, -1), Vector3(0, 0, 40))
		one.neighbours = [one, two]
		two.neighbours = [one, two]
		await get_tree().process_frame
		await get_tree().process_frame
		check(one._chat > 0.0 and two._chat > 0.0, "ils ne se parlent pas")
		var first := one if one.body._gesture > 0.0 else two
		var second := two if first == one else one
		await wait(first.body, 1.0)
		if event == "joueur":
			first.converse(20.0, "content")
		elif event == "disparu":
			first.free()
		var answered := false
		for i in 600:
			await get_tree().process_frame
			answered = answered or second.body._gesture > 0.0
		check(answered == (event == "fin"), event + (" : l'autre ne répond pas" if event == "fin" else " : il répond à quelqu'un qui n'écoute plus"))
		check(second._chat <= 0.0 and second._partner == null, event + " : discussion jamais finie")
		if event == "fin":
			check(one.global_position.distance_to(two.global_position) > 1.5, "ils ne repartent pas")
		if is_instance_valid(first):
			first.free()
		second.free()
