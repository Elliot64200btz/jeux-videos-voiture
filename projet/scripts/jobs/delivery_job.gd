class_name DeliveryJob
extends Job
## Livraisons à pied dans le village : le pain et les journaux de Paulette (« bread »), les colis de Josiane (« parcels »).
## Trouver la bonne porte, sonner, donner ce qui a été commandé, sans courir comme un fou : tout tient dans les bras.

const GOODS := {
	"baguette": ["baguette", "baguettes"], "boule": ["boule de campagne", "boules de campagne"], "sachet": ["sachet de croissants", "sachets de croissants"],
	"journal": ["journal", "journaux"], "colis_petit": ["petit colis", "petits colis"], "colis_moyen": ["gros colis", "gros colis"], "colis_long": ["colis long", "colis longs"]}
## Les habitants : nom, femme ou non, âge, manie, et ce qu'ils disent en ouvrant (pain, puis colis).
const PEOPLE := [
	["Mme Perrin", 1, 0.95, "sourd", "« Vous dites ? Le pain ? Oui, oui, comme d'habitude ! »", "« Un colis ? Parlez plus fort, mon petit. »"],
	["M. Colas", 0, 0.7, "", "« Ah, le journal. Voyons si mon canard a encore perdu la course. »", "« C'est mon rétroviseur ! Le troisième. Cette rue est trop étroite. »"],
	["Mme Diallo", 1, 0.35, "", "« Parfait, les enfants ont fini hier soir ce que j'avais gardé pour ce matin. »", "« Ah, les plaquettes ! Mon mari dit qu'il les montera dimanche. Lequel, il ne dit pas. »"],
	["M. Vasseur", 0, 0.55, "chien", "« N'ayez pas peur, il aboie mais il n'a plus de dents. »", "« Rex ! Laisse le monsieur ! Pardon. C'est pour moi, ça ? »"],
	["Mlle Marchetti", 1, 0.15, "", "« Chut, je révise. Merci, tu me sauves mon petit-déjeuner. »", "« Mon pommeau de vitesse ! Enfin une vraie priorité dans ma vie. »"],
	["M. Nguyen", 0, 0.5, "", "« Croustillante ? Faites voir… Oui. Vous pouvez partir. »", "« Vous êtes à l'heure. Notez-le, ça n'arrive jamais. »"],
	["Mme Roussel", 1, 0.6, "bavard", "« Entrez, entrez ! Enfin non, restez là, j'ai lavé. Vous savez ce que m'a dit la voisine ? »", "« Posez ça là. Non, là. Non… là. Voilà. Je vous ai parlé de mon genou ? »"],
	["M. Lemaire", 0, 0.85, "absent", "", ""],
	["M. Garcia", 0, 0.3, "", "« Je rentre du boulot, moi. Alors bonne nuit, et merci. »", "« Le filtre à air ! Elle va respirer, ma vieille. »"],
	["Mme Schmitt", 1, 0.75, "", "« Vous êtes le nouveau ? L'ancien écrasait les croissants. »", "« Josiane emballe toujours comme si ça partait sur la Lune. »"],
	["M. Benali", 0, 0.4, "", "« Hé, tu es celui qui retape l'épave de Marcel ! Respect. »", "« Des bougies ! Avec ça, elle démarre au quart de tour. Enfin, j'espère. »"],
	["Mme Fournier", 1, 0.5, "absent", "", ""],
	["M. Petit", 0, 0.65, "", "« Je fais deux mètres et je m'appelle Petit. Allez-y, riez. »", "« Merci. Et le joint aussi ? Non ? Bon. On attendra le joint. »"],
	["Mme Da Silva", 1, 0.45, "", "« Merci ! Tenez, gardez la monnaie, vous avez couru. »", "« Ah, mon essuie-glace. Il a plu trois semaines, évidemment il arrive au soleil. »"],
	["Dr Morel", 0, 0.6, "", "« Vite, j'ai un patient. Enfin, il est patient, lui. »", "« Un colis ? Pas des radiographies, j'espère. »"],
	["Mme Lambert", 1, 0.25, "", "« Le bébé vient de s'endormir. Merci de ne pas avoir… bon, il est réveillé. »", "« C'est le siège enfant ! Enfin son attache. Merci ! »"],
]
const WRONG := ["« Ah non, je n'ai rien demandé. Regardez le numéro ! »", "« Ce n'est pas ici. Mais ça sent bon. »", "« Vous vous trompez de porte, jeune gens. »"]
const START := Jobs.PAULETTE

