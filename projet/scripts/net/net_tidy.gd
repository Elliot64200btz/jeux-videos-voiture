class_name NetTidy
extends RefCounted
## Tout ce qui arrive d'un autre ordinateur passe par ici avant de servir : pièces connues, nombres raisonnables,
## textes courts. Un message abîmé ou malveillant donne au pire une voiture banale.

const MAX_NAME := 16


static func same(v: Variant, wanted: String) -> bool:
	return v is String and v == wanted


static func number(v: Variant, low: float, high: float, fallback := 0.0) -> float:
	if not (v is float or v is int) or not is_finite(float(v)):
		return clampf(fallback, low, high)
	return clampf(float(v), low, high)


static func whole(v: Variant, low: int, high: int, fallback := 0) -> int:
	return clampi(int(v), low, high) if (v is int or v is float) and is_finite(float(v)) else fallback


static func yes(v: Variant) -> bool:
	return v is bool and v


## Texte sur une ligne, sans caractères de commande.
static func text(v: Variant, most: int, fallback := "") -> String:
	if not v is String:
		return fallback
	var out := ""
	for c in (v as String).left(most * 3):
		if c.unicode_at(0) >= 32 and c.unicode_at(0) != 127 and not (c.unicode_at(0) >= 0xE000 and c.unicode_at(0) < 0xF900) and not c in ["\u200b", "\u200e", "\u200f", "\u202a", "\u202b", "\u202c", "\u202d", "\u202e", "\ufeff"]:
			out += c
	out = out.strip_edges().left(most)
	return out if out != "" else fallback


static func player_name(v: Variant) -> String:
	return text(v, MAX_NAME, "Joueur")


static func color(v: Variant, fallback: Color) -> Color:
	if v is Color and (v as Color).r + (v as Color).g + (v as Color).b < 12.0:
		return Color(clampf(v.r, 0.0, 1.0), clampf(v.g, 0.0, 1.0), clampf(v.b, 0.0, 1.0))
	if v is String and Color.html_is_valid(v):
		return Color(Color.html(v), 1.0)
	return fallback


static func point(v: Variant, most := 4000.0) -> Vector3:
	if not v is Vector3 or not (v as Vector3).is_finite():
		return Vector3.ZERO
	return (v as Vector3).clamp(Vector3.ONE * -most, Vector3.ONE * most)


## Liste de nombres bornés, au plus "most".
static func numbers(v: Variant, most: int, low: float, high: float) -> Array:
	var out: Array = []
	if v is Array:
		for x in (v as Array).slice(0, most):
			out.append(number(x, low, high))
	return out


# --- Voiture ---------------------------------------------------------------------------------

static func car_id(v: Variant) -> String:
	return v if v is String and Data.CARS.has(v) else "citadine"


static func slots(id: String, v: Variant) -> Dictionary:
	var out := {}
	var from: Dictionary = v if v is Dictionary else {}
	for slot in Data.car_slots(id):
		out[slot] = null
		var p: Variant = from.get(slot)
		if not p is Dictionary:
			continue
		var clean := State.make_part(slot, "sport" if same(p.get("tier"), "sport") else "std", number(p.get("cond"), 0.0, 1.0, 0.5))
		if p.has("paint") and p["paint"] is String and Color.html_is_valid(p["paint"]):
			clean["paint"] = p["paint"]
		for key in [["rust", 0.0, 1.0], ["growth", 0.0, 1.0], ["side", -1.0, 1.0], ["fold", 0.0, 0.3], ["burnt", 0.0, 1.0]]:
			if p.has(key[0]):
				clean[key[0]] = number(p[key[0]], key[1], key[2])
		out[slot] = clean
	return out


static func stickers(v: Variant) -> Array:
	var out: Array = []
	if not v is Array:
		return out
	for s in (v as Array).slice(0, Livery.MAX):
		if not s is Dictionary or not s.get("kind") is String or not Livery.KINDS.has(s["kind"]):
			continue
		out.append({"kind": s["kind"], "side": s["side"] if s.get("side") is String and Livery.SIDES.has(s["side"]) else "cotes",
			"x": number(s.get("x"), -3.5, 3.5), "y": number(s.get("y"), -1.5, 2.0), "size": number(s.get("size"), 0.02, 2.5, 0.3),
			"angle": number(s.get("angle"), -360.0, 360.0), "color": color(s.get("color"), Color.WHITE).to_html(false),
			"text": text(s.get("text"), 40), "font": s["font"] if s.get("font") is String and Livery.FONTS.has(s["font"]) else "course"})
	return out


