extends "res://scripts/ui/motor_page.gd"
## Page « Monter » : la liste des pièces du moteur, la fiche de celle qu'on choisit, et les gestes du montage
## (poser, serrer à la clé dynamométrique, caler la distribution, faire les pleins).

const ALONE := 3                         # moteurs remontés avant que Marcel arrête de guider
const Zone := preload("res://scripts/ui/motor_zone.gd")
const OPEN := 340.0                      # cadran de la clé : ouverture de l'arc, en degrés
const COLORS := [["D'origine", []], ["Noir", [0.012, 0.012, 0.014]], ["Gris", [0.20, 0.21, 0.23]], ["Blanc", [0.74, 0.74, 0.71]], ["Rouge", [0.50, 0.014, 0.012]],
	["Orange", [0.75, 0.15, 0.010]], ["Jaune", [0.76, 0.44, 0.018]], ["Vert", [0.020, 0.19, 0.055]], ["Bleu", [0.014, 0.075, 0.40]], ["Violet", [0.15, 0.026, 0.30]]]
## Sons pendant qu'on pose ou retire une pièce.
const NOISE := {"Bas moteur": "cliquet", "Haut moteur": "cliquet", "Air": "tournevis", "Essence et étincelle": "tournevis", "Échappement": "cliquet", "Autour": "cliquet"}

var _job := {}                           # travail en cours
var _queue: Array = []                   # suite : [« ôte » ou « pose », emplacement, pièce]
var _after := Callable()                 # à faire quand la file est vide
var _gap := {}                           # jeu choisi, par emplacement, avant de poser la pièce
var _setup := ""                         # turbo simple, double ou composé
var _sound: AudioStreamPlayer
var _flash := 0.0


func _ready() -> void:
	_sound = AudioStreamPlayer.new()
	_sound.bus = "Bruitages"
	add_child(_sound)


func open() -> void:
	bench.look(stand.mode)
	if Yard.current().get("gift", false) and Build.missing(stand.b).size() > 20:
		bench.say("Marcel : « Ce petit moteur dort en morceaux depuis des années. Remonte-le, il est à toi. Je t'explique chaque pièce. »", 14.0)
	if bench.selected == "" and not stand.b.is_empty():
		_choose_next()


func leave() -> void:
	bench.select("")
	_sound.stop()


func busy() -> bool:
	return not _job.is_empty() or not _queue.is_empty()


func easy() -> bool:
	return not Yard.book()["expert"]


func _slot(id: String) -> Dictionary:
	return Build.slot(stand.b, id)


func _choose_next() -> void:
	var ready_ := Yard.ready_slots(stand.b).filter(func(id: String) -> bool: return bool(_slot(id).get("vital", false)) or not Yard.spares(stand.b, id).is_empty())
	bench.select(ready_[0] if not ready_.is_empty() else "")


# --- Panneaux ----------------------------------------------------------------------------------------------------

func fill(left: VBoxContainer, right: VBoxContainer, _foot: VBoxContainer) -> void:
	var b := stand.b
	if b.is_empty():
		left.add_child(UIKit.wrapped("Le banc est vide. Choisis un moteur dans la page « Moteurs ».", 16))
		left.add_child(UIKit.button("Voir les moteurs", bench.go.bind("Moteurs"), true, 16))
		return
	_list(left)
	if not _job.is_empty():
		_job_card(right)
	elif _queue.is_empty() and bench.selected != "":
		_card(right, bench.selected)