var _doors: Array = []                   # toutes les portes : {at, yaw, number, street, who, sill}
var _stops: Array = []                   # celles de la tournée : {door, order, state 0|1|2, score}
var _bag := {}                           # ce qu'on porte encore : objet -> nombre
var _wobble := 0.0
var _last_yaw := 0.0
var _said := ""
var _fallen: Array = []                  # tombés par terre : [noeud, objet]
var _bell := {}                          # sonnette en cours : {door, rings, wait}
var _open: Dictionary = {}               # porte ouverte : {door, leaf, dark, npc, time}
var _lost := 0
var _wrong := 0
var _tips := 0
var _back := false                       # tournée finie : revenir voir Paulette


static func lesson(id: String) -> Array:
	var goods := "Le pain chaud, le journal, et on sourit" if id == "bread" else "Josiane écrit le nom sur chaque colis. Lis bien avant de donner"
	return ["Paulette : « %s. Les gens d'ici se couchent tôt, se lèvent tôt et râlent tôt. »" % goods,
		"La liste reste affichée à droite : le numéro, le nom et la commande. Les portes à livrer sont sur la petite carte, le numéro est sur la plaque bleue.",
		"Sonne avec %s, attends qu'on ouvre, puis donne exactement ce qui est écrit. Certains sont durs d'oreille." % Controls.label("interact"),
		"Tu peux courir avec %s, mais tout bouge dans tes bras : si la jauge arrive au bout, quelque chose tombe." % Controls.label("run")]


static func hurdle(_j: Jobs) -> String:
	return ""


func begin() -> void:
	center = Vector3(0, 0, 40)
	reach = 125.0
	_number_doors()
	var count := 4 if help == 2 else 5
	var near: Array = _doors.filter(func(d: Dictionary) -> bool: return d["at"].distance_to(START) < 95.0)
	var chosen := draw(near, count)
	chosen.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _angle(a["at"]) < _angle(b["at"]))
	var way := 0.0
	var from := START
	var sizes: Array = draw(["colis_petit", "colis_moyen", "colis_long", "colis_petit", "colis_moyen"], count)
	for i in chosen.size():
		var order := {}
		if id == "bread":
			order["baguette"] = dice.randi_range(1, 2)
			for extra in draw(["boule", "sachet", "journal", "journal"], dice.randi_range(1, 2)):
				order[extra] = 1
		else:
			order[sizes[i]] = 1
		for g in order:
			_bag[g] = int(_bag.get(g, 0)) + int(order[g])
		_stops.append({"door": chosen[i], "order": order, "state": 0, "score": 1.0, "late": false})
		way += from.distance_to(chosen[i]["at"])
		from = chosen[i]["at"]
	limit = roundf((way * 1.35 / 2.9 + 17.0 * count + 25.0) / 5.0) * 5.0
	_said = "Paulette : « La première porte, c'est %s. File ! »" % _address(_stops[0]["door"])
	_load_arms()
	_last_yaw = game.avatar.body.rotation.y
	game._on_place_chosen([_stops[0]["door"]["who"][0], Vector2(_stops[0]["door"]["at"].x, _stops[0]["door"]["at"].z)])


func _angle(p: Vector3) -> float:
	return atan2(p.z - 38.0, p.x - 5.0)


# --- Les portes ---------------------------------------------------------------------------------------------------

