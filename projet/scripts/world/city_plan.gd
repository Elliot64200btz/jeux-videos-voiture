extends RefCounted
## Plan de Grandval : rues, carrefours, feux, îlots et immeubles. Que des chiffres, les mêmes pour tout le monde :
## la circulation, la carte, le GPS et les façades les lisent tous ici.

const NAME := "Grandval"
const Y := 4.0                             # altitude de la chaussée (outils/monde.py, aire « ville »)
const TOP := 0.08                          # hauteur des trottoirs
## Axes des rues nord-sud (x) et est-ouest (z). Les premiers et les derniers forment le boulevard qui fait le tour.
const XS := [350.0, 430.0, 525.0, 620.0, 705.0]
const ZS := [62.0, 132.0, 202.0, 272.0, 334.0]
const HALF := 6.0                          # demi-largeur d'une rue, places de stationnement comprises
const RING := 7.0                          # celle du boulevard
const WALK := 4.0                          # trottoir, et le long des deux grandes avenues
const WIDE := 7.0
const X_NAMES := ["Boulevard de l'Ouest", "Rue des Forges", "Avenue de la République", "Rue Pasteur", "Boulevard de l'Est"]
const Z_NAMES := ["Boulevard du Nord", "Rue du Marché", "Avenue Victor-Hugo", "Rue Gambetta", "Boulevard du Sud"]
const ZONE := Rect2(328.0, 40.0, 399.0, 316.0)

## Ce qu'on trouve dans chaque îlot, d'ouest en est puis du nord au sud.
const USES := ["ancien", "ancien", "bureaux", "habitat", "ancien", "tours_a", "tours_b", "bureaux", "ancien", "place", "tours_c", "hotel", "ancien", "ancien", "parc", "parking"]

## Un tour de feu : vert dans un sens, orange, rouge partout, puis l'autre sens.
const GREEN := 15.0
const AMBER := 3.0
const CLEAR := 1.5
const CYCLE := 39.0


static func half(axis: int) -> float:
	return RING if axis == 0 or axis == 4 else HALF


## Îlot (colonne, rangée) de bordure à bordure.
static func block(c: int, r: int) -> Rect2:
	var a := Vector2(XS[c] + half(c), ZS[r] + half(r))
	var b := Vector2(XS[c + 1] - half(c + 1), ZS[r + 1] - half(r + 1))
	return Rect2(a, b - a)


## Largeur des trottoirs d'un îlot : ouest, nord, est, sud. Les deux avenues du milieu ont les plus larges.
static func walks(c: int, r: int) -> Vector4:
	return Vector4(WIDE if c == 2 else WALK, WIDE if r == 2 else WALK, WIDE if c + 1 == 2 else WALK, WIDE if r + 1 == 2 else WALK)


## Terrain à bâtir de l'îlot, trottoirs retirés.
static func plot(c: int, r: int) -> Rect2:
	var b := block(c, r)
	var w := walks(c, r)
	return Rect2(b.position + Vector2(w.x, w.y), b.size - Vector2(w.x + w.z, w.y + w.w))


static func use(c: int, r: int) -> String:
	return USES[r * 4 + c]


static func inside(x: float, z: float) -> bool:
	return ZONE.has_point(Vector2(x, z))


## Le carrefour (i, j) a-t-il des feux ? Partout au centre, et aux trois portes de la ville.
static func has_lights(i: int, j: int) -> bool:
	return (i in [1, 2, 3] and j in [1, 2, 3]) or [i, j] in [[1, 0], [4, 2], [2, 4]]


## Couleur du feu : 0 vert, 1 orange, 2 rouge. north : pour ceux qui roulent du nord au sud ou l'inverse.
static func light(i: int, j: int, north: bool, clock: float) -> int:
	var t := fposmod(clock + shift(i, j), CYCLE)
	if not north:
		t = fposmod(t - CYCLE * 0.5, CYCLE)
	return 0 if t < GREEN else (1 if t < GREEN + AMBER else 2)


## Décalage entre carrefours voisins : ils ne changent pas tous à la même seconde.
static func shift(i: int, j: int) -> float:
	return fposmod((i * 2 + j * 3) * 6.5, CYCLE)


## Carrefour le plus proche d'un point : (i, j).
static func crossing(p: Vector3) -> Vector2i:
	var best := Vector2i.ZERO
	for i in 5:
		if absf(XS[i] - p.x) < absf(XS[best.x] - p.x):
			best.x = i
		if absf(ZS[i] - p.z) < absf(ZS[best.y] - p.z):
			best.y = i
	return best


## Nom de la rue où l'on se trouve, vide entre deux rues.
static func street_at(x: float, z: float) -> String:
	if not inside(x, z):
		return ""
	for i in 5:
		if absf(x - XS[i]) < half(i) + 3.0:
			return X_NAMES[i]
		if absf(z - ZS[i]) < half(i) + 3.0:
			return Z_NAMES[i]
	return ""
