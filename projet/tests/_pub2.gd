extends "res://tests/_pub.gd"
## Les vidéos de la 1.1 : une bande-annonce et trois courtes, verticales. Mêmes outils que la première (voir _pub.gd et outils/dev/pub.sh).
## Studio, sans le reste du jeu : moteur, moteurs, coupe, banc, transfo. Dans le jeu : hall, oubliee, vitres, horizon.
## Films : arrivee, casse (_pub_taxi.gd) ; nuit, logo, ruine_film, glisse, choc (_pub_film.gd).

const Taxi := preload("res://tests/_pub_taxi.gd")
const Rig := preload("res://scripts/motor/motor_rig.gd")
const Stand := preload("res://scripts/motor/motor_stand.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
const Yard := preload("res://scripts/motor/motor_yard.gd")
const Prepa := preload("res://tests/_prepa_moteurs.gd")
const Finds := preload("res://scripts/dealer/finds.gd")
const Dial := preload("res://tests/_pub_banc.gd")
const STUDIO := ["moteur", "moteurs", "coupe", "banc", "transfo"]

var tall := false                        # vidéo verticale


func _open() -> void:
	tall = PubFilm.get_tall()
	if OS.get_environment("PUB") in STUDIO:
		RenderingServer.render_loop_enabled = true
		_dark_room()
		await settle(4)
	else:
		await super()


## Ouverture de la caméra : debout, l'image est étroite, il faut ouvrir davantage pour garder la même chose en largeur.
func _fov(wide: float, by := 1.62) -> float:
	return PubFilm.opened(wide, by) if tall else wide


# --- Le studio ------------------------------------------------------------------------------------------------------

## Fond noir, sol sombre et satiné, une lampe chaude devant, deux lames froides derrière : le métal se détache du noir.
func _dark_room() -> void:
	var box := SubViewportContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.stretch = true
	add_child(box)
	stage = SubViewport.new()
	stage.own_world_3d = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.positional_shadow_atlas_size = 4096
	var fine := float(OS.get_environment("FINESSE"))
	stage.scaling_3d_scale = fine if fine > 0.0 else 1.0
	stage.mesh_lod_threshold = 0.0
	stage.audio_listener_enable_3d = true
	box.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.010, 0.011, 0.014)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = 0.60
	var p := ProceduralSkyMaterial.new()
	p.sky_top_color = Color(0.85, 0.88, 0.95)
	p.sky_horizon_color = Color(0.16, 0.17, 0.20)
	p.sky_curve = 0.06
	p.ground_horizon_color = Color(0.05, 0.05, 0.06)
	p.ground_bottom_color = Color(0.015, 0.015, 0.018)
	p.sun_angle_max = 0.0
	env.sky = Sky.new()
	env.sky.sky_material = p
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.35
	env.ssao_enabled = true
	env.ssao_radius = 0.06
	env.ssao_intensity = 2.0
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.1
	var w := WorldEnvironment.new()
	w.environment = env
	stage.add_child(w)
	for l: Array in [[Vector3(-1.5, 2.3, 1.9), 5.5, Color(1.0, 0.92, 0.82), true], [Vector3(2.6, 1.7, -1.7), 4.6, Color(0.55, 0.72, 1.0), true],
			[Vector3(-2.4, 1.2, -2.1), 3.8, Color(1.0, 0.52, 0.20), false], [Vector3(0.4, 3.2, 0.2), 1.6, Color(1, 1, 1), false]]:
		var s := SpotLight3D.new()
		s.light_energy = l[1]
		s.light_color = l[2]
		s.light_size = 0.10
		s.spot_range = 8.0
		s.spot_angle = 36.0
		s.shadow_enabled = l[3]
		stage.add_child(s)
		s.look_at_from_position(l[0], Vector3(0, 0.05, 0), Vector3.BACK if absf((l[0] as Vector3).x) < 0.5 else Vector3.UP)
	cam = Camera3D.new()
	cam.near = 0.02
	stage.add_child(cam)
	cam.make_current()
	var halo := MeshInstance3D.new()                 # une lueur bleu nuit derrière le moteur, plutôt qu'un trou noir
	var quad := QuadMesh.new()
	quad.size = Vector2(16, 16)
	halo.mesh = quad
	var glow := GradientTexture2D.new()
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(0.5, 0.9)
	glow.width = 512
	glow.height = 512
	glow.gradient = Gradient.new()
	glow.gradient.colors = PackedColorArray([Color(0.115, 0.135, 0.185), Color(0.012, 0.013, 0.018)])
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = glow
	halo.material_override = m
	halo.position.z = -9.0
	cam.add_child(halo)


