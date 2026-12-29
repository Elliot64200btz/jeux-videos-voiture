class_name GameCar
extends Vehicle
## Voiture du jeu : modèle 3D (CarModel), physique (module GEVP) réglée selon l'état des pièces,
## dégâts aux chocs, surchauffe, phares, fumées et sons.

signal impact(kind: String, strength: float)
signal part_lost(slot: String, part: Dictionary, body: RigidBody3D)
signal tire_burst(wheel: int)
signal struck(at: Vector3, push: Vector3, strength: float, lost: Array)

const Fit := preload("res://scripts/motor/motor_fit.gd")
const Gearbox := preload("res://scripts/car/gearbox.gd")
const SPRING := 0.21
const SAG := 0.55
## Tôles qui peuvent s'arracher dans un gros choc.
const LOOSE := ["bumper_f", "bumper_r", "hood", "fender_l", "fender_r", "door_l", "door_r", "door_rl", "door_rr", "trunk", "spoiler"]
## Couche de ce que cet ordinateur fait bouger lui-même : les voitures des amis ne butent que là-dessus.
const LOCAL := 16

var car_id := "citadine"
var info := {}
var slots := {}
var look := {}
var impacts: Array = []
var is_player := false
var controlled := false
var engine_running := false
var damage_enabled := true
var lights_on := false
var temperature := 72.0
var fuel := 40.0
var motor := {}                          # fiche du moteur construit à l'établi (voir motor/motor_fit.gd) ; vide : moteur simple
var harm := 0.0                          # moteur construit poussé au-delà de ce que tiennent ses pièces : à 1, il casse
var _spool := 0.0                        # turbo du moteur construit, de 0 (vide) à 1 (à sa pression)
var use_fuel := false
var thirst := 1.0
## Effets passagers des épreuves : pneus usés ou crevés, moteur affaibli.
var fade := 1.0:
	set(value):
		if absf(value - fade) > 0.001 or value == 1.0:
			fade = value
			_deflate()
var flat := 0.0:                         # pneu avant crevé : 1 à gauche, -1 à droite
	set(value):
		flat = value
		_deflate()
var power_scale := 1.0
var hood_target := 0.0:
	set(value):
		hood_target = value
		if model != null:
			model.opening["hood"] = 1.0 if value > 0.1 else 0.0

var model: CarModel
var nodes: Dictionary:
	get:
		return model.nodes
var audio: EngineAudio

var _hubs: Array = []
var _wheels: Array = []
var _leans: Array = []                   # roues tordues par un choc
var _sparks: CPUParticles3D
static var _spark_ink: ShaderMaterial
var _rubbing := 0.0
var _swayed := Vector3.ZERO
var _velocities: Array = []
var _damage_cooldown := 0.0
var _peak := Vector3.ZERO                # choc en cours : sa plus forte variation de vitesse
var _peak_ticks := 0
var _spins: Array[Vector3] = []
var _closing := Vector3.ZERO             # vitesse du point de contact juste avant le choc
var _stability_timer := 0.0
var _heat_factor := 1.0
const FOG_GLOW := 0.5                    # part des phares que la brume renvoie : plus fort, une voiture en face fait un mur blanc sous la pluie
var _spots: Array = []
var _tire_smoke: Array = []
var stubborn := 0                          # essais ratés avant que le moteur parte
var _steam: CPUParticles3D
var _contact := Vector3.ZERO
var _contact_box := Vector3.ZERO         # demi-étendue de la zone touchée
var _contact_push := 0.0
var _contact_normal := Vector3.UP        # perpendiculaire à la surface touchée
var _leaking := 0.0                      # radiateur percé : vapeur pendant quelques secondes
var _puddle: Decal
var _contact_age := 1.0
var _boxes := {}
var _engine_brake := 15.0
var manual_gearbox := false
var aid := 1.0                           # aides à la conduite : 1 complètes, 0 aucune
var free_slide := false                  # épreuve de drift : aucune aide à la stabilité
var follower: CarFollower                # voiture d'un ami : elle rejoue ici ce que la sienne fait chez lui
var jumps := 0                           # remises en place depuis le début
var horning := false
var _starting := 0.0
var _blink_turned := false
var _blink_lit := false
var wear := EngineWear.new()             # réglages, chaleur, usure et fuites du moteur
var blaze := Blaze.new()                 # incendie
var burns := false                       # adversaire de la survie ou de l'arène : un gros choc peut l'enflammer
var _ping: AudioStreamPlayer3D           # cliquetis d'un moteur mal réglé


## A appeler avant add_child. "appearance" : paint, rim, seat, tint, rust, dirt, alignment…
func configure(id: String, car_slots: Dictionary, appearance: Dictionary, dents := []) -> void:
	car_id = id
	info = Data.CARS[id]
	slots = car_slots
	look = appearance
	impacts = dents


func _ready() -> void:
	add_to_group("roulants")
	set_solid(true)
	can_sleep = false
	if follower != null:
		gravity_scale = 0.0
		damage_enabled = false
	contact_monitor = true
	var steel := PhysicsMaterial.new()                 # tôle sur bitume ou sur béton : elle glisse longtemps
	steel.friction = 0.42
	physics_material_override = steel
	max_contacts_reported = 6
	# La résistance de l'air est déjà calculée : pas d'amortissement général en plus
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	model = CarModel.new()
	add_child(model)
	add_child(Graphics.under_shadow(float(info["width"]), float(info["half_length"]) * 2.0))
	model.sharp = follower == null
	model.setup(car_id, slots, look, impacts)
	_build_wheels()
	_build_collision()
	_build_effects()
	audio = EngineAudio.new()
	audio.family = info.get("sound", "petit4")
	audio.position = Vector3(0, 0.45, -0.3)
	add_child(audio)
	_tune()
	super._ready()
	_after_tune()
	_reset_memory()
	refresh_parts()
	wear.caught.connect(func(why: String) -> void: blaze.ignite(self, why))


## Une voiture d'ami traverse le décor sans buter (c'est chez lui que ça se décide) ; elle devient un fantôme
## le temps de se séparer de celle sur laquelle elle vient d'apparaître.
func set_solid(on: bool) -> void:
	collision_layer = (2 if follower != null else 2 | LOCAL) if on else 0
	collision_mask = (LOCAL if follower != null else 1 | 2) if on else 0


## Fantôme : elle roule encore, mais plus aucune voiture ne la touche (elle a fini, les autres courent toujours).
func set_ghost(on: bool) -> void:
	set_solid(true)
	if on:
		collision_layer = 0
		collision_mask = 1


## Un autre ordinateur la conduisait ; à partir de maintenant, c'est celui-ci.
func take_over() -> void:
	if follower == null:
		return
	follower = null
	gravity_scale = 1.0
	damage_enabled = true
	horning = false
	fade = 1.0
	flat = 0.0
	temperature = 85.0
	engine_running = true
	current_gear = 2 if speed > 8.0 else 1
	set_solid(true)
	retune()
	_reset_memory()


# --- Construction ---------------------------------------------------------------

## Voiture d'un ami ou d'un adversaire : complète de près, allégée plus tôt en s'éloignant.
func lighten() -> void:
	model.lighten(0.78, 0.7, _leans, false)


func _build_wheels() -> void:
	var made: Array = []
	for pos in model.wheel_positions():
		var side := signf(pos.x)
		var wheel := GameWheel.new()
		wheel.position = pos + Vector3(0, float(info["tire_radius"]) + SPRING * (1.0 - SAG), 0)
		wheel.collision_mask = 1
		var lean := Node3D.new()
		wheel.add_child(lean)
		_leans.append(lean)
		var pivot := Node3D.new()
		lean.add_child(pivot)
		wheel.wheel_node = pivot
		var hub := Node3D.new()
		lean.add_child(hub)
		var mesh := model.make_wheel(side, made.size())
		pivot.add_child(mesh)
		hub.add_child(model.make_caliper(side))
		_wheels.append(mesh)
		_hubs.append([hub, pivot])
		add_child(wheel)
		made.append(wheel)
	front_left_wheel = made[0]
	front_right_wheel = made[1]
	rear_left_wheel = made[2]
	rear_right_wheel = made[3]