## Numérote les portes du village, rue par rue, et y pose une plaque bleue. Chaque habitant garde sa maison.
func _number_doors() -> void:
	var rows := {"rue Principale": [], "rue du Lavoir": [], "rue Basse": []}
	for d: Array in game.world.doors:
		var p: Vector3 = d[0]
		if p.z > 2.0 and p.z < 6.0 and p.x > -84.0 and p.x < -24.0:
			rows["rue Principale"].append(d)
		elif absf(p.x - 64.75) < 1.5 and p.z > 20.0 and p.z < 75.0:
			rows["rue du Lavoir"].append(d)
		elif absf(p.z - 71.0) < 1.5 and p.x > -36.0 and p.x < 52.0:
			rows["rue Basse"].append(d)
	var blue := JobProps.paint(Color(0.02, 0.07, 0.24), 0.25)
	var white := JobProps.paint(Color(0.85, 0.86, 0.86), 0.3)
	var mb := MeshBuilder.new()
	var who := 0
	for street: String in rows:
		var list: Array = rows[street]
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0].x + a[0].z < b[0].x + b[0].z)
		var number := 1
		for d: Array in list:
			var face := Basis(Vector3.UP, d[1])
			var plate: Vector3 = d[0] + face * Vector3(-0.86, 1.66, 0.03)
			mb.box(white, plate, Vector3(0.25, 0.19, 0.016), d[1])
			mb.box(blue, plate + face * Vector3(0, 0, 0.004), Vector3(0.232, 0.172, 0.016), d[1])
			JobProps.text(self, str(number), plate + face * Vector3(0, 0, 0.014), float(d[1]) + PI, 0.15, Color(0.95, 0.96, 0.97), 30.0, "large")
			_doors.append({"at": d[0] + face * Vector3(0, 0, 0.75), "sill": d[0], "yaw": d[1], "number": number, "street": street, "who": PEOPLE[who % PEOPLE.size()]})
			who += 1
			number += 2
	var holder := Node3D.new()
	add_child(holder)
	mb.commit(holder)


func _address(door: Dictionary) -> String:
	return "%s, au %d %s" % [door["who"][0], door["number"], door["street"]]


func _stop_at(door: Dictionary) -> Dictionary:
	for s in _stops:
		if s["door"] == door:
			return s
	return {}


# --- Ce qu'on porte ------------------------------------------------------------------------------------------------

func _load_arms() -> void:
	var count := 0
	for g in _bag:
		count += int(_bag[g])
	var tray := "cagette" if id == "bread" else ""
	carry(tray if tray != "" else ("colis_petit" if count > 0 else ""), clampf(0.10 + count * 0.035, 0.0, 0.4))
	carried = "cagette" if id == "bread" else "colis_moyen"
	for c in arms.get_children():
		if id != "bread":
			c.queue_free()
	var k := 0
	var high := -0.10
	for g: String in _bag:
		for i in int(_bag[g]):
			var m := JobProps.make(g)
			arms.add_child(m)
			if id == "bread":
				match g:
					"baguette":
						m.position = Vector3(-0.02, 0.06 + 0.035 * (k % 3), -0.10 + 0.055 * (k % 4))
						m.rotation = Vector3(0.0, 0.10 * (k % 3 - 1), 0.10)
					"boule": m.position = Vector3(0.12 - 0.20 * (i % 2), 0.05, 0.08)
					"sachet":
						m.position = Vector3(-0.14 + 0.16 * (i % 2), 0.06, 0.07)
						m.rotation.y = 0.4 * i
					"journal":
						m.position = Vector3(0.20 - 0.03 * i, 0.12, 0.02 + 0.03 * i)
						m.rotation.z = 1.2
			else:
				var box := m.mesh.get_aabb()
				m.position = Vector3(0, high - box.position.y, 0)
				m.rotation.y = 0.12 * (k % 3 - 1)
				high += box.size.y + 0.004
			k += 1
	if count == 0 and id != "bread":
		put_down()