func _engine(code: String, options: Dictionary, paint := Color.BLACK) -> Rig:
	var b := Build.fresh(code)
	for id: String in options:
		if options[id] == "-":
			b["parts"].erase(id)
		else:
			b["parts"][id] = Build.new_part(b, id, options[id])
	if paint != Color.BLACK:
		b["parts"]["cache"]["paint"] = [paint.r, paint.g, paint.b]
	var rig := Rig.new()
	stage.add_child(rig)
	rig.show_build(b)
	(rig.groups["banc"] as Node3D).visible = false
	return rig


func _orbit(mid: Vector3, turn: float, up: float, far: float) -> void:
	var a := deg_to_rad(turn)
	var e := deg_to_rad(up)
	cam.look_at_from_position(mid + Vector3(sin(a) * cos(e), sin(e), cos(a) * cos(e)) * far, mid)


## Un six cylindres se monte pièce par pièce, une pièce toutes les demi-pulsations.
func _moteur() -> void:
	var rig := _engine("2jz", {"turbo": "t62", "echangeur": "-", "refroidissement": "-", "collecteur": "direct", "admission": "plenum", "injecteurs": "x4", "bielles": "forgees", "silencieux": "-", "ligne": "-", "calculateur": "-"}, Color(0.55, 0.05, 0.01))
	var order: Array = []
	for row: Variant in Build.slots(Build.fresh("2jz")):
		var id := str(row)
		if rig.groups.has(id) and not rig.pieces(id).is_empty():
			if id in ["pompe", "filtre"]:      # elles pendent loin du moteur et le cachent
				(rig.groups[id] as Node3D).visible = false
			else:
				order.append(id)
	print("ordre du montage : ", order)
	length = 3.0 * BAR
	card.say(0.12, 2.8 * BAR, "Construis ton moteur", "Pièce par pièce, comme en vrai")
	var gap := 2.4 * BAR / maxi(1, order.size() - 1)
	var landed := {}
	each = func(t: float) -> void:
		for k in order.size():
			var due: float = k * gap                       # la pièce touche à cet instant
			var u := clampf((t - due + 0.42) / 0.42, 0.0, 1.0)
			(rig.groups[order[k]] as Node3D).visible = u > 0.0 or k == 0
			rig.shift(order[k], 0.0 if k == 0 else 2.2 * pow(1.0 - u, 2.6))
			if u >= 1.0 and k > 0 and not landed.has(k):
				landed[k] = true
				if t > 0.05:
					Son.play("cle_choc" if k % 4 == 0 else "cliquet", -9.0, 0.95 + 0.02 * (k % 5))
		rig.turn(maxf(0.0, t - 1.0) * 2.2)
		var s := t / length
		_orbit(rig.middle() + Vector3(0, 0.02 if tall else -0.09, 0), lerpf(-58.0, 52.0, smoothstep(-0.1, 1.1, s)), lerpf(24.0, 13.0, s), lerpf(1.85, 2.05, s))
		cam.fov = _fov(30.0, 1.5)