## Deux boîtes : la caisse, puis l'habitacle (pour les tonneaux).
func _build_collision() -> void:
	var box: Vector3 = info["box"]
	var cowl: float = info["cowl"][1]
	var roof: float = float(info["height"]) - float(info["belt"])
	for entry in [[box, Vector3(0, 0.27 + box.y * 0.5, 0)],
			[Vector3(box.x * 0.74, roof, box.z * 0.40), Vector3(0, float(info["belt"]) + roof * 0.5 - 0.02, cowl + box.z * 0.30)]]:
		var shape := BoxShape3D.new()
		shape.size = entry[0]
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = entry[1]
		add_child(cs)


func _smoke(color: Color, scale_end: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.55, 0.55)
	mesh.material = Graphics.smoke_material()
	p.mesh = mesh
	p.amount = 26
	p.lifetime = 1.5
	p.local_coords = false
	p.emitting = false
	Puffs.asleep(p)
	p.direction = Vector3.UP
	p.spread = 38.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.1
	p.gravity = Vector3(0, 0.5, 0)
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -40.0
	p.angular_velocity_max = 40.0
	p.anim_offset_max = 1.0                  # chaque bouffée prend une volute au hasard
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.5 * scale_end
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.30))
	curve.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.18, 1.0])
	grad.colors = PackedColorArray([Color(color, 0.0), color, Color(color, 0.0)])
	p.color_ramp = grad
	p.layers = 2
	return p


func _build_effects() -> void:
	var hl: Vector3 = info["headlight"]
	for side in [-1.0, 1.0]:
		var spot := SpotLight3D.new()
		# un peu plus haut que le vrai phare : le bitume renvoie mieux la lumière rasante en réalité
		spot.position = Vector3(side * hl.x, hl.y + 0.55, hl.z - 0.12)
		spot.rotation = Vector3(deg_to_rad(-4.5), deg_to_rad(-side * 2.5), 0)
		spot.spot_range = 62.0
		spot.spot_angle = 32.0
		spot.spot_angle_attenuation = 0.9
		spot.spot_attenuation = 0.85
		spot.light_color = Color(1.0, 0.91, 0.75)
		spot.light_energy = 26.0
		spot.light_specular = 0.4
		spot.light_volumetric_fog_energy = FOG_GLOW
		spot.shadow_enabled = false
		spot.distance_fade_enabled = true
		spot.distance_fade_begin = 90.0
		spot.distance_fade_length = 20.0
		spot.visible = false
		add_child(spot)
		_spots.append(spot)
	var track: float = info["track"]
	var rear: float = float(info["wheelbase"]) - float(info["front_axle"])
	for side in [-1.0, 1.0]:
		var p := TireSmoke.new()
		p.position = Vector3(side * track / 2, 0.10, rear)
		add_child(p)
		_tire_smoke.append(p)
	_steam = _smoke(Color(0.92, 0.92, 0.94, 0.5), 1.3)
	_steam.position = Vector3(0, 0.9, float(info["nose_z"]) * 0.75)
	add_child(_steam)
	_sparks = _spark_shower()
	add_child(_sparks)


## Gerbe d'étincelles quand la tôle racle un mur.
func _spark_shower() -> CPUParticles3D:
	if _spark_ink == null:                       # un trait dans le sens de sa course, qui passe du blanc à l'orange puis au rouge
		_spark_ink = ShaderMaterial.new()
		_spark_ink.shader = load("res://shaders/feu_etincelle.gdshader")
		_spark_ink.set_shader_parameter("thickness", 0.0032)
		_spark_ink.set_shader_parameter("trail", 0.17)
		_spark_ink.render_priority = 2
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.material = _spark_ink
	p.mesh = quad
	p.amount = 72
	p.lifetime = 0.55
	p.lifetime_randomness = 0.6
	p.local_coords = false
	p.emitting = false
	Puffs.asleep(p)
	p.particle_flag_align_y = true
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.05
	p.spread = 24.0
	p.gravity = Vector3(0, -9.8, 0)
	p.damping_min = 0.5
	p.damping_max = 2.5
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.25
	var cooling := Gradient.new()
	cooling.offsets = PackedFloat32Array([0.0, 0.12, 0.5, 1.0])
	cooling.colors = PackedColorArray([Color(14.0, 10.5, 6.0), Color(12.0, 6.6, 2.0), Color(7.0, 2.2, 0.35), Color(1.6, 0.14, 0.01, 0.0)])
	p.color_ramp = cooling
	p.layers = 2
	p.custom_aabb = AABB(Vector3(-14, -4, -14), Vector3(28, 9, 28))
	return p


# --- Réglages selon les pièces ----------------------------------------------------

func cond(slot: String) -> float:
	var p = slots.get(slot)
	return 0.0 if p == null else float(p["cond"])


func has_part(slot: String) -> bool:
	return slots.get(slot) != null


func is_sport(slot: String) -> bool:
	var p = slots.get(slot)
	return p != null and p["tier"] == "sport"


## Courbe de couple tirée de la fiche : couple maxi à son régime, puis puissance maxi à la sienne.
func _curve(boosted: bool) -> Curve:
	var limit := EngineWear.rev_limit(info, look)
	var peak: float = float(info["torque_rpm"]) / limit
	var top: float = float(info["power_rpm"]) / limit
	var at_top: float = float(info["power"]) * 735.5 / (float(info["power_rpm"]) * TAU / 60.0) / float(info["torque"])
	if top > 0.99:                         # limiteur baissé : la puissance maximale n'est plus atteinte
		at_top = lerpf(1.0, at_top, (0.99 - peak) / (top - peak))
		top = 0.99
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.42 if boosted else 0.58))
	c.add_point(Vector2(peak * 0.45, 0.60 if boosted else 0.84))
	c.add_point(Vector2(peak * 0.78, 0.94 if boosted else 0.97))
	c.add_point(Vector2(peak, 1.0))
	c.add_point(Vector2(lerpf(peak, top, 0.55), lerpf(1.0, at_top, 0.55) + (0.075 if boosted else 0.03)))
	c.add_point(Vector2(top, at_top))
	c.add_point(Vector2(1.0, at_top * (0.80 if top < 0.99 else 1.0)))
	return c


## Puissance relative du moteur en fonction des pièces (1.0 = comme neuve).
func engine_factor() -> float:
	if not Fit.built(slots).is_empty():
		return Fit.sheet(slots)["ch"] / float(info["power"])
	var f := 0.7 + 0.3 * cond("engine")
	if is_sport("engine"):
		f *= 1.18
	f *= 0.95 + 0.05 * cond("air_filter") if has_part("air_filter") else 0.98
	if is_sport("air_filter"):
		f *= 1.04
	f *= 0.96 + 0.04 * cond("exhaust") if has_part("exhaust") else 0.94
	if is_sport("exhaust"):
		f *= 1.05
	f *= 0.86 + 0.14 * cond("spark_plugs") if has_part("spark_plugs") else 0.3
	if is_sport("spark_plugs"):
		f *= 1.02
	if info.get("factory_turbo", false):
		f *= 0.62 + 0.38 * cond("turbo") if has_part("turbo") else 0.60
		if is_sport("turbo"):
			f *= 1.18
	elif has_part("turbo"):
		f *= 1.0 + 0.35 * cond("turbo")
	return f * EngineWear.power(look, has_part("turbo"))


## Adhérence sur route sèche, en g : pneu lisse, pneu de série des années 90, pneu sport.
func grip_value() -> float:
	var t := cond("tires")
	return (0.95 + 0.12 * t if is_sport("tires") else 0.70 + 0.17 * t) * float(info.get("grip", 1.0))


