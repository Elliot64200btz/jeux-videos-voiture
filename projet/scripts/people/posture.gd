class_name Posture
extends SkeletonModifier3D
## Corps entier posé par cinématique inverse : bassin, dos, tête, pieds et mains vont où on leur dit ; les genoux
## et les coudes suivent. S'applique par-dessus l'animation en cours, avec un poids par membre (0 : l'animation décide).
## Les cibles sont données dans un repère libre (« space » : le personnage lui-même, ou sa voiture), avant = -Z.
## Pied : le point de la semelle sous la cheville. Main : le creux de la paume, doigts vers -Z, dos de la main vers +Y.

const LEFT := 0
const RIGHT := 1
const LEGS := [["LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase"], ["RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"]]
const ARMS := [["LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand", "LeftHandFinger1", "LThumb"],
	["RightShoulder", "RightArm", "RightForeArm", "RightHand", "RightHandFinger1", "RThumb"]]
const BACK := ["LowerBack", "Spine", "Spine1"]
const NECK := ["Neck", "Neck1", "Head"]
const FLIP := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1))   # le squelette regarde vers +Z

static var _bodies := {}                    # mesures du squelette, une fois par sexe

static var _shoes := {}                    # contours déjà mesurés

var space := Transform3D.IDENTITY           # repère des cibles, vu du personnage
var size := 1.0                             # échelle du personnage
var heel := 0.066                           # talon derrière la cheville
var outline := PackedVector3Array()         # points d'appui de la chaussure (voir _supports)
var sole := 0.0                             # épaisseur de la semelle sous le pied nu
var hips := Transform3D.IDENTITY            # bassin : position du bassin et rotation (droit = identité)
var hips_w := 0.0
var spine := Vector3.ZERO                   # dos par rapport au bassin : penché en avant, tourné à gauche, penché à gauche
var spine_w := 0.0
var lift := Transform3D.IDENTITY            # déplacement du bassin de l'animation (penché, abaissé), autour du sol
var add_lean := Vector3.ZERO                # ajout au dos de l'animation, quel que soit son poids
var gaze := Basis.IDENTITY                  # orientation de la tête
var gaze_w := 0.0
var feet := [Transform3D.IDENTITY, Transform3D.IDENTITY]
var feet_w := [0.0, 0.0]
var toes := [0.0, 0.0]                      # orteils pliés (radians)
var knees := [Vector3.ZERO, Vector3.ZERO]   # point vers lequel plie chaque genou
var hands := [Transform3D.IDENTITY, Transform3D.IDENTITY]
var hands_w := [0.0, 0.0]
var elbows := [Vector3.ZERO, Vector3.ZERO]
var grip := [0.0, 0.0]                      # doigts refermés (0 à 1)
var grip_w := [0.0, 0.0]
var head_size := 1.0                        # 0 : tête cachée (vue de l'intérieur)
var before := Callable()                    # appelé juste avant la pose, pour calculer les cibles de l'image
var gap := 0.0                              # écart entre la main la plus loin et sa cible (essais)
var head := Vector3.ZERO                    # la tête telle qu'elle vient d'être posée, dans le repère du personnage

var _s: Skeleton3D
var _b := {}                                # mesures et numéros des os


## Mesures du corps au repos : longueurs, numéros des os, orientation des mains.
static func measure(s: Skeleton3D, gender: String) -> Dictionary:
	if _bodies.has(gender):
		return _bodies[gender]
	var b := {"bone": {}, "rest": {}}
	for i in s.get_bone_count():
		b["bone"][s.get_bone_name(i)] = i
		b["rest"][s.get_bone_name(i)] = s.get_bone_global_rest(i)
	var at := func(bone: String) -> Vector3: return b["rest"][bone].origin
	b["hip"] = at.call("LeftUpLeg") - at.call("Hips")
	b["thigh"] = at.call("LeftUpLeg").distance_to(at.call("LeftLeg"))
	b["shin"] = at.call("LeftLeg").distance_to(at.call("LeftFoot"))
	b["ankle"] = at.call("LeftFoot").y
	b["ball"] = at.call("LeftToeBase").z - at.call("LeftFoot").z
	b["upper"] = at.call("LeftArm").distance_to(at.call("LeftForeArm"))
	b["fore"] = at.call("LeftForeArm").distance_to(at.call("LeftHand"))
	b["palm"] = at.call("LeftHand").distance_to(at.call("LeftHandFinger1"))
	b["hips_y"] = at.call("Hips").y
	for i in 2:
		var hand: Vector3 = at.call(ARMS[i][3])
		var ahead: Vector3 = (at.call(ARMS[i][4]) - hand).normalized()
		var thumb: Vector3 = at.call(ARMS[i][5]) + b["rest"][ARMS[i][5]].basis.y * 0.05 - hand
		var side := (thumb - ahead * thumb.dot(ahead)).normalized()
		# dos de la main : opposé à la paume, vers laquelle le pouce et les doigts se referment
		var up := side.cross(ahead) if i == LEFT else ahead.cross(side)
		b["hand%d" % i] = Basis(up.cross(-ahead), up, -ahead).inverse() * (b["rest"][ARMS[i][3]] as Transform3D).basis
	_bodies[gender] = b
	return b


