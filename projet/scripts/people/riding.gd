extends Driving
## Quelqu'un assis à droite : même assise que le conducteur, de l'autre côté, les pieds à plat et les mains sur les cuisses.

var glance := 0.0                           # tête tournée (radians, positif vers la gauche : le conducteur)
var nod := 0.0                              # tête baissée


func _watch(_delta: float) -> void:
	pass


func place() -> void:
	super()
	who.position.x = -cockpit.x
	rig.space = who.transform.affine_inverse()


func pose() -> void:
	super()
	var x := -cockpit.x
	var breath := sin(_time * BREATH) * 0.008
	rig.hips.origin.x = x
	rig.spine = Vector3(float(fit["curl"]) + breath, glance * 0.18, 0.0)
	rig.gaze = Basis(Vector3.UP, glance) * Basis(Vector3.RIGHT, -float(fit["nod"]) - nod)
	var flat: Transform3D = _feet["rest"]
	var shoulder: Vector2 = fit["shoulder"]
	var hips: Vector2 = fit["hips"]
	for i in 2:
		var way := -1.0 if i == Posture.LEFT else 1.0
		rig.feet[i] = Transform3D(Basis(Vector3.UP, -way * 0.06) * flat.basis, Vector3(x + way * 0.115, flat.origin.y, flat.origin.z + 0.05))
		rig.knees[i] = rig.feet[i].origin + Vector3(way * 0.05, 0.55, 0.12)
		# paume sur la cuisse, doigts vers le genou
		rig.hands[i] = Transform3D(Basis(Vector3.UP, way * 0.35) * Basis(Vector3.RIGHT, 0.10), Vector3(x + way * 0.125, hips.y + 0.125, hips.x - 0.30))
		rig.elbows[i] = Vector3(x + way * 0.40, shoulder.y - 0.45, shoulder.x + 0.05)
		rig.grip[i] = 0.25


## Installe quelqu'un à la place du passager de cette voiture, dont il est l'enfant.
static func ride(person: Humanoid, model: CarModel) -> Driving:
	person.drive(model)
	var seat: Driving = load("res://scripts/people/riding.gd").new(person, model)
	person.driving = seat
	seat.place()
	seat.pose()
	person.posture().before = seat.update
	person.posture().active = true
	return seat