## Un moteur par temps : la collection.
func _moteurs() -> void:
	var list := [["1lr", {}, -40.0], ["20b", {}, 35.0], ["1gz", {}, -52.0], ["ej20", {}, 28.0], ["rb26", {"admission": "papillons"}, -35.0], ["1uz", {}, 42.0]]
	var rigs: Array = []
	for row: Array in list:
		var o: Dictionary = row[1]
		o.merge({"ligne": "-", "silencieux": "-", "calculateur": "-", "refroidissement": "-", "echangeur": "-", "filtre": "-"})
		var rig := _engine(row[0], o)
		if rig.groups.has("pompe"):
			(rig.groups["pompe"] as Node3D).visible = false
		rigs.append(rig)
		await get_tree().process_frame
	length = 1.5 * BAR
	card.say(0.05, 1.45 * BAR, "35 vrais moteurs", "Du trois cylindres au V12")
	var beat := BAR / 4.0
	var last := [-1]
	each = func(t: float) -> void:
		var k := mini(int(t / beat), rigs.size() - 1)
		for i in rigs.size():
			(rigs[i] as Rig).visible = i == k
		if last[0] != k:
			last[0] = k
			if t > 0.0:
				Son.play("cle_choc", -7.0, 0.8 + 0.06 * k)
		var rig: Rig = rigs[k]
		rig.turn(t * 9.0)
		var u := t / beat - k
		_orbit(rig.middle() + Vector3(0, 0.0 if tall else -0.07, 0), float(list[k][2]) + u * 9.0, 17.0, 1.75 - 0.10 * u)
		cam.fov = _fov(30.0, 1.5)


## Le même moteur ouvert en deux : pistons, bielles et soupapes au travail.
func _coupe() -> void:
	var rig := _engine("2jz", {"turbo": "t62", "echangeur": "-", "ligne": "-", "silencieux": "-", "calculateur": "-"}, Color(0.55, 0.05, 0.01))
	rig.view("coupe")
	(rig.groups["banc"] as Node3D).visible = false
	length = 1.5 * BAR
	card.say(0.10, 1.4 * BAR, "Tout bouge pour de vrai", "")
	each = func(t: float) -> void:
		rig.turn(t * 7.5)
		var s := t / length
		_orbit(rig.middle() + Vector3(0, 0.07 if tall else -0.02, lerpf(0.20, -0.12, s)), lerpf(78.0, 98.0, s), 6.0, lerpf(1.25, 1.05, s) + (0.28 if tall else 0.0))
		cam.fov = _fov(30.0, 1.45)


## Le passage au banc : l'échappement rougit, l'aiguille monte, la courbe se dessine.
func _banc() -> void:
	var b: Dictionary = Prepa._made("2jz", {"turbo": "t71", "injecteurs": "x7", "pompe": "double", "calculateur": "libre", "echangeur": "frontal", "decharge": "externe", "ligne": "inox76", "collecteur": "direct",
		"allumage": "bobines", "joint": "acier", "goujons": "goujons", "pistons": "forges_bas", "bielles": "forgees", "cames": "c280", "soupapes": "ressorts", "culasse": "course", "coussinets": "trimetal",
		"pompe_huile": "renforcee", "admission": "plenum", "volant": "course", "vilebrequin": "equilibre", "bloc": "chemise"}, 1.8, "e85", 7600.0)
	b["parts"].erase("silencieux")
	b["parts"]["cache"]["paint"] = [0.55, 0.05, 0.01]
	State.motor = {}
	Yard.add_engine(b)
	var stand := Stand.new()
	stage.add_child(stand)
	stand.position.y = Rig.FLOOR
	stand.wake(true)
	for l: Light3D in stand._lamps:                # l'éclairage du studio suffit
		l.visible = false
	stand.pulled.connect(func(d: Stand.Dyno) -> void: print("passage : %s à %.1f s, %.0f ch à %.0f, %.0f Nm" % [d.stage, clock, d.peak["ch"], d.peak["ch_rpm"], d.peak["nm"]]))
	stand.broke.connect(func(slot: String) -> void: print("CASSÉ : ", slot))
	print("départ : « %s »" % stand.start_engine())
	var fast := func(seconds: float) -> void:       # moteur chaud et début du passage, avant le « moteur ! »
		for i in int(seconds * 60.0):
			stand._process(1.0 / 60.0)
	stand.set_process(false)
	fast.call(3.0)
	stand.pull()
	var dyno: Stand.Dyno = stand.dyno
	while stand.run.rpm < 4150.0 and stand.dyno != null:
		stand._process(1.0 / 60.0)
	for slot: String in ["refroidissement", "echangeur", "decharge", "filtre"]:      # ils cacheraient le moteur, ou flotteraient sans leurs tuyaux
		for n in stand.rig.pieces(slot):
			n.transparency = 1.0
			n.visible = false
	stand.set_process(true)
	var dial := Dial.new()
	add_child(dial)
	dial.dyno = dyno
	dial.run = stand.run
	length = 3.0 * BAR
	card.say(0.10, 1.3 * BAR, "Règle-le. Écoute-le.", "")
	each = func(t: float) -> void:
		if int(t * 30.0) % 15 == 0 and OS.get_environment("SUIVI") != "":
			print("%.1f s : %.0f tr/min, %.0f ch" % [t, stand.run.rpm, dyno.peak["ch"]])
		dial.play_at(t)
		var s := t / length
		var mid := stand.rig.middle() + Vector3(0, 0.02, 0)
		_orbit(mid + (Vector3(0, -0.10, 0) if tall else Vector3.ZERO), lerpf(-66.0, -34.0, s), lerpf(18.0, 10.0, s), lerpf(2.05, 1.75, s))
		if not tall:
			cam.translate_object_local(Vector3(0.40, 0, 0))   # la courbe prend la droite de l'image
		cam.fov = _fov(32.0, 1.5)


