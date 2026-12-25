class_name GameWheel
extends Wheel
## Pneu réaliste : adhérence maximale vers 7 à 8° de dérive, décrochage progressif au-delà,
## partage entre virage et freinage (ellipse d'adhérence), perte d'adhérence quand la charge monte.

static var wet := 0.0                    # 0 : route sèche, 1 : détrempée

var grip := {"Road": 0.95, "Dirt": 0.62, "Grass": 0.42}
var slide := 0.80                        # adhérence gardée en pleine glisse
var peak_angle := 0.135                  # tangente de l'angle de dérive au maximum
var peak_ratio := 0.115                  # taux de glissement au maximum
var load_ref := 2500.0
var anti_lock := true
var _drive := 0.0
var _brake := 0.0
var _inertia := 0.6
var fade := 1.0                          # usure ou crevaison pendant une épreuve
var sliding := 0.0                       # 0 : accroché, 1 : en pleine glisse (sons, fumée, traces)


func surface_grip() -> float:
	var g: float = grip.get(surface_type, 0.6) * fade
	if surface_type == "Road":
		return g * (1.0 - 0.30 * wet)
	return g * (1.0 - 0.18 * wet)


## Roue d'une voiture d'ami : elle épouse le sol d'ici et tourne comme chez lui, sans calculer de force.
func rest(turning: float, slipping: float, delta: float) -> void:
	spin = turning
	sliding = slipping
	var length := spring_length
	if is_colliding():
		length = clampf(get_collision_point().distance_to(global_position) - tire_radius, 0.0, spring_length)
		var ground := get_collider() as Node
		if ground != null and not ground.get_groups().is_empty():
			var kind: String = ground.get_groups()[0]
			if grip.has(kind):
				surface_type = kind
	else:
		sliding = 0.0
	spring_current_length = lerpf(spring_current_length, length, minf(1.0, delta * 30.0))


## Freinage : un conducteur attentif relâche un peu quand la roue va se bloquer.
func process_torque(drive: float, drive_inertia: float, brake_torque: float, _allow_abs: bool, delta: float) -> float:
	var v := absf(local_velocity.z)
	if anti_lock and brake_torque > 0.0 and v > 2.0 and vehicle.handbrake_input < 0.1:
		var ratio := (v - absf(spin * tire_radius)) / v
		brake_torque *= 1.0 - 0.92 * smoothstep(0.10, 0.22, ratio)
	_drive = drive
	_brake = brake_torque
	_inertia = wheel_moment + drive_inertia
	return super.process_torque(drive, drive_inertia, brake_torque, false, delta)


func process_forces(opposite_compression: float, braking: bool, delta: float) -> float:
	force_raycast_update()
	previous_velocity = local_velocity
	local_velocity = (global_position - previous_global_position) / delta * global_transform.basis
	previous_global_position = global_position
	if is_colliding():
		last_collider = get_collider()
		last_collision_point = get_collision_point()
		last_collision_normal = get_collision_normal()
		var groups: Array[StringName] = last_collider.get_groups()
		if groups.size() > 0 and surface_type != groups[0]:
			surface_type = groups[0]
			current_rolling_resistance = rolling_resistance.get(surface_type, 1.0)
	else:
		last_collider = null

	var compression := process_suspension(opposite_compression, delta)
	if last_collider == null:
		force_vector = Vector2.ZERO
		slip_vector = Vector2.ZERO
		sliding = 0.0
		spin -= signf(spin) * delta * 2.0 / wheel_moment
		return 0.0

	process_tires(braking, delta)
	var contact := last_collision_point - vehicle.global_position
	if spring_force > 0.0:
		vehicle.apply_force(last_collision_normal * spring_force, contact)
	# forces du pneu dans le plan de la route
	var side := global_transform.basis.x.slide(last_collision_normal).normalized()
	var back := side.cross(last_collision_normal).normalized()
	vehicle.apply_force(side * force_vector.x + back * force_vector.y, contact)
	return compression


## La force est cherchée en tenant compte de son propre effet sur la rotation de la roue :
## le calcul reste stable à toutes les vitesses, sans tremblement.
func process_tires(_braking: bool, delta: float) -> void:
	var v := -local_velocity.z
	var side := local_velocity.x
	var speed := absf(v)
	var mu := surface_grip() * clampf(1.0 - 0.11 * (spring_force / load_ref - 1.0), 0.72, 1.12)
	var top := mu * spring_force
	var k := delta / maxf(_inertia, 0.2)
	var free := spin + _drive * k
	var hold := _brake * k                       # ce que le frein peut retirer pendant ce pas
	var low := -top
	var high := top
	var rolling := 0.0
	var a := 0.0
	var b := 0.0
	var rho := 0.0
	var amount := 0.0
	for i in 10:
		var push := (low + high) * 0.5
		var turning := free - push * tire_radius * k
		turning = move_toward(turning, 0.0, hold)
		rolling = turning * tire_radius
		var ref := maxf(maxf(speed, absf(rolling)), 1.6)
		a = (rolling - v) / (ref * peak_ratio)
		b = side / (ref * peak_angle)
		rho = sqrt(a * a + b * b)
		if rho < 1.0:
			amount = 1.5 - 0.5 * rho * rho       # déjà divisé par rho
		else:
			amount = (slide + (1.0 - slide) * exp(-(rho - 1.0) * 0.42)) / rho
		if top * amount * a > push:
			low = push
		else:
			high = push
	force_vector = Vector2(-top * amount * b, -(low + high) * 0.5)

	spin_velocity_diff = rolling - v
	var total := Vector2(side, v).length()
	slip_vector.x = asin(clampf(-side / maxf(total, 1.0), -1.0, 1.0))
	slip_vector.y = (speed - rolling * (signf(v) if v != 0.0 else 1.0)) / (1.0 + speed)
	limit_spin = rho < 1.0
	sliding = clampf((rho - 1.0) * 0.55, 0.0, 1.0) * clampf(total * 0.25 + absf(spin_velocity_diff) * 0.2, 0.0, 1.0)
	var most := absf(mass_over_wheel * side) / delta
	force_vector.x = clampf(force_vector.x, -most, most)
	force_vector.y += process_rolling_resistance() * signf(v) * clampf(speed, 0.0, 1.0)


func get_friction(normal_force: float, surface: String) -> float:
	return float(grip.get(surface, 0.6)) * normal_force
