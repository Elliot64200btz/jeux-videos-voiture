class_name Disposition
extends RefCounted
## Range l'affichage du jeu (carte, argent, compteur, conseils) en haut de l'écran, pour laisser le bas aux pouces.


const KEPT := ["anchor_left", "anchor_top", "anchor_right", "anchor_bottom", "offset_left", "offset_top", "offset_right", "offset_bottom",
	"scale", "custom_minimum_size", "grow_horizontal", "grow_vertical"]


## x0, y0 : coin libre en haut à gauche ; right : bord gauche des boutons ronds ; foot : haut de la pédale de frein.
static func arrange(hud: HUD, on: bool, x0: float, y0: float, right: float, foot: float) -> void:
	var p := hud.panels()
	for name_: String in p:                                  # la place habituelle, reprise quand une manette est branchée
		var what: Control = p[name_]
		if not what.has_meta("place"):
			what.set_meta("place", KEPT.map(func(key: String) -> Variant: return what.get(key)))
		elif not on:
			var place: Array = what.get_meta("place")
			for i in KEPT.size():
				what.set(KEPT[i], place[i])
	hud.tip_covers = on
	if not on:
		return
	var small := Plateforme.tight()
	var b := Plateforme.borders()
	var corner := Vector2(x0 - b.x, y0 - b.y)                # la racine de l'affichage est déjà à l'intérieur des bords
	right -= b.x
	var mini := 0.74 if small else 0.95
	var dial := 0.62 if small else 0.80
	_put(p["carte"], corner, mini)
	var after := corner + Vector2(244.0 * mini + 10.0, 0.0)
	_put(p["argent"], after, 1.0)
	_put(p["annonces"], after + Vector2(0.0, 130.0), 1.0)
	_put(p["cadran"], Vector2(right - 262.0 * dial, corner.y), dial)
	var wide := minf(560.0, right - 262.0 * dial - 10.0 - after.x)
	(p["conseil_texte"] as Control).custom_minimum_size.x = wide - 34.0
	(p["conseil"] as Control).custom_minimum_size.x = wide
	_put(p["conseil"], after, 1.0)
	_put(p["epreuve"], Vector2(right - 262.0 * dial - 230.0, corner.y), 1.0)
	var warn := 190.0 if small else 220.0
	(p["alerte"] as Control).custom_minimum_size.x = warn
	_put(p["alerte"], Vector2(right - warn, corner.y + 268.0 * dial + 6.0), 1.0)
	_put(p["invite"], Vector2(Plateforme.room().x * 0.5 - 250.0, foot - b.y - 64.0), 1.0)


static func _put(what: Control, at: Vector2, zoom: float) -> void:
	what.set_anchors_preset(Control.PRESET_TOP_LEFT)
	what.scale = Vector2.ONE * zoom
	what.grow_horizontal = Control.GROW_DIRECTION_END
	what.grow_vertical = Control.GROW_DIRECTION_END
	what.position = at
	what.size = what.get_combined_minimum_size()
