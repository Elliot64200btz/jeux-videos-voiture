class_name Dessins
extends RefCounted
## Numéros des dessins des polices « boutons » et « symboles ».
## Ce fichier est écrit par outils/plateformes/boutons.py : ne pas le modifier à la main.

## Premier dessin de chaque marque de manette ; les boutons suivent dans l'ordre de KEYS.
const BRANDS := {"xbox": 0xE000, "playstation": 0xE020, "nintendo": 0xE040, "deck": 0xE060}
const KEYS := ["a", "b", "x", "y", "back", "guide", "start", "l3", "r3", "l1", "r1", "up", "down", "left", "right", "l2", "r2", "dpad", "lstick", "rstick"]

## Pictogrammes de l'écran tactile.
const ICONS := {
	"agir": 0xE100,
	"portiere": 0xE101,
	"vue": 0xE102,
	"klaxon": 0xE103,
	"phares": 0xE104,
	"radio": 0xE105,
	"carte": 0xE106,
	"pause": 0xE107,
	"sauter": 0xE108,
	"courir": 0xE109,
	"replacer": 0xE10A,
	"message": 0xE10B,
	"boite": 0xE10C,
	"frein_main": 0xE10D,
	"volant": 0xE10E,
	"frein": 0xE10F,
	"gaz": 0xE110,
	"incliner": 0xE111,
	"amis": 0xE112,
	"succes": 0xE113,
	"extincteur": 0xE114,
	"cligno_gauche": 0xE115,
	"cligno_droit": 0xE116,
	"plus": 0xE117,
	"moins": 0xE118,
	"fermer": 0xE119,
	"valider": 0xE11A,
	"autres": 0xE11B,
	"effacer": 0xE11C,
	"majuscule": 0xE11D,
	"telephone": 0xE11E,
	"mallette": 0xE11F,
	"etiquette": 0xE120,
	"compte": 0xE121,
	"meteo": 0xE122,
	"taxi": 0xE123,
	"photo": 0xE124,
}


## Un bouton de manette, sous forme de texte à glisser dans une phrase.
static func button(brand: String, key: String) -> String:
	return char(int(BRANDS[brand]) + KEYS.find(key))


static func icon(name_: String) -> String:
	return char(int(ICONS[name_])) if ICONS.has(name_) else ""
