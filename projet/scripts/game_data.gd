extends Node
## Données fixes du jeu : voitures, pièces et outils. Les marques sont inventées.

## Mécanique et présentation. Les cotes viennent des fichiers assets/cars/<id>.json, écrits en même
## temps que les modèles 3D ; « from » dit de quelle vraie voiture chaque modèle reprend les chiffres.
var CARS := {
	"citadine": {
		"name": "Lorival Pivert 1.2", "kind": "Citadine · 1990 · traction avant", "from": "Renault Clio 1.2 (1990)",
		"desc": "Petite et légère. Elle pardonne les erreurs, mais manque de souffle.",
		"power": 60, "tank": 43.0, "mass": 815.0, "front_split": 1.0, "torque": 90.0, "torque_rpm": 3500.0, "power_rpm": 6000.0,
		"max_rpm": 6300.0, "idle": 850.0, "gears": [3.73, 2.05, 1.32, 0.97, 0.79], "final": 4.07,
		"front_weight": 0.61, "drag": 0.375, "area": 1.86, "grip": 0.97, "sound": "petit4", "price": 900, "dial_speed": 200.0,
		"paint": Color(0.55, 0.03, 0.02), "start": true,
	},
	"berline": {
		"name": "Castel Régence 1.9", "kind": "Berline · 1988 · traction avant", "from": "Peugeot 405 SRi 1.9 (1988)",
		"desc": "Confortable et stable. Un bon moteur qui ne demande qu'à respirer.",
		"power": 120, "tank": 70.0, "mass": 1040.0, "front_split": 1.0, "torque": 153.0, "torque_rpm": 4500.0, "power_rpm": 6000.0,
		"max_rpm": 6400.0, "idle": 800.0, "gears": [3.25, 1.85, 1.28, 0.97, 0.76], "final": 4.06,
		"front_weight": 0.60, "drag": 0.375, "area": 1.95, "grip": 1.0, "sound": "gros4", "price": 1600, "dial_speed": 240.0,
		"paint": Color(0.05, 0.12, 0.35), "start": true,
	},
	"coupe": {
		"name": "Vexa Fauve 1.8 turbo", "kind": "Coupé sport · 1989 · propulsion", "from": "Nissan 200SX S13 (1989)",
		"desc": "La plus rapide, et la plus joueuse : propulsion, idéale pour le drift.",
		"power": 169, "tank": 60.0, "mass": 1190.0, "front_split": 0.0, "torque": 224.0, "torque_rpm": 4000.0, "power_rpm": 6400.0,
		"max_rpm": 7000.0, "idle": 900.0, "gears": [3.32, 1.90, 1.31, 1.00, 0.76], "final": 3.92,
		"front_weight": 0.54, "drag": 0.395, "area": 1.83, "grip": 1.04, "sound": "turbo4", "price": 2800, "dial_speed": 260.0, "factory_turbo": true,
		"paint": Color(0.55, 0.56, 0.52), "start": true,
	},
	"griffe": {
		"name": "Montbel Griffe 1.9", "kind": "Petite sportive · 1987 · traction avant", "from": "Peugeot 205 GTI 1.9 (1987)",
		"desc": "Légère et nerveuse. En courbe, lever le pied fait pivoter l'arrière.",
		"power": 130, "tank": 50.0, "mass": 875.0, "front_split": 1.0, "torque": 164.0, "torque_rpm": 4750.0, "power_rpm": 6000.0,
		"max_rpm": 6700.0, "idle": 850.0, "gears": [2.92, 1.85, 1.36, 1.07, 0.865], "final": 3.69,
		"front_weight": 0.63, "drag": 0.39, "area": 1.75, "grip": 1.06, "sound": "gros4", "price": 1900, "dial_speed": 240.0,
		"paint": Color(0.72, 0.72, 0.70),
	},
	"kompakt": {
		"name": "Wolfram Kompakt Sport", "kind": "Compacte sportive · 1987 · traction avant", "from": "Volkswagen Golf II GTI (1987)",
		"desc": "Solide et facile. Elle tient la route par tous les temps.",
		"power": 112, "tank": 55.0, "mass": 920.0, "front_split": 1.0, "torque": 155.0, "torque_rpm": 3100.0, "power_rpm": 5500.0,
		"max_rpm": 6200.0, "idle": 850.0, "gears": [3.45, 2.12, 1.44, 1.13, 0.91], "final": 3.67,
		"front_weight": 0.61, "drag": 0.37, "area": 1.91, "grip": 1.0, "sound": "gros4", "price": 1500, "dial_speed": 220.0,
		"paint": Color(0.03, 0.035, 0.04),
	},
	"sechs": {
		"name": "Hartmann Sechs 2.5", "kind": "Berline deux portes · 1986 · propulsion", "from": "BMW 325i E30 (1986)",
		"desc": "Six cylindres en ligne et propulsion : le bon équilibre pour apprendre à glisser.",
		"power": 171, "tank": 62.0, "mass": 1200.0, "front_split": 0.0, "torque": 226.0, "torque_rpm": 4000.0, "power_rpm": 5800.0,
		"max_rpm": 6500.0, "idle": 800.0, "gears": [3.83, 2.20, 1.40, 1.00, 0.81], "final": 3.73,
		"front_weight": 0.53, "drag": 0.42, "area": 1.86, "grip": 1.01, "sound": "six", "price": 2900, "dial_speed": 240.0,
		"paint": Color(0.30, 0.02, 0.03),
	},
	"tsubame": {
		"name": "Mizora Tsubame 1.8", "kind": "Roadster hard-top · 1998 · propulsion", "from": "Mazda MX-5 NB 1.8 (1998)",
		"desc": "Peu de chevaux, peu de poids, poids réparti moitié-moitié. Un jouet de petites routes.",
		"power": 140, "tank": 48.0, "mass": 1026.0, "front_split": 0.0, "torque": 162.0, "torque_rpm": 4500.0, "power_rpm": 6500.0,
		"max_rpm": 7000.0, "idle": 850.0, "gears": [3.14, 1.89, 1.33, 1.00, 0.814], "final": 4.10,
		"front_weight": 0.50, "drag": 0.41, "area": 1.70, "grip": 1.08, "sound": "gros4", "price": 2600, "dial_speed": 240.0,
		"paint": Color(0.02, 0.16, 0.50),
	},
	"rallye": {
		"name": "Kita Rallye 2.0 turbo", "kind": "Berline de rallye · 1998 · quatre roues motrices", "from": "Subaru Impreza GT Turbo (1998)",
		"desc": "Turbo et quatre roues motrices : imbattable sur la terre et sous la pluie.",
		"power": 218, "tank": 60.0, "mass": 1260.0, "front_split": 0.5, "torque": 290.0, "torque_rpm": 4000.0, "power_rpm": 5600.0,
		"max_rpm": 7000.0, "idle": 850.0, "gears": [3.45, 1.95, 1.37, 0.97, 0.74], "final": 3.90,
		"front_weight": 0.59, "drag": 0.44, "area": 1.97, "grip": 1.05, "sound": "turbo4", "price": 4800, "dial_speed": 260.0, "factory_turbo": true,
		"paint": Color(0.01, 0.07, 0.36),
	},
	"kaze": {
		"name": "Tokara Kaze 3.0 biturbo", "kind": "Grand coupé sport · 1993 · propulsion", "from": "Toyota Supra A80 (1993)",
		"desc": "La légende : six cylindres, deux turbos, six vitesses. Elle demande du respect.",
		"power": 330, "tank": 80.0, "mass": 1570.0, "front_split": 0.0, "torque": 440.0, "torque_rpm": 4800.0, "power_rpm": 5600.0,
		"max_rpm": 6800.0, "idle": 800.0, "gears": [3.83, 2.36, 1.69, 1.31, 1.00, 0.79], "final": 3.27,
		"front_weight": 0.53, "drag": 0.36, "area": 1.95, "grip": 1.2, "sound": "six", "price": 8900, "dial_speed": 300.0, "factory_turbo": true,
		"limiter": 250.0, "paint": Color(0.75, 0.26, 0.01),
	},
	"levant": {
		"name": "Tokara Levant 1.6 GT", "kind": "Petit coupé · 1985 · propulsion", "from": "Toyota Corolla GT AE86 (1985)",
		"desc": "Moins d'une tonne, propulsion, un moteur qui hurle. La reine du drift de montagne.",
		"power": 124, "tank": 50.0, "mass": 950.0, "front_split": 0.0, "torque": 145.0, "torque_rpm": 5200.0, "power_rpm": 6600.0,
		"max_rpm": 7600.0, "idle": 850.0, "gears": [3.587, 2.022, 1.384, 1.00, 0.861], "final": 4.30,
		"front_weight": 0.53, "drag": 0.395, "area": 1.76, "grip": 1.0, "sound": "gros4", "price": 4200, "dial_speed": 220.0,
		"paint": Color(0.80, 0.80, 0.78),
	},
	"moineau": {
		"name": "Lorival Moineau Turbo", "kind": "Petite bombe · 1987 · traction avant", "from": "Renault 5 GT Turbo (1987)",
		"desc": "Rien sous 3000 tours, puis tout d'un coup. Accroche-toi au volant.",
		"power": 120, "tank": 43.0, "mass": 830.0, "front_split": 1.0, "torque": 165.0, "torque_rpm": 3750.0, "power_rpm": 5750.0,
		"max_rpm": 6800.0, "idle": 900.0, "gears": [3.09, 1.84, 1.32, 0.97, 0.76], "final": 3.73,
		"front_weight": 0.63, "drag": 0.375, "area": 1.77, "grip": 1.07, "sound": "turbo4", "price": 2300, "dial_speed": 240.0, "factory_turbo": true,
		"paint": Color(0.02, 0.10, 0.42),
	},
	"pivert": {
		"name": "Lorival Pivert V Turbo 140", "kind": "Citadine · 2021 · traction avant", "from": "Renault Clio V TCe 140 (2021)",
		"desc": "La petite-fille de la première. Discrète, sobre, et bien plus vive qu'elle n'en a l'air.",
		"power": 140, "tank": 42.0, "mass": 1115.0, "front_split": 1.0, "torque": 260.0, "torque_rpm": 1750.0, "power_rpm": 5000.0,
		"max_rpm": 6300.0, "idle": 800.0, "gears": [3.727, 1.947, 1.323, 0.975, 0.763, 0.638], "final": 4.21,
		"front_weight": 0.62, "drag": 0.31, "area": 2.17, "grip": 1.08, "sound": "turbo4", "price": 24900, "dial_speed": 260.0, "factory_turbo": true,
		"paint": Color(0.72, 0.24, 0.02), "new": true,
	},
	"levant2": {
		"name": "Tokara Levant II", "kind": "Coupé sport · 2022 · propulsion", "from": "Toyota GR86 (2022)",
		"desc": "Légère, sans turbo, posée au ras du sol. Elle danse dans les virages et ne ment jamais.",
		"power": 234, "tank": 50.0, "mass": 1276.0, "front_split": 0.0, "torque": 250.0, "torque_rpm": 3700.0, "power_rpm": 7000.0,
		"max_rpm": 7500.0, "idle": 750.0, "gears": [3.626, 2.188, 1.541, 1.213, 1.00, 0.767], "final": 4.10,
		"front_weight": 0.53, "drag": 0.276, "area": 1.97, "grip": 1.14, "sound": "gros4", "price": 33900, "dial_speed": 260.0,
		"paint": Color(0.60, 0.62, 0.64), "new": true,
	},
	"raiju": {
		"name": "Tokara Raiju GT-Quatre", "kind": "Compacte de rallye · 2020 · quatre roues motrices", "from": "Toyota GR Yaris (2020)",
		"desc": "Trois cylindres, quatre roues motrices, 261 chevaux. Une voiture de course avec une plaque.",
		"power": 261, "tank": 50.0, "mass": 1280.0, "front_split": 0.50, "torque": 360.0, "torque_rpm": 3000.0, "power_rpm": 6500.0,
		"max_rpm": 7200.0, "idle": 900.0, "gears": [3.538, 2.238, 1.535, 1.162, 0.919, 0.767], "final": 3.94,
		"front_weight": 0.59, "drag": 0.35, "area": 2.17, "grip": 1.18, "sound": "turbo4", "price": 38500, "dial_speed": 260.0, "factory_turbo": true,
		"limiter": 230.0, "paint": Color(0.80, 0.80, 0.79), "new": true,
	},
	"tempesta": {
		"name": "Valtieri Tempesta 4x4", "kind": "Compacte de rallye · 1989 · quatre roues motrices", "from": "Lancia Delta HF Integrale 16V (1989)",
		"desc": "Six fois championne du monde sur la terre. Elle s'accroche partout.",
		"power": 200, "tank": 57.0, "mass": 1250.0, "front_split": 0.47, "torque": 298.0, "torque_rpm": 3000.0, "power_rpm": 5500.0,
		"max_rpm": 6500.0, "idle": 850.0, "gears": [3.50, 2.176, 1.523, 1.156, 0.916], "final": 3.11,
		"front_weight": 0.60, "drag": 0.455, "area": 1.95, "grip": 1.08, "sound": "turbo4", "price": 7600, "dial_speed": 260.0, "factory_turbo": true,
		"paint": Color(0.52, 0.02, 0.02),
	},
	"zenith": {
		"name": "Vexa Zenith R", "kind": "Coupé de légende · 1999 · quatre roues motrices", "from": "Nissan Skyline GT-R R34 (1999)",
		"desc": "280 chevaux sur le papier, bien plus en vrai. Le rêve de tous les garages.",
		"power": 325, "tank": 65.0, "mass": 1560.0, "front_split": 0.35, "torque": 392.0, "torque_rpm": 4400.0, "power_rpm": 6800.0,
		"max_rpm": 7900.0, "idle": 900.0, "gears": [3.827, 2.36, 1.685, 1.312, 1.00, 0.793], "final": 3.545,
		"front_weight": 0.56, "drag": 0.40, "area": 2.02, "grip": 1.2, "sound": "six", "price": 14500, "dial_speed": 300.0, "factory_turbo": true,
		"limiter": 250.0, "paint": Color(0.015, 0.07, 0.45),
	},
	"fourgon": {
		"name": "Chevrier Fourgonnette D", "kind": "Utilitaire diesel · 1987 · traction avant", "from": "Citroën C15 D (1987)",
		"desc": "Increvable et sobre. Lente partout, mais elle arrive toujours.",
		"power": 60, "tank": 47.0, "mass": 970.0, "front_split": 1.0, "torque": 112.0, "torque_rpm": 2000.0, "power_rpm": 4600.0,
		"max_rpm": 4900.0, "idle": 820.0, "gears": [3.25, 1.85, 1.15, 0.80, 0.68], "final": 4.06,
		"front_weight": 0.58, "drag": 0.5, "area": 2.20, "grip": 0.94, "sound": "diesel", "price": 700, "dial_speed": 180.0,
		"paint": Color(0.74, 0.74, 0.71),
	},
}