func _tune() -> void:
	vehicle_mass = float(info["mass"]) + 75.0
	front_torque_split = info["front_split"]
	front_weight_distribution = info["front_weight"]
	coefficient_of_drag = info["drag"] + (0.0 if has_part("bumper_f") else 0.04) + (0.0 if has_part("hood") else 0.05)
	frontal_area = info["area"]
	front_tire_radius = float(info["tire_radius"]) - model.tire_sag()
	rear_tire_radius = front_tire_radius
	front_tire_width = info["tire_width"]
	rear_tire_width = info["tire_width"]
	front_wheel_mass = 15.0
	rear_wheel_mass = 15.0

	var ratios: Array[float] = []
	for g in info["gears"]:
		ratios.append(float(g))
	gear_ratios = ratios.slice(0, Gearbox.LEFT) if Gearbox.cond(look) <= 0.0 else ratios
	final_drive = info["final"]
	reverse_ratio = 3.4
	shift_time = Gearbox.shift_time(look)
	idle_rpm = info["idle"]
	max_rpm = EngineWear.rev_limit(info, look)
	clutch_out_rpm = idle_rpm + 300.0
	motor_moment = 0.07 + float(info["torque"]) / 2600.0
	motor_drag = 0.0
	_engine_brake = float(info["torque"]) * 0.21
	# 10 % se perdent dans la boîte et la transmission
	max_torque = float(info["torque"]) * engine_factor() * _heat_factor * 0.90
	torque_curve = _curve(info.get("factory_turbo", false) or has_part("turbo"))
	motor = Fit.sheet(slots)
	if not motor.is_empty():
		_tune_built()

	var tire := cond("tires")
	var road := grip_value()
	for w: GameWheel in [front_left_wheel, front_right_wheel, rear_left_wheel, rear_right_wheel]:
		var knobbly := 0.9 + 0.1 * tire
		w.grip = {"Road": road, "Dirt": 0.62 * knobbly, "Grass": 0.44 * knobbly}
		w.slide = 0.84 if is_sport("tires") else 0.80
		w.peak_angle = 0.120 if is_sport("tires") else 0.140
	# valeurs demandées par le module, la vraie adhérence est dans GameWheel
	coefficient_of_friction = {"Road": 1.0, "Dirt": 0.7, "Grass": 0.5}
	rolling_resistance = {"Road": 1.0, "Dirt": 2.4, "Grass": 5.0}

	var susp := cond("suspension")
	var sport := is_sport("suspension")
	var damping := 0.38 + 0.22 * susp if sport else 0.10 + 0.24 * susp
	front_damping_ratio = damping
	rear_damping_ratio = damping
	var travel := 0.150 if sport else SPRING
	front_spring_length = travel
	rear_spring_length = travel
	front_resting_ratio = 0.50 if sport else SAG
	rear_resting_ratio = 0.50 if sport else SAG
	front_arb_ratio = 0.42 if sport else 0.30
	rear_arb_ratio = 0.42 if sport else 0.24
	# centre de gravité vers 0,52 m du sol
	center_of_gravity_height_offset = (0.49 if sport else 0.52) - float(info["tire_radius"]) - SPRING * (1.0 - SAG)
	inertia_multiplier = 1.15

	steering_slip_assist = 0.17
	countersteer_assist = 0.80
	max_steering_angle = deg_to_rad(36.0)
	steering_speed = 4.2
	countersteer_speed = 10.0
	stability_yaw_strength = 1.6
	traction_control_max_slip = -1.0
	front_abs_spin_difference_threshold = 1000.0
	rear_abs_spin_difference_threshold = 1000.0
	front_locking_differential_engage_torque = 1.0e9
	rear_locking_differential_engage_torque = 350.0
	# report de charge au freinage : l'avant fait l'essentiel du travail
	front_brake_bias = clampf(float(info["front_weight"]) + 0.52 * 0.85 / float(info["wheelbase"]) + 0.015, 0.6, 0.85)


## La boîte vient de casser en roulant : les grands rapports ont disparu.
func lose_gears() -> void:
	gear_ratios = gear_ratios.slice(0, Gearbox.LEFT)
	if is_shifting and requested_gear > Gearbox.LEFT:
		requested_gear = Gearbox.LEFT
	current_gear = mini(current_gear, Gearbox.LEFT)
	audio.crash(6.0)


## Le moteur construit à l'établi remplace la fiche de la voiture : sa courbe, son régime, son poids, son inertie.
func _tune_built() -> void:
	var usual := Fit.Specs.spec(Fit.Specs.OF_CAR[car_id])
	vehicle_mass += float(motor["mass"]) - float(usual["mass"])
	idle_rpm = motor["idle"]
	max_rpm = motor["limit"]
	clutch_out_rpm = idle_rpm + 300.0
	motor_moment = (0.07 + float(motor["litres"]) * 0.033) * clampf(motor["spin"], 0.4, 1.5)
	_engine_brake = float(motor["litres"]) * 18.0
	max_torque = float(motor["nm"]) * _heat_factor * 0.90
	torque_curve = motor["curve"]


## Le turbo met un moment à se lancer : d'ici là, le moteur n'a que sa force sans lui.
func _boost(delta: float) -> float:
	var turbo: Dictionary = motor["e"]["turbo"]
	var goal := clampf((throttle_amount - 0.2) * 1.6, 0.0, 1.0)
	var slow := float(turbo["lag"]) * (2.1 - 1.4 * clampf(motor_rpm / float(motor["e"]["tune"]), 0.0, 1.0)) if goal > _spool else 0.18
	_spool += (goal - _spool) * (1.0 - exp(-delta / maxf(0.02, slow)))
	return lerpf(Fit.at(motor, "thin", motor_rpm), 1.0, _spool)


func calculate_brake_force() -> void:
	var b := cond("brakes")
	var g := 1.05 + 0.25 * b if is_sport("brakes") else 0.45 + 0.62 * b
	max_brake_force = vehicle_mass * 9.81 * g * average_drive_wheel_radius
	max_handbrake_force = vehicle_mass * 9.81 * 0.95 * average_drive_wheel_radius / (1.0 - front_brake_bias)


## Moteur : couple selon le régime et l'accélérateur, frein moteur pied levé.
func process_motor(delta: float) -> void:
	var lifted := 1.0 - throttle_amount
	var friction := _engine_brake * (0.30 + 0.70 * motor_rpm / max_rpm) * lifted
	torque_output = get_torque_at_rpm(motor_rpm) * throttle_amount * (_boost(delta) if motor.get("turbo", false) else 1.0) - friction
	motor_is_redline = motor_rpm > max_rpm * 1.03 or speed * 3.6 > float(info.get("limiter", 999.0))
	if motor_is_redline:
		torque_output = -friction - _engine_brake
	torque_output *= (1.0 - _ease_off()) * power_scale * wear.stumble()
	if motor_rpm <= idle_rpm + 1.0 and torque_output < 0.0:
		torque_output = 0.0
	motor_rpm = maxf(motor_rpm + ANGULAR_VELOCITY_TO_RPM * delta * torque_output / motor_moment, idle_rpm)
	_slip_clutch()


## Un bon conducteur dose l'accélérateur quand les roues patinent, et lève le pied si l'arrière décroche.
## Le frein à main coupe cette aide : c'est le geste qui lance un drift.
func _ease_off() -> float:
	if throttle_amount < 0.05 or aid <= 0.0 or free_slide or _stability_timer > 0.0 or handbrake_input > 0.1:
		return 0.0
	var ahead := absf(local_velocity.z)
	var spinning := 0.0
	for w in drive_wheels:
		spinning = maxf(spinning, (absf(w.spin * w.tire_radius) - ahead) / maxf(ahead, 4.0))
	var ease := 0.85 * smoothstep(0.10, 0.40, spinning)
	if front_torque_split < 0.7 and speed > 1.5:
		var slide := absf(local_velocity.x) / maxf(ahead, 3.0)
		ease = maxf(ease, 0.92 * smoothstep(0.09, 0.24, slide))
	return ease * aid


