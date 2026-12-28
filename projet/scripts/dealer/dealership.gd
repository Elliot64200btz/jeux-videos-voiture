extends Node3D
## La concession de Grandval : voitures exposées, Solène, commande, essai, reprise et livraison. Le bâtiment est dans world/city_showroom.gd.

const Showroom := preload("res://scripts/world/city_showroom.gd")
const Order := preload("res://scripts/dealer/order.gd")
const Configurator := preload("res://scripts/dealer/configurator.gd")
const Rig := preload("res://scripts/motor/motor_rig.gd")
const Build := preload("res://scripts/motor/motor_build.gd")

## Voitures exposées : place et cap.
const SHOW := {
	"raiju": [Showroom.STAGE, 2.5], "pivert": [Vector3(638.6, Showroom.FLOOR, 314.6), 2.2], "levant2": [Vector3(649.6, Showroom.FLOOR, 315.8), -2.5],
}
const HANDOVER := Vector3(658.0, Showroom.FLOOR - 0.02, 292.0)      # dans l'allée du parking, devant l'atelier
const SELLER := Vector3(659.7, Showroom.FLOOR, 303.4)
const NEAR := 170.0                      # les voitures arrivent dans le hall quand on approche, et repartent au-delà
const FAR := 260.0
const LINES := [
	"Prenez votre temps, les clés sont dessus. Enfin, presque.", "La Raiju ? Trois cylindres, et elle en remontre à des six cylindres.",
	"La Pivert, c'est celle que tout le monde achète. Et personne ne le regrette.", "La Levant II, moteur à plat, propulsion : on n'en fait plus beaucoup, des comme ça.",
]

var game: Node
var hall: Showroom
var seller: NPC
var cars := {}
var _motor: Rig
var _wait := 0.0
var _asked := false


func setup(owner_: Node, showroom: Showroom) -> void:
	game = owner_
	hall = showroom
	hall.watched = game.avatar
	seller = NPC.new()
	seller.position = SELLER
	seller.rotation.y = PI / 2
	add_child(seller)
	seller.setup(Humanoid.known("Solène"), "Solène")
	seller.player = game.avatar


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.3
	var here: Vector3 = game._player_position()
	var d := Vector2(here.x - Showroom.GATE, here.z - Showroom.STAGE.z).length()
	if d > FAR and not cars.is_empty():
		for id: String in cars:
			cars[id].queue_free()
		cars.clear()
		_asked = false
		if _motor != null:
			_motor.queue_free()
			_motor = null
	elif d < NEAR:
		_stock()
	if _motor != null:
		_motor.visible = d < 45.0                  # invisible de la rue


## Une chose à la fois, préparée en arrière-plan : la voiture qui arrive ne doit pas saccader.
func _stock() -> void:
	if not _asked:
		_asked = true
		for id: String in SHOW:
			ResourceLoader.load_threaded_request("res://assets/cars/%s.glb" % id)
		return
	for id: String in SHOW:
		if not cars.has(id) and ResourceLoader.load_threaded_get_status("res://assets/cars/%s.glb" % id) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			ResourceLoader.load_threaded_get("res://assets/cars/%s.glb" % id)
			_put(id)
			return
	if _motor == null and cars.size() == SHOW.size():
		_motor = Rig.new()
		add_child(_motor)
		_motor.show_build(Build.fresh("g16e"))
		(_motor.groups["banc"] as Node3D).visible = false
		_motor.position = Showroom.MOTOR + Vector3(0, 0.88, 0)
		_motor.rotation.y = -2.2
		_no_shadow(_motor)


## Sous un toit, l'ombre du soleil ne se voit pas, et elle fait dessiner chaque pièce une deuxième fois.
func _no_shadow(what: Node3D) -> void:
	for g: Node in what.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _put(id: String) -> void:
	var c := ParkedCar.new()
	add_child(c)
	var e := Order.entry(Order.plain(id))
	e["plate"] = "GR-%s-AL" % str(Data.CARS[id]["power"]).pad_zeros(3)
	c.setup(id, e["slots"], State.entry_look(e))
	c.position = SHOW[id][0]
	c.rotation.y = SHOW[id][1]
	_no_shadow(c)
	cars[id] = c
	var tag := JobProps.text(self, "%s\n%d ch      à partir de %s €" % [Data.CARS[id]["name"], int(Data.CARS[id]["power"]), Shops.spaced(int(Data.CARS[id]["price"]))],
		c.position + Vector3(0, float(c.info["height"]) + 0.42, 0), 0.0, 0.10, Color(0.96, 0.95, 0.92), 14.0, "large")
	tag.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	tag.outline_size = 14


