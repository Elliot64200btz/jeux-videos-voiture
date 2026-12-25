class_name FaceLife
extends Node
## Visage vivant : le regard saute d'un point à un autre, et une expression peut passer sur le visage. De près seulement.

## De combien bougent les curseurs du visage pour chaque expression.
const FEELINGS := {
	"concentre": {"fronce": 1.0, "sourcils": -0.35, "paupieres": 0.2},
	"etonne": {"sourcils": 1.1, "yeux_taille": 0.55, "parle": 0.30},
	"content": {"sourire": 0.85, "sourcils": 0.15, "paupieres": 0.15},
	"inquiet": {"inquiet": 1.0, "yeux_taille": 0.2, "sourcils": 0.15},
}
const MOVED := ["fronce", "inquiet", "sourcils", "paupieres", "yeux_taille", "parle", "sourire"]
const REACH := 0.045                        # plus grand écart du regard, sur la texture de l'œil

var _body: Node3D
var _parts: Array = []                      # [maillage, {curseur: [numéro, valeur au repos]}]
var _eyes: MeshInstance3D
var _gaze := Vector2.ZERO
var _goal := Vector2.ZERO
var _hold := 1.0                            # temps avant la prochaine saccade
var _left := 0.0                            # temps qui reste à l'expression
var _force := 0.0
var _feeling := {}


## À rappeler chaque fois que le personnage est reconstruit.
func setup(body: Node3D, skeleton: Skeleton3D) -> void:
	_body = body
	_parts.clear()
	_eyes = null
	_force = 0.0
	_left = 0.0
	for child in skeleton.get_children():
		var part := child as MeshInstance3D
		if part == null:
			continue
		if part.name == "eyes":
			_eyes = part
		var found := {}
		for i in part.get_blend_shape_count():
			var shape := str(part.mesh.get_blend_shape_name(i))
			if shape in MOVED:
				found[shape] = [i, 0.0]
		if not found.is_empty():
			_parts.append([part, found])


## Une expression pendant « seconds », puis le visage revient au repos.
func feel(nom: String, seconds: float) -> void:
	if not FEELINGS.has(nom):
		return
	if _force <= 0.0:
		for entry in _parts:
			var part: MeshInstance3D = entry[0]
			for shape: String in entry[1]:
				entry[1][shape][1] = part.get_blend_shape_value(entry[1][shape][0])
	else:
		_wear(0.0)
	_feeling = FEELINGS[nom]
	_left = seconds


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or _body == null or camera.global_position.distance_squared_to(_body.global_position) * pow(camera.fov / 70.0, 2.0) > 90.0:
		return
	_hold -= delta
	if _hold <= 0.0:
		# le plus souvent de petits écarts, parfois un vrai coup d'œil
		_hold = randf_range(0.2, 0.7) if randf() < 0.3 else randf_range(0.9, 3.4)
		_goal = Vector2(randf_range(-1.0, 1.0), randf_range(-0.6, 0.5)) * REACH * (0.22 if randf() < 0.6 else 1.0)
	if _eyes != null and _gaze != _goal:
		_gaze = _gaze.move_toward(_goal, delta * 1.3)
		_eyes.set_instance_shader_parameter("gaze", _gaze)
	if _left > 0.0 or _force > 0.0:
		_left -= delta
		_force = move_toward(_force, 1.0 if _left > 0.0 else 0.0, delta * 3.5)
		_wear(_force)


func _wear(force: float) -> void:
	for entry in _parts:
		var part: MeshInstance3D = entry[0]
		for shape: String in entry[1]:
			if _feeling.has(shape):
				var spot: Array = entry[1][shape]
				var value: float = float(spot[1]) + float(_feeling[shape]) * smoothstep(0.0, 1.0, force)
				# la bouche parle et sourit aussi toute seule : on garde le plus fort des deux
				part.set_blend_shape_value(spot[0], maxf(value, part.get_blend_shape_value(spot[0])) if shape in ["parle", "sourire"] else value)