## Démarrage : l'embrayage patine jusqu'à ce que les roues suivent le moteur, comme un vrai conducteur.
func _slip_clutch() -> void:
	need_clutch = false
	if is_shifting or current_gear == 0:
		return
	var launch := lerpf(idle_rpm + 550.0, max_rpm * 0.56, throttle_amount)
	var gearbox_rpm := absf(get_drivetrain_spin() * get_gear_ratio(current_gear)) * ANGULAR_VELOCITY_TO_RPM
	if gearbox_rpm < launch:
		var bite := clampf((motor_rpm - idle_rpm - 80.0) / (launch - idle_rpm), 0.0, 1.0)
		clutch_amount = maxf(clutch_amount, 1.0 - bite)


## Passage des vitesses : tôt quand on roule tranquillement, à la zone rouge pied au plancher.
func process_transmission() -> void:
	if is_shifting:
		if delta_time > complete_shift_delta_time:
			complete_shift()
		return
	var settled := delta_time - last_shift_delta_time > shift_time + 0.25
	if absi(current_gear) <= 1 and brake_input > 0.6 and not manual_gearbox:
		if current_gear != -1 and (speed < 1.0 or local_velocity.z > 0.0) and settled:
			shift(-1)
		elif current_gear == -1 and (speed < 1.0 or local_velocity.z < 0.0) and settled:
			shift(1)
	if manual_gearbox or not settled or current_gear == -1:
		return
	if current_gear == 0:
		if motor_rpm > clutch_out_rpm:
			shift(1)
		return
	var wheel_rpm := absf(local_velocity.z) / average_drive_wheel_radius * ANGULAR_VELOCITY_TO_RPM
	var rpm := wheel_rpm * get_gear_ratio(current_gear)
	var drifting := absf(local_velocity.x) > 0.26 * absf(local_velocity.z) + 0.5
	var push := throttle_amount * throttle_amount
	if current_gear < gear_ratios.size() and not drifting and brake_input < 0.1 and rpm > max_rpm * lerpf(0.44, 0.985, push):
		if wheel_rpm * get_gear_ratio(current_gear + 1) > idle_rpm * 1.55:
			shift(1)
	elif current_gear > 1:
		var lower := wheel_rpm * get_gear_ratio(current_gear - 1)
		if lower < max_rpm * lerpf(0.36, 0.80, push) and not (drifting and rpm > max_rpm * 0.35):
			shift(-1)


func _after_tune() -> void:
	for w: GameWheel in wheel_array:
		w.load_ref = w.mass_over_wheel * 9.81
	var pull: float = float(look.get("alignment", 0.0)) * 0.006
	front_left_wheel.toe = -front_toe * 0.3 + pull
	front_right_wheel.toe = front_toe * 0.3 + pull
	rear_left_wheel.toe = 0.0
	rear_right_wheel.toe = 0.0
	_deflate()
	_bend_wheels()
	var sound := "std"
	if not has_part("exhaust") or cond("exhaust") < 0.3:
		sound = "holed"
	elif is_sport("exhaust"):
		sound = "sport"
	audio.set_exhaust(sound)
	audio.set_built(motor["b"] if is_player and not motor.is_empty() else {})


## Pneu crevé : la roue descend, le flanc s'étale sur la route.
func _deflate() -> void:
	if wheel_array.size() < 4 or _wheels.size() < 4:
		return
	for i in 4:
		var loss := 0.048 if i < 2 and flat != 0.0 and (i == 0) == (flat > 0.0) else 0.0
		if burst(i):
			loss = 0.058
		var w: GameWheel = [front_left_wheel, front_right_wheel, rear_left_wheel, rear_right_wheel][i]
		w.tire_radius = (front_tire_radius if i < 2 else rear_tire_radius) - loss
		w.fade = fade * (0.58 if burst(i) else 1.0)
		(_wheels[i].get_node("tire") as MeshInstance3D).set_instance_shader_parameter("flat_tire", loss)


## Pneu éclaté dans un choc (jusqu'à ce qu'on change la roue) : 0 et 1 devant, 2 et 3 derrière, la gauche d'abord.
func burst(i: int) -> bool:
	return (look.get("burst", []) as Array).any(func(k: Variant) -> bool: return int(k) == i)


func fix_tires() -> void:
	look["burst"] = []
	_deflate()
	model.refresh_wheels(_wheels)


## Roues de travers ou reculées après un gros choc.
func _bend_wheels() -> void:
	var bent: Array = look.get("bent", [])
	var places := model.wheel_positions()
	for i in _leans.size():
		var amount: float = float(bent[i]) if i < bent.size() else 0.0
		var side := signf(places[i].x)
		var back: Vector3 = model.crush_at(places[i] + Vector3(side * 0.05, float(info["tire_radius"]), 0)) * 0.45
		_leans[i].rotation = Vector3(0, amount * side * (0.11 if i < 2 else 0.05), amount * side * 0.15)
		_leans[i].position = back.limit_length(0.065)


## Recalcule la physique après un changement de pièce ou un choc.
func retune() -> void:
	if not is_ready:
		return
	_tune()
	is_ready = false
	axles.clear()
	wheel_array.clear()
	drive_wheels.clear()
	drive_axles_inertia = 0.0
	average_drive_wheel_radius = 0.0
	front_brake_bias = -1.0
	initialize()
	_after_tune()


func _reset_memory() -> void:
	previous_global_position = global_position
	local_velocity = Vector3.ZERO
	for w in wheel_array:
		w.previous_global_position = w.global_position
		w.local_velocity = Vector3.ZERO
		w.previous_compression = w.spring_length * front_resting_ratio * 1000.0
	_velocities.clear()
	_spins.clear()
	_peak_ticks = 0
	_contact_age = 1.0
	_damage_cooldown = 0.5


func teleport(t: Transform3D) -> void:
	jumps += 1
	global_transform = t
	# Sans cet appel, le moteur physique annule un déplacement demandé depuis l'interface
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, t)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	for w in wheel_array:
		w.spin = 0.0
		w.force_vector = Vector2.ZERO
	motor_rpm = idle_rpm
	current_gear = 0
	is_shifting = false
	_reset_memory()


# --- Apparence --------------------------------------------------------------------

func refresh_look() -> void:
	model.look = look
	model.refresh_look()
	model.refresh_parts()
	model.refresh_wheels(_wheels)


func refresh_parts() -> void:
	model.slots = slots
	model.refresh_parts()
	model.refresh_wheels(_wheels)
	_update_lights()


func _update_lights() -> void:
	var slot_names := ["headlight_l", "headlight_r"]
	for i in 2:
		_spots[i].visible = lights_on and model.lamp_works(slot_names[i])
	model.set_signals(lights_on, _braking(), current_gear == -1 and engine_running)


func _braking() -> bool:
	return engine_running and brake_input > 0.05 and handbrake_input < 0.9 and current_gear != -1


func toggle_lights() -> void:
	set_lights(not lights_on)


func set_lights(on: bool) -> void:
	if lights_on == on:
		return
	lights_on = on
	_update_lights()


# --- Moteur et conduite -----------------------------------------------------------