## Ordre d'affichage dans l'atelier.
const SLOTS := ["engine", "air_filter", "exhaust", "turbo", "spark_plugs", "battery", "alternator",
	"radiator", "tires", "brakes", "suspension", "headlight_l", "headlight_r", "taillight_l", "taillight_r",
	"hood", "bumper_f", "bumper_r", "fender_l", "fender_r", "door_l", "door_r", "door_rl", "door_rr", "trunk", "spoiler"]
## Pièces de tôle peintes : chacune garde sa couleur et sa rouille.
const PANELS := ["hood", "bumper_f", "bumper_r", "fender_l", "fender_r", "door_l", "door_r", "door_rl", "door_rr", "trunk"]

## swap_only : la voiture ne peut pas rester sans cette pièce.
const PARTS := {
	"engine": {"name": "Moteur", "price": 600, "tool": "keys", "time": 6.0, "swap_only": true,
		"std": "d'origine", "sport": "préparé"},
	"air_filter": {"name": "Filtre à air", "price": 25, "tool": "", "time": 1.5,
		"std": "papier", "sport": "sport"},
	"exhaust": {"name": "Pot d'échappement", "price": 90, "tool": "keys", "time": 3.0,
		"std": "d'origine", "sport": "sport"},
	"turbo": {"name": "Turbo", "price": 450, "tool": "keys", "time": 5.0, "std": "petit turbo"},
	"spark_plugs": {"name": "Bougies", "price": 18, "tool": "plug_wrench", "time": 2.0,
		"std": "standard", "sport": "iridium"},
	"battery": {"name": "Batterie", "price": 60, "tool": "keys", "time": 2.0, "std": "45 Ah", "sport": "gel"},
	"alternator": {"name": "Alternateur", "price": 80, "tool": "keys", "time": 3.0, "std": "standard"},
	"radiator": {"name": "Radiateur", "price": 110, "tool": "keys", "time": 4.0,
		"std": "standard", "sport": "alu grand volume"},
	"tires": {"name": "Pneus (les 4)", "price": 200, "tool": "jack", "time": 6.0, "swap_only": true,
		"std": "route", "sport": "sport"},
	"brakes": {"name": "Freins", "price": 120, "tool": "jack", "time": 5.0, "swap_only": true,
		"std": "standard", "sport": "rainurés"},
	"suspension": {"name": "Amortisseurs", "price": 220, "tool": "jack", "time": 6.0, "swap_only": true,
		"std": "d'origine", "sport": "sport rabaissés"},
	"headlight_l": {"name": "Phare gauche", "price": 30, "tool": "screwdriver", "time": 1.5, "std": "d'origine"},
	"headlight_r": {"name": "Phare droit", "price": 30, "tool": "screwdriver", "time": 1.5, "std": "d'origine"},
	"hood": {"name": "Capot", "price": 70, "tool": "keys", "time": 2.0, "std": "d'origine"},
	"bumper_f": {"name": "Pare-chocs avant", "price": 50, "tool": "screwdriver", "time": 2.0, "std": "d'origine"},
	"bumper_r": {"name": "Pare-chocs arrière", "price": 50, "tool": "screwdriver", "time": 2.0, "std": "d'origine"},
	"fender_l": {"name": "Aile gauche", "price": 55, "tool": "keys", "time": 2.5, "std": "d'origine"},
	"fender_r": {"name": "Aile droite", "price": 55, "tool": "keys", "time": 2.5, "std": "d'origine"},
	"door_l": {"name": "Portière conducteur", "price": 95, "tool": "keys", "time": 3.0, "std": "d'origine"},
	"door_r": {"name": "Portière passager", "price": 95, "tool": "keys", "time": 3.0, "std": "d'origine"},
	"door_rl": {"name": "Portière arrière gauche", "price": 80, "tool": "keys", "time": 3.0, "std": "d'origine"},
	"door_rr": {"name": "Portière arrière droite", "price": 80, "tool": "keys", "time": 3.0, "std": "d'origine"},
	"trunk": {"name": "Hayon ou malle", "price": 85, "tool": "keys", "time": 2.5, "std": "d'origine"},
	"taillight_l": {"name": "Feu arrière gauche", "price": 24, "tool": "screwdriver", "time": 1.2, "std": "d'origine"},
	"taillight_r": {"name": "Feu arrière droit", "price": 24, "tool": "screwdriver", "time": 1.2, "std": "d'origine"},
	"spoiler": {"name": "Aileron", "price": 110, "tool": "screwdriver", "time": 2.0, "std": "de coffre"},
}