func _list(box: VBoxContainer) -> void:
	var b := stand.b
	var gone := Build.missing(b)
	var ready_ := Yard.ready_slots(b)
	var dry := Build.dry(b)
	var idle := not busy()
	if b.get("broken", "") != "":
		box.add_child(UIKit.wrapped("%s Démonte jusqu'à la pièce cassée et remplace-la." % Build.FAILS.get(b["broken"], {}).get("say", ""), 15, BAD))
	elif not gone.is_empty():
		var total := Build.slots(b).filter(func(id: String) -> bool: return _slot(id).get("vital", false)).size()
		box.add_child(UIKit.label("%d pièce%s indispensable%s sur %d" % [total - gone.size(), "s" if total - gone.size() > 1 else "", "s" if total - gone.size() > 1 else "", total], 15, UIKit.TEXT))
	elif dry[0] or dry[1]:
		box.add_child(UIKit.wrapped("Tout est monté. Il reste à remplir : %s." % " et ".join((["l'huile"] if dry[0] else []) + (["l'eau"] if dry[1] else [])), 15, FAIR))
	else:
		box.add_child(UIKit.label("Prêt à tourner", 15, GOOD))
	for g: String in Parts.GROUPS:
		var some := Build.slots(b).filter(func(id: String) -> bool: return _slot(id)["group"] == g)
		if some.is_empty():
			continue
		title(box, g, 14)
		for id: String in some:
			var name_: String = _slot(id)["name"]
			var tag := "—"
			var color := Color(UIKit.MUTED, 0.6)
			if Build.has(b, id):
				var c := float(b["parts"][id]["cond"])
				tag = "cassé" if c <= 0.02 or b.get("broken", "") == id else "%d %%" % roundi(c * 100.0)
				color = BAD if c <= 0.02 else tint_of(c)
			elif id in ready_:
				tag = "à monter" if _slot(id).get("vital", false) else "en option"
				color = UIKit.ORANGE if _slot(id).get("vital", false) else UIKit.MUTED
			row(box, name_, tag, color, pick.bind(id), idle, id == bench.selected, 14)
	title(box, "Pleins", 14)
	row(box, "Huile", "à faire, %d €" % Yard.OIL if dry[0] else "fait", UIKit.ORANGE if dry[0] else GOOD, _pour.bind(0), idle and dry[0], false, 14)
	row(box, "Eau", "à faire" if dry[1] else "fait", UIKit.ORANGE if dry[1] else GOOD, _pour.bind(1), idle and dry[1], false, 14)
	var rest := Yard.plan_rest(b)
	if not rest.is_empty() and rest.size() > 1:
		var bought := rest.filter(func(r: Array) -> bool: return int(r[1]) < 0).size()
		box.add_child(HSeparator.new())
		box.add_child(UIKit.button("Marcel finit le montage : %s" % money(Yard.rest_price(b, rest)), _let_marcel, idle, 15))
		box.add_child(UIKit.wrapped("%d pièces à poser%s, bien réglées et bien serrées." % [rest.size(), ", dont %d neuves à acheter" % bought if bought > 0 else ""], 13))
	box.add_child(HSeparator.new())
	box.add_child(UIKit.button("Aide au montage : %s" % ("oui" if easy() else "non, comme un pro"), _toggle_help, idle, 14))


func _card(box: VBoxContainer, id: String) -> void:
	var b := stand.b
	var info := _slot(id)
	box.add_child(UIKit.label(info["name"], 21, UIKit.ORANGE))
	if Build.has(b, id):
		_card_mounted(box, id, info)
	else:
		_card_empty(box, id, info)


func _card_mounted(box: VBoxContainer, id: String, info: Dictionary) -> void:
	var b := stand.b
	var part: Dictionary = b["parts"][id]
	var cond := float(part["cond"])
	box.add_child(UIKit.label("%s, %s" % [Build.option(b, id, part["opt"])["name"], "cassé" if cond <= 0.02 else "état %d %%" % roundi(cond * 100.0)], 16, BAD if cond <= 0.02 else tint_of(cond)))
	var chain := Build.above(b, id)
	box.add_child(UIKit.button("Démonter", _take_off.bind(id, Callable()), true, 16))
	if not chain.is_empty():
		box.add_child(UIKit.wrapped("Il faut d'abord retirer %d pièce%s : %s." % [chain.size(), "s" if chain.size() > 1 else "", _names(chain)], 13))
	box.add_child(UIKit.wrapped(info["help"], 15, UIKit.TEXT))
	_measures(box, id, info, part)
	if id in Yard.PAINTED:
		_paints(box, id, part)
	_offers(box, id, part["opt"] if cond > 0.9 else "")


## Jeu et serrage relevés sur une pièce montée.
func _measures(box: VBoxContainer, id: String, info: Dictionary, part: Dictionary) -> void:
	if part.has("gap") and str(info.get("gap", "")) != "":
		var g: Dictionary = Parts.GAPS[info["gap"]]
		var good := Build.gap_range(stand.b, id, part["opt"])
		var v := float(part["gap"])
		var fine: bool = v >= float(good[0]) - 0.001 and v <= float(good[1]) + 0.001
		box.add_child(UIKit.label("%s : %s" % [g["name"], _mm(v)], 14, UIKit.TEXT if fine or not easy() else BAD))
		if id == "soupapes" and not Build.has(stand.b, "cache"):      # le seul qu'on règle sans rien démonter
			_gap_slider(box, id, part["opt"], v, func(to: float) -> void: part["gap"] = to)
			box.add_child(UIKit.button("Garder ce jeu", func() -> void:
				Son.play("cliquet", -8.0)
				bench.rebuilt()
				bench.refresh(), true, 14))
	if info.has("nm"):
		var turn := float(part.get("nm", 1.0))
		var ok := turn >= 0.9 and turn <= 1.1
		box.add_child(UIKit.label("Serrage : %d Nm%s" % [roundi(turn * float(info["nm"])), "" if ok or not easy() else ", à refaire"], 14, UIKit.TEXT if ok or not easy() else BAD))
	if id == "distribution" and int(part.get("teeth", 0)) != 0 and easy():
		box.add_child(UIKit.label("Décalée de %d dent%s" % [absi(int(part["teeth"])), "s" if absi(int(part["teeth"])) > 1 else ""], 14, BAD))


