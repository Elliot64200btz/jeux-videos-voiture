extends RefCounted
## Les emplacements d'un moteur et les pièces qu'on peut y monter.
## after : ce qui doit déjà être en place. vital : sans elle, il ne démarre pas. nm : couple de serrage. gap : jeu à régler au montage.
## Effets (fx) : un nombre multiplie la valeur du moteur ; une clé finissant par « + » s'y ajoute. Prix pour un quatre cylindres courant.

const GROUPS := ["Bas moteur", "Haut moteur", "Air", "Essence et étincelle", "Échappement", "Autour"]

const SLOTS := {
	"bloc": {"name": "Bloc", "group": "Bas moteur", "after": [], "vital": true, "time": 5.0,
		"help": "La grande pièce qui tient tout : les cylindres y sont creusés, et le reste se visse dessus.",
		"options": {"origine": {"name": "D'origine", "price": 380},
			"realese": {"name": "Réalésé de 1 mm", "price": 520, "fx": {"bore+": 1.0, "hold_block": 0.94}, "say": "Cylindres un peu plus larges : un peu plus d'air à chaque tour."},
			"chemise": {"name": "Chemisé en acier", "price": 1500, "fx": {"hold_block": 2.3}, "say": "Des chemises en acier épais, pour les très grosses pressions."}}},
	"coussinets": {"name": "Coussinets", "group": "Bas moteur", "after": ["bloc"], "vital": true, "time": 1.5, "gap": "coussinets",
		"help": "Des demi-lunes de métal tendre. Le vilebrequin tourne dessus, porté par un film d'huile plus fin qu'un cheveu.",
		"options": {"origine": {"name": "D'origine", "price": 45},
			"trimetal": {"name": "Trimétal renforcés", "price": 95, "fx": {"hold_bearings": 1.8, "rev_oil": 1.08}},
			"course": {"name": "Course, revêtus", "price": 220, "fx": {"hold_bearings": 2.8, "rev_oil": 1.16, "fric": 0.985}}}},
	"vilebrequin": {"name": "Vilebrequin", "group": "Bas moteur", "after": ["coussinets"], "vital": true, "time": 4.0, "nm": 65,
		"help": "Il transforme le va-et-vient des pistons en rotation. C'est lui qui fait tourner les roues.",
		"options": {"origine": {"name": "D'origine", "price": 260},
			"equilibre": {"name": "Équilibré et allégé", "price": 390, "fx": {"rev_crank": 1.10, "inertia": 0.90, "fric": 0.985}, "say": "Moins de vibrations : il supporte mieux les hauts régimes."},
			"long": {"name": "Forgé, course longue", "price": 1500, "fx": {"stroke": 1.09, "hold_crank": 1.9, "rev_crank": 1.02}, "say": "Les pistons descendent plus bas : plus de cylindrée, donc plus de couple partout."},
			"masse": {"name": "Taillé dans la masse", "price": 2700, "fx": {"hold_crank": 2.8, "rev_crank": 1.20, "inertia": 0.88, "fric": 0.98}}}},
	"bielles": {"name": "Bielles", "group": "Bas moteur", "after": ["vilebrequin"], "vital": true, "time": 3.5, "nm": 48,
		"help": "Elles relient chaque piston au vilebrequin. À haut régime, elles sont tirées comme un élastique : c'est souvent elles qui cassent.",
		"options": {"origine": {"name": "D'origine", "price": 170},
			"forgees": {"name": "Acier forgé, profil en H", "price": 440, "fx": {"hold_rods": 2.3, "rev_rods": 1.15}},
			"titane": {"name": "Titane", "price": 1700, "fx": {"hold_rods": 2.1, "rev_rods": 1.28, "inertia": 0.95, "fric": 0.985}, "say": "Moitié moins lourdes : il prend ses tours plus vite et plus haut."}}},
	"pistons": {"name": "Pistons", "group": "Bas moteur", "after": ["bielles"], "vital": true, "time": 3.0, "gap": "pistons",
		"help": "Poussés par l'explosion, ils descendent et entraînent les bielles. Leur forme décide de la compression.",
		"options": {"origine": {"name": "D'origine", "price": 150},
			"forges_bas": {"name": "Forgés, basse compression", "price": 480, "fx": {"hold_pistons": 2.4, "cr+": -1.0, "egt_max+": 60.0}, "say": "Pour un gros turbo : moins de risque de cliquetis."},
			"forges": {"name": "Forgés, compression d'origine", "price": 480, "fx": {"hold_pistons": 2.4, "egt_max+": 60.0}},
			"forges_haut": {"name": "Forgés, haute compression", "price": 560, "fx": {"hold_pistons": 2.2, "cr+": 1.4, "egt_max+": 50.0}, "say": "Pour un moteur sans turbo : chaque goutte pousse plus fort, mais il faut de la bonne essence."}}},
	"segments": {"name": "Segments", "group": "Bas moteur", "after": ["pistons"], "vital": true, "time": 1.5, "gap": "segments",
		"help": "Des anneaux qui font l'étanchéité entre piston et cylindre. Usés, le moteur perd sa force et brûle de l'huile.",
		"options": {"origine": {"name": "D'origine", "price": 50},
			"nitrure": {"name": "Acier nitruré, fins", "price": 120, "fx": {"fric": 0.965, "seal": 1.008}}}},
	"pompe_huile": {"name": "Pompe à huile", "group": "Bas moteur", "after": ["vilebrequin"], "vital": true, "time": 2.0,
		"help": "Elle pousse l'huile partout. Si elle lâche, le moteur se soude en quelques secondes.",
		"options": {"origine": {"name": "D'origine", "price": 90},
			"renforcee": {"name": "Gros débit, pignons renforcés", "price": 230, "fx": {"rev_oil": 1.14, "hold_bearings": 1.12, "fric": 1.005}}}},
	"carter": {"name": "Carter d'huile", "group": "Bas moteur", "after": ["bielles", "pompe_huile"], "vital": true, "time": 2.0,
		"help": "La réserve d'huile, tout en bas. En virage serré, l'huile part sur le côté : les cloisons l'en empêchent.",
		"options": {"origine": {"name": "D'origine", "price": 60},
			"cloisonne": {"name": "Cloisonné", "price": 210, "fx": {"rev_oil": 1.04}},
			"sec": {"name": "Carter sec", "price": 1700, "fx": {"rev_oil": 1.12, "fric": 0.955}, "say": "L'huile va dans un réservoir à part : le vilebrequin ne la brasse plus."}}},
	"joint": {"name": "Joint de culasse", "group": "Haut moteur", "after": ["segments"], "vital": true, "time": 1.5,
		"help": "Il ferme les cylindres et sépare l'eau, l'huile et le feu. C'est la première victime de la surchauffe.",
		"options": {"origine": {"name": "D'origine", "price": 35},
			"acier": {"name": "Acier multi-feuilles", "price": 120, "fx": {"hold_gasket": 1.8}},
			"fin": {"name": "Acier, fin", "price": 130, "fx": {"hold_gasket": 1.65, "cr+": 0.5}, "say": "Plus mince : la compression monte un peu."},
			"epais": {"name": "Acier, épais", "price": 130, "fx": {"hold_gasket": 1.8, "cr+": -0.8}, "say": "Plus épais : la compression baisse, pour un turbo."}}},
	"culasse": {"name": "Culasse", "group": "Haut moteur", "after": ["joint"], "vital": true, "time": 4.0,
		"help": "Le couvercle des cylindres : l'air y entre et les gaz en sortent. Plus ses conduits sont larges et lisses, mieux il respire.",
		"options": {"origine": {"name": "D'origine", "price": 380},
			"polie": {"name": "Conduits polis", "price": 560, "fx": {"choke": 1.09, "ve": 1.012}},
			"course": {"name": "Course, grosses soupapes", "price": 1700, "fx": {"choke": 1.21, "ve": 1.025, "tune": 1.03}}}},
	"goujons": {"name": "Vis de culasse", "group": "Haut moteur", "after": ["culasse"], "vital": true, "time": 2.5, "nm": 90,
		"help": "Elles écrasent le joint. Trop peu serrées, il fuit ; trop, le filet s'arrache. On commence toujours par le milieu.",
		"options": {"origine": {"name": "D'origine, neuves", "price": 30},
			"goujons": {"name": "Goujons renforcés", "price": 150, "fx": {"hold_gasket": 1.4}}}},
	"soupapes": {"name": "Soupapes et ressorts", "group": "Haut moteur", "after": ["culasse"], "vital": true, "time": 3.0, "gap": "soupapes",
		"help": "Les portes du cylindre. Trop haut dans les tours, le ressort ne les referme plus à temps : elles peuvent toucher les pistons.",
		"options": {"origine": {"name": "D'origine", "price": 150},
			"ressorts": {"name": "Ressorts renforcés", "price": 260, "fx": {"float": 1.13, "fric": 1.006}},
			"titane": {"name": "Titane, doubles ressorts", "price": 850, "fx": {"float": 1.28, "fric": 1.004}}}},
	"cames": {"name": "Arbres à cames", "group": "Haut moteur", "after": ["soupapes"], "vital": true, "time": 3.0, "nm": 20,
		"help": "Ils ouvrent les soupapes. Plus ils les gardent ouvertes, plus il pousse en haut… et plus il boite au ralenti.",
		"options": {"origine": {"name": "D'origine", "price": 130},
			"c264": {"name": "Sport, 264°", "price": 290, "fx": {"cam+": 1.0, "tune": 1.05, "choke": 1.06, "ve": 1.012, "float": 0.985}},
			"c280": {"name": "Course, 280°", "price": 430, "fx": {"cam+": 2.0, "tune": 1.11, "choke": 1.12, "ve": 1.022, "float": 0.955}, "say": "Ralenti qui boite, force à partir du milieu du compte-tours."},
			"c300": {"name": "Extrême, 300°", "price": 640, "fx": {"cam+": 3.0, "tune": 1.18, "choke": 1.18, "ve": 1.03, "float": 0.92}, "say": "Invivable en ville. En haut, il hurle."}}},
	"distribution": {"name": "Distribution", "group": "Haut moteur", "after": ["cames", "pompe_huile"], "vital": true, "time": 3.0,
		"help": "La courroie ou la chaîne qui accorde vilebrequin et arbres à cames. Une dent de travers, et les soupapes tapent les pistons.",
		"options": {"origine": {"name": "D'origine, neuve", "price": 80},
			"reglable": {"name": "Renforcée, poulies réglables", "price": 270, "fx": {"adjust+": 1.0, "float": 1.01}, "say": "Permet de décaler les arbres à cames, degré par degré."}}},
	"cache": {"name": "Couvre-culasse", "group": "Haut moteur", "after": ["cames"], "time": 1.0,
		"help": "Il garde l'huile à l'intérieur. C'est aussi ce qu'on voit en ouvrant le capot : choisis sa couleur.",
		"options": {"origine": {"name": "D'origine", "price": 45},
			"poli": {"name": "Aluminium poli", "price": 110}, "carbone": {"name": "Carbone", "price": 340}}},
	"filtre": {"name": "Filtre à air", "group": "Air", "after": ["admission"], "time": 1.0,
		"help": "Il arrête la poussière. Un filtre plus ouvert laisse mieux passer l'air, et on entend le moteur aspirer.",
		"options": {"origine": {"name": "Boîte d'origine", "price": 25},
			"sport": {"name": "Coton, à l'air libre", "price": 60, "fx": {"filter": 0.42}},
			"cornets": {"name": "Cornets nus", "price": 95, "fx": {"filter": 0.12, "dust+": 1.0}, "say": "Rien ne freine l'air, ni la poussière : il s'use plus vite."}}},
	"admission": {"name": "Admission", "group": "Air", "after": ["culasse"], "vital": true, "time": 2.5,
		"help": "Les tubes et le papillon qui amènent l'air. Longs, ils donnent du couple en bas ; courts, de la puissance en haut.",
		"options": {"origine": {"name": "D'origine", "price": 150},
			"courte": {"name": "Conduits courts", "price": 330, "fx": {"tune": 1.06, "choke": 1.07}},
			"plenum": {"name": "Gros plénum", "price": 460, "fx": {"choke": 1.11, "tune": 1.03, "ic_dp": 0.8}, "say": "Une grande réserve d'air, idéale derrière un turbo."},
			"papillons": {"name": "Un papillon par cylindre", "price": 1400, "fx": {"choke": 1.13, "ve": 1.025, "tune": 1.03, "quick+": 1.0}, "say": "Réponse immédiate, et un bruit d'aspiration de course."}}},
	"turbo": {"name": "Turbo", "group": "Air", "after": ["collecteur"], "time": 3.0,
		"help": "Les gaz brûlés font tourner une turbine à plus de 100 000 tours : elle gave le moteur d'air. Plus il est gros, plus il pousse… et plus il se fait attendre.",
		"options": {"origine": {"name": "D'origine", "price": 420}}},
	"echangeur": {"name": "Échangeur", "group": "Air", "after": ["turbo"], "time": 2.0,
		"help": "Un radiateur pour l'air. En le comprimant, le turbo le chauffe ; plus frais, il est plus dense et cliquette moins.",
		"options": {"origine": {"name": "D'origine", "price": 120},
			"frontal": {"name": "Frontal, grand", "price": 290, "fx": {"ic+": 0.17, "ic_dp": 0.40}},
			"eau": {"name": "Air / eau", "price": 680, "fx": {"ic+": 0.27, "ic_dp": 0.30}}}},
	"decharge": {"name": "Soupapes de décharge", "group": "Air", "after": ["turbo"], "time": 1.0,
		"help": "L'une limite la pression du turbo, l'autre relâche l'air quand tu lèves le pied : c'est le « pschitt ».",
		"options": {"origine": {"name": "D'origine, silencieuses", "price": 60},
			"externe": {"name": "Grosses, à l'air libre", "price": 260, "fx": {"gate+": 4.0}, "say": "Le pschitt s'entend, et la pression n'a plus de limite que toi."},
			"sans": {"name": "Sans dump, à l'ancienne", "price": 120, "fx": {"gate+": 4.0, "flutter+": 1.0}, "say": "L'air repart en arrière et bat contre la turbine : « stututu ». Le turbo n'aime pas."}}},
	"injecteurs": {"name": "Injecteurs", "group": "Essence et étincelle", "after": ["admission"], "vital": true, "time": 1.5,
		"help": "Ils pulvérisent l'essence. Trop petits, le mélange devient pauvre en haut, il chauffe et les pistons fondent.",
		"options": {"origine": {"name": "D'origine", "price": 120},
			"x2": {"name": "Gros débit (× 2)", "price": 230, "fx": {"inj": 2.0}},
			"x4": {"name": "Très gros débit (× 4)", "price": 400, "fx": {"inj": 4.0}},
			"x7": {"name": "Course (× 7)", "price": 760, "fx": {"inj": 7.0}}}},
	"pompe": {"name": "Pompe à essence", "group": "Essence et étincelle", "after": ["injecteurs"], "vital": true, "time": 1.0,
		"help": "Elle envoie l'essence du réservoir aux injecteurs. De gros injecteurs sans pompe à la hauteur ne servent à rien.",
		"options": {"origine": {"name": "D'origine", "price": 90},
			"debit": {"name": "Haut débit", "price": 170, "fx": {"pump": 2.6}},
			"double": {"name": "Double pompe", "price": 430, "fx": {"pump": 7.0}}}},
	"allumage": {"name": "Bougies et bobines", "group": "Essence et étincelle", "after": ["cache"], "vital": true, "time": 1.0, "nm": 25,
		"help": "L'étincelle qui enflamme le mélange. Avec beaucoup de pression, le souffle l'éteint : il faut des bobines plus fortes.",
		"options": {"origine": {"name": "D'origine", "price": 25},
			"froides": {"name": "Bougies froides", "price": 65, "fx": {"calm+": 1.5, "spark_max+": 0.5}},
			"bobines": {"name": "Froides, bobines renforcées", "price": 280, "fx": {"calm+": 1.8, "spark_max+": 2.4}}}},
	"calculateur": {"name": "Calculateur", "group": "Essence et étincelle", "after": ["injecteurs"], "vital": true, "time": 1.0,
		"help": "Le cerveau : il dose l'essence et décide du moment de l'étincelle. Celui d'origine ne sait pas que tu as changé des pièces.",
		"options": {"origine": {"name": "D'origine", "price": 120},
			"puce": {"name": "Reprogrammé", "price": 240, "fx": {"brain+": 1.0, "blind": 0.35}, "say": "Tu peux corriger ses réglages, un peu."},
			"libre": {"name": "Programmable", "price": 980, "fx": {"brain+": 2.0, "blind": 0.0}, "say": "Tu règles tout, régime par régime : mélange, avance, pression, rupteur, départ."}}},
	"collecteur": {"name": "Collecteur d'échappement", "group": "Échappement", "after": ["culasse"], "vital": true, "time": 2.0,
		"help": "Il rassemble les gaz brûlés. Des tubes de même longueur les aident à sortir, et changent la voix du moteur.",
		"options": {"origine": {"name": "Fonte, d'origine", "price": 90},
			"souple": {"name": "Inox, étagé (couple)", "price": 270, "fx": {"header+": 0.022, "tune": 0.985, "spool": 0.95, "pinch": 0.92}},
			"direct": {"name": "Inox, direct (puissance)", "price": 340, "fx": {"header+": 0.030, "tune": 1.03, "choke": 1.04, "spool": 0.90, "pinch": 0.82}}}},
	"ligne": {"name": "Ligne d'échappement", "group": "Échappement", "after": ["collecteur"], "time": 1.5,
		"help": "Le tuyau jusqu'à l'arrière. Trop étroit, les gaz restent coincés et le moteur étouffe.",
		"options": {"origine": {"name": "D'origine", "price": 110},
			"inox63": {"name": "Inox, 63 mm", "price": 290, "fx": {"line": 0.36}},
			"inox76": {"name": "Inox, 76 mm", "price": 390, "fx": {"line": 0.17}}}},
	"silencieux": {"name": "Silencieux", "group": "Échappement", "after": ["ligne"], "time": 1.0,
		"help": "Il étouffe le bruit. Enlève-le : tu entendras chaque explosion… et les gendarmes aussi.",
		"options": {"origine": {"name": "D'origine", "price": 60},
			"sport": {"name": "Sport", "price": 140, "fx": {"muffle": 0.45}}}},
	"refroidissement": {"name": "Radiateur", "group": "Autour", "after": ["culasse"], "time": 2.0,
		"help": "Un tiers de l'énergie de l'essence part dans l'eau. Un moteur deux fois plus puissant chauffe deux fois plus.",
		"options": {"origine": {"name": "D'origine", "price": 110},
			"alu": {"name": "Aluminium, épais", "price": 250, "fx": {"cool": 1.8}},
			"course": {"name": "Course, avec radiateur d'huile", "price": 680, "fx": {"cool": 3.2, "rev_oil": 1.03}}}},
	"volant": {"name": "Volant et embrayage", "group": "Autour", "after": ["vilebrequin"], "vital": true, "time": 2.5, "nm": 85,
		"help": "Un lourd disque qui lisse les à-coups, et l'embrayage qui transmet la force. Allégé, le moteur monte plus vite dans les tours.",
		"options": {"origine": {"name": "D'origine", "price": 180, "say": "Il patine si le moteur devient beaucoup plus fort."},
			"allege": {"name": "Allégé, embrayage renforcé", "price": 360, "fx": {"inertia": 0.76, "grip": 1.9}},
			"course": {"name": "Course, bi-disque", "price": 920, "fx": {"inertia": 0.58, "grip": 3.6}}}},
	"poulies": {"name": "Poulies et accessoires", "group": "Autour", "after": ["distribution"], "time": 1.0,
		"help": "Elles entraînent l'alternateur et la pompe à eau. Sans elles, plus de courant, et il chauffe.",
		"options": {"origine": {"name": "D'origine", "price": 40},
			"allegees": {"name": "Allégées", "price": 150, "fx": {"fric": 0.985, "inertia": 0.97}}}},
}

