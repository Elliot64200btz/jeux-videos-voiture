extends Node
## Mesures brutes : repères d'habitacle des 14 voitures.
func _ready() -> void:
	for id: String in Data.CARS:
		var m := CarModel.new()
		add_child(m)
		m.setup(id, State.wreck_slots(id), State.wreck_look(id), [])
		var t := Time.get_ticks_usec()
		var c := Cockpit.of(m)
		t = Time.get_ticks_usec() - t
		print("%-9s %.1f ms  S %.3f  sol %.3f  gaz %s  frein %s  embr %s  repos %.3f paroi %.3f  tunnel %.3f  panneau %.3f  bord %.3f à %.2f" % [id, t / 1000.0, c.seat_z, c.floor_y, c.throttle.snappedf(0.001), c.brake.snappedf(0.001), c.clutch.snappedf(0.001), c.rest_x, c.wall, c.tunnel, c.panel, c.dash_z, c.dash_y])
		print("          pommeau %s frein à main %s volant %s r %.3f  assise %s  dossier %s  toit %s" % [c.knob.snappedf(0.001), c.lever.snappedf(0.001), c.wheel.origin.snappedf(0.001), c.rim,
			[-0.2, -0.1, 0.0, 0.1].map(func(d: float) -> String: return "%.3f" % c.seat_y(c.seat_z + d)), [0.6, 0.75, 0.9, 1.0].map(func(y: float) -> String: return "%.3f" % (c.back_z(y) - c.seat_z)),
			[-0.1, 0.0, 0.1, 0.2].map(func(d: float) -> String: return "%.3f" % c.roof_y(c.seat_z + d))])
		print("          tablier %s  charnière %s  portière %s -> %s  poignée %s  accoudoir %s  loquet %s  seuil %s" % [[0.06, 0.12, 0.18].map(func(d: float) -> String: return "%.3f" % c.board_z(c.rest_x, c.floor_y + d)),
			c.hinge.snappedf(0.001), c.door.position.snappedf(0.01), c.door.end.snappedf(0.01), c.handle.snappedf(0.001), c.pull.snappedf(0.001), c.latch.snappedf(0.001), c.sill.snappedf(0.001)])
		m.free()
	get_tree().quit()
