class_name Motion
extends RefCounted
## Mouvement réglé à la main : chaque partie du corps passe par des positions à des instants donnés, reliées en
## douceur. Une partie absente reste à l'animation captée. Joué par-dessus elle, à travers Posture.
##
## Parties : « bassin » [x, y, z, penché en avant, tourné à gauche, penché à gauche], « dos » [penché, tourné, penché de côté],
## « tete » [baissée, tournée à gauche], « pied_g » et « pied_d » [x, y, z, pointe levée, pointe à gauche] (semelle sous la
## cheville), « main_g » et « main_d » [x, y, z, doigts levés, doigts vers la gauche, paume tournée], « genou_g », « coude_g »…
## [x, y, z] : point vers lequel plie l'articulation, « prise_g » et « prise_d » [doigts fermés].
## Avant = -Z, gauche = -X. Mètres pour un homme de taille moyenne (« unit » met à l'échelle), angles en radians.

const SIDES := ["g", "d"]

var parts := {}                             # partie -> [[instant, valeurs]…]
var length := 0.0


static func of(score: Dictionary) -> Motion:
	var m := Motion.new()
	for part: String in score:
		for k: Array in score[part]:
			m.key(part, k[0], k[1])
	return m


func key(part: String, t: float, v: Array) -> void:
	if not parts.has(part):
		parts[part] = []
	parts[part].append([t, v])
	length = maxf(length, t)


## Valeurs d'une partie à un instant : courbe douce, à plat entre deux positions égales.
func at(part: String, t: float) -> Array:
	var keys: Array = parts[part]
	if t <= float(keys[0][0]) or keys.size() == 1:
		return keys[0][1]
	if t >= float(keys[-1][0]):
		return keys[-1][1]
	var i := 0
	while float(keys[i + 1][0]) < t:
		i += 1
	var a: Array = keys[i][1]
	var b: Array = keys[i + 1][1]
	var span: float = float(keys[i + 1][0]) - float(keys[i][0])
	var x := (t - float(keys[i][0])) / span
	var x2 := x * x
	var x3 := x2 * x
	var out := []
	for n in a.size():
		var p: float = a[n]
		var q: float = b[n]
		out.append(p * (2.0 * x3 - 3.0 * x2 + 1.0) + q * (3.0 * x2 - 2.0 * x3)
			+ (_pace(keys, i, n) * (x3 - 2.0 * x2 + x) + _pace(keys, i + 1, n) * (x3 - x2)) * span)
	return out


## Orientation d'un pied ou d'une main (à partir de la quatrième valeur), par le plus court chemin.
func turn_at(part: String, t: float) -> Basis:
	var keys: Array = parts[part]
	var i := 0
	while i < keys.size() - 2 and float(keys[i + 1][0]) < t:
		i += 1
	var a: Array = keys[i][1]
	if keys.size() == 1:
		return _turned(a)
	var b: Array = keys[i + 1][1]
	var x := clampf((t - float(keys[i][0])) / maxf(0.001, float(keys[i + 1][0]) - float(keys[i][0])), 0.0, 1.0)
	return Basis(_turned(a).get_rotation_quaternion().slerp(_turned(b).get_rotation_quaternion(), smoothstep(0.0, 1.0, x)))


static func _turned(v: Array) -> Basis:
	return turned(v[3], v[4], v[5] if v.size() > 5 else 0.0)


## Le même mouvement vu dans un miroir : l'autre portière.
func mirrored() -> Motion:
	var m := Motion.new()
	for part: String in parts:
		var kind := part.trim_suffix("_g").trim_suffix("_d")
		var other := part
		if part.ends_with("_g"):
			other = kind + "_d"
		elif part.ends_with("_d"):
			other = kind + "_g"
		for k: Array in parts[part]:
			m.key(other, k[0], Moves.mirror(kind, k[1]))
	return m


## Vitesse de passage à une position : nulle aux bouts et aux demi-tours, pour ne jamais dépasser.
static func _pace(keys: Array, i: int, n: int) -> float:
	if i == 0 or i == keys.size() - 1:
		return 0.0
	var before: float = (float(keys[i][1][n]) - float(keys[i - 1][1][n])) / maxf(0.001, float(keys[i][0]) - float(keys[i - 1][0]))
	var after: float = (float(keys[i + 1][1][n]) - float(keys[i][1][n])) / maxf(0.001, float(keys[i + 1][0]) - float(keys[i][0]))
	if before * after <= 0.0:
		return 0.0
	return 2.0 * before * after / (before + after)


static func turned(pitch: float, yaw: float, roll := 0.0) -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)


## Pose le corps à cet instant. « unit » : taille du personnage par rapport au modèle ; « w » : part du mouvement.
func play(rig: Posture, t: float, w := 1.0, unit := 1.0) -> void:
	if parts.has("bassin"):
		var v := at("bassin", t)
		rig.hips = Transform3D(turned(-float(v[3]), v[4], v[5]), Vector3(v[0], v[1], v[2]) * unit)
		rig.hips_w = w
	if parts.has("dos"):
		var v := at("dos", t)
		rig.spine = Vector3(v[0], v[1], v[2])
		rig.spine_w = w
	if parts.has("tete"):
		var v := at("tete", t)
		rig.gaze = turned(-float(v[0]), v[1])
		rig.gaze_w = w
	for i in 2:
		var side: String = SIDES[i]
		var way := -1.0 if i == 0 else 1.0
		if parts.has("pied_" + side):
			var v := at("pied_" + side, t)
			var foot := turn_at("pied_" + side, t)
			rig.feet[i] = Transform3D(foot, Vector3(v[0], v[1], v[2]) * unit)
			rig.feet_w[i] = w
			rig.toes[i] = -minf(0.0, v[3]) * 0.8
			if parts.has("genou_" + side):
				var k := at("genou_" + side, t)
				rig.knees[i] = Vector3(k[0], k[1], k[2]) * unit
			else:
				rig.knees[i] = rig.feet[i].origin + Basis(Vector3.UP, foot.get_euler().y) * Vector3(way * 0.08, 0.55, -1.2)
		if parts.has("main_" + side):
			var v := at("main_" + side, t)
			rig.hands[i] = Transform3D(turn_at("main_" + side, t), Vector3(v[0], v[1], v[2]) * unit)
			rig.hands_w[i] = w
			if parts.has("coude_" + side):
				var k := at("coude_" + side, t)
				rig.elbows[i] = Vector3(k[0], k[1], k[2]) * unit
			else:
				rig.elbows[i] = rig.hips * Vector3(way * 0.55, 0.10, 0.45)
		if parts.has("prise_" + side):
			rig.grip[i] = at("prise_" + side, t)[0]
			rig.grip_w[i] = w
