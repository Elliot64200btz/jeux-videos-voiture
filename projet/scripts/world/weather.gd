class_name Weather
extends Node3D
## L'heure et le temps qu'il fait : course du soleil, crépuscule, lune, nuages, brume, pluie, orage,
## routes mouillées, lampadaires et fenêtres allumées.

signal changed(text: String)

const Mood := preload("res://scripts/world/mood.gd")

const KINDS := {
	"clair": {"name": "Beau temps", "cover": 0.0, "rain": 0.0, "fog": 0.00042, "haze": 0.10, "wind": 0.2},
	"voile": {"name": "Ciel voilé", "cover": 0.45, "rain": 0.0, "fog": 0.0006, "haze": 0.35, "wind": 0.35},
	"couvert": {"name": "Ciel couvert", "cover": 0.92, "rain": 0.0, "fog": 0.0009, "haze": 0.55, "wind": 0.45},
	"pluie": {"name": "Pluie", "cover": 1.0, "rain": 0.65, "fog": 0.0019, "haze": 0.85, "wind": 0.6},
	"orage": {"name": "Orage", "cover": 1.0, "rain": 1.0, "fog": 0.0026, "haze": 0.9, "wind": 1.0},
	"brouillard": {"name": "Brouillard", "cover": 0.75, "rain": 0.0, "fog": 0.0105, "haze": 1.0, "wind": 0.05},
}
const DAWN := 6.2
const DUSK := 20.8
const PHOTO_AZIMUTH := 2.159              # azimut du soleil sur la photo
const DAY_SPEED := 14.6 / (26.0 * 60.0)   # heures de jeu par seconde réelle : 26 min de jour
const NIGHT_SPEED := 9.4 / (9.0 * 60.0)   # et 9 min de nuit
const LAMPS := 9

var world: World
var camera: Camera3D
var hour := 16.2
var kind := "clair"
var running := false                      # le temps ne passe que pendant la partie
var led := false                          # chez un ami : c'est lui qui décide du temps qu'il fait
var film_exposure := 0.0                  # au-dessus de 0 : un film règle lui-même la clarté de l'image
var cover := 0.0
var rain := 0.0
var fog := 0.00042
var haze := 0.1
var wind := 0.2
var wet := 0.0
var night := 0.0

var _mood: Mood
var _sky: ShaderMaterial
var _tick := 0.0
var next := "voile"                     # le temps d'après, choisi d'avance pour la météo du téléphone
var _left := 260.0
var _drops: GPUParticles3D
var _drop_mat: ShaderMaterial
var _spots: Array = []                    # lampadaires du monde
var _lights: Array = []
var _lamp_at := Vector3(INF, 0, 0)
var _bolt := 0.0
var _next_bolt := 8.0
var _roofed := 0.0
var _roof_check := 0.0
var _probes: Array = []
var _seen: Array = []                      # lumière du monde quand chaque reflet figé a été pris
var _glow_now := 1.0
var _probe_wait := 0.0
var _drift := 0.0                          # chemin parcouru par les nuages
var _before := Vector3.ZERO
var _speed := Vector3.ZERO


func setup(owner_world: World) -> void:
	world = owner_world
	_sky = ShaderMaterial.new()
	_sky.shader = load("res://scripts/world/sky.gdshader")
	_sky.set_shader_parameter("photo", load("res://assets/sky/sky.hdr"))
	_sky.set_shader_parameter("noise", world.scenery.noise())
	world.environment.sky.sky_material = _sky
	world.environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	world.environment.sky.radiance_size = Sky.RADIANCE_SIZE_128
	_spots = world.lamp_heads.duplicate()
	_spots.append_array(world.places.lamps)
	for i in LAMPS:
		var l := SpotLight3D.new()
		l.rotation.x = -PI / 2
		l.spot_angle = 74.0
		l.spot_angle_attenuation = 0.62
		l.light_cull_mask = Graphics.STREET_LIGHT
		l.spot_attenuation = 0.75
		l.light_color = Color(1.0, 0.74, 0.44)
		l.light_volumetric_fog_energy = 0.35
		l.visible = false
		add_child(l)
		_lights.append(l)
	_probes = world.find_children("*", "ReflectionProbe", true, false)
	_seen.resize(_probes.size())
	_seen.fill(1.0)
	_rain()
	_mood = Mood.new()
	_mood.setup(world)
	apply()