## Turbos au choix : diamètre de la roue, débit maxi (kg/s), pression maxi (rapport), rendement, inertie, puissance qu'il peut nourrir.
const TURBOS := {
	"t40": {"name": "Petit, 40 mm", "flow": 0.180, "max": 2.5, "eta": 0.74, "lag": 0.28, "price": 380, "ch": 230},
	"t46": {"name": "Moyen, 46 mm", "flow": 0.255, "max": 2.8, "eta": 0.75, "lag": 0.40, "price": 560, "ch": 330},
	"t54": {"name": "Grand, 54 mm", "flow": 0.350, "max": 3.2, "eta": 0.76, "lag": 0.55, "price": 820, "ch": 450},
	"t62": {"name": "Gros, 62 mm", "flow": 0.480, "max": 3.5, "eta": 0.77, "lag": 0.78, "price": 1150, "ch": 620},
	"t71": {"name": "Très gros, 71 mm", "flow": 0.660, "max": 4.0, "eta": 0.78, "lag": 1.05, "price": 1700, "ch": 850},
	"t84": {"name": "Énorme, 84 mm", "flow": 0.930, "max": 4.5, "eta": 0.78, "lag": 1.45, "price": 2700, "ch": 1200},
}
const SETUPS := {"": "Simple", "x2": "Double", "+": "Composé"}
const SETUP_HELP := {"": "Un seul turbo.", "x2": "Deux turbos en parallèle : le double d'air, sans attendre plus longtemps.",
	"+": "Un petit souffle dans un gros : il pousse tôt et n'a presque plus de limite. Lourd et cher."}