func tick(delta: float) -> void:
	_shake(delta)
	if not _bell.is_empty():
		_bell["wait"] = float(_bell["wait"]) - delta
		if _bell["wait"] <= 0.0:
			_answer()
	if not _open.is_empty():
		_open["time"] = float(_open["time"]) + delta
		if _open.has("closing") and float(_open["time"]) > float(_open["closing"]) or game.avatar.global_position.distance_to(_open["door"]["at"]) > 3.2:
			_shut()                          # servi, ou reparti sans rien donner : il faudra sonner de nouveau
	if seconds > limit + 60.0 and not _back:
		_said = "Paulette : « Tout le monde a mangé des biscottes. On arrête là. »"
		_finish()


## Courir et tourner sec secoue tout ; marcher droit calme le jeu.
func _shake(delta: float) -> void:
	var a: PlayerAvatar = game.avatar
	var pace := Vector2(a.velocity.x, a.velocity.z).length()
	var turn := absf(angle_difference(_last_yaw, a.body.rotation.y)) / maxf(delta, 0.001)
	_last_yaw = a.body.rotation.y
	if arms == null or _left() == 0:
		_wobble = 0.0
		return
	var push := maxf(0.0, pace - 2.4) * 0.15 + minf(turn, 6.0) * pace * 0.09
	_wobble = clampf(_wobble + (push - (0.42 if pace < 0.5 else 0.20)) * delta, 0.0, 1.0)
	arms.rotation.z = sin(seconds * 9.0) * 0.16 * _wobble
	arms.position.x = sin(seconds * 6.3) * 0.05 * _wobble
	if _wobble >= 1.0:
		_wobble = 0.35
		_drop_one()


func _left() -> int:
	var n := 0
	for g in _bag:
		n += int(_bag[g])
	return n


func _drop_one() -> void:
	var kinds: Array = _bag.keys().filter(func(g: String) -> bool: return int(_bag[g]) > 0)
	var g: String = kinds[randi() % kinds.size()]
	_bag[g] = int(_bag[g]) - 1
	var a: PlayerAvatar = game.avatar
	var at: Vector3 = a.global_position + a.body.global_basis * Vector3(0.35, 0, -0.5)
	var m := JobProps.put(self, g, ground(at.x, at.z), randf() * TAU)
	_fallen.append([m, g])
	Son.play("choc_leger_0", -8.0, 1.3)
	_said = "Oh non ! %s par terre. Ramasse, et marche un peu." % str(GOODS[g][0]).capitalize()
	_load_arms()


func _pick_up(i: int) -> void:
	var f: Array = _fallen.pop_at(i)
	(f[0] as Node3D).queue_free()
	_bag[f[1]] = int(_bag.get(f[1], 0)) + 1
	_lost += 1
	_said = "Un coup de manche, et on n'a rien vu."
	Son.play("frottement", -14.0, 1.4)
	_load_arms()


# --- Sonner, ouvrir, donner ----------------------------------------------------------------------------------------------

func offer(at: Vector3) -> Array:
	for i in _fallen.size():
		if at.distance_to((_fallen[i][0] as Node3D).global_position) < 1.4:
			return ["Ramasser : %s" % GOODS[_fallen[i][1]][0], _pick_up.bind(i)]
	if _back:
		return ["Rendre la cagette à Paulette" if id == "bread" else "Dire à Paulette que tout est livré", _finish] if at.distance_to(START) < 3.0 else []
	if not _open.is_empty():
		if at.distance_to(_open["door"]["at"]) < 2.0 and not _open.has("closing"):
			return ["Donner à %s" % _open["door"]["who"][0], _give]
		return []
	for d in _doors:
		if at.distance_to(d["at"]) < 1.35:
			if not _stop_at(d).is_empty() and _stop_at(d)["state"] == 2:
				return []
			if not _bell.is_empty() and _bell["door"] == d:
				return ["Sonner encore au %d" % d["number"], _ring.bind(d)] if float(_bell["wait"]) > 1.2 else []
			return ["Sonner au %d %s" % [d["number"], d["street"]], _ring.bind(d)]
	if at.distance_to(START) < 2.6 and seconds > 8.0:
		return ["Rendre la tournée à Paulette", _finish if _served() > 0 else jobs.stop.bind("choix")]
	return []


