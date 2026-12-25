extends Node
## Compte les surfaces fixes du village et ce qui s'y ajoute par maison.
func _ready() -> void:
	var w := World.new()
	add_child(w)
	w.build()
	var own := 0
	var shade := 0
	var tris := 0
	for mi: MeshInstance3D in w.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.get_parent() is Region or w.region.is_ancestor_of(mi) or w.places.is_ancestor_of(mi) or w.scenery.is_ancestor_of(mi):
			continue
		if mi.global_position.length() > 300.0 or not mi.visible:
			continue
		var n := mi.mesh.get_surface_count()
		var is_far := mi.visibility_range_begin > 0.0
		if not is_far and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and not (mi.visibility_range_end > 0.0 and mi.visibility_range_end < 30.0):
			own += n
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and not is_far:
			shade += n
		for s in n:
			tris += (mi.mesh as ArrayMesh).surface_get_array_index_len(s) / 3 if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_array_index_len(s) > 0 else 0
	print("SURFACES vues ", own, " ombres ", shade, " triangles ", tris)
	OS.kill(OS.get_process_id())
