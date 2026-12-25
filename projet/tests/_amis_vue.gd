extends Node
## Photos de la partie entre amis : les amis sont simulés dans la même copie du jeu.
var main: Node
var out := ""
var fakes := {}                          # numéro -> [place, orientation, au volant]
var running := {}                        # numéro -> [avance sur le tracé, points par seconde, écart]
var pilot: AIDriver


func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func _physics_process(_delta: float) -> void:
	if main == null or main.online == null or Engine.get_physics_frames() % 4 != 0:
		return
	for id: int in running:
		if main.race.state in ["running", "done"]:
			running[id][0] += running[id][1] / 30.0
		var path: PackedVector3Array = main.race.path
		var i := int(running[id][0])
		var a := path[posmod(i, path.size())]
		var b := path[posmod(i + 1, path.size())]
		var way := (b - a).normalized()
		fakes[id] = [a.lerp(b, running[id][0] - floorf(running[id][0])) + way.cross(Vector3.UP) * running[id][2], atan2(-way.x, -way.z), true]
	for id: int in fakes:
		var f: Array = fakes[id]
		var b := CarState.write(main.car, main.online.clock, f[2], false)
		b[1] = (b[1] & ~1) | int(f[2])
		for i in 3:
			b.encode_float(8 + i * 4, (f[0] as Vector3)[i])
			b.encode_s16(28 + i * 2, 0)
			b.encode_s16(34 + i * 2, 0)
		var q := Quaternion(Vector3.UP, f[1])
		b.encode_s16(20, 0)
		b.encode_s16(22, roundi(q.y * 32767.0))
		b.encode_s16(24, 0)
		b.encode_s16(26, roundi(q.w * 32767.0))
		main.online._on_state(id, b)
		if not f[2]:
			main.online._on_state(id, RemotePlayer.write_walk(main.online.clock, f[3], f[4], 0.0))


func shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])
	print("photo ", n)
	RenderingServer.render_loop_enabled = false


func friend(id: int, title: String, car_id: String, look: Dictionary, person: Dictionary, wreck := false) -> void:
	main.online.link.cards[id] = {"nom": title}
	main.online._on_player_in(id)
	var p: RemotePlayer = main.online.players[id]
	p.dress(person)
	var full := State.entry_look(State.used_car(car_id, 0.95)) if not wreck else State.wreck_look(car_id)
	full.merge(look, true)
	p.describe({"id": car_id, "slots": State.wreck_slots(car_id) if wreck else State.stock_slots(car_id, 0.98, 0.0), "look": full, "impacts": State.wreck_impacts(car_id) if wreck else []})


