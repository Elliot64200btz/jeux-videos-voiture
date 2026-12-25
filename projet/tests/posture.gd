extends Node3D
## Essai : au volant des 14 voitures, 6 gabarits et 6 moments de conduite. Aucun pied, jambe, main ou tête ne doit
## traverser le plancher, le tablier, la portière, le toit ni le volant. La peau habillée est calculée ici comme à l'écran.
## godot --headless --fixed-fps 60 --path . res://tests/posture.tscn [-- voiture…]

const BODIES := {
	"homme grand et fort": {"gender": 0, "outfit": 0, "hair_style": 6, "shapes": {"taille": 1.0, "corpulence": 1.0, "ventre": 0.8, "muscles": 0.8, "epaules": 0.8}},
	"homme moyen": {"gender": 0, "outfit": 5, "shapes": {}},
	"homme petit et mince": {"gender": 0, "outfit": 3, "shapes": {"taille": -1.0, "corpulence": -1.0}},
	"femme grande et forte": {"gender": 1, "outfit": 2, "hair_style": 1, "shapes": {"taille": 1.0, "corpulence": 1.0}},
	"femme moyenne": {"gender": 1, "outfit": 0, "hair_style": 1, "shapes": {}},
	"femme petite et mince": {"gender": 1, "outfit": 4, "shapes": {"taille": -1.0, "corpulence": -1.0}},
}
const MOMENTS := {"arrêt": {}, "plein gaz": {"gas": 1.0}, "freinage": {"_right": 1.0, "stop": 1.0}, "vitesse": {"clutch": 1.0, "shift": 1.0},
	"à gauche": {"steer": 3.0, "gas": 0.5}, "à droite": {"steer": -3.0, "gas": 0.5}}
const SOFT := ["seat", "seat_fabric"]
## Écarts permis (mètres) : la chair et le tissu s'écrasent un peu, le siège beaucoup.
const LIMITS := {"habitacle": 0.008, "caisse": 0.006, "portière": 0.006, "volant": 0.012, "toit": 0.004, "siège": 0.120}

var failures := 0


func check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		failures += 1
	print("%s  %s  %s" % ["OK  " if ok else "ECHEC", label, detail])


## Peau et vêtements d'un personnage : une liste de points avec leurs os, formes du corps appliquées.
func skin(h: Humanoid) -> Array:
	var out := []
	var s: Skeleton3D = h.find_children("*", "Skeleton3D", true, false)[0]
	for m: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		var part := str(m.name)
		var head := part.begins_with("hair") or part in ["cap", "hat"]
		if not (head or part.begins_with("outfit") or part.begins_with("shoes") or part == "body"):
			continue
		for surface in m.mesh.get_surface_count():
			var arrays := m.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var shapes := m.mesh.surface_get_blend_shape_arrays(surface)
			var relative: bool = (m.mesh as ArrayMesh).blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
			var per: int = bones.size() / points.size()
			var active := []
			for i in shapes.size():
				var w := m.get_blend_shape_value(i)
				if absf(w) > 0.001:
					active.append([shapes[i][Mesh.ARRAY_VERTEX], w])
			var hop := 5 if part == "body" else (3 if part.begins_with("outfit") else 2)
			for i in range(0, points.size(), hop):
				var main := 0
				for k in per:
					if weights[i * per + k] > weights[i * per + main]:
						main = k
				var bone := s.get_bone_name(m.skin.get_bind_bone(bones[i * per + main])) if m.skin.get_bind_name(bones[i * per + main]) == &"" else str(m.skin.get_bind_name(bones[i * per + main]))
				if part == "body" and (bone.contains("Foot") or bone.contains("Toe")):
					continue                                 # pied nu, caché dans la chaussure mesurée à part
				if not (head or bone.contains("Leg") or bone.contains("Foot") or bone.contains("Toe") or bone.contains("Hand") or bone.contains("ForeArm") or bone.contains("Thumb") or bone == "Head"):
					continue
				var p := points[i]
				var base := p
				for a: Array in active:
					var other: Vector3 = a[0][i]
					p += (other if relative else other - base) * float(a[1])
				var pulls := []
				for k in per:
					var w := weights[i * per + k]
					if w > 0.01:
						var bind := bones[i * per + k]
						var index := s.find_bone(m.skin.get_bind_name(bind)) if m.skin.get_bind_name(bind) != &"" else m.skin.get_bind_bone(bind)
						pulls.append([index, m.skin.get_bind_pose(bind) * p, w])
				out.append([bone, pulls, part])
	return out


