class_name TrafficShare
extends Node
## La circulation entre amis : chaque voiture est conduite par un seul ordinateur, les autres la voient passer.
## Celui qui la touche la prend en main (« epoch » compte les changements de main ; à égalité, le plus petit numéro gagne).
## Celui qui s'éloigne la confie à un ami resté près d'elle.

const KIND := 3
const STREET := 4
const ROW := 32
const REACH := 420.0                     # on ne raconte à un ami que ce qui se passe près de lui
const MOST := 40                         # voitures préparées au plus

var online: Online
var traffic: Traffic
var street: StreetCars

var _tick := 0
var _serial := 0
var _wanted: Array = []                  # modèles à fabriquer : une voiture à la fois, pour ne pas saccader
var _build := 0.0
var _hurry := false


func setup(owner: Online, what: Traffic, garaged: StreetCars) -> void:
	online = owner
	traffic = what
	street = garaged
	traffic.share = self
	street.settled.connect(_on_street_settled)
	name = "Circulation"


func active() -> bool:
	return online.active() and not online.players.is_empty()


## Voitures d'un ami que je suis en train de préparer : elles comptent déjà dans la circulation.
func coming() -> int:
	return _wanted.size() if active() else 0


func new_tag() -> int:
	_serial = (_serial + 1) & 0xfff
	return (maxi(online.link.me, 0) << 12) | _serial


## La partie commence : mes voitures prennent un numéro à moi.
func begin() -> void:
	for c: TrafficCar in traffic.cars:
		if c.mode != "off" and c.keeper == 0:
			c.tag = new_tag()
			c.epoch = 0


## La partie s'arrête : je garde celles qui roulent autour de moi.
func end() -> void:
	_wanted = []
	for c: TrafficCar in traffic.cars:
		if c.keeper != 0:
			take(c)


## Un ami s'en va : ses voitures passent à celui qui en est le plus près.
func left(id: int) -> void:
	for c: TrafficCar in traffic.cars:
		if c.keeper == id and c.mode != "off" and _nearest(c.global_position, id) == online.link.me:
			take(c)


func _nearest(at: Vector3, except := 0) -> int:
	var best := online.link.me
	var far: float = traffic._focus().distance_to(at)
	for p: RemotePlayer in online.players.values():
		var d := p.place().distance_to(at)
		if p.id != except and p.here() and d < far:
			far = d
			best = p.id
	return best


## Je prends cette voiture en main, là où elle est.
func take(c: TrafficCar) -> void:
	c.epoch = (c.epoch + 1) & 255
	c.keeper = 0
	c.collision_layer = 2 | GameCar.LOCAL
	traffic.adopt(c)
	_hurry = true


## Je m'éloigne : un ami en est-il assez près pour la prendre ? Sinon elle disparaît.
func give(c: TrafficCar) -> bool:
	if not active():
		return false
	var id := _nearest(c.global_position)
	if id == online.link.me or online.players[id].place().distance_to(c.global_position) > Traffic.FAR + 40.0:
		return false
	online.link.send("donne", [c.tag, c.epoch], id)
	c.keeper = id
	c.collision_layer = 2
	c.freeze = true
	c.news = [online.clock, c.global_position, c.global_basis.get_rotation_quaternion(), -c.global_basis.z * c.v, 0.0]
	c.mode = "remote"
	return true


func given(from: int, data: Variant) -> void:
	if not data is Array or data.size() != 2 or not data[0] is int:
		return
	var c := _find(data[0])
	if c != null and c.keeper == from and traffic.open:
		take(c)


func dented(from: int, data: Variant) -> void:
	if not data is Array or data.size() != 2 or not data[0] is int:
		return
	var c := _find(data[0])
	if c != null and c.keeper == from:
		c.model.impacts = NetTidy.impacts(data[1])
		c.model.refresh_impacts()
		Son.play_at("choc_moyen_%d" % (randi() % 3), c.global_position + Vector3.UP * 0.6)


func tell_dents(c: TrafficCar) -> void:
	if active():
		online.link.send("cabosse", [c.tag, c.model.impacts])


func _find(tag: int) -> TrafficCar:
	for c: TrafficCar in traffic.cars:
		if c.tag == tag and c.mode != "off":
			return c
	return null