func _ring(d: Dictionary) -> void:
	Son.play_at("sonnette", d["sill"] + Vector3(0, 1.5, 0), 2.0)
	var again: bool = not _bell.is_empty() and _bell["door"] == d
	if again:
		_bell["rings"] = int(_bell["rings"]) + 1
	else:
		_bell = {"door": d, "rings": 1, "wait": 1.4}
	var quirk: String = d["who"][3]
	if quirk == "sourd":
		_bell["wait"] = 0.9 if int(_bell["rings"]) >= 3 else 6.0
		_said = "Personne… Pourtant la télé hurle. Sonne encore." if int(_bell["rings"]) < 3 else ""
	elif quirk == "absent" and not again and not _stop_at(d).is_empty():
		_bell["wait"] = 2.6
	elif quirk == "chien" and not again:
		Son.play_at("aboiement", d["sill"] + Vector3(0, 0.6, 0), 0.0)
		_bell["wait"] = 1.8


func _answer() -> void:
	var d: Dictionary = _bell["door"]
	var rings := int(_bell["rings"])
	_bell = {}
	var s := _stop_at(d)
	var who: Array = d["who"]
	if who[3] == "sourd" and rings < 3:
		_said = "Toujours rien. Sonne plus longtemps : %s est dur d'oreille." % who[0]
		return
	if who[3] == "absent" and not s.is_empty():
		_open = {"door": d, "time": 0.0, "note": true}
		_said = "Un mot sur la porte : « Parti au jardin. Laissez tout sur le seuil, merci ! »"
		return
	var face := Basis(Vector3.UP, d["yaw"])
	var dark := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.03, 2.22)
	dark.mesh = quad
	dark.material_override = JobProps.paint(Color(0.012, 0.010, 0.009), 1.0)
	dark.layers = 2
	add_child(dark)
	dark.global_transform = Transform3D(face, d["sill"] + face * Vector3(0, 1.13, 0.028))
	var leaf := JobProps.put(self, "battant", d["sill"] + face * Vector3(-0.52, 0.02, 0.03), float(d["yaw"]))
	leaf.create_tween().tween_property(leaf, "rotation:y", float(d["yaw"]) - 1.75, 0.5).set_trans(Tween.TRANS_SINE)
	Son.play_at("porte_ouvre", d["at"], -4.0, 0.8)
	var n := person(who[0], _face_of(who), d["sill"] + face * Vector3(0.05, 0.10, 0.22), float(d["yaw"]) + PI)
	n.converse(3.0)
	_open = {"door": d, "leaf": leaf, "dark": dark, "npc": n, "time": 0.0}
	if s.is_empty():
		_wrong += 1
		_said = "%s : %s" % [who[0], WRONG[_wrong % WRONG.size()]]
		_open["closing"] = 3.2
	else:
		_said = "%s : %s" % [who[0], who[4 if id == "bread" else 5]]


## Toujours le même visage pour le même habitant.
func _face_of(who: Array) -> Dictionary:
	seed(hash(who[0]))
	var look := Humanoid.random_look()
	for i in 30:
		if look["gender"] == who[1]:
			break
		look = Humanoid.random_look()
	look["shapes"]["age"] = who[2]
	if float(who[2]) > 0.7:
		look["hair"] = 4
	randomize()
	return look


