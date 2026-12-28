extends RefCounted
## Le calcul d'un vrai moteur : l'air qu'il avale, l'essence, l'étincelle, les frottements, le turbo et ce que ses pièces supportent.
## « e » est la fiche chiffrée préparée par motor_build.gd (expand) : pièces montées, usure et réglages compris.
## Unités : régimes en tr/min, pressions en bars absolus (sauf « boost », en plus de l'air), débits en kg/s, couple en Nm.

const GAS := 287.0                       # constante de l'air
const AIR := 1.013                       # pression dehors
const ROOM := 293.0                      # 20 °C
const CH := 735.5                        # watts dans un cheval
## ron : résistance au cliquetis ; dose : air pour un kilo de carburant ; heat : énergie par kilo d'air ; cool : degrés gagnés en s'évaporant.
const FUELS := {
	"sp95": {"name": "Sans plomb 95", "ron": 95.0, "dose": 14.7, "heat": 2.93e6, "cool": 0.0, "price": 0},
	"sp98": {"name": "Sans plomb 98", "ron": 98.0, "dose": 14.7, "heat": 2.93e6, "cool": 0.0, "price": 15},
	"e85": {"name": "Superéthanol E85", "ron": 110.0, "dose": 9.8, "heat": 2.95e6, "cool": 18.0, "price": 20},
	"course": {"name": "Essence de course", "ron": 115.0, "dose": 14.3, "heat": 2.97e6, "cool": 4.0, "price": 90},
	"gazole": {"name": "Gazole", "ron": 0.0, "dose": 14.5, "heat": 2.94e6, "cool": 0.0, "price": 0}}


## Valeur d'un réglage à ce régime, entre les colonnes du tableau.
static func at(table: Array, cols: Array, rpm: float) -> float:
	var last := cols.size() - 1
	if rpm <= cols[0]:
		return table[0]
	for k in last:
		if rpm < cols[k + 1]:
			return lerpf(table[k], table[k + 1], (rpm - cols[k]) / (cols[k + 1] - cols[k]))
	return table[last]


## Part du cylindre qui se remplit selon le régime : maximale là où cames et conduits s'accordent, puis l'air n'a plus le temps d'entrer.
static func breath(tune: float, choke: float, low: float, high: float, lobes: float, rpm: float) -> float:
	var x := rpm / tune
	var d := 1.0 - x
	var ram := 1.0 - (low if d > 0.0 else high) * d * d
	if lobes > 0.0:                      # deux profils de came : le doux en bas, le pointu en haut
		d = 1.0 - x * 1.65
		ram = maxf(ram if rpm > lobes else 0.0, 0.90 - (0.22 if d > 0.0 else 0.30) * d * d)
	var z := rpm / choke                 # à ce régime, les conduits saturent : le débit ne monte plus
	z *= z
	z *= z
	return maxf(0.15, ram) * pow(1.0 + z * z * z, -1.0 / 12.0)


## Air avalé à pleine charge, sans turbo ni bouchon, en kg/s.
static func natural_flow(e: Dictionary, rpm: float) -> float:
	return float(e["ve"]) * float(e["seal"]) * breath(e["tune"], e["choke"], e["low"], e["high"], e["lobes"], rpm) * AIR * 1.0e5 / (GAS * ROOM) * float(e["vd"]) * rpm / 120.0


## Pression que le turbo peut donner quand ce débit le traverse (au-dessus de l'air). now : pression du moment.
static func puff_goal(e: Dictionary, rpm: float, gas: float, now: float) -> float:
	var t: Dictionary = e["turbo"]
	var m := natural_flow(e, rpm) * (AIR + now) / AIR * (0.25 + 0.75 * gas)
	var push := m / (0.4 * float(t["low"]))
	var fill := m / float(t["top"])
	var can := minf(push * push, (float(t["max"]) - 1.0) * sqrt(maxf(0.0, 1.0 - pow(fill, 5.0)) + 0.02))
	var want := at(e["boost"], e["cols"], rpm) if gas > 0.9 else at(e["boost"], e["cols"], rpm) * clampf((gas - 0.25) / 0.65, 0.0, 1.0)
	return clampf(minf(can * AIR, minf(want, float(e["gate"]))), 0.0, 4.5)


## Pression une fois le régime tenu quelques secondes.
static func steady_puff(e: Dictionary, rpm: float, gas := 1.0) -> float:
	if (e["turbo"] as Dictionary).is_empty():
		return 0.0
	var b := 0.02
	for i in 24:
		b = lerpf(b, puff_goal(e, rpm, gas, b), 0.7)
	return b


