extends Node3D
## Le banc moteur de Marcel : le moteur du joueur posé sur son bâti. On l'y monte pièce par pièce, on l'y règle, on l'y fait hurler.
## show_engine() y pose un moteur ; tant que « busy » est faux, il dort et ne coûte presque rien.

const Rig := preload("res://scripts/motor/motor_rig.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
const Run := preload("res://scripts/motor/motor_run.gd")
const Dyno := preload("res://scripts/motor/motor_dyno.gd")
const Yard := preload("res://scripts/motor/motor_yard.gd")
const Sound := preload("res://scripts/motor/motor_sound.gd")

signal broke(slot: String)
signal popped(force: float)
signal blew_off(force: float)
signal pulled(dyno: Dyno)                # un passage au banc vient de finir

const PLACE := Vector3(-78.6, 0.045, 31.1)       # chez Marcel, entre la cabine de peinture et le grand établi
const FAR := 26.0                        # au-delà, on ne le dessine plus
const SHOWN := ["coupe", "face", "eclate"]       # vues où l'on ralentit le mouvement pour le comprendre
const EMPTY := {"code": "e7f", "parts": {}}

var rig: Rig
var sound: Sound
var b := {}                              # le moteur posé dessus ; vide : le banc attend
var run: Run
var dyno: Dyno
var busy := false                        # l'établi est ouvert
var gas := 0.0                           # pied du joueur
var mode := ""                           # vue en cours (voir Rig.view)
var by_hand := false                     # on tourne le vilebrequin à la main
var glow := 0.0                          # échappement qui rougit

var _slow := 0.0                         # angle montré au ralenti
var _lean := Vector2.ZERO                # bascule du moteur sous le couple : angle, vitesse
var _time := 0.0
var _look := 0.0
var _shown_glow := 0.0
var _flames: Array[MeshInstance3D] = []
var _burst := 0.0
var _flash: OmniLight3D
var _smoke: CPUParticles3D
var _smoke_ink: ShaderMaterial
var _lamps: Array[Light3D] = []
var _wreck := 0.0                        # secondes de fumée après la casse


func _init() -> void:
	name = "BancMoteur"


func _ready() -> void:
	var body := StaticBody3D.new()
	for box: Array in [[Vector3(0, 0.62, -0.35), Vector3(1.15, 1.24, 2.3)]]:
		var shape := CollisionShape3D.new()
		var solid := BoxShape3D.new()
		solid.size = box[1]
		shape.shape = solid
		shape.position = box[0]
		body.add_child(shape)
	add_child(body)
	rig = Rig.new()
	rig.position.y = -Rig.FLOOR
	add_child(rig)
	sound = Sound.new()
	sound.position.y = 0.9
	add_child(sound)
	_effects()
	show_engine(Yard.current())


## Pose ce moteur sur le banc (vide : le bâti seul).
func show_engine(build: Dictionary) -> void:
	halt()
	sound.quiet()
	b = build
	run = null
	glow = 0.0
	if b.is_empty():
		rig.show_build(EMPTY)
	else:
		run = Run.new(b)
		run.broke.connect(_on_broke)
		run.popped.connect(_on_popped)
		run.blew_off.connect(_on_blew_off)
		rig.show_build(b)
	rig.view(mode)
	_light_up(busy)


## Après un changement de pièce ou de réglage.
func refresh() -> void:
	if b.is_empty():
		return
	if not rig.show_build(b).is_empty():
		rig.view(mode)
		_light_up(busy)
	run.take(b)


func look(view: String) -> void:
	mode = view
	rig.view(view)


## Ouvre ou ferme l'établi : lampes de travail, moteur vivant ou endormi.
func wake(on: bool) -> void:
	busy = on
	if not on:
		halt()
		look("")
	_light_up(on)
	for l in _lamps:
		l.visible = on
	rig.visible = true


func halt() -> void:
	gas = 0.0
	dyno = null
	if run != null:
		run.stop()
		run.gas = 0.0
		run.load_nm = 0.0
		run.load_inertia = 0.0


func turning() -> bool:
	return run != null and (run.on or run.starting > 0.0)


## Démarre. Renvoie ce qui l'en empêche, ou rien.
func start_engine() -> String:
	if run == null:
		return "Il n'y a pas de moteur sur le banc."
	run.take(b)
	var why := run.why_not()
	if why == "":
		run.start()
	return why


## Lance un passage au banc, pied au plancher.
func pull() -> void:
	if run != null and run.on and dyno == null:
		dyno = Dyno.new(run)
		dyno.begin()


func _process(delta: float) -> void:
	_time += delta
	_look -= delta
	if _look <= 0.0:                         # de loin, ou dos tourné : rien à dessiner
		_look = 0.4
		var cam := get_viewport().get_camera_3d()
		rig.visible = busy or (cam != null and cam.global_position.distance_to(global_position) < FAR)
	if run == null:
		return
	if busy or turning() or run.rpm > 1.0:
		_tick(delta)
		_animate(delta)
		sound.follow(run, b, delta)
	_fade(delta)


func _tick(delta: float) -> void:
	var steps := clampi(ceili(delta * 140.0), 1, 10)
	var h := minf(delta, 0.07) / steps
	for i in steps:
		if dyno != null:
			dyno.tick(h)
			if dyno.stage in ["fini", "casse"]:
				var done := dyno
				dyno = null
				gas = 0.0
				pulled.emit(done)
		else:
			run.gas = move_toward(run.gas, gas, h * (7.0 if gas > run.gas else 10.0))
		run.tick(h)


func _animate(delta: float) -> void:
	# de près ou en coupe, on montre le mouvement au ralenti : à 6 000 tours, l'œil ne voit plus rien
	if mode in SHOWN:
		var pace := clampf(run.rpm / 700.0, 0.0, 1.0) * 1.1 if run.rpm > 1.0 else (0.45 if by_hand and Build.has(b, "vilebrequin") else 0.0)
		_slow = fmod(_slow + pace * TAU * delta, 720.0 * TAU)
		rig.turn(_slow)
	elif run.rpm > 0.5:
		rig.turn(run.spin)
		_slow = run.spin
	rig.live(delta, run.rpm if not mode in SHOWN else minf(run.rpm, 500.0), run.gas, run.puff, run.on and run.water > 88.0)
	# le couple fait basculer le bloc sur ses silentblocs, et il tremble au ralenti
	var push := clampf((float(run.now.get("nm", 0.0)) - run.load_nm * 0.2) / 900.0, -0.5, 1.2) if run.on else 0.0
	if run.starting > 0.0:
		push = 0.10 * sin(_time * 46.0)
	_lean.y += ((push * 0.020 - _lean.x) * 520.0 - _lean.y * 17.0) * delta
	_lean.x = clampf(_lean.x + _lean.y * delta, -0.05, 0.05)
	var idle := float(run.e["idle"])
	var rough := (0.0005 + 0.0011 * float(run.e["cam"])) * clampf(1.6 - run.rpm / maxf(1.0, idle * 1.6), 0.0, 1.0) + 0.00016 * clampf(run.rpm / 4000.0, 0.0, 2.0)
	if not turning():
		rough = 0.0
	var beat := run.rpm / 60.0 * TAU * 0.5
	var where := Transform3D(Basis(Vector3.BACK, _lean.x), Vector3(sin(_time * beat) * rough, sin(_time * beat * 1.9 + 1.0) * rough * 0.7, 0))
	rig.transform = Transform3D(Basis.IDENTITY, Vector3(0, -Rig.FLOOR, 0)) * where
	if rig.groups.has("banc"):
		(rig.groups["banc"] as Node3D).transform = where.affine_inverse()
	# le collecteur et le turbo rougissent en charge
	var hot := 0.0
	if run.on:
		hot = clampf((float(run.now.get("egt", 0.0)) - 720.0) / 300.0, 0.0, 1.0) * clampf((run.gas - 0.55) * 2.6, 0.0, 1.0)
	glow = move_toward(glow, hot, delta * (0.17 if hot > glow else 0.05))
	if absf(glow - _shown_glow) > 0.01:
		_shown_glow = glow
		rig.heat_up(glow)


# --- Flammes, fumée, lampes ----------------------------------------------------------------------------------

func _effects() -> void:
	var ink := ShaderMaterial.new()
	ink.shader = load("res://shaders/flamme_echappement.gdshader")
	ink.render_priority = 2
	for i in 2:
		var quad := QuadMesh.new()
		quad.size = Vector2(1, 1)
		quad.center_offset = Vector3(0, 0.5, 0)
		quad.material = ink
		var n := MeshInstance3D.new()
		n.mesh = quad
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.custom_aabb = AABB(Vector3(-1, -0.2, -1), Vector3(2, 1.4, 2))
		n.visible = false
		n.layers = 2
		add_child(n)
		_flames.append(n)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.62, 0.26)
	_flash.omni_range = 4.0
	_flash.light_energy = 0.0
	_flash.visible = false
	add_child(_flash)
	_smoke = CPUParticles3D.new()
	var puff := QuadMesh.new()
	_smoke_ink = ShaderMaterial.new()
	_smoke_ink.shader = load("res://shaders/feu_fumee.gdshader")
	for key: Array in [["six_a", "feu_fumee_a.png"], ["six_b", "feu_fumee_b.png"]]:
		_smoke_ink.set_shader_parameter(key[0], load("res://assets/textures/" + key[1]))
	_smoke_ink.render_priority = 1
	puff.material = _smoke_ink
	_smoke.mesh = puff
	_smoke.amount = 26
	_smoke.lifetime = 3.2
	_smoke.lifetime_randomness = 0.25
	_smoke.local_coords = false
	_smoke.emitting = false
	Puffs.asleep(_smoke)
	_smoke.draw_order = CPUParticles3D.DRAW_ORDER_INDEX
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_smoke.direction = Vector3.UP
	_smoke.spread = 16.0
	_smoke.gravity = Vector3(0, 0.5, 0)
	_smoke.angle_min = -26.0
	_smoke.angle_max = 26.0
	_smoke.anim_offset_max = 1.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.25), 0.0, 1.7)
	grow.add_point(Vector2(1.0, 1.0), 0.45, 0.0)
	_smoke.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.08, 0.45, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)])
	_smoke.color_ramp = fade
	_smoke.layers = 2
	_smoke.custom_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 7, 8))
	add_child(_smoke)
	var key_light := SpotLight3D.new()
	key_light.light_color = Color(1.0, 0.95, 0.87)
	key_light.light_energy = 11.0
	key_light.spot_range = 6.5
	key_light.spot_angle = 38.0
	key_light.spot_angle_attenuation = 1.4
	key_light.shadow_enabled = true
	key_light.shadow_blur = 1.6
	key_light.light_size = 0.06
	key_light.look_at_from_position(Vector3(1.7, 3.0, 2.1), Vector3(0, 0.85, 0.05), Vector3.UP)
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.78, 0.88, 1.0)
	fill.light_energy = 1.3
	fill.omni_range = 5.5
	fill.position = Vector3(-2.1, 1.9, 1.3)
	var rear := OmniLight3D.new()
	rear.light_color = Color(1.0, 0.97, 0.92)
	rear.light_energy = 0.9
	rear.omni_range = 5.0
	rear.position = Vector3(0.5, 2.3, -2.2)
	for l: Light3D in [key_light, fill, rear]:
		l.visible = false
		add_child(l)
		_lamps.append(l)


