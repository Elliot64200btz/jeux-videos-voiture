class_name JobProps
extends RefCounted
## Les objets des petits boulots (outils/objets_boulots.py et objets_boulots2.py), chargés une seule fois.

const FILES := ["res://assets/boulots/objets.glb", "res://assets/boulots/objets2.glb"]

static var _shelf := {}                  # nom -> maillage
static var _tinted := {}


static func _load() -> void:
	for file: String in FILES:
		var root: Node = (load(file) as PackedScene).instantiate()
		for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			_shelf[str(m.name)] = m.mesh
		root.free()


static func mesh(id: String) -> Mesh:
	if _shelf.is_empty():
		_load()
	return _shelf[id]


## Majuscule au premier mot seulement (capitalize en met partout : « Caisse De Tomates »).
static func title(words: String) -> String:
	return words.left(1).to_upper() + words.substr(1)


static func has(id: String) -> bool:
	if _shelf.is_empty():
		_load()
	return _shelf.has(id)


## Un objet prêt à poser. far : au-delà, il n'est plus dessiné.
static func make(id: String, far := 45.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh(id)
	m.visibility_range_end = far
	m.layers = 2
	if m.mesh.get_aabb().get_longest_axis_size() < 0.7:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


static func put(parent: Node3D, id: String, at: Vector3, yaw := 0.0, far := 45.0) -> MeshInstance3D:
	var m := make(id, far)
	parent.add_child(m)
	m.position = at
	m.rotation.y = yaw
	return m


## Change la couleur d'une matière de l'objet (bande d'une benne, peinture d'une trouvaille).
static func tint(m: MeshInstance3D, material_name: String, color: Color, rough := 0.45, metal := 0.0) -> void:
	for i in m.mesh.get_surface_count():
		var source := m.mesh.surface_get_material(i)
		if source.resource_name == material_name:
			m.set_surface_override_material(i, paint(color, rough, metal))


static func paint(color: Color, rough := 0.5, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var key := [color, rough, metal, glow]
	if not _tinted.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		m.metallic = metal
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = glow
		_tinted[key] = m
	return _tinted[key]


## Écriteau en 3D, lisible de près seulement.
static func text(parent: Node3D, words: String, at: Vector3, yaw := 0.0, size := 0.10, color := Color(0.95, 0.94, 0.90), far := 22.0, font := "") -> Label3D:
	var l := Label3D.new()
	l.text = words
	l.font_size = 64
	l.pixel_size = size / 64.0
	l.outline_size = 0
	l.modulate = color
	l.double_sided = false
	l.shaded = true
	if font != "":
		l.font = load("res://assets/polices/%s.ttf" % font)
	l.position = at
	l.rotation.y = yaw + PI                # l'avant des objets regarde -Z
	l.visibility_range_end = far
	parent.add_child(l)
	return l


## Obstacle simple, pour ne pas traverser ce qu'on a posé.
static func solid(parent: Node3D, at: Vector3, size: Vector3, yaw := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("Road")
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	parent.add_child(body)
	body.position = at
	body.rotation.y = yaw
	return body
