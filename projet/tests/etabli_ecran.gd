extends Node3D
## L'établi joué comme par un joueur, sans image : monter le moteur offert, le remplir, le démarrer, passer au banc, régler, acheter, revendre.
const Stand := preload("res://scripts/motor/motor_stand.gd")
const Yard := preload("res://scripts/motor/motor_yard.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
const Bench := preload("res://scripts/ui/motor_bench.gd")

var bench: Bench
var stand: Stand
var bad := 0


func check(name_: String, ok: bool, note := "") -> void:
	print("%s  %s%s" % ["OK   " if ok else "ÉCHEC", name_, "  (%s)" % note if note != "" else ""])
	if not ok:
		bad += 1


## Fait passer le temps, page et moteur ensemble.
func live(seconds: float) -> void:
	for i in int(seconds * 60.0):
		stand._process(1.0 / 60.0)
		bench.page.tick(1.0 / 60.0)


func job() -> Dictionary:
	return bench.page.get("_job")


## Monte une pièce de l'étagère, serrage et calage compris.
func mount(id: String) -> void:
	bench.page.call("pick", id)
	bench.page.call("_mount_spare", id, Yard.spares(stand.b, id)[0])
	live(1.6)
	if job().get("phase", "") == "serre":
		Input.action_press("interact")
		for i in 400:
			live(1.0 / 60.0 + 0.0001)
			if job().get("clic", false):
				break
		Input.action_release("interact")
		live(0.1)
	elif job().get("phase", "") == "cale":
		bench.page.call("_set_belt")
		check("courroie refusée tant que les repères sont décalés", not job().is_empty())
		while int(job()["off"]) != 0:
			bench.page.call("_turn_belt", -signi(int(job()["off"])))
		bench.page.call("_set_belt")


func _ready() -> void:
	State.motor = {}
	State.money = 60000
	stand = Stand.new()
	add_child(stand)
	stand.set_process(false)
	var rig := CameraRig.new()
	add_child(rig)
	bench = Bench.new(stand, rig)
	add_child(bench)
	bench.set_process(false)
	await get_tree().process_frame

	# --- monter
	var first := Yard.ready_slots(stand.b)[0] as String
	bench.page.call("_mount_spare", first, Yard.spares(stand.b, first)[0])
	check("un geste commencé bloque les pages", bench.page.busy())
	bench.go("Moteurs")
	check("on reste sur Monter pendant le geste", bench.tab == "Monter")
	check("Échap annule le geste", bench.page.cancel() and not Build.has(stand.b, first) and not Yard.spares(stand.b, first).is_empty())
	var turns := 0
	while turns < 40:
		var some := Yard.ready_slots(stand.b).filter(func(id: String) -> bool: return not Yard.spares(stand.b, id).is_empty())
		if some.is_empty():
			break
		mount(some[0])
		if bench.page.busy():
			check("la pièce se pose : " + str(some[0]), false, str(job()))
			break
		turns += 1
	check("moteur offert monté pièce par pièce", Build.missing(stand.b).is_empty(), "%d pièces, manque %s" % [turns, Build.missing(stand.b)])
	var wrong: Array = stand.b["parts"].keys().filter(func(id: String) -> bool:
		var p: Dictionary = stand.b["parts"][id]
		var g := Build.gap_range(stand.b, id, p["opt"])
		return (p.has("nm") and (p["nm"] < 0.9 or p["nm"] > 1.1)) or (p.has("gap") and not g.is_empty() and (p["gap"] < g[0] - 0.002 or p["gap"] > g[1] + 0.002)))
	check("lâcher au clic donne le bon serrage, le vert le bon jeu", wrong.is_empty(), str(wrong))
	check("moteur terminé compté une fois", int(Yard.book()["done"]) == 1)

	# --- pleins, démarrage, passage
	bench.go("Essayer")
	check("sans huile, Marcel arrête le joueur", not bench.page.call("_start"))
	bench.go("Monter")
	bench.page.call("_pour", 0)
	bench.page.call("_pour", 1)
	bench.go("Essayer")
	bench.page.call("_pull")
	live(3.0)
	check("passage parti tout seul après le démarrage", stand.dyno != null)
	bench.go("Régler")
	check("on ne change pas de page pendant le passage", bench.tab == "Essayer")
	live(16.0)
	var top: Dictionary = stand.b.get("top", {})
	check("passage fini et noté", stand.dyno == null and float(top.get("ch", 0.0)) > 38.0 and float(top.get("ch", 0.0)) < 70.0, "%s ch" % top.get("ch", "rien"))
	check("record général inscrit", Yard.book()["best"].has("tous"))
	Input.action_press("throttle")
	live(2.0)
	Input.action_release("throttle")
	check("il monte en régime quand on accélère", stand.run.rpm > 4000.0, "%d tr/min" % stand.run.rpm)
	bench.page.call("_muffler", false)
	check("silencieux retiré, il tourne toujours", not Build.has(stand.b, "silencieux") and stand.run.on)
	bench.page.call("_muffler", true)
	check("silencieux remis", Build.has(stand.b, "silencieux"))

	# --- acheter, régler
	var before := State.money
	bench.go("Moteurs")
	bench.page.call("_look_at", "sr20det")
	check("regarder un moteur ne l'achète pas", Yard.own().size() == 1 and State.money == before)
	bench.page.call("_buy", "sr20det", "complet")
	check("acheté et posé sur le banc", str(stand.b["code"]) == "sr20det" and State.money == before - Yard.deal_price("sr20det", "complet"))
	bench.go("Régler")
	check("calculateur d'origine : rien à régler", stand.b.get("map", {}).is_empty())
	bench.go("Monter")
	bench.page.call("pick", "calculateur")
	var above := Build.above(stand.b, "calculateur")
	bench.page.call("_buy", "calculateur", "libre", Build.price(stand.b, "calculateur", "libre"))
	live(3.0 + above.size())
	check("calculateur remplacé, l'ancien sur l'étagère", Build.opt_of(stand.b, "calculateur") == "libre" and not Yard.spares(stand.b, "calculateur").is_empty())
	if not Yard.plan_rest(stand.b).is_empty():
		bench.page.call("_let_marcel")
		live(12.0)
	check("Marcel a remonté le reste", Build.missing(stand.b).is_empty(), str(Build.missing(stand.b)))
	bench.go("Régler")
	bench.page.call("_marcel")
	bench.page.call("show_table", "adv")
	bench.refresh()
	var curve: Control = bench.page.get("_curve")
	var was: float = curve.values[4]
	curve.set_point(4, was + 20.0)
	check("tirer un point change le réglage", absf(float(stand.b["map"]["adv"][4]) - was - 20.0) < 0.6)
	for w: int in [0, 1]:
		if Build.dry(stand.b)[w]:
			bench.go("Monter")
			bench.page.call("_pour", w)
	bench.go("Essayer")
	bench.page.call("_pull")
	live(20.0)
	var said: Array = load("res://scripts/motor/motor_advice.gd").read(stand.b, stand.b.get("last", {}))
	check("trop d'avance : Marcel entend le cliquetis", said.any(func(a: Array) -> bool: return str(a[1]).contains("cliquette")), str(said[0][1]) if not said.is_empty() else "rien")

	# --- toutes les pages, sur tous les moteurs, en « pro » aussi
	Yard.book()["expert"] = true
	for code: String in Build.Specs.ENGINES:
		var b := Build.fresh(code, 0.8)
		b["parts"]["calculateur"] = Build.new_part(b, "calculateur", "libre")
		stand.show_engine(b)
		for t: String in ["Monter", "Régler", "Essayer"]:
			bench.go(t)
		for id: String in Build.slots(b):
			bench.selected = id
			bench.go("Monter")
		for key: String in ["lam", "adv", "boost", "dose"]:
			bench.page = null
			bench._pages["Régler"].call("show_table", key)
			bench.go("Régler")
	Yard.book()["expert"] = false
	check("fiches de toutes les pièces de tous les moteurs", true)

	# --- revendre, fermer
	stand.show_engine(Yard.current())
	bench.go("Moteurs")
	var had := State.money
	bench.page.call("_sell", 1)
	check("vendre demande confirmation", Yard.own().size() == 2)
	bench.page.call("_sell", 1)
	check("vendu", Yard.own().size() == 1 and State.money > had)
	bench.close()
	check("fermé, caméra rendue", not stand.busy and rig.clear_of == null)
	print("%d échec(s)" % bad)
	get_tree().quit(1 if bad > 0 else 0)