func _rain() -> void:
	_drops = GPUParticles3D.new()
	_drops.amount = 2200
	_drops.lifetime = 1.0
	_drops.local_coords = false
	_drops.emitting = false
	_drops.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	_drops.visibility_aabb = AABB(Vector3(-60, -25, -60), Vector3(120, 50, 120))
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(15, 4, 15)
	p.direction = Vector3(0.10, -1, 0.04)
	p.spread = 2.0
	p.initial_velocity_min = 10.0
	p.initial_velocity_max = 12.5
	p.gravity = Vector3.ZERO
	_drops.process_material = p
	var quad := QuadMesh.new()
	quad.size = Vector2(0.014, 0.55)
	_drop_mat = ShaderMaterial.new()
	_drop_mat.shader = load("res://scripts/world/rain.gdshader")
	quad.material = _drop_mat
	_drops.draw_pass_1 = quad
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_drops)


func label() -> String:
	return KINDS[kind]["name"]


func clock_text() -> String:
	return "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)]


## Heure du prochain changement, au rythme du moment.
func change_hour() -> float:
	return fposmod(hour + maxf(0.0, _left) * (DAY_SPEED if hour > DAWN and hour < DUSK else NIGHT_SPEED), 24.0)


## Change le temps, d'un coup ou progressivement.
func choose(what: String, at_once := false) -> void:
	kind = what
	_left = randf_range(200.0, 480.0)
	next = _next_kind()
	if at_once:
		var k: Dictionary = KINDS[kind]
		cover = k.cover
		rain = k.rain
		fog = k.fog
		haze = k.haze
		wind = k.wind
		wet = clampf(rain * 1.5, 0.0, 1.0)
		apply()


func set_hour(h: float) -> void:
	hour = fposmod(h, 24.0)
	apply()


func _next_kind() -> String:
	var table := {"clair": 5.0, "voile": 2.2, "couvert": 1.6, "pluie": 1.6, "orage": 0.5, "brouillard": 0.0}
	if hour > 4.5 and hour < 8.0:
		table["brouillard"] = 2.5
	if kind in ["pluie", "orage"]:
		table["couvert"] = 4.0
	if kind == "couvert":
		table["pluie"] = 4.0
		table["orage"] = 1.2
	table[kind] = 0.0
	var total := 0.0
	for k in table:
		total += table[k]
	var pick := randf() * total
	for k in table:
		pick -= table[k]
		if pick <= 0.0:
			return k
	return "clair"


func sun_height() -> float:
	return rad_to_deg(asin(sun_direction().y))


func sun_direction() -> Vector3:
	var a := PI * (hour - DAWN) / (DUSK - DAWN)
	var top := deg_to_rad(57.0)
	var e := top * sin(a) if hour > DAWN and hour < DUSK else -deg_to_rad(50.0) * sin(PI * fposmod(hour - DUSK, 24.0) / (24.0 - DUSK + DAWN))
	return Vector3(cos(a) * cos(e), sin(e), sin(a) * cos(e)).normalized()