func ground(x: float, z: float) -> Vector3:
	return Vector3(x, main.world.ground_at(x, z) + 0.05, z)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://vue_amis.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 4:
		await get_tree().process_frame
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	main._on_new_game("citadine", Humanoid.known("Kévin"))
	main.world.weather.running = false
	main.world.weather.set_hour(17.6)
	await wait(0.5)
	main.set_player_name("Lucas")
	if "seul" in args:
		main._open_online()
		await wait(0.2)
		main.online.scout.stop()
		main.online.scout.rooms = [{"name": "Nina", "players": 2, "version": main.online.link.version, "address": "192.168.1.20:24545", "key": ""},
			{"name": "Karim", "players": 1, "version": "0.3.1", "address": "192.168.1.31:24545", "key": ""}]
		main.online.scout.changed.emit()
		await wait(0.2)
		await shot("ecran_seul")
		main.modal.close()
	main.online.link.mode = "host"
	main.online.link.me = 1
	main.online.link.cards = {1: {"nom": "Lucas"}}
	main.online._on_opened()
	friend(2, "Nina", "tsubame", {"paint": Color(0.55, 0.02, 0.03), "stickers": Livery.preset("rallye", 7)}, Humanoid.known("Nina"))
	friend(3, "Karim", "coupe", {}, Humanoid.known("Karim"), true)
	friend(4, "Théo", "levant", {"paint": Color(0.01, 0.05, 0.30)}, Humanoid.known("Bernard"))
	main.online.link.pings = {2: 24, 3: 41, 4: 87}
	var at := ground(-75, 58)
	fakes = {2: [ground(-79.5, 51), PI, true], 3: [ground(-71.0, 50), PI + 0.25, false, ground(-73.1, 49.2), -PI * 0.6], 4: [ground(-66.4, 47), PI - 0.2, true]}
	main.online.players[3].doing = "bricole"
	await wait(2.0)
	if "ensemble" in args:
		main.online.rdv.code = "KXRTBNWE"
		main.online.rdv.role = "hote"
		main.online.rdv.reachable = true
		main._open_online()
		await wait(0.7)
		await shot("ecran_ensemble")
		main.modal.close()
	if "garage" in args:
		main.avatar.global_position = ground(-75.6, 60.2)
		main.avatar.body.rotation.y = 0.0
		main.camera.yaw = 0.0
		main.camera.pitch = -0.12
		main.camera.snap()
		await wait(1.0)
		await shot("garage")
	if "messages" in args:
		main.avatar.global_position = ground(-75.6, 60.2)
		main.avatar.body.rotation.y = 0.0
		main.camera.yaw = 0.0
		main.camera.pitch = -0.12
		main.camera.snap()
		await wait(0.5)
		main.online._on_message(2, "dit", "Salut !")
		main.online.say("Je répare mon épave au garage")
		main.online._on_message(3, "dit", "J'ai trouvé un moteur à la casse de Gérard, viens voir avant qu'il le vende !")
		await wait(0.4)
		await shot("messages")
		main.chat.open()
		main.chat._line.text = "J'arrive, garde-le-moi"
		main.online.contest.offers = [{"n": 7, "id": "montee", "mise": 100, "egal": true, "comble": true, "niveau": 0, "chef": 2, "reste": 21.0}]
		await wait(0.3)
		await shot("invitation")
		main.chat.close()
		main.online.contest.offers = []
	if "atelier" in args:
		main.online._on_message(2, "dit", "Salut !")
		main.online._on_message(3, "dit", "J'ai trouvé un moteur à la casse de Gérard, viens voir avant qu'il le vende !")
		main._open_workshop()
		await wait(0.6)
		await shot("atelier")
		main.modal.close()
	if "menus" in args:
		main.open_contest("course", {"mise": 100, "egal": true, "comble": true})
		await wait(0.2)
		await shot("reglages")
		main.online.contest.propose("course", 0, true, true)
		main.online.contest.answers = {2: "oui", 3: "attend", 4: "a une voiture qui ne démarre pas"}
		main.online.contest.changed.emit()
		await wait(0.2)
		await shot("attente")
		main.modal.close()
	if "course" in args:
		main.traffic.set_open(false)
		var contest: Contest = main.online.contest
		var d := {"n": 5, "id": "course", "mise": 100, "egal": true, "comble": true, "niveau": 1, "chef": 2, "grille": [4, 2, 0, 1], "force": 0.9}
		State.money = 480
		d["pilotes"] = main.events.cast_pilots("course", 1, 0.9, 1)
		main.race.prepare("course", 1, 4)
		var n: int = main.race.path.size()
		main.race.abort()
		running = {4: [n - 2.0, 6.4, -2.1], 2: [n - 2.0, 6.9, 2.1]}
		contest._begin(d)
		await wait(2.0)
		contest._arrived[2] = true
		contest._arrived[4] = true
		await wait(2.4)
		await shot("grille")
		pilot = AIDriver.new()
		add_child(pilot)
		pilot.setup(main.car, main.race.path, main.race.player.index, main.race.closed, main.race.road)
		pilot.a_lat = 8.0
		pilot.a_brake = 7.0
		while main.race.state != "running":
			await get_tree().physics_frame
		pilot.active = true
		main.race.player.car.controlled = false
		await wait(6.0)
		main.online._on_message(2, "dit", "Trop facile !")
		await shot("course")
		var t: float = main.race.time
		main.race.learn(contest._of(2), {"fini": t + 0.2})
		main.race.player.done = t + 0.9
		await wait(2.2)
		await shot("resultat")
	if "carte" in args:
		main._open_map()
		await wait(0.3)
		await shot("carte")
		main.modal.close()
	if "route" in args:
		main._set_driving(true)
		var a := Vector3(-60, 0.2, 14.2)
		main.car.teleport(Transform3D(Basis(Vector3.UP, -PI * 0.5), a))
		fakes = {2: [ground(-44, 14.2), -PI * 0.5, true], 3: [ground(-25, 9.8), PI * 0.5, true], 4: [ground(20, 14.2), -PI * 0.5, true]}
		main.camera.snap()
		await wait(1.5)
		await shot("route")
	OS.kill(OS.get_process_id())
