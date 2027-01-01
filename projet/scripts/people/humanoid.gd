class_name Humanoid
extends Node3D
## Personnage réaliste (MakeHuman), animé par des mouvements captés sur de vraies personnes
## (base Carnegie Mellon). Il regarde vers -Z. Fabriqué par outils/make_people.py.

const TEXTURES := "res://assets/people/textures/"
const GENDERS := ["male", "female"]
const GENDER_NAMES := ["Homme", "Femme"]
const SKIN_NAMES := ["Très claire", "Claire", "Mate", "Brune", "Foncée", "Dorée"]
const EYES := ["brown", "blue", "green", "grey"]
const EYE_NAMES := ["Marron", "Bleus", "Verts", "Gris"]
const HAIRS := [Color(0.09, 0.07, 0.06), Color(0.30, 0.18, 0.10), Color(0.55, 0.37, 0.20), Color(0.92, 0.76, 0.46), Color(0.70, 0.68, 0.66), Color(0.68, 0.27, 0.11)]
const HAIR_NAMES := ["Noirs", "Bruns", "Châtains", "Blonds", "Gris", "Roux"]
const HAIR_STYLES := {
	"male": ["Courts", "Mi-longs", "Longs", "Queue de cheval", "Frisés", "Rasés", "Casquette", "Coiffés en arrière", "Chapeau", "Casque intégral"],
	"female": ["Courts", "Carré", "Longs", "Queue de cheval", "Frisés", "Rasés", "Casquette", "Tresse", "Chapeau", "Casque intégral"],
}
const HAIR_MESHES := {
	"male": ["short02", "short01", "long01", "ponytail01", "afro01", "", "", "short04", "", ""],
	"female": ["short03", "bob01", "long01", "ponytail01", "afro01", "", "", "braid01", "", ""],
}
const SHAVED := 5
const CAP := 6
const HAT := 8
const HELMET := 9
const OUTFITS := {
	"male": ["tshirt", "chemise", "veste", "salopette", "rayee", "manches", "costume", "pilote", "cuir"],
	"female": ["tshirt", "chemise", "veste", "salopette", "sport", "short", "costume", "pilote", "cuir"],
}
## Tenues taillées sur le patron d'une autre : mêmes formes, même peau cachée dessous, autre matière.
const CUT := {"pilote": "veste", "cuir": "veste"}
## Tissu du haut et du bas de chaque tenue (trames photographiées).
const FABRICS := {
	"tshirt": ["jersey", "denim"], "chemise": ["popeline", "denim"], "veste": ["denim", "denim"], "salopette": ["denim", "denim"],
	"rayee": ["popeline", "denim"], "manches": ["sweat", "denim"], "costume": ["laine", "laine"], "sport": ["jersey", "jersey"],
	"short": ["jersey", "denim"], "cuir": ["cuir", "denim"],
}
const OUTFIT_NAMES := {
	"male": ["T-shirt et jean", "Chemise et jean", "Veste de travail", "Salopette", "Chemise rayée", "Manches longues", "Costume cravate", "Combinaison de pilote", "Blouson en cuir"],
	"female": ["T-shirt et jean", "Chemise et jupe", "Veste de travail", "Salopette", "Tenue de sport", "T-shirt et short", "Costume cravate", "Combinaison de pilote", "Blouson en cuir"],
}
const SHOES := {
	"male": {"tshirt": "shoes02", "chemise": "shoes04", "rayee": "shoes01", "veste": "shoes04", "salopette": "shoes03", "manches": "shoes01", "costume": "shoes04", "pilote": "shoes03", "cuir": "shoes04"},
	"female": {"tshirt": "shoes05", "chemise": "shoes04", "sport": "shoes05", "veste": "shoes06", "salopette": "shoes03", "short": "shoes05", "costume": "shoes06", "pilote": "shoes03", "cuir": "shoes06"},
}
const BEARD_NAMES := ["Rasé de près", "Barbe de trois jours", "Moustache", "Bouc", "Barbe courte"]
const BEARDS := ["", "3jours", "moustache", "bouc", "barbe"]
const BROW_NAMES := {"male": ["Naturels", "Broussailleux", "Fins", "Arqués"], "female": ["Très fins", "Fins", "Naturels", "Droits"]}
const GLASSES_NAMES := ["Aucune", "Rondes", "Rectangulaires", "De soleil"]
## Curseurs du visage et du corps : [nom, bout gauche, bout droit]. Même nom que dans les modèles.
const FACE := {
	"visage_large": ["Largeur du visage", "Étroit", "Large"],
	"visage_long": ["Longueur du visage", "Court", "Long"],
	"visage_carre": ["Forme", "Ovale", "Carrée"],
	"front": ["Front", "Bas", "Haut"],
	"joues": ["Joues", "Creuses", "Rondes"],
	"pommettes": ["Pommettes", "Discrètes", "Saillantes"],
	"machoire": ["Mâchoire", "Fine", "Marquée"],
	"menton": ["Menton", "En retrait", "En avant"],
	"menton_haut": ["Hauteur du menton", "Court", "Long"],
	"oreilles": ["Oreilles", "Petites", "Décollées"],
	"age": ["Âge", "Jeune", "Âgé"],
}
const TRAITS := {
	"yeux_taille": ["Taille des yeux", "Petits", "Grands"],
	"yeux_ecart": ["Écart des yeux", "Proches", "Écartés"],
	"yeux_amande": ["Inclinaison", "Tombants", "En amande"],
	"paupieres": ["Paupières", "Ouvertes", "Bridées"],
	"sourcils": ["Hauteur des sourcils", "Bas", "Hauts"],
	"nez_long": ["Longueur du nez", "Court", "Long"],
	"nez_large": ["Largeur du nez", "Fin", "Large"],
	"nez_bosse": ["Arête du nez", "Creuse", "Bosse"],
	"nez_pointe": ["Pointe du nez", "Basse", "Relevée"],
	"bouche_large": ["Largeur de la bouche", "Étroite", "Large"],
	"levres": ["Lèvres", "Fines", "Épaisses"],
}
const BODY := {
	"taille": ["Taille", "Petite", "Grande"],
	"corpulence": ["Corpulence", "Mince", "Forte"],
	"muscles": ["Muscles", "Peu", "Très"],
	"epaules": ["Épaules", "Étroites", "Larges"],
	"ventre": ["Ventre", "Plat", "Rond"],
}
## Les gens qu'on retrouve : chacun a son visage.
const KNOWN := {
	"Marcel": {"gender": 0, "skin": 1, "eyes": 1, "hair": 4, "hair_style": 0, "outfit": 3, "top": 3, "bottom": 0, "brows": 1, "beard": 2, "glasses": 1, "grease": 0.6,
		"shapes": {"age": 0.95, "corpulence": 0.45, "ventre": 0.75, "joues": 0.5, "nez_long": 0.4, "nez_large": 0.7, "oreilles": 0.7, "visage_carre": 0.4, "taille": -0.2, "epaules": 0.3}},
	"Gérard": {"gender": 0, "skin": 1, "eyes": 0, "hair": 1, "hair_style": 6, "outfit": 2, "top": 2, "bottom": 3, "brows": 1, "beard": 4, "glasses": 0, "grease": 0.8,
		"shapes": {"age": 0.72, "corpulence": 0.85, "ventre": 1.0, "joues": 0.9, "visage_large": 0.7, "nez_large": 0.9, "nez_pointe": 0.4, "machoire": 0.6, "taille": 0.2, "epaules": 0.6}},
	"Josiane": {"gender": 1, "skin": 1, "eyes": 1, "hair": 3, "hair_style": 1, "outfit": 1, "top": 5, "bottom": 1, "brows": 0, "beard": 0, "glasses": 2,
		"shapes": {"age": 0.74, "corpulence": 0.3, "joues": 0.3, "pommettes": 0.5, "levres": 0.4, "bouche_large": 0.4, "nez_pointe": 0.5, "sourcils": 0.6, "taille": 0.1}},
	"Solène": {"gender": 1, "skin": 2, "eyes": 1, "hair": 1, "hair_style": 3, "outfit": 6, "top": 0, "bottom": 1, "brows": 0, "beard": 0, "glasses": 0,
		"shapes": {"age": 0.25, "corpulence": -0.1, "pommettes": 0.5, "levres": 0.4, "nez_pointe": 0.2, "sourcils": 0.2, "yeux_taille": 0.2, "taille": 0.2}},
	"Firmin": {"gender": 0, "skin": 1, "eyes": 2, "hair": 4, "hair_style": 8, "outfit": 2, "top": 4, "bottom": 2, "brows": 1, "beard": 1, "glasses": 0, "grease": 0.35,
		"shapes": {"age": 1.0, "corpulence": -0.4, "joues": -0.8, "pommettes": 0.7, "nez_long": 0.9, "nez_bosse": 0.8, "oreilles": 1.0, "menton": 0.3, "visage_long": 0.6, "taille": 0.5}},
	"Kévin": {"gender": 0, "skin": 2, "eyes": 2, "hair": 3, "hair_style": 0, "outfit": 0, "top": 5, "bottom": 1, "brows": 3, "beard": 1, "glasses": 0,
		"shapes": {"age": 0.05, "corpulence": -0.4, "muscles": 0.4, "machoire": 0.5, "menton": 0.4, "nez_long": -0.2, "visage_long": 0.3, "taille": 0.4}},
	"Inès": {"gender": 1, "skin": 1, "eyes": 1, "hair": 2, "hair_style": 7, "outfit": 0, "top": 1, "bottom": 1, "brows": 2, "beard": 0, "glasses": 0,
		"shapes": {"age": 0.12, "corpulence": -0.3, "pommettes": 0.6, "yeux_taille": 0.4, "yeux_amande": 0.4, "nez_large": -0.4, "levres": 0.2, "machoire": -0.3, "taille": 0.3}},
	"Sofia": {"gender": 1, "skin": 3, "eyes": 0, "hair": 0, "hair_style": 4, "outfit": 2, "top": 2, "bottom": 1, "brows": 2, "beard": 0, "glasses": 0, "grease": 0.3,
		"shapes": {"age": 0.2, "levres": 0.8, "nez_large": 0.5, "nez_long": -0.3, "pommettes": 0.5, "yeux_taille": 0.3, "visage_large": -0.2, "muscles": 0.3, "taille": 0.2}},
	"Bernard": {"gender": 0, "skin": 1, "eyes": 2, "hair": 4, "hair_style": 7, "outfit": 1, "top": 4, "bottom": 0, "brows": 0, "beard": 3, "glasses": 2,
		"shapes": {"age": 0.8, "corpulence": 0.15, "ventre": 0.3, "front": 0.7, "nez_long": 0.3, "nez_bosse": 0.4, "visage_long": 0.4, "menton": 0.2, "taille": 0.6}},
	"Karim": {"gender": 0, "skin": 2, "eyes": 0, "hair": 0, "hair_style": 3, "outfit": 5, "top": 0, "bottom": 2, "brows": 0, "beard": 4, "glasses": 0,
		"shapes": {"age": 0.25, "corpulence": -0.1, "muscles": 0.6, "epaules": 0.5, "nez_long": 0.5, "nez_bosse": 0.3, "machoire": 0.4, "yeux_ecart": 0.2, "taille": 0.3}},
	"Momo": {"gender": 0, "skin": 1, "eyes": 1, "hair": 1, "hair_style": 5, "outfit": 2, "top": 5, "bottom": 3, "brows": 1, "beard": 4, "glasses": 0, "grease": 0.55,
		"shapes": {"age": 0.45, "corpulence": 1.0, "ventre": 0.8, "muscles": 0.6, "epaules": 1.0, "joues": 0.7, "visage_large": 0.8, "nez_large": 0.6, "nez_bosse": 0.7, "machoire": 0.8, "taille": 0.9}},
	"Naïma": {"gender": 1, "skin": 2, "eyes": 0, "hair": 0, "hair_style": 3, "outfit": 5, "top": 0, "bottom": 1, "brows": 2, "beard": 0, "glasses": 0,
		"shapes": {"age": 0.18, "pommettes": 0.7, "yeux_amande": 0.6, "levres": 0.5, "nez_long": 0.1, "machoire": -0.1, "visage_long": 0.2, "muscles": 0.3, "taille": 0.4}},
	"Nina": {"gender": 1, "skin": 2, "eyes": 1, "hair": 1, "hair_style": 2, "outfit": 1, "top": 2, "bottom": 1, "brows": 1, "beard": 0, "glasses": 1,
		"shapes": {"age": 0.1, "yeux_taille": 0.5, "nez_pointe": 0.6, "nez_long": -0.5, "joues": 0.3, "bouche_large": 0.3, "visage_carre": -0.5, "taille": -0.2}},
}
## Curseurs qui vont de 0 à 1 au lieu de -1 à 1.
const ONE_WAY := ["age", "muscles"]
const TOPS := [Color(0.20, 0.30, 0.55), Color(0.70, 0.12, 0.09), Color(0.14, 0.42, 0.24), Color(0.92, 0.89, 0.80), Color(0.13, 0.13, 0.14), Color(0.95, 0.52, 0.10)]
const TOP_NAMES := ["Bleu marine", "Rouge", "Vert", "Écru", "Noir", "Orange"]
const BOTTOMS := [Color(0.34, 0.47, 0.70), Color(0.12, 0.12, 0.13), Color(0.76, 0.65, 0.46), Color(0.48, 0.49, 0.52)]
const BOTTOM_NAMES := ["Jean", "Noir", "Beige", "Gris"]
## Deuxième couleur d'une combinaison et d'un casque, selon le « bas » choisi.
const SECONDS := [Color(0.88, 0.86, 0.80), Color(0.045, 0.045, 0.05), Color(0.88, 0.62, 0.12), Color(0.50, 0.52, 0.55)]