## Jeux à régler au montage : [au plus serré, au plus lâche, cran], puis la bonne zone selon la pièce.
const GAPS := {
	"coussinets": {"name": "Jeu aux coussinets", "range": [0.010, 0.100, 0.005], "good": [0.025, 0.055], "strong": [0.035, 0.065],
		"fine": "Bien : l'huile passe, et rien ne claque.", "tight": "Trop serré : l'huile ne passe plus, il grippe.", "loose": "Trop lâche : la pression d'huile chute et il claque."},
	"pistons": {"name": "Jeu piston / cylindre", "range": [0.010, 0.140, 0.005], "good": [0.025, 0.050], "strong": [0.055, 0.090],
		"fine": "Bien : il a la place de gonfler à chaud.", "tight": "Trop serré : à chaud, le piston gonfle et se bloque.", "loose": "Trop lâche : il claque à froid et brûle de l'huile."},
	"segments": {"name": "Jeu à la coupe des segments", "range": [0.10, 0.90, 0.05], "good": [0.25, 0.45], "strong": [0.40, 0.65],
		"fine": "Bien : étanche, et libre de s'allonger à chaud.", "tight": "Trop serré : à chaud, les bouts se touchent et cassent le piston.", "loose": "Trop lâche : la compression s'échappe."},
	"soupapes": {"name": "Jeu aux soupapes", "range": [0.05, 0.50, 0.05], "good": [0.20, 0.30], "strong": [0.20, 0.30],
		"fine": "Bien : elles s'ouvrent en grand et se referment.", "tight": "Trop serré : à chaud, elles ne ferment plus et brûlent.", "loose": "Trop lâche : elles claquent et s'ouvrent moins."}}

