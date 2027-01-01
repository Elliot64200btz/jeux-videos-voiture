class_name NPC
extends Node3D
## PNJ : passant qui se promène (avec pauses et réflexes) ou personnage à son poste.

const CHAT_MOODS := ["content", "amuse", "etonne", "serieux", ""]

var body: Humanoid
var path := PackedVector3Array()
var walk_speed := 1.25
var cars: Array = []
var player: Node3D
var neighbours: Array = []
var hold := Callable()                   # peut-il quitter ce point pour le suivant ? (feux de la ville)

var crossing := false                     # sur la chaussée : on ne s'y arrête pas pour discuter

var _index := 0
var _at_curb := false
var _wait := 0.0
var _flee := 0.0
var _flee_dir := Vector3.ZERO
var _rest_angle := 0.0
var _greeted := false
var _partner: NPC
var _chat := 0.0
var _chat_cooldown := 0.0
var _reply := 0.0                        # dans la discussion, l'autre prend la parole quand il ne reste que ce temps
var _answer := 0.0                       # il parle au joueur : il se tourne vers lui
var _glance := 0.0
var _glance_point := Vector3.ZERO


func setup(look: Dictionary, title := "") -> void:
	body = Humanoid.new()
	add_child(body)
	body.build(look)
	_rest_angle = rotation.y
	if title != "":
		var tag := Label3D.new()
		tag.text = title
		tag.position.y = 2.05
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.pixel_size = 0.0035
		tag.font_size = 56
		tag.outline_size = 14
		tag.modulate = Color(1.0, 0.82, 0.3)
		tag.visibility_range_end = 17.0
		tag.visibility_range_end_margin = 4.0
		tag.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(tag)


func start_at(i: int) -> void:
	global_position = path[i]
	_index = (i + 1) % path.size()


func pause_for(seconds: float) -> void:
	_wait = maxf(_wait, seconds)


## Répond quand on lui parle : se tourne vers le joueur, fait des gestes, et son visage dit son humeur (voir FaceLife.FEELINGS).
func converse(seconds: float, mood := "") -> void:
	pause_for(seconds)
	_end_chat()
	_answer = seconds
	body.talk(seconds)
	body.expression(mood, seconds + 1.5)


func _end_chat() -> void:
	_chat = 0.0
	_reply = 0.0
	_chat_cooldown = 25.0
	_partner = null


## Deux passants qui se croisent s'arrêtent parfois pour discuter.
func _meet() -> void:
	if _chat_cooldown > 0.0 or path.is_empty() or _wait > 0.0 or crossing:
		return
	for other: NPC in neighbours:
		if other == self or other.crossing or other.path.is_empty() or other._chat > 0.0 or other._chat_cooldown > 0.0:
			continue
		if global_position.distance_to(other.global_position) < 1.5:
			var duration := randf_range(4.0, 9.0)
			for pair in [[self, other], [other, self]]:
				var npc: NPC = pair[0]
				npc._partner = pair[1]
				npc._chat = duration
				npc.pause_for(duration)
			body.talk(duration * 0.55)
			body.expression(CHAT_MOODS.pick_random(), duration * 0.55)
			other.body.expression(CHAT_MOODS.pick_random(), duration)
			other._reply = duration * 0.42
			return


func _danger() -> Node3D:
	for car in cars:
		if not is_instance_valid(car):
			continue
		var rel: Vector3 = global_position - car.global_position
		rel.y = 0.0
		var v: Vector3 = car.linear_velocity
		v.y = 0.0
		if v.length() > 3.5 and rel.length() < 3.0 + v.length() * 0.55 and v.normalized().dot(rel.normalized()) > 0.75:
			return car
	return null


func _process(delta: float) -> void:
	var car := _danger()
	if car != null and _flee <= 0.0:
		var v: Vector3 = car.linear_velocity.normalized()
		var side := v.cross(Vector3.UP)
		if side.dot(global_position - car.global_position) < 0:
			side = -side
		_flee_dir = Vector3(side.x, 0, side.z).normalized()
		_flee = 0.55
		_answer = 0.0
	var moving := 0.0
	_chat_cooldown -= delta
	if _chat > 0.0:
		_chat -= delta
		if not is_instance_valid(_partner) or _partner._partner != self:
			_end_chat()                               # l'autre est parti, ou parle au joueur
		else:
			var to := _partner.global_position - global_position
			body.rotation.y = lerp_angle(body.rotation.y, atan2(-to.x, -to.z) - rotation.y, delta * 4.0)
		if _chat < _reply:
			_reply = 0.0
			body.talk(_chat)
		if _chat <= 0.0:
			_end_chat()
	if _flee > 0.0:
		if _chat > 0.0:
			_end_chat()
		_flee -= delta
		global_position += _flee_dir * 4.2 * delta
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-_flee_dir.x, -_flee_dir.z) - rotation.y, delta * 14.0)
		moving = 4.2
		if _flee <= 0.0:
			_wait = 1.8
	elif not path.is_empty():
		if _wait > 0.0:
			_wait -= delta
		else:
			var to := path[_index] - global_position
			to.y = 0.0
			_meet()
			if _wait > 0.0:
				pass                                  # il vient de s'arrêter pour discuter : un pas de plus couperait sa parole
			elif to.length() < 0.35:
				_index = (_index + 1) % path.size()
				_at_curb = hold.is_valid()
				crossing = false
				if randf() < 0.3:
					_wait = randf_range(1.5, 6.0)
			elif _at_curb and not hold.call(global_position, path[_index]):
				_wait = 0.4
			else:
				var dir := to.normalized()
				_at_curb = false
				global_position += dir * walk_speed * delta
				body.rotation.y = lerp_angle(body.rotation.y, atan2(-dir.x, -dir.z), delta * 6.0)
				moving = walk_speed
	body.animate(moving, delta)
	var near := player != null and player.visible and global_position.distance_to(player.global_position) < 6.0
	if player != null and global_position.distance_to(player.global_position) > 16.0:
		_greeted = false
	_answer -= delta
	if _chat > 0.0 and is_instance_valid(_partner):
		body.look_toward(_partner.global_position + Vector3.UP * _partner.body.eye_height(), delta)
	elif near:
		var face := player as PlayerAvatar
		body.look_toward(player.global_position + Vector3.UP * (face.body.eye_height() if face != null and face.body != null else 1.5), delta)
		if (path.is_empty() or _answer > 0.0) and _flee <= 0.0:
			var to := player.global_position - global_position
			body.rotation.y = lerp_angle(body.rotation.y, atan2(-to.x, -to.z) - rotation.y, delta * 2.5)
			if path.is_empty() and not _greeted and to.length() < 5.0:
				_greeted = true
				body.wave()
	else:
		# coups d'oeil au hasard autour de soi
		_glance -= delta
		if _glance <= 0.0:
			_glance = randf_range(2.0, 6.0)
			_glance_point = Vector3(randf_range(-2.5, 2.5), 1.6, -3.0) if randf() < 0.5 else Vector3(0, 1.6, -3.0)
		body.look_toward(body.global_transform * _glance_point, delta)