const CYCLES := ["walk", "walk_slow", "run"]
const LOOPS := ["idle", "idle2", "walk", "walk_slow", "run", "talk", "drive"]

static var _materials := {}
static var _speeds := {}
static var _cloths := {}

var _model: Node3D
var _skeleton: Skeleton3D
var _player: AnimationPlayer
var _turn: HeadTurn
var _gender := "male"
var _idle := "idle"
var _seated := false
var _gesture := 0.0
var gesture_kind := ""                      # geste de travail en cours (voir gesture)
var _phone: Node3D
var tall := 1.0                             # taille du personnage (1 = moyenne)
var fatness := 0.0                          # corpulence (-1 à 1)
var driving: Driving                        # au volant : posture et gestes de conduite
var gait: Gait                              # à pied : allure, sauts et gestes
var ignored: Array[RID] = []                # corps que ses pieds traversent (le sien)
var _posture: Posture
var _faces: Array = []                      # [maillage, {expression: numéro}] : paupières, bouche, sourire
var _blink := 1.0
var _smile := 0.0
var _mood := 0.0
var _mouth := 0.0
var _lips := Vector2.ZERO                   # bouche et sourire affichés
var _life: FaceLife                         # regard et expressions
var _zoom := 1.0                            # détails gardés plus loin (voir close_up)