## Hors de l'établi, ses pièces ne portent pas d'ombre : le soleil n'entre pas jusque-là.
func _light_up(on: bool) -> void:
	for slot: String in rig.groups:
		for n in rig.pieces(slot):
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _on_blew_off(force: float) -> void:
	blew_off.emit(force)
	sound.blow(force, float(run.e["flutter"]) > 0.0)


func _on_popped(force: float) -> void:
	popped.emit(force)
	sound.pop(force)
	if not rig.visible:
		return
	var ends := rig.exhausts()
	if ends.is_empty():
		return
	_burst = maxf(_burst, clampf(force * (1.35 if float(run.e["muffle"]) < 0.3 else 0.55), 0.12, 1.3))
	for i in _flames.size():
		var n := _flames[i]
		n.visible = i < ends.size()
		if not n.visible:
			continue
		var long := _burst * randf_range(0.42, 0.85)
		var at := rig.transform * (ends[i][0] as Vector3)
		n.transform = Rig.upright(at, ends[i][1]) * Transform3D(Basis.from_scale(Vector3(0.10 + 0.14 * _burst, long, 1.0)), Vector3.ZERO)
		n.set_instance_shader_parameter("seed", randf())
		_flash.position = at + (ends[i][1] as Vector3) * long * 0.5 + Vector3(0, 0.05, 0)
	_flash.visible = true


