extends "res://scripts/phone/phone_page.gd"
## Mon compte : ce qu'il reste, et où est passé l'argent.

func build(page: VBoxContainer, _topic: Variant) -> void:
	var c := Kit.card()
	c.add_child(Kit.text("Il te reste", 14, Kit.SOFT))
	c.add_child(UIKit.label("%d €" % State.money, 38, Kit.INK))
	page.add_child(c.get_parent())
	var list: Array = PhoneBook.book()["money"].duplicate()
	list.reverse()
	var day := -1
	for l: Array in list:
		if int(l[2]) != day:
			day = int(l[2])
			page.add_child(Kit.title("Aujourd'hui" if day == JobBook.day() else ("Hier" if day == JobBook.day() - 1 else "Jour %d" % (day + 1))))
		var row := HBoxContainer.new()
		row.add_child(Kit.text(l[0], 16))
		row.add_child(UIKit.label("%+d €" % int(l[1]), 16, Kit.GREEN if int(l[1]) > 0 else Kit.INK))
		page.add_child(row)
	if list.is_empty():
		page.add_child(Kit.text("Tes prochaines dépenses et tes gains s'écriront ici.", 15, Kit.SOFT))
