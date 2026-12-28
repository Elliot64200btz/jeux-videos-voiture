extends "res://scripts/phone/phone_page.gd"
## Messages : les amis, et les gens du coin (Marcel, les patrons, les acheteurs).

func build(page: VBoxContainer, topic: Variant) -> void:
	if topic == null:
		_list(page)
	elif phone.post.friend(str(topic)).is_empty():
		_local(page, str(topic))
	else:
		_friend(page, phone.post.friend(str(topic)))


func _list(page: VBoxContainer) -> void:
	var post: Node = phone.post
	for f: Dictionary in post.friends:
		var lines: Array = post.threads.get(f.number, [])
		var n := int(post.unread.get(f.number, 0))
		page.add_child(Kit.row(f.name, _short(str(lines[-1].text)) if not lines.is_empty() else "Écris-lui le premier mot", str(n) if n > 0 else "",
			phone.go.bind("messages", f.number), true, Kit.RED))
	for t: Array in PhoneBook.threads():
		page.add_child(Kit.row(t[0], _short(t[1]), str(t[2]) if int(t[2]) > 0 else "", phone.go.bind("messages", t[0]), true, Kit.RED))
	if page.get_child_count() == 0:
		page.add_child(Kit.text("Aucun message. Les conseils de Marcel se rangent ici, et tes amis peuvent t'écrire.", 16, Kit.SOFT))


func _short(words: String) -> String:
	return words if words.length() < 62 else words.left(60) + "…"


func _local(page: VBoxContainer, who: String) -> void:
	phone.heading(who)
	for t: Array in PhoneBook.texts_of(who):
		page.add_child(Kit.bubble(t[1], false, "Jour %d" % (int(t[2]) + 1)))
	PhoneBook.read(who)
	_bottom()


func _friend(page: VBoxContainer, f: Dictionary) -> void:
	phone.heading(f.name)
	var post: Node = phone.post
	for l: Dictionary in post.threads.get(f.number, []):
		var when := Time.get_datetime_dict_from_unix_time(int(l.at) + int(Time.get_time_zone_from_system().bias) * 60)
		page.add_child(Kit.bubble(l.text, l.mine, "%02d:%02d%s" % [when.hour, when.minute, ("  ✓" if l.get("got", false) else "  …") if l.mine else ""]))
	phone.writing(page, "a " + str(f.number), "Ton message", 240, "Envoyer", func(t: String) -> void: post.write(f.number, t))
	post.read(f.number)
	_bottom()


## On ouvre une conversation sur ses derniers mots.
func _bottom() -> void:
	await phone.get_tree().process_frame
	await phone.get_tree().process_frame
	if is_instance_valid(phone) and phone.is_inside_tree() and phone.topic != null:
		phone._scroll.scroll_vertical = 1000000
