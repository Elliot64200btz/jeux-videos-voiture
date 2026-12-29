extends RefCounted
## Le « rendu cinéma » : étalonnage des couleurs, halo des lumières et air éclairé, accordés à l'heure et au temps qu'il fait.
## La météo appelle follow() quand la lumière change et step() à chaque image.

const Beams := preload("res://scripts/world/beams.gd")

const SIDE := 16                          # la table de couleurs : 16 x 16 x 16 teintes, le moteur mélange entre elles
## Cinq ambiances. shadow : teinte ajoutée aux ombres ; high : multiplie les clartés ; curve : contraste ; sat : vivacité ; lift : noirs voilés.
const LOOKS := {
	"jour": {"shadow": Vector3(-0.004, 0.003, 0.014), "high": Vector3(1.030, 1.000, 0.955), "curve": 0.24, "sat": 1.05, "lift": 0.0},
	"soir": {"shadow": Vector3(0.000, 0.004, 0.012), "high": Vector3(1.060, 1.000, 0.880), "curve": 0.26, "sat": 1.10, "lift": 0.004},
	"nuit": {"shadow": Vector3(-0.003, 0.004, 0.020), "high": Vector3(1.040, 1.000, 0.930), "curve": 0.14, "sat": 0.96, "lift": 0.0},
	"gris": {"shadow": Vector3(-0.002, 0.005, 0.014), "high": Vector3(0.985, 1.000, 1.020), "curve": 0.18, "sat": 0.92, "lift": 0.0},
	"brume": {"shadow": Vector3(0.004, 0.006, 0.012), "high": Vector3(1.015, 1.000, 0.985), "curve": 0.05, "sat": 0.94, "lift": 0.012},
}

static var _tables := {}                  # une ambiance -> ses 16 tranches

var beams: Beams
var _env: Environment
var _sun: DirectionalLight3D
var _chart := ImageTexture3D.new()
var _slices: Array[Image] = []
var _want := {}                           # part de chaque ambiance
var _shown := {}
var _at := SIDE                           # prochaine tranche à refaire (SIDE : aucune)


func setup(world: World) -> void:
	_env = world.environment
	_sun = world.sun
	for id: String in LOOKS:
		if not _tables.has(id):
			_tables[id] = _table(LOOKS[id])
	beams = Beams.new()
	world.add_child(beams)
	beams.setup(world)
	# petit halo serré autour des lampes, large et doux autour du soleil
	var spread := [0.0, 0.70, 0.55, 0.45, 0.35, 0.25, 0.0]
	for i in spread.size():
		_env.set_glow_level(i, spread[i])
	_env.glow_normalized = false
	_env.glow_hdr_luminance_cap = 4.0        # un reflet de lampe sur une vitre ne doit pas éblouir plus que la lampe
	_env.volumetric_fog_albedo = Color(0.95, 0.97, 1.0)
	_env.volumetric_fog_length = 120.0
	_env.volumetric_fog_detail_spread = 2.0
	_env.volumetric_fog_gi_inject = 0.0
	_env.volumetric_fog_sky_affect = 0.0


## Une couleur affichée, vue à travers une ambiance.
static func grade(c: Vector3, look: Dictionary) -> Vector3:
	var grey := c.dot(Vector3(0.2126, 0.7152, 0.0722))
	# contraste en S : les tons moyens s'écartent, le noir et le blanc ne bougent pas
	var curved := Vector3(smoothstep(0.0, 1.0, c.x), smoothstep(0.0, 1.0, c.y), smoothstep(0.0, 1.0, c.z))
	c = c.lerp(curved, look.curve)
	# les verts purs font « jeu vidéo » : l'herbe d'une photo tire vers l'olive
	var green := clampf((c.y - maxf(c.x, c.z)) * 3.0, 0.0, 1.0)
	var vivid: float = float(look.sat) * (1.0 - 0.16 * green)
	var flat_ := Vector3.ONE * c.dot(Vector3(0.2126, 0.7152, 0.0722))
	c = flat_ + (c - flat_) * vivid
	c.x += 0.018 * green
	c += (look.shadow as Vector3) * pow(1.0 - grey, 2.0) * smoothstep(0.0, 0.10, grey)
	c *= Vector3.ONE.lerp(look.high, smoothstep(0.15, 0.95, grey))
	c = Vector3.ONE * float(look.lift) + c * (1.0 - float(look.lift))
	return c.clamp(Vector3.ZERO, Vector3.ONE)


