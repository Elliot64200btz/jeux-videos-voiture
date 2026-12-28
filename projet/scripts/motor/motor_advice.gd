extends RefCounted
## Ce que Marcel lit dans un passage au banc : ce qui force, ce qui manque, ce qui est bien.
## read() renvoie des lignes [gravité, texte, où aller]. Gravité : 2 danger, 1 à régler, 0 bien. Où : une pièce, ou « map:lam », « map:adv »…

const Build := preload("res://scripts/motor/motor_build.gd")
const Sim := preload("res://scripts/motor/motor_sim.gd")
const TAGS := ["BIEN", "À RÉGLER", "DANGER"]
## Pièce trop chargée -> ce qu'on peut y faire.
const RELIEF := {
	"bielles": "Monte des bielles plus solides, ou demande-leur moins.",
	"pistons": "Monte des pistons forgés, ou enlève de l'avance et de la pression.",
	"joint": "Monte un joint plus solide et serre bien la culasse.",
	"vilebrequin": "Baisse le rupteur, ou monte un vilebrequin plus solide.",
	"bloc": "Le bloc lui-même plie : baisse la pression.",
	"coussinets": "L'huile n'arrive plus à les porter : baisse le rupteur, ou monte de meilleurs coussinets et une meilleure pompe à huile.",
	"soupapes": "Elles n'ont plus le temps de se refermer : ressorts plus durs, ou rupteur plus bas.",
	"turbo": "Il tourne trop vite : baisse la pression, ou prends-en un plus gros."}


static func _span(rows: Array, test: Callable) -> Array:
	var hit := rows.filter(test)
	return [] if hit.is_empty() else [roundi(float(hit[0][0]) / 100.0) * 100, roundi(float(hit[-1][0]) / 100.0) * 100]


static func _where(span: Array) -> String:
	if span[0] == span[1]:
		return "vers %s tr/min" % Shops.spaced(span[0])
	return "de %s à %s tr/min" % [Shops.spaced(span[0]), Shops.spaced(span[1])]