# --- Dans le jeu ----------------------------------------------------------------------------------------------------

func _cast(part: String) -> CineFilm:
	if not Taxi.PARTS.has(part):
		return await super(part)
	var film := Taxi.new()
	film.pick(part)
	film.card = card
	add_child(film)
	film.setup(main.world)
	await film.load_cast()
	film.prepare(Humanoid.known("Kévin"))
	film.park(self)
	return film


## Le joueur attend plus loin, à pied, et le décor se charge autour de ce point.
func _set_scene(at_: Vector3, hour: float, sky := "clair") -> void:
	await _new_game("citadine", Humanoid.known("Kévin"), hour)
	main._set_driving(false)
	main.hud.visible = false
	main.avatar.global_position = Vector3(at_.x, main.world.ground_at(at_.x, at_.z) + 0.1, at_.z)
	main.world.region.track(at_)
	main.world.weather.choose(sky, true)
	await wait(2.5)


## De l'épave à la voiture de course, un changement par temps, sur un plateau tournant.
func _transfo() -> void:
	var clean := State.entry_look(State.used_car("coupe", 1.0))
	clean.merge({"rust": 0.0, "dirt": 0.0, "age": 0.0}, true)
	var hero: Dictionary = load("res://tests/_prises.gd").hero_look()
	var looks: Array = [
		[State.wreck_slots("coupe"), State.wreck_look("coupe"), State.wreck_impacts("coupe")],
		[{}, {"paint": Color(0.40, 0.40, 0.39), "finish": "mat"}, []],
		[{}, {"paint": Color(0.02, 0.18, 0.62), "finish": "nacre"}, []],
		[{}, {"paint": Color(0.01, 0.12, 0.07), "finish": "verni", "rim": Color(0.72, 0.52, 0.16), "stripes": 1, "second": Color(0.72, 0.52, 0.16)}, []],
		[{}, {"paint": Color(0.80, 0.80, 0.78), "finish": "nacre", "stickers": Livery.preset("rallye", 24), "rim": Color(0.82, 0.82, 0.82)}, []],
		[{}, hero, []]]
	_car_lights()
	var cars: Array = []
	for row: Array in looks:
		var slots: Dictionary = row[0] if not (row[0] as Dictionary).is_empty() else State.stock_slots("coupe", 1.0)
		var car := ParkedCar.new()
		stage.add_child(car)
		car.setup("coupe", slots, clean.merged(row[1], true), row[2], 0.35)
		car.visible = cars.is_empty()
		cars.append(car)
		await get_tree().process_frame
	length = 3.5 * BAR
	card.say(0.12, 1.0 * BAR, "De ça…", "")
	card.say(2.02 * BAR, 3.45 * BAR, "… à ça", "Peinture, jantes, bandes, autocollants")
	var shown := [0]
	for i in range(1, cars.size()):
		at([1.0, 1.25, 1.5, 1.75, 2.0][i - 1], func() -> void:
			shown[0] = i
			for k in cars.size():
				cars[k].visible = k == i
			Son.play("peinture" if i in [2, 4] else "cle_choc", -7.0, 0.9 + i * 0.05))
	each = func(t: float) -> void:
		(cars[shown[0]] as Node3D).rotation.y = 0.0
		var u := t / length
		var a := lerpf(0.95, -0.80, smoothstep(-0.15, 1.1, u))
		var far := lerpf(7.0, 6.1, u) * (1.22 if tall else 0.90)
		cam.global_position = Vector3(sin(a) * -far, lerpf(1.25, 0.80, u), cos(a) * -far)
		cam.look_at(Vector3(0, 0.75 if tall else 0.48, -0.05), Vector3.UP)
		cam.fov = _fov(36.0, 1.75)


