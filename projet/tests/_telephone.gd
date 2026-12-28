extends Node3D
## Photos du téléphone dans le vrai jeu. -- <dossier> [applis…]

const PhoneBook := preload("res://scripts/phone/phone_book.gd")
const Phone := preload("res://scripts/phone/phone.gd")
var folder := ""


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _shot(n: String) -> void:
	await _wait(6)
	RenderingServer.render_loop_enabled = true
	for i in 2:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [folder, n], 0.9)
	RenderingServer.render_loop_enabled = false
	print("photo ", n, " ", Time.get_ticks_msec())


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	folder = args[0]
	State.save_path = "user://photo_telephone.json"
	DirAccess.remove_absolute(State.save_path)
	OS.set_environment("RG_RENDEZVOUS", "http://127.0.0.1:9")
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait(5)
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	main._on_new_game("citadine", Humanoid.random_look())
	main.world.weather.running = false
	main.world.weather.set_hour(15.0)
	main.world.weather.choose("clair", true)
	await _wait(30)
	main.story = null
	main.avatar.global_position = Vector3(-58, 0.1, 46)
	main.camera.yaw = 0.9
	main.camera.snap()
	main.set_player_name("Moi")
	State.money = 640
	PhoneBook.note_text("Marcel", "Ton radiateur fuit, passe me voir avant de monter au col.", false)
	PhoneBook.note_text("Paulette", "J'ai un coup de feu aujourd'hui : tournée du pain, payée moitié plus. Tu viens ?")
	State.add_money(64, "Tournée du pain et des journaux")
	State.add_money(-38, "Essence, Relais 107")
	State.add_money(-120, "Pièces neuves")
	var post: Node = main.courier
	post.file = "user://photo_amis.json"
	post._key = Crypto.new().generate_rsa(1024)
	post.number = "KDFTPLRA"
	post._card = PackedByteArray([1])
	post.set_process(false)
	post.friends = [{"number": "ABCDEFGH", "name": "Léa", "key": PackedByteArray(), "card": PackedByteArray(), "shown": {"on": true, "at": post.now(), "code": "QRSTUVWX", "crowd": 3, "version": GameVersion.ONLINE}},
		{"number": "HJKLMNPQ", "name": "Tom", "key": PackedByteArray(), "card": PackedByteArray(), "shown": {}}]
	post.asks = [{"number": "ZYXWVUTS", "name": "Nico", "pub": PackedByteArray()}]
	post.threads = {"ABCDEFGH": [{"mine": false, "text": "On roule ce soir ? J'ai enfin fini mon turbo.", "at": post.now() - 400, "id": "a", "got": true}, {"mine": true, "text": "J'arrive ! Je finis la tournée du pain et je te rejoins au relais.", "at": post.now() - 200, "id": "b", "got": true}]}
	post.unread = {"ABCDEFGH": 1}
	var shots := {"accueil": ["", null], "amis": ["amis", null], "ami": ["amis", "ABCDEFGH"], "messages": ["messages", null], "fil": ["messages", "ABCDEFGH"], "boulots": ["boulots", null], "boulot": ["boulots", "bread"],
		"annonces": ["annonces", null], "annonce": ["annonces", PhoneBook.ads()[0]], "carte": ["carte", null], "compte": ["compte", null], "meteo": ["meteo", null], "photo": ["photo", null], "marcel": ["marcel", null]}
	print("prêt ", Time.get_ticks_msec())
	if not "decor" in args:
		main.world.visible = false
		var sky := main.get_viewport().get_camera_3d()
		sky.environment = Environment.new()
		sky.environment.background_mode = Environment.BG_COLOR
		sky.environment.background_color = Color(0.45, 0.52, 0.58)
	main.open_phone()
	await _wait(12)
	for n: String in shots:
		if args.size() > 1 and not n in args:
			continue
		main.modal.go(shots[n][0], shots[n][1])
		await _shot(n)
	OS.kill(OS.get_process_id())
