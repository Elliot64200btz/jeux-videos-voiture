class_name LooseParts
extends RefCounted
## Pneus, freins et amortisseurs posés seuls, hors de la voiture : les modèles 3D n'ont pas de pièce toute prête pour eux.

static var _cut := {}
static var _mats := {}
static var _spring: ArrayMesh


static func build(holder: Node3D, part: Dictionary, id: String, donor: Dictionary) -> void:
	var cond := float(part["cond"])
	var sport: bool = part["tier"] == "sport"
	match part["type"]:
		"tires":
			_tires(holder, id, donor["tire"], cond, sport)
		"brakes":
			_brakes(holder, id, donor["tire"], donor["caliper"], cond, sport)
		"suspension":
			_struts(holder, cond, sport)


## Garde seulement certaines matières d'un maillage.
static func _pick(key: String, source: Mesh, names: Array) -> ArrayMesh:
	if not _cut.has(key):
		var mesh := ArrayMesh.new()
		for i in source.get_surface_count():
			var m := source.surface_get_material(i)
			if m.resource_name in names:
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(i))
				mesh.surface_set_material(mesh.get_surface_count() - 1, m)
		_cut[key] = mesh
	return _cut[key]


static func _metal(key: String, color: Color, metallic: float, rough: float, rusty: float) -> ShaderMaterial:
	if not _mats.has(key):
		var m := CarModel._shader("car_part")
		m.set_shader_parameter("albedo", color)
		m.set_shader_parameter("metallic", metallic)
		m.set_shader_parameter("roughness", rough)
		m.set_shader_parameter("rusty", rusty)
		_mats[key] = m
	return _mats[key]


