extends RefCounted
## Les habitants du village et leurs adresses : la même personne ouvre toujours la même porte.

## Les habitants : nom, femme ou non, âge, manie, et ce qu'ils disent en ouvrant (pain, puis colis).
const PEOPLE := [
	["Mme Perrin", 1, 0.95, "sourd", "« Vous dites ? Le pain ? Oui, oui, comme d'habitude ! »", "« Un colis ? Parlez plus fort, mon petit. »"],
	["M. Colas", 0, 0.7, "", "« Ah, le journal. Voyons si mon canard a encore perdu la course. »", "« C'est mon rétroviseur ! Le troisième. Cette rue est trop étroite. »"],
	["Mme Diallo", 1, 0.35, "", "« Parfait, les enfants ont fini hier soir ce que j'avais gardé pour ce matin. »", "« Ah, les plaquettes ! Mon mari dit qu'il les montera dimanche. Lequel, il ne dit pas. »"],
	["M. Vasseur", 0, 0.55, "chien", "« N'ayez pas peur, il aboie mais il n'a plus de dents. »", "« Rex ! Laisse le monsieur ! Pardon. C'est pour moi, ça ? »"],
	["Mlle Marchetti", 1, 0.15, "", "« Chut, je révise. Merci, tu me sauves mon petit-déjeuner. »", "« Mon pommeau de vitesse ! Enfin une vraie priorité dans ma vie. »"],
	["M. Nguyen", 0, 0.5, "", "« Croustillante ? Faites voir… Oui. Vous pouvez partir. »", "« Vous êtes à l'heure. Notez-le, ça n'arrive jamais. »"],
	["Mme Roussel", 1, 0.6, "bavard", "« Entrez, entrez ! Enfin non, restez là, j'ai lavé. Vous savez ce que m'a dit la voisine ? »", "« Posez ça là. Non, là. Non… là. Voilà. Je vous ai parlé de mon genou ? »"],
	["M. Lemaire", 0, 0.85, "absent", "", ""],
	["M. Garcia", 0, 0.3, "", "« Je rentre du boulot, moi. Alors bonne nuit, et merci. »", "« Le filtre à air ! Elle va respirer, ma vieille. »"],
	["Mme Schmitt", 1, 0.75, "", "« Vous êtes le nouveau ? L'ancien écrasait les croissants. »", "« Josiane emballe toujours comme si ça partait sur la Lune. »"],
	["M. Benali", 0, 0.4, "", "« Hé, tu es celui qui retape l'épave de Marcel ! Respect. »", "« Des bougies ! Avec ça, elle démarre au quart de tour. Enfin, j'espère. »"],
	["Mme Fournier", 1, 0.5, "absent", "", ""],
	["M. Petit", 0, 0.65, "", "« Je fais deux mètres et je m'appelle Petit. Allez-y, riez. »", "« Merci. Et le joint aussi ? Non ? Bon. On attendra le joint. »"],
	["Mme Da Silva", 1, 0.45, "", "« Merci ! Tenez, gardez la monnaie, vous avez couru. »", "« Ah, mon essuie-glace. Il a plu trois semaines, évidemment il arrive au soleil. »"],
	["Dr Morel", 0, 0.6, "", "« Vite, j'ai un patient. Enfin, il est patient, lui. »", "« Un colis ? Pas des radiographies, j'espère. »"],
	["Mme Lambert", 1, 0.25, "", "« Le bébé vient de s'endormir. Merci de ne pas avoir… bon, il est réveillé. »", "« C'est le siège enfant ! Enfin son attache. Merci ! »"],
]


## Toutes les portes, rue par rue : {at : devant, sill : seuil, yaw, number, street, who}.
static func doors(world: World) -> Array:
	var rows := {"rue Principale": [], "rue du Lavoir": [], "rue Basse": []}
	for d: Array in world.doors:
		var p: Vector3 = d[0]
		if p.z > 2.0 and p.z < 6.0 and p.x > -84.0 and p.x < -24.0:
			rows["rue Principale"].append(d)
		elif absf(p.x - 64.75) < 1.5 and p.z > 20.0 and p.z < 75.0:
			rows["rue du Lavoir"].append(d)
		elif absf(p.z - 71.0) < 1.5 and p.x > -36.0 and p.x < 52.0:
			rows["rue Basse"].append(d)
	var out: Array = []
	for street: String in rows:
		var list: Array = rows[street]
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0].x + a[0].z < b[0].x + b[0].z)
		var number := 1
		for d: Array in list:
			out.append({"at": d[0] + Basis(Vector3.UP, d[1]) * Vector3(0, 0, 0.75), "sill": d[0], "yaw": d[1], "number": number, "street": street, "who": PEOPLE[out.size() % PEOPLE.size()]})
			number += 2
	return out


static func address(door: Dictionary) -> String:
	return "%d %s" % [door["number"], door["street"]]


## Toujours le même visage pour le même habitant.
static func face_of(who: Array) -> Dictionary:
	seed(hash(who[0]))
	var look := Humanoid.random_look()
	for i in 30:
		if look["gender"] == who[1]:
			break
		look = Humanoid.random_look()
	look["shapes"]["age"] = who[2]
	if float(who[2]) > 0.7:
		look["hair"] = 4
	randomize()
	return look