## Met l'éclairage en accord avec l'heure et le temps.
func apply() -> void:
	var to_sun := sun_direction()
	var e := rad_to_deg(asin(to_sun.y))
	var day := smoothstep(-3.0, 15.0, e)
	var dusk := smoothstep(-9.0, -1.0, e) * (1.0 - smoothstep(7.0, 22.0, e))
	night = 1.0 - smoothstep(-8.0, 3.0, e)
	var env := world.environment
	var sun := world.sun
	var warm := Color(1.0, 0.44, 0.20).lerp(Color(1.0, 0.93, 0.82), smoothstep(1.0, 26.0, e))
	var night_angle := PI * fposmod(hour - DUSK, 24.0) / (24.0 - DUSK + DAWN)
	var to_moon := Vector3(cos(night_angle) * 0.75, 0.25 + 0.6 * sin(night_angle), 0.65).normalized()
	var moonlight := smoothstep(-5.0, -11.0, e)
	if e > -4.0:
		sun.light_color = warm
		sun.light_energy = 1.7 * smoothstep(-1.5, 15.0, e) * (1.0 - 0.94 * cover)
		sun.basis = Basis.looking_at(-to_sun if to_sun.y > 0.03 else -Vector3(to_sun.x, 0.03, to_sun.z).normalized(), Vector3.UP)
	else:
		sun.light_color = Color(0.58, 0.70, 1.0)
		sun.light_energy = 0.12 * moonlight * (1.0 - 0.8 * cover)
		sun.basis = Basis.looking_at(-to_moon, Vector3.UP)
	sun.visible = sun.light_energy > 0.004
	sun.shadow_opacity = 1.0 - 0.35 * cover

	var haze_day := Color(0.66, 0.73, 0.83).lerp(Color(0.52, 0.56, 0.60), cover)
	var haze_dusk := Color(0.42, 0.30, 0.27).lerp(Color(0.22, 0.23, 0.27), cover)
	var haze_night := Color(0.012, 0.018, 0.032)
	var tone := haze_night.lerp(haze_dusk, dusk).lerp(haze_day, day)
	env.fog_light_color = tone
	env.fog_density = fog
	env.fog_sun_scatter = 0.26 * dusk * (1.0 - cover)
	env.fog_aerial_perspective = lerpf(0.6, 0.1, night)      # la nuit, le lointain reste sombre
	env.fog_sky_affect = clampf((fog - 0.003) * 150.0, 0.0, 0.92)
	env.tonemap_exposure = film_exposure if film_exposure > 0.0 else lerpf(1.15, 1.75, night) + 0.22 * dusk * (1.0 - night)
	env.ambient_light_energy = lerpf(1.18, 1.9, night) * lerpf(1.0, 1.15, cover)
	env.ambient_light_color = Color(0.045, 0.060, 0.095)
	env.ambient_light_sky_contribution = lerpf(1.0, 0.35, night)
	env.adjustment_saturation = lerpf(1.12, 0.92, maxf(cover * 0.8, night * 0.4))
	_sky.set_shader_parameter("spin", atan2(to_sun.z, to_sun.x) - PHOTO_AZIMUTH)
	_sky.set_shader_parameter("sun_dir", to_sun)
	_sky.set_shader_parameter("moon_dir", to_moon)
	_sky.set_shader_parameter("sun_tint", Vector3(warm.r, warm.g, warm.b))
	_sky.set_shader_parameter("day", day)
	_sky.set_shader_parameter("dusk", dusk)
	_sky.set_shader_parameter("cover", cover)
	_sky.set_shader_parameter("haze", haze)
	_sky.set_shader_parameter("haze_color", Vector3(tone.r, tone.g, tone.b))
	# le sol éclairé renvoie sa lumière vers les murs, les bas de caisse et les visages à l'ombre
	var direct := sun.light_energy * maxf(sun.basis.z.y, 0.0)
	var from_sky := (Vector3(0.44, 0.52, 0.66) * day + Vector3(0.10, 0.08, 0.09) * dusk + Vector3(0.006, 0.009, 0.016)) * (1.0 - 0.3 * cover)
	var lit := Vector3(sun.light_color.r, sun.light_color.g, sun.light_color.b) * direct + from_sky
	_sky.set_shader_parameter("ground", lit * Vector3(0.215, 0.195, 0.155))

	var bright := lerpf(0.018, 1.0, day) + 0.22 * dusk
	var lamps_on := smoothstep(0.35, 0.6, maxf(night, cover * 0.45 + haze * 0.1))
	_glow_now = bright * (1.0 - 0.45 * cover) + 0.03 * lamps_on
	for i in _probes.size():
		_probes[i].intensity = 1.0 if _probes[i].interior else clampf(_glow_now / float(_seen[i]), 0.02, 1.4)
	var trees := Vector3(1, 1, 1) * bright * (1.0 - 0.42 * cover)
	trees *= Vector3(1, 1, 1).lerp(Vector3(1.25, 0.86, 0.66), dusk * (1.0 - cover)).lerp(Vector3(0.6, 0.8, 1.2), night)
	RenderingServer.global_shader_parameter_set("far_light", trees)
	# clarté du sol alentour : elle remonte sur les flancs des voitures et se reflète dans leur vernis
	var ground := sun.light_color * (sun.light_energy * maxf(sun.basis.z.y, 0.0) * 0.20) + tone * (0.10 + 0.16 * cover)
	RenderingServer.global_shader_parameter_set("ground_light", Vector3(ground.r, ground.g, ground.b) * (1.0 - 0.35 * wet))
	RenderingServer.global_shader_parameter_set("wetness", wet)
	RenderingServer.global_shader_parameter_set("wind", wind)
	RenderingServer.global_shader_parameter_set("rainfall", rain)
	GameWheel.wet = wet
	world.night = night
	world.rain = rain
	world.set_lamps(lamps_on, night)
	for l in _lights:
		l.light_energy = 16.0 * lamps_on
		l.light_specular = lerpf(0.5, 0.9, wet)      # le bitume mouillé étire le reflet des lampes
	_mood.beams.light(lamps_on)
	_mood.follow(self, dusk)
	_drop_mat.set_shader_parameter("tone", Vector3(0.62, 0.67, 0.72) * (0.10 + 0.9 * bright))
	_drop_mat.set_shader_parameter("amount", clampf(rain * 1.4, 0.0, 1.0))


## Les vraies lumières suivent la caméra : seuls les lampadaires proches éclairent.
func _place_lights(here: Vector3) -> void:
	if here.distance_to(_lamp_at) < 6.0:
		return
	_lamp_at = here
	var near: Array = []
	for lamp in _spots:
		var d: float = here.distance_to(lamp[0])
		if d < 130.0:
			near.append([d, lamp])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for i in LAMPS:
		var l: SpotLight3D = _lights[i]
		if i < near.size():
			l.position = near[i][1][0]
			l.spot_range = float(near[i][1][1]) * 1.3
			l.set_meta("used", true)
		else:
			l.set_meta("used", false)


