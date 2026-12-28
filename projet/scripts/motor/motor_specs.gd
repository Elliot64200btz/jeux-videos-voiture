extends RefCounted
## Fiches de vrais moteurs : cotes, puissance et couple annoncés à l'époque. Ni marque ni logo, seulement leur nom de code.
## ve et rc (remplissage, étranglement) sont calés par tests/_cale_moteurs.gd pour retomber sur ces chiffres.
##
## layout : L en ligne, H à plat, V en V (angle), R à rotors. valves : soupapes par cylindre. cams : arbres à cames par rangée (0 : dans le bloc).
## bore, stroke, rod (bielle), pitch (entraxe) en mm. ch, nm : [valeur, régime]. red : rupteur. boost : pression du turbo, en bars.
## air : atmo, turbo, biturbo (deux petits en parallèle) ou sequentiel (l'un après l'autre). hold : couple que supporte le bas moteur d'origine, en Nm.
## recent : arbres à cames déphasables (il respire bien dès le bas) et essence injectée dans le cylindre (elle le refroidit : moins de cliquetis).
## lobes : régime où des cames plus pointues prennent le relais (0 : jamais). mass : kilos, moteur habillé. price : d'occasion, complet.

const ENGINES := {
	# --- Quatre cylindres en ligne ---
	"e7f": {"code": "E7F", "say": "1.2 essence", "year": 1990, "layout": "L4", "bore": 75.8, "stroke": 64.9, "rod": 128.0, "pitch": 83.0,
		"cr": 9.2, "valves": 2, "cams": 1, "ch": [60.0, 6000.0], "nm": [90.0, 3500.0], "red": 6300.0, "idle": 850.0, "hold": 150.0, "ron": 95.0,
		"mass": 95.0, "block": "fonte", "drive": "courroie", "price": 250, "ve": 0.828, "rc": 7770.0, "tn": 3920.0,
		"tale": "Le petit moteur des citadines françaises. Simple, léger, économe : parfait pour apprendre, tout y est facile d'accès."},
	"xu9j2": {"code": "XU9J2", "say": "1.9 essence", "year": 1987, "layout": "L4", "bore": 83.0, "stroke": 88.0, "rod": 143.0, "pitch": 89.0,
		"cr": 9.3, "valves": 2, "cams": 1, "ch": [120.0, 6000.0], "nm": [153.0, 4500.0], "red": 6400.0, "idle": 800.0, "hold": 240.0, "ron": 95.0,
		"mass": 118.0, "block": "alu", "drive": "courroie", "price": 380, "ve": 0.911, "rc": 6470.0, "tn": 5820.0,
		"tale": "Bloc en aluminium et longue course : du couple dès le bas, comme on l'aimait dans les berlines françaises."},
	"xu9ja": {"code": "XU9JA", "say": "1.9 essence", "year": 1986, "layout": "L4", "bore": 83.0, "stroke": 88.0, "rod": 143.0, "pitch": 89.0,
		"cr": 9.6, "valves": 2, "cams": 1, "ch": [130.0, 6000.0], "nm": [164.0, 4750.0], "red": 6700.0, "idle": 850.0, "hold": 250.0, "ron": 95.0,
		"mass": 118.0, "block": "alu", "drive": "courroie", "price": 520, "ve": 0.965, "rc": 6340.0, "tn": 6010.0,
		"tale": "La version sportive du même bloc : grosses soupapes et arbre à cames pointu. Un caractère de petite teigne."},
	"ea827": {"code": "1.8 8V (EV)", "say": "1.8 essence", "year": 1984, "layout": "L4", "bore": 81.0, "stroke": 86.4, "rod": 144.0, "pitch": 88.0,
		"cr": 10.0, "valves": 2, "cams": 1, "ch": [112.0, 5500.0], "nm": [155.0, 3100.0], "red": 6200.0, "idle": 850.0, "hold": 270.0, "ron": 95.0,
		"mass": 122.0, "block": "fonte", "drive": "courroie", "price": 420, "ve": 0.934, "rc": 6270.0, "tn": 4680.0,
		"tale": "Un bloc allemand increvable, construit à des millions d'exemplaires. Il pardonne presque tout."},
	"c1j": {"code": "C1J", "say": "1.4 turbo", "year": 1985, "layout": "L4", "bore": 76.0, "stroke": 77.0, "rod": 128.0, "pitch": 85.0,
		"cr": 7.9, "valves": 2, "cams": 0, "ch": [120.0, 5750.0], "nm": [165.0, 3750.0], "red": 6800.0, "idle": 900.0, "boost": 0.75, "air": "turbo",
		"hold": 230.0, "ron": 95.0, "mass": 118.0, "block": "fonte", "drive": "chaine", "feed": "carbu", "price": 650, "ve": 0.886, "rc": 6430.0, "tn": 5100.0, "fade": 0.93,
		"tale": "Un vieux bloc en fonte des années 60, culbuté, réveillé par un turbo et un carburateur soufflé. Brutal et attachant."},
	"ca18det": {"code": "CA18DET", "say": "1.8 turbo 16 soupapes", "year": 1987, "layout": "L4", "bore": 83.0, "stroke": 83.6, "rod": 133.0, "pitch": 92.0,
		"cr": 8.5, "valves": 4, "cams": 2, "ch": [169.0, 6400.0], "nm": [224.0, 4000.0], "red": 7000.0, "idle": 900.0, "boost": 0.5, "air": "turbo",
		"hold": 340.0, "ron": 95.0, "mass": 142.0, "block": "fonte", "drive": "courroie", "price": 900, "ve": 1.003, "rc": 7270.0, "tn": 5350.0, "fade": 0.89,
		"tale": "Bloc en fonte et huit conduits d'admission. Moins connu que son remplaçant, mais il adore monter dans les tours."},
	"sr20det": {"code": "SR20DET", "say": "2.0 turbo 16 soupapes", "year": 1989, "layout": "L4", "bore": 86.0, "stroke": 86.0, "rod": 136.3, "pitch": 96.0,
		"cr": 8.5, "valves": 4, "cams": 2, "ch": [205.0, 6000.0], "nm": [274.0, 4000.0], "red": 7400.0, "idle": 850.0, "boost": 0.5, "air": "turbo",
		"hold": 460.0, "ron": 98.0, "mass": 155.0, "block": "alu", "drive": "chaine", "price": 1700, "ve": 1.096, "rc": 6620.0, "tn": 5290.0, "fade": 0.99,
		"tale": "Le chouchou du drift. Tout en aluminium, coupleux et facile à préparer. Ses culbuteurs n'aiment pas les sur-régimes."},
	"4g63t": {"code": "4G63T", "say": "2.0 turbo 16 soupapes", "year": 1987, "layout": "L4", "bore": 85.0, "stroke": 88.0, "rod": 150.0, "pitch": 93.0,
		"cr": 8.8, "valves": 4, "cams": 2, "ch": [280.0, 6500.0], "nm": [373.0, 3000.0], "red": 7600.0, "idle": 850.0, "boost": 1.1, "air": "turbo",
		"hold": 560.0, "ron": 98.0, "mass": 168.0, "block": "fonte", "drive": "courroie", "price": 2600, "ve": 1.230, "rc": 6090.0, "tn": 4380.0, "fade": 0.98,
		"tale": "Un bloc de rallye. Sa fonte épaisse supporte des pressions folles : c'est le quatre cylindres des grosses puissances."},
	"b18c": {"code": "B18C", "say": "1.8 atmosphérique", "year": 1995, "layout": "L4", "bore": 81.0, "stroke": 87.2, "rod": 137.9, "pitch": 90.0,
		"cr": 11.1, "valves": 4, "cams": 2, "ch": [200.0, 8000.0], "nm": [186.0, 6200.0], "red": 8700.0, "idle": 850.0, "hold": 270.0, "ron": 98.0,
		"lobes": 5700.0, "mass": 142.0, "block": "alu", "drive": "courroie", "price": 2300, "ve": 1.152, "rc": 8820.0, "tn": 9080.0,
		"tale": "Plus de 110 chevaux par litre sans turbo. Au-dessus de 5 700 tours, d'autres cames prennent le relais et il hurle."},
	"k20a": {"code": "K20A", "say": "2.0 atmosphérique", "year": 2001, "layout": "L4", "bore": 86.0, "stroke": 86.0, "rod": 139.0, "pitch": 94.0,
		"cr": 11.5, "valves": 4, "cams": 2, "ch": [220.0, 8000.0], "nm": [206.0, 7000.0], "red": 8600.0, "idle": 850.0, "hold": 370.0, "ron": 98.0,
		"lobes": 5800.0, "mass": 138.0, "block": "alu", "drive": "chaine", "price": 2900, "ve": 1.157, "rc": 8400.0, "tn": 9750.0,
		"tale": "Le successeur moderne : chaîne, admission à calage variable, conduits énormes. Une merveille pour rester sans turbo."},
	"f20c": {"code": "F20C", "say": "2.0 atmosphérique", "year": 1999, "layout": "L4", "bore": 87.0, "stroke": 84.0, "rod": 153.0, "pitch": 94.0,
		"cr": 11.7, "valves": 4, "cams": 2, "ch": [250.0, 8300.0], "nm": [218.0, 7500.0], "red": 9000.0, "idle": 850.0, "hold": 370.0, "ron": 98.0,
		"lobes": 6000.0, "mass": 148.0, "block": "alu", "drive": "chaine", "price": 3600, "ve": 1.226, "rc": 9070.0, "tn": 10580.0,
		"tale": "Neuf mille tours en série, 125 chevaux par litre : longtemps le record du monde des moteurs sans turbo."},
	"bp": {"code": "BP-4W", "say": "1.8 essence 16 soupapes", "year": 1998, "layout": "L4", "bore": 83.0, "stroke": 85.0, "rod": 133.0, "pitch": 91.0,
		"cr": 9.5, "valves": 4, "cams": 2, "ch": [140.0, 6500.0], "nm": [162.0, 4500.0], "red": 7000.0, "idle": 850.0, "hold": 270.0, "ron": 95.0,
		"mass": 140.0, "block": "fonte", "drive": "courroie", "price": 800, "ve": 0.990, "rc": 7190.0, "tn": 6300.0,
		"tale": "Le cœur des petits roadsters. Bloc solide, bielles fragiles : elles plient dès qu'on lui met un turbo."},
	"4age": {"code": "4A-GE", "say": "1.6 essence 16 soupapes", "year": 1983, "layout": "L4", "bore": 81.0, "stroke": 77.0, "rod": 122.0, "pitch": 88.0,
		"cr": 9.4, "valves": 4, "cams": 2, "ch": [124.0, 6600.0], "nm": [145.0, 5200.0], "red": 7600.0, "idle": 850.0, "hold": 220.0, "ron": 95.0,
		"mass": 123.0, "block": "fonte", "drive": "courroie", "price": 1100, "ve": 1.000, "rc": 7630.0, "tn": 5470.0,
		"tale": "Le petit double arbre des cols japonais. Avec quatre papillons, il chante comme une voiture de course."},
	"831": {"code": "831 D5", "say": "2.0 turbo 16 soupapes", "year": 1989, "layout": "L4", "bore": 84.0, "stroke": 90.0, "rod": 145.0, "pitch": 91.0,
		"cr": 8.0, "valves": 4, "cams": 2, "ch": [200.0, 5500.0], "nm": [298.0, 3000.0], "red": 6500.0, "idle": 850.0, "boost": 1.0, "air": "turbo",
		"hold": 480.0, "ron": 95.0, "mass": 160.0, "block": "fonte", "drive": "courroie", "price": 2400, "ve": 1.077, "rc": 6140.0, "tn": 4320.0, "fade": 0.74,
		"tale": "Un bloc italien à double arbre, six fois champion du monde des rallyes. Il pousse fort et tôt."},
	"h5ht": {"code": "H5Ht", "say": "1.3 turbo 16 soupapes", "year": 2018, "layout": "L4", "bore": 72.2, "stroke": 81.4, "rod": 129.0, "pitch": 80.0,
		"cr": 10.6, "valves": 4, "cams": 2, "ch": [140.0, 5000.0], "nm": [260.0, 1750.0], "red": 6300.0, "idle": 800.0, "boost": 1.5, "air": "turbo",
		"hold": 380.0, "ron": 95.0, "mass": 105.0, "block": "alu", "recent": true, "drive": "chaine", "price": 2200, "ve": 1.148, "rc": 6100.0, "tn": 2880.0, "fade": 0.93,
		"tale": "Un petit bloc d'aujourd'hui : injection directe et turbo minuscule. Il pousse dès 1 700 tours comme un deux litres d'autrefois."},
	# --- Trois cylindres en ligne ---
	"g16e": {"code": "G16E-GTS", "say": "1.6 turbo, trois cylindres", "year": 2020, "layout": "L3", "bore": 87.5, "stroke": 89.7, "rod": 147.0, "pitch": 97.0,
		"cr": 10.5, "valves": 4, "cams": 2, "ch": [261.0, 6500.0], "nm": [360.0, 3000.0], "red": 7200.0, "idle": 900.0, "boost": 1.8, "air": "turbo",
		"hold": 600.0, "ron": 98.0, "mass": 109.0, "block": "alu", "recent": true, "drive": "chaine", "price": 6900, "ve": 1.298, "rc": 9030.0, "tn": 3830.0, "fade": 0.62,
		"tale": "Trois cylindres et plus de 260 chevaux : à sa sortie, le trois cylindres de série le plus puissant du monde. Né pour les rallyes."},
	# --- À plat ---
	"fa24": {"code": "FA24D", "say": "2.4 atmosphérique, quatre cylindres à plat", "year": 2021, "layout": "H4", "bore": 94.0, "stroke": 86.0, "rod": 129.0, "pitch": 113.0,
		"cr": 12.5, "valves": 4, "cams": 2, "ch": [234.0, 7000.0], "nm": [250.0, 3700.0], "red": 7500.0, "idle": 750.0, "hold": 400.0, "ron": 98.0,
		"mass": 155.0, "block": "alu", "recent": true, "drive": "chaine", "price": 4200, "ve": 0.954, "rc": 9120.0, "tn": 7090.0,
		"tale": "Le quatre à plat d'aujourd'hui, sans turbo : très bas dans la voiture, il répond au doigt et à l'œil et grimpe jusqu'à 7 500 tours."},
	"ej20": {"code": "EJ20G", "say": "2.0 turbo, quatre cylindres à plat", "year": 1992, "layout": "H4", "bore": 92.0, "stroke": 75.0, "rod": 130.5, "pitch": 113.0,
		"cr": 8.0, "valves": 4, "cams": 2, "ch": [218.0, 5600.0], "nm": [290.0, 4000.0], "red": 7000.0, "idle": 850.0, "boost": 0.8, "air": "turbo",
		"hold": 430.0, "ron": 95.0, "mass": 158.0, "block": "alu", "drive": "courroie", "price": 1900, "ve": 1.071, "rc": 5920.0, "tn": 5270.0,
		"tale": "Quatre cylindres couchés, face à face. Le poids est très bas, et ses collecteurs inégaux lui donnent ce grondement unique."},
	# --- Rotors ---
	"13b": {"code": "13B-REW", "say": "deux rotors, biturbo", "year": 1991, "layout": "R2", "bore": 105.0, "stroke": 15.0, "rod": 0.0, "pitch": 130.0,
		"cr": 9.0, "valves": 0, "cams": 0, "ch": [255.0, 6500.0], "nm": [294.0, 5000.0], "red": 8000.0, "idle": 800.0, "boost": 0.7, "air": "sequentiel",
		"hold": 520.0, "ron": 98.0, "mass": 165.0, "block": "alu", "drive": "pignons", "price": 3400, "ve": 0.992, "rc": 6870.0, "tn": 6420.0, "fade": 1.04,
		"tale": "Pas de pistons : deux triangles qui tournent. Minuscule, il prend des tours sans vibrer, mais le cliquetis casse ses segments net."},
	"20b": {"code": "20B-REW", "say": "trois rotors, biturbo", "year": 1990, "layout": "R3", "bore": 105.0, "stroke": 15.0, "rod": 0.0, "pitch": 130.0,
		"cr": 9.0, "valves": 0, "cams": 0, "ch": [280.0, 6500.0], "nm": [402.0, 3000.0], "red": 7500.0, "idle": 750.0, "boost": 0.7, "air": "sequentiel",
		"hold": 760.0, "ron": 98.0, "mass": 210.0, "block": "alu", "drive": "pignons", "price": 9500, "ve": 0.929, "rc": 7640.0, "tn": 5360.0, "fade": 0.55,
		"tale": "Le seul trois rotors jamais vendu dans une voiture de série. Rare, cher, et un hurlement qu'on n'oublie pas."},
	# --- Six cylindres en ligne ---
	"m20b25": {"code": "M20B25", "say": "2.5 essence, six cylindres", "year": 1985, "layout": "L6", "bore": 84.0, "stroke": 75.0, "rod": 135.0, "pitch": 91.0,
		"cr": 9.7, "valves": 2, "cams": 1, "ch": [171.0, 5800.0], "nm": [226.0, 4000.0], "red": 6500.0, "idle": 800.0, "hold": 390.0, "ron": 95.0,
		"mass": 158.0, "block": "fonte", "drive": "courroie", "price": 850, "ve": 0.971, "rc": 6270.0, "tn": 5060.0,
		"tale": "Le petit six en ligne allemand : douze soupapes, une douceur de velours et un bruit de soie qu'on déchire."},
	"2jz": {"code": "2JZ-GTE", "say": "3.0 biturbo, six cylindres", "year": 1991, "layout": "L6", "bore": 86.0, "stroke": 86.0, "rod": 142.0, "pitch": 96.5,
		"cr": 8.5, "valves": 4, "cams": 2, "ch": [330.0, 5600.0], "nm": [440.0, 4800.0], "red": 6800.0, "idle": 800.0, "boost": 0.8, "air": "sequentiel",
		"hold": 900.0, "ron": 98.0, "mass": 230.0, "block": "fonte", "drive": "courroie", "price": 5200, "ve": 1.044, "rc": 6590.0, "tn": 4480.0, "fade": 1.05,
		"tale": "La légende. Son bas moteur d'origine supporte plus du double de sa puissance : ailleurs, tout aurait déjà cassé."},
	"rb26": {"code": "RB26DETT", "say": "2.6 biturbo, six cylindres", "year": 1989, "layout": "L6", "bore": 86.0, "stroke": 73.7, "rod": 121.5, "pitch": 96.5,
		"cr": 8.5, "valves": 4, "cams": 2, "ch": [325.0, 6800.0], "nm": [392.0, 4400.0], "red": 7900.0, "idle": 900.0, "boost": 0.9, "air": "biturbo",
		"hold": 620.0, "ron": 98.0, "mass": 255.0, "block": "fonte", "drive": "courroie", "price": 7500, "ve": 1.010, "rc": 7580.0, "tn": 5450.0, "fade": 0.92,
		"tale": "Né pour la course : un papillon par cylindre et deux turbos. Point faible connu : sa pompe à huile, à haut régime."},
	# --- En V ---
	"vg30": {"code": "VG30DETT", "say": "3.0 biturbo, V6", "year": 1989, "layout": "V6", "angle": 60.0, "bore": 87.0, "stroke": 83.0, "rod": 154.1, "pitch": 108.0,
		"cr": 8.5, "valves": 4, "cams": 2, "ch": [280.0, 6400.0], "nm": [388.0, 3600.0], "red": 7000.0, "idle": 750.0, "boost": 0.65, "air": "biturbo",
		"hold": 640.0, "ron": 98.0, "mass": 235.0, "block": "fonte", "drive": "courroie", "price": 2800, "ve": 0.966, "rc": 7580.0, "tn": 4850.0, "fade": 0.87,
		"tale": "Un V6 biturbo tassé dans son capot : chaque turbo a sa rangée de cylindres. Costaud, mais il faut des doigts fins."},
	"vq35": {"code": "VQ35DE", "say": "3.5 atmosphérique, V6", "year": 2002, "layout": "V6", "angle": 60.0, "bore": 95.5, "stroke": 81.4, "rod": 144.2, "pitch": 108.0,
		"cr": 10.3, "valves": 4, "cams": 2, "ch": [280.0, 6200.0], "nm": [363.0, 4800.0], "red": 6600.0, "idle": 700.0, "hold": 500.0, "ron": 98.0,
		"mass": 170.0, "block": "alu", "drive": "chaine", "price": 1900, "ve": 1.097, "rc": 6000.0, "tn": 5600.0,
		"tale": "Gros V6 sans turbo : du couple partout et un son rauque. Ses bielles d'origine n'aiment pas la suralimentation."},
	"c30a": {"code": "C30A", "say": "3.0 atmosphérique, V6", "year": 1990, "layout": "V6", "angle": 90.0, "bore": 90.0, "stroke": 78.0, "rod": 152.0, "pitch": 100.0,
		"cr": 10.2, "valves": 4, "cams": 2, "ch": [280.0, 7300.0], "nm": [294.0, 5400.0], "red": 8000.0, "idle": 750.0, "hold": 460.0, "ron": 98.0,
		"lobes": 5800.0, "mass": 190.0, "block": "alu", "drive": "courroie", "price": 6800, "ve": 1.152, "rc": 7000.0, "tn": 9300.0,
		"tale": "Bielles en titane d'origine et 8 000 tours : un V6 de supercar, avec la fiabilité d'une voiture de tous les jours."},
	"1uz": {"code": "1UZ-FE", "say": "4.0 atmosphérique, V8", "year": 1989, "layout": "V8", "angle": 90.0, "bore": 87.5, "stroke": 82.5, "rod": 146.0, "pitch": 105.5,
		"cr": 10.0, "valves": 4, "cams": 2, "ch": [260.0, 5400.0], "nm": [353.0, 4600.0], "red": 6300.0, "idle": 700.0, "hold": 580.0, "ron": 95.0,
		"mass": 190.0, "block": "alu", "drive": "courroie", "price": 1600, "ve": 0.983, "rc": 5610.0, "tn": 5900.0,
		"tale": "Dessiné pour le silence d'une limousine, adopté par les drifteurs : léger, doux, et bien moins cher qu'on ne croit."},
	"1lr": {"code": "1LR-GUE", "say": "4.8 atmosphérique, V10", "year": 2010, "layout": "V10", "angle": 72.0, "bore": 88.0, "stroke": 79.0, "rod": 140.0, "pitch": 98.0,
		"cr": 12.0, "valves": 4, "cams": 2, "ch": [560.0, 8700.0], "nm": [480.0, 6800.0], "red": 9500.0, "idle": 850.0, "hold": 680.0, "ron": 98.0,
		"mass": 215.0, "block": "alu", "drive": "chaine", "sump": "sec", "price": 48000, "ve": 1.124, "rc": 9140.0, "tn": 10890.0,
		"tale": "Dix papillons, bielles en titane, 9 500 tours. Il passe du ralenti au rupteur en moins d'une seconde : l'aiguille ne suivait pas."},
	"1gz": {"code": "1GZ-FE", "say": "5.0 atmosphérique, V12", "year": 1997, "layout": "V12", "angle": 60.0, "bore": 81.0, "stroke": 80.8, "rod": 140.0, "pitch": 96.5,
		"cr": 10.5, "valves": 4, "cams": 2, "ch": [280.0, 5200.0], "nm": [481.0, 4000.0], "red": 6000.0, "idle": 600.0, "hold": 900.0, "ron": 95.0,
		"mass": 265.0, "block": "alu", "drive": "chaine", "price": 8500, "ve": 0.981, "rc": 5650.0, "tn": 3430.0,
		"tale": "Le seul V12 japonais de série, fait pour les limousines officielles. Bridé d'origine : il cache un trésor."},
	# --- Diesels ---
	"xud7": {"code": "XUD7", "say": "1.8 diesel", "year": 1982, "fuel": "diesel", "layout": "L4", "bore": 80.0, "stroke": 88.0, "rod": 145.0, "pitch": 89.0,
		"cr": 23.0, "valves": 2, "cams": 1, "ch": [60.0, 4600.0], "nm": [112.0, 2000.0], "red": 4900.0, "idle": 820.0, "hold": 230.0, "ron": 0.0,
		"mass": 145.0, "block": "fonte", "drive": "courroie", "feed": "prechambre", "price": 300, "ve": 0.844, "rc": 6210.0, "tn": 3220.0, "fade": 0.90, "mg": [25.0, 24.1],
		"tale": "Le diesel des fourgonnettes. Lent, bruyant, immortel : il fait 500 000 km si on change son huile."},
	"tdi": {"code": "AFN", "say": "1.9 turbo diesel", "year": 1996, "fuel": "diesel", "layout": "L4", "bore": 79.5, "stroke": 95.5, "rod": 144.0, "pitch": 88.0,
		"cr": 19.5, "valves": 2, "cams": 1, "ch": [110.0, 4150.0], "nm": [235.0, 1900.0], "red": 5000.0, "idle": 850.0, "boost": 0.95, "air": "turbo",
		"hold": 410.0, "ron": 0.0, "mass": 158.0, "block": "fonte", "drive": "courroie", "feed": "directe", "price": 700, "ve": 0.880, "rc": 5600.0, "tn": 2910.0, "fade": 0.90, "mg": [39.9, 33.0],
		"tale": "Il a rendu le diesel sportif : injection directe et turbo à géométrie variable. Le couple d'un gros moteur, la soif d'un petit."},
	"dw10": {"code": "DW10", "say": "2.0 turbo diesel", "year": 1999, "fuel": "diesel", "layout": "L4", "bore": 85.0, "stroke": 88.0, "rod": 145.0, "pitch": 92.0,
		"cr": 17.6, "valves": 2, "cams": 1, "ch": [110.0, 4000.0], "nm": [250.0, 1750.0], "red": 5000.0, "idle": 800.0, "boost": 1.05, "air": "turbo",
		"hold": 440.0, "ron": 0.0, "mass": 162.0, "block": "fonte", "drive": "courroie", "feed": "rampe", "price": 750, "ve": 0.880, "rc": 5400.0, "tn": 2800.0, "fade": 0.90, "mg": [42.7, 34.9],
		"tale": "Le diesel français à rampe commune : une seule réserve de gazole à 1 350 bars pour les quatre injecteurs. Souple et discret."},
	"ee20": {"code": "EE20", "say": "2.0 turbo diesel à plat", "year": 2008, "fuel": "diesel", "layout": "H4", "bore": 86.0, "stroke": 86.0, "rod": 134.0, "pitch": 99.0,
		"cr": 16.3, "valves": 4, "cams": 2, "ch": [150.0, 3600.0], "nm": [350.0, 1800.0], "red": 4700.0, "idle": 800.0, "boost": 1.6, "air": "turbo",
		"hold": 470.0, "ron": 0.0, "mass": 178.0, "block": "alu", "drive": "chaine", "feed": "rampe", "price": 900, "ve": 0.873, "rc": 4860.0, "tn": 2520.0, "fade": 0.90, "mg": [62.4, 51.3],
		"tale": "Le seul diesel à plat vendu dans une voiture. Une belle idée, un point faible : son vilebrequin."},
	"om606": {"code": "OM606", "say": "3.0 turbo diesel, six cylindres", "year": 1995, "fuel": "diesel", "layout": "L6", "bore": 87.0, "stroke": 84.0, "rod": 149.0, "pitch": 97.0,
		"cr": 22.0, "valves": 4, "cams": 2, "ch": [177.0, 4400.0], "nm": [330.0, 1600.0], "red": 5100.0, "idle": 650.0, "boost": 0.85, "air": "turbo",
		"hold": 880.0, "ron": 0.0, "mass": 225.0, "block": "fonte", "drive": "chaine", "feed": "prechambre", "price": 1500, "ve": 0.893, "rc": 5940.0, "tn": 3080.0, "fade": 0.90, "mg": [43.3, 42.4],
		"tale": "Le diesel des drifteurs du nord. Pompe agrandie et gros turbo : il triple sa puissance dans un nuage noir."},
	"1hd": {"code": "1HD-FTE", "say": "4.2 turbo diesel, six cylindres", "year": 1998, "fuel": "diesel", "layout": "L6", "bore": 94.0, "stroke": 100.0, "rod": 162.5, "pitch": 112.0,
		"cr": 18.8, "valves": 4, "cams": 1, "ch": [204.0, 3400.0], "nm": [430.0, 1400.0], "red": 4200.0, "idle": 600.0, "boost": 0.85, "air": "turbo",
		"hold": 1100.0, "ron": 0.0, "mass": 340.0, "block": "fonte", "drive": "courroie", "feed": "directe", "price": 3200, "ve": 0.880, "rc": 4590.0, "tn": 2380.0, "fade": 0.90, "mg": [47.9, 49.5],
		"tale": "Le six cylindres des grands 4x4. Lourd comme un camion, coupleux comme un tracteur, fait pour durer un million de kilomètres."},
}

