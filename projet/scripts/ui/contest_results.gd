class_name ContestResults
extends Modal
## Résultat d'une épreuve entre amis. Le classement se met à jour tant que d'autres courent.

var contest: Contest
var race: Race

var _rows: VBoxContainer
var _pot: Label
var _state: Label
var _watch: Button
var _drawn := ""


## "result" vide : la fenêtre revient après avoir regardé la fin, le gain a déjà été dit.
func _init(what: Contest, of: Race, result: Dictionary) -> void:
	contest = what
	race = of
	var title := "Fin de l'épreuve"
	var line: String = race.spec["title"]
	if not result.is_empty():
		title = "Victoire !" if result.won else "%s place" % ["Deuxième", "Troisième", "Quatrième", "Cinquième", "Sixième", "Septième", "Huitième"][clampi(result.place - 2, 0, 6)]
		line += "      Gain : %d €" % result.prize
	super(title, line, 640.0, 380.0)
	_rows = VBoxContainer.new()
	content.add_child(_rows)
	_pot = UIKit.wrapped("", 16, UIKit.ORANGE)
	content.add_child(_pot)
	_state = UIKit.wrapped("", 16, UIKit.TEXT)
	content.add_child(_state)
	_watch = UIKit.button("Regarder la fin de l'épreuve", contest.game.events.watch)
	content.add_child(_watch)
	if contest.online.active():
		add_button("Revanche !", _again)
	Plateforme.write(way_out, "Retourner sur la carte  (Échap)")
	_refresh()


func _again() -> void:
	if not contest.offers.is_empty():
		contest.accept()
		return
	contest.again = {"id": race.id, "mise": int(contest.deal.get("mise", 0)), "egal": contest.deal.get("egal", false), "comble": contest.deal.get("comble", true)}
	close()


func _process(_delta: float) -> void:
	_refresh()


func _refresh() -> void:
	if race.state != "done":
		return
	var table := race.table()
	var on := race.racing()
	_watch.visible = on and race.racers.any(func(r: Race.Racer) -> bool: return r != race.player and not r.out and r.done == 0.0)
	_state.visible = on
	_state.text = "Les autres sont encore en piste."
	if str(table) + str(on) == _drawn:
		return
	_drawn = str(table) + str(on)
	var sum := Events.pot_of(contest) if not contest.deal.is_empty() else 0
	var first := race.first_player()
	_pot.visible = sum > 0
	if first == 0:
		_pot.text = "La cagnotte de %d € ira au meilleur d'entre vous." % sum
	elif first == contest._me:
		_pot.text = "Tu es le premier des joueurs : la cagnotte de %d € est pour toi !" % sum
	else:
		_pot.text = "La cagnotte de %d € part chez %s." % [sum, race.racers.filter(func(r: Race.Racer) -> bool: return r.who == first)[0].title]
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for row: Array in table:
		var line := HBoxContainer.new()
		var who := UIKit.label(row[0], 19, UIKit.ORANGE if row[2] else (Online.color_of(row[3]) if row[3] > 0 else UIKit.TEXT))
		who.custom_minimum_size.x = 330
		line.add_child(who)
		line.add_child(UIKit.label(row[1], 19, UIKit.ORANGE if row[2] else UIKit.MUTED))
		_rows.add_child(line)
