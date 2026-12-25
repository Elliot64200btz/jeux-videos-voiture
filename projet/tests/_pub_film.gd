extends Opening
## Les morceaux du film d'ouverture repris dans la vidéo de présentation, avec les phrases par-dessus.

const PARTS := {
	"epave": [["brume", 2.0], ["rouille", 1.0], ["phare", 1.0]],
	"route": [["roue", 0.5], ["depart", 1.0], ["village", 1.0], ["virage", 1.0], ["epingle", 1.5], ["corniche", 1.0], ["entree", 1.0], ["pneu", 1.0], ["ralenti", 1.0], ["fumee", 1.5]],
	"fin": [["orage", 1.0], ["tole contre tole", 1.0], ["regard", 0.5], ["helico", 1.0], ["phares", 0.5], ["bascule", 1.5], ["en l'air", 1.75], ["vers nous", 1.75], ["silence", 1.0], ["le feu", 1.5], ["titre", 4.0]],
}
## Retouches de caméras et de lumière, au cas où le jeu filmé aurait encore les anciennes : une feuille devant l'objectif, un panneau devant la voiture.
const MOVED := {
	"regard": {"fill": [Vector3(-0.30, 0.82, -0.55), 0.85]},
	"en l'air": {"pos": Vector3(236, 0.6, 397.4)},
	"vers nous": {"pos": Vector3(300.0, 0.55, 420.6), "fov": [28.0, 42.0]},
	"le feu": {"exposure": 1.35},
	"titre": {"exposure": 1.35, "look": [Vector3(294.6, 1.4, 418.6), Vector3(294.6, 4.0, 418.6)], "fov": [37.0, 38.0]},
}
const LINES := {
	"brume": ["Trouve une épave", ""],
	"depart": ["Conduis-la", "Course, montée, endurance"],
	"ralenti": ["Fais-la glisser", ""],
	"orage": ["Tiens bon", "Survie : pannes, essence, argent comptés"],
	"bascule": ["Casse-la", "La tôle se plie là où ça tape"],
}

var card: CanvasLayer


## Ne garde que les plans demandés, à leur nouvelle durée.
func pick(part: String) -> void:
	for a: String in ["survie", "accident"]:       # une nuit qu'on voit encore sur un téléphone en plein jour
		acts[a]["exposure"] = 3.0
	var by_name := {}
	for s: Dictionary in shots:
		by_name[s["name"]] = s
	shots = []
	for row: Array in PARTS[part]:
		var s: Dictionary = by_name[row[0]].duplicate()
		s["for"] = float(row[1]) * BAR
		s.merge(MOVED.get(row[0], {}), true)
		shots.append(s)


func _changed(s: Dictionary) -> void:
	super(s)
	if card != null:
		card.clear()
		if LINES.has(s["name"]):
			card.say(0.10, minf(float(s["for"]) - 0.05, 2.6), LINES[s["name"]][0], LINES[s["name"]][1])


func _extra(s: Dictionary, u: float, real: float) -> void:
	super(s, u, real)
	if s["name"] in ["fumee", "orage", "grille"]:
		_white.color.a = 0.0                  # dans la vidéo, on coupe franc
	if card != null:
		card.play_at(_shot_time)