func _card_empty(box: VBoxContainer, id: String, info: Dictionary) -> void:
	var b := stand.b
	var needs := Build.needs(b, id)
	if not needs.is_empty():
		box.add_child(UIKit.wrapped("Pas encore : monte d'abord %s." % _names(needs), 15, FAIR))
		box.add_child(UIKit.button("Voir : %s" % _slot(_first_step(needs[0]))["name"], pick.bind(_first_step(needs[0])), true, 15))
		box.add_child(UIKit.wrapped(info["help"], 15, UIKit.TEXT))
		return
	var spares := Yard.spares(b, id)
	if not spares.is_empty():
		var p: Dictionary = Yard.shelf()[spares[0]]
		box.add_child(UIKit.button("Monter  (%s, %d %%)" % [str(Build.option(b, id, p["opt"])["name"]).to_lower(), roundi(float(p["cond"]) * 100.0)], _mount_spare.bind(id, spares[0]), true, 16))
	if str(info.get("gap", "")) != "":
		var opt: String = Yard.shelf()[spares[0]]["opt"] if not spares.is_empty() else "origine"
		if not _gap.has(id):
			var good := Build.gap_range(b, id, opt)
			var g: Dictionary = Parts.GAPS[info["gap"]]
			_gap[id] = snappedf((good[0] + good[1]) * 0.5 if easy() else g["range"][0] + (g["range"][1] - g["range"][0]) * randf_range(0.65, 1.0), g["range"][2])
		_gap_slider(box, id, opt, _gap[id], func(to: float) -> void: _gap[id] = to)
	box.add_child(UIKit.wrapped(info["help"], 15, UIKit.TEXT))
	if info.has("nm"):
		box.add_child(UIKit.label("Serrage : %d Nm" % int(info["nm"]), 14, UIKit.MUTED))
	if spares.size() > 1:
		title(box, "Aussi sur l'étagère", 14)
		for i: int in spares.slice(1, 6):
			var p: Dictionary = Yard.shelf()[i]
			row(box, Build.option(b, id, p["opt"])["name"], "%d %%" % roundi(float(p["cond"]) * 100.0), tint_of(p["cond"]), _mount_spare.bind(id, i), true, false, 14)
	_offers(box, id, "")


## Première pièce à poser pour pouvoir monter celle-ci.
func _first_step(id: String) -> String:
	var needs := Build.needs(stand.b, id)
	return id if needs.is_empty() else _first_step(needs[0])


func _names(ids: Array) -> String:
	var all := ids.map(func(o: String) -> String: return str(_slot(o)["name"]).to_lower())
	return ", ".join(all.slice(0, 5)) + (" et %d autres" % (all.size() - 5) if all.size() > 5 else "")


func _mm(v: float) -> String:
	return ("%.3f mm" % v if v < 0.0999 and v > 0.0 and absf(v * 100.0 - roundf(v * 100.0)) > 0.01 else "%.2f mm" % v).replace(".", ",")