class HeadTurn extends SkeletonModifier3D:
	## Tourne la tête (et un peu le cou) par-dessus l'animation en cours, et relève le regard.
	var yaw := 0.0
	var tilt := 0.0                          # hauteur du regard voulue (radians)
	var hold := 0.0                          # part du regard imposée (0 : l'animation décide)
	var followed := false                    # les yeux ont besoin de savoir où va la tête (de près seulement)
	var facing := Basis()                    # rotation de la tête depuis le repos, une fois tournée (repère du squelette)
	var eyes := Vector3.ZERO                 # point entre les deux yeux, même repère
	var _ahead := Vector3.ZERO
	var _neck := -1                          # os cherchés une seule fois : ce code passe à chaque image
	var _head := -1
	var _upright := Basis()

	func _process_modification_with_delta(_delta: float) -> void:
		var skeleton := get_skeleton()
		if skeleton == null:
			return
		if _head < 0:
			_neck = skeleton.find_bone("Neck1")
			_head = skeleton.find_bone("Head")
			_upright = skeleton.get_bone_global_rest(_head).basis.inverse()
			_ahead = _upright * Vector3(0, 0, 1)
		if absf(yaw) >= 0.001 or hold >= 0.01:
			_bend(skeleton)
		if followed:
			var pose := skeleton.get_bone_global_pose(_head)
			facing = (pose.basis * _upright).orthonormalized()
			eyes = pose.origin + facing * Vector3(0, 0.07, 0.09)

	func _bend(skeleton: Skeleton3D) -> void:
		_spin(skeleton, _neck, Vector3.UP, yaw * 0.35)
		_spin(skeleton, _head, Vector3.UP, yaw * 0.65)
		if hold > 0.01:
			var sight := (skeleton.get_bone_global_pose(_head).basis * _ahead).normalized()
			var gap := clampf(tilt - asin(clampf(sight.y, -1.0, 1.0)), -0.6, 0.6) * hold
			var axis := sight.cross(Vector3.UP)
			if axis.length() < 0.1:
				return
			axis = axis.normalized()
			_spin(skeleton, _neck, axis, gap * 0.4)
			_spin(skeleton, _head, axis, gap * 0.6)

	func _spin(skeleton: Skeleton3D, bone: int, axis: Vector3, angle: float) -> void:
		var pose := skeleton.get_bone_global_pose(bone)
		pose.basis = Basis(axis, angle) * pose.basis
		skeleton.set_bone_global_pose(bone, pose)


