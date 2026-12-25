extends Node3D
## Croquis de réglage : -- <dossier> <mode> [arguments]

var args: PackedStringArray
var ink := Fil.new()


func _ready() -> void:
	args = OS.get_cmdline_user_args()
	await call("_do_" + args[1])
	get_tree().quit()


func new_model(id: String) -> CarModel:
	var model := CarModel.new()
	add_child(model)
	var slots := {}
	for slot in State.wreck_slots(id):
		slots[slot] = State.make_part(slot, "std", 1.0) if not slot in ["turbo", "spoiler"] else null
	model.setup(id, slots, State.wreck_look(id), [])
	model.add_static_wheels()
	return model


func _do_volant() -> void:
	ink.add_box(Transform3D(Basis.IDENTITY, Vector3(0, -0.05, 0)), Vector3(12, 0.1, 12), Color(0.4, 0.4, 0.4))
	for id: String in args[2].split(","):
		var model := new_model(id)
		ink.add_car(model, ["fender_l"])
		for kind: String in args[3].split(","):
			var h := Humanoid.new()
			model.add_child(h)
			h.build(preload("res://tests/_mouvements.gd").BODIES[kind])
			h.drive(model)
			ink.add_person(h)
			print(id, " ", kind, " ", h.driving.fit, " écart des mains ", snappedf(h.posture().gap, 0.001))
			for state: String in args[5].split(","):
				h.driving.steer = {"gauche": 3.0, "droite": -3.0}.get(state, 0.0)
				h.driving._right = 1.0 if state == "frein" else 0.0
				h.driving.stop = h.driving._right
				h.driving.gas = 1.0 if state == "gaz" else 0.0
				h.driving.shift = 1.0 if state == "vitesse" else 0.0
				h.driving.clutch = h.driving.shift
				h.driving.pose()
				h.posture().apply()
				model.nodes["steering"].basis = model.rest_of("steering").basis * Basis(Vector3(0, 0, 1), h.driving.steer)
				var s: Vector3 = Vector3(h.driving.cockpit.x, 0.6, h.driving.cockpit.seat_z)
				for v in args[4].split(","):
					for n in ["door_l", "body", "interior", "floor", "hood"]:
						model.nodes[n].visible = true
					var path := "%s/%s_%s_%s_%s.fil" % [args[0], id, kind, state, v]
					match v:
						"cote":
							model.nodes["door_l"].visible = false
							ink.draw(path, s + Vector3(-2.3, 0.25, -0.25), s + Vector3(0, 0.12, -0.25), 32.0)
						"biais":
							model.nodes["door_l"].visible = false
							ink.draw(path, s + Vector3(-1.7, 0.75, -1.3), s + Vector3(0, 0.08, -0.2), 38.0)
						"pieds":
							for n in ["door_l", "body"]:
								model.nodes[n].visible = false
							ink.draw(path, s + Vector3(-0.95, 0.12, -0.35), s + Vector3(0.05, -0.17, -0.65), 48.0)
						"jambes":
							for n in ["body", "hood", "door_l"]:
								model.nodes[n].visible = false
							ink.draw(path, s + Vector3(-0.75, 0.85, -0.85), s + Vector3(0, 0.02, -0.38), 36.0)
						"dessus":
							for n in ["body", "hood"]:
								model.nodes[n].visible = false
							ink.draw(path, s + Vector3(0.25, 1.6, -0.55), s + Vector3(0, 0, -0.35), 38.0)
						"dessous":
							ink.draw(path, s + Vector3(-1.0, -0.52, -1.3), s + Vector3(0, -0.36, -0.55), 60.0)
						"interieur":
							ink.draw(path, model.info["eye"] + Vector3(0.28, 0.02, 0.18), s + Vector3(-0.02, -0.02, -0.62), 75.0)
			ink._people.erase(h)
			h.free()
		ink._cars.erase(model)
		model.free()


const KINDS := {"monte": [true, true], "descend": [false, true], "monte_d": [true, false], "descend_d": [false, false]}