## Ce qui change pour un moteur à rotors, et pour un diesel.
const ROTARY := {
	"bloc": {"name": "Carters et flasques", "help": "Les chambres en forme de huit où tournent les rotors, prises entre des flasques en fonte. L'avant reste ouvert pour monter le reste.",
		"options": {"origine": {"name": "D'origine", "price": 620}, "chemise": {"name": "Goupillés et renforcés", "price": 1600, "fx": {"hold_block": 2.3}}}},
	"vilebrequin": {"name": "Arbre excentrique", "help": "Les rotors poussent sur ses ronds décentrés. Il fait trois tours pendant qu'un rotor en fait un."},
	"pistons": {"name": "Rotors", "after": ["vilebrequin"], "gap": "", "help": "Deux ou trois triangles bombés. Chaque face aspire, comprime, brûle et chasse : une explosion par tour et par rotor.",
		"options": {"origine": {"name": "D'origine", "price": 380},
			"forges": {"name": "Allégés, équilibrés", "price": 900, "fx": {"rev_crank": 1.14, "inertia": 0.85, "hold_pistons": 1.6}},
			"forges_haut": {"name": "Haute compression", "price": 980, "fx": {"cr+": 1.0, "hold_pistons": 1.5}}}},
	"segments": {"name": "Segments d'arête", "gap": "", "help": "Aux trois pointes du rotor. Un seul coup de cliquetis peut les casser : c'est la hantise du rotatif.",
		"options": {"origine": {"name": "D'origine", "price": 190},
			"course": {"name": "Course, épais", "price": 420, "fx": {"hold_pistons": 1.8, "seal": 0.992}},
			"nitrure": {"name": "Céramique", "price": 1250, "fx": {"hold_pistons": 1.5, "fric": 0.96, "rev_rods": 1.12}}}},
	"joint": {"name": "Joints d'eau", "after": ["segments"], "help": "Ils séparent l'eau du feu, entre les carters. Une surchauffe les tue.",
		"options": {"origine": {"name": "D'origine", "price": 90}, "acier": {"name": "Viton renforcés", "price": 210, "fx": {"hold_gasket": 1.8}}}},
	"culasse": {"name": "Flasque avant et lumières", "after": ["joint"], "help": "Elle ferme le moteur. Pas de soupapes ici : l'air entre par des trous que le rotor découvre. Agrandis-les, et il respire comme en course.",
		"options": {"origine": {"name": "D'origine", "price": 0},
			"elargies": {"name": "Élargies", "price": 420, "fx": {"cam+": 1.0, "choke": 1.14, "tune": 1.06, "ve": 1.02}},
			"pont": {"name": "En pont", "price": 900, "fx": {"cam+": 2.0, "choke": 1.24, "tune": 1.14, "ve": 1.03}, "say": "Ralenti en « brap brap brap », impossible à confondre."},
			"pont_j": {"name": "En grand pont", "price": 1900, "fx": {"cam+": 3.0, "choke": 1.36, "tune": 1.24, "ve": 1.045}, "say": "Taillé jusque dans le joint d'eau, pour la course. Rien en bas, tout en haut."}}},
	"goujons": {"name": "Tirants", "help": "De longues vis qui serrent tous les carters ensemble, d'un bout à l'autre du moteur."},
	"allumage": {"after": ["culasse"]}, "poulies": {"after": ["pompe_huile"]}, "volant": {}, "carter": {"after": ["pistons", "pompe_huile"]},
}
const ROTARY_WITHOUT := ["bielles", "soupapes", "cames", "distribution", "cache"]
const DIESEL := {
	"injecteurs": {"after": ["culasse"], "help": "Ils soufflent le gazole dans l'air brûlant, où il s'enflamme tout seul. Leur débit décide de la force du moteur."},
	"pompe": {"name": "Pompe d'injection", "help": "Elle met le gazole sous une pression énorme. Plus elle en envoie, plus il tire, et plus il fume."},
	"allumage": {"name": "Bougies de préchauffage", "help": "Un diesel n'a pas d'étincelle : ces crayons chauffent les cylindres pour le démarrage.",
		"options": {"origine": {"name": "D'origine", "price": 30}, "froides": {"name": "Céramique, rapides", "price": 90}}},
	"calculateur": {"name": "Réglage de l'injection", "help": "Il décide de la dose de gazole et du moment où elle part.",
		"options": {"origine": {"name": "D'origine, plombé", "price": 90},
			"puce": {"name": "Débloqué", "price": 190, "fx": {"brain+": 1.0, "blind": 0.35}, "say": "Tu peux augmenter la dose, un peu."},
			"libre": {"name": "Programmable", "price": 890, "fx": {"brain+": 2.0, "blind": 0.0}, "say": "Tu règles tout, régime par régime : gazole, avance, pression, rupteur."}}},
	"admission": {"help": "Pas de papillon : un diesel avale toujours tout l'air qu'il peut. On règle sa force avec le gazole.",
		"options": {"origine": {"name": "D'origine", "price": 150}, "courte": {"name": "Conduits larges", "price": 330, "fx": {"choke": 1.09}},
			"plenum": {"name": "Gros plénum", "price": 460, "fx": {"choke": 1.12, "ic_dp": 0.8}}}},
	"cames": {"options": {"origine": {"name": "D'origine", "price": 130}, "c264": {"name": "Sport", "price": 290, "fx": {"cam+": 0.5, "choke": 1.08, "tune": 1.05, "float": 0.985}}}},
	"decharge": {"help": "Elle limite la pression du turbo.", "options": {"origine": {"name": "D'origine", "price": 60}, "externe": {"name": "Grosse, réglable", "price": 260, "fx": {"gate+": 4.0}}}},
}


