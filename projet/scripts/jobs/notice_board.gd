class_name NoticeBoard
extends Node3D
## Le tableau d'annonces du village : poteaux et planches en vieux bois, liège, petites annonces punaisées. La face regarde -Z.

const FAR := 90.0


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-0.80, 0.80]:
		Pallet.plank(st, rng, Vector3(side, 1.06, 0.03), Vector3(0.09, 2.12, 0.09), 1)
	for i in 5:                                                    # le dos : cinq planches
		Pallet.plank(st, rng, Vector3(0, 1.06 + i * 0.198, 0.022), Vector3(1.52, 0.19, 0.022), 0)
	for y: float in [0.975, 1.945]:                                # le cadre
		Pallet.plank(st, rng, Vector3(0, y, -0.012), Vector3(1.58, 0.072, 0.044), 0)
	for side: float in [-0.754, 0.754]:
		Pallet.plank(st, rng, Vector3(side, 1.46, -0.010), Vector3(0.072, 0.90, 0.040), 1)
	for slope: float in [-1.0, 1.0]:                               # le toit : trois planches qui se recouvrent de chaque côté
		var side := SurfaceTool.new()
		side.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 3:
			Pallet.plank(side, rng, Vector3(rng.randf_range(-0.012, 0.012), -i * 0.010, 0.075 + i * 0.125), Vector3(1.94, 0.018, 0.145), 0)
		var tilt := Basis(Vector3.RIGHT, 0.46) if slope > 0.0 else Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, 0.46)
		st.append_from(side.commit(), 0, Transform3D(tilt, Vector3(0, 2.275, 0.03)))
	Pallet.plank(st, rng, Vector3(0, 2.262, 0.03), Vector3(1.98, 0.045, 0.045), 0)
	for side: float in [-0.80, 0.80]:                              # pignons
		Pallet.plank(st, rng, Vector3(side, 2.155, 0.03), Vector3(0.05, 0.13, 0.30), 2)
	st.set_material(Pallet.wood())
	_show(st.commit(), true)

	var sheet := QuadMesh.new()
	sheet.size = Vector2(1.44, 0.90)
	var paper := StandardMaterial3D.new()
	paper.albedo_texture = load("res://assets/boulots/annonces.jpg")
	paper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	paper.roughness = 0.92
	paper.metallic_specular = 0.25
	sheet.material = paper
	var front := _show(sheet, false)
	front.position = Vector3(0, 1.46, 0.006)
	front.rotation.y = PI

	var sign := BoxMesh.new()                                      # la planche peinte du haut
	sign.size = Vector3(1.10, 0.15, 0.022)
	sign.material = JobProps.paint(Color(0.055, 0.17, 0.115), 0.62)
	_show(sign, true).position = Vector3(0, 2.055, -0.045)
	JobProps.text(self, "Petites annonces", Vector3(0, 2.058, -0.058), 0.0, 0.098, Color(0.93, 0.89, 0.76), 40.0, "enseigne")


func _show(mesh: Mesh, shadow: bool) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.layers = 2
	m.visibility_range_end = FAR
	if not shadow:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m