# --- Envoi ---------------------------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if not active():
		return
	_tick += 1
	if _tick % 12 == 0 or _hurry:
		_hurry = false
		_send()
	if _tick % 8 == 0:
		_send_street()


func _process(delta: float) -> void:
	_build -= delta
	if _build <= 0.0 and not _wanted.is_empty() and traffic.cars.size() < MOST:
		_build = 0.25
		traffic.add_car(_wanted.pop_front())


func _send() -> void:
	for p: RemotePlayer in online.players.values():
		if not p.here():
			continue
		var at := p.place()
		var b := PackedByteArray([KIND, 0])
		b.resize(6)
		b.encode_u32(2, int(online.clock) & 0xffffffff)
		for c: TrafficCar in traffic.cars:
			if c.keeper != 0 or c.mode == "off" or c.global_position.distance_to(at) > REACH or b.size() > 1200:
				continue
			var o := b.size()
			b.resize(o + ROW)
			b[1] += 1
			b.encode_u16(o, c.tag)
			b.encode_u16(o + 2, c.cast)
			b[o + 4] = c.epoch
			b[o + 5] = (3 if c.model.blinker == 2 else (2 if c.model.blinker == 1 else (1 if c.model.blinker == -1 else 0))) | int(c.braking()) << 2 \
				| int(c.honking()) << 3 | int(c.flashing()) << 4 | int(c.back_up > 0.0) << 5 | int(c.mode == "crashed") << 6
			_write_pose(b, o + 6, c.global_transform)
			var speed := c.linear_velocity if not c.freeze else -c.global_basis.z * (c.v if c.back_up <= 0.0 else -1.1)
			for i in 3:
				b.encode_s16(o + 24 + i * 2, clampi(roundi(speed[i] * 100.0), -32767, 32767))
			b.encode_s16(o + 30, clampi(roundi(c.turning * 1000.0), -32767, 32767))
		if b[1] > 0:
			online.link.stream(b, p.id)


## Place et orientation sur 18 octets.
static func _write_pose(b: PackedByteArray, at: int, t: Transform3D) -> void:
	var e := t.basis.get_euler()
	for i in 3:
		b.encode_s32(at + i * 4, roundi(t.origin[i] * 1000.0))
		b.encode_s16(at + 12 + i * 2, clampi(roundi(e[i] / PI * 32767.0), -32767, 32767))


static func _read_pose(b: PackedByteArray, at: int) -> Transform3D:
	var o := Vector3.ZERO
	var e := Vector3.ZERO
	for i in 3:
		o[i] = clampf(b.decode_s32(at + i * 4) * 0.001, -4000.0, 4000.0)
		e[i] = b.decode_s16(at + 12 + i * 2) / 32767.0 * PI
	return Transform3D(Basis.from_euler(e), o)


# --- Réception --------------------------------------------------------------------------------------

static func newer(a: int, b: int) -> bool:
	var gap := (a - b) & 255
	return gap > 0 and gap < 128


func hear(from: int, b: PackedByteArray) -> void:
	if b.size() < 6 or b.size() != 6 + b[1] * ROW or not traffic.open:
		return
	var stamp := float(b.decode_u32(2))
	for k in b[1]:
		var o := 6 + k * ROW
		var tag := b.decode_u16(o)
		var epoch := b[o + 4]
		var c := _find(tag)
		if c != null and c.keeper != from:
			var rival := online.link.me if c.keeper == 0 else c.keeper
			if not (newer(epoch, c.epoch) or (epoch == c.epoch and from < rival)):
				continue
			if c.keeper == 0:
				c.lost_at = online.clock
			c.keeper = from
			c.news = []
			c.collision_layer = 2
			if c.mode != "remote":
				c.freeze = true
				c.mode = "remote"
		if c == null:
			c = _dress(b.decode_u16(o + 2), _read_pose(b, o + 6))
			if c == null:
				continue
			c.tag = tag
			c.keeper = from
		if not c.news.is_empty() and stamp <= float(c.news[0]) and stamp > float(c.news[0]) - 5000.0:
			continue
		c.epoch = epoch
		var t := _read_pose(b, o + 6)
		c.news = [stamp, t.origin, t.basis.get_rotation_quaternion(),
			Vector3(b.decode_s16(o + 24), b.decode_s16(o + 26), b.decode_s16(o + 28)) * 0.01, b.decode_s16(o + 30) * 0.001]
		var flags := b[o + 5]
		c.model.blinker = [0, -1, 1, 2][flags & 3]
		c.told_brake = flags & 4 != 0
		if flags & 8:
			c.honk(0.22)
		if flags & 16:
			c.flash(0.25)
		c.told_back = flags & 32 != 0