## Renvoie un message d'erreur, ou "" si le moteur démarre.
func start_engine() -> String:
	if engine_running:
		return ""
	if not has_part("engine"):
		return "Il n'y a pas de moteur sous le capot."
	if blaze.alight:
		return "Elle brûle ! Sors de là."
	var own := Fit.built(slots)
	if str(own.get("broken", "")) != "":
		return "Le moteur est cassé. Marcel peut remorquer la voiture ; tu le répareras à l'établi."
	if not own.is_empty() and not Fit.Build.missing(own).is_empty():
		return "Il manque des pièces au moteur : vois ça à l'établi."
	if model.burnt("engine") > 0.6 or model.burnt("body") > 0.6:
		return "Tout a brûlé sous le capot. Marcel peut la remorquer et la refaire avec toi."
	if not has_part("battery"):
		return "Pas de batterie : impossible de démarrer."
	if not has_part("spark_plugs"):
		return "Il manque les bougies : le moteur ne démarre pas."
	if cond("battery") < 0.15 and randf() < 0.6:
		return "La batterie faiblit… réessaie, ou recharge-la chez Marcel."
	if use_fuel and fuel <= 0.0:
		return "Panne sèche ! Il faut de l'essence."
	if _starting > 0.0:
		return ""
	if stubborn > 0:                          # longtemps arrêtée : elle tousse avant de repartir
		stubborn -= 1
		audio.starter(true)
		Son.play_at("toux_%d" % (stubborn % 2), global_position + Vector3.UP * 0.6, 2.0)
		return ""
	audio.starter(cond("battery") < 0.35)
	_starting = 0.42
	return ""


## Clignotant : -1 à gauche, 1 à droite, 2 feux de détresse ; le même geste l'éteint.
func blink(side: int) -> void:
	model.blinker = 0 if model.blinker == side else side
	_blink_turned = false


func blink_state(value: int) -> void:
	if model.blinker != value:
		model.blinker = value


## Le clignotant s'arrête tout seul une fois le virage terminé, comme en vrai.
func _cancel_blinker() -> void:
	if absi(model.blinker) != 1:
		return
	if signf(-steering_input) == signf(model.blinker) and absf(true_steering_amount) > 0.25:
		_blink_turned = true
	elif _blink_turned and absf(true_steering_amount) < 0.08:
		model.blinker = 0
		_blink_turned = false


func starting() -> bool:
	return _starting > 0.0


func steaming() -> bool:
	return (engine_running and temperature > 110.0) or _leaking > 0.0


## Tôle qui frotte contre un mur ou une autre voiture.
func scraping() -> bool:
	return _contact_age < 0.08 and speed > 2.5


func _read_input(delta: float) -> void:
	var up := Input.get_action_strength("throttle")
	var down := Input.get_action_strength("brake")
	steering_input = Input.get_action_strength("left") - Input.get_action_strength("right")
	handbrake_input = Input.get_action_strength("handbrake")
	clutch_input = handbrake_input
	if current_gear == -1:
		throttle_input = down
		brake_input = up
	else:
		throttle_input = pow(up, 1.4)
		brake_input = down
	# L'aide à la stabilité se coupe au frein à main pour pouvoir drifter
	if handbrake_input > 0.5:
		_stability_timer = 1.6
	elif _stability_timer > 0.0 and throttle_input > 0.3 and absf(local_velocity.x) > 0.22 * absf(local_velocity.z):
		_stability_timer = maxf(_stability_timer, 0.6)      # la glisse dure tant qu'on la tient
	_stability_timer -= delta
	enable_stability = _stability_timer <= 0.0 and not free_slide
	if Input.is_action_just_pressed("gearbox"):
		manual_gearbox = not manual_gearbox
	if manual_gearbox:
		if Input.is_action_just_pressed("shift_up"):
			shift(1)
		if Input.is_action_just_pressed("shift_down"):
			shift(-1)
	horning = Input.is_action_pressed("horn")
	audio.horn(horning)
	_cancel_blinker()


func park() -> void:
	throttle_input = 0.0
	brake_input = 0.3
	steering_input = 0.0
	handbrake_input = 1.0
	clutch_input = 1.0


func _physics_process(delta: float) -> void:
	if follower != null:
		follower.drive(self, delta)
		_mimic(delta)
		return
	if controlled:
		_read_input(delta)
	if _starting > 0.0:
		_starting -= delta
		if _starting <= 0.0:
			engine_running = true
			motor_rpm = idle_rpm
	if not engine_running:
		throttle_input = 0.0
	if speed > 3.0:
		# la voiture tire du côté du pneu à plat
		var pull := flat * 0.16 + (0.13 if burst(0) else 0.0) - (0.13 if burst(1) else 0.0)
		if pull != 0.0:
			steering_input = clampf(steering_input + pull, -1.0, 1.0)
	super._physics_process(delta)
	var limp: int = (look.get("burst", []) as Array).size()
	if limp > 0 and speed > 0.5 and get_wheel_contact_count() > 0:
		apply_central_force(-linear_velocity.normalized() * mass * 0.30 * limp)
	if damage_enabled:
		_detect_impacts(delta)
	_update_temperature(delta)
	if damage_enabled:
		_update_battery(delta)
	_update_fuel(delta)
	if is_player:
		wear.step(self, delta)
	blaze.step(self, delta)


## Voiture d'un ami : volant, régime, roues, feux et bruits d'après ses dernières nouvelles.
func _mimic(delta: float) -> void:
	var s := follower.last
	if s == null:
		return
	local_velocity = global_basis.inverse() * linear_velocity
	speed = local_velocity.length()
	true_steering_amount = move_toward(true_steering_amount, s.steer, delta * 6.0)
	throttle_amount = move_toward(throttle_amount, s.throttle, delta * 10.0)
	motor_rpm = lerpf(motor_rpm, maxf(s.rpm, idle_rpm), minf(1.0, delta * 22.0))
	brake_input = 1.0 if s.brake else 0.0
	handbrake_input = 1.0 if s.handbrake else 0.0
	current_gear = -1 if s.reverse else 1
	if s.starting and not engine_running and _starting <= 0.0:
		audio.starter(cond("battery") < 0.35)
		_starting = 0.6
	_starting -= delta
	engine_running = s.engine
	if s.horn != horning:
		horning = s.horn
	audio.horn(horning)
	set_lights(s.lights)
	blink_state(s.blinker)
	if absf(s.fade - fade) > 0.02:
		fade = s.fade
	if int(flat) != s.flat:
		flat = float(s.flat)
	temperature = 115.0 if s.steam else 80.0
	blaze.mirror(self, s.fire)
	if s.scraping:
		_contact = s.contact
		_contact_age = 0.0
	var ahead := -local_velocity.z
	for i in 4:
		var w: GameWheel = wheel_array[i]
		if i < 2:
			w.steer(true_steering_amount, max_steering_angle)
		w.rest((ahead + s.slip[i / 2]) / maxf(w.tire_radius, 0.1), s.sliding[i], delta)


## Choc annoncé par un ami : on le voit et on l'entend ; la tôle froissée suit dans son message.
func show_hit(at: Vector3, push: Vector3, strength: float, lost: Array) -> void:
	var where := global_transform * at
	var throw := linear_velocity * 0.35 + global_basis * push * strength * 0.22
	Debris.burst(get_parent(), where, throw, "peinture", int(strength * 1.6), look.get("paint", Color.GRAY))
	if strength > 3.5:
		Debris.burst(get_parent(), where, throw, "noir", int(strength * 0.7))
	audio.crash(strength)
	for slot in lost:
		if slot in LOOSE and has_part(slot) and nodes.has(slot):
			_tear_off(slot, push * strength)


## Sans alternateur en état, la batterie se vide en roulant et le moteur finit par caler.
func _update_battery(delta: float) -> void:
	if not engine_running or not has_part("battery"):
		return
	if has_part("alternator") and cond("alternator") >= 0.25:
		return
	slots["battery"]["cond"] = maxf(0.05, cond("battery") - delta * 0.004)
	if cond("battery") <= 0.06:
		engine_running = false


## Consommation réaliste : ralenti, puis selon la puissance demandée (rendement moyen d'un essence).
func _update_fuel(delta: float) -> void:
	if not use_fuel or not engine_running:
		return
	var watts := maxf(0.0, throttle_amount * max_torque * motor_rpm * TAU / 60.0)
	fuel = maxf(0.0, fuel - (0.00022 + watts / (0.27 * 32.0e6)) * delta * thirst * EngineWear.thirst(look, has_part("turbo")))
	if fuel <= 0.0:
		engine_running = false