const TOOLS := {
	"keys": {"name": "Jeu de clés", "price": 20},
	"screwdriver": {"name": "Tournevis", "price": 8},
	"plug_wrench": {"name": "Clé à bougie", "price": 10},
	"jack": {"name": "Cric et chandelles", "price": 45},
}

const PAINT_COLORS := {
	"Rouge course": Color(0.55, 0.03, 0.02), "Bleu nuit": Color(0.02, 0.05, 0.18),
	"Bleu électrique": Color(0.02, 0.18, 0.62), "Vert anglais": Color(0.01, 0.12, 0.07),
	"Jaune citron": Color(0.85, 0.66, 0.02), "Orange": Color(0.80, 0.24, 0.01),
	"Blanc nacré": Color(0.80, 0.80, 0.78), "Gris métal": Color(0.25, 0.27, 0.29),
	"Noir profond": Color(0.012, 0.012, 0.014), "Violet": Color(0.18, 0.03, 0.30),
}
const RIM_COLORS := {
	"Alu": Color(0.62, 0.63, 0.66), "Noir": Color(0.03, 0.03, 0.035), "Or": Color(0.72, 0.52, 0.16),
	"Blanc": Color(0.82, 0.82, 0.82), "Bronze": Color(0.36, 0.22, 0.12),
}
const SEAT_COLORS := {
	"Gris d'origine": Color(0.10, 0.09, 0.09), "Cuir beige": Color(0.42, 0.30, 0.18),
	"Rouge baquet": Color(0.35, 0.02, 0.02), "Bleu": Color(0.03, 0.06, 0.22), "Noir": Color(0.015, 0.015, 0.015),
}
const FINISHES := {
	"verni": {"name": "Vernie", "gloss": 1.0, "flake": 0.05},
	"metal": {"name": "Métallisée", "gloss": 1.0, "flake": 0.55},
	"nacre": {"name": "Nacrée", "gloss": 1.0, "flake": 0.95},
	"satin": {"name": "Satinée", "gloss": 0.42, "flake": 0.25},
	"mat": {"name": "Mate", "gloss": 0.0, "flake": 0.0},
}
const STRIPES := {"Aucune": 0, "Deux bandes": 1, "Bande de bas de caisse": 2, "Bicolore": 3, "Bande décalée": 4, "Capot contrasté": 5}
const TINTS := {"Claires": 0.28, "Légèrement teintées": 0.5, "Teintées": 0.72, "Très sombres": 0.92}