## Le studio à l'échelle d'une voiture : lampes reculées et sol laqué où elle se reflète.
func _car_lights() -> void:
	for n in stage.get_children():
		if n is SpotLight3D:
			var s := n as SpotLight3D
			s.position = s.position * Vector3(3.2, 2.4, 3.2)
			s.light_energy *= 3.6
			s.light_specular = 0.35
			s.light_size = 0.5
			s.spot_range = 24.0
			s.spot_angle = 44.0
			s.look_at(Vector3(0, 0.5, 0), Vector3.BACK if absf(s.position.x) < 1.6 else Vector3.UP)
		elif n is WorldEnvironment:
			var env := (n as WorldEnvironment).environment
			env.ssao_radius = 0.6
			env.ssr_enabled = true
			env.ssr_max_steps = 64
			env.fog_enabled = true                # le sol se perd dans le noir : pas de ligne d'horizon
			env.fog_mode = Environment.FOG_MODE_DEPTH
			env.fog_depth_begin = 7.5
			env.fog_depth_end = 15.0
			env.fog_light_color = Color(0.030, 0.035, 0.048)
			env.fog_sun_scatter = 0.0
			env.fog_sky_affect = 0.0
	var halo := cam.get_child(0) as MeshInstance3D
	halo.position.z = -34.0
	halo.scale = Vector3(3.8, 3.8, 1.0)
	(halo.material_override as StandardMaterial3D).disable_fog = true
	var disc := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	disc.mesh = plane
	var fade := GradientTexture2D.new()
	fade.fill = GradientTexture2D.FILL_RADIAL
	fade.fill_from = Vector2(0.5, 0.5)
	fade.fill_to = Vector2(0.5, 1.0)
	fade.width = 512
	fade.height = 512
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color(0.012, 0.013, 0.016), Color(0.004, 0.004, 0.006)])
	var m := StandardMaterial3D.new()
	m.albedo_texture = fade
	m.roughness = 0.20
	m.metallic_specular = 0.22
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED      # le sol reflète la voiture, pas les lampes
	disc.material_override = m
	stage.add_child(disc)


## La concession, le soir : on entre jusqu'à la voiture sur son podium.
func _hall() -> void:
	await _set_scene(Vector3(647, 0, 291), 20.6)
	await wait(3.0)
	main.avatar.visible = false
	_own_camera(_fov(52.0, 1.4))
	length = 1.25 * BAR
	card.say(0.08, 1.2 * BAR, "Achète neuf ou d'occasion", "Et négocie")
	# éclairée comme en studio : une lampe chaude devant, deux froides en contre-jour qui dessinent le toit et les flancs
	_lamp(Vector3(636.6, 8.0, 311.5), Vector3(640.8, 4.4, 304.2), Color(1.0, 0.93, 0.84), 9.0, 34.0)
	_lamp(Vector3(645.5, 8.2, 299.5), Vector3(640.8, 4.6, 304.2), Color(0.72, 0.84, 1.0), 16.0, 34.0)
	_lamp(Vector3(635.5, 8.2, 299.5), Vector3(640.8, 4.6, 304.2), Color(0.72, 0.84, 1.0), 12.0, 34.0)
	each = func(t: float) -> void:
		var u := smoothstep(-0.2, 1.1, t / length)
		cam.global_position = Vector3(639.6, 5.05, 310.6).lerp(Vector3(637.6, 4.80, 308.9), u)
		cam.look_at(Vector3(640.7, 4.70, 304.4).lerp(Vector3(640.5, 4.66, 304.6), u), Vector3.UP)