func _process(delta: float) -> void:
	model.animate_cockpit(true_steering_amount, absf(speed) * 3.6, motor_rpm if engine_running else 0.0, delta)
	if model.detail != null:
		model.detail.animate(engine_running, motor_rpm, idle_rpm, throttle_amount, (temperature - 20.0) / 75.0,
			1.0 - 0.7 * cond("engine") - 0.3 * cond("spark_plugs"), delta)
		model.detail.gauges(fuel / float(info.get("tank", 50.0)), (temperature - 20.0) / 75.0)
	model.set_signals(lights_on, _braking(), current_gear == -1 and engine_running)
	for pair in _hubs:
		pair[0].position.y = pair[1].position.y
	audio.update_car(self, delta)
	if wear.knock > 0.03 or _ping != null:
		_rattle_pistons()
	if is_player and model.blinker != 0:
		var lit := model.blink_lit()
		if lit != _blink_lit:
			Son.play("clignotant_tic" if lit else "clignotant_tac", -12.0)
		_blink_lit = lit
	for i in 2:
		var w: GameWheel = wheel_array[i + 2]
		var slide := w.sliding if w.surface_type == "Road" and w.spring_current_length < w.spring_length - 0.004 else 0.0
		var touching := w.is_colliding()
		(_tire_smoke[i] as TireSmoke).smoke(slide * (1.0 - smoothstep(0.2, 0.5, GameWheel.wet)), linear_velocity, delta,
			w.get_collision_normal() if touching else global_basis.y, w.get_collision_point() if touching else Vector3.INF)
	for i in 4:
		var w: GameWheel = wheel_array[i]
		var much := w.sliding if w.spring_current_length < w.spring_length - 0.004 and absf(speed) + absf(w.spin) > 1.0 else 0.0
		if w.surface_type == "Road":
			much *= 1.0 - 0.75 * GameWheel.wet
		SkidMarks.roll(w, w.global_transform * Vector3(0, -w.spring_current_length - w.tire_radius, 0), global_basis.y, 0.17, much, w.surface_type)
	_steam.emitting = steaming()
	if _leaking > 0.0:
		_leaking -= delta
		if _puddle == null and speed < 0.6:
			_puddle = Graphics.puddle(get_parent(), global_transform * Vector3(0.12, 0.02, float(info["nose_z"]) + 0.45))
	model.blow(-local_velocity, delta)
	var sway := (linear_velocity - _swayed) / maxf(delta, 0.001)
	_swayed = linear_velocity
	model.rattle(clampf((sway * global_basis).x * 0.5 + sway.y * 0.9, -30.0, 30.0), delta)
	var tipped := rolled_over()
	var rubbing := scraping() and speed > 4.0 and (tipped or _contact.y < float(info["belt"]))
	_sparks.emitting = rubbing and (GameWheel.wet < 0.7 or speed > 14.0)
	if rubbing:
		_sparks.position = _contact
		# arrachées au mur par la tôle, elles partent dans le sens de la voiture, moins vite qu'elle
		var fling := linear_velocity * 0.42 + Vector3.UP * (1.1 + 0.05 * absf(speed))
		_sparks.direction = global_basis.inverse() * fling.normalized()
		_sparks.initial_velocity_min = fling.length() * 0.45
		_sparks.initial_velocity_max = fling.length() * 1.35
		_rubbing += delta
		if damage_enabled and _rubbing > 0.22:
			_rubbing = 0.0
			# sur le toit, le bitume râpe la tôle de haut en bas ; contre un mur, c'est le flanc
			rub(_contact, 0.80 if tipped else 0.42, Vector3.DOWN if tipped and global_basis.y.y < -0.3 else Vector3.ZERO,
				clampf(speed * (0.016 if tipped else 0.007), 0.03, 0.30), global_basis.inverse() * linear_velocity)


## Le cliquetis : des billes d'acier dans une boîte, d'autant plus fort que le moteur est mal réglé.
func _rattle_pistons() -> void:
	if _ping == null:
		_ping = AudioStreamPlayer3D.new()
		_ping.stream = Son.stream("cliquetis")
		_ping.bus = "Voitures"
		_ping.unit_size = 4.0
		_ping.max_distance = 35.0
		_ping.position = Vector3(0, 0.6, float(info["nose_z"]) * 0.7)
		add_child(_ping)
	_ping.volume_db = linear_to_db(0.0001 + 0.9 * smoothstep(0.02, 0.45, wear.knock))
	_ping.pitch_scale = clampf(motor_rpm / 4200.0, 0.6, 1.6)
	if _ping.playing != (wear.knock > 0.03):
		_ping.playing = wear.knock > 0.03


func _update_temperature(delta: float) -> void:
	if not engine_running:
		temperature = move_toward(temperature, 20.0, delta * 0.25)
		return
	var rad := cond("radiator")
	if is_sport("radiator"):
		rad = minf(1.3, rad * 1.3)
	if not motor.is_empty():
		rad = motor["cool"]
	var load := absf(throttle_amount) * clampf(motor_rpm / max_rpm, 0.0, 1.0)
	var target := 74.0 + load * 52.0 * maxf(0.15, 1.35 - 1.1 * rad) \
		+ (1.0 - clampf(speed / 15.0, 0.0, 1.0)) * 10.0 * maxf(0.0, 1.0 - rad)
	target += load * (EngineWear.extra_heat(look, has_part("turbo")) + 8.0 * (1.0 - cond("engine")))
	var rate := 0.045 if target > temperature else 0.08
	temperature += (target - temperature) * rate * delta
	var heat := clampf(1.0 - (temperature - 106.0) / 45.0, 0.5, 1.0)
	if absf(heat - _heat_factor) > 0.05:
		_heat_factor = heat
		max_torque = (float(info["torque"]) * engine_factor() if motor.is_empty() else float(motor["nm"])) * _heat_factor * 0.90
		max_clutch_torque = max_torque * max_clutch_torque_ratio
	if temperature > 118.0 and has_part("engine"):
		slots["engine"]["cond"] = maxf(0.05, cond("engine") - delta * 0.002)


# --- Dégâts ------------------------------------------------------------------------

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	super._integrate_forces(state)
	_contact_age += state.step
	if follower != null:
		if state.get_contact_count() > 0:
			follower.touched()
		return
	if not damage_enabled:
		return
	var count := state.get_contact_count()
	if count == 0:
		return
	var pushes := PackedFloat32Array()
	var best := 0.0
	var strongest := 0
	for i in count:
		pushes.append(state.get_contact_impulse(i).length())
		if pushes[i] > best:
			best = pushes[i]
			strongest = i
	if _contact_age < 0.12 and best < _contact_push * 0.6:
		_contact_age = 0.0
		return
	# centre et étendue de la zone qui encaisse : un poteau pousse en un point, un mur sur toute la largeur
	var inverse := state.transform.affine_inverse()
	var low := Vector3.INF
	var high := -Vector3.INF
	for i in count:
		if pushes[i] >= best * 0.15:
			var at := inverse * state.get_contact_local_position(i)
			low = low.min(at)
			high = high.max(at)
	_contact = (low + high) * 0.5
	_contact_box = (high - low) * 0.5
	_contact_push = best
	_contact_normal = state.get_contact_local_normal(strongest)
	_contact_age = 0.0


