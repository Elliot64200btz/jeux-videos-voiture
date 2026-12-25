class_name Livery
extends SubViewport
## Autocollants d'une voiture, dessinés sur une grande image plaquée sur la carrosserie :
## flanc gauche, flanc droit et dessus (capot, toit, coffre). Tout est tracé par le jeu.

signal baked(texture: Texture2D)

## Hauteurs couvertes sur les flancs (en mètres), et bandes de l'image : [haut, hauteur], en part de l'image.
const SIDE_TOP := 1.45
const SIDE_LOW := 0.15
const LAYOUT := {"gauche": [0.0, 0.3], "droite": [0.3, 0.3], "dessus": [0.6, 0.4]}
const SIDES := {"cotes": "Les deux côtés", "gauche": "Côté gauche", "droite": "Côté droit", "dessus": "Capot, toit"}
const KINDS := {
	"numero": "Numéro", "texte": "Texte", "bande": "Double bande", "flammes": "Flammes", "damier": "Damier", "eclair": "Éclair",
	"chevrons": "Chevrons", "griffes": "Griffures", "etoile": "Étoile", "coeur": "Cœur", "cocarde": "Cocarde", "taches": "Éclaboussure",
	"disque": "Disque", "gommard": "Pneus Gommard", "moustache": "Huiles Moustache", "marcel": "Garage Marcel", "relais": "Relais 107",
}
## Motifs qui partent de l'avant : retournés sur le côté droit.
const FORWARD := ["bande", "flammes", "chevrons", "griffes"]
const LOGOS := {
	"gommard": ["GOMMARD", "PNEUS", Color(0.98, 0.78, 0.04), Color(0.05, 0.05, 0.06), "large"],
	"moustache": ["Moustache", "HUILES MOTEUR", Color(0.72, 0.07, 0.05), Color(1.0, 0.94, 0.80), "enseigne"],
	"marcel": ["GARAGE MARCEL", "DEPUIS 1968", Color(0.08, 0.20, 0.42), Color(0.97, 0.80, 0.36), "course"],
	"relais": ["RELAIS 107", "OUVERT LA NUIT", Color(0.93, 0.93, 0.90), Color(0.80, 0.14, 0.08), "pochoir"],
}
const FONTS := {"course": "Course", "large": "Large", "pochoir": "Pochoir", "marqueur": "Marqueur", "enseigne": "Enseigne", "bd": "Bande dessinée"}
const MAX := 24
const PIXELS := 128                         # taille de tracé des lettres, réduites ensuite

static var _fonts := {}
static var _flames: Array = []

var length := 4.0
var half_width := 0.85
var stickers: Array = []


class Sheet extends Control:
	## Une des trois bandes de l'image.
	var part := "gauche"
	var car: Livery

	func _draw() -> void:
		for s in car.stickers:
			var where: String = s.get("side", "cotes")
			if where == part or (where == "cotes" and part != "dessus"):
				Livery.paint(self, car.place(s, part), s)


## Vignette d'un autocollant, pour les boutons.
class Icon extends Control:
	var sticker := {}

	func _init(s: Dictionary) -> void:
		sticker = s
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var wide := Livery.width_of(sticker)
		var k := minf((size.x - 12.0) / wide, (size.y - 12.0))
		Livery.paint(self, Transform2D(0.0, Vector2(k, k), 0.0, size * 0.5), sticker)


func setup(info: Dictionary, pixels: int) -> void:
	length = float(info["half_length"]) * 2.0
	half_width = float(info["width"]) * 0.5
	size = Vector2i(pixels, pixels)
	transparent_bg = true
	disable_3d = true
	msaa_2d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	for part in LAYOUT:
		var sheet := Sheet.new()
		sheet.part = part
		sheet.car = self
		sheet.clip_contents = true
		sheet.position = Vector2(0, LAYOUT[part][0] * pixels)
		sheet.size = Vector2(pixels, LAYOUT[part][1] * pixels)
		add_child(sheet)


func show_stickers(list: Array) -> void:
	stickers = list
	for sheet in get_children():
		sheet.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE


## Une fois dessinée, l'image est gardée telle quelle : plus rien à recalculer pendant la conduite.
func bake() -> void:
	RenderingServer.frame_post_draw.connect(_finish, CONNECT_ONE_SHOT)