## Apparence d'une personne connue, en gros plan possible.
static func known(who: String) -> Dictionary:
	var look: Dictionary = KNOWN[who].duplicate(true)
	return look


static func random_look() -> Dictionary:
	var gender := randi() % 2
	var styles := [0, 0, 0, 1, 1, 5, 6, 7, 7] if gender == 0 else [0, 1, 1, 2, 2, 3, 3, 4, 7]
	var age := pow(randf(), 1.6)
	var hair := randi() % HAIRS.size()
	if age > 0.6 and randf() < 0.75:
		hair = 4
	elif age < 0.35 and hair == 4:
		hair = 1
	return {"gender": gender, "skin": [0, 1, 1, 1, 2, 3, 4, 5][randi() % 8], "eyes": [0, 0, 1, 2, 3][randi() % 5],
		"hair": hair, "hair_style": styles[randi() % styles.size()],
		"outfit": [0, 0, 1, 1, 2, 3, 4, 4, 5, 5, 6, 8][randi() % 12], "top": randi() % TOPS.size(), "bottom": randi() % BOTTOMS.size(),
		"brows": randi() % 4, "beard": [0, 0, 0, 0, 1, 1, 2, 3, 4, 4][randi() % 10] if gender == 0 else 0,
		"glasses": [0, 0, 0, 0, 0, 1, 2, 3][randi() % 8], "shapes": random_shapes(0.45, age)}


## Visage et silhouette au hasard : la plupart des gens sont proches de la moyenne.
static func random_shapes(spread: float, age := 0.0) -> Dictionary:
	var shapes := {}
	for group in [FACE, TRAITS, BODY]:
		for key in group:
			shapes[key] = snappedf(clampf(randfn(0.0, spread), -1.0, 1.0), 0.01)
	shapes["age"] = snappedf(age, 0.01)
	shapes["muscles"] = snappedf(clampf(randfn(0.2, spread * 0.5), 0.0, 1.0), 0.01)
	return shapes


static func anim_speed(gender: String, clip: String) -> float:
	if _speeds.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://assets/people/anim_speeds.json"))
		if typeof(parsed) == TYPE_DICTIONARY:
			_speeds = parsed
	return maxf(0.1, float(_speeds.get(gender, {}).get(clip, 1.3)))


# --- Matières ---------------------------------------------------------------------

static func _texture(name: String) -> Texture2D:
	return load(TEXTURES + name)