func _lamp(from: Vector3, to: Vector3, tint: Color, energy: float, angle: float) -> void:
	var l := SpotLight3D.new()
	l.light_color = tint
	l.light_energy = energy
	l.light_volumetric_fog_energy = 0.0
	l.spot_range = 16.0
	l.spot_angle = angle
	l.spot_angle_attenuation = 0.7
	add_child(l)
	l.look_at_from_position(from, to, Vector3.UP)


## Une voiture oubliée dans la salle de bal du château.
func _oubliee() -> void:
	var row: Array = Finds.CARS[5]
	await _set_scene(row[2] + Vector3(6, 0, 9), 17.6)
	await wait(4.0)
	main.avatar.visible = false
	if main.finds._brush.has(5):           # les ronces coupées : on voit enfin ce qu'elles cachaient
		(main.finds._brush[5] as Node).queue_free()
	_own_camera(_fov(50.0, 1.4))
	length = 1.25 * BAR
	card.say(0.08, 1.2 * BAR, "Fouille les lieux oubliés", "")
	var b := Basis(Vector3.UP, row[3])
	each = func(t: float) -> void:
		var u := t / length
		cam.global_position = row[2] + b * Vector3(-3.4, 1.55, -5.4).lerp(Vector3(-1.9, 1.35, -4.9), u)
		cam.look_at(row[2] + Vector3(0, 0.75, 0), Vector3.UP)


## Laveur de vitres : la ville sous les pieds.
func _vitres() -> void:
	await _set_scene(Vector3(484, 0, 193.5), 19.35)
	main.jobs.start("tower")
	await wait(4.0)
	var me: Node3D = main.avatar
	var job: Node = main.jobs.current
	print("nacelle : ", me.global_position, " ", job)
	me.global_position = Vector3(job.FACE - 0.62, me.global_position.y, 165.0)
	await wait(0.4)
	Input.action_press("interact")
	await wait(0.5)
	main.hud.visible = false
	_own_camera(_fov(48.0, 1.35))
	length = 1.25 * BAR
	card.say(0.08, 1.2 * BAR, "Gagne ta vie", "21 petits boulots")
	each = func(t: float) -> void:
		var u := t / length
		var at_ := me.global_position
		cam.global_position = at_ + Vector3(-3.4, 2.7, 3.6).lerp(Vector3(-4.4, 3.9, 2.6), u)
		cam.look_at(at_ + Vector3(0.0, 0.55, -0.3), Vector3.UP)


## Le jour tombe sur Grandval, vu d'hélicoptère.
func _horizon() -> void:
	await _set_scene(Vector3(430, 0, 206), 19.2)
	main.avatar.visible = false
	_own_camera(_fov(46.0, 1.35))
	length = 2.0 * BAR
	card.say(0.12, 1.9 * BAR, "Une vraie ville", "Des gratte-ciel, des boutiques, la vie")
	each = func(t: float) -> void:
		var u := t / length
		main.world.weather.set_hour(lerpf(19.4, 21.9, smoothstep(0.0, 0.95, u)))
		cam.global_position = Vector3(300, 92, 330).lerp(Vector3(352, 70, 286), u)
		cam.look_at(Vector3(490, 62, 170).lerp(Vector3(500, 52, 172), u), Vector3.UP)
		main.world.region.track(cam.global_position)
