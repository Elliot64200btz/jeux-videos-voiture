class_name Mots
extends RefCounted
## Les phrases du jeu parlent de clavier et de souris. Ici, leur équivalent à la manette et au doigt.
## Chaque ligne : [ce qui est écrit, à la manette, au doigt]. {A} et {B} : les dessins des boutons qui valident et qui annulent.

const LINES := [
	["  (Échap)", "   {B}", ""],
	["(clique pour changer)", "({A} pour changer)", "(touche pour changer)"],
	["Clique encore", "Appuie encore sur {A}", "Touche encore"],
	["Clique une pièce dans la liste ou sur la voiture. Clic maintenu : tourner. Molette : s'approcher.",
		"Choisis une pièce dans la liste. {R} : tourner. {L2} {R2} : s'approcher. {L1} {R1} : changer d'onglet.",
		"Touche une pièce dans la liste ou sur la voiture. Fais glisser un doigt pour tourner, pince à deux doigts pour t'approcher."],
	["maintiens le clic sur chaque vis (ou %s)", "maintiens %s", "garde le doigt appuyé sur chaque vis"],
	["Attrape-le sur la voiture et fais-le glisser où tu veux.", "Place-le avec les curseurs « Avant, arrière » et « Bas, haut ».", "Attrape-le sur la voiture et fais-le glisser où tu veux."],
	["Clique sur la voiture pour poser l'autocollant choisi, ou attrape-le et fais-le glisser.", "Les curseurs déplacent l'autocollant choisi.",
		"Touche la voiture pour poser l'autocollant choisi, ou fais-le glisser."],
	["Souris : tourner autour · molette : zoom", "{R} tourner autour · {L2} {R2} zoom · {L1} {R1} changer d'onglet", "Glisse un doigt pour tourner autour, pince pour zoomer"],
	["Écris à tes amis, puis Entrée", "{A} pour écrire", "Écris à tes amis"],
	["Un clic", "Un appui", "Un appui"],
]
## Mots propres à la machine : « ton ordinateur » devient « ta console », « ton iPhone »…
const MACHINE := {
	"mobile": [["Ton ordinateur", "Ton %s"], ["ton ordinateur", "ton %s"], ["Si l'ordinateur", "Si ton %s"], ["ta carte graphique", "ton %s"]],
	"console": [["Ton ordinateur", "Ta console"], ["ton ordinateur", "ta console"], ["Si l'ordinateur", "Si la console"]],
}


## Vrai si la phrase change selon qu'on joue au clavier, à la manette ou au doigt.
static func varies(text: String) -> bool:
	for line: Array in LINES:
		if text.contains(line[0]):
			return true
	return false


static func say(text: String, kind: String, profile: Profil, brand: String) -> String:
	if kind != Profil.SOURIS:
		for line: Array in LINES:
			if text.contains(line[0]):
				text = text.replace(line[0], line[1] if kind == Profil.MANETTE else line[2])
		if text.contains("{"):
			text = draw(text, brand, profile.swap)
	for pair: Array in MACHINE.get(profile.family, []):
		if text.contains(pair[0]):
			text = text.replace(pair[0], pair[1] % profile.title if (pair[1] as String).contains("%s") else pair[1])
	for word: String in profile.words:
		text = text.replace(word, profile.words[word])
	return text


## Remplace {A}, {B}, {L1}… par les dessins de la manette.
static func draw(text: String, brand: String, swap: bool) -> String:
	for pair: Array in [["{A}", "b" if swap else "a"], ["{B}", "a" if swap else "b"], ["{X}", "x"], ["{Y}", "y"], ["{L1}", "l1"], ["{R1}", "r1"],
			["{L2}", "l2"], ["{R2}", "r2"], ["{L}", "lstick"], ["{R}", "rstick"], ["{+}", "dpad"], ["{START}", "start"], ["{BACK}", "back"]]:
		if text.contains(pair[0]):
			text = text.replace(pair[0], Dessins.button(brand, pair[1]))
	return text