func _finish() -> void:
	var img := get_texture().get_image()
	if img != null and not img.is_empty():
		img.generate_mipmaps()
		baked.emit(ImageTexture.create_from_image(img))
	queue_free()


## Position d'un autocollant dans une des bandes : x vers l'arrière, y vers le haut (ou vers la droite sur le dessus).
func place(s: Dictionary, part: String) -> Transform2D:
	var tall: float = LAYOUT[part][1] * size.y
	var k := Vector2(size.x / length, tall / (half_width * 2.0 if part == "dessus" else SIDE_TOP - SIDE_LOW))
	var along: float = float(s["x"]) + length * 0.5
	var across: float = half_width - float(s["y"]) if part == "dessus" else SIDE_TOP - float(s["y"])
	var flip := 1.0
	if part == "droite":
		along = length - along
		if s["kind"] in FORWARD:
			flip = -1.0
	var big := float(s["size"])
	return Transform2D(Vector2(k.x, 0), Vector2(0, k.y), Vector2(along * k.x, across * k.y)) \
		* Transform2D(Vector2(flip, 0), Vector2(0, 1), Vector2.ZERO) * Transform2D(deg_to_rad(float(s.get("angle", 0.0))), Vector2(big, big), 0.0, Vector2.ZERO)


## L'autocollant sous un point de la carrosserie (le dernier posé d'abord), ou -1.
static func find(list: Array, side: String, x: float, y: float) -> int:
	for i in range(list.size() - 1, -1, -1):
		var s: Dictionary = list[i]
		var where: String = s.get("side", "cotes")
		if where != side and not (where == "cotes" and side != "dessus"):
			continue
		var d := Vector2(x - float(s["x"]), float(s["y"]) - y)
		if side == "droite" and not s["kind"] in FORWARD:
			d.x = -d.x
		d = d.rotated(-deg_to_rad(float(s.get("angle", 0.0)))) / float(s["size"])
		if absf(d.x) < width_of(s) * 0.5 + 0.1 and absf(d.y) < 0.6:
			return i
	return -1


static func make(kind: String) -> Dictionary:
	var s := {"kind": kind, "side": "cotes", "x": 0.15, "y": 0.62, "size": 0.42, "angle": 0.0, "color": "f4f4f0", "text": "", "font": "course"}
	match kind:
		"numero":
			s.merge({"text": "7", "size": 0.52}, true)
		"texte":
			s.merge({"text": "TON TEXTE", "size": 0.16, "y": 0.72}, true)
		"bande":
			s.merge({"size": 0.22, "x": 0.0, "color": "d8261c"}, true)
		"flammes":
			s.merge({"size": 0.52, "x": -0.55, "y": 0.60, "color": "e2430c"}, true)
		"damier":
			s.merge({"size": 0.26, "color": "101012"}, true)
		"eclair", "etoile":
			s.merge({"color": "f2c012"}, true)
		"coeur":
			s.merge({"color": "d01a2a", "size": 0.24}, true)
		"griffes", "taches":
			s.merge({"color": "141416", "size": 0.55}, true)
		"gommard", "moustache", "marcel", "relais":
			s.merge({"size": 0.13, "x": -1.0, "y": 0.72}, true)
	return s


## Décorations toutes faites (rivaux, habitués du rassemblement).
static func preset(name_: String, number := 0) -> Array:
	var n := str(number if number > 0 else randi_range(2, 98))
	var out: Array = []
	var list := []
	match name_:
		"course":
			list = [["bande", {"color": "f0ede2"}], ["numero", {"text": n, "color": "f4f4f0"}], ["gommard", {}], ["moustache", {"x": 1.05}],
				["texte", {"side": "dessus", "text": n, "size": 0.55, "x": 0.35, "y": 0.0, "angle": 90.0, "font": "large"}]]
		"flammes":
			list = [["flammes", {}], ["texte", {"side": "dessus", "text": "KÉVIN", "size": 0.24, "x": -1.15, "y": 0.0, "angle": 90.0, "color": "f2c012"}]]
		"rallye":
			list = [["numero", {"text": n, "color": "f4f4f0"}], ["cocarde", {"x": 1.25, "size": 0.22, "y": 0.78}], ["relais", {"x": -1.0}],
				["damier", {"x": 0.0, "y": 0.30, "size": 0.12}]]
		"drift":
			list = [["taches", {"color": "e8408c", "x": 0.9}], ["griffes", {"x": -0.9, "color": "e8408c"}], ["texte", {"text": "DE TRAVERS", "font": "marqueur", "size": 0.2, "color": "f4f4f0"}]]
		"derby":
			list = [["numero", {"text": n, "color": "f2c012", "size": 0.62}], ["texte", {"text": "ATTENTION PEINTURE FRAÎCHE", "font": "pochoir", "size": 0.09, "x": 0.0, "y": 0.92, "color": "f4f4f0"}]]
	for entry in list:
		var s := make(entry[0])
		s.merge(entry[1], true)
		out.append(s)
	return out