## La fenêtre où l'on choisit ce qu'on donne.
func _give() -> void:
	var d: Dictionary = _open["door"]
	var m := Modal.new(_address(d), "", 560.0, 300.0)
	game._open_modal(m)
	var pile := {}
	var line := UIKit.wrapped("", 19, UIKit.TEXT)
	m.add_text(_said, UIKit.TEXT)
	if help > 0 or id == "parcels":
		m.add_text("Commande : %s." % _list(_stop_at(d)["order"]), UIKit.ORANGE)
	m.content.add_child(line)
	var show := func() -> void: line.text = "Tu donnes : %s" % (_list(pile) if not pile.is_empty() else "rien pour l'instant")
	show.call()
	for g: String in _bag:
		if int(_bag[g]) == 0:
			continue
		var b := _button(m, "+ %s   (il t'en reste %d)" % [str(GOODS[g][0]).capitalize(), _bag[g]])
		b.pressed.connect(func() -> void:
			if int(pile.get(g, 0)) < int(_bag[g]):
				pile[g] = int(pile.get(g, 0)) + 1
				show.call()
				b.text = "+ %s   (il t'en reste %d)" % [str(GOODS[g][0]).capitalize(), int(_bag[g]) - int(pile[g])])
	var again := _button(m, "Recommencer")
	again.pressed.connect(func() -> void:
		m.close()
		_give())
	var ok := _button(m, "Voilà !")
	ok.pressed.connect(func() -> void:
		if not pile.is_empty():
			m.close()
			_given(pile))


func _button(m: Modal, text: String) -> Button:
	var b := UIKit.button(text, Callable())
	b.custom_minimum_size.y = 48
	m.content.add_child(b)
	return b


func _list(pile: Dictionary) -> String:
	var out: PackedStringArray = []
	for g in pile:
		if int(pile[g]) > 0:
			out.append("%d %s" % [pile[g], GOODS[g][0 if int(pile[g]) == 1 else 1]])
	return ", ".join(out)


func _given(pile: Dictionary) -> void:
	if _open.is_empty() or _open.has("closing"):
		return
	var d: Dictionary = _open["door"]
	var s := _stop_at(d)
	var who: Array = d["who"]
	var wrong := 0
	for g in GOODS:
		wrong += absi(int(pile.get(g, 0)) - int(s["order"].get(g, 0)))
	for g in pile:
		_bag[g] = int(_bag[g]) - int(pile[g])
	s["state"] = 2
	s["late"] = seconds > limit
	s["score"] = clampf(1.0 - 0.45 * wrong - (0.3 if s["late"] else 0.0), 0.0, 1.0)
	game.avatar.body.gesture("ramasser")
	var tip := 0
	if s["score"] >= 1.0 and who[3] != "absent":
		tip = dice.randi_range(1, 3) + (2 if seconds < limit * 0.6 else 0)
		_tips += tip
	var answer: String
	if wrong > 0:
		answer = "« Ce n'est pas ce que j'avais demandé… Bon. Tant pis. »"
	elif s["late"]:
		answer = "« Enfin ! J'allais ressortir les biscottes. »"
	else:
		answer = pick(["« Merci, et bonne journée ! »", "« Impeccable. À demain ! »", "« Vous êtes rapide, vous. »"]) + ("   Pourboire : %d €." % tip if tip > 0 else "")
	_said = "%s : %s" % [who[0], answer] if who[3] != "absent" else "Tout est posé sur le seuil, bien en vue."
	if who[3] == "absent":
		for g in pile:
			for i in int(pile[g]):
				JobProps.put(self, g, d["sill"] + Basis(Vector3.UP, d["yaw"]) * Vector3(0.35 - 0.22 * i, 0.16, 0.24), float(d["yaw"]) + 0.4 * i)
	elif is_instance_valid(_open.get("npc")):
		(_open["npc"] as NPC).converse(2.0)
	Son.play("ui_succes" if wrong == 0 else "ui_refus", -10.0, 1.0, "Interface")
	_open["time"] = 0.0
	_open["closing"] = 4.5 if who[3] == "bavard" else 1.8
	_load_arms()
	gesture("porter")
	var next: Array = _stops.filter(func(o: Dictionary) -> bool: return o["state"] != 2)
	if next.is_empty():
		_back = true
		_said += "\nTournée finie ! Retourne voir Paulette."
		game._on_place_chosen(["Boulangerie", Vector2(START.x, START.z)])
	else:
		var to: Dictionary = next[0]["door"]
		game._on_place_chosen([to["who"][0], Vector2(to["at"].x, to["at"].z)])


