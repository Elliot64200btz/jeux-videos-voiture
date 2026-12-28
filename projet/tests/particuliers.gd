extends "res://tests/boulots.gd"
## Voitures entre particuliers : places libres, vices réels et trouvables, négociation, essai, achat, et vendre la sienne.

const Private := preload("res://scripts/dealer/private.gd")
const JobYard := preload("res://scripts/jobs/job_yard.gd")
const ChoreJob := preload("res://scripts/jobs/chore_job.gd")


func _ready() -> void:
	await begin("user://test_particuliers.json")
	rules()
	await places()
	await deal()
	selling()
	await screens()
	print("--- %d échec(s) ---" % failures)
	OS.kill(OS.get_process_id())


func rules() -> void:
	var ads := Private.ads()
	var spots := {}
	for ad: Dictionary in ads:
		spots[int(ad["spot"])] = true
	check("quatre annonces à des endroits différents", ads.size() == Private.ADS and spots.size() == Private.ADS)
	check("les mêmes si on revient", Private.ads().size() == Private.ADS and Private.ads()[0] == ads[0])
	var found := 0
	var wanted := 0
	var fine := true
	for k in 60:
		var ad := Private.make(k % Private.SPOTS.size())
		wanted += ad["faults"].size()
		for c: String in Private.CHECKS:
			Private.look(ad, c)
		found += ad["seen"].size()
		var full := int(ad["price"])
		var low := Private.fair(ad)
		fine = fine and low < full and low >= mini(100, full) and int(ad["price"]) > 0
		var no := Private.haggle(ad, int(low * 0.5))
		fine = fine and not no[0]
		fine = fine and Private.haggle(ad, low)[0]
	check("tous les vices se trouvent en vérifiant tout", found == wanted and wanted > 40, "%d sur %d" % [found, wanted])
	check("négociation : offre ridicule refusée, offre juste acceptée", fine)
	var odo := Private.make(0)
	odo["faults"] = ["compteur"]
	Private._hurt(odo, "compteur")
	check("compteur trafiqué", int(odo["km"]) > int(odo["entry"]["odometer"]) + 60000)


func places() -> void:
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for i in Private.SPOTS.size():
		var at: Transform3D = main.sellers._spot_of(i)
		main.avatar.global_position = at.origin + Vector3(6, 1.0, 0)
		await wait(0.8)
		var box := BoxShape3D.new()
		box.size = Vector3(1.9, 1.2, 4.4)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = box
		q.transform = at.translated(Vector3(0, 0.95, 0))
		q.collision_mask = 3
		var mine: Array = []
		if main.sellers._stands.has(i):
			mine = [main.sellers._stands[i][1].get_rid()]
		q.exclude = mine
		var hits: Array = space.intersect_shape(q, 4).map(func(h: Dictionary) -> String: return str(h["collider"]))
		var road: float = main.world.region.road_distance(at.origin.x, at.origin.z)
		var spot := Vector2(at.origin.x, at.origin.z)
		var works: bool = JobYard.LAWNS.all(func(r: Rect2) -> bool: return not r.grow(3.2).has_point(spot))
		works = works and ChoreJob.CORNERS.all(func(c: Array) -> bool: return Vector2(c[0], c[1]).distance_to(spot) > 3.0) \
			and JobYard.FLOWERS.all(func(f: Array) -> bool: return Vector2(f[0].x, f[0].z).distance_to(spot) > 3.5)
		check("ne gêne aucun petit boulot : %s" % Private.SPOTS[i][5], works, spot)
		check("place libre : %s" % Private.SPOTS[i][5], hits.is_empty() and road > 1.5, "%s, route à %.1f m, sol %.2f" % [hits, road, at.origin.y])


func deal() -> void:
	var ad: Dictionary = Private.ads()[0]
	ad["faults"] = ["choc", "pneus"]
	ad["seen"] = []
	Private._hurt(ad, "choc")
	Private._hurt(ad, "pneus")
	var spot := int(ad["spot"])
	main.avatar.global_position = main.sellers._spot_of(spot) * Vector3(-3.2, 0.2, 1.5)
	await wait(6.0)
	check("la voiture et son vendeur sont là", main.sellers._stands.has(spot), main.sellers._stands.keys())
	var car: ParkedCar = main.sellers._stands[spot][1]
	main.avatar.global_position = car.global_transform * Vector3(-1.9, 0.2, 0.8)
	await wait(0.4)
	var said: Array = main._find_interaction()
	check("on peut la voir", str(said[0]).contains("Voir la voiture"), said[0])
	(said[1] as Callable).call()
	await wait(0.2)
	main.sellers._check(main.modal, ad, "roues")
	await wait(4.0)
	check("pneus lisses trouvés", ad["seen"] == ["pneus"] and main.modal != null, ad["seen"])
	State.money = 90000
	var plate := State.plate
	main.sellers._try_out(main.modal, ad)
	await wait(3.0)
	check("essai chez un particulier", State.car_id == ad["entry"]["car_id"] and main.driving and State.garage.size() == 1, State.car_id)
	hold("throttle", true)
	await wait(1.2)
	release_all()
	main.trial.finish()
	await wait(3.0)
	check("retour : ma voiture, et le choc senti sur la route", State.plate == plate and "choc" in ad["seen"], ad["seen"])
	check("la voiture du vendeur est de nouveau visible", car.visible and car.collision_layer == 2)
	var asked := int(ad["price"])
	var low := Private.fair(ad)
	main.sellers._propose(main.modal, ad, low)
	await wait(0.2)
	check("prix négocié", int(ad["price"]) == low and low < asked, "%d au lieu de %d" % [low, asked])
	var cash := State.money
	var id: String = ad["entry"]["car_id"]
	main.sellers._buy(main.modal, ad)
	await wait(1.0)
	check("achetée", State.car_id == id and State.money == cash - low and State.garage.size() == 1 and State.garage[0]["plate"] == plate and not Private.ads().has(ad), State.money)
	main._set_driving(false)
	await wait(0.3)


func selling() -> void:
	var cash := State.money
	Private.sell(0, 0)
	check("mise en vente", State.garage.is_empty() and Private.sales().size() == 1)
	check("rien avant l'heure", Private.settle().is_empty())
	var price := int(Private.sales()[0]["price"])
	Private.sales()[0]["at"] = 0.0
	var out := Private.settle()
	check("vendue", out.size() == 1 and State.money == cash + price and Private.sales().is_empty(), price)
	State.garage.append(State.used_car("kompakt", 0.8))
	Private.sell(0, 2)
	Private.sales()[0].merge({"at": 0.0, "sold": false}, true)
	Private.settle()
	check("invendue : elle revient", State.garage.size() == 1 and Private.sales().is_empty())
	State.save_game()
	State.load_game()
	check("annonces gardées après rechargement", Private.ads().size() >= 3, Private.ads().size())


func screens() -> void:
	var seen := 0
	for topic: Variant in [null, "autos", "autos_vendre", Private.ads()[0], Vector2i(0, 0)]:
		main.open_phone("annonces")
		await wait(0.2)
		var p: Control = main.modal
		if topic != null:
			p.go("annonces", topic)
			await wait(0.2)
		seen += 1 if p.find_children("*", "Label", true, false).size() > 2 else 0
		p.close()
		await wait(0.2)
	check("pages du téléphone", seen == 5, seen)
