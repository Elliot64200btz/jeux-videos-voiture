extends "res://scripts/ui/motor_page.gd"
## Page « Essayer » : démarrer, accélérer, écouter, et passer au banc de puissance.

const Chart := preload("res://scripts/ui/motor_chart.gd")
const Gauges := preload("res://scripts/ui/motor_gauges.gd")
const Dyno := preload("res://scripts/motor/motor_dyno.gd")
const Tune := preload("res://scripts/ui/motor_tune.gd")
const PRIME := 2                         # Marcel donne 2 € par cheval gagné sur un record
const PRIME_MAX := 150

var _chart: Chart
var _gauges: Gauges
var _go: Button                          # accélérateur à l'écran
var _news: Array = []                    # records battus au dernier passage : [catégorie, avant]
var _gain := 0.0
var _shown := {}                         # dernier passage de cette visite
var _was_on := false
var _before: Array = []                  # meilleure courbe avant ce passage


func open() -> void:
	_shown = {}
	_news = []
	if not stand.pulled.is_connected(_pulled):
		stand.pulled.connect(_pulled)
		stand.broke.connect(_broke)
	if stand.mode in ["eclate"]:
		bench.look("")


func leave() -> void:
	stand.gas = 0.0
	if stand.pulled.is_connected(_pulled):
		stand.pulled.disconnect(_pulled)
		stand.broke.disconnect(_broke)


func busy() -> bool:
	return stand.dyno != null


func cancel() -> bool:
	if stand.dyno == null:
		return false
	stand.dyno.stop()
	return true


func fill(left: VBoxContainer, right: VBoxContainer, foot: VBoxContainer) -> void:
	_chart = null
	_gauges = null
	_go = null
	var b := stand.b
	if b.is_empty() or stand.run == null:
		left.add_child(UIKit.wrapped("Le banc est vide. Choisis un moteur dans la page « Moteurs ».", 16, UIKit.TEXT))
		return
	var turning := stand.turning()
	_was_on = turning
	_gauges = Gauges.new()
	_gauges.run = stand.run
	left.add_child(_gauges)
	var broken := str(b.get("broken", ""))
	if broken != "":
		left.add_child(UIKit.wrapped(str(Build.FAILS.get(broken, {}).get("say", "Il est cassé.")), 15, BAD))
		left.add_child(UIKit.button("Voir la pièce cassée", bench.lead_to.bind(broken), true, 15))
	elif not Build.missing(b).is_empty():
		left.add_child(UIKit.wrapped(stand.run.why_not(), 15, FAIR))
		left.add_child(UIKit.button("Finir le montage", bench.go.bind("Monter"), true, 15))
	if Build.has(b, "silencieux"):
		left.add_child(UIKit.button("Retirer le silencieux", _muffler.bind(false), not busy(), 14))
	elif not Yard.spares(b, "silencieux").is_empty() and "silencieux" in Yard.ready_slots(b):
		left.add_child(UIKit.button("Remettre le silencieux", _muffler.bind(true), not busy(), 14))
	if float(stand.run.e["launch"]) > 0.0:
		left.add_child(UIKit.button("Rupteur de départ : %s" % ("prêt" if stand.run.armed else "coupé"), func() -> void:
			stand.run.armed = not stand.run.armed
			bench.refresh(), not busy(), 14))
	_records(left)
	_friends(left)
	# --- en bas : la feuille du banc et les commandes, toujours sous la main
	_chart = Chart.new()
	_chart.custom_minimum_size.y = 150.0 if Plateforme.tight() else 210.0
	_chart.limit = stand.run.e["limit"]
	_chart.ghost = b.get("top", {}).get("rows", []) if _shown.is_empty() else _before
	if stand.dyno != null:
		_chart.rows = stand.dyno.rows
	elif not _shown.is_empty():
		_chart.rows = _shown["rows"]
		_chart.done = true
	foot.add_child(_chart)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	foot.add_child(line)
	if stand.dyno != null:
		line.add_child(UIKit.button("Arrêter le passage", cancel, true, 15))
	else:
		line.add_child(UIKit.button("Couper" if turning else "Démarrer", _switch, broken == "", 15))
		_go = UIKit.button("Accélérer" if Plateforme.profile.touch else "Accélérer  [%s]" % Controls.label("throttle"), func() -> void: pass, turning, 15)
		_go.focus_mode = Control.FOCUS_NONE
		line.add_child(_go)
		line.add_child(UIKit.button("Au banc" if Plateforme.tight() else "Passage au banc", _pull, broken == "" and Build.missing(b).is_empty(), 15))
	for b_: Button in line.get_children():
		b_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_.clip_text = true
	if not _shown.is_empty() and stand.dyno == null:
		_result(right, b)


## Le joueur et ses amis, tous moteurs confondus.
func _friends(box: VBoxContainer) -> void:
	if (Yard.book().get("friends", {}) as Dictionary).is_empty():
		return
	title(box, "Entre amis", 14)
	var rows := Yard.ranking("tous")
	for i in mini(rows.size(), 8):
		var line := HBoxContainer.new()
		box.add_child(line)
		var mine: bool = rows[i][0] == ""
		var l := UIKit.label("%d.  %s" % [i + 1, "Toi" if mine else rows[i][0]], 14, UIKit.ORANGE if mine else UIKit.MUTED)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		line.add_child(l)
		line.add_child(UIKit.label("%d ch, %s" % [roundi(rows[i][1]), Specs.spec(rows[i][2])["code"]], 14))


