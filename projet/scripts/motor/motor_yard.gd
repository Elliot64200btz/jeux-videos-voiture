extends RefCounted
## Les moteurs du joueur : celui qui est sur le banc, ceux qui attendent sur leur palette, les pièces de l'étagère, ce que tout ça vaut, et les records.
## Tout est rangé dans State.motor : own [moteurs], on (numéro de celui du banc, -1 : aucun), shelf [pièces démontées], best {catégorie: meilleur passage},
## expert (sans les zones conseillées), done (moteurs déjà remontés en entier), gift (moteur offert par Marcel).

const Build := preload("res://scripts/motor/motor_build.gd")
const Specs := preload("res://scripts/motor/motor_specs.gd")
const Parts := preload("res://scripts/motor/motor_parts.gd")
const Sim := preload("res://scripts/motor/motor_sim.gd")

const ROOM := 8                          # moteurs qu'on peut garder chez Marcel
const SHELF := 60
## Pièces qui se montent sur n'importe quel moteur, sauf dans leur version d'origine.
const ANY := ["turbo", "echangeur", "decharge", "filtre", "ligne", "silencieux", "refroidissement"]
## Pièces qu'on peut peindre.
const PAINTED := ["bloc", "culasse", "cache", "admission", "carter", "distribution", "filtre", "refroidissement", "poulies", "turbo", "echangeur", "volant"]
const CLASSES := {"tous": "Général", "atmo": "Sans turbo", "bas": "Bas moteur d'origine", "gazole": "Diesel"}
const PAINT := 25
const LABOUR := 14                       # Marcel s'occupe d'une pièce à ta place
const OIL := 25
const PLAIN := 0.15                      # part de sa valeur que garde, à la revente, une pièce venue du moteur d'origine d'une voiture
const DEALS := {"complet": ["Complet, d'occasion", 1.0, 0.66], "fatigue": ["À refaire, très usé", 0.55, 0.34], "nu": ["Bloc nu", 0.28, 0.8]}


static var _shares := {}                 # moteur -> part du prix neuf qu'on retrouve en revendant ses pièces d'origine


static func book() -> Dictionary:
	var m: Dictionary = State.motor
	if not m.has("gift"):                      # première visite : Marcel offre un petit moteur en morceaux
		m.merge({"own": [], "on": -1, "shelf": [], "best": {}, "expert": false, "done": 0, "gift": true})
		add_engine(gift())
	return m


static func own() -> Array:
	return book()["own"]


static func shelf() -> Array:
	return book()["shelf"]


## Le moteur posé sur le banc, ou un dictionnaire vide.
static func current() -> Dictionary:
	var i := int(book()["on"])
	return own()[i] if i >= 0 and i < own().size() else {}


static func put_on_stand(i: int) -> void:
	book()["on"] = clampi(i, -1, own().size() - 1)


static func add_engine(b: Dictionary, on_stand := true) -> void:
	own().append(b)
	if on_stand or int(book()["on"]) < 0:
		book()["on"] = own().size() - 1


static func remove_engine(i: int) -> Dictionary:
	var b: Dictionary = own().pop_at(i)
	var on := int(book()["on"])
	if i < on:
		on -= 1
	elif i == on:
		on = mini(on, own().size() - 1)
	book()["on"] = on
	return b


static func title(b: Dictionary) -> String:
	var s := Build.spec(b)
	return "%s, %s" % [s["code"], s["say"]]


# --- Acheter, revendre -------------------------------------------------------------------------------------------

## Prix d'un moteur au catalogue de Marcel.
static func deal_price(code: String, kind: String) -> int:
	return int(roundf(float(Specs.spec(code)["price"]) * float(DEALS[kind][1]) / 10.0)) * 10


## Un moteur d'occasion : chaque pièce a sa propre usure. Le bloc nu n'a que lui-même.
static func make_deal(code: String, kind: String, luck := RandomNumberGenerator.new()) -> Dictionary:
	var cond := float(DEALS[kind][2])
	if kind == "nu":
		return Build.bare(code, cond)
	var b := Build.fresh(code, cond)
	for id: String in b["parts"]:
		b["parts"][id]["cond"] = clampf(cond + luck.randf_range(-0.16, 0.16), 0.12, 0.95)
	return b


## Ce qu'on en tirerait en le revendant : le moteur de base, plus une part de ce qu'on y a mis.
static func worth(b: Dictionary) -> int:
	var sum := 0.0
	for id: String in b["parts"]:
		sum += part_price(b, id, b["parts"][id]) * _share(b["code"], b["parts"][id]["opt"]) * (PLAIN if b.get("plain", false) and b["parts"][id]["opt"] == "origine" else 1.0)
	return maxi(10, int(sum / 10.0) * 10)