func setup(s: Skeleton3D, gender: String) -> void:
	_s = s
	_b = measure(s, gender)


func body() -> Dictionary:
	return _b


## Chaussure portée : ses points d'appui donnent l'épaisseur de la semelle et l'arrière du talon.
func wear(shoe: MeshInstance3D, exact: bool) -> void:
	var active := []
	var key := str(shoe.mesh.get_rid().get_id())
	if exact:
		for i in shoe.get_blend_shape_count():
			var w := snappedf(shoe.get_blend_shape_value(i), 0.2)
			if w != 0.0:
				active.append([i, w])
				key += "|%d:%.1f" % [i, w]
	if not _shoes.has(key):
		_shoes[key] = _supports(shoe, active)
	outline = _shoes[key]
	var low := INF
	for q in outline:
		low = minf(low, q.y)
	sole = -low - float(_b["ankle"])
	heel = 0.03
	for q in outline:
		if q.y - low < 0.02:
			heel = maxf(heel, -q.x)


## Points d'une chaussure qui peuvent toucher le sol, autour de la cheville et dans les axes du squelette au repos :
## (vers la pointe, hauteur, part qui suit la jambe : l'arrière de certaines chaussures plie avec la cheville).
func _supports(shoe: MeshInstance3D, active: Array) -> PackedVector3Array:
	var arrays := shoe.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per: int = bones.size() / points.size()
	var shapes: Array = shoe.mesh.surface_get_blend_shape_arrays(0) if not active.is_empty() else []
	var relative: bool = (shoe.mesh as ArrayMesh).blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
	var rest: Transform3D = _b["rest"][LEGS[LEFT][2]]
	var bind := rest.affine_inverse()
	var shin := -1
	for i in shoe.skin.get_bind_count():
		var named := str(shoe.skin.get_bind_name(i))
		if named == "":
			named = _s.get_bone_name(shoe.skin.get_bind_bone(i))
		if named == LEGS[LEFT][2]:
			bind = shoe.skin.get_bind_pose(i)
		elif named == LEGS[LEFT][1]:
			shin = i
	var all := PackedVector3Array()
	var low := INF
	for i in points.size():
		var p := points[i]
		if p.x * rest.origin.x < 0.0:
			continue
		var base := p
		for a: Array in active:
			var other: Vector3 = shapes[a[0]][Mesh.ARRAY_VERTEX][i]
			p += (other if relative else other - base) * float(a[1])
		var follow := 0.0
		for k in per:
			if bones[i * per + k] == shin:
				follow += weights[i * per + k]
		var q := rest.basis * (bind * p)
		all.append(Vector3(q.z, q.y, follow))
		low = minf(low, q.y)
	var near := PackedVector3Array()
	for q in all:
		if q.y < low + 0.045:
			near.append(q)
	# ne garde que ceux qui touchent en premier, pour quelques inclinaisons du pied et de la jambe
	var kept := {}
	for foot: float in [0.0, 0.2, 0.4, 0.6, 0.8]:
		for leg: float in [0.2, 0.5, 0.8, 1.1]:
			var best := Vector3.ZERO
			var least := INF
			for q in near:
				var y := lerpf(q.y * cos(foot) + q.x * sin(foot), q.y * cos(leg) + q.x * sin(leg), q.z)
				if y < least:
					least = y
					best = q
			kept[best] = true
	return PackedVector3Array(kept.keys())