static func _base(albedo: String, rough: float, tint := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if albedo != "":
		m.albedo_texture = _texture(albedo)
	m.albedo_color = tint
	m.roughness = rough
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func _cutout(m: StandardMaterial3D, soft: bool) -> void:
	if soft:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	else:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.35
		m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE


static func _shader(name: String, textures: Dictionary, values: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % name)
	for key in textures:
		if textures[key] != "":
			m.set_shader_parameter(key, _texture(textures[key]))
	for key in values:
		m.set_shader_parameter(key, values[key])
	return m


## Mètres de tissu par unité de texture, mesurés à la fabrication.
static func _density(gender: String, outfit: String, low: bool) -> float:
	if _cloths.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://assets/people/tissus.json"))
		if typeof(parsed) == TYPE_DICTIONARY:
			_cloths = parsed
	var pair: Array = _cloths.get(gender, {}).get(outfit, [2.0, 2.0])
	return float(pair[1 if low else 0])


static func _material(role: String, gender: String, look: Dictionary, outfit: String) -> Material:
	var skin := clampi(int(look.get("skin", 1)), 0, SKIN_NAMES.size() - 1)
	var years := age_of(look)
	var stage := 0 if years < 0.34 else (1 if years < 0.67 else 2)
	var hairy := _stubble(gender, look)
	var hair := clampi(int(look.get("hair", 1)), 0, HAIRS.size() - 1)
	var top := clampi(int(look.get("top", 0)), 0, TOPS.size() - 1)
	var bottom := clampi(int(look.get("bottom", 0)), 0, BOTTOMS.size() - 1)
	var eyes := clampi(int(look.get("eyes", 0)), 0, EYES.size() - 1)
	var cap := clampi(int(look.get("cap", (top + 3) % TOPS.size())), 0, TOPS.size() - 1)
	var grease := snappedf(clampf(float(look.get("grease", 0.0)), 0.0, 1.0), 0.1)
	var cut: String = CUT.get(outfit, outfit)
	var style := clampi(int(look.get("hair_style", 0)), 0, HAIR_MESHES[gender].size() - 1)
	var crown: bool = HAIR_MESHES[gender][style] != "" or style == CAP or style == HAT
	var key := "%s|%s" % [role, gender]
	if role in ["skin", "cap"] or role.begins_with("top_") or role.begins_with("bottom_") or role.begins_with("shoes_"):
		key += "|g%.1f" % grease
	if role == "skin":
		key += "|%d|%d|%s|%d|%s|%s|%s" % [skin, stage, hairy, hair, outfit, crown, style == HELMET]
	elif role.begins_with("hair") or role.begins_with("brows"):
		key += "|%d" % hair
	elif role.begins_with("top_"):
		key += "|%s|%d" % [outfit, top]
	elif role.begins_with("bottom_"):
		key += "|%s|%d" % [outfit, bottom]
	elif role == "eyes":
		key += "|%d" % eyes
	elif role.begins_with("shoes_"):
		key += "|" + outfit
	elif role == "cap":
		key += "|%d" % cap
	elif role == "suit" or role == "helmet":
		key += "|%d|%d|g%.1f" % [top, bottom, grease]
	elif role == "glasses_lens":
		key += "|%s" % (int(look.get("glasses", 0)) == 3)
	if _materials.has(key):
		return _materials[key]
	var m: Material
	if role == "skin":
		m = _shader("skin", {"skin": "skin_%s_%d_%d.jpg" % [gender, skin, stage], "relief": "relief_%s_%d.jpg" % [gender, stage],
			"grain": "peau_grain.jpg", "zones": "zones_%s.png" % gender, "hairs": "" if hairy == "" else "poils_%s_%s.png" % [gender, hairy]},
			{"noise_texture": CarModel.noise(), "outfit": OUTFITS[gender].find(cut), "hairy": hairy != "", "grease": grease,
			"gloves": 1.0 if outfit == "pilote" else 0.0, "shaved": 1.0 if hairy == "ras" else 0.0, "crown": 1.0 if crown else 0.0,
			"helmet": 1.0 if style == HELMET else 0.0, "hair_color": HAIRS[hair].darkened(0.12), "fair": [1.0, 0.92, 0.68, 0.42, 0.24, 0.80][skin]})
	elif role == "eyes":
		m = _shader("eye", {"eye": "eye_%s.jpg" % EYES[eyes], "lids": "eye_ombre_%s.png" % gender},
			{"straight": -0.035 if gender == "male" else 0.0})    # l'œil du modèle homme regarde un peu vers l'extérieur
	elif role.begins_with("brows"):
		m = _base("brows_%s_%s.png" % [gender, role.trim_prefix("brows_")], 0.8, HAIRS[hair].darkened(0.25))
		_cutout(m, true)
	elif role == "lashes":
		m = _base("lashes.png", 0.8, Color(0.08, 0.05, 0.04))
		_cutout(m, true)
	elif role == "hair_cards" or role == "hair_curls" or role == "hair_face":
		var salt: float = 0.55 if hair == 4 else 0.0
		m = _shader("hair_card_temporal" if HairCards.temporal() else "hair_card", {"strands": "meches.png"},
			{"tint": HAIRS[hair].darkened(0.10) if role == "hair_face" else HAIRS[hair], "salt": salt, "sleek": 0.15 if role == "hair_curls" else 1.0,
			"roots": 0.80 if role == "hair_face" else 0.55, "face": 1.0 if role == "hair_face" else 0.0})
	elif role.begins_with("hair_"):
		m = _shader("hair", {"strands": role + ".webp"}, {"tint": HAIRS[hair], "straight": 0.0 if "afro" in role else 1.0})
	elif role.begins_with("top_") or role.begins_with("bottom_"):
		var low := role.begins_with("bottom_")
		var fabric: String = "laine" if low and outfit == "chemise" and gender == "female" else FABRICS[outfit][1 if low else 0]
		var hide := fabric == "cuir"
		m = _shader("cloth", {"cloth": "cloth_%s_%s.jpg" % [gender, cut], "folds": "cloth_%s_%s_nor.jpg" % [gender, cut], "weave": "trame_%s.jpg" % fabric},
			{"noise_texture": CarModel.noise(), "tint": BOTTOMS[bottom] if low else (_leather(TOPS[top]) if hide else TOPS[top]), "density": _density(gender, cut, low), "grease": grease,
			"hide": 1.0 if hide else 0.0,
			"fuzz": {"jersey": 0.35, "denim": 0.12, "popeline": 0.18, "laine": 0.45, "sweat": 0.6, "cuir": 0.0}[fabric],
			"gloss": 0.55 if outfit == "sport" else (0.12 if fabric == "popeline" else 0.0),
			"denim": 1.0 if low and fabric == "denim" else 0.0, "fade": [1.0, 1.0, 0.22, 0.6][bottom]})
	elif role == "suit":
		m = _shader("combi", {"zones": "pilote_%s.jpg" % gender, "folds": "pilote_%s_nor.jpg" % gender, "weave": "trame_popeline.jpg"},
			{"noise_texture": CarModel.noise(), "tint": TOPS[top], "second": SECONDS[bottom], "grease": grease})
	elif role == "helmet":
		m = _shader("casque", {"zones": "casque.jpg"}, {"noise_texture": CarModel.noise(), "tint": TOPS[top], "second": SECONDS[bottom]})
	elif role == "visor":
		# fumée : on devine les yeux derrière
		m = _base("", 0.04, Color(0.020, 0.024, 0.030, 0.55))
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.metallic_specular = 0.75
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.render_priority = 1
	elif role == "plain_costume":
		m = _base("costume.jpg", 0.85)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	elif role == "hat":
		m = _base("hat.jpg", 0.92)
		m.normal_enabled = true
		m.normal_texture = _texture("hat_nor.jpg")
		m.rim_enabled = true
		m.rim = 0.3
		m.rim_tint = 0.7
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	elif role == "glasses_frame":
		m = _base("", 0.35, Color(0.03, 0.03, 0.035))
		m.metallic = 0.35
	elif role == "glasses_lens":
		var dark := int(look.get("glasses", 0)) == 3
		m = _base("", 0.05, Color(0.02, 0.022, 0.025, 0.93) if dark else Color(0.75, 0.82, 0.86, 0.07))
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.metallic_specular = 0.8
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	elif role.begins_with("shoes_"):
		var shoe := role.trim_prefix("shoes_")
		m = _shader("shoes", {"leather": shoe + ".jpg", "relief": shoe + "_nor.jpg"},
			{"noise_texture": CarModel.noise(), "outfit": OUTFITS[gender].find("salopette" if outfit == "pilote" else cut), "grease": grease})
	else:
		var cloth: Color = TOPS[cap].darkened(0.35)
		m = _shader("cap", {"weave": "trame_denim.jpg", "badge": "ecusson.png"}, {"noise_texture": CarModel.noise(), "tint": cloth,
			"thread": Color(0.86, 0.80, 0.66) if cloth.get_luminance() < 0.35 else Color(0.12, 0.12, 0.14), "grease": grease})
	_materials[key] = m
	return m


## Le cuir se teint plus sourd qu'un tissu : noir, brun, bordeaux, camel…
static func _leather(colour: Color) -> Color:
	return (colour.lerp(Color(0.24, 0.13, 0.07), 0.45) * 0.55).clamp()


## Habille quelqu'un en pilote : combinaison à sa couleur (TOPS), casque intégral, visière fermée ou relevée.
static func racer(look: Dictionary, colour := -1, raised := false) -> Dictionary:
	var r := look.duplicate(true)
	r.merge({"outfit": OUTFITS["male"].find("pilote"), "hair_style": HELMET, "visor": 1 if raised else 0, "glasses": 0, "grease": 0.0}, true)
	if colour >= 0:
		r["top"] = clampi(colour, 0, TOPS.size() - 1)
	return r


static func age_of(look: Dictionary) -> float:
	return clampf(float(look.get("shapes", {}).get("age", 0.85 if look.get("old", false) else 0.0)), 0.0, 1.0)


## Poils dessinés sur la peau : barbe, ou cheveux très courts sous une casquette ou un crâne rasé.
static func _stubble(gender: String, look: Dictionary) -> String:
	var beard := clampi(int(look.get("beard", 0)), 0, BEARDS.size() - 1) if gender == "male" else 0
	if beard > 0:
		return BEARDS[beard]
	return "ras"                       # sous les mèches, on voit des racines, pas un crâne nu


# --- Construction -------------------------------------------------------------------

func build(look: Dictionary) -> void:
	if _model != null:
		remove_child(_model)
		_model.queue_free()
	_gender = GENDERS[clampi(int(look.get("gender", 0)), 0, 1)]
	_model = (load("res://assets/people/%s.glb" % _gender) as PackedScene).instantiate()
	_model.rotation.y = PI
	add_child(_model)
	_skeleton = _model.find_children("*", "Skeleton3D", true, false)[0]
	_player = _model.find_children("*", "AnimationPlayer", true, false)[0]
	var outfit: String = OUTFITS[_gender][clampi(int(look.get("outfit", 0)), 0, OUTFITS[_gender].size() - 1)]
	var style := clampi(int(look.get("hair_style", 0)), 0, HAIR_MESHES[_gender].size() - 1)
	var hair_mesh: String = "hair_" + HAIR_MESHES[_gender][style]
	var keep := ["eyes", "brows_%d" % clampi(int(look.get("brows", 0)), 0, 3), "body", "outfit_" + ("pilote" if outfit == "pilote" else str(CUT.get(outfit, outfit))), "shoes_" + SHOES[_gender][outfit], hair_mesh]
	if style == CAP:
		keep.append("cap")
	elif style == HAT:
		keep.append("hat")
	if style == HELMET:
		keep.append_array(["casque", "casque_visiere_haute" if int(look.get("visor", 0)) == 1 else "casque_visiere"])
	if outfit == "pilote" or style == HELMET:
		HairCards.gear(_skeleton, _gender, keep)
	var glasses := clampi(int(look.get("glasses", 0)), 0, 3)
	if glasses > 0 and style != HELMET:
		keep.append("glasses_rondes" if glasses == 1 else "glasses_carrees")
	for child in _skeleton.get_children():
		if not child is MeshInstance3D:
			continue
		if not str(child.name) in keep:
			_skeleton.remove_child(child)
			child.free()
			continue
		var mesh: MeshInstance3D = child
		for s in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(s)
			var role := source.resource_name if source else "skin"
			mesh.set_surface_override_material(s, _material(role, _gender, look, outfit))
		mesh.visibility_range_end = 30.0 if str(child.name).begins_with("glasses") else 140.0
	for clip in LOOPS:
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var strands: String = HAIR_MESHES[_gender][style]
	HairCards.plant(_skeleton, _gender, "dessous" if style == CAP or style == HAT else strands, clampi(int(look.get("brows", 0)), 0, 3),
		clampi(int(look.get("beard", 0)), 0, 4) if _gender == "male" else 0,
		_material("hair_curls" if "afro" in strands else "hair_cards", _gender, look, outfit), _material("hair_face", _gender, look, outfit))
	set_quality(Graphics.level)
	Graphics.set_moving(_model)
	_faces.clear()
	for child in _skeleton.get_children():
		var part := child as MeshInstance3D
		if part == null:
			continue
		var found := {}
		for i in part.get_blend_shape_count():
			var shape := str(part.mesh.get_blend_shape_name(i))
			if shape in ["cligne", "parle", "sourire"]:
				found[shape] = i
		if not found.is_empty():
			_faces.append([part, found])
	_lips = Vector2.ZERO
	_mood = randf_range(0.0, 0.3)
	_blink = randf_range(0.5, 5.0)
	reshape(look)
	_posture = Posture.new()
	_skeleton.add_child(_posture)
	_posture.setup(_skeleton, _gender)
	for child in _skeleton.get_children():
		if str(child.name).begins_with("shoes_"):
			_posture.wear(child, false)
	_posture.size = tall
	_posture.active = false
	driving = null
	gesture_kind = ""
	if _life == null:
		_life = FaceLife.new()
		add_child(_life)
	_turn = HeadTurn.new()
	_skeleton.add_child(_turn)
	_life.setup(self, _skeleton, _turn)
	_idle = "idle" if randf() < 0.6 else "idle2"
	_seated = false
	_gesture = 0.0
	gait = Gait.new(self)
	_player.play(_idle)
	_player.seek(randf() * _player.get_animation(_idle).length, true)


## Applique les curseurs du visage et du corps, sans rien reconstruire.
func reshape(look: Dictionary) -> void:
	var shapes: Dictionary = look.get("shapes", {})
	var values := {}
	for key in shapes:
		if not key in ["taille", "corpulence"]:
			values[key] = clampf(float(shapes[key]), 0.0 if key in ONE_WAY else -1.0, 1.0)
	values["age"] = age_of(look)
	var weight := clampf(float(shapes.get("corpulence", 0.0)), -1.0, 1.0)
	values["poids_plus"] = maxf(0.0, weight)
	values["poids_moins"] = maxf(0.0, -weight)
	for child in _skeleton.get_children():
		var mesh := child as MeshInstance3D
		if mesh == null:
			continue
		for i in mesh.get_blend_shape_count():
			mesh.set_blend_shape_value(i, float(values.get(str(mesh.mesh.get_blend_shape_name(i)), 0.0)))
	tall = 1.0 + 0.065 * clampf(float(shapes.get("taille", 0.0)), -1.0, 1.0)
	fatness = weight
	resize(tall)
	if _life != null:
		_life.rest_here()


func _ready() -> void:
	add_to_group("qualite")


## Finesse des cheveux, du visage et du corps selon la qualité choisie.
func set_quality(level: int) -> void:
	if _skeleton != null:
		HairCards.set_ranges(_skeleton, level, _zoom)
		for child in _skeleton.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).lod_bias = Graphics.people_detail