static func part_price(b: Dictionary, id: String, part: Dictionary) -> int:
	var c := float(part["cond"])
	return int(float(Build.price(b, id, part["opt"])) * (0.08 + 0.92 * c * c))


static func shelf_value(part: Dictionary) -> int:
	var code: String = part["code"] if part["code"] != "" else "sr20det"
	return int(part_price({"code": code, "parts": {}}, part["id"], part) * _share(code, part["opt"]) * (PLAIN if part.get("plain", false) else 1.0))


## Part du prix neuf qu'on retrouve à la revente. Les pièces d'origine d'un moteur courant ne valent presque rien : on en trouve un entier pour le prix d'une culasse.
static func _share(code: String, opt: String) -> float:
	if opt != "origine":
		return 0.5
	if not _shares.has(code):
		var whole := Build.fresh(code, float(DEALS["complet"][2]))
		var sum := 1.0
		for id: String in whole["parts"]:
			sum += part_price(whole, id, whole["parts"][id])
		_shares[code] = minf(0.5, 0.6 * float(deal_price(code, "complet")) / sum)
	return _shares[code]


# --- L'étagère ---------------------------------------------------------------------------------------------------

## Pièces de l'étagère qui vont ici : leurs numéros, la meilleure d'abord.
static func spares(b: Dictionary, id: String) -> Array:
	var out := []
	for i in shelf().size():
		var p: Dictionary = shelf()[i]
		if p["id"] == id and (p["code"] == "" or p["code"] == b["code"]):
			out.append(i)
	out.sort_custom(func(x: int, y: int) -> bool: return shelf()[x]["cond"] > shelf()[y]["cond"])
	return out


static func common(id: String, opt: String) -> bool:
	return id in ANY and opt != "origine"


static func store(b: Dictionary, id: String, part: Dictionary) -> void:
	var p := part.duplicate()
	p["id"] = id
	p["code"] = "" if common(id, part["opt"]) else b["code"]
	p.erase("nm")
	p.erase("teeth")
	if b.get("plain", false) and part["opt"] == "origine":
		p["plain"] = true
	if shelf().size() >= SHELF:                # plus de place : la plus fatiguée part à la ferraille
		var worst := 0
		for i in shelf().size():
			if float(shelf()[i]["cond"]) < float(shelf()[worst]["cond"]):
				worst = i
		shelf().remove_at(worst)
	shelf().append(p)


static func take(i: int) -> Dictionary:
	var p: Dictionary = shelf().pop_at(i)
	p.erase("id")
	p.erase("code")
	return p


## Retire une pièce du moteur et la pose sur l'étagère. L'huile ou l'eau s'en va avec certaines.
static func unmount(b: Dictionary, id: String) -> void:
	if not Build.has(b, id):
		return
	var part: Dictionary = b["parts"][id]
	b["parts"].erase(id)
	Build.spill(b, id)
	if b.get("broken", "") == id:              # la pièce cassée est sortie
		b["broken"] = ""
	if float(part["cond"]) > 0.02:             # détruite, elle ne vaut plus rien
		store(b, id, part)


static func mount(b: Dictionary, id: String, part: Dictionary) -> void:
	b["parts"][id] = part
	if id in ["segments", "bloc", "pistons"]:  # il faudra refaire un petit rodage
		b["run"] = minf(float(b.get("run", 1.0)), 0.0 if id != "pistons" else 0.4)


## Ce qu'on peut monter maintenant, dans l'ordre du montage.
static func ready_slots(b: Dictionary) -> Array:
	return Build.slots(b).filter(func(id: String) -> bool: return not Build.has(b, id) and Build.needs(b, id).is_empty())


## Ce que Marcel ferait pour finir le montage : [emplacement, numéro sur l'étagère ou -1 s'il faut l'acheter], dans l'ordre. all : même ce qui n'est pas indispensable.
static func plan_rest(b: Dictionary, all := true) -> Array:
	var out := []
	var used := []
	for id: String in Build.slots(b):
		if Build.has(b, id):
			continue
		var pick := -1
		for i: int in spares(b, id):
			if not i in used:
				pick = i
				break
		var usual := Build.options(b, id).has("origine")
		if pick < 0 and (not usual or not (Build.slot(b, id).get("vital", false) or (all and not id in ["turbo", "echangeur", "decharge"]))):
			continue
		if id in ["echangeur", "decharge"] and not Build.has(b, "turbo") and not out.any(func(r: Array) -> bool: return r[0] == "turbo"):
			continue
		used.append(pick)
		out.append([id, pick])
	return out


static func rest_price(b: Dictionary, rows: Array) -> int:
	var sum := 0
	for r: Array in rows:
		sum += 0 if b.get("gift", false) else LABOUR
		if int(r[1]) < 0:
			sum += Build.price(b, r[0], "origine")
	return sum


