extends Node
func _ready() -> void:
	var world := World.new()
	add_child(world)
	world.build()
	var t := Traffic.new()
	add_child(t)
	t.world = world
	t._network()
	for id in world.region.roads:
		var r: Dictionary = world.region.roads[id]
		var l := 0.0
		for i in range(1, r.points.size()):
			l += r.points[i].distance_to(r.points[i - 1])
		print("ROUTE ", id, " n=", r.points.size(), " long=", int(l), " large=", r.width, " de ", r.points[0].round(), " à ", r.points[-1].round(), " clés ", r.keys())
	for id in t.edges:
		var e: Dictionary = t.edges[id]
		var l := 0.0
		for i in range(1, e.points.size()):
			l += e.points[i].distance_to(e.points[i - 1])
		print("TRONCON ", id, " ", e.a, "→", e.b, " long=", int(l), " large=", e.width)
	var col: PackedVector3Array = world.region.roads["col"].points
	for p in [["belvédère", world.places.belvedere_point], ["granges", Vector3(-655, 14.4, 71)], ["carrière", world.places.quarry_center], ["station", world.places.station_point]]:
		var best := INF
		var who := ""
		for id in world.region.roads:
			var pts: PackedVector3Array = world.region.roads[id].points
			var walked := 0.0
			for i in pts.size():
				if i:
					walked += pts[i].distance_to(pts[i - 1])
				var d := pts[i].distance_to(p[1])
				if d < best:
					best = d
					who = "%s indice %d (%d m) à %.0f m, point %s" % [id, i, walked, d, pts[i].round()]
		print("LIEU ", p[0], " ", who)
	print("BOUCLE village n=", world.race_path.size(), " départ ", world.start_index, " ", world.race_path[world.start_index])
	get_tree().quit()