## Une voiture d'un ami arrive près de moi : il me faut la même, sinon je la fabrique et elle apparaîtra au message suivant.
func _dress(cast: int, t: Transform3D) -> TrafficCar:
	if traffic._focus().distance_to(t.origin) > REACH + 40.0:
		return null
	for c: TrafficCar in traffic.cars:
		if c.mode == "off" and c.cast == cast:
			c.model.impacts.clear()
			c.model.refresh_impacts()
			c.back_up = 0.0
			c.show_at(true)
			c.freeze = true
			c.mode = "remote"
			c.collision_layer = 2
			c.news = []
			c.global_transform = t
			c.reset_physics_interpolation()
			return c
	if not _wanted.has(cast):
		_wanted.append(cast)
	return null


## Je la touche : puis-je la reprendre ? Pas si on vient de me la prendre, sinon elle passerait de main en main sans fin.
func free_to_take(c: TrafficCar) -> bool:
	return online.clock - c.lost_at > 600.0


## Fait avancer chez moi une voiture conduite par un ami. Renvoie faux quand il n'en parle plus.
func follow(c: TrafficCar, delta: float) -> bool:
	if c.news.is_empty():
		return true
	var quiet: float = (online.clock - float(c.news[0])) * 0.001
	if quiet > 2.5:
		return false
	var dt := clampf(quiet, -0.05, 0.6)
	var spin: float = c.news[4]
	var speed: Vector3 = Quaternion(Vector3.UP, spin * dt) * (c.news[3] as Vector3)
	var goal: Vector3 = c.news[1] + Quaternion(Vector3.UP, spin * dt * 0.5) * (c.news[3] as Vector3) * dt
	var turn: Quaternion = Quaternion(Vector3.UP, spin * dt) * (c.news[2] as Quaternion)
	var here := c.global_transform
	if here.origin.distance_to(goal) > 8.0:
		c.follow(Transform3D(Basis(turn), goal), speed, delta)
		return true
	var at := (here.origin + speed * delta).lerp(goal, 1.0 - exp(-delta * 7.0))
	var way := here.basis.get_rotation_quaternion().slerp(turn, 1.0 - exp(-delta * 9.0))
	c.follow(Transform3D(Basis(way), at), speed, delta)
	return true


# --- Voitures garées dans la rue ------------------------------------------------------------------------

func _send_street() -> void:
	for i in street.cars.size():
		var car: StreetCars.StreetCar = street.cars[i]
		if car.freeze:
			continue
		var b := PackedByteArray([STREET, i])
		b.resize(20)
		_write_pose(b, 2, car.global_transform)
		online.link.stream(b)


func hear_street(b: PackedByteArray) -> void:
	if b.size() == 20 and b[1] < street.cars.size():
		(street.cars[b[1]] as StreetCars.StreetCar).mirror(_read_pose(b, 2))


func _on_street_settled(index: int) -> void:
	if active():
		online.link.send("garee", _street_row(index))


func _street_row(index: int) -> Array:
	var car: StreetCars.StreetCar = street.cars[index]
	return [index, car.global_transform, car.model.impacts]


func street_settled(data: Variant) -> void:
	if data is Array and data.size() == 3 and data[0] is int and data[0] >= 0 and data[0] < street.cars.size() and data[1] is Transform3D:
		var t: Transform3D = data[1]
		if t.is_finite():
			var car: StreetCars.StreetCar = street.cars[data[0]]
			car.mirror(Transform3D(t.basis.orthonormalized(), NetTidy.point(t.origin)), true)
			car.model.impacts = NetTidy.impacts(data[2])
			car.model.refresh_impacts()


## À un nouveau venu : les voitures garées qui ont été bousculées.
func introduce(id: int) -> void:
	for i in street.cars.size():
		if street.cars[i].strayed():
			online.link.send("garee", _street_row(i), id)