func _records(box: VBoxContainer) -> void:
	title(box, "Tes records", 14)
	var best: Dictionary = Yard.book()["best"]
	for c: String in Yard.CLASSES:
		var line := HBoxContainer.new()
		box.add_child(line)
		var l := UIKit.label(Yard.CLASSES[c], 14, UIKit.MUTED)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(l)
		line.add_child(UIKit.label("%d ch, %s" % [roundi(best[c]["ch"]), Specs.spec(best[c]["code"])["code"]] if best.has(c) else "—", 14))


func _result(box: VBoxContainer, b: Dictionary) -> void:
	if str(b.get("broken", "")) != "":
		box.add_child(UIKit.label("Cassé !", 28, BAD))
	else:
		box.add_child(UIKit.label("%d ch" % roundi(_shown["ch"]), 34, UIKit.TEXT))
		box.add_child(UIKit.label("à %s tr/min" % Shops.spaced(roundi(_shown["ch_rpm"] / 10.0) * 10), 14, UIKit.MUTED))
		box.add_child(UIKit.label("%d Nm" % roundi(_shown["nm"]), 22, UIKit.TEXT))
		box.add_child(UIKit.label("à %s tr/min" % Shops.spaced(roundi(_shown["nm_rpm"] / 10.0) * 10), 14, UIKit.MUTED))
		if absf(_gain) >= 1.0:
			box.add_child(UIKit.label("%+d ch sur ton meilleur passage" % roundi(_gain), 14, GOOD if _gain > 0.0 else UIKit.MUTED))
		for n: Array in _news:
			box.add_child(UIKit.label("Record : %s !" % Yard.CLASSES[n[0]], 16, UIKit.ORANGE))
	box.add_child(HSeparator.new())
	title(box, "Marcel a regardé les sondes", 14)
	Tune.advice(box, bench, b, _shown)


# --- Commandes ---------------------------------------------------------------------------------------------------

func _switch() -> void:
	if stand.turning():
		stand.halt()
		bench.refresh()
	else:
		_start()


func _start() -> bool:
	var b := stand.b
	var dry := Build.dry(b)
	if not Yard.book()["expert"] and (dry[0] or dry[1]) and Build.missing(b).is_empty():
		bench.say("Marcel : « Holà ! Il n'y a pas %s dedans. Fais le plein dans la page Monter, sinon il grippe. »" % ("d'huile" if dry[0] else "d'eau"))
		return false
	var why := stand.start_engine()
	if why != "":
		bench.say(why)
		return false
	bench.refresh()
	return true


var _pull_next := false                  # le passage partira dès que le moteur tourne


func _pull() -> void:
	if stand.run.on:
		_begin_pull()
	elif stand.turning() or _start():
		_pull_next = true


func _begin_pull() -> void:
	_pull_next = false
	_shown = {}
	_news = []
	stand.pull()
	get_viewport().gui_release_focus()
	bench.refresh()


func _muffler(on: bool) -> void:
	if on:
		Yard.mount(stand.b, "silencieux", Yard.take(Yard.spares(stand.b, "silencieux")[0]))
	else:
		Yard.unmount(stand.b, "silencieux")
	Son.play("cliquet", -8.0)
	bench.rebuilt()
	bench.refresh()


func _pulled(dyno: Dyno) -> void:
	var b := stand.b
	_shown = {"ch": dyno.peak["ch"], "nm": dyno.peak["nm"], "ch_rpm": dyno.peak["ch_rpm"], "nm_rpm": dyno.peak["nm_rpm"], "rows": dyno.rows, "worst": dyno.worst}
	if dyno.rows.size() < 4 and dyno.stage != "casse":
		_shown = {}
		bench.refresh()
		return
	b["last"] = _shown
	_before = b.get("top", {}).get("rows", [])
	_gain = 0.0
	if dyno.stage == "fini":
		if b.has("top"):
			_gain = float(dyno.peak["ch"]) - float(b["top"]["ch"])
		_news = Yard.note(b, dyno.peak)
		Yard.note_engine(b, dyno.peak, dyno.rows)
		if not _news.is_empty():
			bench.record.emit()
		var most := 0.0
		for n: Array in _news:
			most = maxf(most, float(dyno.peak["ch"]) - float(n[1]))
		if most >= 1.0:
			var prime := mini(PRIME_MAX, int(most) * PRIME)
			State.add_money(prime, "Prime du banc de puissance")
			bench.show_money()
			Son.play("ui_succes", -6.0, 1.0, "Interface")
			bench.say("Marcel : « %d chevaux ! Tiens, %d € pour le spectacle. »" % [roundi(dyno.peak["ch"]), prime], 9.0)
	bench.kept.emit()
	bench.refresh()


func _broke(slot: String) -> void:
	_pull_next = false
	if stand.b.get("last", {}) != _shown or _shown.is_empty():
		_shown = {"ch": 0.0, "nm": 0.0, "ch_rpm": 0.0, "nm_rpm": 0.0, "rows": [], "worst": {}}
	Son.play("morceau", 0.0, 0.8)
	bench.say(str(Build.FAILS.get(slot, {}).get("say", "Il a lâché !")), 10.0)
	bench.kept.emit()
	bench.refresh()


func tick(_delta: float) -> void:
	if stand.run == null:
		return
	if stand.dyno == null:
		stand.gas = maxf(Input.get_action_strength("throttle"), 1.0 if _go != null and _go.button_pressed else 0.0) if stand.run.on else 0.0
		if _pull_next and stand.run.on:
			_begin_pull()
			return
	if _was_on != stand.turning():           # il a démarré, calé ou cassé
		_was_on = stand.turning()
		if not _was_on and _pull_next:
			_pull_next = false
			bench.say("Il ne démarre pas. Regarde le mélange, l'étincelle et le calage de la distribution.")
		bench.refresh()
	if _gauges != null:
		_gauges.queue_redraw()
	if _chart != null and stand.dyno != null:
		_chart.queue_redraw()
