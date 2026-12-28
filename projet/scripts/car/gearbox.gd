extends RefCounted
## Embrayage et boîte de vitesses : ce qu'ils encaissent, ce qui les use, ce qui casse.
## Chaque voiture garde la sienne dans look["box"] : {"lvl": 0 à 2, "cond": 1 neuve, 0 cassée}. Vide : celle d'origine, en bon état.

## Montages : nom, couple tenu par rapport au moteur d'origine, temps de passage, prix fixe, prix par Nm du moteur d'origine.
const LEVELS := [
	["d'origine", 1.75, 0.34, 140, 1.2],
	["renforcée", 2.9, 0.28, 420, 3.0],
	["de course, à crabots", 6.0, 0.13, 1400, 8.5],
]
const LEFT := 2                          # rapports qui restent quand elle a cassé


static func level(look: Dictionary) -> int:
	var b: Variant = look.get("box")
	return clampi(int((b as Dictionary).get("lvl", 0)), 0, LEVELS.size() - 1) if b is Dictionary else 0


static func cond(look: Dictionary) -> float:
	var b: Variant = look.get("box")
	return clampf(float((b as Dictionary).get("cond", 1.0)), 0.0, 1.0) if b is Dictionary else 1.0


## Couple qu'elle tient sans s'abîmer, en Nm.
static func holds(info: Dictionary, lvl: int) -> float:
	return float(info["torque"]) * float(LEVELS[lvl][1])


static func price(info: Dictionary, lvl: int) -> int:
	return int((float(LEVELS[lvl][3]) + float(LEVELS[lvl][4]) * float(info["torque"])) / 10.0) * 10


## Couple du moteur monté, au plus fort.
static func given(car: GameCar) -> float:
	return car.max_torque / 0.90


static func shift_time(look: Dictionary) -> float:
	return float(LEVELS[level(look)][2]) * (1.0 + 0.9 * smoothstep(0.5, 0.0, cond(look)))


static func fit(look: Dictionary, lvl: int) -> void:
	look["box"] = {"lvl": lvl, "cond": 1.0}


## Use la boîte tant que le couple dépasse ce qu'elle tient ; les petits rapports la font souffrir davantage. Rend l'étape franchie, ou rien.
static func strain(car: GameCar, dt: float) -> String:
	if car.current_gear == 0 or car.torque_output <= 0.0:
		return ""
	var lvl := level(car.look)
	var over := car.torque_output / 0.90 / holds(car.info, lvl) - 1.0
	var was := cond(car.look)
	if over <= 0.0 or was <= 0.0:
		return ""
	var now := maxf(0.0, was - over * 0.045 * (1.5 if absi(car.current_gear) <= 2 else 1.0) * dt)
	if car.wear.held:
		now = maxf(now, minf(was, 0.05))                 # en pleine épreuve elle souffre, mais tient jusqu'à l'arrivée
	car.look["box"] = {"lvl": lvl, "cond": now}
	if now <= 0.0:
		return "boite_casse"
	if was > 0.70 and now <= 0.70:
		return "boite_force"
	return "boite_craque" if was > 0.30 and now <= 0.30 else ""


const SAYS := {
	"boite_force": "Ça sent l'embrayage chaud : ton moteur est trop fort pour cette boîte de vitesses. Lève le pied, ou monte une boîte renforcée à l'atelier.",
	"boite_craque": "La boîte craque à chaque passage : elle ne tiendra plus longtemps !",
	"boite_casse": "Crac ! La boîte a cédé : il ne reste que la première et la deuxième. Il faut la changer à l'atelier (onglet « Réglages moteur »).",
}


## L'avis de Marcel sur l'accord entre la boîte et le moteur.
static func opinion(car: GameCar) -> String:
	var share := given(car) / holds(car.info, level(car.look))
	if cond(car.look) <= 0.0:
		return "Celle-là est morte. Change-la, sinon tu feras tous tes trajets en deuxième."
	if share > 1.25:
		return "Ton moteur va la réduire en miettes. Il t'en faut une plus solide."
	if share > 1.0:
		return "Elle tiendra si tu es doux. Pied au plancher, elle va souffrir."
	return "Elle est à l'aise avec ce moteur."