# --- Tracé ------------------------------------------------------------------------------------------------

static func font(id: String) -> Font:
	if not _fonts.has(id):
		_fonts[id] = load("res://assets/polices/%s.ttf" % (id if FONTS.has(id) else "course"))
	return _fonts[id]


static func _run(text: String, id: String, height: float) -> float:
	return font(id).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, PIXELS).x / (PIXELS * 0.72) * height


## Largeur d'un motif, pour une hauteur de 1.
static func width_of(s: Dictionary) -> float:
	match String(s["kind"]):
		"texte":
			return maxf(0.6, _run(s.get("text", ""), s.get("font", "course"), 0.8))
		"bande":
			return 9.4
		"flammes":
			return 4.6
		"damier":
			return 5.0
		"chevrons":
			return 1.9
		"gommard", "moustache", "marcel", "relais":
			return 3.6
	return 1.0


static func _text(on: CanvasItem, base: Transform2D, text: String, id: String, height: float, at: Vector2, color: Color) -> void:
	var k := height / (PIXELS * 0.72)
	var wide := _run(text, id, height)
	on.draw_set_transform_matrix(base * Transform2D(Vector2(k, 0), Vector2(0, k), at + Vector2(-wide * 0.5, height * 0.5)))
	on.draw_string(font(id), Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, PIXELS, color)
	on.draw_set_transform_matrix(base)


## Langues de feu : [départ en hauteur, longueur, dérive, largeur].
static func _flame_shapes() -> Array:
	if _flames.is_empty():
		for f in [[-0.37, 0.52, -0.10, 0.26], [-0.13, 1.0, -0.16, 0.30], [0.12, 0.70, 0.04, 0.27], [0.34, 0.90, 0.10, 0.28]]:
			var up := PackedVector2Array()
			var down := PackedVector2Array()
			for i in 25:
				var t := i / 24.0
				var x: float = t * 4.5 * f[1]
				var y: float = f[0] + f[2] * t + sin(t * 7.5 + f[0] * 9.0) * 0.085 * t
				var w: float = f[3] * 0.5 * pow(1.0 - t, 0.75) * (1.0 - 0.42 * sin(PI * minf(t * 2.6, 1.0)))
				up.append(Vector2(x, y - w))
				down.append(Vector2(x, y + w))
			down.reverse()
			up.append_array(down.slice(1))
			_flames.append(up)
	return _flames


static func _polygon(on: CanvasItem, points: Array, color: Color) -> void:
	on.draw_colored_polygon(PackedVector2Array(points), color)