## Gros plan (éditeur de personnage, cinématique) : les détails restent, même vus de loin au téléobjectif.
func close_up(zoom := 3.0) -> void:
	_zoom = zoom
	set_quality(Graphics.level)


## Une expression passe sur le visage : « concentre », « etonne », « content », « inquiet », « serieux » ou « amuse » (voir FaceLife.FEELINGS).
func expression(nom: String, seconds := 2.5) -> void:
	if _life != null:
		_life.feel(nom, seconds)


# --- Expressions -----------------------------------------------------------------------

## Clignements, lèvres qui bougent en parlant, sourire. Seulement de près : au-delà on ne le voit pas.
func _process(delta: float) -> void:
	if driving != null:
		driving.look_after(delta)
	if _faces.is_empty():
		return
	_blink -= delta
	_smile = maxf(0.0, _smile - delta)
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.global_position.distance_squared_to(global_position) * pow(camera.fov / 70.0, 2.0) > 200.0:
		return
	var lids := 0.0
	if _blink < 0.18:
		lids = sin(clampf((0.18 - _blink) / 0.18, 0.0, 1.0) * PI)
		if _blink <= 0.0:
			_blink = randf_range(0.3, 0.5) if randf() < 0.12 else randf_range(2.0, 6.0)
	var talking: bool = _player != null and _gesture > 0.0 and _player.current_animation == "talk"
	var open := 0.0
	if talking:
		open = _life.speak(delta)
	lids = maxf(lids, _life.lids)
	_lips.x = lerpf(_lips.x, maxf(open, _life.worn(FaceLife.MOUTH)), minf(1.0, delta * 22.0 if talking else delta * 5.0))
	_lips.y = lerpf(_lips.y, maxf(_mood, maxf(0.85 if _smile > 0.0 else 0.0, _life.worn(FaceLife.SMILE))), minf(1.0, delta * 5.0))
	for entry in _faces:
		var part: MeshInstance3D = entry[0]
		var ids: Dictionary = entry[1]
		if ids.has("cligne"):
			part.set_blend_shape_value(ids["cligne"], lids)
		if ids.has("parle"):
			part.set_blend_shape_value(ids["parle"], _lips.x)
		if ids.has("sourire"):
			part.set_blend_shape_value(ids["sourire"], _lips.y)