func _gap_slider(box: VBoxContainer, id: String, opt: String, value: float, change: Callable) -> void:
	var g: Dictionary = Parts.GAPS[_slot(id)["gap"]]
	var good := Build.gap_range(stand.b, id, opt)
	var line := HBoxContainer.new()
	box.add_child(line)
	var l := UIKit.label(g["name"], 14, UIKit.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(l)
	var v := UIKit.label(_mm(value), 14, UIKit.ORANGE)
	line.add_child(v)
	var s := Zone.new()
	s.min_value = g["range"][0]
	s.max_value = g["range"][1]
	s.step = g["range"][2]
	s.value = value
	s.custom_minimum_size.y = 24
	if easy():
		s.zone = Vector2(good[0], good[1])
	box.add_child(s)
	var hint := UIKit.wrapped("Préconisé : de %s à %s." % [_mm(good[0]), _mm(good[1])], 13)
	box.add_child(hint)
	var told := func(to: float) -> void:
		v.text = _mm(to)
		if easy():
			hint.text = str(g["tight"]) if to < float(good[0]) - 0.001 else (str(g["loose"]) if to > float(good[1]) + 0.001 else str(g["fine"]))
			hint.add_theme_color_override("font_color", GOOD if to >= float(good[0]) - 0.001 and to <= float(good[1]) + 0.001 else BAD)
	told.call(value)
	s.value_changed.connect(func(to: float) -> void:
		told.call(to)
		change.call(to))


func _paints(box: VBoxContainer, id: String, part: Dictionary) -> void:
	title(box, "Peinture, %d €" % Yard.PAINT, 14)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	for c: Array in COLORS:
		var b := UIKit.button("", _paint.bind(id, c), true, 12)
		b.custom_minimum_size = Vector2(50, 28)
		b.tooltip_text = c[0]
		var shown := Color(0.30, 0.31, 0.33) if (c[1] as Array).is_empty() else Color(c[1][0], c[1][1], c[1][2]).linear_to_srgb()
		b.add_theme_stylebox_override("normal", UIKit.style(shown, 7, 4))
		var bright := UIKit.style(shown.lightened(0.12), 7, 4)
		bright.set_border_width_all(2)
		bright.border_color = UIKit.ORANGE
		b.add_theme_stylebox_override("hover", bright)
		if (c[1] as Array).is_empty():
			b.text = "✕"
		elif part.get("paint") is Array and _same(part["paint"], c[1]):
			b.add_theme_stylebox_override("normal", bright)
		grid.add_child(b)


static func _same(a: Array, b: Array) -> bool:
	return absf(a[0] - b[0]) + absf(a[1] - b[1]) + absf(a[2] - b[2]) < 0.01


func _paint(id: String, c: Array) -> void:
	var part: Dictionary = stand.b["parts"][id]
	if (c[1] as Array).is_empty():
		part.erase("paint")
	elif (part.get("paint") is Array and _same(part["paint"], c[1])) or not bench.pay(Yard.PAINT):
		return
	else:
		part["paint"] = (c[1] as Array).duplicate()
		Son.play("peinture", -8.0)
	bench.rebuilt()
	bench.refresh()


## Pièces neuves qui vont à cet emplacement.
func _offers(box: VBoxContainer, id: String, mounted: String) -> void:
	var b := stand.b
	title(box, "Neuf, chez Marcel", 14)
	var all := Build.options(b, id)
	if id == "turbo":
		choices(box, [["", Parts.SETUPS[""]], ["x2", Parts.SETUPS["x2"]], ["+", Parts.SETUPS["+"]]], _setup, func(to: String) -> void:
			_setup = to
			bench.refresh())
		box.add_child(UIKit.wrapped(Parts.SETUP_HELP[_setup], 13))
		all = all.filter(func(o: String) -> bool: return (o == "origine" and _setup == "") or (o != "origine" and o.substr(3) == _setup))
	for o: String in all:
		if o == mounted:
			continue
		var info := Build.option(b, id, o)
		var price := Build.price(b, id, o)
		row(box, info["name"], money(price), UIKit.TEXT if State.money >= price else BAD, _buy.bind(id, o, price), true, false, 14)
		var note := str(info.get("say", ""))
		if id == "turbo" and o != "origine":
			note = "Assez d'air pour %d ch environ." % (roundi(float(Parts.TURBOS[o.substr(0, 3)]["ch"]) * (2.0 if _setup == "x2" else 1.0) / 10.0) * 10)
		if note != "":
			box.add_child(UIKit.wrapped(note, 13))


# --- Choisir -----------------------------------------------------------------------------------------------------

func pick(id: String) -> void:
	if busy():
		return
	Son.play("ui_clic", -8.0, 1.0, "Interface")
	bench.select(id)
	if Build.has(stand.b, id):
		# une pièce cachée sous les autres ne se voit qu'en coupe
		if stand.mode == "" and id in ["coussinets", "vilebrequin", "bielles", "pistons", "segments", "soupapes", "joint", "pompe_huile"] and not Build.above(stand.b, id).is_empty():
			bench.look("coupe")
			bench.select(id)
		bench.look_at_slot(id)
	bench.refresh()


func picked(id: String) -> void:
	if id != "":
		pick(id)


func _toggle_help() -> void:
	Yard.book()["expert"] = easy()
	_gap = {}
	bench.say("Aide au montage : la zone verte et le clic de la clé te guident." if easy() else "Sans aide : lis les cotes, écoute, et fais-toi confiance. Une erreur se paie.")
	bench.kept.emit()
	bench.refresh()


func _pour(what: int) -> void:
	var b := stand.b
	if what == 0:
		if not Build.has(b, "carter"):
			bench.say("Pas de carter : l'huile coulerait par terre.")
			return
		if not bench.pay(Yard.OIL):
			return
	elif not Build.has(b, "refroidissement") or not Build.has(b, "culasse"):
		bench.say("Il manque le radiateur ou la culasse : l'eau n'aurait nulle part où aller.")
		return
	var wet: Array = b.get("wet", [1, 1]).duplicate()
	wet[what] = 1
	b["wet"] = wet
	Son.play("declic", -8.0, 0.8)
	bench.say(["Le plein d'huile est fait. C'est elle qui sépare le métal du métal.", "Le circuit d'eau est plein, bien purgé."][what])
	bench.rebuilt()
	bench.refresh()


# --- Acheter, monter, démonter -----------------------------------------------------------------------------------

func _buy(id: String, opt: String, price: int) -> void:
	if not bench.pay(price):
		return
	_put_on(id, Build.new_part(stand.b, id, opt))


func _mount_spare(id: String, index: int) -> void:
	_put_on(id, Yard.take(index))


## Pose cette pièce, après avoir retiré celle qui y est et tout ce qui gêne.
func _put_on(id: String, part: Dictionary) -> void:
	if Build.has(stand.b, id):
		var back := Build.above(stand.b, id)
		_take_off(id, func() -> void:
			_begin(id, part)
			if not back.is_empty():
				bench.say("À toi de remonter ce que tu as retiré, ou de laisser faire Marcel."))
	else:
		_begin(id, part)


func _take_off(id: String, then: Callable) -> void:
	stand.halt()
	for o: String in Build.above(stand.b, id) + [id]:
		_queue.append(["ote", o])
	_after = then
	_start_queue()


func _let_marcel() -> void:
	var b := stand.b
	var rest := Yard.plan_rest(b)
	if not bench.pay(Yard.rest_price(b, rest)):
		return
	var refs := []
	for r: Array in rest:                      # les pièces d'abord, car l'étagère se vide au fur et à mesure
		refs.append(Build.new_part(b, r[0], "origine") if int(r[1]) < 0 else Yard.shelf()[int(r[1])])
	for i in rest.size():
		if int(rest[i][1]) >= 0:
			Yard.shelf().erase(refs[i])
		var part: Dictionary = refs[i]
		part.erase("id")
		part.erase("code")
		var good := Build.new_part(b, rest[i][0], part["opt"])
		if good.has("gap"):
			part["gap"] = good["gap"]
		_queue.append(["pose", rest[i][0], part])
	_after = func() -> void:
		bench.say("Marcel : « Et voilà. Mets l'huile et l'eau avant de démarrer, hein. »" if Build.dry(stand.b).has(true) else "Marcel : « Et voilà, il est complet. »")
		_choose_next()
	stand.halt()
	_start_queue()


func _start_queue() -> void:
	stand.by_hand = false
	_job = {}
	bench.curtain(false)
	bench.refresh()


## Commence à monter une pièce à la main.
func _begin(id: String, part: Dictionary) -> void:
	stand.halt()
	stand.by_hand = false
	if part.has("gap") or str(_slot(id).get("gap", "")) != "":
		if _gap.has(id):
			part["gap"] = _gap[id]
		elif not part.has("gap"):
			part["gap"] = Build.new_part(stand.b, id, part["opt"])["gap"]
	var info := _slot(id)
	if info.has("nm"):
		part["nm"] = 0.0
	_job = {"id": id, "part": part, "phase": "pose", "t": 1.0, "time": clampf(float(info["time"]) * 0.28, 0.45, 1.3), "turn": 0.0, "clic": false, "was": false, "off": 0}
	_show_part(id, part)
	if bench.rig != null and bench.rig.keep_clear.size != Vector3.ZERO:
		bench.look_at_slot(id)
	Son.play(NOISE.get(info["group"], "cliquet"), -14.0)
	bench.curtain(false)
	bench.refresh()


## La pièce entre dans l'image, écartée de sa place.
func _show_part(id: String, part: Dictionary) -> void:
	stand.b["parts"][id] = part
	stand.refresh()
	bench.select(id)
	stand.rig.shift(id, 1.0 if stand.mode != "eclate" else 1.35)


func _place(id: String, k: float) -> void:
	var rest := 1.0 if stand.mode == "eclate" else 0.0
	stand.rig.shift(id, lerpf(rest, rest + (0.35 if rest > 0.0 else 1.0), k))


func tick(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 2.5)
	if not _queue.is_empty():
		_run_queue(delta)
	elif not _job.is_empty():
		_run_job(delta)
	elif _sound.playing:
		_sound.stop()
	stand.by_hand = not busy()


## Enchaîne démontages et remontages rapides.
func _run_queue(delta: float) -> void:
	var now: Array = _queue[0]
	var id: String = now[1]
	if _job.is_empty():
		_job = {"id": id, "phase": "file", "t": 0.0 if now[0] == "ote" else 1.0}
		if now[0] == "pose":
			_show_part(id, now[2])
		Son.play(NOISE.get(_slot(id)["group"], "cliquet"), -15.0, randf_range(0.95, 1.15))
	var goal := 1.0 if now[0] == "ote" else 0.0
	_job["t"] = move_toward(_job["t"], goal, delta * 5.0)
	_place(id, smoothstep(0.0, 1.0, _job["t"]))
	if not is_equal_approx(_job["t"], goal):
		return
	if now[0] == "ote":
		Yard.unmount(stand.b, id)
	else:
		Yard.mount(stand.b, id, now[2])
		Son.play("choc_leger_0", -22.0, 1.3)
	stand.refresh()
	_queue.pop_front()
	_job = {}
	if _queue.is_empty():
		var then := _after
		_after = Callable()
		_end()
		if then.is_valid():
			then.call()
			if _job.is_empty():
				bench.refresh()


func _end() -> void:
	bench.curtain(true)
	bench.kept.emit()
	bench.refresh()


func _run_job(delta: float) -> void:
	var id: String = _job["id"]
	match _job["phase"]:
		"pose":
			_job["t"] = maxf(0.0, float(_job["t"]) - delta / float(_job["time"]))
			_place(id, smoothstep(0.0, 1.0, _job["t"]))
			if _job["t"] == 0.0:
				Son.play("choc_leger_0", -16.0, 1.1)
				var info := _slot(id)
				if info.has("nm"):
					_job["phase"] = "serre"
					bench.refresh()
				elif id == "distribution":
					_job["phase"] = "cale"
					_job["off"] = ([-2, -1, 1, 2] if easy() else [-4, -3, -2, 2, 3, 4]).pick_random()
					bench.refresh()
				else:
					_done()
		"serre":
			_tighten(delta)


func _tighten(delta: float) -> void:
	var held: bool = bench.holding()
	var v := float(_job["turn"])
	if held:
		var pace := lerpf(1.05, 0.52, clampf(v / 0.9, 0.0, 1.0))
		if easy() and v >= 1.0:
			if not _job["clic"]:                # la clé déclenche : il faut lâcher
				_job["clic"] = true
				_flash = 1.0
				Son.play("declic", -2.0, 1.4)
			pace = 0.13
		_job["turn"] = minf(1.6, v + pace * delta)
		if not _sound.playing:
			_sound.stream = Son.stream("cliquet")
			_sound.volume_db = -10.0
			_sound.play()
		_sound.pitch_scale = clampf(1.15 - 0.35 * v, 0.6, 1.2)
	else:
		_sound.stop()
		if _job["was"]:
			_judge()
	if not _job.is_empty():
		_job["was"] = held


func _judge() -> void:
	var v := float(_job["turn"])
	if v < 0.12:
		return
	if v > 1.45:                             # vis arrachée, aide ou pas
		bench.say("La vis a cassé ! Marcel l'extrait et t'en donne une neuve. Recommence, plus doucement.")
		Son.play("vis_tombe", -4.0)
		_job["turn"] = 0.0
		_job["clic"] = false
		return
	if easy() and v < 0.90:
		bench.say("Pas encore assez serré : continue jusqu'au clic de la clé.")
		return
	if easy() and v > 1.10:
		bench.say("Trop serré : on desserre et on recommence. Lâche dès que la clé fait clic.")
		_job["turn"] = 0.0
		_job["clic"] = false
		return
	_job["part"]["nm"] = snappedf(v, 0.01)
	_done()


func _turn_belt(way: int) -> void:
	_job["off"] = wrapi(int(_job["off"]) + way + 6, 0, 13) - 6
	Son.play("cliquet", -12.0, 1.2)


func _set_belt() -> void:
	var off := int(_job["off"])
	if easy() and off != 0:
		bench.say("Les repères ne sont pas en face : encore %d dent%s. Décalée, les soupapes taperaient les pistons." % [absi(off), "s" if absi(off) > 1 else ""])
		return
	_job["part"]["teeth"] = off
	_done()


func _done() -> void:
	var id: String = _job["id"]
	var part: Dictionary = _job["part"]
	_sound.stop()
	_job = {}
	_gap.erase(id)
	stand.b["parts"].erase(id)
	Yard.mount(stand.b, id, part)
	stand.refresh()
	_place(id, 0.0)
	Son.play("ui_succes", -12.0, 1.0, "Interface")
	var whole := Build.missing(stand.b).is_empty()
	if whole and not stand.b.get("whole", false):
		stand.b["whole"] = true
		Yard.book()["done"] = int(Yard.book()["done"]) + 1
		if easy() and int(Yard.book()["done"]) >= ALONE and not Yard.book().get("alone", false):
			Yard.book()["alone"] = true
			Yard.book()["expert"] = true
			bench.say("Marcel : « %d moteurs remontés de tes mains : tu n'as plus besoin de moi. Je te laisse faire ; si tu veux que je t'aide encore, demande. »" % int(Yard.book()["done"]), 14.0)
		else:
			bench.say("Il est complet ! Fais le plein d'huile et d'eau, puis va l'essayer.", 10.0)
	else:
		bench.say("%s : c'est monté." % _slot(id)["name"], 3.0)
	_choose_next()
	if bench.selected == "":
		bench.select(id)
	_end()


## Abandonne le geste en cours : la pièce retourne sur l'étagère.
func cancel() -> bool:
	if not _queue.is_empty():                # on laisse finir ce qui est lancé
		for q: Array in _queue:
			if q[0] == "ote":
				Yard.unmount(stand.b, q[1])
			else:
				Yard.mount(stand.b, q[1], q[2])
		_queue = []
		_after = Callable()
		_job = {}
		stand.refresh()
		bench.look(stand.mode)
		_end()
		return true
	if _job.is_empty():
		return false
	var id: String = _job["id"]
	var part: Dictionary = _job["part"]
	_sound.stop()
	_job = {}
	stand.b["parts"].erase(id)
	Yard.store(stand.b, id, part)
	stand.refresh()
	bench.select(id)
	_end()
	return true


# --- Pendant le geste --------------------------------------------------------------------------------------------

func press(_at: Vector2, _down: bool) -> bool:
	return not _job.is_empty() and _job["phase"] == "serre"


func _job_card(box: VBoxContainer) -> void:
	if _job["phase"] == "file":
		return
	var info := _slot(_job["id"])
	box.add_child(UIKit.label(info["name"], 21, UIKit.ORANGE))
	match _job["phase"]:
		"serre":
			box.add_child(UIKit.label("À serrer à %d Nm" % int(info["nm"]), 18, UIKit.TEXT))
			box.add_child(UIKit.wrapped("Maintiens %s, et lâche %s" % ["le doigt sur le moteur" if Plateforme.profile.touch else "le clic sur le moteur, ou [%s]" % Controls.label("interact"),
				"dès que la clé fait clic." if easy() else "à la bonne valeur. La clé ne prévient pas."], 15, UIKit.TEXT))
			box.add_child(UIKit.wrapped("Trop peu : elle se desserre en tournant. Trop : la vis s'étire et casse.", 14))
		"cale":
			box.add_child(UIKit.wrapped("Aligne les deux repères : la poulie du haut avec le trait du carter, puis tends la courroie.", 15, UIKit.TEXT))
			var line := HBoxContainer.new()
			line.add_theme_constant_override("separation", 6)
			box.add_child(line)
			for w: Array in [["◀  Une dent", -1], ["Une dent  ▶", 1]]:
				var b := UIKit.button(w[0], _turn_belt.bind(w[1]), true, 15)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				line.add_child(b)
			box.add_child(UIKit.button("Tendre et serrer", _set_belt, true, 16))
	box.add_child(UIKit.button("Annuler", cancel, true, 14))


func draw(on: Control) -> void:
	if _job.is_empty():
		return
	match _job["phase"]:
		"serre":
			_draw_wrench(on)
		"cale":
			_draw_belt(on)


## Milieu de la vue, entre les panneaux.
func _center(on: Control, up: float) -> Vector2:
	var left := 396.0 if not Plateforme.tight() else 0.0
	return Vector2(left + (on.size.x - left - 344.0) * 0.5, on.size.y - up)


func _draw_wrench(on: Control) -> void:
	var c := _center(on, 190.0)
	var r := 96.0
	var font := ThemeDB.fallback_font
	var info := _slot(_job["id"])
	var full := 1.6
	var at := func(v: float) -> float: return deg_to_rad(-210.0 + 240.0 * v / full)
	on.draw_circle(c, r + 26.0, Color(0.03, 0.035, 0.05, 0.86))
	on.draw_arc(c, r, at.call(0.0), at.call(full), 64, Color(1, 1, 1, 0.22), 10.0, true)
	if easy():
		on.draw_arc(c, r, at.call(0.90), at.call(1.10), 20, Color(0.35, 0.85, 0.40, 0.9), 10.0, true)
	for i in 9:
		var v := i * 0.2
		var d := Vector2.from_angle(at.call(v))
		on.draw_line(c + d * (r - 14.0), c + d * (r - 7.0), Color(1, 1, 1, 0.7), 2.0, true)
		if i < 8:
			var text := str(roundi(v * float(info["nm"])))
			var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 12).x
			on.draw_string(font, c + d * (r - 30.0) + Vector2(-wide * 0.5, 4.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.8))
	var d := Vector2.from_angle(at.call(float(_job["turn"])))
	on.draw_line(c - d * 14.0, c + d * (r - 6.0), UIKit.ORANGE.lerp(Color.WHITE, _flash), 4.0, true)
	on.draw_circle(c, 7.0, UIKit.ORANGE)
	var word := "CLIC !" if _flash > 0.0 or (_job["clic"] and bench.holding()) else "%d Nm" % roundi(float(_job["turn"]) * float(info["nm"]))
	var w := font.get_string_size(word, HORIZONTAL_ALIGNMENT_CENTER, -1, 24).x
	on.draw_string(font, c + Vector2(-w * 0.5, 52.0), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)


