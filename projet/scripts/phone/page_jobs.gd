extends "res://scripts/phone/phone_page.gd"
## Boulots : tout ce qui embauche aujourd'hui, à pied ou en voiture.

func build(page: VBoxContainer, topic: Variant) -> void:
	if topic != null:
		_one(page, str(topic))
		return
	if game.jobs.current != null:
		var now: Job = game.jobs.current
		page.add_child(Kit.text("Tu travailles : %s" % JobBook.JOBS[now.id]["title"], 17))
		page.add_child(Kit.action("Arrêter ce boulot", func() -> void:
			phone.close()
			game.jobs.stop("choix"), true, Kit.RED))
	var hot := JobBook.rush()
	for part: Array in [["À pied", false], ["Avec ta voiture", true]]:
		page.add_child(Kit.title(part[0]))
		for id: String in JobBook.ORDER:
			var j: Dictionary = JobBook.JOBS[id]
			if j.get("car", false) != part[1]:
				continue
			var why: String = game.jobs.refusal(id)
			page.add_child(Kit.row(j["title"], "%s, %s" % [JobBook.BOSSES[j["boss"]]["name"], j["gain"]] if why == "" else why,
				"+50 %" if id == hot and why == "" else "", phone.go.bind("boulots", id), true, Kit.RED))
	var earned := int(JobBook.book()["earned"])
	if earned > 0:
		page.add_child(Kit.text("Gagné en tout avec les petits boulots : %d €." % earned, 14, Kit.SOFT))


func _one(page: VBoxContainer, id: String) -> void:
	var j: Dictionary = JobBook.JOBS[id]
	var b: Dictionary = JobBook.BOSSES[j["boss"]]
	var why: String = game.jobs.refusal(id)
	phone.heading(j["title"])
	var c := Kit.card()
	c.add_child(Kit.text(j["about"], 16))
	c.add_child(Kit.text("%s, %s, de %s" % [b["name"], b["place"], JobBook.hours_text(j["boss"])], 14, Kit.SOFT))
	c.add_child(Kit.text("%s     %s" % [j["gain"], JobBook.stars_text(j["boss"])], 17, Kit.GREEN))
	page.add_child(c.get_parent())
	if id == JobBook.rush():
		page.add_child(Kit.text("Coup de feu aujourd'hui : payé moitié plus !", 16, Kit.RED))
	if why != "":
		page.add_child(Kit.text(why, 16, Kit.RED))
	if j.get("car", false):
		page.add_child(Kit.action("Je suis partant", _take.bind(id), why == "" and game.jobs.current == null, Kit.GREEN))
	else:
		var p: Vector3 = Jobs.place_of(id)
		page.add_child(Kit.action("M'y emmener (%s)" % far(Vector2(p.x, p.z)), guide_to.bind(j["title"], Vector2(p.x, p.z))))


func _take(id: String) -> void:
	phone.close()
	game.jobs.brief(id)
