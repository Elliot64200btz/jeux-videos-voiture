extends Modal
## Configurateur de la concession : on tourne autour de la voiture exposée, chaque choix se voit aussitôt, le prix suit.

const Order := preload("res://scripts/dealer/order.gd")
const PAGES := ["Couleur", "Jantes", "Intérieur", "Équipement"]
const VIEWS := {"Couleur": [Vector3(0.95, 0.30, -1.0), 5.6], "Jantes": [Vector3(-1.0, 0.10, -0.22), 2.7], "Intérieur": [Vector3(-1.0, 0.46, 0.05), 2.7],
	"Équipement": [Vector3(-0.85, 0.32, 1.0), 5.6]}

var order := {}
var page := "Couleur"
var _place: Node                         # la concession
var _car: ParkedCar
var _rig: CameraRig
var _old_mode := ""
var _panel: PanelContainer
var _list: VBoxContainer
var _total: Label
var _wallet: Label
var _tabs := {}


func _init(place: Node, id: String, rig: CameraRig, wanted := {}) -> void:
	super("", "", 100.0, 100.0)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_place = place
	_car = place.cars[id]
	_rig = rig
	order = Order.plain(id)
	order.merge(wanted, true)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_panel = UIKit.panel(Color(0.045, 0.055, 0.075, 0.93), 14)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	var title := UIKit.label(Data.CARS[id]["name"], 22, UIKit.ORANGE)
	title.clip_text = true
	box.add_child(title)
	var tabs := GridContainer.new()
	tabs.columns = 2
	tabs.add_theme_constant_override("h_separation", 5)
	tabs.add_theme_constant_override("v_separation", 5)
	Retouche.strip(tabs, box)
	for p: String in PAGES:
		var b := UIKit.button(p, _go.bind(p), true, 14)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 150
		tabs.add_child(b)
		_tabs[p] = b
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 5)
	scroll.add_child(_list)
	_total = UIKit.label("", 22)
	box.add_child(_total)
	_wallet = UIKit.label("", 14, UIKit.MUTED)
	box.add_child(_wallet)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	for b: Button in [UIKit.button("L'essayer", _try_out, true, 16), UIKit.button("Commander", _checkout, true, 16)]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	box.add_child(UIKit.button("Fermer  (Échap)", close, true, 15))


func _ready() -> void:
	_old_mode = _rig.mode
	_rig.mode = "atelier"
	_rig.clear_of = _car
	var half: float = _car.info["half_length"]
	_rig.keep_clear = AABB(Vector3(-1.1, 0.0, -half), Vector3(2.2, float(_car.info["height"]), half * 2.0))
	_rig.start_orbit(_car.global_position + Vector3.UP * 0.7)
	_edges()
	Plateforme.resized.connect(_edges)
	Plateforme.pinched.connect(_rig.zoom_orbit)
	_show()
	_go(page)


func _edges() -> void:
	var b := Plateforme.borders()
	_panel.offset_left = 16.0 + b.x
	_panel.offset_top = 16.0 + b.y
	_panel.offset_right = 396.0 + b.x
	_panel.offset_bottom = -16.0 - b.w


func _process(delta: float) -> void:
	_rig.shift = lerpf(_rig.shift, _panel.offset_right / maxf(1.0, size.x), minf(1.0, delta * 6.0))
	Plateforme.orbit(_rig, delta)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
		_rig.turn_orbit(-event.relative.x * 0.008, event.relative.y * 0.006)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_rig.zoom_orbit(0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1)


func _unhandled_input(event: InputEvent) -> void:
	var step := Plateforme.tab_step(event)
	if step == 0:
		super(event)
		return
	get_viewport().set_input_as_handled()
	_go(PAGES[posmod(PAGES.find(page) + step, PAGES.size())])
	(_tabs[page] as Button).grab_focus()


func close() -> void:
	var e := Order.entry(Order.plain(order["id"]))
	_dress(e)
	for n: String in _car.model.opening:
		_car.model.opening[n] = 0.0
	_rig.mode = _old_mode
	_rig.clear_of = null
	_rig.keep_clear = AABB()
	_rig.shift = 0.0
	_rig.snap()
	super.close()


func _dress(e: Dictionary) -> void:
	e["plate"] = _car.model.plate_text
	_car.dress(e["slots"], State.entry_look(e))


## Voiture et prix à jour.
func _show() -> void:
	_dress(Order.entry(order))
	_total.text = "%s €" % Shops.spaced(Order.price(order))
	_wallet.text = "Tu as %s €" % Shops.spaced(State.money)


func _go(name_: String) -> void:
	page = name_
	for p: String in _tabs:
		_tabs[p].modulate = Color(1.0, 0.78, 0.42) if p == page else Color.WHITE
	for n: String in _car.model.opening:
		_car.model.opening[n] = 1.0 if page == "Intérieur" and n == "door_l" else 0.0
	var at := Vector3(0, 0.62, 0)
	if page == "Jantes":
		at = _car.model.wheel_positions()[0] + Vector3(0, 0.33, 0)
	elif page == "Intérieur":
		at = Vector3(-0.15, 0.78, 0.05)
	var v: Array = VIEWS[page]
	var d := (_car.global_basis * (v[0] as Vector3)).normalized()
	_rig.focus = _car.global_transform * at
	_rig.set_orbit(atan2(d.x, d.z), asin(d.y), v[1])
	_fill()


func _choose(key: String, value: Variant) -> void:
	order[key] = value
	Son.play("ui_clic", -8.0, 1.0, "Interface")
	_show()
	_fill()


