class_name FaceLife
extends Node
## Visage vivant : les yeux se posent sur ce que la personne regarde, une expression peut passer, et la bouche suit la parole.
## De près seulement.

## De combien bougent les curseurs du visage pour chaque expression.
const FEELINGS := {
	"concentre": {"fronce": 1.0, "sourcils": -0.35, "paupieres": 0.2},
	"etonne": {"sourcils": 1.1, "yeux_taille": 0.55, "parle": 0.22},
	"content": {"sourire": 0.65, "sourcils": 0.15, "paupieres": 0.15},
	"inquiet": {"inquiet": 0.75, "yeux_taille": 0.2, "sourcils": 0.15},
	"serieux": {"fronce": 0.55, "sourcils": -0.25, "paupieres": 0.1},
	"amuse": {"sourire": 0.5, "sourcils": 0.45, "paupieres": 0.2},
}
const MOVED := ["fronce", "inquiet", "sourcils", "paupieres", "yeux_taille", "parle", "sourire"]
const BROWS := 2                            # place des sourcils, de la bouche et du sourire dans MOVED
const MOUTH := 5
const SMILE := 6
const IDLE_REACH := 0.045                   # plus grand écart du regard quand on ne fixe rien, sur la texture de l'œil
const PER_ANGLE := 0.42                     # écart sur la texture pour un œil tourné d'un radian (mesuré sur les modèles)
const SIDE := 0.17                          # butées : environ 23° de côté, 13° en haut, 16° en bas ; la tête fait le reste
const ABOVE := 0.10
const BELOW := 0.12
const SACCADE := 2.2                        # vitesse des yeux, environ 300° par seconde

var lids := 0.0                             # paupières qui accompagnent un regard vers le bas
var _body: Node3D
var _skeleton: Skeleton3D
var _turn: Humanoid.HeadTurn
var _parts: Array = []                      # [maillage, numéros des curseurs, valeurs au repos], dans l'ordre de MOVED
var _eyes: MeshInstance3D
var _gaze := Vector2.ZERO
var _goal := Vector2.ZERO
var _hold := 1.0                            # temps avant la prochaine saccade
var _point := Vector3.ZERO                  # ce qu'il regarde
var _watched := 0.0                         # le point ne vaut que si on vient de le donner
var _aside := Vector2.ZERO                  # écart autour du point : un œil, l'autre, la bouche, ou ailleurs (radians ou mètres)
var _away := false
var _left := 0.0                            # temps qui reste à l'expression
var _worn := PackedFloat32Array()           # ce que l'expression ajoute en ce moment, et où elle va
var _wish := PackedFloat32Array()
var _plain := true                          # aucune expression : rien à calculer
var _syllable := 0.0                        # parole : temps restant, durée et ouverture de la syllabe
var _length := 0.2
var _width := 0.0
var _phrase := 0                            # syllabes avant la prochaine respiration
var _stress := 0.0                          # sourcils qui appuient un mot
var _speaking := 0.0


func _init() -> void:
	_worn.resize(MOVED.size())
	_wish.resize(MOVED.size())


## À rappeler chaque fois que le personnage est reconstruit.
func setup(body: Node3D, skeleton: Skeleton3D, turn: Humanoid.HeadTurn) -> void:
	_body = body
	_skeleton = skeleton
	_turn = turn
	_parts.clear()
	_eyes = null
	_left = 0.0
	_gaze = Vector2.ZERO
	_goal = Vector2.ZERO
	_worn.fill(0.0)
	_wish.fill(0.0)
	for child in skeleton.get_children():
		var part := child as MeshInstance3D
		if part == null:
			continue
		if part.name == "eyes":
			_eyes = part
		var slots := PackedInt32Array()
		var any := false
		for shape: String in MOVED:
			slots.append(part.find_blend_shape_by_name(shape) if part.mesh != null else -1)
			any = any or slots[-1] >= 0
		if any:
			var rest := PackedFloat32Array()
			rest.resize(MOVED.size())
			_parts.append([part, slots, rest])
	rest_here()


## Le visage tel que les curseurs viennent de le régler : c'est là que reviennent les expressions. Celle en cours reste par-dessus.
func rest_here() -> void:
	for entry: Array in _parts:
		var part: MeshInstance3D = entry[0]
		var slots: PackedInt32Array = entry[1]
		var rest: PackedFloat32Array = entry[2]
		for i in MOUTH:
			if slots[i] >= 0:
				rest[i] = part.get_blend_shape_value(slots[i])
				part.set_blend_shape_value(slots[i], rest[i] + _worn[i])
		entry[2] = rest


## Une expression pendant « seconds », puis le visage revient au repos.
func feel(nom: String, seconds: float) -> void:
	if not FEELINGS.has(nom):
		return
	var feeling: Dictionary = FEELINGS[nom]
	for i in MOVED.size():
		_wish[i] = float(feeling.get(MOVED[i], 0.0))
	_left = seconds
	_plain = false


## Ce que l'expression demande à la bouche ou au sourire (MOUTH, SMILE).
func worn(which: int) -> float:
	return _worn[which]