func _do_entree() -> void:
	ink.add_box(Transform3D(Basis.IDENTITY, Vector3(0, -0.05, 0)), Vector3(12, 0.1, 12), Color(0.4, 0.4, 0.4))
	for id: String in args[2].split(","):
		var model := new_model(id)
		ink.add_car(model, [])
		for kind: String in args[3].split(","):
			for way: String in args[4].split(","):
				var h := Humanoid.new()
				model.add_child(h)
				h.build(preload("res://tests/_mouvements.gd").BODIES[kind])
				h.drive(model)
				ink.add_person(h)
				var e := CarEntry.new(h, model, KINDS[way][0], KINDS[way][1])
				var shots := Array(args[5].split(",")).map(func(t: String) -> float: return float(t))
				var x := 1.0 if KINDS[way][1] else -1.0
				while e.clock < 1.8 and not shots.is_empty():
					e.advance(1.0 / 60.0)
					model._process(1.0 / 60.0)
					if e.clock >= shots[0]:
						e.pose(1.0 / 60.0)
						h.posture().apply()
						for v: String in args[6].split(","):
							var path := "%s/%s_%s_%s_%.2f_%s.fil" % [args[0], id, kind, way, shots[0], v]
							match v:
								"arriere":
									ink.draw(path, Vector3(-2.7 * x, 1.7, 2.9), Vector3(-0.85 * x, 0.72, 0.0), 40.0)
								"avant":
									ink.draw(path, Vector3(-3.0 * x, 1.6, -2.7), Vector3(-0.8 * x, 0.72, 0.1), 40.0)
								"dessus":
									ink.draw(path, Vector3(-1.4 * x, 4.2, 0.3), Vector3(-0.9 * x, 0.0, 0.0), 42.0)
						shots.pop_front()
				model.opening["door_l"] = 0.0
				model.opening["door_r"] = 0.0
				for i in 80:
					model._process(1.0 / 60.0)
				ink._people.erase(h)
				h.free()
		ink._cars.erase(model)
		model.free()


## Sauts, franchissements et gestes : -- <dossier> pied <gabarits> <mouvement:temps/temps…,>
func _do_pied() -> void:
	ink.add_box(Transform3D(Basis.IDENTITY, Vector3(0, -0.05, 0)), Vector3(12, 0.1, 12), Color(0.45, 0.45, 0.42))
	var boxes: Array = ink.plates.duplicate()
	for kind: String in args[2].split(","):
		for order: String in args[3].split(","):
			var what := order.get_slice(":", 0)
			var h := Humanoid.new()
			add_child(h)
			h.build(preload("res://tests/_mouvements.gd").BODIES[kind])
			ink.add_person(h)
			ink.plates = boxes.duplicate()
			var pace := 0.0
			var take := 0.0
			match what:
				"saut":
					h.gait.perform(Moves.crouch(), 0.06, 0.10, false, true)
					take = 0.09
				"foulee":
					pace = 4.6
				"grimpe":
					ink.add_box(Transform3D(Basis.IDENTITY, Vector3(0, 0.475, -1.05)), Vector3(3, 0.95, 1.2), Color(0.62, 0.55, 0.45))
					h.gait.perform_at(Moves.climb(0.95, 0.45, h.gait.unit), Transform3D(Basis.IDENTITY, Vector3(0, 0.95, -0.45)))
				"enjambe":
					ink.add_box(Transform3D(Basis.IDENTITY, Vector3(0, 0.45, -0.575)), Vector3(3, 0.9, 0.25), Color(0.62, 0.55, 0.45))
					h.gait.perform_at(Moves.vault(0.9, 0.45, 0.25, -0.9, h.gait.unit), Transform3D(Basis.IDENTITY, Vector3(0, 0.9, -0.45)))
				"rampe":
					h.gait.perform(Moves.crawl(), 0.01, 0.3)
				_:
					h.gesture(what)
			var shots := Array(order.get_slice(":", 1).split("/")).map(func(t: String) -> float: return float(t))
			var t := 0.0
			var up := 0.0
			var vy := 0.0
			var flying := false
			while not shots.is_empty():
				var dt := 1.0 / 60.0
				t += dt
				if what in ["saut", "foulee"] and not flying and t >= take and t < take + dt * 1.5:
					flying = true
					vy = 3.3
					h.gait.airborne = true
					h.gait.perform(Moves.hop() if what == "saut" else Moves.stride(h.leading_foot()), 0.07, 0.15, false, true)
				if flying:
					up += vy * dt
					vy -= 9.8 * dt
					if up <= 0.0:
						up = 0.0
						flying = false
						take = -1.0
						h.gait.airborne = false
						h.gait.perform(Moves.land(0.2, pace > 1.0), 0.05, 0.22)
				h.position = Vector3(0, up, 0)
				if h.gait.fixed and h.gait.overlay != null:
					var root := h.gait.overlay.at("racine", h.gait.clock)
					h.position = h.gait.anchor * Vector3(root[0], root[1], root[2])
				h.animate(pace, dt)
				h._player.advance(dt)
				h.gait.pose(dt)
				h.posture().apply()
				if t >= shots[0]:
					ink.draw("%s/%s_%s_%.2f.fil" % [args[0], kind, what, shots[0]], Vector3(-2.9, 1.35, -1.9) if what != "pousser" else Vector3(-3.4, 1.2, 0), Vector3(0, 0.85, -0.25), 40.0)
					shots.pop_front()
			ink._people.erase(h)
			h.free()