static func _table(look: Dictionary) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	var top := float(SIDE - 1)
	for b in SIDE:
		var slice := PackedFloat32Array()
		slice.resize(SIDE * SIDE * 4)
		var i := 0
		for g in SIDE:
			for r in SIDE:
				var c := grade(Vector3(r, g, b) / top, look)
				slice[i] = c.x
				slice[i + 1] = c.y
				slice[i + 2] = c.z
				slice[i + 3] = 1.0
				i += 4
		out.append(slice)
	return out


## Part de chaque ambiance ; leur somme fait toujours un.
static func shares(night: float, dusk: float, cover: float, fog: float) -> Dictionary:
	var out := {"nuit": night}
	var left := 1.0 - night
	out["brume"] = left * smoothstep(0.003, 0.009, fog)
	left -= out["brume"]
	out["gris"] = left * smoothstep(0.35, 0.95, cover)
	left -= out["gris"]
	out["soir"] = left * clampf(dusk * 1.25, 0.0, 1.0)
	out["jour"] = left - out["soir"]
	return out


## La lumière a changé. rain, wet, cover, dusk, night : de 0 à 1.
func follow(w: Weather, dusk: float) -> void:
	_want = shares(w.night, dusk, w.cover, w.fog)
	if _shown.is_empty():
		_shown = _want
		for z in SIDE:
			_slices.append(_mix(z))
		_chart.create(Image.FORMAT_RGBAH, SIDE, SIDE, SIDE, false, _slices)
		_env.adjustment_color_correction = _chart
	elif _at >= SIDE:
		for id: String in _want:
			if absf(float(_want[id]) - float(_shown[id])) > 0.012:
				_shown = _want
				_at = 0
				break
	var clear := 1.0 - w.cover
	var mist := smoothstep(0.0006, 0.0100, w.fog)
	Graphics.halo = lerpf(lerpf(0.42, 0.72, dusk * clear), 0.66, w.night) + 0.20 * mist
	_env.glow_bloom = lerpf(0.012, 0.035, maxf(w.night, dusk * clear))
	_env.glow_hdr_threshold = lerpf(1.25, 0.95, w.night)
	# l'air porte la lumière : à peine par beau temps, beaucoup à l'aube, sous la pluie et dans le brouillard
	_env.volumetric_fog_density = 0.0012 + 0.0050 * dusk * clear + 0.0008 * w.night + 0.0035 * w.rain + 0.017 * mist
	_env.volumetric_fog_ambient_inject = lerpf(0.45, 0.08, w.night)
	_env.volumetric_fog_anisotropy = lerpf(0.45, 0.72, dusk)
	_sun.light_volumetric_fog_energy = lerpf(0.9, 2.4, dusk * clear)
	# en plein jour, un faisceau se voit à peine, même dans le brouillard
	beams.air((0.10 + 0.22 * w.rain + 0.62 * mist) * lerpf(0.22, 1.0, maxf(w.night, dusk * 0.6)))


func step() -> void:
	if _at >= SIDE:
		return
	# une tranche par image : le changement est invisible et ne coûte presque rien
	_slices[_at] = _mix(_at)
	_at += 1
	if _at >= SIDE:
		_chart.update(_slices)


func _mix(z: int) -> Image:
	var sum := PackedFloat32Array()
	sum.resize(SIDE * SIDE * 4)
	for id: String in _shown:
		var part: float = _shown[id]
		if part < 0.004:
			continue
		var from: PackedFloat32Array = _tables[id][z]
		for i in sum.size():
			sum[i] += from[i] * part
	var image := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGBAF, sum.to_byte_array())
	image.convert(Image.FORMAT_RGBAH)
	return image