## Pose actuelle des os, dite dans le repère des cibles : l'inverse de apply(). Sert à enchaîner sans saut.
func read(of: Transform3D) -> Array:
	var to := (Transform3D(FLIP * size, Vector3.ZERO).affine_inverse()) * of
	var back := to.affine_inverse()
	var turn := (FLIP * of.basis.orthonormalized()).inverse()
	var rest: Dictionary = _b["rest"]
	var global := func(n: String) -> Transform3D: return _s.get_bone_global_pose(_bone(n)).orthonormalized()
	var root: Transform3D = global.call("Hips")
	var own := root.basis * (rest["Hips"] as Transform3D).basis.inverse()
	var chest: Basis = own.inverse() * (global.call("Spine1") as Transform3D).basis * (rest["Spine1"] as Transform3D).basis.inverse()
	var e := chest.get_euler()
	var pose := [Transform3D(turn * own * FLIP, back * root.origin), Vector3(e.x, e.y, -e.z),
		turn * (global.call("Head") as Transform3D).basis * (rest["Head"] as Transform3D).basis.inverse() * FLIP]
	for i in 2:
		var foot: Transform3D = global.call(LEGS[i][2])
		var flat := foot.basis * (rest[LEGS[i][2]] as Transform3D).basis.inverse()
		pose.append(Transform3D(turn * flat * FLIP, back * (foot.origin - flat * Vector3(0, float(_b["ankle"]) + sole, 0))))
		pose.append(back * (global.call(LEGS[i][1]) as Transform3D).origin)
		var hand: Transform3D = global.call(ARMS[i][3])
		var frame := hand.basis * (_b["hand%d" % i] as Basis).inverse()
		pose.append(Transform3D(turn * frame, back * (hand.origin - frame * Vector3(0, 0.028, float(_b["palm"]) * 0.80))))
		pose.append(back * (global.call(ARMS[i][2]) as Transform3D).origin)
		pose.append(0.3)
	return pose


## Les cibles en cours, au même format que read().
func targets() -> Array:
	var pose := [hips, spine, gaze]
	for i in 2:
		pose.append_array([feet[i], knees[i], hands[i], elbows[i], grip[i]])
	return pose


## Part d'une pose lue plus tôt vers les cibles en cours : t = 0, la pose lue ; t = 1, les cibles.
func mix(from: Array, t: float) -> void:
	hips = (from[0] as Transform3D).interpolate_with(hips, t) if hips_w > 0.0 else from[0]
	spine = (from[1] as Vector3).lerp(spine, t) if spine_w > 0.0 else from[1]
	gaze = Basis((from[2] as Basis).get_rotation_quaternion().slerp(gaze.get_rotation_quaternion(), t)) if gaze_w > 0.0 else from[2]
	hips_w = maxf(hips_w, 1.0 - t)
	spine_w = maxf(spine_w, 1.0 - t)
	gaze_w = maxf(gaze_w, 1.0 - t)
	for i in 2:
		var at := 3 + i * 5
		feet[i] = (from[at] as Transform3D).interpolate_with(feet[i], t) if feet_w[i] > 0.0 else from[at]
		knees[i] = (from[at + 1] as Vector3).lerp(knees[i], t) if feet_w[i] > 0.0 else from[at + 1]
		hands[i] = (from[at + 2] as Transform3D).interpolate_with(hands[i], t) if hands_w[i] > 0.0 else from[at + 2]
		elbows[i] = (from[at + 3] as Vector3).lerp(elbows[i], t) if hands_w[i] > 0.0 else from[at + 3]
		feet_w[i] = maxf(feet_w[i], 1.0 - t)
		hands_w[i] = maxf(hands_w[i], 1.0 - t)


## Tout revient à l'animation.
func release() -> void:
	hips_w = 0.0
	spine_w = 0.0
	gaze_w = 0.0
	add_lean = Vector3.ZERO
	lift = Transform3D.IDENTITY
	for i in 2:
		feet_w[i] = 0.0
		hands_w[i] = 0.0
		grip_w[i] = 0.0


func _process_modification_with_delta(delta: float) -> void:
	if before.is_valid():
		before.call(delta)
	apply()


## Pose les os. Appelée hors du modificateur, elle fige la pose dans le squelette.
func apply() -> void:
	if _s == null:
		return
	var to := (Transform3D(FLIP * size, Vector3.ZERO).affine_inverse()) * space        # cible -> squelette
	var turn := FLIP * space.basis.orthonormalized()                                    # orientation d'un repère
	_trunk(to, turn)
	for i in 2:
		_leg(i, to, turn)
	gap = 0.0
	for i in 2:
		_arm(i, to, turn)
	head = FLIP * _s.get_bone_global_pose(_b["bone"]["Head"]).origin * size
	if head_size < 1.0:
		_s.set_bone_pose_scale(_b["bone"]["Head"], Vector3.ONE * maxf(head_size, 0.001))


