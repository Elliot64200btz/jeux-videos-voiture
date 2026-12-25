extends Node
## Banc d'essai : accélération en ligne droite de chaque voiture, avec les valeurs internes.

func _ready() -> void:
	State.save_path = "user://test_dbg.json"
	# Piste d'essai plate et sans obstacle
	var ground := StaticBody3D.new()
	ground.add_to_group("Road")
	var shape := BoxShape3D.new()
	shape.size = Vector3(6000, 2, 40)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = -1.0
	ground.add_child(cs)
	add_child(ground)
	var cond := 0.0
	for arg in OS.get_cmdline_user_args():
		if arg.is_valid_float():
			cond = float(arg)
	for id in ["citadine", "berline", "coupe"]:
		var slots := State.wreck_slots() if cond == 0.0 else _full(cond)
		var car := GameCar.new()
		var look := State.wreck_look(id)
		look["alignment"] = 0.0
		car.configure(id, slots, look)
		add_child(car)
		car.damage_enabled = false
		car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-2900, 0.1, 0)))
		await _wait(1.0)
		car.engine_running = true
		car.throttle_input = 1.0
		var t := 0.0
		var t100 := -1.0
		var top := 0.0
		for i in 80:
			await _wait(0.5)
			t += 0.5
			var v := car.linear_velocity.length() * 3.6
			top = maxf(top, v)
			if t100 < 0.0 and v >= 100.0:
				t100 = t
			if i % 4 == 3:
				print("%s t=%4.1f v=%5.1f gear=%d rpm=%5.0f clutch=%.1f/%5.1f couple=%5.1f thr=%.2f brake=%.0f tcs=%s slip=%.2f/%.2f x=%.0f temp=%.0f" % [
					id, t, v, car.current_gear, car.motor_rpm, car.clutch_amount, car.clutch_torque, car.torque_output,
					car.throttle_amount, car.brake_force, car.tcs_active, car.front_axle.get_max_wheel_slip_y(),
					car.rear_axle.get_max_wheel_slip_y(), car.global_position.x, car.temperature])
		print("== %s : max %.0f km/h en 40 s, 0-100 en %.1f s, max_torque=%.0f frein=%.0f" % [id, top, t100, car.max_torque, car.max_brake_force])
		car.throttle_input = 0.0
		car.brake_input = 1.0
		var v0 := car.linear_velocity.length() * 3.6
		var x0 := car.global_position.x
		var bt := 0.0
		while car.linear_velocity.length() > 1.0 and bt < 12.0:
			await _wait(0.1)
			bt += 0.1
		print("   freinage %.0f -> 0 km/h : %.1f s, %.0f m" % [v0, bt, car.global_position.x - x0])
		car.queue_free()
		await _wait(0.2)
	get_tree().quit()


func _full(c: float) -> Dictionary:
	var out := {}
	for slot in Data.SLOTS:
		out[slot] = null if slot == "turbo" else State.make_part(slot, "std", c)
	return out


func _wait(s: float) -> void:
	for i in int(s * 120.0):
		await get_tree().physics_frame
