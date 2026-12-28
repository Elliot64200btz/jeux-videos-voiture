extends RefCounted
## Ce que retient le téléphone d'une partie, dans State.phone : messages des gens du coin, relevé de compte,
## petites annonces. Un champ absent ou abîmé reprend sa valeur de départ.

const KEPT := 40                         # messages et lignes de compte gardés
const ADS := 6                           # annonces par jour
## Prix demandé quand on vend : [nom, part de la valeur, heures d'attente au moins, au plus, chances de vendre].
const PRICES := [["Prix d'ami", 0.55, 0.5, 3.0, 1.0], ["Prix juste", 0.72, 3.0, 12.0, 0.95], ["Prix fort", 0.92, 8.0, 36.0, 0.65]]


static func book() -> Dictionary:
	var b: Dictionary = State.phone
	for key in ["texts", "money", "taken", "deals", "sales"]:
		if not b.get(key) is Array:
			b[key] = []
	return b


static func hour() -> float:
	return float(JobBook.day()) * 24.0 + State.clock


# --- Messages des gens du coin -------------------------------------------------------------------

## fresh : pas encore lu (un conseil déjà affiché à l'écran est lu d'avance).
static func note_text(who: String, text: String, fresh := true) -> void:
	var list: Array = book()["texts"]
	list.append([who, text, JobBook.day(), fresh])
	if list.size() > KEPT:
		list.pop_front()


## Une ligne par personne, la plus récente d'abord : [nom, dernier message, non lus].
static func threads() -> Array:
	var out := {}
	for t: Array in book()["texts"]:
		var row: Array = out.get(t[0], [t[0], "", 0])
		out.erase(t[0])
		out[t[0]] = [t[0], t[1], int(row[2]) + (1 if t[3] else 0)]
	var list: Array = out.values()
	list.reverse()
	return list


static func texts_of(who: String) -> Array:
	return (book()["texts"] as Array).filter(func(t: Array) -> bool: return t[0] == who)


static func read(who: String) -> void:
	for t: Array in texts_of(who):
		t[3] = false


static func unread() -> int:
	var n := 0
	for t: Array in book()["texts"]:
		n += 1 if t[3] else 0
	return n


# --- Compte -----------------------------------------------------------------------------------------

static func note_money(amount: int, what: String) -> void:
	if amount == 0:
		return
	var list: Array = book()["money"]
	if not list.is_empty() and list[-1][0] == what and int(list[-1][2]) == JobBook.day() and signi(int(list[-1][1])) == signi(amount):
		list[-1][1] = int(list[-1][1]) + amount          # le plein se paie euro par euro : une seule ligne
		return
	list.append([what, amount, JobBook.day()])
	if list.size() > KEPT:
		list.pop_front()


# --- Petites annonces ----------------------------------------------------------------------------------

## Les annonces du jour, toujours les mêmes jusqu'au lendemain : {id, part, price, new, door, why}.
static func ads() -> Array:
	var r := JobBook.dice("annonces")
	r.seed = hash([State.plate, JobBook.day(), "annonces"])
	var types: Array = Data.PARTS.keys().filter(func(t: String) -> bool: return Data.PARTS[t].has("std"))
	var out: Array = []
	for i in ADS:
		var type: String = types.pop_at(r.randi() % types.size())
		var sport: bool = Data.PARTS[type].has("sport") and r.randf() < 0.3
		var cond := snappedf(r.randf_range(0.45, 0.95), 0.01)
		var tier := "sport" if sport else "std"
		var worth := Data.part_price(type, tier, cond)
		out.append({"id": "%d-%d" % [JobBook.day(), i], "part": State.make_part(type, tier, cond), "new": Data.part_price(type, tier, 1.0),
			"price": maxi(5, int(round(worth * r.randf_range(0.48, 0.70) / 5.0)) * 5), "door": r.randi() % 100, "why": r.randi() % 8})
	var taken: Array = book()["taken"]
	return out.filter(func(a: Dictionary) -> bool: return not a["id"] in taken)


static func take_ad(ad: Dictionary) -> void:
	var b := book()
	b["taken"] = (b["taken"] as Array).filter(func(id: String) -> bool: return id.begins_with("%d-" % JobBook.day()))
	b["taken"].append(ad["id"])
	b["deals"].append(ad)


static func worth(part: Dictionary) -> int:
	return Data.part_price(part["type"], part["tier"], part["cond"])


## Met une pièce du coffre en vente. level : numéro du prix (voir PRICES).
static func sell(index: int, level: int) -> void:
	var row: Array = PRICES[level]
	var part := State.take_part(index)
	var price := maxi(3, int(round(worth(part) * float(row[1]))))
	book()["sales"].append({"part": part, "price": price, "at": hour() + randf_range(row[2], row[3]), "sold": randf() < float(row[4])})


static func take_back(sale: Dictionary) -> void:
	book()["sales"].erase(sale)
	State.add_to_inventory(sale["part"])


## Ventes arrivées à terme : [vente, vendue ?]. L'argent est versé, l'invendu revient dans le coffre.
static func settle() -> Array:
	var out: Array = []
	for s: Dictionary in (book()["sales"] as Array).duplicate():
		if hour() < float(s["at"]):
			continue
		if s["sold"]:
			book()["sales"].erase(s)
			State.add_money(int(s["price"]), "Vente : " + str(Data.part_label(s["part"])))
		else:
			take_back(s)
		out.append(s)
	return out