## Ce qu'on peut faire ici, à pied : [texte, action] ou [].
func offer(at: Vector3) -> Array:
	if at.distance_to(seller.global_position) < 3.0:
		return ["Parler à Solène", _talk]
	for id: String in cars:
		var c: ParkedCar = cars[id]
		var local := c.global_transform.affine_inverse() * at
		if absf(local.x) < 2.2 and absf(local.z) < float(c.info["half_length"]) + 1.3 and absf(local.y) < 3.0:
			return ["Configurer : %s" % Data.CARS[id]["name"], configure.bind(id)]
	return []


func _talk() -> void:
	seller.converse(6.0)
	var m := Modal.new("Solène", "« %s »" % LINES.pick_random(), 620.0, 330.0)
	game._open_modal(m)
	for id: String in Order.models():
		m.add_button("%s, dès %s €" % [Data.CARS[id]["name"], Shops.spaced(int(Data.CARS[id]["price"]))], configure.bind(id))
	m.add_text("Tu choisis la teinte, les jantes, la sellerie et l'équipement, tu peux l'essayer cinq minutes, et je reprends ton ancienne voiture.")


func configure(id: String, order := {}) -> void:
	if not cars.has(id):
		return
	game._open_modal(Configurator.new(self, id, game.camera, order))
	game.hud.visible = false
	game.avatar.body.visible = false


## L'essai se fait avec la voiture de démonstration : aux couleurs du catalogue, avec les options choisies.
func try_out(o: Dictionary) -> void:
	var e := Order.entry(o)
	e["odometer"] = 640.0
	var feet := Transform3D(Basis(Vector3.UP, PI), Showroom.FRONT + Vector3(0, 0.05, -1.2))
	game.trial.begin(e, Data.CARS[o["id"]]["name"], Transform3D(Basis(Vector3.UP, PI / 2), HANDOVER), feet, _back.bind(o))


func _back(bill: int, o: Dictionary) -> void:
	var paid := mini(bill, State.money)
	if paid > 0:
		State.add_money(-paid, "Dégâts pendant l'essai")
	var m := Modal.new("Retour d'essai", "", 600.0, 220.0)
	game._open_modal(m)
	m.add_text("« Pas une rayure, bravo ! Alors, elle vous plaît ? »" if bill == 0 else "« Aïe. Il y a %d € de réparations à votre charge. À part ça, elle vous plaît ? »" % bill if paid == bill else
		"« Aïe… Vous n'avez pas de quoi tout régler ? On oublie le reste, mais soyez prudent la prochaine fois ! »", UIKit.TEXT)
	m.add_button("Revoir ma configuration", configure.bind(o["id"], o), cars.has(o["id"]))


## Voitures que la concession peut reprendre : [libellé, indice] ; -1 : celle avec laquelle on est venu.
func trades() -> Array:
	var out: Array = []
	if game.car.global_position.distance_to(Showroom.FRONT) < 90.0:
		game._pack()
		out.append([Data.CARS[State.car_id]["name"] + ", garée devant", -1, Order.trade_value(State.pack_car())])
	for i in State.garage.size():
		out.append([Data.CARS[State.garage[i]["car_id"]]["name"] + ", dans ton garage", i, Order.trade_value(State.garage[i])])
	return out


## trade : indice de la voiture reprise, ou -2. drive : repartir avec ; sinon elle attend au garage. Renvoie un refus, ou "".
func buy(o: Dictionary, trade: int, drive: bool) -> String:
	var off := 0
	if trade != -2:
		for t: Array in trades():
			if int(t[1]) == trade:
				off = int(t[2])
	var due := Order.price(o) - off
	if due > State.money:
		return "Il te manque %s €." % Shops.spaced(due - State.money)
	var fresh := Order.entry(o)
	State.add_money(-due, "Achat : %s" % Data.CARS[o["id"]]["name"])
	if trade >= 0:
		State.garage.remove_at(trade)
	State.garage.append(fresh)
	Son.play("ui_argent", -4.0)
	if drive or trade == -1:
		game.change_car(State.garage.size() - 1, Transform3D(Basis(Vector3.UP, PI / 2), HANDOVER))
		if trade == -1:
			State.garage.remove_at(State.garage.size() - 1)
		game.hud.toast("Solène te tend les clés : la %s est à toi !" % Data.CARS[o["id"]]["name"])
	else:
		game.hud.toast("La %s t'attend dans ton garage." % Data.CARS[o["id"]]["name"])
	game._save()
	return ""