## Moteur d'origine de chaque voiture du jeu.
const OF_CAR := {"citadine": "e7f", "berline": "xu9j2", "coupe": "ca18det", "griffe": "xu9ja", "kompakt": "ea827", "sechs": "m20b25", "tsubame": "bp",
	"rallye": "ej20", "kaze": "2jz", "levant": "4age", "moineau": "c1j", "tempesta": "831", "zenith": "rb26", "fourgon": "xud7",
	"pivert": "h5ht", "raiju": "g16e", "levant2": "fa24"}

## Ordre d'allumage, cylindres numérés depuis 1.
const ORDER := {"L3": [1, 2, 3], "L4": [1, 3, 4, 2], "H4": [1, 3, 2, 4], "L6": [1, 5, 3, 6, 2, 4], "V6": [1, 2, 3, 4, 5, 6], "V8": [1, 8, 4, 3, 6, 5, 7, 2],
	"V10": [1, 6, 5, 10, 2, 7, 3, 8, 4, 9], "V12": [1, 4, 9, 8, 5, 2, 11, 10, 3, 6, 7, 12], "R2": [1, 2], "R3": [1, 2, 3]}
const FAMILY := {"L3": "3 cylindres en ligne", "L4": "4 cylindres en ligne", "H4": "4 cylindres à plat", "L6": "6 cylindres en ligne", "V6": "V6", "V8": "V8", "V10": "V10", "V12": "V12",
	"R2": "2 rotors", "R3": "3 rotors"}


static func spec(code: String) -> Dictionary:
	return ENGINES[code]


static func rotary(s: Dictionary) -> bool:
	return str(s["layout"]).begins_with("R")


static func diesel(s: Dictionary) -> bool:
	return s.get("fuel", "essence") == "diesel"


## Nombre de cylindres, ou de rotors.
static func count(s: Dictionary) -> int:
	return int(str(s["layout"]).substr(1))


## Cylindrée en cm³. Un rotor balaie 654 cm³ à chaque tour de l'arbre : autant qu'un quatre temps deux fois plus gros.
static func size(s: Dictionary, bore_add := 0.0, stroke_add := 0.0) -> float:
	if rotary(s):
		return 654.0 * count(s)
	var b: float = float(s["bore"]) + bore_add
	return PI * 0.25 * b * b * (float(s["stroke"]) + stroke_add) * count(s) / 1000.0