func _detect_impacts(delta: float) -> void:
	_damage_cooldown -= delta
	_velocities.append(linear_velocity)
	_spins.append(angular_velocity)
	if _velocities.size() > 10:
		_velocities.pop_front()
		_spins.pop_front()
	var dv: Vector3 = linear_velocity - _velocities[0]
	# sur le toit ou le flanc, c'est la chute qui écrase la tôle ; sur ses roues, la suspension encaisse
	var tipped := global_basis.y.y < 0.45
	if tipped and _peak_ticks == 0 and _contact_age > 0.03:
		return                                          # rien ne touche encore : on tourne en l'air
	if tipped:
		# le frottement du bitume freine la voiture et raye la tôle ; seule la force perpendiculaire l'écrase
		dv = _contact_normal * dv.dot(_contact_normal)
	else:
		dv.y = 0.0
	var strength := dv.length()
	if _peak_ticks == 0:
		if strength < (1.8 if tipped else 2.4) or _damage_cooldown > 0.0 or _contact_age > 0.2:
			return
		_peak_ticks = 6
		_peak = Vector3.ZERO
		# vitesse du point qui touche, juste avant : en tonneau, un coin du toit arrive bien plus vite que le reste
		_closing = _velocities[0] + _spins[0].cross(global_basis * _contact)
	# un choc dure quelques centièmes de seconde : on attend qu'il ait donné toute sa force
	_peak_ticks -= 1
	var growing := strength > _peak.length() + 0.25
	if strength > _peak.length():
		_peak = dv
	if growing and _peak_ticks > 0:
		return
	dv = _peak
	strength = dv.length()
	_peak_ticks = 0
	if tipped:
		# énergie encaissée par la tôle = poussée x vitesse d'approche, même si seul un coin travaille
		strength = sqrt(strength * clampf(-_closing.dot(dv.normalized()), strength, 14.0))
	_velocities.clear()                                # la suite se mesure à partir d'ici : le même choc ne compte pas deux fois
	_spins.clear()
	_damage_cooldown = 0.07 if tipped else 0.6         # en tonneau, les coins du toit frappent l'un après l'autre
	var local := global_transform.basis.inverse() * dv
	var push := local.normalized()
	hit_at(_contact, push, strength, _contact_box.x if absf(push.z) >= absf(push.x) else _contact_box.z)


## La voiture frotte contre un mur ou glisse sur le toit : la peinture s'en va et les panneaux touchés s'abîment un peu.
func rub(at: Vector3, radius: float, toward: Vector3, much: float, way: Vector3) -> void:
	model.scratch(at, radius, toward, much, way)
	var worn := false
	for slot in Data.car_slots(car_id):
		if has_part(slot) and nodes.has(slot) and not slot in CarModel.UNDER_HOOD and cond(slot) > 0.80 and _distance_to_box(at, _panel_box(slot)) < 0.30:
			slots[slot]["cond"] = maxf(0.80, cond(slot) - much * 0.3)
			worn = true
	if worn:
		refresh_parts()


## Sur le toit ou couchée sur le flanc : c'est la carrosserie qui porte.
func rolled_over() -> bool:
	return global_basis.y.y < 0.45 and _contact.y > float(info["belt"]) - 0.1


## Côté touché, d'après le sens de la poussée.
func _side_of(push: Vector3) -> String:
	if absf(push.z) >= absf(push.x):
		return "front" if push.z > 0 else "rear"
	return "left" if push.x > 0 else "right"


## Choc « type » sur une face (essais et événements).
func apply_damage(kind: String, strength: float) -> void:
	var w: float = float(info["width"]) * 0.5
	var h: float = info["half_length"]
	var places := {"front": [Vector3(randf_range(-0.5, 0.5) * w, 0.55, -h), Vector3(0, 0, 1)],
		"rear": [Vector3(randf_range(-0.5, 0.5) * w, 0.60, h), Vector3(0, 0, -1)],
		"left": [Vector3(-w, 0.60, randf_range(-0.8, 0.8)), Vector3(1, 0, 0)],
		"right": [Vector3(w, 0.60, randf_range(-0.8, 0.8)), Vector3(-1, 0, 0)]}
	hit_at(places[kind][0], places[kind][1], strength)


func _panel_box(slot: String) -> AABB:
	if not _boxes.has(slot):
		var node: MeshInstance3D = nodes[slot]
		_boxes[slot] = model._rest[slot] * node.mesh.get_aabb()
	return _boxes[slot]


static func _distance_to_box(p: Vector3, box: AABB) -> float:
	return p.distance_to(p.clamp(box.position, box.end))


## Choc à un endroit précis : la tôle se plie, les pièces proches souffrent, certaines s'arrachent.
## wide : demi-largeur de l'obstacle (0 : un poteau, 0,7 : un mur).
func hit_at(at: Vector3, push: Vector3, strength: float, wide := 0.0) -> void:
	var s := clampf((strength - 1.6) / 15.0, 0.03, 0.75)
	var reach := clampf(0.36 + strength * 0.034, 0.38, 0.92)
	var over := push.y < -0.6                          # tonneau : le toit encaisse
	var kind := "roof" if over else _side_of(push)
	if not over and push.y > -0.25:
		at.y = clampf(at.y, 0.35, float(info["belt"]) + 0.1)
	var ends := kind == "front" or kind == "rear"      # les extrémités sont faites pour s'écraser, les flancs résistent
	var half := float(info["width"]) * 0.5
	wide = clampf(wide, 0.0, half - 0.12) if ends else clampf(wide, 0.0, 0.95)
	if over or wide < 0.12:
		wide = 0.0
	var depth := clampf((strength - 1.5) * (0.032 if ends else 0.019), 0.008, 0.40 if ends else 0.19)
	if not ends and not over and wide == 0.0 and strength > 6.0:
		# un poteau ou un arbre dans la portière : un creux plus étroit et bien plus profond
		depth = clampf((strength - 1.5) * 0.024, 0.0, 0.26)
		reach = clampf(0.34 + strength * 0.022, 0.38, 0.66)
	depth *= lerpf(1.0, 0.80, wide / half)             # la même énergie, répartie sur plus de tôle
	if wide > 0.3:
		reach = minf(reach, 0.62)
	model.add_impact(at, push, depth, reach, wide)
	var along := Vector3(push.z, 0.0, -push.x).normalized() * wide
	var spots: Array = [at] if wide == 0.0 else [at, at + along * 0.5, at - along * 0.5, at + along, at - along]
	var lost: Array = []
	for slot in Data.car_slots(car_id):
		if not has_part(slot) or not nodes.has(slot) or slot in CarModel.UNDER_HOOD:
			continue
		var box := _panel_box(slot)
		var d := 9.0
		for spot in spots:
			d = minf(d, _distance_to_box(spot, box))
		if d > reach * 0.8:
			continue
		var weak := 1.7 if slot.contains("light") else (1.25 if slot.begins_with("bumper") else 0.9)
		var before := cond(slot)
		slots[slot]["cond"] = maxf(0.0, before - s * weak * (1.0 - d / reach) * randf_range(0.7, 1.15))
		if slot.contains("light") and before > 0.30 and cond(slot) <= 0.30:
			_spill(slot, push, strength)
		if slot.begins_with("bumper") and cond(slot) < 0.4 and before >= 0.4:
			slots[slot]["side"] = -1.0 if at.x > 0.0 else 1.0       # les attaches cèdent du côté du choc
		if cond(slot) <= 0.03 and slot in LOOSE and strength > (5.0 if slot.begins_with("bumper") else 8.0):
			lost.append(slot)
	var deep := {"front": {"radiator": 0.7, "battery": 0.15, "suspension": 0.12}, "rear": {"exhaust": 0.6},
		"left": {"suspension": 0.5}, "right": {"suspension": 0.5}, "roof": {}}
	var cooler := cond("radiator") if has_part("radiator") else 0.0
	for slot in deep[kind]:
		if has_part(slot):
			var much := float(deep[kind][slot]) * (1.0 + clampf((strength - 7.0) * 0.12, 0.0, 0.8))
			slots[slot]["cond"] = maxf(0.02, cond(slot) - s * much * randf_range(0.6, 1.2))
	if kind == "front" and has_part("radiator") and (strength > 9.0 or (cooler > 0.4 and cond("radiator") <= 0.4)):
		_leaking = clampf(strength * 1.1, 6.0, 16.0)       # le radiateur est percé : il siffle et se vide
		_puddle = null
	if is_player and use_fuel and kind == "front" and strength > 10.0:
		engine_running = false                             # le choc coupe l'arrivée d'essence, comme sur les vraies
	if kind == "left" or kind == "right" or s > 0.3:
		var direction := 1.0 if kind == "left" else (-1.0 if kind == "right" else signf(at.x) * -0.5)
		look["alignment"] = clampf(float(look.get("alignment", 0.0)) + s * 0.6 * direction, -1.0, 1.0)
	_fold_panels(kind, strength)
	_break_glass(at, kind, strength)
	_hurt_wheels(at, strength)
	look["leaves"] = float(look.get("leaves", 1.0)) * (1.0 - s)
	var world_at := global_transform * at
	var throw := linear_velocity * 0.35 + global_basis * push * strength * 0.22
	Debris.burst(get_parent(), world_at, throw, "peinture", int(strength * 1.6), look.get("paint", Color.GRAY))
	if float(look.get("rust", 0.0)) > 0.3:
		Debris.burst(get_parent(), world_at, throw, "rouille", int(strength * 1.4))
	if ends and strength > 3.5:
		Debris.burst(get_parent(), world_at, throw, "noir", int(strength * 0.7))
	audio.crash(strength)
	for slot in lost:
		_tear_off(slot, push * strength)
	refresh_parts()
	refresh_look()
	retune()
	if burns or (is_player and use_fuel):
		wear.hit(self, kind, strength)
	struck.emit(at, push, strength, lost)
	impact.emit(kind, strength)


