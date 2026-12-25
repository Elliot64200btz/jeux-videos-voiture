extends Node
## Tonneaux mesurés sans image : la voiture tombe sur le toit et on suit chaque choc. Arguments : <voiture> [km/h] [hauteur] [détail]
var car: GameCar


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var id: String = args[0] if args.size() > 0 else "coupe"
	var speed := float(args[1]) / 3.6 if args.size() > 1 else 19.0
	var high := float(args[2]) if args.size() > 2 else 2.6
	var ground := StaticBody3D.new()
	ground.add_to_group("Road")
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 2, 400)
	cs.shape = box
	ground.add_child(cs)
	ground.position.y = -1.0
	add_child(ground)
	var slots := State.wreck_slots(id)
	for slot in slots:
		if slots[slot] != null or not (slot in ["turbo", "spoiler"]):
			slots[slot] = State.make_part(slot, "std", 1.0)
	var look := State.wreck_look(id)
	look.merge({"rust": 0.0, "growth": 0.0, "alignment": 0.0, "lost_caps": [], "windows": []}, true)
	car = GameCar.new()
	car.configure(id, slots, look, [])
	add_child(car)
	car.damage_enabled = true
	for i in 3:
		await get_tree().physics_frame
	car.impact.connect(func(kind: String, s: float) -> void: print("   >> choc %s %.1f m/s en %s" % [kind, s, car._contact.snapped(Vector3.ONE * 0.01)]))
	for tilt in [0.93, 0.62, -0.8]:
		car.clear_impacts()
		car.look["windows"] = []
		car.refresh_look()
		print("== couchée à %d degrés, %d km/h" % [int(rad_to_deg(PI * tilt)), int(speed * 3.6)])
		car.teleport(Transform3D(Basis(Vector3.BACK, PI * tilt), Vector3(0, high, 0)))
		car._damage_cooldown = 0.0             # sinon la chute tombe pendant la protection qui suit un déplacement
		car.linear_velocity = Vector3(-speed * 0.3 * signf(tilt), -speed * 0.35, -speed)
		car.angular_velocity = Vector3(0, 0, 3.0 * signf(tilt))
		for t in 360:
			await get_tree().physics_frame
			if args.has("détail") and t < 140 and t % 3 == 0:
				print("%.3f s : vy %5.2f  debout %5.2f  contact %s âge %.2f  repos %.2f  pic %d" % [t / 120.0, car.linear_velocity.y, car.global_basis.y.y,
					car._contact.snapped(Vector3.ONE * 0.01), car._contact_age, car._damage_cooldown, car._peak_ticks])
		print("   impacts : ", car.impacts.map(func(h: Array) -> String: return "(%.2f %.2f %.2f) %.0f cm" % [h[0], h[1], h[2], float(h[7]) * 100.0]))
		print("   vitres : ", car.look.get("windows", []))
	print("--- fini ---")
	OS.kill(OS.get_process_id())