func _shut() -> void:
	var o := _open
	_open = {}
	if not o.has("leaf"):
		return
	var leaf: Node3D = o["leaf"]
	var t := leaf.create_tween()
	t.tween_property(leaf, "rotation:y", float(o["door"]["yaw"]), 0.45)
	t.tween_callback(leaf.queue_free)
	(o["npc"] as Node).queue_free()
	(o["dark"] as Node).get_tree().create_timer(0.45).timeout.connect((o["dark"] as Node).queue_free)
	Son.play_at("porte_ferme", o["door"]["at"], -6.0, 0.8)


# --- Feuille, carte et paie ----------------------------------------------------------------------------------------------------

func tasks() -> Array:
	var rows: Array = []
	for s in _stops:
		var d: Dictionary = s["door"]
		rows.append(["%d %s, %s%s" % [d["number"], d["street"], d["who"][0], "" if s["state"] == 2 else "\n      %s" % _list(s["order"])], 2 if s["state"] == 2 else 1])
	return rows


func note() -> String:
	return _said


func gauge() -> Array:
	return ["Équilibre", _wobble, Color(1.0, 0.42, 0.30) if _wobble > 0.7 else UIKit.ORANGE] if arms != null and _left() > 0 else []


func goals() -> Array:
	var out: Array = []
	for s in _stops:
		if s["state"] != 2:
			out.append([Vector2(s["door"]["at"].x, s["door"]["at"].z), "%d %s" % [s["door"]["number"], s["door"]["street"]]])
	if out.is_empty():
		out.append([Vector2(START.x, START.z), "Boulangerie"])
	return out


func _served() -> int:
	return _stops.filter(func(s: Dictionary) -> bool: return s["state"] == 2).size()


func _pay_each() -> float:
	return 9.0 if id == "bread" else 11.0


func due() -> int:
	return int(_served() * _pay_each() * 0.6) + _tips


func doing() -> String:
	return "boulot_livraison"


func _finish() -> void:
	var sum := 0.0
	for s in _stops:
		sum += float(s["score"]) if s["state"] == 2 else 0.0
	var q := clampf(sum / _stops.size() - 0.04 * _lost - 0.05 * _wrong, 0.0, 1.0)
	var more := JobBook.raise(boss)
	var lines: Array = [["%d livraisons sur %d" % [_served(), _stops.size()], int(round(sum * _pay_each() * more))]]
	if _tips > 0:
		lines.append(["Pourboires", _tips])
	var spare := limit - seconds
	if _served() == _stops.size() and spare > 0.0:
		lines.append(["Prime : tout à l'heure", 10 if spare > limit * 0.2 else 6])
	var said: String
	if _served() < _stops.size():
		said = "Paulette : « Il reste du monde sans rien… Je vais y aller moi-même, avec mes varices. »"
	elif q >= 0.85:
		said = pick(["Paulette : « Personne n'a téléphoné pour se plaindre. Un miracle ! »", "Paulette : « Tiens, voilà un pain au chocolat pour la route. Et ça, c'est pour tes jambes. »"])
	elif _lost > 0:
		said = "Paulette : « On m'a parlé d'une baguette avec des graviers… une nouvelle recette ? »" if id == "bread" else "Paulette : « Il y a un colis tout cabossé. Josiane va adorer. »"
	else:
		said = "Paulette : « Pas mal. La prochaine fois, regarde mieux la liste. »"
	if id == "parcels":
		said = said.replace("Paulette : « Tiens, voilà un pain au chocolat pour la route. Et ça, c'est pour tes jambes. »", "Paulette : « Josiane a appelé : elle dit que tu es son meilleur livreur. Elle n'en a pas d'autre. »")
	jobs.finish(q, lines, said)