## Avance qui donne le plus de couple à ce régime.
static func best_spark(e: Dictionary, rpm: float, dense: float) -> float:
	if e["oil"]:
		return 5.0 + 3.0 * rpm / 1000.0
	return float(e["mbt"]) + 10.0 * pow(rpm / 6000.0, 0.7) - 6.0 * (dense - 1.0)


## Degrés d'avance en trop, ou en réserve, avant que le mélange s'enflamme tout seul (0 : juste à la limite de l'avance idéale).
static func margin(e: Dictionary, rpm: float, dense: float, warm: float, lam: float) -> float:
	if e["oil"]:
		return 9.0
	var f: Dictionary = FUELS[e["fuel"]]
	return 4.0 + 1.1 * (float(f["ron"]) - 95.0) - 2.6 * (float(e["cr"]) - 10.0) - 15.0 * (dense - 1.0) - 0.22 * (warm - 298.0) \
		+ 35.0 * (0.88 - minf(lam, 1.0)) + 2.2 * (rpm - 4000.0) / 1000.0 - 0.15 * (float(e["bore"]) - 86.0) + float(e["calm"])


## Un point de fonctionnement complet. gas : accélérateur de 0 à 1 ; puff : pression du turbo à cet instant (-1 : la calculer).
static func point(e: Dictionary, rpm: float, gas := 1.0, puff := -1.0) -> Dictionary:
	var f: Dictionary = FUELS[e["fuel"]]
	var oil: bool = e["oil"]
	var turbo: Dictionary = e["turbo"]
	var blown := not turbo.is_empty()
	if puff < 0.0:
		puff = steady_puff(e, rpm, gas)
	var free := natural_flow(e, rpm)
	var share := free / float(e["flow"])                     # débit rapporté à celui du moteur d'origine à pleine puissance
	var warm := ROOM
	var dense := 1.0
	var back := AIR
	var m := free
	var fill := 0.0
	for i in 3:                                              # bouchons et chaleur dépendent du débit, qui dépend d'eux
		var q := m / float(e["flow"])
		var before := AIR - float(e["filter"]) * q * q
		var inside := before
		warm = ROOM
		if blown:
			fill = m / float(turbo["top"])
			var ratio := (before + puff) / before
			var eta := clampf(float(turbo["eta"]) - 0.9 * pow(fill - 0.60, 2.0) - 0.05 * maxf(0.0, ratio - float(turbo["ease"])), 0.42, 0.80)
			var hot := ROOM * (1.0 + (pow(ratio, 0.286) - 1.0) / eta)
			warm = hot - float(e["ic"]) * (hot - ROOM)
			inside = before + puff - float(e["ic_dp"]) * q * q
		if not oil and gas < 0.999:                          # papillon : il ne laisse passer qu'un certain débit, quel que soit le régime
			var through := free * (1.0 + puff) / (float(e["nat"]) * (0.011 + 5.0 * pow(gas, 1.7)))
			inside /= sqrt(1.0 + through * through)
		warm += 5.0 - float(f["cool"]) - float(e["spray"])
		dense = inside / AIR
		back = AIR + float(e["line"]) * q * q
		if blown:
			back = maxf(back, back - AIR + (AIR + puff) * (0.82 + 0.95 * fill * fill * float(turbo["pinch"])))
		var choke := 1.0 - 0.10 * clampf(back / maxf(0.3, inside) - 1.0, -0.25, 2.0) * (1.0 + 0.4 * float(e["cam"]))
		m = free * inside / AIR * ROOM / warm * choke * (1.0 + float(e["header"]))
	# --- le mélange ---
	var stroke_air := m * 120.0 / rpm / float(e["n"])        # kilos d'air par cylindre et par cycle
	var lam := 1.0
	var fuel := 0.0
	var need := 0.0
	if oil:
		var most := at(e["dose"], e["cols"], rpm) * 1.0e-6
		need = most * gas * float(e["n"]) * rpm / 120.0
		if e.has("smoke"):                                   # gestion d'origine : pas plus de gazole que l'air n'en brûle
			need = minf(need, m / (float(e["smoke"]) * float(f["dose"])))
		fuel = minf(need, minf(float(e["inj"]), float(e["pump"])))
		lam = m / maxf(1.0e-7, fuel * float(f["dose"]))
	else:
		lam = lerpf(1.0, at(e["lam"], e["cols"], rpm), clampf((gas - 0.55) / 0.35, 0.0, 1.0))
		if float(e["blind"]) > 0.0:                          # calculateur qui ne sait pas que le moteur a changé
			var was: Dictionary = e["was"]
			var old := float(was["ve"]) * breath(was["tune"], was["choke"], was["low"], was["high"], was["lobes"], rpm) * (AIR + at(was["puff"], e["cols"], rpm))
			var new := float(e["ve"]) * float(e["seal"]) * breath(e["tune"], e["choke"], e["low"], e["high"], e["lobes"], rpm) * (AIR + puff)
			lam *= clampf(1.0 + (new / old - 1.0) * float(e["blind"]), 0.94, 1.7)
		lam += float(e["air_leak"]) * (1.3 - gas)
		need = m / (lam * float(f["dose"]))
		fuel = minf(need, minf(float(e["inj"]), float(e["pump"])))
		if fuel < need:                                      # injecteurs ou pompe à fond : le mélange s'appauvrit
			lam = m / (fuel * float(f["dose"]))
	# --- la combustion ---
	var best := best_spark(e, rpm, dense)
	var adv := at(e["adv"], e["cols"], rpm)
	if gas < 0.9 and not oil:
		adv = lerpf(best, adv, clampf((gas - 0.3) / 0.6, 0.0, 1.0))
	var limit := best + margin(e, rpm, dense, warm, lam)
	var knock := maxf(0.0, adv - limit) if not oil else maxf(0.0, adv - best - 8.0)
	if gas < 0.4:
		knock = 0.0
	if e["ear"] and knock > 0.0:                             # capteur de cliquetis : il retire de l'avance, dans la limite de ce qu'il sait faire
		var cut := minf(knock, 6.0)
		adv -= cut
		knock -= cut * 0.9
	var off := adv - best
	var spark := maxf(0.25, 1.0 - 0.0006 * off * off - (0.012 * knock if not oil else 0.0))
	var burn := 1.0
	var skip := 0.0                                          # ratés : part des explosions qui ne se font pas
	if oil:
		burn = minf(1.0, lam / 1.04) * (1.0 - 0.32 * clampf(1.40 - lam, 0.0, 0.6))
	elif lam <= 1.0:
		burn = 1.03 - 1.6 * (lam - 0.87) * (lam - 0.87)
		skip = clampf((0.66 - lam) * 3.0, 0.0, 0.7)
	else:
		burn = 1.003 / lam
		skip = clampf((lam - 1.22) * 3.5, 0.0, 0.8)
	if not oil:
		skip = maxf(skip, clampf((dense - float(e["spark_max"])) * 1.4, 0.0, 0.8))     # la pression souffle l'étincelle
	skip = maxf(skip, float(e["weak"]))
	var eff := float(e["eff"]) * (1.0 - pow(float(e["cr"]), -0.27)) * (1.0 - 0.10 * exp(-rpm / 1500.0))
	var heat := m * float(f["heat"]) * burn if not oil else fuel * float(f["dose"]) * float(f["heat"]) * burn
	var float_ := maxf(0.0, rpm / float(e["float"]) - 1.0)   # les soupapes ne retombent plus à temps
	var work := heat * eff * spark * (1.0 - skip) * maxf(0.2, 1.0 - 5.0 * float_)
	# --- ce qui se perd ---
	var piston := 2.0 * float(e["stroke"]) * rpm / 60.0
	var drag := (0.62 + 0.115 * rpm / 1000.0 + 0.0033 * piston * piston) * float(e["fric"])
	if e["rot"]:
		drag = (0.72 + 0.16 * rpm / 1000.0) * float(e["fric"])
	elif oil:
		drag += 0.40
	var inside_now := dense * AIR
	var pump := clampf(back - inside_now, -0.4, 3.0) * 0.8
	var lost := (drag + pump) * 1.0e5 * float(e["vd"]) / (4.0 * PI)
	var omega := rpm * PI / 30.0
	var nm := work / omega - lost
	var burnt := fuel * float(f["dose"]) * float(f["heat"])
	var egt := 0.0
	if oil:
		egt = 210.0 + 560.0 / maxf(0.8, lam) * (0.55 + 0.45 * gas) + 40.0 * (dense - 1.0) - 7.0 * off
	else:
		egt = 690.0 + 26.0 * rpm / 1000.0 - 270.0 * absf(lam - 1.02) - 6.0 * off + 34.0 * (dense - 1.0) - 330.0 * (1.0 - gas)
	return {"rpm": rpm, "nm": nm, "ch": nm * omega / CH, "boost": puff, "dense": dense, "lam": lam, "adv": adv, "best": best, "limit": limit, "knock": knock,
		"egt": egt, "warm": warm - 273.0, "air": m, "fuel": fuel, "duty": need / minf(float(e["inj"]), float(e["pump"])), "skip": skip, "float": float_,
		"heat": burnt * 0.27 + maxf(0.0, lost) * omega * 0.3, "back": back, "fill": fill, "share": share, "ve": m / (AIR * 1.0e5 / (GAS * ROOM) * float(e["vd"]) * rpm / 120.0)}


