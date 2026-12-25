class_name CarState
extends RefCounted
## Tout ce qu'il faut pour rejouer une voiture chez un ami, en 52 octets : place, vitesse, volant, régime, glisse, feux.

const KIND := 1
const SIZE := 52

var stamp := 0.0                         # horloge commune, en millièmes de seconde
var place := Vector3.ZERO
var turn := Quaternion.IDENTITY
var speed := Vector3.ZERO                # du centre de gravité, en m/s
var spin := Vector3.ZERO                 # rotation, en rad/s
var steer := 0.0
var throttle := 0.0
var rpm := 0.0
var slip := Vector2.ZERO                 # roues avant et arrière : vitesse de la gomme moins celle de la voiture
var sliding := PackedFloat32Array([0, 0, 0, 0])
var contact := Vector3.ZERO              # où la tôle frotte
var fade := 1.0
var flat := 0
var jumps := 0                           # change à chaque remise en place : la voiture saute au lieu de glisser
var blinker := 0
var engine := false
var starting := false
var lights := false
var brake := false
var reverse := false
var handbrake := false
var horn := false
var scraping := false
var aboard := false
var steam := false
var fire := 0.0                          # incendie, de 0 à 1 (voir CarFire.level)
var absent := false                      # menu ouvert : personne ne tient le volant


static func _small(v: float, unit: float) -> int:
	return clampi(roundi(v / unit), -127, 127)


static func write(car: GameCar, at: float, is_aboard: bool, is_absent: bool) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(SIZE)
	var t := car.global_transform
	b[0] = KIND
	b[1] = int(car.engine_running) | int(car.starting()) << 1 | int(car.lights_on) << 2 | int(car._braking()) << 3 \
		| int(car.current_gear == -1 and car.engine_running) << 4 | int(car.handbrake_input > 0.5) << 5 | int(car.horning) << 6 | int(car.scraping()) << 7
	b[2] = (3 if car.model.blinker == 2 else (2 if car.model.blinker == 1 else (1 if car.model.blinker == -1 else 0))) \
		| int(is_aboard) << 2 | int(car.steaming()) << 3 | (0 if car.flat == 0.0 else (1 if car.flat > 0.0 else 2)) << 4 | int(is_absent) << 6
	b[3] = car.jumps & 255
	b.encode_u32(4, int(at) & 0xffffffff)
	for i in 3:
		b.encode_float(8 + i * 4, t.origin[i])
	var q := t.basis.get_rotation_quaternion()
	var four := [q.x, q.y, q.z, q.w]
	for i in 4:
		b.encode_s16(20 + i * 2, clampi(roundi(four[i] * 32767.0), -32767, 32767))
	for i in 3:
		b.encode_s16(28 + i * 2, clampi(roundi(car.linear_velocity[i] * 100.0), -32767, 32767))
		b.encode_s16(34 + i * 2, clampi(roundi(car.angular_velocity[i] * 1000.0), -32767, 32767))
	b.encode_s8(40, _small(car.true_steering_amount, 1.0 / 127.0))
	b[41] = clampi(roundi(car.throttle_amount * 255.0), 0, 255)
	b[42] = clampi(roundi(car.motor_rpm / 40.0), 0, 255)
	var ahead := -car.local_velocity.z
	for k in 2:
		var a: Wheel = car.wheel_array[k * 2]
		var c: Wheel = car.wheel_array[k * 2 + 1]
		b.encode_s8(43 + k, _small((a.spin * a.tire_radius + c.spin * c.tire_radius) * 0.5 - ahead, 0.3))
		b[45 + k] = clampi(roundi(a.sliding * 15.0), 0, 15) | clampi(roundi(c.sliding * 15.0), 0, 15) << 4
	for i in 3:
		b.encode_s8(47 + i, _small(car._contact[i], 0.025))
	b[50] = clampi(roundi(car.fade * 255.0), 0, 255)
	b[51] = clampi(roundi(car.blaze.shown(car) * 255.0), 0, 255)
	return b


## Lit un paquet reçu ; nul s'il est abîmé ou farfelu.
static func read(b: PackedByteArray) -> CarState:
	if b.size() != SIZE or b[0] != KIND:
		return null
	var s := CarState.new()
	s.engine = b[1] & 1 != 0
	s.starting = b[1] & 2 != 0
	s.lights = b[1] & 4 != 0
	s.brake = b[1] & 8 != 0
	s.reverse = b[1] & 16 != 0
	s.handbrake = b[1] & 32 != 0
	s.horn = b[1] & 64 != 0
	s.scraping = b[1] & 128 != 0
	s.blinker = [0, -1, 1, 2][b[2] & 3]
	s.aboard = b[2] & 4 != 0
	s.steam = b[2] & 8 != 0
	s.flat = [0, 1, -1, 0][(b[2] >> 4) & 3]
	s.absent = b[2] & 64 != 0
	s.jumps = b[3]
	s.stamp = float(b.decode_u32(4))
	for i in 3:
		s.place[i] = b.decode_float(8 + i * 4)
		s.speed[i] = b.decode_s16(28 + i * 2) * 0.01
		s.spin[i] = b.decode_s16(34 + i * 2) * 0.001
		s.contact[i] = b.decode_s8(47 + i) * 0.025
	if not s.place.is_finite() or absf(s.place.x) > 4000.0 or absf(s.place.z) > 4000.0 or absf(s.place.y) > 2000.0:
		return null
	var q := Quaternion(b.decode_s16(20), b.decode_s16(22), b.decode_s16(24), b.decode_s16(26))
	if q.length_squared() < 1.0:
		return null
	s.turn = q.normalized()
	s.speed = s.speed.limit_length(130.0)
	s.steer = b.decode_s8(40) / 127.0
	s.throttle = b[41] / 255.0
	s.rpm = b[42] * 40.0
	s.slip = Vector2(b.decode_s8(43), b.decode_s8(44)) * 0.3
	for k in 2:
		s.sliding[k * 2] = (b[45 + k] & 15) / 15.0
		s.sliding[k * 2 + 1] = (b[45 + k] >> 4) / 15.0
	s.fade = clampf(b[50] / 255.0, 0.3, 1.0)
	s.fire = b[51] / 255.0
	return s