func _on_broke(slot: String) -> void:
	dyno = null
	gas = 0.0
	_wreck = 7.0
	_lean.y += 1.4
	var steam := slot in ["joint", "bloc"]
	_smoke_ink.set_shader_parameter("milk", 1.0 if steam else 0.0)
	_smoke_ink.set_shader_parameter("soot", Color(0.80, 0.81, 0.83) if steam else Color(0.16, 0.155, 0.15))
	_smoke.position = rig.position + rig.middle()
	_smoke.emission_sphere_radius = 0.14
	_smoke.initial_velocity_min = 0.5
	_smoke.initial_velocity_max = 1.3
	_smoke.scale_amount_min = 0.7
	_smoke.scale_amount_max = 1.5
	_smoke.emitting = true
	broke.emit(slot)


func _fade(delta: float) -> void:
	if _burst > 0.0:
		_burst = maxf(0.0, _burst - delta * 9.0)
		var bright := minf(1.0, _burst * 1.6)
		for n in _flames:
			if n.visible:
				n.set_instance_shader_parameter("force", bright)
				n.visible = _burst > 0.0
		_flash.light_energy = bright * 5.0
		_flash.visible = _burst > 0.0
	if _wreck > 0.0:
		_wreck -= delta
		if _wreck <= 0.0:
			_smoke.emitting = false
	elif run != null and run.on and run.e["oil"]:       # un diesel mal réglé crache noir
		var thick := clampf((1.30 - float(run.now.get("lam", 2.0))) * 3.0, 0.0, 1.0) * run.gas
		var ends := rig.exhausts()
		if thick > 0.12 and not ends.is_empty():
			_smoke_ink.set_shader_parameter("milk", 0.0)
			_smoke_ink.set_shader_parameter("soot", Color(0.035, 0.034, 0.033))
			_smoke.position = rig.transform * (ends[0][0] as Vector3)
			_smoke.emission_sphere_radius = 0.03
			_smoke.initial_velocity_min = 0.8
			_smoke.initial_velocity_max = 1.6 + thick
			_smoke.scale_amount_min = 0.35
			_smoke.scale_amount_max = 0.5 + 0.8 * thick
		_smoke.emitting = thick > 0.12
	elif _smoke.emitting:
		_smoke.emitting = false