## Efforts rapportés à ce que chaque pièce supporte : au-dessus de 1, elle s'abîme.
static func strain(e: Dictionary, p: Dictionary, water := 90.0) -> Dictionary:
	var nm := absf(float(p["nm"]))
	var rpm := float(p["rpm"])
	var knock := float(p["knock"])
	var hot := maxf(0.0, water - 112.0) * 0.02
	var out := {}
	var pull := rpm / float(e["rev_rods"])
	out["bielles"] = maxf(nm / float(e["hold_rods"]), pull * pull)
	var burning := maxf(0.0, float(p["egt"]) - float(e["egt_max"])) / 220.0
	out["pistons"] = nm / float(e["hold_pistons"]) * (1.0 + 0.05 * knock) + knock * 0.055 + burning + hot
	out["joint"] = nm / float(e["hold_gasket"]) * (1.0 + 0.04 * knock) + hot * 1.4
	pull = rpm / float(e["rev_crank"])
	out["vilebrequin"] = maxf(nm / float(e["hold_crank"]), pull * pull)
	out["bloc"] = nm / float(e["hold_block"])
	out["coussinets"] = maxf(nm / float(e["hold_bearings"]), rpm / float(e["rev_oil"]))
	if not e["rot"]:
		out["soupapes"] = rpm / (float(e["float"]) * 1.045)
	if not (e["turbo"] as Dictionary).is_empty():
		var t: Dictionary = e["turbo"]
		out["turbo"] = maxf((AIR + float(p["boost"])) / AIR / (float(t["max"]) * 1.02), float(p["fill"]) / 1.06)
	return out