## Moteur à carburateur.
const CARBU := {
	"injecteurs": {"name": "Carburateur", "help": "L'air qui passe y aspire l'essence par de petits trous, les gicleurs. Il faut les changer quand le moteur respire plus.",
		"options": {"origine": {"name": "D'origine", "price": 110}, "x2": {"name": "Gros gicleurs", "price": 180, "fx": {"inj": 2.0}},
			"x4": {"name": "Double corps, soufflé", "price": 420, "fx": {"inj": 4.0, "choke": 1.05}}}}}


## Emplacements d'un moteur, dans l'ordre du montage.
static func slots_of(rotary: bool) -> Array:
	return SLOTS.keys().filter(func(s: String) -> bool: return not (rotary and s in ROTARY_WITHOUT))


## Fiche d'un emplacement, avec ce que ce genre de moteur y change.
static func slot(id: String, rotary: bool, diesel: bool) -> Dictionary:
	var out: Dictionary = (SLOTS[id] as Dictionary).duplicate()
	if rotary:
		out.merge(ROTARY.get(id, {}), true)
	elif diesel:
		out.merge(DIESEL.get(id, {}), true)
	return out


## Fiche d'une pièce : son nom, son prix de base, ses effets.
static func option(id: String, opt: String, rotary: bool, diesel: bool) -> Dictionary:
	if id == "turbo" and opt != "origine":
		var size := opt.substr(0, 3)
		var way := opt.substr(3)
		var t: Dictionary = TURBOS[size]
		var small := ""
		if way == "+":
			small = little(size)
		return {"name": ("Deux : " if way == "x2" else "") + str(t["name"]) + (" + " + str(TURBOS[small]["name"]).to_lower() if small != "" else ""),
			"price": int(t["price"] * (1.9 if way == "x2" else 1.0)) + (int(TURBOS[small]["price"]) + 350 if small != "" else 0)}
	return slot(id, rotary, diesel)["options"].get(opt, {})


## Le petit turbo qui accompagne un gros, en composé.
static func little(size: String) -> String:
	var all := TURBOS.keys()
	return all[maxi(0, all.find(size) - 2)]