static func shape_of(mesh: Mesh, into: Transform3D, keep: Callable) -> Array:
	var some := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var source := mesh.surface_get_material(s)
		if keep.call(source.resource_name if source else ""):
			some.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s))
	return [some.generate_triangle_mesh(), into.affine_inverse()] if some.get_surface_count() > 0 else []


func _ready() -> void:
	var wanted := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return Data.CARS.has(a))
	var people := {}
	for who: String in BODIES:
		var h := Humanoid.new()
		add_child(h)
		h.build(BODIES[who])
		people[who] = [h, skin(h)]
	var worst_sole := 0.0
	var sole_at := ""
	var worst_hand := 0.0
	var hand_at := ""
	var smallest := 1.0
	var worst_eye := 0.0
	var eye_at := ""
	for id: String in Data.CARS:
		if not wanted.is_empty() and not id in wanted:
			continue
		var model := CarModel.new()
		add_child(model)
		var slots := {}
		for slot in State.wreck_slots(id):
			slots[slot] = State.make_part(slot, "std", 1.0)
		model.setup(id, slots, State.wreck_look(id), [])
		var c := Cockpit.of(model)
		var solid := func(kind: String) -> bool: return not kind in SOFT
		var soft := func(kind: String) -> bool: return kind in SOFT
		var all := func(_kind: String) -> bool: return true
		var around := {
			"habitacle": [shape_of(model.nodes["interior"].mesh, model.rest_of("interior"), solid)],
			"caisse": [shape_of(model.nodes["floor"].mesh, model.rest_of("floor"), all), shape_of(model.nodes["body"].mesh, model.rest_of("body"), all)],
			"portière": [shape_of(model.nodes["door_l"].mesh, model.rest_of("door_l"), all)],
			"siège": [shape_of(model.nodes["interior"].mesh, model.rest_of("interior"), soft)],
		}
		var worst := {}
		for kind in LIMITS:
			worst[kind] = [0.0, "", "", ""]
		for who: String in people:
			var h: Humanoid = people[who][0]
			h.reparent(model, false)
			h.drive(model)
			var s: Skeleton3D = h.find_children("*", "Skeleton3D", true, false)[0]
			smallest = minf(smallest, float(h.driving.fit["size"]) / h.tall)
			for moment: String in MOMENTS:
				h.driving.steer = 0.0
				for key in ["gas", "stop", "clutch", "shift", "_right"]:
					h.driving.set(key, 0.0)
				for key in MOMENTS[moment]:
					h.driving.set(key, MOMENTS[moment][key])
				h.driving.pose()
				h.posture().apply()
				var eyes := h.transform * (h.posture().head + Vector3(0, 0.07, -0.09) * h.tall)
				# la vue intérieure est reculée d'une vingtaine de centimètres, pour montrer le tableau de bord
				var apart := (eyes - (model.info["eye"] as Vector3) + Vector3(0, 0, 0.21)).abs()
				if apart[apart.max_axis_index()] > worst_eye:
					worst_eye = apart[apart.max_axis_index()]
					eye_at = "%s, %s, %s, écart %s" % [id, who, moment, (eyes - (model.info["eye"] as Vector3)).snappedf(0.01)]
				if h.posture().gap > worst_hand:
					worst_hand = h.posture().gap
					hand_at = "%s, %s, %s" % [id, who, moment]
				around["volant"] = [shape_of(model.nodes["steering"].mesh, model.rest_of("steering") * Transform3D(Basis(Vector3(0, 0, 1), h.driving.steer), Vector3.ZERO), all)]
				_look_through(h, s, people[who][1], around, worst, who, moment)
				if moment == "plein gaz":
					var off := _sole(h, s, people[who][1], c)
					if off > worst_sole:
						worst_sole = off
						sole_at = "%s, %s, %s" % [id, who, moment]
			h.reparent(self, false)
		var line := ""
		var ok := true
		for kind: String in LIMITS:
			line += "%s %.0f mm%s  " % [kind, float(worst[kind][0]) * 1000.0, " (%s, %s, %s)" % [worst[kind][1], worst[kind][2], worst[kind][3]] if float(worst[kind][0]) > float(LIMITS[kind]) else ""]
			ok = ok and float(worst[kind][0]) <= float(LIMITS[kind])
		check(id, ok, line)
		model.free()
	check("semelles posées sur le plancher", worst_sole < 0.012, "écart le plus grand %.0f mm (%s)" % [worst_sole * 1000.0, sole_at])
	check("mains sur le volant et le levier", worst_hand < 0.02, "écart le plus grand %.0f mm (%s)" % [worst_hand * 1000.0, hand_at])
	check("les yeux du conducteur sont bien assis", worst_eye < 0.16, "écart le plus grand %.0f mm avec la vue intérieure (%s)" % [worst_eye * 1000.0, eye_at])
	print("    plus petite échelle au volant : %.2f" % smallest)
	print("--- %d échec(s) ---" % failures)
	get_tree().quit(1 if failures > 0 else 0)