func _init() -> void:
	for id in CARS:
		var c: Dictionary = CARS[id]
		var shape: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/cars/%s.json" % id))
		for key in shape:
			c[key] = shape[key]
		c["tire_width"] = float(shape["tire_width"]) * 1000.0
		c["nose_z"] = -float(shape["half_length"])
		c["box"] = Vector3(float(shape["width"]) - 0.06, float(shape["belt"]) - 0.27, float(shape["length"]) - 0.06)
		for key in ["eye", "steering", "engine"]:
			c[key + "_point"] = Vector3(shape[key][0], shape[key][1], shape[key][2])
		# les yeux à hauteur d'homme assis, sous le bandeau de pare-brise
		c["eye"] = Vector3(c["eye_point"].x, minf(c["eye_point"].y - 0.045, maxf(float(shape["height"]) - 0.215, 0.98)), c["eye_point"].z)
		c["headlight"] = Vector3(absf(shape["headlights"][0][0]), shape["headlights"][0][1], shape["headlights"][0][2])


## Emplacements de pièces présents sur un modèle (une trois portes n'a pas de portières arrière).
func car_slots(id: String) -> Array:
	var four: bool = int(CARS[id].get("doors", 2)) == 4
	return SLOTS.filter(func(s): return four or not (s in ["door_rl", "door_rr"]))


func part_label(part: Dictionary) -> String:
	var info: Dictionary = PARTS[part["type"]]
	var tier: String = info.get(part["tier"], "")
	return "%s %s" % [info["name"], tier]


func part_price(type: String, tier: String, cond: float) -> int:
	var base: float = PARTS[type]["price"]
	if tier == "sport":
		base *= 1.9
	return maxi(1, int(round(base * (0.2 + 0.8 * cond))))


func condition_word(cond: float) -> String:
	if cond >= 0.9:
		return "neuf"
	if cond >= 0.65:
		return "bon"
	if cond >= 0.4:
		return "usé"
	if cond >= 0.15:
		return "très usé"
	return "HS"