# --- Attitudes --------------------------------------------------------------------------

## Assis au volant de cette voiture, dont il est l'enfant : pieds aux pédales, mains sur le volant, tête sous le toit.
## Avec « car », il suit la conduite image par image ; sinon la pose est calculée une fois et ne coûte plus rien.
func drive(model: CarModel, car: GameCar = null) -> void:
	_seated = true
	fit_shoes()
	gait.drop()
	_player.play("drive")
	_player.advance(0.0)
	_player.pause()
	driving = Driving.new(self, model, car)
	driving.place()
	driving.pose()
	if car == null:
		_posture.active = false
		_posture.before = Callable()
		_posture.apply()
	else:
		_posture.before = driving.update
		_posture.active = true


## Position des yeux (repère du personnage).
func eye_position() -> Vector3:
	if _seated and _posture.active:                # assis, la pose du squelette n'est plus lisible une fois l'image faite
		return _posture.head + Vector3(0, 0.07, -0.09) * tall
	var head := _skeleton.get_bone_global_pose(_skeleton.find_bone("Head")).origin
	return (Basis(Vector3.UP, PI) * head + Vector3(0, 0.07, -0.09)) * tall


func posture() -> Posture:
	return _posture


## Mesure la chaussure portée avec les formes de ce corps-là : les pieds se posent exactement dessus.
func fit_shoes() -> void:
	for child in _skeleton.get_children():
		if child is MeshInstance3D and str(child.name).begins_with("shoes_"):
			_posture.wear(child, true)
			return