## Deux poulies crantées et leurs repères : celle du haut est décalée de quelques dents.
func _draw_belt(on: Control) -> void:
	var c := _center(on, 250.0)
	var up := c + Vector2(0, -92.0)
	var low := c + Vector2(0, 118.0)
	on.draw_style_box(UIKit.style(Color(0.03, 0.035, 0.05, 0.90), 18, 0), Rect2(c.x - 150.0, up.y - 118.0, 300.0, 400.0))
	var big := 78.0
	var small := 40.0
	var tooth := TAU / 28.0
	var off := float(_job["off"]) * tooth
	# courroie
	for side: float in [-1.0, 1.0]:
		on.draw_line(up + Vector2(side * (big + 5.0), 0), low + Vector2(side * (small + 5.0), 0), Color(0.16, 0.16, 0.18), 9.0, true)
	on.draw_arc(up, big + 5.0, PI, TAU, 40, Color(0.16, 0.16, 0.18), 9.0, true)
	on.draw_arc(low, small + 5.0, 0.0, PI, 30, Color(0.16, 0.16, 0.18), 9.0, true)
	for wheel: Array in [[up, big, 28, off], [low, small, 14, 0.0]]:
		var ring := PackedVector2Array()
		var n: int = wheel[2]
		for i in n * 4:
			var a := (i + 0.5) / (n * 4.0) * TAU + float(wheel[3]) - PI * 0.5
			ring.append((wheel[0] as Vector2) + Vector2.from_angle(a) * (float(wheel[1]) + (0.0 if i % 4 < 2 else -5.0)))
		on.draw_colored_polygon(ring, Color(0.56, 0.58, 0.62))
		on.draw_circle(wheel[0], float(wheel[1]) * 0.62, Color(0.40, 0.42, 0.46))
		on.draw_circle(wheel[0], 9.0, Color(0.16, 0.17, 0.19))
		var mark := Vector2.from_angle(float(wheel[3]) - PI * 0.5)
		on.draw_line((wheel[0] as Vector2) + mark * float(wheel[1]) * 0.45, (wheel[0] as Vector2) + mark * (float(wheel[1]) - 7.0), Color(1.0, 0.95, 0.2), 4.0, true)
	var good := int(_job["off"]) == 0 and easy()
	for spot: Array in [[up, big], [low, small]]:
		var tip := (spot[0] as Vector2) + Vector2(0, -float(spot[1]) - 11.0)
		on.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-8, -15), tip + Vector2(8, -15)]), GOOD if good or spot[1] == small else Color(1.0, 0.35, 0.25))


func _unhandled_input(event: InputEvent) -> void:
	if bench == null or bench.page != self or _job.is_empty() or _job["phase"] != "cale":
		return
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		get_viewport().set_input_as_handled()
		_turn_belt(-1 if event.is_action_pressed("ui_left") else 1)