func _bone(bone: String) -> int:
	return _b["bone"][bone]


func _trunk(to: Transform3D, turn: Basis) -> void:
	var root := _bone("Hips")
	if lift != Transform3D.IDENTITY:
		var own := Transform3D(FLIP * size, Vector3.ZERO)
		_s.set_bone_global_pose(root, own.affine_inverse() * lift * own * _s.get_bone_global_pose(root))
	if hips_w > 0.0:
		var now := _s.get_bone_global_pose(root)
		var rest: Transform3D = _b["rest"]["Hips"]
		var goal := Transform3D(turn * hips.basis * FLIP * rest.basis, to * hips.origin)
		_s.set_bone_global_pose(root, now.interpolate_with(goal, hips_w))
	if spine_w > 0.0 or add_lean != Vector3.ZERO:
		# rotation répartie sur trois vertèbres, dans le repère du bassin
		var third := (spine * spine_w + add_lean) / 3.0
		var own := _s.get_bone_global_pose(root).basis * (_b["rest"]["Hips"] as Transform3D).basis.inverse()
		var bend := Basis(own.x.normalized(), third.x) * Basis(own.y.normalized(), third.y) * Basis(own.z.normalized(), -third.z)
		var parent := root
		var parent_rest: Transform3D = _b["rest"]["Hips"]
		for n: String in BACK:
			var bone := _bone(n)
			var rest: Transform3D = _b["rest"][n]
			var up := _s.get_bone_global_pose(parent)
			var local := parent_rest.affine_inverse() * rest
			var straight := up * local
			var now := _s.get_bone_global_pose(bone)
			var goal := now.basis.orthonormalized().slerp((bend * straight.basis).orthonormalized(), spine_w) if spine_w > 0.0 else now.basis
			if spine_w < 1.0 and add_lean != Vector3.ZERO:
				goal = goal.orthonormalized().slerp((bend * now.basis).orthonormalized(), 1.0 - spine_w)
			now.basis = goal
			_s.set_bone_global_pose(bone, now)
			parent = bone
			parent_rest = rest
	if gaze_w > 0.0:
		var head := _bone("Head")
		var goal := (turn * gaze * FLIP * (_b["rest"]["Head"] as Transform3D).basis).orthonormalized()
		for i in 3:
			var now := _s.get_bone_global_pose(head).basis.orthonormalized()
			var missing := (goal * now.inverse()).get_rotation_quaternion()
			var bone := _bone(NECK[i])
			var pose := _s.get_bone_global_pose(bone)
			pose.basis = Basis(Quaternion.IDENTITY.slerp(missing, gaze_w / float(3 - i))) * pose.basis
			_s.set_bone_global_pose(bone, pose)


## Deux segments de longueur l1 et l2, de « from » vers « to », pliés du côté de « pole » : [milieu, bout, côté].
static func bend(from: Vector3, to: Vector3, pole: Vector3, l1: float, l2: float) -> Array:
	var d := to - from
	var far := clampf(d.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.9985)
	var way := d.normalized()
	var x := (l1 * l1 - l2 * l2 + far * far) / (2.0 * far)
	var h := sqrt(maxf(0.0, l1 * l1 - x * x))
	var side := pole - from
	side -= way * side.dot(way)
	side = side.normalized() if side.length() > 0.0001 else way.cross(Vector3.RIGHT).normalized()
	return [from + way * x + side * h, from + way * far, side, way]


func _pose(bone: int, basis_: Basis, at: Vector3) -> void:
	_s.set_bone_global_pose(bone, Transform3D(basis_, at))


## Orientation d'un os dont Y va vers le suivant, X étant la charnière.
static func _along(way: Vector3, hinge: Vector3) -> Basis:
	var x := (hinge - way * hinge.dot(way)).normalized()
	return Basis(x, way, x.cross(way))