## last : {rows, worst, ch, ch_rpm, nm, nm_rpm}, tel que l'enregistre la page « Essayer ».
static func read(b: Dictionary, last: Dictionary) -> Array:
	var out := []
	var rows: Array = last.get("rows", [])
	if str(b.get("broken", "")) != "":
		return [[2, str(Build.FAILS.get(b["broken"], {}).get("say", "Il est cassé.")), b["broken"]]]
	if rows.size() < 4:
		return out
	var e := Build.expand(b)
	var oil: bool = e["oil"]
	var blown := not (e["turbo"] as Dictionary).is_empty()
	var span := _span(rows, func(r: Array) -> bool: return float(r[5]) > 1.5)
	if not span.is_empty():
		out.append([2, "Il cliquette %s. Enlève de l'avance à ces régimes, enrichis, ou mets une essence plus résistante." % _where(span) if not oil else "Il cogne %s : l'injection part trop tôt." % _where(span), "map:adv"])
	var worst: Dictionary = last.get("worst", {})
	var ids := worst.keys()
	ids.sort_custom(func(x: String, y: String) -> bool: return float(worst[x]) > float(worst[y]))
	for id: String in ids.slice(0, 2):
		var name_: String = Build.slot(b, id).get("name", id)
		if float(worst[id]) > 1.0:
			out.append([2, "%s : %d %% de ce que la pièce supporte. %s" % [name_, roundi(float(worst[id]) * 100.0), RELIEF.get(id, "")], id])
		elif float(worst[id]) > 0.92:
			out.append([1, "%s : %d %% de sa limite. Ne va pas plus loin sans mieux." % [name_, roundi(float(worst[id]) * 100.0)], id])
	span = _span(rows, func(r: Array) -> bool: return float(r[6]) > float(e["egt_max"]))
	if not span.is_empty():
		out.append([2, "L'échappement est trop chaud %s. %s" % [_where(span), "Baisse un peu le gazole." if oil else "Enrichis à ces régimes."], "map:dose" if oil else "map:lam"])
	span = _span(rows, func(r: Array) -> bool: return float(r[7]) > 1.0)
	if not span.is_empty() and not oil:
		var pump: bool = float(e["pump"]) < float(e["inj"])
		out.append([2, "Il manque d'essence %s : %s." % [_where(span), "la pompe est à fond" if pump else "les injecteurs restent ouverts en grand"], "pompe" if pump else "injecteurs"])
	elif oil:
		span = _span(rows, func(r: Array) -> bool: return float(r[4]) < 1.18)
		if not span.is_empty():
			out.append([1, "Il fume noir %s : trop de gazole pour l'air qu'il reçoit." % _where(span), "map:dose"])
	else:
		var lean := 0.90 if blown else 0.95
		span = _span(rows, func(r: Array) -> bool: return float(r[4]) > lean)
		if not span.is_empty():
			out.append([2 if blown else 1, "Mélange trop pauvre %s : il chauffe et perd de la force." % _where(span), "map:lam" if int(e["brain"]) > 0 else "calculateur"])
		span = _span(rows, func(r: Array) -> bool: return float(r[4]) < 0.75)
		if not span.is_empty():
			out.append([1, "Mélange trop riche %s : l'essence en trop étouffe la flamme." % _where(span), "map:lam" if int(e["brain"]) > 0 else "calculateur"])
	if blown:
		var full := 0.0
		for r: Array in rows:
			full = maxf(full, float(r[3]))
		if Sim.steady_puff(e, float(last["ch_rpm"])) < full * 0.75 and full > 0.3:
			out.append([1, "Le turbo s'essouffle en haut : il est trop petit pour ce moteur.", "turbo"])
		for r: Array in rows:
			if float(r[3]) > full * 0.8 and full > 0.3:
				if float(r[0]) > float(e["limit"]) * 0.62:
					out.append([1, "Le turbo ne se réveille qu'à %s tr/min : plus petit, ou composé, il pousserait plus tôt." % Shops.spaced(roundi(float(r[0]) / 100.0) * 100), "turbo"])
				break
	if float(last["ch_rpm"]) > float(e["limit"]) * 0.975 and int(e["brain"]) > 0:
		var safe := Build.safe_revs(e)
		if safe > float(e["limit"]) + 150.0:
			out.append([1, "Il poussait encore au rupteur. Ses pièces tiennent jusqu'à %s tr/min : tu peux le remonter." % Shops.spaced(floori(safe / 100.0) * 100), "map:limit"])
	if int(e["brain"]) == 0 and float(e["blind"]) > 0.5 and _changed(b):
		out.append([1, "Le calculateur d'origine ne sait pas que tu as changé des pièces. Avec un autre, tu réglerais tout.", "calculateur"])
	out.append_array(_assembly(b))
	out.sort_custom(func(x: Array, y: Array) -> bool: return int(x[0]) > int(y[0]))
	if out.is_empty() or int(out[0][0]) == 0:
		var most: float = worst[ids[0]] if not ids.is_empty() else 0.0
		out.append([0, "Rien ne force et rien ne cogne. La pièce la plus chargée est à %d %% de ce qu'elle supporte." % roundi(most * 100.0), ""])
	return out.slice(0, 5)


static func _changed(b: Dictionary) -> bool:
	for id: String in ["cames", "admission", "culasse", "turbo", "bloc", "vilebrequin", "injecteurs", "pistons"]:
		if Build.opt_of(b, id) not in ["", "origine"]:
			return true
	return false


## Erreurs de montage qui s'entendent.
static func _assembly(b: Dictionary) -> Array:
	var out := []
	for id: String in b["parts"]:
		var part: Dictionary = b["parts"][id]
		var name_: String = Build.slot(b, id).get("name", id)
		if part.has("nm") and (float(part["nm"]) < 0.85 or float(part["nm"]) > 1.15):
			out.append([2, "%s : mal serré, je l'entends. À reprendre à la clé." % name_, id])
		var good := Build.gap_range(b, id, part["opt"])
		if part.has("gap") and not good.is_empty() and (float(part["gap"]) < float(good[0]) - 0.004 or float(part["gap"]) > float(good[1]) + 0.004):
			out.append([1, "%s : le jeu n'est pas bon, ça se sent." % name_, id])
	if int(b["parts"].get("distribution", {}).get("teeth", 0)) != 0:
		out.append([2, "La distribution est décalée : les soupapes ne s'ouvrent pas au bon moment.", "distribution"])
	return out