## Marcel remonte le reste, au bon jeu et au bon serrage.
static func do_rest(b: Dictionary, rows: Array) -> void:
	var parts := {}
	for r: Array in rows:
		parts[r[0]] = Build.new_part(b, r[0], "origine") if int(r[1]) < 0 else shelf()[int(r[1])]
	for r: Array in rows:
		if int(r[1]) >= 0:
			shelf().erase(parts[r[0]])
		var part: Dictionary = parts[r[0]]
		var good := Build.new_part(b, r[0], part["opt"])
		part.erase("id")
		part.erase("code")
		if good.has("gap"):
			part["gap"] = good["gap"]
		mount(b, r[0], part)


# --- Records -----------------------------------------------------------------------------------------------------

## Catégories où ce moteur concourt.
static func classes(b: Dictionary) -> Array:
	if Build.diesel(b):
		return ["tous", "gazole"]
	var out := ["tous"]
	if not Build.has(b, "turbo"):
		out.append("atmo")
	var low := ["bloc", "vilebrequin", "bielles", "pistons"]
	if low.all(func(id: String) -> bool: return Build.opt_of(b, id) in ["", "origine"]):
		out.append("bas")
	return out


## Retient un passage au banc. Renvoie les catégories battues : [catégorie, chevaux d'avant].
static func note(b: Dictionary, peak: Dictionary) -> Array:
	var out := []
	var best: Dictionary = book()["best"]
	for c: String in classes(b):
		var before := float(best.get(c, {}).get("ch", 0.0))
		if float(peak["ch"]) > before + 0.5:
			best[c] = {"ch": snappedf(peak["ch"], 0.1), "nm": snappedf(peak["nm"], 0.1), "rpm": roundf(peak["ch_rpm"]), "code": b["code"], "air": Build.opt_of(b, "turbo")}
			out.append([c, before])
	return out


## Les records d'un ami, reçus par le réseau : on ne garde que ce qui a un sens. Renvoie son nouveau meilleur chiffre s'il vient de le battre, sinon 0.
static func hear(who: String, data: Dictionary) -> float:
	var all: Dictionary = book().get_or_add("friends", {})
	var before := float(all.get(who, {}).get("tous", {}).get("ch", 0.0))
	var kept := {}
	for c: String in CLASSES:
		var r: Variant = data.get(c)
		if r is Dictionary and r.get("code") is String and Specs.ENGINES.has(r["code"]) and (r.get("ch") is float or r.get("ch") is int) and is_finite(float(r["ch"])):
			kept[c] = {"ch": clampf(float(r["ch"]), 0.0, 5000.0), "code": r["code"]}
	if kept.is_empty():
		return 0.0
	if all.size() >= 16 and not all.has(who):
		all.erase(all.keys()[0])
	all[who] = kept
	var now := float(kept.get("tous", {}).get("ch", 0.0))
	return now if now > before + 0.5 else 0.0


## Classement d'une catégorie, le joueur et ses amis : [nom, chevaux, moteur], le meilleur d'abord. Le joueur s'appelle "".
static func ranking(c: String) -> Array:
	var out := []
	if book()["best"].has(c):
		out.append(["", float(book()["best"][c]["ch"]), book()["best"][c]["code"]])
	var all: Dictionary = book().get("friends", {})
	for who: String in all:
		if all[who].has(c):
			out.append([who, float(all[who][c]["ch"]), all[who][c]["code"]])
	out.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1])
	return out


## Meilleur passage de ce moteur-là : [chevaux, Nm].
static func note_engine(b: Dictionary, peak: Dictionary, rows: Array) -> bool:
	var better := float(peak["ch"]) > float(b.get("top", {}).get("ch", 0.0)) + 0.1
	if better:
		b["top"] = {"ch": snappedf(peak["ch"], 0.1), "nm": snappedf(peak["nm"], 0.1), "ch_rpm": roundf(peak["ch_rpm"]), "nm_rpm": roundf(peak["nm_rpm"]),
			"rows": rows.map(func(r: Array) -> Array: return [r[0], r[1], r[2]])}
	return better


# --- Le premier moteur -------------------------------------------------------------------------------------------

## Celui que Marcel offre : un petit moteur entièrement démonté, toutes ses pièces sur l'étagère. Sur celui-là, sa main-d'œuvre est gratuite.
static func gift() -> Dictionary:
	var luck := RandomNumberGenerator.new()
	luck.seed = 1990
	var whole := make_deal("e7f", "complet", luck)
	var b := Build.bare("e7f", 0.82)
	for id: String in whole["parts"]:
		if id != "bloc":
			store(b, id, whole["parts"][id])
	b["gift"] = true
	return b