func skeleton() -> Skeleton3D:
	return _skeleton


func gender() -> String:
	return _gender


## Échelle du corps, sans toucher au personnage lui-même.
func resize(size: float) -> void:
	_model.scale = Vector3.ONE * size
	if _posture != null:
		_posture.size = size


## Hauteur des yeux debout, selon le sexe et la taille.
func eye_height() -> float:
	return (1.675 if _gender == "male" else 1.53) * tall


func wave() -> void:
	_smile = 2.6
	if _seated or _player == null:
		return
	_player.play("wave", 0.3)
	_player.speed_scale = 1.0
	_gesture = _player.get_animation("wave").length


func talk(seconds: float) -> void:
	if _seated or _player == null:
		return
	_player.play("talk", 0.4)
	_player.speed_scale = 1.0
	_gesture = seconds


## Geste de travail, joué jusqu'à stop_gesture() ou pendant « seconds » : « porter » (un objet dans les bras, en marchant aussi),
## « accroupi » (à genoux devant une roue), « penche » (les mains dans un moteur), « frotter » (éponge ou chiffon),
## « ramasser » (une fois, au sol), « pousser » (une voiture, un chariot), « arroser » (jet ou extincteur).
func gesture(kind: String, seconds := 0.0) -> void:
	var entry := Moves.gesture(kind)
	if entry.is_empty() or _seated:
		return
	gesture_kind = kind
	gait.gesture(kind, seconds)
	_show_phone(kind == "telephone")


func stop_gesture() -> void:
	if gesture_kind != "" and gait.kind == gesture_kind:
		gait.finish(0.35)
	gesture_kind = ""
	_show_phone(false)


## Le téléphone, dans la main droite, l'écran vers le visage.
func _show_phone(on: bool) -> void:
	if _phone == null:
		if not on:
			return
		_phone = Node3D.new()
		add_child(_phone)
		_phone.position = Vector3(0.085, 1.245, -0.375) * tall
		_phone.rotation = Vector3(-0.75, 0.12, 0)
		for part: Array in [[Vector3(0.074, 0.152, 0.009), Vector3.ZERO, Color(0.03, 0.03, 0.035), 0.0], [Vector3(0.066, 0.138, 0.002), Vector3(0, 0, 0.0052), Color(0.72, 0.84, 1.0), 0.7]]:
			var m := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = part[0]
			m.mesh = box
			m.position = part[1]
			m.material_override = JobProps.paint(part[2], 0.3, 0.0, part[3])
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_phone.add_child(m)
	_phone.visible = on


func animate(speed: float, delta: float) -> void:
	if _player == null or _seated:
		return
	gait.speed = speed
	if gesture_kind != "" and gait.kind != gesture_kind:
		gesture_kind = ""                          # le geste est fini de lui-même
	if _gesture > 0.0:
		_gesture -= delta
		if speed < 0.2:
			return
		_gesture = 0.0
	var clip := _idle
	var rate := 1.0
	if speed > 2.6:
		clip = "run"
		rate = speed / anim_speed(_gender, "run")
	elif speed > 0.15:
		clip = "walk_slow" if speed < 1.0 else "walk"
		rate = speed / anim_speed(_gender, clip)
	if _player.current_animation != clip:
		# d'une allure à l'autre, le même pied reste devant
		var phase := -1.0
		if clip in CYCLES and _player.current_animation in CYCLES:
			phase = _player.current_animation_position / _player.current_animation_length
		_player.play(clip, 0.25)
		if phase >= 0.0:
			_player.seek(phase * _player.current_animation_length)
	_player.speed_scale = rate


## Pied qui passe devant en ce moment, pour partir du bon pied dans un saut.
func leading_foot() -> int:
	if not _player.current_animation in CYCLES:
		return Posture.RIGHT
	return Posture.LEFT if _player.current_animation_position / _player.current_animation_length > 0.5 else Posture.RIGHT


## Reprend la course juste après la pose de ce pied.
func land_on(foot: int) -> void:
	if _player.current_animation in CYCLES:
		_player.seek((0.06 if foot == Posture.LEFT else 0.56) * _player.current_animation_length)


func look_toward(world_point: Vector3, delta: float) -> void:
	if _turn == null:
		return
	var local := global_transform.affine_inverse() * world_point
	var angle := atan2(-local.x, -local.z)
	if absf(angle) > 1.9:
		angle = 0.0
	_turn.yaw = lerp_angle(_turn.yaw, clampf(angle, -1.0, 1.0), minf(1.0, delta * 3.5))
	var rise := atan2(local.y - eye_height(), Vector2(local.x, local.z).length())
	_turn.tilt = lerpf(_turn.tilt, clampf(rise, -0.4, 0.5), minf(1.0, delta * 3.5))
	_turn.hold = move_toward(_turn.hold, 0.85, delta * 1.5)
	_life.watch(world_point)                   # les yeux partent devant, la tête suit


## Pose calme et droite, pour l'éditeur de personnage.
func stand_still() -> void:
	_idle = "idle"
	_gesture = 0.0
	_player.play(_idle, 0.3)
	_player.speed_scale = 0.4