static func look(id: String, v: Variant) -> Dictionary:
	var from: Dictionary = v if v is Dictionary else {}
	var info: Dictionary = Data.CARS[id]
	var out := {"paint": color(from.get("paint"), info["paint"]), "second": color(from.get("second"), Color(0.85, 0.85, 0.83)),
		"rim": color(from.get("rim"), Color(0.55, 0.56, 0.58)), "seat": color(from.get("seat"), Color(0.10, 0.09, 0.09)),
		"stripes": whole(from.get("stripes"), 0, 8), "stickers": stickers(from.get("stickers")),
		"finish": from["finish"] if from.get("finish") is String and Data.FINISHES.has(from["finish"]) else "metal",
		"rim_style": from["rim_style"] if from.get("rim_style") is String and CarModel.RIMS.has(from["rim_style"]) else info["rim"],
		"plate": text(from.get("plate"), 10)}
	for key in [["tint", 0.0, 1.0, 0.28], ["rust", 0.0, 1.0, 0.0], ["dirt", 0.0, 1.0, 0.0], ["age", 0.0, 1.0, 0.0], ["alignment", -1.0, 1.0, 0.0],
			["growth", 0.0, 1.0, 0.0], ["leaves", 0.0, 1.0, 0.0], ["torn", 0.0, 1.0, 0.0], ["burnt", 0.0, 1.0, 0.0]]:
		out[key[0]] = number(from.get(key[0]), key[1], key[2], key[3])
	out["windows"] = numbers(from.get("windows"), 7, 0.0, 1.0)
	out["bent"] = numbers(from.get("bent"), 4, 0.0, 1.0)
	out["stars"] = []
	if from.get("stars") is Array:
		for st in (from["stars"] as Array).slice(0, 4):
			var four := numbers(st, 4, -4.0, 4.0)
			if four.size() == 4:
				four[3] = clampf(four[3], 0.02, 0.75)
				out["stars"].append(four)
	for key in ["lost_caps", "burst"]:
		out[key] = []
		if from.get(key) is Array:
			for k in (from[key] as Array).slice(0, 4):
				out[key].append(whole(k, 0, 3))
	return out


static func impacts(v: Variant) -> Array:
	var out: Array = []
	if not v is Array:
		return out
	for h in (v as Array).slice(0, CarModel.MAX_IMPACTS):
		var row := numbers(h, 11, -4.0, 4.0)
		if row.size() < 8:
			continue
		while row.size() < 11:
			row.append(0.0)
		row[3] = clampf(row[3], 0.05, 1.05)
		row[7] = clampf(row[7], 0.0, 0.42)
		row[8] = clampf(row[8], 0.0, 1.0)
		row[9] = clampf(row[9], 0.0, 1.0)
		out.append(row)
	return out


# --- Personnage --------------------------------------------------------------------------------

static func person(v: Variant) -> Dictionary:
	var from: Dictionary = v if v is Dictionary else {}
	var out := {}
	for key in [["gender", 1], ["skin", Humanoid.SKIN_NAMES.size() - 1], ["eyes", 3], ["hair", Humanoid.HAIRS.size() - 1], ["hair_style", Humanoid.HAIR_STYLES["male"].size() - 1], ["outfit", Humanoid.OUTFITS["male"].size() - 1], ["visor", 1],
			["top", Humanoid.TOPS.size() - 1], ["bottom", Humanoid.BOTTOMS.size() - 1], ["brows", 3], ["beard", 4], ["glasses", 3]]:
		out[key[0]] = whole(from.get(key[0]), 0, key[1])
	out["shapes"] = {}
	if from.get("shapes") is Dictionary:
		for group in [Humanoid.FACE, Humanoid.TRAITS, Humanoid.BODY]:
			for key in group:
				if from["shapes"].has(key):
					out["shapes"][key] = number(from["shapes"][key], 0.0 if key in Humanoid.ONE_WAY else -1.0, 1.0)
	return out