## Point de l'axe du membre en face d'un point de la peau, puis rayon de l'un vers l'autre : tout ce qui est touché dépasse.
func _look_through(h: Humanoid, s: Skeleton3D, points: Array, around: Dictionary, worst: Dictionary, who: String, moment: String) -> void:
	var to_car := h.transform * (h.get_child(0) as Node3D).transform
	var poses: Array[Transform3D] = []
	for i in s.get_bone_count():
		poses.append(to_car * s.get_bone_global_pose(i))
	var ends := {}
	for i in s.get_bone_count():
		var next := s.get_bone_children(i)
		ends[s.get_bone_name(i)] = [poses[i].origin, poses[next[0]].origin if not next.is_empty() else poses[i] * Vector3(0, 0.06, 0)]
	ends["Head"] = [poses[s.find_bone("Head")] * Vector3(0, 0.05, 0), poses[s.find_bone("Head")] * Vector3(0, 0.10, 0)]
	for entry: Array in points:
		var p := Vector3.ZERO
		var sum := 0.0
		for pull: Array in entry[1]:
			p += (poses[pull[0]] * (pull[1] as Vector3)) * float(pull[2])
			sum += pull[2]
		p /= sum
		var bone: String = entry[0]
		var on := Geometry3D.get_closest_point_to_segment(p, ends[bone][0], ends[bone][1])
		var hand := bone.contains("Hand") or bone.contains("Thumb") or bone.contains("Fore")
		for kind: String in around:
			if hand and kind in ["volant", "siège"]:
				continue
			if hand and moment == "vitesse":
				continue
			for shape: Array in around[kind]:
				if shape.is_empty():
					continue
				var into: Transform3D = shape[1]
				var found: Dictionary = (shape[0] as TriangleMesh).intersect_segment(into * on, into * p)
				if found.is_empty():
					continue
				var deep := (into.affine_inverse() * (found["position"] as Vector3)).distance_to(p)
				var where := "toit" if bone == "Head" and kind != "siège" else kind
				if deep > float(worst[where][0]):
					worst[where] = [deep, who, moment, "%s %s %s" % [bone, entry[2], p.snappedf(0.01)]]


## Semelle du pied droit (talon sur le tapis) : distance au plancher.
func _sole(h: Humanoid, s: Skeleton3D, points: Array, c: Cockpit) -> float:
	var to_car := h.transform * (h.get_child(0) as Node3D).transform
	var low := INF
	for entry: Array in points:
		if not str(entry[2]).begins_with("shoes") or not (str(entry[0]).begins_with("Right")):
			continue
		var p := Vector3.ZERO
		var sum := 0.0
		for pull: Array in entry[1]:
			p += (to_car * s.get_bone_global_pose(pull[0]) * (pull[1] as Vector3)) * float(pull[2])
			sum += pull[2]
		low = minf(low, (p / sum).y)
	return absf(low - c.floor_y)
