extends Node
## La voix des moteurs : chaque pièce qui s'entend la change, le banc la joue, et elle se prépare sans bloquer le jeu.
const Voice := preload("res://scripts/motor/motor_voice.gd")
const Sound := preload("res://scripts/motor/motor_sound.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
const Stand := preload("res://scripts/motor/motor_stand.gd")

var bad := 0

func check(what: String, ok: bool, more := "") -> void:
	print("%s  %s%s" % ["OK    " if ok else "ÉCHEC ", what, "  (%s)" % more if more != "" else ""])
	bad += int(not ok)

## Part d'une fréquence dans une boucle.
func part(x: PackedFloat32Array, f: float) -> float:
	var a := Vector2.ZERO
	var all := 0.0
	for i in x.size():
		a += Vector2(cos(TAU * f * i / Voice.SR), sin(TAU * f * i / Voice.SR)) * x[i]
		all += x[i] * x[i]
	return a.length_squared() * 2.0 / x.size() / maxf(all, 1e-9)

func with(code: String, changes: Dictionary) -> Dictionary:
	var b := Build.fresh(code)
	for id: String in changes:
		if changes[id] == "":
			b["parts"].erase(id)
		else:
			b["parts"][id] = Build.new_part(b, id, changes[id])
	return b

func _ready() -> void:
	var plain := Voice.recipe(with("sr20det", {}))
	for change: Array in [["silencieux", ""], ["silencieux", "sport"], ["filtre", "cornets"], ["ligne", ""]]:
		check("%s « %s » : la voix change" % change, Voice.recipe(with("sr20det", {change[0]: change[1]})) != plain)
	var hidden := with("sr20det", {})
	hidden["parts"]["coussinets"]["cond"] = 0.6
	check("les coussinets ne s'entendent pas", Voice.recipe(hidden) == plain)
	# la note de chaque moteur : combien d'explosions par tour
	for c: Array in [["e7f", 2.0], ["2jz", 3.0], ["1uz", 4.0], ["1lr", 5.0], ["1gz", 6.0], ["13b", 2.0]]:
		var x := Voice.loop(Voice.recipe(Build.fresh(c[0])), 3000.0, true)
		var note := 0.0
		for k in [1.0, 2.0, 3.0]:
			note += part(x, 50.0 * float(c[1]) * k)
		check("%s chante sur %d explosions par tour" % c, note > 0.35, "%d %% du son" % roundi(note * 100.0))
	var boxer := Voice.loop(Voice.recipe(Build.fresh("ej20")), 2000.0, true)
	var even := Voice.loop(Voice.recipe(with("ej20", {"collecteur": "direct"})), 2000.0, true)
	var odd := func(x: PackedFloat32Array) -> float: return part(x, 50.0) + part(x, 116.67) + part(x, 150.0) + part(x, 183.33)
	check("le boxer gronde, et devient lisse avec des tubes égaux", odd.call(boxer) > 3.0 * odd.call(even), "%.3f puis %.3f" % [odd.call(boxer), odd.call(even)])
	var stand := Stand.new()
	add_child(stand)
	stand.show_engine(with("sr20det", {"silencieux": ""}))
	stand.wake(true)
	var start := Time.get_ticks_usec()
	stand.sound.prepare(stand.b)
	check("préparer la voix ne bloque pas le jeu", Time.get_ticks_usec() - start < 60000, "%d ms" % ((Time.get_ticks_usec() - start) / 1000))
	stand.start_engine()
	var t := 0.0
	while (stand.sound.voice.is_empty() or not stand.run.on) and t < 15.0:
		OS.delay_msec(4)                     # la voix se fabrique en temps réel, même quand l'essai va plus vite que la montre
		await get_tree().process_frame
		t += get_process_delta_time()
	await get_tree().create_timer(0.5).timeout
	var playing := func() -> int: return (stand.sound._on + stand.sound._off).filter(func(p: AudioStreamPlayer3D) -> bool: return p.playing).size()
	check("il tourne et on l'entend", stand.run.on and playing.call() >= 1, "%d boucles, %d tr/min" % [playing.call(), stand.run.rpm])
	var seen := {"pop": 0, "blow": 0}
	stand.popped.connect(func(_f: float) -> void: seen["pop"] += 1)
	stand.blew_off.connect(func(_f: float) -> void: seen["blow"] += 1)
	stand.run.load_nm = 120.0
	stand.gas = 1.0
	await get_tree().create_timer(1.6).timeout
	check("jamais plus de quatre boucles à la fois", playing.call() <= 4 and playing.call() >= 1, str(playing.call()))
	stand.run.load_nm = 0.0
	stand.gas = 0.0
	await get_tree().create_timer(1.0).timeout
	check("pied levé : décharge du turbo et détonations", seen["pop"] > 0 and seen["blow"] > 0, str(seen))
	stand.halt()
	await get_tree().create_timer(2.5).timeout
	check("arrêté, il se tait", playing.call() == 0, str(playing.call()))
	print("%d échec(s)" % bad)
	get_tree().quit(bad)
