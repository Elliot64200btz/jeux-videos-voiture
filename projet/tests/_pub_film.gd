extends Opening
## Les morceaux du film d'ouverture repris dans la vidéo de présentation, avec les phrases par-dessus.

const PARTS := {
	"epave": [["brume", 2.0], ["rouille", 1.0], ["phare", 1.0]],
	"route": [["roue", 0.5], ["depart", 1.0], ["village", 1.0], ["virage", 1.0], ["epingle", 1.5], ["corniche", 1.0], ["entree", 1.0], ["pneu", 1.0], ["ralenti", 1.0], ["fumee", 1.5]],
	"fin": [["orage", 1.0], ["tole contre tole", 1.0], ["regard", 0.5], ["helico", 1.0], ["phares", 0.5], ["bascule", 1.5], ["en l'air", 1.75], ["vers nous", 1.75], ["silence", 1.0], ["le feu", 1.5], ["titre", 4.0]],
}
## Les morceaux repris dans la bande-annonce de la 1.1 : plus courts, avec d'autres phrases.
const PARTS2 := {
	"ruine_film": [["brume", 1.5], ["rouille", 1.0], ["phare", 1.0]],
	"glisse": [["epingle", 0.75], ["corniche", 0.75], ["entree", 0.75], ["ralenti", 0.75], ["fumee", 1.0]],
	"choc": [["orage", 0.75], ["tole contre tole", 0.75], ["phares", 0.5], ["bascule", 1.0], ["en l'air", 1.0], ["vers nous", 1.0], ["silence", 0.75], ["le feu", 1.25], ["titre", 4.0]],
	"nuit": [["n_file", 1.0], ["n_roue", 0.75], ["n_angle", 1.25], ["n_ciel", 1.0], ["n_portiere", 1.0], ["n_glisse", 1.25], ["n_derriere", 0.75]],
	"logo": [["n_logo", 2.5]],
}
const NEAR_BEAMS := {"n_derriere": 0.2, "n_portiere": 0.5, "n_logo": 0.6}      # une voiture suit de très près : ses phares brûleraient la tôle
const LINES2 := {
	"brume": ["Au début, c'est ça.", ""],
	"epingle": ["Course, montée, drift", ""],
	"orage": ["Jusqu'à la casse", "La tôle se plie là où ça tape"],
	"n_file": ["La nuit, la ville est à toi", ""],
	"n_ciel": ["Jusqu'à 8 entre amis", "En ligne, sans abonnement"],
}
## La course de Grandval : cascade réglée dans _prises.gd (« ville »).
const NIGHT := [
	{"name": "n_file", "at": 1.3, "cam": "trepied", "pos": Vector3(516, 0.55, 206.7), "look": Vector3(0, 0.6, 0), "fov": [34.0, 50.0], "shake": 0.5, "snap": 18.0, "on": 1},
	{"name": "n_roue", "at": 3.0, "cam": "bord", "pos": Vector3(1.18, 0.42, 1.0), "look": Vector3(0.55, 0.52, -6.0), "fov": 66.0, "shake": 0.6},
	{"name": "n_angle", "at": 5.0, "cam": "trepied", "pos": Vector3(627.2, 0.5, 208.8), "look": Vector3(0, 0.6, 0), "fov": [34.0, 46.0], "shake": 0.35, "speed": [1.0, 0.55]},
	{"name": "n_ciel", "at": 8.4, "cam": "ciel", "pos": [Vector3(10, 33, 19), Vector3(8, 26, 17)], "look": Vector3(0, 0, -6), "fov": 48.0, "shake": 0.2},
	{"name": "n_portiere", "at": 12.42, "cam": "voisine", "pos": [Vector3(-4.6, 0.75, -3.4), Vector3(-4.0, 0.85, -1.4)], "look": Vector3(0.4, 0.62, 0.2), "fov": 44.0, "shake": 0.45},
	{"name": "n_glisse", "at": 16.2, "cam": "trepied", "pos": Vector3(422.0, 0.42, 124.2), "look": Vector3(0, 0.55, 0), "fov": [40.0, 34.0], "shake": 0.25, "speed": [0.75, 0.3]},
	{"name": "n_derriere", "at": 22.6, "cam": "voisine", "pos": [Vector3(0.9, 1.05, 6.4), Vector3(0.6, 0.8, 5.2)], "look": Vector3(0, 0.75, -8.0), "fov": [58.0, 72.0], "shake": 0.5},
	{"name": "n_logo", "at": 23.0, "cam": "voisine", "pos": [Vector3(-2.6, 0.62, -5.6), Vector3(-3.4, 0.9, -6.6)], "look": Vector3(0, 0.62, 0.0), "fov": 40.0, "shake": 0.2, "speed": 0.28, "logo": true},
]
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
var _lines := {}
var _cut := false                        # vidéos de la 1.1 : pas de fondu au début d'un morceau
var _tall := false                       # vidéo verticale