func _leg(i: int, to: Transform3D, turn: Basis) -> void:
	var w: float = feet_w[i]
	if w <= 0.0:
		return
	var names: Array = LEGS[i]
	var up := _bone(names[0])
	var knee := _bone(names[1])
	var foot := _bone(names[2])
	var goal: Transform3D = feet[i]
	var rest: Transform3D = _b["rest"][names[2]]
	var root := _s.get_bone_global_pose(up).origin
	var flat := turn * goal.basis * FLIP
	var ankle := to * goal.origin + flat * Vector3(0, float(_b["ankle"]) + sole, 0)
	var pole := to * (knees[i] as Vector3)
	var basis_ := flat * rest.basis
	if w < 1.0:
		var now := _s.get_bone_global_pose(foot)
		ankle = now.origin.lerp(ankle, w)
		pole = _s.get_bone_global_pose(knee).origin.lerp(pole, w)
		basis_ = now.basis.orthonormalized().slerp(basis_.orthonormalized(), w)
	var limb := bend(root, ankle, pole, _b["thigh"], _b["shin"])
	var hinge: Vector3 = (limb[2] as Vector3).cross(limb[3])
	_pose(up, _along((limb[0] - root).normalized(), hinge), root)
	_pose(knee, _along((limb[1] - limb[0]).normalized(), hinge), limb[0])
	_pose(foot, basis_, limb[1])
	if float(toes[i]) != 0.0:
		var toe := _bone(names[3])
		var pose := _s.get_bone_global_pose(toe)
		pose.basis = Basis((flat * Vector3.RIGHT).normalized(), -float(toes[i]) * w) * pose.basis
		_s.set_bone_global_pose(toe, pose)


func _arm(i: int, to: Transform3D, turn: Basis) -> void:
	var w: float = hands_w[i]
	var names: Array = ARMS[i]
	if w > 0.0:
		var collar := _bone(names[0])
		var arm := _bone(names[1])
		_s.set_bone_pose_rotation(collar, _s.get_bone_pose_rotation(collar).slerp(_s.get_bone_rest(collar).basis.get_rotation_quaternion(), w))
		var fore := _bone(names[2])
		var hand := _bone(names[3])
		var goal: Transform3D = hands[i]
		var frame := turn * goal.basis
		var basis_: Basis = frame * (_b["hand%d" % i] as Basis)
		var wrist := to * goal.origin + frame * Vector3(0, 0.028, float(_b["palm"]) * 0.80)
		var pole := to * (elbows[i] as Vector3)
		if w < 1.0:
			var now := _s.get_bone_global_pose(hand)
			wrist = now.origin.lerp(wrist, w)
			pole = _s.get_bone_global_pose(fore).origin.lerp(pole, w)
			basis_ = now.basis.orthonormalized().slerp(basis_.orthonormalized(), w)
		var root := _s.get_bone_global_pose(arm).origin
		var length: float = float(_b["upper"]) + float(_b["fore"])
		var far := root.distance_to(wrist)
		if far > length * 0.93:
			# bras presque tendu : l'épaule s'avance
			var pose := _s.get_bone_global_pose(collar)
			var a := (root - pose.origin).normalized()
			var c := (wrist - pose.origin).normalized()
			var axis := a.cross(c)
			if axis.length() > 0.01:
				var reach := clampf((far - length * 0.93) / 0.075, 0.0, 1.0) * 0.42
				pose.basis = Basis(axis.normalized(), minf(reach, a.angle_to(c))) * pose.basis
				_s.set_bone_global_pose(collar, pose)
				root = _s.get_bone_global_pose(arm).origin
		var limb := bend(root, wrist, pole, _b["upper"], _b["fore"])
		var hinge: Vector3 = (limb[2] as Vector3).cross(limb[3])
		var up_way: Vector3 = (limb[0] - root).normalized()
		var fore_way: Vector3 = (limb[1] - limb[0]).normalized()
		_pose(arm, _along(up_way, hinge), root)
		# l'avant-bras partage la torsion du poignet
		var fore_basis := _along(fore_way, hinge)
		var rest_local: Basis = (_b["rest"][names[2]] as Transform3D).basis.inverse() * (_b["rest"][names[3]] as Transform3D).basis
		var across := (basis_ * rest_local.inverse()).x
		across = (across - fore_way * across.dot(fore_way))
		if across.length() > 0.1:
			var twist := fore_basis.x.signed_angle_to(across.normalized(), fore_way)
			fore_basis = Basis(fore_way, clampf(twist, -2.4, 2.4) * 0.55) * fore_basis
		_pose(fore, fore_basis, limb[0])
		_pose(hand, basis_, limb[1])
		gap = maxf(gap, wrist.distance_to(limb[1]) * size)
	if float(grip_w[i]) > 0.0:
		var close: float = grip[i]
		for entry: Array in [[names[4], 1.25], [names[5], 0.55]]:
			var bone := _bone(entry[0])
			var pose := _s.get_bone_pose_rotation(bone)
			var curl := (_s.get_bone_rest(bone).basis * Basis(Vector3.RIGHT, close * float(entry[1]))).get_rotation_quaternion()
			_s.set_bone_pose_rotation(bone, pose.slerp(curl, grip_w[i]))
