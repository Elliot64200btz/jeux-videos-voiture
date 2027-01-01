extends Node3D
## Une porte qui s'ouvre : le couloir sombre, le battant, et l'habitant sur le seuil.

var npc: NPC
var _leaf: Node3D
var _yaw := 0.0


## door : une porte de Village.doors (place du seuil et orientation) ; mood : l'humeur de l'habitant.
func open(job: Job, door: Dictionary, look: Dictionary, mood := "content") -> void:
	job.add_child(self)
	_yaw = door["yaw"]
	var face := Basis(Vector3.UP, _yaw)
	var dark := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.03, 2.22)
	dark.mesh = quad
	dark.material_override = JobProps.paint(Color(0.012, 0.010, 0.009), 1.0)
	dark.layers = 2
	add_child(dark)
	dark.global_transform = Transform3D(face, door["sill"] + face * Vector3(0, 1.13, 0.028))
	_leaf = JobProps.put(self, "battant", door["sill"] + face * Vector3(-0.52, 0.02, 0.03), _yaw)
	_leaf.create_tween().tween_property(_leaf, "rotation:y", _yaw - 1.75, 0.5).set_trans(Tween.TRANS_SINE)
	Son.play_at("porte_ouvre", door["at"], -4.0, 0.8)
	npc = job.person("", look, door["sill"] + face * Vector3(0.05, 0.10, 0.22), _yaw + PI)
	npc.converse(3.0, mood)


func shut() -> void:
	npc.queue_free()
	Son.play_at("porte_ferme", _leaf.global_position, -6.0, 0.8)
	var t := _leaf.create_tween()
	t.tween_property(_leaf, "rotation:y", _yaw, 0.45)
	t.tween_callback(queue_free)
