class_name ContestMenu
extends Modal
## Proposer une épreuve à ses amis : laquelle, avec quelle mise, puis qui vient.

var contest: Contest
var _id := ""
var _terms := {"mise": 0, "egal": false, "comble": true}
var _clock_label: Label


func _init(what: Contest, event_id := "", like := {}) -> void:
	contest = what
	super("Épreuve entre amis", "", 660.0, 420.0)
	for key in _terms:
		if like.has(key):
			_terms[key] = like[key]
	if int(_terms["mise"]) > State.money:
		_terms["mise"] = 0
	_id = event_id
	contest.changed.connect(_draw_page)
	_draw_page()


func _exit_tree() -> void:
	contest.changed.disconnect(_draw_page)


## Fermer la fenêtre pendant l'attente annule l'invitation.
func close() -> void:
	if contest.phase in ["propose", "refus"]:
		contest.drop()
	super()


func _draw_page() -> void:
	_clock_label = null
	clear()
	if contest.phase in ["propose", "refus"]:
		_waiting()
	elif contest.phase == "accepte":
		set_subtitle("%s      %s" % [Race.EVENTS[contest.deal["id"]]["title"], Contest.terms(contest.deal)])
		add_text("Tu viens à l'épreuve de %s. Départ dès que tout le monde a répondu." % contest.online.name_of(contest.deal["chef"]), UIKit.TEXT)
		add_button("Finalement, je ne viens pas", contest.drop)
	elif _id == "":
		_choice()
	else:
		_settings()


func _choice() -> void:
	set_subtitle("Choisis une épreuve. Tes amis n'ont pas besoin d'être à côté de toi : tout le monde est amené sur la grille.")
	for id: String in Race.EVENTS:
		add_button("%s  (%s)" % [Race.EVENTS[id]["title"], Events.CAST[id].map.to_lower()], _pick.bind(id))


func _pick(id: String) -> void:
	_id = id
	_draw_page()


func _settings() -> void:
	var spec: Dictionary = Race.EVENTS[_id]
	set_subtitle(spec["title"])
	add_text(TOGETHER[_id], UIKit.TEXT)
	add_button("Mise : %s  (clique pour changer)" % ("%d € chacun, tout pour le premier d'entre vous" % _terms["mise"] if _terms["mise"] > 0 else "aucune"), _next_stake)
	add_button("Moteurs : %s  (clique pour changer)" % ("tous à égalité" if _terms["egal"] else "chacun garde le sien"), _flip.bind("egal"))
	if _id == "drift":
		add_button("Notes à battre : %s  (clique pour changer)" % ("avec Sofia, Théo et Nadia" if _terms["comble"] else "seulement les vôtres"), _flip.bind("comble"))
	else:
		add_button("Grille : %s  (clique pour changer)" % ("complétée à quatre par des pilotes" if _terms["comble"] else "seulement vous"), _flip.bind("comble"))
	if contest.online.players.is_empty():
		add_text("Il faut au moins un ami dans la partie.", UIKit.ORANGE)
		return
	content.add_child(UIKit.button("Envoyer l'invitation", func() -> void: contest.propose(_id, _terms["mise"], _terms["egal"], _terms["comble"]), true, 21))
	add_button("← Une autre épreuve", _pick.bind(""))


const TOGETHER := {
	"course": "Trois tours du village, tous ensemble.",
	"montee": "Du village au belvédère, 1,6 km de lacets. Le premier en haut gagne.",
	"drift": "75 secondes de glisse en même temps sur le parking. Vos voitures ne se touchent pas : que le style compte.",
	"endurance": "Deux boucles de 4,5 km avec un seul plein : il faudra s'arrêter au Relais 107.",
	"survie": "À chaque borne, le dernier est éliminé. Essence comptée, pannes au hasard, deux kits de réparation.",
	"grandval": "Trois tours de Grandval, de nuit, entre les tours. Les rues sont fermées, les voitures garées restent.",
	"arene": "Tous dans l'arène, la dernière voiture qui roule gagne. Les chocs abîment vraiment vos voitures !",
}


func _next_stake() -> void:
	var can := Contest.STAKES.filter(func(v: int) -> bool: return v <= State.money)
	_terms["mise"] = can[(can.find(_terms["mise"]) + 1) % can.size()]
	_draw_page()


func _flip(key: String) -> void:
	_terms[key] = not _terms[key]
	_draw_page()


func _waiting() -> void:
	set_subtitle("%s      %s" % [Race.EVENTS[contest.deal["id"]]["title"], Contest.terms(contest.deal)])
	for id: int in contest.answers:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		content.add_child(row)
		row.add_child(UIKit.label(contest.online.name_of(id), 21, Online.color_of(id)))
		var said: String = contest.answers[id]
		row.add_child(UIKit.label({"attend": "réfléchit…", "oui": "arrive !"}.get(said, said), 18, UIKit.TEXT if said == "oui" else UIKit.MUTED))
	content.add_child(HSeparator.new())
	if contest.phase == "refus":
		add_text("Personne ne peut venir pour l'instant.", UIKit.ORANGE)
		add_button("Réessayer", contest.propose.bind(contest.deal["id"], contest.deal["mise"], contest.deal["egal"], contest.deal["comble"]))
		add_button("← Changer les réglages", contest.drop)
		return
	_clock_label = UIKit.wrapped("", 16)
	content.add_child(_clock_label)
	add_button("Partir sans attendre les autres", contest.start, not contest.coming().is_empty())
	add_button("Annuler", close)


func _process(_delta: float) -> void:
	if _clock_label != null and contest.phase == "propose":
		_clock_label.text = "Départ dès que tout le monde a répondu, au plus tard dans %d secondes." % contest.seconds_left()
