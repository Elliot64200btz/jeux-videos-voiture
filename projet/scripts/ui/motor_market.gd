extends "res://scripts/ui/motor_page.gd"
## Page « Moteurs » : ceux du joueur, et le catalogue de Marcel. Celui qu'on regarde apparaît sur le banc.

var _seen := ""                          # moteur du catalogue qu'on regarde
var _mine := -1                          # ou l'un des siens


func open() -> void:
	_seen = ""
	_mine = int(Yard.book()["on"])
	bench.look("")


func leave() -> void:
	if _seen != "" or _mine != int(Yard.book()["on"]):
		stand.show_engine(Yard.current())
	_seen = ""


func fill(left: VBoxContainer, right: VBoxContainer, _foot: VBoxContainer) -> void:
	var own := Yard.own()
	title(left, "Les tiens, %d sur %d" % [own.size(), Yard.ROOM])
	for i in own.size():
		var b: Dictionary = own[i]
		var gone := Build.missing(b).size()
		var tag := "cassé" if str(b.get("broken", "")) != "" else ("%d pièces à poser" % gone if gone > 0 else ("%d ch" % roundi(b["top"]["ch"]) if b.has("top") else "complet"))
		row(left, "%s%s" % ["● " if i == int(Yard.book()["on"]) else "", Build.spec(b)["code"]], tag, BAD if tag == "cassé" else UIKit.TEXT, _show_mine.bind(i), true, _seen == "" and i == _mine, 15)
	title(left, "Chez Marcel, d'occasion")
	for layout: String in Specs.FAMILY:
		for oil: bool in [false, true]:
			var some := Specs.ENGINES.keys().filter(func(c: String) -> bool: return Specs.ENGINES[c]["layout"] == layout and Specs.diesel(Specs.ENGINES[c]) == oil)
			if some.is_empty():
				continue
			some.sort_custom(func(x: String, y: String) -> bool: return float(Specs.ENGINES[x]["price"]) < float(Specs.ENGINES[y]["price"]))
			left.add_child(UIKit.label("%s%s" % [Specs.FAMILY[layout], ", diesel" if oil else ""], 13, UIKit.MUTED))
			for c: String in some:
				var s: Dictionary = Specs.ENGINES[c]
				row(left, s["code"], "%d ch, %s" % [roundi(s["ch"][0]), money(Yard.deal_price(c, "complet"))], UIKit.TEXT, _look_at.bind(c), true, c == _seen, 14)
	if _seen != "":
		_offer(right, _seen)
	elif _mine >= 0 and _mine < own.size():
		_card(right, _mine)


func _sheet(box: VBoxContainer, code: String) -> void:
	var s: Dictionary = Specs.ENGINES[code]
	box.add_child(UIKit.label(s["code"], 24, UIKit.ORANGE))
	box.add_child(UIKit.wrapped("%s, %d" % [s["say"], int(s["year"])], 15, UIKit.TEXT))
	for line: Array in [["Cylindrée", "%s cm³" % Shops.spaced(roundi(Specs.size(s)))],
		["Alésage × course", "—" if Specs.rotary(s) else ("%.1f × %.1f mm" % [s["bore"], s["stroke"]]).replace(".", ",")],
		["Puissance", "%d ch à %s tr/min" % [roundi(s["ch"][0]), Shops.spaced(roundi(s["ch"][1]))]],
		["Couple", "%d Nm à %s tr/min" % [roundi(s["nm"][0]), Shops.spaced(roundi(s["nm"][1]))]],
		["Zone rouge", "%s tr/min" % Shops.spaced(roundi(s["red"]))]]:
		if line[1] == "—":
			continue
		var h := HBoxContainer.new()
		box.add_child(h)
		var l := UIKit.label(line[0], 14, UIKit.MUTED)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.add_child(UIKit.label(line[1], 14))
	box.add_child(UIKit.wrapped(str(s["tale"]), 14, UIKit.TEXT))


func _offer(box: VBoxContainer, code: String) -> void:
	_sheet(box, code)
	box.add_child(HSeparator.new())
	var full := Yard.own().size() >= Yard.ROOM
	if full:
		box.add_child(UIKit.wrapped("Plus de place chez Marcel : revends d'abord un moteur.", 14, FAIR))
	for kind: String in Yard.DEALS:
		var price := Yard.deal_price(code, kind)
		row(box, Yard.DEALS[kind][0], money(price), UIKit.TEXT if State.money >= price else BAD, _buy.bind(code, kind), not full, false, 15)
	box.add_child(UIKit.wrapped("Complet, il tourne tout de suite. Bloc nu, tu choisis chaque pièce.", 13))


func _card(box: VBoxContainer, i: int) -> void:
	var b: Dictionary = Yard.own()[i]
	_sheet(box, b["code"])
	box.add_child(HSeparator.new())
	box.add_child(UIKit.label("État moyen : %d %%" % roundi(Build.condition(b) * 100.0), 15, tint_of(Build.condition(b))))
	if b.has("top"):
		box.add_child(UIKit.label("Ton meilleur passage : %d ch, %d Nm" % [roundi(b["top"]["ch"]), roundi(b["top"]["nm"])], 15))
	if i != int(Yard.book()["on"]):
		box.add_child(UIKit.button("Mettre sur le banc", _choose.bind(i), true, 16))
	if b.get("gift", false):
		box.add_child(UIKit.wrapped("Cadeau de Marcel : celui-là ne se vend pas.", 13))
	else:
		box.add_child(UIKit.button("Revendre : %s" % money(Yard.worth(b)), _sell.bind(i), true, 14))


func _look_at(code: String) -> void:
	_seen = code
	stand.show_engine(Build.fresh(code))
	bench.refresh()


func _show_mine(i: int) -> void:
	_seen = ""
	_mine = i
	stand.show_engine(Yard.own()[i])
	bench.refresh()


func _choose(i: int) -> void:
	Yard.put_on_stand(i)
	bench.kept.emit()
	_show_mine(i)


func _buy(code: String, kind: String) -> void:
	if not bench.pay(Yard.deal_price(code, kind)):
		return
	var luck := RandomNumberGenerator.new()
	luck.randomize()
	Yard.add_engine(Yard.make_deal(code, kind, luck))
	bench.kept.emit()
	bench.say("Il est à toi, et déjà sur le banc.")
	_show_mine(Yard.own().size() - 1)


var _sure := -1                          # deuxième appui pour confirmer une vente


func _sell(i: int) -> void:
	var b: Dictionary = Yard.own()[i]
	if _sure != i:
		_sure = i
		bench.say("Vendre ce %s pour %s ? Appuie encore une fois pour confirmer." % [Build.spec(b)["code"], money(Yard.worth(b))])
		return
	_sure = -1
	bench.pay(-Yard.worth(b))
	Yard.remove_engine(i)
	_mine = int(Yard.book()["on"])
	stand.show_engine(Yard.current())
	bench.kept.emit()
	bench.refresh()