## Ne garde que les plans demandés, à leur nouvelle durée.
func pick(part: String) -> void:
	for a: String in ["survie", "accident"]:       # une nuit qu'on voit encore sur un téléphone en plein jour
		acts[a]["exposure"] = 3.0
	acts["nuit"] = {"hour": 22.4, "sky": "pluie", "take": "../../tests/_pub_ville", "cast": "nuit", "exposure": 1.45, "beams": 0.15, "rim": [Vector3(3.0, 3.4, 4.0), 1.6]}
	for s: Dictionary in NIGHT:
		shots.append((s as Dictionary).merged({"act": "nuit"}))
	var by_name := {}
	for s: Dictionary in shots:
		by_name[s["name"]] = s
	shots = []
	_tall = get_tall()
	var wide := 1.0
	if _tall:                              # l'ouverture est verticale : debout, l'image perdrait ses côtés
		wide = 1.62
	for row: Array in PARTS.get(part, PARTS2.get(part, [])):
		var s: Dictionary = by_name[row[0]].duplicate()
		s["for"] = float(row[1]) * BAR
		s.merge(MOVED.get(row[0], {}), true)
		if _tall:
			var f: Variant = s.get("fov", 45.0)
			s["fov"] = [opened(f[0], wide), opened(f[1], wide)] if f is Array else opened(f, wide)
		shots.append(s)
	for a: String in acts.keys():          # les autres voitures du film ne servent pas : inutile de les construire
		if not shots.any(func(s: Dictionary) -> bool: return s["act"] == a):
			acts.erase(a)
	_cut = PARTS2.has(part)
	_lines = LINES2 if _cut else LINES


static func get_tall() -> bool:
	var size := DisplayServer.window_get_size()
	return size.y > size.x


static func opened(fov: float, by: float) -> float:
	return minf(88.0, rad_to_deg(2.0 * atan(tan(deg_to_rad(fov * 0.5)) * by)))


func _dress(name_: String, on: bool) -> void:
	super(name_, on)
	if name_ == "nuit" and on:
		world.region.track(Vector3(525, 4, 170))
		world.city.life.clear_streets(true)
		if OS.get_environment("SUIVI") != "":
			for row: Array in world.city.life.parked:
				var at: Vector3 = row[0]
				if at.x > 415 and at.x < 632 and (at.z > 195 and at.z < 212 or at.z > 122 and at.z < 142):
					print("garée %.1f %.1f %.1f" % [at.x, at.z, float(row[1])])


func _changed(s: Dictionary) -> void:
	super(s)
	if card != null:
		card.clear()
		if _lines.has(s["name"]):
			card.say(0.10, minf(float(s["for"]) - 0.05, 2.6), _lines[s["name"]][0], _lines[s["name"]][1])


func _extra(s: Dictionary, u: float, real: float) -> void:
	super(s, u, real)
	if s["name"] in ["fumee", "orage", "grille"]:
		_white.color.a = 0.0                  # dans la vidéo, on coupe franc
	if s.get("logo", false):
		_title.visible = true
		_title.play_at(_shot_time - 0.15)
		_black.color.a = 0.42 * smoothstep(0.0, 0.3, _shot_time) + 0.58 * smoothstep(0.93, 1.0, u)
	elif _cut and not s.get("title", false):
		_black.color.a = 0.0                  # chaque morceau s'enchaîne sur le précédent
	if s["act"] == "nuit":
		world.region.track(cam.global_position)
		if OS.get_environment("SUIVI") != "":
			for row: Array in world.city.life.parked:
				var gap := cam.global_position.distance_to(row[0] as Vector3 + Vector3(0, 0.8, 0))
				if gap < 3.2:
					print("%s %.2f : caméra à %.1f m d'une voiture garée" % [s["name"], u, gap])
		# la pluie porte la lumière : face à la caméra, les phares feraient un mur blanc
		world.environment.volumetric_fog_density = 0.0020
		for car: GameCar in _cars.values():
			for spot: SpotLight3D in car._spots:
				spot.light_volumetric_fog_energy = 0.15
				spot.light_specular = 0.12
				spot.light_energy = 3.9 * float(NEAR_BEAMS.get(s["name"], 1.0))
	if card != null:
		card.play_at(_shot_time)