## Les yeux se posent sur ce point du monde, tant qu'on continue à le demander.
func watch(point: Vector3) -> void:
	if _watched <= 0.0:
		_hold = 0.0
	_point = point
	_watched = 0.25


## Ouverture de la bouche en parlant : des syllabes inégales, puis un silence pour respirer.
func speak(delta: float) -> float:
	_speaking = 0.25
	_syllable -= delta
	if _syllable <= 0.0:
		_phrase -= 1
		if _phrase < 0:
			_phrase = randi_range(5, 12)
			_length = randf_range(0.25, 0.6)
			_width = 0.0
		else:
			_length = randf_range(0.11, 0.22)
			_width = randf_range(0.12, 0.44)
			if randf() < 0.14:
				_stress = randf_range(0.25, 0.5)
		_syllable = _length
	# un sourire tend déjà les lèvres : la bouche s'ouvre moins, sinon c'est une grimace
	return _width * sin(clampf(_syllable / _length, 0.0, 1.0) * PI) * (1.0 - 0.6 * _worn[SMILE])


func _process(delta: float) -> void:
	_left -= delta
	_watched -= delta
	_speaking -= delta
	var camera := get_viewport().get_camera_3d()
	var near := camera != null and _body != null and camera.global_position.distance_squared_to(_body.global_position) * pow(camera.fov / 70.0, 2.0) <= 90.0
	if _turn != null:
		_turn.followed = near
	if not near:
		return
	_look(delta)
	_wear(delta)


func _look(delta: float) -> void:
	_hold -= delta
	var fixed := _watched > 0.0 and _turn.facing != Basis()
	if _hold <= 0.0:
		_choose(fixed)
	if fixed:
		_goal = _toward_point()
	if _eyes != null and not _gaze.is_equal_approx(_goal):
		_gaze = _gaze.move_toward(_goal, delta * SACCADE)
		_eyes.set_instance_shader_parameter("gaze", _gaze)
		lids = clampf(_gaze.y * 2.2, 0.0, 0.26)


## Prochaine saccade. Face à quelqu'un : d'un œil à l'autre, parfois la bouche, et de temps en temps ailleurs, surtout en parlant.
func _choose(fixed: bool) -> void:
	if not fixed:
		# le plus souvent de petits écarts, parfois un vrai coup d'œil
		_hold = randf_range(0.2, 0.7) if randf() < 0.3 else randf_range(0.9, 3.4)
		_goal = Vector2(randf_range(-1.0, 1.0), randf_range(-0.6, 0.5)) * IDLE_REACH * (0.22 if randf() < 0.6 else 1.0)
		return
	_away = not _away and randf() < (0.20 if _speaking > 0.0 else 0.07)
	if _away:
		_hold = randf_range(0.35, 0.9)
		_aside = Vector2(randf_range(0.16, 0.32) * (1.0 if randf() < 0.5 else -1.0), randf_range(-0.16, 0.10))
	else:
		_hold = randf_range(0.5, 1.9)
		var spot := randf()
		_aside = Vector2(0.0, -0.065) if spot < 0.2 else Vector2(0.032 if spot < 0.6 else -0.032, 0.0)


## Ce que la tête n'a pas encore rattrapé, les yeux le font.
func _toward_point() -> Vector2:
	var to := _turn.facing.inverse() * (_skeleton.global_transform.affine_inverse() * _point - _turn.eyes)
	var far := to.length()
	if to.z < far * 0.15:
		return Vector2.ZERO                    # derrière lui : il regarde droit devant
	to = to / far
	var shift := _aside if _away else _aside / maxf(far, 0.5)
	# vers la gauche de la personne, puis vers le bas : le sens de la texture
	var aim := Vector2(to.x + shift.x, -to.y - shift.y) * PER_ANGLE
	var over := Vector2(aim.x / SIDE, aim.y / (BELOW if aim.y > 0.0 else ABOVE)).length()
	return aim / maxf(over, 1.0)


func _wear(delta: float) -> void:
	if _left <= 0.0:
		_wish.fill(0.0)
	_stress = maxf(0.0, _stress - delta * 1.6) if _speaking > 0.0 else 0.0
	if _plain and _stress <= 0.0:
		return
	_plain = _left <= 0.0 and _stress <= 0.0
	for i in MOVED.size():
		var goal := _wish[i] + (_stress if i == BROWS else 0.0)
		if absf(_worn[i] - goal) < 0.002 and (goal != 0.0 or _worn[i] == 0.0):
			continue
		var value := lerpf(_worn[i], goal, minf(1.0, delta * 7.0))
		_worn[i] = goal if absf(value - goal) < 0.002 else value
		_plain = _plain and _worn[i] == 0.0
		if i >= MOUTH:
			continue                           # la bouche et le sourire sont posés par Humanoid, avec la parole
		for entry: Array in _parts:
			var slot: int = entry[1][i]
			if slot >= 0:
				(entry[0] as MeshInstance3D).set_blend_shape_value(slot, float(entry[2][i]) + _worn[i])