static func _add(holder: Node3D, mesh: Mesh, mat: Material, at: Transform3D, worn: float, shift := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = at
	if mat != null:
		mi.material_override = mat
	mi.set_instance_shader_parameter("part_worn", worn)
	mi.set_instance_shader_parameter("part_glow", 0.0)
	mi.set_instance_shader_parameter("part_offset", Vector3(0, 0, shift))
	holder.add_child(mi)
	return mi


## Quatre pneus empilés à plat, plus ou moins lisses.
static func _tires(holder: Node3D, id: String, tire: MeshInstance3D, cond: float, sport: bool) -> void:
	var info: Dictionary = Data.CARS[id]
	var width := float(info["tire_width"]) * 0.001
	var key := "pneu_%s_%d_%s" % [id, int(cond * 10.0), sport]
	if not _mats.has(key):
		var m := CarModel._shader("tire")
		m.set_shader_parameter("radius", float(info["tire_radius"]))
		m.set_shader_parameter("width", width)
		m.set_shader_parameter("tread", smoothstep(0.05, 0.6, cond))
		m.set_shader_parameter("sport", 1.0 if sport else 0.0)
		m.set_shader_parameter("dirt_amount", 0.75 * (1.0 - cond))
		m.set_shader_parameter("mossy", clampf((0.45 - cond) * 2.0, 0.0, 1.0))
		_mats[key] = m
	var mesh := _pick("pneu_" + id, tire.mesh, ["tire", "tire_letters"])
	for k in 4:
		var slip := Vector3([0.0, 0.018, -0.012, 0.008][k], width * (0.5 + k * 0.97), [0.0, -0.014, 0.010, 0.020][k])
		_add(holder, mesh, _mats[key], Transform3D(Basis(Vector3.UP, k * 1.7) * Basis(Vector3.BACK, PI / 2), slip), 0.0)


## Deux disques avec leur étrier, posés à plat.
static func _brakes(holder: Node3D, id: String, tire: MeshInstance3D, caliper: MeshInstance3D, cond: float, sport: bool) -> void:
	var disc := _pick("disque_" + id, tire.mesh, ["brake_disc", "rim_dark"])
	var box := disc.get_aabb().merge(caliper.mesh.get_aabb())
	var worn := clampf((0.95 - cond) * 0.95, 0.0, 0.85)
	for side in [-1.0, 1.0]:
		var spin := Basis(Vector3.UP, 0.5 if side < 0 else 2.6) * Basis(Vector3.BACK, PI / 2)
		var at := Transform3D(spin, Vector3(side * 0.24, box.size.x * 0.5 + 0.004, side * 0.07) - spin * Vector3(box.get_center().x, 0, 0))
		_add(holder, disc, _metal("disque", Color(0.33, 0.32, 0.31), 0.85, 0.38, 1.0), at, worn * 0.75, side)
		_add(holder, caliper.mesh, _metal("etrier_sport", Color(0.50, 0.025, 0.015), 0.1, 0.4, 0.0) if sport else _metal("etrier", Color(0.21, 0.20, 0.19), 0.6, 0.6, 1.0),
			at, worn * (0.2 if sport else 1.0), side)


## Deux combinés couchés : ressort, corps, tige et coupelle.
static func _struts(holder: Node3D, cond: float, sport: bool) -> void:
	var worn := clampf((0.95 - cond) * 0.95, 0.0, 0.85)
	var coil := _metal("ressort_sport", Color(0.62, 0.36, 0.02), 0.1, 0.35, 0.0) if sport else _metal("ressort", Color(0.035, 0.035, 0.038), 0.3, 0.5, 1.0)
	var body := _metal("corps", Color(0.05, 0.05, 0.055), 0.3, 0.45, 1.0)
	var rod := _metal("tige", Color(0.62, 0.62, 0.64), 1.0, 0.18, 0.0)
	var rubber := _metal("butee", Color(0.022, 0.022, 0.022), 0.0, 0.85, 0.0)
	for side in [-1.0, 1.0]:
		var pose := Transform3D(Basis(Vector3.UP, side * 0.09 + (PI if side > 0 else 0.0)) * Basis(Vector3.BACK, PI / 2), Vector3(0, 0.082, side * 0.115))
		_add(holder, _coil(), coil, pose, worn, side)
		for piece in [[0.026, 0.30, -0.155, body], [0.010, 0.24, 0.10, rod], [0.076, 0.010, -0.035, body], [0.070, 0.022, 0.215, body], [0.040, 0.030, 0.240, rubber],
				[0.031, 0.045, -0.285, body], [0.018, 0.060, 0.165, rubber]]:
			var c := CylinderMesh.new()
			c.top_radius = piece[0]
			c.bottom_radius = piece[0]
			c.height = piece[1]
			c.radial_segments = 20
			c.rings = 1
			_add(holder, c, piece[3], pose * Transform3D(Basis(), Vector3(0, piece[2], 0)), worn * (0.4 if piece[3] == rod else 1.0), side)


## Ressort hélicoïdal : fil rond enroulé, spires serrées aux deux bouts.
static func _coil() -> ArrayMesh:
	if _spring == null:
		const TURNS := 6.0
		const STEPS := 120
		const SIDES := 8
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in STEPS + 1:
			var t := float(i) / STEPS
			var a := t * TURNS * TAU
			var out := Vector3(cos(a), 0, sin(a))
			var climb := smoothstep(0.0, 1.0, t) * 0.35 + t * 0.65
			for k in SIDES + 1:
				var b := TAU * k / SIDES
				var n := out * cos(b) + Vector3.UP * sin(b)
				st.set_normal(n)
				st.set_color(Color.WHITE)
				st.add_vertex(out * 0.060 + Vector3(0, -0.028 + climb * 0.228, 0) + n * 0.0068)
		for i in STEPS:
			for k in SIDES:
				var p := i * (SIDES + 1) + k
				for v in [p, p + 1, p + SIDES + 1, p + 1, p + SIDES + 2, p + SIDES + 1]:
					st.add_index(v)
		_spring = st.commit()
	return _spring