## Réglages prudents pour ces pièces : le mélange, puis toute l'avance possible sans cliquetis. spare : degrés gardés en réserve.
static func auto_map(e: Dictionary, spare := 2.0) -> Dictionary:
	var lam := []
	var adv := []
	var blown := not (e["turbo"] as Dictionary).is_empty()
	for rpm: float in e["cols"]:
		var puff := steady_puff(e, rpm)
		var l := 0.88
		if blown:
			l = clampf(0.87 - 0.065 * puff, 0.76, 0.87)
		lam.append(snappedf(l, 0.01))
		if e["oil"]:
			adv.append(snappedf(best_spark(e, rpm, 1.0), 0.5))
			continue
		adv.append(l)                                        # rempli juste après, une fois le mélange connu partout
	if not e["oil"]:
		var probe := e.duplicate()
		probe["lam"] = lam
		probe["adv"] = lam.duplicate()
		probe["blind"] = 0.0
		probe["ear"] = false
		var cols: Array = e["cols"]
		var step: float = cols[1] - cols[0]
		for k in cols.size():
			var most := 45.0
			for near: float in ([0.0, -0.5, -0.25, 0.25, 0.5] if blown else [0.0]):      # le turbo peut se réveiller entre deux colonnes
				var rpm := maxf(700.0, float(cols[k]) + near * step)
				var p := point(probe, rpm)
				most = minf(most, float(p["limit"]) - spare)
				if near == 0.0:
					most = minf(most, p["best"])
			adv[k] = snappedf(clampf(most, -5.0, 45.0), 0.5)
	return {"lam": lam, "adv": adv}


## Gazole par coup, régime par régime, pour que l'air suffise à tout brûler (lam : 1,28 presque sans fumée).
static func smoke_dose(e: Dictionary, lam: float) -> Array:
	return (e["cols"] as Array).map(func(rpm: float) -> float:
		var air := float(point(e, rpm)["air"]) * 120.0 / rpm / float(e["n"])
		var most := minf(float(e["inj"]), float(e["pump"])) * 120.0 / rpm / float(e["n"]) * 0.97
		return snappedf(minf(air / (lam * float(FUELS["gazole"]["dose"])), most) * 1.0e6, 0.1))


## Un passage complet au banc, sans la mise en température : une ligne par régime.
static func sweep(e: Dictionary, from: float, to: float, count := 24) -> Array:
	var out := []
	for k in count:
		out.append(point(e, lerpf(from, to, k / float(count - 1))))
	return out


static func peaks(rows: Array) -> Dictionary:
	var out := {"nm": 0.0, "nm_rpm": 0.0, "ch": 0.0, "ch_rpm": 0.0}
	for p: Dictionary in rows:
		if p["nm"] > out["nm"]:
			out["nm"] = p["nm"]
			out["nm_rpm"] = p["rpm"]
		if p["ch"] > out["ch"]:
			out["ch"] = p["ch"]
			out["ch_rpm"] = p["rpm"]
	return out