## Trace un autocollant : les motifs sont décrits pour une hauteur de 1, centrés sur zéro.
static func paint(on: CanvasItem, base: Transform2D, s: Dictionary) -> void:
	var kind: String = s["kind"]
	var color := Color.html(s.get("color", "ffffff"))
	var text: String = s.get("text", "")
	var id: String = s.get("font", "course")
	var ink := Color(0.04, 0.04, 0.05) if color.get_luminance() > 0.40 else Color(0.97, 0.97, 0.95)
	on.draw_set_transform_matrix(base)
	match kind:
		"numero":
			on.draw_circle(Vector2.ZERO, 0.5, ink)
			on.draw_circle(Vector2.ZERO, 0.462, color)
			_text(on, base, text, id, 0.54 if text.length() < 3 else 0.40, Vector2.ZERO, ink)
		"disque":
			on.draw_circle(Vector2.ZERO, 0.5, color)
		"texte":
			_text(on, base, text, id, 0.8, Vector2.ZERO, color)
		"bande":
			_polygon(on, [Vector2(-4.5, -0.42), Vector2(4.6, -0.42), Vector2(4.4, 0.14), Vector2(-4.7, 0.14)], color)
			_polygon(on, [Vector2(-4.74, 0.26), Vector2(4.36, 0.26), Vector2(4.30, 0.42), Vector2(-4.80, 0.42)], color)
		"damier":
			for i in 20:
				for j in 4:
					if (i + j) % 2 == 0:
						on.draw_rect(Rect2(-2.5 + i * 0.25, -0.5 + j * 0.25, 0.25, 0.25), color)
		"flammes":
			for layer in [[1.0, color], [0.72, color.lerp(Color(1.0, 0.72, 0.08), 0.65)], [0.42, color.lerp(Color(1.0, 0.95, 0.55), 0.9)]]:
				var k: float = layer[0]
				on.draw_set_transform_matrix(base * Transform2D(Vector2(k, 0), Vector2(0, lerpf(1.0, k, 0.55)), Vector2(-2.3, 0)))
				for shape in _flame_shapes():
					on.draw_colored_polygon(shape, layer[1])
			on.draw_set_transform_matrix(base)
		"eclair":
			_polygon(on, [Vector2(0.16, -0.5), Vector2(-0.30, 0.07), Vector2(-0.03, 0.07), Vector2(-0.18, 0.5), Vector2(0.30, -0.12), Vector2(0.03, -0.12)], color)
		"etoile":
			var star := []
			for i in 10:
				star.append(Vector2.UP.rotated(i * PI / 5.0) * (0.5 if i % 2 == 0 else 0.2) + Vector2(0, 0.04))
			_polygon(on, star, color)
		"coeur":
			var heart := []
			for i in 40:
				var t := i / 40.0 * TAU
				heart.append(Vector2(pow(sin(t), 3.0) * 16.0, -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))) / 33.0 + Vector2(0, -0.07))
			_polygon(on, heart, color)
		"chevrons":
			for i in 3:
				var x := -0.95 + i * 0.6
				_polygon(on, [Vector2(x + 0.38, -0.5), Vector2(x + 0.70, -0.5), Vector2(x + 0.32, 0), Vector2(x + 0.70, 0.5), Vector2(x + 0.38, 0.5), Vector2(x, 0)], color)
		"cocarde":
			on.draw_circle(Vector2.ZERO, 0.5, Color(0.80, 0.08, 0.10))
			on.draw_circle(Vector2.ZERO, 0.34, Color(0.97, 0.97, 0.96))
			on.draw_circle(Vector2.ZERO, 0.18, Color(0.04, 0.12, 0.45))
		"griffes":
			for i in 4:
				var x := -0.33 + i * 0.22
				var tall := 0.5 - absf(i - 1.4) * 0.08
				_polygon(on, [Vector2(x + 0.17, -tall), Vector2(x + 0.055, -tall * 0.15), Vector2(x - 0.17, tall), Vector2(x - 0.045, tall * 0.12)], color)
		"taches":
			var rng := RandomNumberGenerator.new()
			rng.seed = 11
			on.draw_circle(Vector2.ZERO, 0.21, color)
			for i in 34:
				var d := rng.randf_range(0.10, 0.47)
				var a := rng.randf() * TAU
				var tip := Vector2(cos(a), sin(a)) * d
				on.draw_circle(tip, rng.randf_range(0.012, 0.085) * (1.3 - d * 1.6), color)
				if i % 3 == 0:
					var n := tip.orthogonal().normalized() * 0.05
					_polygon(on, [n, tip, -n], color)
		_:
			if LOGOS.has(kind):
				var l: Array = LOGOS[kind]
				on.draw_rect(Rect2(-1.8, -0.5, 3.6, 1.0), l[3])
				on.draw_rect(Rect2(-1.75, -0.45, 3.5, 0.90), l[2])
				var h := minf(0.50, 3.2 / _run(l[0], l[4], 1.0))
				_text(on, base, l[0], l[4], h, Vector2(0, -0.10), l[3])
				_text(on, base, l[1], "large", 0.15, Vector2(0, 0.30), l[3])
	on.draw_set_transform_matrix(Transform2D.IDENTITY)