## Capot (ou malle) qui se plie en V dans un gros choc.
func _fold_panels(kind: String, strength: float) -> void:
	if strength < 5.0:
		return
	if kind == "front" and has_part("hood"):
		slots["hood"]["fold"] = minf(0.25, float(slots["hood"].get("fold", 0.0)) + (strength - 4.0) * 0.019)
	elif kind == "rear" and has_part("trunk") and not info.get("hatch", false):
		slots["trunk"]["fold"] = minf(0.14, float(slots["trunk"].get("fold", 0.0)) + (strength - 4.0) * 0.010)


## Optique qui éclate : verre du phare, plastique orange ou rouge.
func _spill(slot: String, push: Vector3, strength: float) -> void:
	var box := _panel_box(slot)
	var at := global_transform * box.get_center()
	var throw := linear_velocity * 0.4 + global_basis * push * strength * 0.2
	Debris.burst(get_parent(), at, throw, "phare" if slot.begins_with("head") else "rouge", 26)
	Debris.burst(get_parent(), at, throw, "orange", 9)
	Son.play_at("verre_%d" % (randi() % 3), at, -5.0, randf_range(1.1, 1.3))


## Le pare-brise s'étoile, les vitres trempées tombent en miettes.
func _break_glass(at: Vector3, kind: String, strength: float) -> void:
	var cowl: Array = info["cowl"]
	var star := func(x: float, t: float, r: float) -> void:
		model.star_windshield(Vector3(x, float(cowl[0]) + t * 0.55, float(cowl[1]) + t * 0.83), r)
	match kind:
		"roof":
			star.call(clampf(at.x * 0.6, -0.4, 0.4), 0.45, 0.6)
			# les montants plient : les vitres du côté écrasé éclatent, puis toutes les autres
			for id in [5, 3, 6, 4, 2]:
				var near: bool = id == 2 or (id in [5, 3]) == (at.x > 0.0)
				if randf() < clampf((strength - 2.0) * (0.22 if near else 0.10), 0.05, 0.95):
					_shatter(id)
		"front":
			if strength > 6.5:
				star.call(clampf(at.x * 0.6 + randf_range(-0.2, 0.2), -0.5, 0.5), randf_range(0.12, 0.36), clampf(0.16 + (strength - 6.5) * 0.045, 0.18, 0.62))
		"rear":
			if strength > 7.0:
				_shatter(2)
		_:
			if strength > 5.5:
				var near := [5, 3] if kind == "right" else [6, 4]
				var front_first: bool = at.z < float(cowl[1]) + 1.30
				_shatter(near[0] if front_first else near[1])
				if strength > 10.0:
					_shatter(near[1] if front_first else near[0])


func _shatter(id: int) -> void:
	if model.window_broken(id) or not model.has_window(id):
		return
	model.break_window(id)
	var w := float(info["width"]) * 0.5
	var y := float(info["belt"]) + 0.16
	var z := float(info["cowl"][1])
	var at: Vector3 = {2: Vector3(0, y, float(info["half_length"]) * 0.72), 3: Vector3(w * 0.88, y, z + 1.75), 4: Vector3(-w * 0.88, y, z + 1.75),
		5: Vector3(w * 0.88, y, z + 0.85), 6: Vector3(-w * 0.88, y, z + 0.85)}.get(id, Vector3(0, y, z))
	for i in 3:
		Debris.burst(get_parent(), global_transform * (at + Vector3(0, 0, (i - 1) * 0.22)), linear_velocity * 0.7, "verre", 24)
	Son.play_at("verre_%d" % (randi() % 3), global_transform * at, 1.0, randf_range(0.92, 1.08))


## Un choc sur une roue la met de travers.
func _hurt_wheels(at: Vector3, strength: float) -> void:
	if strength < 5.0:
		return
	var bent: Array = (look.get("bent", []) as Array).duplicate()
	while bent.size() < 4:
		bent.append(0.0)
	var places := model.wheel_positions()
	for i in 4:
		var near := 1.0 - Vector2(at.x - places[i].x, at.z - places[i].z).length() / 0.75
		if near > 0.0:
			bent[i] = minf(1.0, float(bent[i]) + near * (strength - 4.0) * 0.12)
			if float(bent[i]) > 0.25 and not (look.get("lost_caps", []) as Array).any(func(k: Variant) -> bool: return int(k) == i):
				var caps: Array = (look.get("lost_caps", []) as Array).duplicate()
				if look.get("rim_style", "") == "enjoliveur":       # l'enjoliveur saute
					caps.append(i)
				look["lost_caps"] = caps
		if near > 0.25 and is_player and use_fuel and not burst(i) and randf() < near * (strength - 6.0) * 0.17:
			look["burst"] = (look.get("burst", []) as Array) + [i]
			Son.play_at("pneu_eclate", _wheels[i].global_position, 2.0, randf_range(0.95, 1.05))
			_deflate()
			tire_burst.emit(i)
	look["bent"] = bent


## Une pièce s'arrache et finit sur la route ; on peut la ramasser.
func _tear_off(slot: String, push: Vector3) -> void:
	var node: MeshInstance3D = nodes[slot]
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = 9.0
	body.angular_damp = 0.6
	body.linear_damp = 0.25
	var mesh: MeshInstance3D = node.duplicate()
	var box := mesh.mesh.get_aabb()
	mesh.transform = Transform3D(Basis.IDENTITY, -box.get_center())
	mesh.visible = true
	mesh.set_instance_shader_parameter("part_offset", model._rest[slot].origin)
	var shape := BoxShape3D.new()
	shape.size = box.size.max(Vector3.ONE * 0.08)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.add_child(mesh)
	get_parent().add_child(body)
	body.global_transform = global_transform * model._rest[slot] * Transform3D(Basis.IDENTITY, box.get_center())
	body.linear_velocity = linear_velocity * 0.75 + global_basis * push * 0.25 + Vector3.UP * randf_range(1.0, 2.4)
	body.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-3, 3), randf_range(-4, 4))
	var part: Dictionary = slots[slot]
	slots[slot] = null
	part_lost.emit(slot, part, body)


## Remet la carrosserie d'aplomb (débosselage).
func clear_impacts() -> void:
	impacts.clear()
	for slot in slots:
		if slots[slot] != null:
			slots[slot].erase("fold")
			slots[slot].erase("side")
	look["bent"] = []
	model.refresh_impacts()
	model.refresh_parts()
	_bend_wheels()