## Reprend le reflet figé le plus proche quand la lumière a changé : la nuit, la rue mouillée montre les fenêtres et les
## lampadaires allumés. En « Équilibrée », seulement à l'arrêt : le calcul ne se sent pas.
func _renew_reflections(delta: float, here: Vector3) -> void:
	_probe_wait -= delta
	if _probe_wait > 0.0 or Graphics.level > Graphics.BALANCED or Graphics.level == Graphics.BALANCED and _speed.length() > 1.5:
		return
	_probe_wait = 1.5
	var best := -1
	var near := 90.0
	for i in _probes.size():
		var probe: ReflectionProbe = _probes[i]
		var d := here.distance_to(probe.global_position)
		if not probe.interior and probe.visible and d < near and absf(log(_glow_now / float(_seen[i]))) > 0.8:
			near = d
			best = i
	if best >= 0:
		_seen[best] = _glow_now
		_probes[best].position.y += 0.002 if fmod(_probes[best].position.y, 1.0) < 0.001 else -0.002
		_probes[best].intensity = 1.0


func _under_roof(here: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(here, here + Vector3(0, 14, 0), 1)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _process(delta: float) -> void:
	_mood.step()
	_drift = fposmod(_drift + delta * (0.00035 + 0.0016 * wind), 1.0)
	RenderingServer.global_shader_parameter_set("cloud_drift", _drift)
	if camera == null:
		return
	var here := camera.global_position
	_speed = _speed.lerp((here - _before) / maxf(delta, 0.001), minf(1.0, delta * 5.0)) if here.distance_to(_before) < 8.0 else Vector3.ZERO
	_before = here
	if running:
		hour = fposmod(hour + delta * (DAY_SPEED if hour > DAWN and hour < DUSK else NIGHT_SPEED), 24.0)
		_left -= delta
		if _left <= 0.0 and not led:
			choose(next)
			changed.emit(label())
	var goal: Dictionary = KINDS[kind]
	var k := delta / 34.0
	cover = move_toward(cover, goal.cover, k)
	haze = move_toward(haze, goal.haze, k)
	wind = move_toward(wind, goal.wind, k)
	fog = lerpf(fog, goal.fog, minf(1.0, delta * 0.07))
	# la pluie attend que le ciel soit couvert
	rain = move_toward(rain, goal.rain if cover > 0.8 else 0.0, k * 1.6)
	wet = move_toward(wet, clampf(rain * 1.5, 0.0, 1.0), delta * (0.020 if rain > 0.05 else 0.0055))
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0 if absf(cover - float(goal.cover)) > 0.01 or night > 0.02 and night < 0.98 else 2.5
		apply()
	_place_lights(here)
	_renew_reflections(delta, here)
	var on: bool = _lights[0].light_energy > 0.05
	for l in _lights:
		l.visible = on and l.get_meta("used", false)

	_roof_check -= delta
	if _roof_check <= 0.0:
		_roof_check = 0.25
		var now := 1.0 if (rain > 0.02 or wet > 0.25) and _under_roof(here + Vector3(0, 0.6, 0)) else 0.0
		if now != _roofed:
			_roofed = now
			_mood.beams.roofed(now)
	_drops.emitting = rain > 0.03 and _roofed < 0.5
	if _drops.emitting:
		_drops.amount_ratio = clampf(rain, 0.15, 1.0)
		_drops.global_position = here + _speed * 0.55 + Vector3(0, 5.5, 0)
		var spread := 15.0 + _speed.length() * 0.35
		(_drops.process_material as ParticleProcessMaterial).emission_box_extents = Vector3(spread, 4, spread)
	_storm(delta)


func _storm(delta: float) -> void:
	if kind != "orage" or rain < 0.6:
		if _bolt > 0.0:
			_bolt = 0.0
			_sky.set_shader_parameter("flash", 0.0)
		return
	_next_bolt -= delta
	if _next_bolt <= 0.0:
		_next_bolt = randf_range(9.0, 26.0)
		_bolt = 0.55
		var far := randf_range(0.6, 3.5)
		get_tree().create_timer(far).timeout.connect(func(): Son.play("tonnerre", -3.0 - far * 2.0, randf_range(0.85, 1.1), "Ambiance"))
	if _bolt > 0.0:
		_bolt -= delta
		var f := maxf(0.0, _bolt / 0.55) * (1.0 if fmod(_bolt, 0.17) > 0.06 else 0.25)
		_sky.set_shader_parameter("flash", f * 1.3)
		world.environment.ambient_light_energy = 1.3 + f * 3.0
