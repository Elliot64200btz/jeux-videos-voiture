class_name HairCards
extends RefCounted
## Mèches de cheveux, barbe, sourcils et cils : de fins rubans plantés dans la peau, fabriqués par outils/cheveux.py.
## Un fichier par coiffure, chargé à la demande. De près, les mèches ; au loin, l'ancienne coque peinte, plus légère.

const DIR := "res://assets/people/cheveux/"
const GEAR := "res://assets/people/tenues/"
## Distances (m) selon la qualité, d'Ultra à Mobile : mèches fines, mèches moyennes, mèches en plus, poils du visage.
const NEAR := [9.0, 7.0, 4.5, 3.0, 2.5]
const MIDDLE := [22.0, 16.0, 9.0, 7.0, 5.0]
const EXTRA := [6.0, 4.0, 0.0, 0.0, 0.0]
const FACE := [12.0, 9.0, 6.0, 5.0, 4.0]
const BEARDS := ["", "", "moustache", "bouc", "barbe"]

static var trial := false                    # essais : montre la version du Mac sur une autre machine
static var _parts := {}
static var _shade: StandardMaterial3D


## MetalFX lisse l'image dans le temps : la transparence y est tramée. Ailleurs, elle se règle par échantillons (MSAA).
static func temporal() -> bool:
	return trial or RenderingServer.get_current_rendering_driver_name() == "metal"


static func parts(file: String, folder := DIR) -> Dictionary:
	if not _parts.has(file):
		var found := {}
		var path := folder + file + ".glb"
		if ResourceLoader.exists(path):
			var scene := (load(path) as PackedScene).instantiate()
			for node in scene.find_children("*", "MeshInstance3D", true, false):
				var part: MeshInstance3D = node
				found[str(part.name)] = [part.mesh, part.skin]
			scene.free()
		_parts[file] = found
	return _parts[file]


static func _add(skeleton: Skeleton3D, source: Array, title: String, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = source[0]
	part.skin = source[1]
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skeleton.add_child(part)
	part.skeleton = NodePath("..")
	return part


## Pièces rangées à part (combinaison de pilote, casque : outils/pilote.py) : ajoute au squelette celles qu'on veut garder.
static func gear(skeleton: Skeleton3D, gender: String, wanted: Array) -> void:
	var found := parts(gender + "_pilote", GEAR)
	for title: String in found:
		if title in wanted:
			_add(skeleton, found[title], title, null).cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if "visiere" in title
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON)


## Plante les mèches sur un personnage. « style » : nom de la coiffure (vide : crâne rasé).
static func plant(skeleton: Skeleton3D, gender: String, style: String, brows: int, beard: int, hair: Material, face: Material) -> void:
	var hairs := parts("%s_%s" % [gender, style]) if style != "" else {}
	for kind in ["pres", "moyen", "plus"]:
		if hairs.has(kind):
			_add(skeleton, hairs[kind], "meches_" + kind, hair)
	if hairs.has("ombre"):
		if _shade == null:
			_shade = StandardMaterial3D.new()
			_shade.cull_mode = BaseMaterial3D.CULL_DISABLED
		_add(skeleton, hairs["ombre"], "meches_ombre", _shade).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var bits := parts(gender + "_visage")
	if bits.has("sourcils_%d" % brows):
		_add(skeleton, bits["sourcils_%d" % brows], "poils_sourcils", face)
	if beard > 0 and bits.has(BEARDS[beard]):
		_add(skeleton, bits[BEARDS[beard]], "poils_barbe", face)


## Règle les distances. « zoom » : combien de fois plus loin on garde les détails (gros plans au téléobjectif).
static func set_ranges(skeleton: Skeleton3D, level: int, zoom := 1.0) -> void:
	var l := clampi(level, 0, 4)
	for child in skeleton.get_children():
		var part := child as MeshInstance3D
		if part == null:
			continue
		var title := str(part.name)
		if title == "meches_pres":
			part.visibility_range_end = NEAR[l] * zoom
		elif title == "meches_moyen":
			part.visibility_range_begin = NEAR[l] * zoom
			part.visibility_range_end = MIDDLE[l] * zoom
		elif title == "meches_plus":
			part.visible = EXTRA[l] > 0.0
			part.visibility_range_end = maxf(0.1, EXTRA[l] * zoom)
		elif title == "meches_ombre":
			part.visibility_range_end = MIDDLE[l] * zoom
		elif title.begins_with("hair_") and skeleton.has_node("meches_moyen"):
			part.visibility_range_begin = MIDDLE[l] * zoom
		elif title.begins_with("poils_"):
			part.visibility_range_end = FACE[l] * zoom