func _fill() -> void:
	_chosen = Retouche.row_of(_list)
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var id: String = order["id"]
	match page:
		"Couleur":
			var paints := {"De série": Data.CARS[id]["paint"]}
			paints.merge(Data.PAINT_COLORS)
			_head("Teinte", "de série, ou %d €" % Order.PAINT_EXTRA)
			_swatches("paint", paints)
			_head("Finition")
			for f: String in Order.FINISH:
				_option("finish", f, Data.FINISHES[f]["name"], Order.FINISH[f])
			_head("Décor", "%d €" % Order.STRIPE)
			for s: String in Data.STRIPES:
				_option("stripes", int(Data.STRIPES[s]), s, Order.STRIPE if int(Data.STRIPES[s]) > 0 else 0)
			if int(order["stripes"]) > 0:
				_head("Couleur du décor")
				_swatches("second", Data.PAINT_COLORS)
		"Jantes":
			_head("Modèle")
			for r: String in CarModel.RIMS:
				if r != "tole":
					_option("rim_style", r, CarModel.RIMS[r], 0 if r == Data.CARS[id]["rim"] else Order.RIM_STYLE)
			_head("Couleur", "alu, ou %d €" % Order.RIM_COLOR)
			_swatches("rim", Data.RIM_COLORS)
		"Intérieur":
			_head("Sellerie", "tissu gris, ou %d €" % Order.SEAT)
			_swatches("seat", Data.SEAT_COLORS)
			_head("Vitres")
			for t: String in Data.TINTS:
				_option("tint", Data.TINTS[t], t, Order.TINT[Data.TINTS[t]])
		"Équipement":
			_head("Posé à l'usine")
			for p: String in Order.packs(id):
				var on: bool = p in order["packs"]
				var b := UIKit.button("%s  %s, %d €" % ["☑" if on else "☐", Order.PACKS[p][0], int(Order.PACKS[p][1])], _toggle.bind(p), true, 15)
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				_list.add_child(b)
			_list.add_child(UIKit.wrapped("Tout peut aussi se monter plus tard, à l'atelier.", 14))
	if Plateforme.input == Profil.MANETTE:
		Retouche.focus_again(_list, _chosen)


func _toggle(p: String) -> void:
	var packs: Array = (order["packs"] as Array).duplicate()
	if p in packs:
		packs.erase(p)
	else:
		packs.append(p)
	_choose("packs", packs)


func _head(text: String, note := "") -> void:
	_list.add_child(UIKit.label(text + ("   " + note if note != "" else ""), 16, UIKit.ORANGE))


func _option(key: String, value: Variant, text: String, cost: int) -> void:
	var b := UIKit.button("%s%s" % [text, ", %d €" % cost if cost > 0 else ""], _choose.bind(key, value), true, 15)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if order[key] == value:
		b.modulate = Color(1.0, 0.78, 0.42)
	_list.add_child(b)


func _swatches(key: String, choices: Dictionary) -> void:
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_list.add_child(grid)
	for name_: String in choices:
		var b := Button.new()
		b.custom_minimum_size = Vector2(62, 34)
		b.tooltip_text = name_
		var on: bool = order[key] == choices[name_]
		for state: String in ["normal", "hover", "pressed", "focus"]:
			var s := UIKit.style(choices[name_], 7, 4)
			s.set_border_width_all(3 if on or state != "normal" else 0)
			s.border_color = UIKit.ORANGE if on and state == "normal" else Color.WHITE
			b.add_theme_stylebox_override(state, s)
		b.pressed.connect(_choose.bind(key, choices[name_]))
		grid.add_child(b)


func _try_out() -> void:
	var o := order
	var place := _place
	close()
	place.try_out(o)


# --- Bon de commande ----------------------------------------------------------------------------------

func _checkout() -> void:
	var o := order
	var place := _place
	var game: Node = place.game
	close()
	var m := Modal.new("Bon de commande", "", 640.0, 430.0)
	game._open_modal(m)
	_bill(m, place, o, -2)


static func _bill(m: Modal, place: Node, o: Dictionary, trade: int) -> void:
	m.clear()
	m.set_subtitle("Tu as %s €." % Shops.spaced(State.money))
	var due := Order.price(o)
	for line: Array in Order.lines(o):
		m.add_text("%s : %s €" % [line[0], Shops.spaced(int(line[1]))], UIKit.TEXT)
	var list: Array = place.trades()
	for t: Array in list:
		var on := int(t[1]) == trade
		if on:
			due -= int(t[2])
			m.add_text("Reprise : %s, moins %s €" % [t[0], Shops.spaced(int(t[2]))], UIKit.ORANGE)
			m.add_button("Garder finalement ma voiture", _bill.bind(m, place, o, -2))
	if trade == -2:
		for t: Array in list:
			m.add_button("Faire reprendre : %s (%s €)" % [t[0], Shops.spaced(int(t[2]))], _bill.bind(m, place, o, int(t[1])))
	m.content.add_child(UIKit.label("À payer : %s €" % Shops.spaced(due), 24, UIKit.ORANGE))
	var ok := due <= State.money
	m.add_button("Payer et repartir avec", _pay.bind(m, place, o, trade, true), ok)
	if trade != -1:
		m.add_button("Payer et la faire livrer dans ton garage", _pay.bind(m, place, o, trade, false), ok)
	if not ok:
		m.add_text("Il te manque %s €. Les petits boulots, les courses et la vente d'une voiture aident." % Shops.spaced(due - State.money))
	m.add_button("← Revoir la configuration", place.configure.bind(o["id"], o))


static func _pay(m: Modal, place: Node, o: Dictionary, trade: int, drive: bool) -> void:
	m.close()
	var no: String = place.buy(o, trade, drive)
	if no != "":
		place.game.hud.toast(no)
