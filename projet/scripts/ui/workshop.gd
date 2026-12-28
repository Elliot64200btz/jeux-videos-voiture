class_name Workshop
extends Modal
## Atelier en 3D : on tourne autour de la voiture, on choisit une pièce, on dévisse, on revisse,
## et au garage on repeint, on change les jantes, on redresse la tôle.

signal part_installed(slot: String)

const TABS := ["Moteur", "Réglages moteur", "Châssis", "Électricité", "Tôlerie", "Peinture", "Autocollants", "Jantes", "Intérieur", "Entretien"]
const SHORT := {"Réglages moteur": "Réglages"}    # le nom entier ne tient pas sur l'onglet
const GARAGE_ONLY := ["Peinture", "Autocollants", "Jantes", "Intérieur"]
const BY_HAND := ["weeds", "wheel"]      # entretien possible n'importe où, sans le garage
const LISTS := {
	"Moteur": ["engine", "air_filter", "spark_plugs", "turbo", "exhaust", "radiator"],
	"Châssis": ["tires", "brakes", "suspension"],
	"Électricité": ["battery", "alternator", "headlight_l", "headlight_r", "taillight_l", "taillight_r"],
	"Tôlerie": ["hood", "bumper_f", "fender_l", "fender_r", "door_l", "door_r", "door_rl", "door_rr", "trunk", "bumper_r", "spoiler"],
}
## Direction de la caméra (repère de la voiture, l'avant est vers -Z), distance, et ouvrants à ouvrir.
const VIEWS := {
	"Moteur": [Vector3(-0.42, 0.85, -0.95), 2.7, ["hood"]],
	"Réglages moteur": [Vector3(-0.42, 0.85, -0.95), 2.7, ["hood"]],
	"Châssis": [Vector3(-1.0, 0.16, -0.55), 3.3, []],
	"Électricité": [Vector3(0.45, 0.42, -1.0), 3.7, ["hood"]],
	"Tôlerie": [Vector3(-0.95, 0.38, -0.95), 5.6, []],
	"Peinture": [Vector3(0.95, 0.30, -1.0), 5.8, []],
	"Autocollants": [Vector3(-1.0, 0.20, -0.12), 5.9, []],
	"Jantes": [Vector3(-1.0, 0.10, -0.22), 2.6, []],
	"Intérieur": [Vector3(-1.0, 0.46, 0.05), 2.7, ["door_l"]],
	"Entretien": [Vector3(-0.75, 0.42, -1.0), 5.8, []],
}
const BOLTS := {"engine": 6, "air_filter": 2, "spark_plugs": 4, "turbo": 4, "exhaust": 3, "radiator": 4, "tires": 4, "brakes": 4,
	"suspension": 4, "battery": 2, "alternator": 3, "headlight_l": 3, "headlight_r": 3, "taillight_l": 3, "taillight_r": 3, "hood": 4,
	"trunk": 4, "bumper_f": 4, "bumper_r": 4, "fender_l": 4, "fender_r": 4, "door_l": 4, "door_r": 4, "door_rl": 4, "door_rr": 4, "spoiler": 4}
const HELP := {
	"engine": "Il brûle l'essence pour faire tourner les roues. Usé, il perd de la force ; préparé, il respire mieux et monte plus haut dans les tours.",
	"air_filter": "Il nettoie l'air qu'avale le moteur. Bouché, le moteur s'essouffle : c'est la pièce la moins chère pour regagner des chevaux.",
	"spark_plugs": "Leur étincelle enflamme le mélange d'air et d'essence. Usées, le moteur a des ratés et cale.",
	"turbo": "Une turbine poussée par les gaz d'échappement, qui gave le moteur d'air. Beaucoup de puissance, avec un petit retard.",
	"exhaust": "Il évacue les gaz brûlés et étouffe le bruit. En version sport, le moteur respire mieux et chante plus fort.",
	"radiator": "L'eau y abandonne la chaleur du moteur. Percé, l'aiguille de température grimpe jusqu'à la panne.",
	"tires": "Ton seul contact avec la route. Lisses, ils freinent mal et glissent, surtout sous la pluie.",
	"brakes": "Des plaquettes serrent un disque. Fatigués, la distance d'arrêt s'allonge dangereusement.",
	"suspension": "Ressorts et amortisseurs gardent les pneus plaqués au sol. Morts, la voiture rebondit et se couche dans les virages.",
	"battery": "Elle fournit le courant du démarreur, et des phares quand le moteur est coupé.",
	"alternator": "Entraîné par le moteur, il recharge la batterie en roulant. S'il lâche, elle se vide.",
	"headlight": "Indispensable la nuit, et obligatoire pour s'aligner au départ des courses.",
	"taillight": "Pour qu'on te voie freiner. Cassé, les autres réagissent trop tard derrière toi.",
	"hood": "Il protège le moteur. Tordu, il vibre et peut s'ouvrir.",
	"bumper": "Il encaisse les petits chocs à la place du radiateur et des phares.",
	"fender": "L'aile couvre la roue. Écrasée, elle peut frotter sur le pneu.",
	"door": "Une portière tordue ferme mal et laisse passer le vent.",
	"trunk": "Hayon ou malle : il ferme l'arrière et porte la plaque.",
	"spoiler": "À haute vitesse, il appuie l'arrière sur la route.",
}
const SOUNDS := {"keys": "cliquet", "screwdriver": "tournevis", "plug_wrench": "cliquet", "jack": "cle_choc", "": "tournevis"}
const SERVICES := {"burnt": 350, "weeds": 0, "wash": 0, "rust": 40, "dents": 90, "glass": 35, "caps": 20, "wheel": 20, "align": 60, "charge": 15}
const PRICES := {"paint": 120, "stickers": 25, "rims": 80, "seat": 60, "tint": 40}
const SIDE_VIEWS := {"cotes": Vector3(-1.0, 0.20, -0.12), "gauche": Vector3(-1.0, 0.20, -0.12), "droite": Vector3(1.0, 0.20, -0.12),
	"dessus": Vector3(-0.25, 1.15, -0.85)}

var rate := 1.0                          # moitié prix au rassemblement du soir

var car: GameCar
var rig: CameraRig
var in_garage := false
var tab := "Moteur"
var selected := ""

var _left: VBoxContainer
var _right: VBoxContainer
var _right_panel: PanelContainer
var _money: Label
var _power: Label
var _say_label: Label
var _tabs := {}
var _overlay: Control
var _meshes := {}
var _glow: StandardMaterial3D
var _hover := ""
var _drag := false
var _travel := 0.0
var _old_mode := ""
var _job := {}                          # démontage ou montage en cours
var _sound: AudioStreamPlayer
var _draft := {}                        # essai de peinture ou de jantes, pas encore payé
var _before := {}
var _lamp: OmniLight3D
var _quote := []                        # devis affiché à droite
var _panel: PanelContainer
var _kept := [[], []]                   # lignes choisies à la manette, à gauche et à droite
var _sticker := -1                      # autocollant choisi, et prise à la souris
var _grab := Vector2.INF

static var _bolt_mesh: ArrayMesh
static var _steel: StandardMaterial3D


func _init(game_car: GameCar, garage: bool, camera_rig: CameraRig = null, first := "Moteur") -> void:
	super("", "", 100.0, 100.0)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	car = game_car
	in_garage = garage
	rig = camera_rig
	tab = first
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.albedo_color = Color(1.0, 0.62, 0.15, 0.20)
	_glow.rim_enabled = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func _ready() -> void:
	if rig != null:
		_old_mode = rig.mode
		rig.mode = "atelier"
		rig.start_orbit(car.global_position + Vector3.UP * 0.7)
	_sound = AudioStreamPlayer.new()
	_sound.bus = "Bruitages"
	add_child(_sound)
	_lamp = OmniLight3D.new()                # baladeuse
	_lamp.light_color = Color(1.0, 0.95, 0.86)
	_lamp.omni_range = 7.0
	_lamp.light_energy = 0.0
	_lamp.shadow_enabled = false
	car.add_child(_lamp)
	_go(tab)
	refresh()
	_edges()
	Plateforme.resized.connect(_edges)
	Plateforme.pinched.connect(_pinch)


## Deux doigts qui s'écartent : on s'approche.
func _pinch(factor: float) -> void:
	if rig != null:
		rig.zoom_orbit(factor)


## Panneaux à l'intérieur des bords : encoche du téléphone, télévision.
func _edges() -> void:
	var b := Plateforme.borders()
	_panel.offset_left = 16.0 + b.x
	_panel.offset_top = 16.0 + b.y
	_panel.offset_right = 396.0 + b.x
	_panel.offset_bottom = -16.0 - b.w
	_right_panel.offset_left = -332.0 - b.z
	_right_panel.offset_right = -16.0 - b.z
	_right_panel.offset_top = 16.0 + b.y
	_say_label.offset_left = 400.0 + b.x
	_say_label.offset_right = -16.0 - b.z
	_say_label.offset_top = -52.0 - b.w
	_say_label.offset_bottom = -b.w
	_fit_right.call_deferred()


## Petit écran : pendant le travail, les panneaux laissent toute la place aux vis.
func _curtain(open: bool) -> void:
	if Plateforme.tight():
		_panel.visible = open
		_right_panel.visible = open and _right.get_child_count() > 0


func _unhandled_input(event: InputEvent) -> void:
	var step := Plateforme.tab_step(event)
	if step == 0:
		super(event)
		return
	get_viewport().set_input_as_handled()
	var open: Array = TABS.filter(func(t: String) -> bool: return not (_tabs[t] as Button).disabled)
	if _job.is_empty():
		_go(open[posmod(open.find(tab) + step, open.size())])
		(_tabs[tab] as Button).grab_focus()


func _build() -> void:
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

	var panel := UIKit.panel(Color(0.045, 0.055, 0.075, 0.93), 14)
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_panel = panel
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := UIKit.label(Data.CARS[car.car_id]["name"], 22, UIKit.ORANGE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	head.add_child(title)
	_money = UIKit.label("", 20)
	head.add_child(_money)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	Retouche.strip(grid, box)
	for t in TABS:
		var b := UIKit.button(SHORT.get(t, t), _go.bind(t), in_garage or not t in GARAGE_ONLY, 13)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 112
		b.clip_text = true
		b.tooltip_text = "" if in_garage or not t in GARAGE_ONLY else "Au garage de Marcel"
		grid.add_child(b)
		_tabs[t] = b
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_left = VBoxContainer.new()
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left.add_theme_constant_override("separation", 5)
	scroll.add_child(_left)
	_power = UIKit.wrapped("", 14, UIKit.TEXT)
	_power.visible = not Plateforme.tight()
	box.add_child(_power)
	box.add_child(UIKit.button("Terminer  (Échap)", close, true, 16))

	_right_panel = UIKit.panel(Color(0.045, 0.055, 0.075, 0.93), 14)
	_right_panel.custom_minimum_size.x = 316
	_right_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_right_panel.anchor_left = 1.0
	_right_panel.anchor_right = 1.0
	add_child(_right_panel)
	_right = VBoxContainer.new()
	_right.add_theme_constant_override("separation", 7)
	Retouche.rolling(_right_panel, _right)

	_say_label = UIKit.label("", 18)
	_say_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_say_label.add_theme_constant_override("outline_size", 9)
	_say_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_say_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	add_child(_say_label)


func close() -> void:
	_cancel_job()
	_drop_draft()
	car.model.live_stickers = false
	car.refresh_look()
	_light("", false)
	for n in car.model.opening:
		car.model.opening[n] = 0.0
	if rig != null:
		rig.mode = _old_mode
		rig.snap()
	if is_instance_valid(_lamp):
		_lamp.queue_free()
	super.close()


# --- Navigation ---------------------------------------------------------------------------------

func _go(name_: String) -> void:
	if not _job.is_empty():
		return
	_drop_draft()
	tab = name_
	selected = ""
	_sticker = -1
	car.model.live_stickers = tab == "Autocollants"
	car.refresh_look()
	for t in _tabs:
		_tabs[t].modulate = Color(1.0, 0.78, 0.42) if t == tab else Color.WHITE
	_look_at_tab()
	if is_inside_tree():
		refresh()


func _look_at_tab() -> void:
	if rig == null:
		return
	var v: Array = VIEWS[tab]
	var half: float = car.info["half_length"]
	var at := Vector3(0, 0.62, 0)
	match tab:
		"Moteur":
			at = Vector3(0, 0.72, -half + 0.55)
		"Électricité":
			at = Vector3(0, 0.62, -half + 0.35)
		"Châssis", "Jantes":
			at = car.model.wheel_positions()[0] + Vector3(0, 0.33, 0)
		"Intérieur":
			at = Vector3(-0.15, 0.78, 0.05)
	for n in car.model.opening:
		car.model.opening[n] = 1.0 if n in v[2] else 0.0
	_aim(at, v[0], v[1])


## Place la caméra : point visé et direction dans le repère de la voiture.
func _aim(at: Vector3, from: Vector3, distance: float) -> void:
	if rig == null:
		return
	var d := (car.global_basis * from).normalized()
	rig.focus = car.global_transform * at
	rig.set_orbit(atan2(d.x, d.z), asin(d.y), distance)


func _center_of(slot: String) -> Vector3:
	if slot in ["tires", "brakes", "suspension"]:
		return car.model.wheel_positions()[0] + Vector3(-0.05, float(car.info["tire_radius"]), 0)
	var node: MeshInstance3D = car.model.nodes.get(slot)
	if node == null:
		return Vector3(0, 0.6, 0)
	return _in_car(node) * node.mesh.get_aabb().get_center()


func _in_car(node: Node3D) -> Transform3D:
	return car.global_transform.affine_inverse() * node.global_transform


func _select(slot: String) -> void:
	if not _job.is_empty():
		return
	selected = slot
	Son.play("ui_clic", -8.0, 1.0, "Interface")
	_look_at_slot(slot)
	refresh()
	if Plateforme.input == Profil.MANETTE:           # la suite se passe à droite : démonter, remplacer, acheter
		(func() -> void:
			var next := Retouche.first_button(_right_panel)
			if next != null:
				next.grab_focus()).call_deferred()


func _look_at_slot(slot: String) -> void:
	var c := _center_of(slot)
	var half: float = car.info["half_length"]
	for n in car.model.opening:
		car.model.opening[n] = 1.0 if (n == "hood" and slot in CarModel.UNDER_HOOD) or n == slot else 0.0
	if car.model.opening.has(slot):                  # ouvrants : on vise les charnières
		var hinge: Vector3 = car.model._rest[slot].origin
		if slot == "hood":
			_aim(Vector3(0, hinge.y, hinge.z - 0.35), Vector3(-0.85, 0.50, -0.55), 3.0)
		elif slot == "trunk":
			_aim(Vector3(0, hinge.y - 0.1, hinge.z + 0.25), Vector3(-0.75, 0.55, 0.85), 3.0)
		else:
			_aim(Vector3(hinge.x, 0.66, hinge.z + 0.12), Vector3(signf(hinge.x), 0.24, 0.75), 2.3)
	elif slot in CarModel.UNDER_HOOD:
		_aim(c, Vector3(-0.30 + c.x * 0.4, 1.0, -0.85), 1.75)
	elif slot in ["tires", "brakes", "suspension"]:
		_aim(c, Vector3(-1.0, 0.16, -0.30), 1.9)
	elif slot == "exhaust":
		_aim(Vector3(0.3, 0.32, half - 0.3), Vector3(0.45, 0.10, 1.0), 2.2)
	else:
		var side := signf(c.x) if absf(c.x) > 0.35 else -0.45
		_aim(c, Vector3(side * (1.0 if absf(c.z) < half * 0.75 else 0.55), 0.26, clampf(c.z / half, -1.0, 1.0)), 2.7)


# --- Panneaux --------------------------------------------------------------------------------------

func _color_for(cond: float) -> Color:
	return Color(0.45, 0.88, 0.45) if cond >= 0.65 else (Color(0.96, 0.82, 0.30) if cond >= 0.4 else Color(0.98, 0.42, 0.30))


func _has_tool(slot: String) -> bool:
	var tool_id: String = Data.PARTS[slot]["tool"]
	return in_garage or tool_id == "" or State.tools.has(tool_id)


func summary() -> String:
	var hp := int(round(float(car.info["power"]) * car.engine_factor()))
	var grip := int(round(car.grip_value() / 2.05 * 100.0))
	var brakes := int(round((0.75 + 0.5 * car.cond("brakes") if car.is_sport("brakes") else 0.45 + 0.55 * car.cond("brakes")) * 100.0))
	var cooling := int(round(car.cond("radiator") * 100.0))
	return "%d ch sur %d   ·   adhérence %d %%   ·   freins %d %%   ·   refroidissement %d %%" % [hp, int(car.info["power"]), grip, brakes, cooling]


func _wipe(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func refresh() -> void:
	_kept = [Retouche.row_of(_left), Retouche.row_of(_right)]
	_money.text = "%s €" % Shops.spaced(State.money)
	_power.text = summary()
	_wipe(_left)
	_wipe(_right)
	_quote = []
	match tab:
		"Peinture":
			_paint_panel()
		"Autocollants":
			_sticker_panel()
		"Jantes":
			_rim_panel()
		"Intérieur":
			_inside_panel()
		"Entretien":
			_care_panel()
		"Réglages moteur":
			var panel := TunePanel.new()
			_left.add_child(panel)
			panel.setup(car, func() -> void: _power.text = summary())
		_:
			_part_list()
	_right_panel.visible = _right.get_child_count() > 0
	_fit_right.call_deferred()
	_focus_first.call_deferred()


## Le panneau de droite épouse son contenu, une fois les textes mis à la ligne.
func _fit_right() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if is_instance_valid(_right_panel):
		_right_panel.offset_bottom = _right_panel.offset_top + _right_panel.get_combined_minimum_size().y


func _focus_first() -> void:
	if _job.is_empty() and get_viewport() != null and get_viewport().gui_get_focus_owner() == null:
		if Retouche.focus_again(_left, _kept[0]) or Retouche.focus_again(_right, _kept[1]):
			return
		for b in _left.find_children("*", "Button", true, false):
			if not b.disabled:
				b.grab_focus()
				return


func _part_list() -> void:
	for slot in LISTS[tab]:
		if not slot in Data.car_slots(car.car_id):
			continue
		var part = State.slots.get(slot)
		var spare := State.inventory.filter(func(p): return p["type"] == slot)
		var best := 0.0
		for p in spare:
			best = maxf(best, float(p["cond"]) + (0.35 if p["tier"] == "sport" else 0.0))
		var now := 0.0 if part == null else float(part["cond"]) + (0.35 if part["tier"] == "sport" else 0.0)
		var b := UIKit.button(Data.PARTS[slot]["name"], _select.bind(slot), true, 15)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.mouse_entered.connect(_light.bind(slot, true))
		b.mouse_exited.connect(_light.bind(slot, false))
		if slot == selected:
			b.add_theme_stylebox_override("normal", UIKit.style(Color(0.50, 0.28, 0.06, 0.96), 8, 7))
		var tag := UIKit.label("absent" if part == null else "%d %%%s" % [int(float(part["cond"]) * 100.0), " sport" if part["tier"] == "sport" else ""], 14,
			UIKit.MUTED if part == null and slot in ["turbo", "spoiler"] else (Color(0.98, 0.42, 0.30) if part == null else _color_for(part["cond"])))
		if best > now + 0.02:
			tag.text += "   ▲"                 # mieux dans le coffre
		tag.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tag.offset_right = -10
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tag)
		_left.add_child(b)
	_left.add_child(UIKit.wrapped("Clique une pièce dans la liste ou sur la voiture. Clic maintenu : tourner. Molette : s'approcher.   ▲ : tu as mieux dans ton coffre.", 13))
	if selected != "":
		_part_card(selected)


func _part_card(slot: String) -> void:
	var info: Dictionary = Data.PARTS[slot]
	var part = State.slots.get(slot)
	_right.add_child(UIKit.label(info["name"], 21, UIKit.ORANGE))
	if part == null:
		_right.add_child(UIKit.label("Emplacement vide", 16, Color(0.98, 0.42, 0.30)))
	else:
		var cond: float = part["cond"]
		_right.add_child(UIKit.label("%s, %s (%d %%)" % [str(info.get(part["tier"], "d'origine")), Data.condition_word(cond), int(cond * 100.0)], 16, _color_for(cond)))
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size.y = 8
		bar.value = cond * 100.0
		bar.add_theme_stylebox_override("background", UIKit.style(Color(0.15, 0.16, 0.18), 4, 0))
		bar.add_theme_stylebox_override("fill", UIKit.style(_color_for(cond), 4, 0))
		_right.add_child(bar)
	if part != null and part.has("build"):           # moteur construit : tout se passe à l'établi
		_right.add_child(UIKit.wrapped("C'est ton %s, construit pièce par pièce. Pour le réparer, le régler ou le changer : l'établi des moteurs, chez Marcel." % load("res://scripts/motor/motor_specs.gd").spec(part["build"]["code"])["code"], 15, UIKit.TEXT))
		return
	var key := slot
	for k in HELP:
		if slot.begins_with(k):
			key = k
	_right.add_child(UIKit.wrapped(HELP.get(key, ""), 14))
	var tool_id: String = info["tool"]
	var able := _has_tool(slot)
	if tool_id != "":
		_right.add_child(UIKit.label("Outil : %s %s" % [Data.TOOLS[tool_id]["name"].to_lower(), "✓" if able else "(manque : en vente chez Marcel)"], 14, UIKit.TEXT if able else Color(0.98, 0.42, 0.30)))
	if part != null and not info.get("swap_only", false):
		_right.add_child(UIKit.button("Démonter", _begin.bind(slot, -1), able, 16))
	for i in State.inventory.size():
		var p: Dictionary = State.inventory[i]
		if p["type"] == slot:
			_right.add_child(UIKit.button("%s : %s, %d %%" % ["Monter" if part == null else "Remplacer par", str(info.get(p["tier"], "")), int(float(p["cond"]) * 100.0)], _begin.bind(slot, i), able, 15))
	if in_garage:
		var price := Data.part_price(slot, "std", 1.0)
		_right.add_child(UIKit.button("Acheter neuf (%s) : %d €" % [info["std"], price], _buy.bind(slot, price), State.money >= price, 15))
		if slot in Data.PANELS and part != null:
			var bad: bool = float(part["cond"]) < 0.9 or float(part.get("rust", car.look["rust"])) > 0.05 or part.has("paint")
			_right.add_child(UIKit.button("Redresser et repeindre : 30 €", _fix_panel.bind(slot), bad and State.money >= 30, 15))


func _buy(slot: String, price: int) -> void:
	if State.money < price:
		return
	State.add_money(-price, "Pièces neuves")
	State.add_to_inventory(State.make_part(slot, "std", 1.0))
	Son.play("ui_argent", -6.0, 1.0, "Interface")
	say("%s : pièce neuve dans ton coffre, à toi de la monter." % Data.PARTS[slot]["name"])
	refresh()


func say(text: String) -> void:
	Plateforme.write(_say_label, text)


# --- Choisir une pièce sur la voiture ------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_travel = 0.0
				_drag = _job.is_empty() or _bolt_under(event.position) < 0
				if tab == "Autocollants" and _seize(event.position):
					_drag = false
			else:
				if _grab != Vector2.INF:
					_grab = Vector2.INF
					refresh()
				elif _drag and _travel < 6.0 and tab == "Autocollants":
					_drop_at(event.position)
				elif _drag and _travel < 6.0 and _job.is_empty():
					var slot := _pick(event.position)
					if slot != "":
						_pick_tab(slot)
				_drag = false
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP and rig != null:
			rig.zoom_orbit(0.90)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN and rig != null:
			rig.zoom_orbit(1.11)
	elif event is InputEventMouseMotion:
		if _grab != Vector2.INF:
			_slide(event.position)
		elif _drag and rig != null and not Plateforme.pinching():
			_travel += event.relative.length()
			rig.turn_orbit(-event.relative.x * 0.007, event.relative.y * 0.006)
		elif _job.is_empty() and LISTS.has(tab):
			var slot := _pick(event.position)
			if slot != _hover:
				_light(_hover, false)
				_light(slot, true)


func _pick_tab(slot: String) -> void:
	for t in LISTS:
		if slot in LISTS[t]:
			if t != tab:
				_go(t)
			_select(slot)
			return


func _light(slot: String, on: bool) -> void:
	if _hover != "" and car.model.nodes.has(_hover):
		car.model.nodes[_hover].material_overlay = null
	_hover = ""
	if on and slot != "" and car.model.nodes.has(slot):
		car.model.nodes[slot].material_overlay = _glow
		_hover = slot


## Pièce visible sous le pointeur.
func _pick(at: Vector2) -> String:
	if rig == null or not LISTS.has(tab):
		return ""
	var from := rig.cam.project_ray_origin(at)
	var dir := rig.cam.project_ray_normal(at)
	var best := INF
	var found := ""
	for n in car.model.nodes:
		var node: MeshInstance3D = car.model.nodes[n]
		if not node.visible or node.mesh == null or n in ["far", "fond", "floor", "boot", "bay"]:
			continue
		var inv := node.global_transform.affine_inverse()
		var a := inv * from
		var d := (inv.basis * dir).normalized()
		if not node.mesh.get_aabb().grow(0.02).intersects_ray(a, d):
			continue
		if not _meshes.has(node.mesh):
			_meshes[node.mesh] = node.mesh.generate_triangle_mesh()
		var hit: Dictionary = (_meshes[node.mesh] as TriangleMesh).intersect_ray(a, d)
		if hit.is_empty():
			continue
		var far := from.distance_to(node.global_transform * (hit["position"] as Vector3))
		if far < best:
			best = far
			found = n
	for p in car.model.wheel_positions():
		var c: Vector3 = car.global_transform * (p + Vector3(0, float(car.info["tire_radius"]), 0))
		var along := (c - from).dot(dir)
		if along > 0.0 and along < best + 0.1 and c.distance_to(from + dir * along) < float(car.info["tire_radius"]) * 0.95:
			return "tires"
	return found if State.slots.has(found) else ""


# --- Dévisser et revisser --------------------------------------------------------------------------------

static func _hex() -> ArrayMesh:
	if _bolt_mesh == null:
		_steel = StandardMaterial3D.new()
		_steel.albedo_color = Color(0.62, 0.62, 0.60)
		_steel.metallic = 0.9
		_steel.roughness = 0.35
		var st := SurfaceTool.new()
		var head := CylinderMesh.new()
		head.top_radius = 0.0115
		head.bottom_radius = 0.0125
		head.height = 0.010
		head.radial_segments = 6
		head.rings = 1
		var stem := CylinderMesh.new()
		stem.top_radius = 0.006
		stem.bottom_radius = 0.006
		stem.height = 0.034
		stem.radial_segments = 10
		stem.rings = 1
		st.append_from(head, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.005, 0)))
		st.append_from(stem, 0, Transform3D(Basis.IDENTITY, Vector3(0, -0.016, 0)))
		_bolt_mesh = st.commit()
	return _bolt_mesh


## Copie d'une pièce, que l'on peut approcher ou retirer sans toucher à la voiture.
func _ghost(slot: String) -> Node3D:
	var holder := Node3D.new()
	car.add_child(holder)
	if car.model.nodes.has(slot):
		var node: MeshInstance3D = car.model.nodes[slot]
		var copy: MeshInstance3D = node.duplicate()
		copy.material_overlay = null
		copy.visible = true
		holder.add_child(copy)
		copy.global_transform = node.global_transform
		for key in ["part_dent", "panel_color", "panel_rust", "part_worn", "part_glow", "part_offset", "panel_growth", "part_fold"]:
			var v: Variant = node.get_instance_shader_parameter(key)
			if v != null:
				copy.set_instance_shader_parameter(key, v)
	return holder


## Emplacement des vis : [position, direction de sortie], dans le repère de la voiture.
func _spots(slot: String) -> Array:
	var count: int = BOLTS.get(slot, 4)
	var out: Array = []
	if slot in ["tires", "brakes", "suspension"]:
		var c: Vector3 = car.model.wheel_positions()[0] + Vector3(-float(car.info["tire_width"]) * 0.0005 - 0.004, float(car.info["tire_radius"]), 0)
		for k in count:
			var a := TAU * k / count + PI * 0.25
			out.append([c + Vector3(0, sin(a), cos(a)) * 0.054, Vector3.LEFT])
		return out
	if car.model.opening.has(slot):                  # quatre vis de charnière
		var h: Vector3 = car.model._rest[slot].origin
		for k in count:
			if slot == "hood" or slot == "trunk":
				out.append([Vector3([-0.50, -0.42, 0.42, 0.50][k] * float(car.info["width"]) * 0.62, h.y + 0.01, h.z), Vector3.UP])
			else:
				out.append([Vector3(h.x - signf(h.x) * 0.02, [0.43, 0.50, 0.73, 0.80][k], h.z + 0.02), Vector3(signf(h.x) * 0.6, 0, 0.8).normalized()])
		return out
	var node: MeshInstance3D = car.model.nodes[slot]
	var t := _in_car(node)
	var box: AABB = t * node.mesh.get_aabb()
	var eye := car.global_transform.affine_inverse() * (rig.goal_position() if rig != null else car.global_position + Vector3(0, 2, -4))
	var points: Array = []
	for i in node.mesh.get_surface_count():
		var arrays := node.mesh.surface_get_arrays(i)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var step := maxi(1, v.size() / 700)
		for k in range(0, v.size(), step):
			var p := t * v[k]
			var d := (t.basis * n[k]).normalized()
			if d.dot((eye - p).normalized()) > 0.25:        # seulement les faces visibles d'ici
				points.append([p, d])
	if points.is_empty():
		for k in count:
			out.append([box.get_center() + Vector3(0.05 * k - 0.1, box.size.y * 0.5, 0), Vector3.UP])
		return out
	# des points bien écartés les uns des autres, près des bords de la pièce
	var center := box.get_center()
	points.sort_custom(func(a, b): return a[0].distance_squared_to(center) > b[0].distance_squared_to(center))
	out.append(points[mini(points.size() - 1, points.size() / 30)])
	while out.size() < count:
		var best: Array = points[0]
		var best_d := -1.0
		for q in points:
			var d := INF
			for o in out:
				d = minf(d, q[0].distance_to(o[0]))
			d -= q[0].distance_to(center) * 0.25
			if d > best_d:
				best_d = d
				best = q
		out.append(best)
	return out


## index -1 : démontage ; sinon montage de cette pièce du coffre (la pièce en place sort d'abord).
func _begin(slot: String, index: int) -> void:
	if not _job.is_empty() or not _has_tool(slot):
		return
	if not is_inside_tree() or rig == null:
		return
	_light("", false)
	_look_at_slot(slot)
	if car.model.opening.has(slot):
		car.model._open[slot] = 1.0
		car.model._place_panels()
	_job = {"slot": slot, "index": index, "phase": "out" if State.slots.get(slot) != null else "in", "bolts": [], "now": -1, "wait": 0.55, "node": null, "fly": 0.0}
	for box in [_left, _right]:
		for b in box.find_children("*", "Button", true, false):
			b.disabled = true
	_curtain(false)
	_place_bolts()
	Son.play("porte_ouvre" if slot.begins_with("door") else "capot_ouvre" if slot in ["hood", "trunk"] else "ui_clic", -8.0)


func _place_bolts() -> void:
	var slot: String = _job.slot
	var holder := _ghost(slot)
	_job.node = holder
	if car.model.nodes.has(slot):
		car.model.nodes[slot].visible = false
	var screwed := 1.0 if _job.phase == "out" else 0.0
	for s in _spots(slot):
		var bolt := MeshInstance3D.new()
		bolt.mesh = _hex()
		bolt.material_override = _steel
		bolt.layers = 2
		bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(bolt)
		var up: Vector3 = s[1]
		var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.UP).normalized()
		_job.bolts.append({"node": bolt, "at": s[0], "up": up, "basis": Basis(side, up, side.cross(up)), "in": screwed, "goal": 1.0 - screwed})
	_job.fly = 1.0 if _job.phase == "in" else 0.0
	var tool_name: String = Data.TOOLS[Data.PARTS[slot]["tool"]]["name"].to_lower() if Data.PARTS[slot]["tool"] != "" else "à la main"
	say("%s : maintiens le clic sur chaque vis (ou %s).   %s" % ["Dévisse" if _job.phase == "out" else "Revisse", Controls.label("interact"), tool_name])


func _bolt_under(at: Vector2) -> int:
	if _job.is_empty():
		return -1
	var best := -1
	var best_d := maxf(30.0, Plateforme.finger * 0.85)
	for i in _job.bolts.size():
		var b: Dictionary = _job.bolts[i]
		if is_equal_approx(b["in"], b.goal):
			continue
		var d := at.distance_to(rig.cam.unproject_position(b.node.global_position))
		if d < best_d:
			best_d = d
			best = i
	return best


func _process(delta: float) -> void:
	if rig == null:
		return
	var used := _panel.offset_right if _panel.visible else 0.0
	var free := size.x - used + (_right_panel.offset_left if _right_panel.visible else 0.0)
	rig.shift = lerpf(rig.shift, (used + free * 0.5) / maxf(1.0, size.x) * 2.0 - 1.0, minf(1.0, delta * 6.0))
	rig.keep_clear = AABB(Vector3(-float(car.info["width"]) * 0.5 - 0.15, 0.0, -float(car.info["half_length"])), Vector3(float(car.info["width"]) + 0.3, float(car.info["height"]), float(car.info["half_length"]) * 2.0))
	_lamp.light_energy = lerpf(_lamp.light_energy, 1.8 if in_garage else (2.2 if _night() > 0.3 else 0.0), minf(1.0, delta * 3.0))
	_lamp.position = car.global_transform.affine_inverse() * (rig.cam.global_position + Vector3.UP * 0.4)
	Plateforme.orbit(rig, delta)
	_overlay.queue_redraw()
	if _job.is_empty():
		_sound.stop()
		return
	_run_job(delta)


func _night() -> float:
	var w := car.get_parent().get("world") as World
	return w.night if w != null else 0.0


func _run_job(delta: float) -> void:
	var slot: String = _job.slot
	# la pièce s'approche ou s'éloigne
	var away := (_center_of(slot) - Vector3(0, 0.55, 0))
	away.y = maxf(away.y, 0.0) + 0.5
	if slot in ["tires", "brakes", "suspension"]:
		away = Vector3(-1, 0.1, 0)
	away = away.normalized()
	var bolts_done: bool = _job.bolts.all(func(b): return is_equal_approx(b["in"], b.goal))
	if _job.phase == "in" and _job.fly > 0.0:
		_job.fly = maxf(0.0, _job.fly - delta * 2.4)
		if _job.fly == 0.0:
			Son.play("choc_leger_0", -14.0)
	elif _job.phase == "out" and bolts_done:
		if _job.fly == 0.0:
			Son.play("morceau", -12.0)
		_job.fly += delta * 1.9
	var holder: Node3D = _job.node
	var ease_ := smoothstep(0.0, 1.0, _job.fly)
	holder.position = away * ease_ * 0.75
	holder.scale = Vector3.ONE * lerpf(1.0, 0.72, ease_)

	var working := -1
	if not bolts_done and _job.fly == 0.0:
		_job.wait = maxf(0.0, _job.wait - delta)
		if _job.wait == 0.0:
			if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not _drag:
				working = _bolt_under(get_viewport().get_mouse_position())
			elif Input.is_action_pressed("interact"):
				for i in _job.bolts.size():
					if not is_equal_approx(_job.bolts[i]["in"], _job.bolts[i].goal):
						working = i
						break
	if working >= 0:
		var b: Dictionary = _job.bolts[working]
		var time: float = clampf(float(Data.PARTS[slot]["time"]) / _job.bolts.size() * (0.5 if in_garage else 1.0), 0.28, 1.1)
		b["in"] = move_toward(b["in"], b.goal, delta / time)
		if not _sound.playing:
			_sound.stream = Son.stream("cle_choc" if in_garage and Data.PARTS[slot]["tool"] in ["keys", "jack"] else SOUNDS[Data.PARTS[slot]["tool"]])
			_sound.volume_db = -9.0
			_sound.play()
		if is_equal_approx(b["in"], b.goal):
			b["in"] = b.goal
			_sound.stop()
			Son.play("vis_tombe" if _job.phase == "out" else "ui_clic", -10.0, randf_range(0.92, 1.08))
	else:
		_sound.stop()
	_job.now = working
	for b in _job.bolts:
		var out: float = 1.0 - b["in"]
		var node: MeshInstance3D = b.node
		node.visible = b["in"] > 0.02 or _job.phase == "in"
		node.transform = Transform3D(b.basis * Basis(Vector3.UP, out * 14.0), b.at + b.up * (0.002 + out * 0.032))
	if _job.phase == "out" and _job.fly >= 1.0:
		_part_out()
	elif _job.phase == "in" and bolts_done and _job.fly == 0.0:
		_part_in()


func _part_out() -> void:
	var slot: String = _job.slot
	var index: int = _job.index
	_job.node.queue_free()
	if index < 0:
		_job = {}
		_curtain(true)
		_remove(slot)
		say("%s : c'est démonté et rangé dans ton coffre." % Data.PARTS[slot]["name"])
		refresh()
		return
	_job.phase = "in"
	_job.bolts = []
	_job.wait = 0.2
	_place_bolts()


func _part_in() -> void:
	var slot: String = _job.slot
	var index: int = _job.index
	_job.node.queue_free()
	_job = {}
	_curtain(true)
	_install(index)
	Son.play("ui_succes", -8.0, 1.0, "Interface")
	if car.model.opening.has(slot):
		car.model.opening[slot] = 0.0
		Son.play("porte_ferme" if slot.begins_with("door") else "capot_ferme", -6.0)
	say("%s : c'est monté. Beau travail !" % Data.PARTS[slot]["name"])
	refresh()


func _cancel_job() -> void:
	if _job.is_empty():
		return
	if is_instance_valid(_job.node):
		_job.node.queue_free()
	_job = {}
	car.refresh_parts()


func _install(index: int) -> void:
	var part: Dictionary = State.take_part(index)
	var slot: String = part["type"]
	var old = State.slots.get(slot)
	if old != null:
		_keep_window(slot, old)
	State.slots[slot] = part
	_fit_window(slot, part)
	if slot == "tires":
		car.fix_tires()                  # quatre pneus qui tiennent l'air
	if old != null:
		State.inventory.append(old)
	_apply()
	part_installed.emit(slot)


func _remove(slot: String) -> void:
	_keep_window(slot, State.slots[slot])
	State.inventory.append(State.slots[slot])
	State.slots[slot] = null
	_apply()


## Une porte (ou un hayon) se démonte avec sa vitre, intacte ou brisée.
func _keep_window(slot: String, part: Dictionary) -> void:
	var id: int = car.model.window_of(slot)
	if id > 0:
		part["window"] = 1 if car.model.window_broken(id) else 0


func _fit_window(slot: String, part: Dictionary) -> void:
	var id: int = car.model.window_of(slot)
	if id > 0:
		car.model.set_window(id, float(part.get("window", 0)))


func _apply() -> void:
	car.refresh_parts()
	car.retune()
	State.set_look(car.look)
	State.save_game()


func _draw_overlay() -> void:
	if _job.is_empty() or _job.fly > 0.0:
		return
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)
	var ring := maxf(17.0, Plateforme.finger * 0.42)
	for i in _job.bolts.size():
		var b: Dictionary = _job.bolts[i]
		if is_equal_approx(b["in"], b.goal) or rig.cam.is_position_behind(b.node.global_position):
			continue
		var at := rig.cam.unproject_position(b.node.global_position)
		var done: float = absf(b["in"] - (1.0 - b.goal))
		_overlay.draw_arc(at, ring, 0.0, TAU, 28, Color(0, 0, 0, 0.55), 6.0, true)
		_overlay.draw_arc(at, ring, 0.0, TAU, 28, Color(1, 1, 1, 0.35 + 0.4 * pulse), 2.0, true)
		if done > 0.0:
			_overlay.draw_arc(at, ring, -PI / 2, -PI / 2 + TAU * done, 28, UIKit.ORANGE, 5.0, true)


# --- Peinture, jantes, intérieur, entretien -----------------------------------------------------------------

func _try(key: String, value: Variant) -> void:
	var first := _draft.is_empty()
	if not _before.has(key):
		_before[key] = car.look.get(key)
	_draft[key] = value
	car.look[key] = value
	car.refresh_look()
	if first and not _quote.is_empty():
		_draw_quote()                       # le bouton du devis s'allume dès le premier essai


## Remet la voiture comme avant l'essai.
func _drop_draft() -> void:
	if _before.is_empty():
		return
	for key in _before:
		car.look[key] = _before[key]
	_before = {}
	_draft = {}
	car.refresh_look()


func _pay(price: int, sound: String, text: String) -> void:
	if State.money < price or _draft.is_empty():
		return
	State.add_money(-price, "Atelier et peinture")
	if _draft.has("paint") or _draft.has("finish") or _draft.has("stripes") or _draft.has("second"):
		for slot in Data.PANELS:                     # toute la carrosserie passe en cabine
			var part = State.slots.get(slot)
			if part != null:
				part.erase("paint")
				part["rust"] = minf(float(part.get("rust", 0.0)), 0.04)
				part.erase("growth")
		car.look["age"] = 0.0
		car.look["rust"] = minf(float(car.look["rust"]), 0.10)
		car.look["dirt"] = 0.0
		car.look["growth"] = 0.0
	if _draft.has("rim") or _draft.has("rim_style"):
		car.look["lost_caps"] = []
	if _draft.has("seat"):
		car.look["torn"] = 0.0
	_before = {}
	_draft = {}
	car.refresh_look()
	_apply()
	Son.play(sound, -4.0)
	say(text)
	refresh()


func _title(box: Node, text: String) -> void:
	box.add_child(UIKit.label(text, 16, UIKit.ORANGE))


func _swatches(box: Node, choices: Dictionary, key: String) -> void:
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	for name_ in choices:
		var b := Button.new()
		b.custom_minimum_size = Vector2(62, 34)
		b.tooltip_text = name_
		for state in ["normal", "hover", "pressed", "focus"]:
			var s := UIKit.style(choices[name_], 7, 4)
			s.set_border_width_all(0 if state == "normal" else 3)
			s.border_color = Color.WHITE
			b.add_theme_stylebox_override(state, s)
		b.pressed.connect(func(): _try(key, choices[name_]); refresh())
		grid.add_child(b)


## Trois curseurs : teinte, intensité, clarté. N'importe quelle couleur est possible.
func _mixer(box: Node, key: String) -> void:
	var now: Color = car.look[key]
	var hsv := [now.h, now.s, now.v]
	for k in 3:
		var row := HBoxContainer.new()
		box.add_child(row)
		var l := UIKit.label(["Teinte", "Intensité", "Clarté"][k], 14, UIKit.MUTED)
		l.custom_minimum_size.x = 76
		row.add_child(l)
		var s := HSlider.new()
		s.max_value = 1.0
		s.step = 0.005
		s.value = hsv[k]
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.custom_minimum_size.y = 24
		s.value_changed.connect(func(v: float):
			hsv[k] = v
			_try(key, Color.from_hsv(hsv[0], hsv[1], hsv[2])))
		row.add_child(s)


func _choices(box: Node, names: Dictionary, key: String, columns := 2) -> void:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	box.add_child(grid)
	for name_ in names:
		var b := UIKit.button(name_, func(): _try(key, names[name_]); refresh(), true, 14)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 168 if columns == 2 else 110
		b.clip_text = true
		if car.look.get(key) == names[name_]:
			b.modulate = Color(1.0, 0.78, 0.42)
		grid.add_child(b)


func _confirm(price: int, text: String, sound: String, done: String, note := "") -> void:
	_quote = [price, text, sound, done, note]
	_draw_quote()


func _draw_quote() -> void:
	var price: int = _quote[0]
	var text: String = _quote[1]
	var sound: String = _quote[2]
	var done: String = _quote[3]
	_wipe(_right)
	_right.add_child(UIKit.label("Devis", 21, UIKit.ORANGE))
	_right.add_child(UIKit.wrapped("Tu vois déjà le résultat sur la voiture. Rien n'est payé tant que tu ne valides pas." if not _draft.is_empty() else "Choisis à gauche : l'essai est gratuit, tu ne paies qu'en validant.", 14))
	var b := UIKit.button("%s : %d €" % [text, price], _pay.bind(price, sound, done), not _draft.is_empty() and State.money >= price, 16)
	_right.add_child(b)
	if not _draft.is_empty():
		_right.add_child(UIKit.button("Annuler l'essai", func(): _drop_draft(); refresh(), true, 14))
	if State.money < price:
		_right.add_child(UIKit.label("Il te manque %d €." % (price - State.money), 14, Color(0.98, 0.42, 0.30)))
	if _quote[4] != "":
		_right.add_child(UIKit.wrapped(_quote[4], 13))
	_right_panel.visible = true
	_fit_right.call_deferred()


func _paint_panel() -> void:
	_title(_left, "Couleur")
	_swatches(_left, Data.PAINT_COLORS, "paint")
	_mixer(_left, "paint")
	_title(_left, "Finition")
	var finishes := {}
	for id in Data.FINISHES:
		finishes[Data.FINISHES[id]["name"]] = id
	_choices(_left, finishes, "finish", 3)
	_title(_left, "Décor")
	_choices(_left, Data.STRIPES, "stripes")
	_title(_left, "Couleur du décor")
	_swatches(_left, Data.PAINT_COLORS, "second")
	_mixer(_left, "second")
	_confirm(int(PRICES["paint"] * rate), "Peindre la voiture", "peinture", "Une vraie peinture de cabine. Méconnaissable !",
		"La peinture complète recouvre aussi les pièces d'une autre couleur et ponce la rouille légère.")


# --- Autocollants --------------------------------------------------------------------------------------------

func _stickers() -> Array:
	return (car.look.get("stickers", []) as Array).duplicate(true)


func _keep_stickers(list: Array, redraw := true) -> void:
	_try("stickers", list)
	if redraw:
		refresh()


## Change un réglage de l'autocollant choisi.
func _set_sticker(key: String, value: Variant, redraw := false) -> void:
	var list := _stickers()
	if _sticker >= 0 and _sticker < list.size():
		list[_sticker][key] = value
		_keep_stickers(list, redraw)


func _add_sticker(kind: String) -> void:
	var list := _stickers()
	if list.size() >= Livery.MAX:
		say("%d autocollants, c'est complet : retire-en un d'abord." % Livery.MAX)
		return
	list.append(Livery.make(kind))
	_sticker = list.size() - 1
	Son.play("ui_clic", -8.0, 1.0, "Interface")
	_keep_stickers(list)
	_see_sticker()
	say("Attrape-le sur la voiture et fais-le glisser où tu veux.")


func _see_sticker() -> void:
	var list := _stickers()
	if _sticker < 0 or _sticker >= list.size():
		return
	var side: String = list[_sticker]["side"]
	_aim(Vector3(0, 0.66, 0), SIDE_VIEWS[side], 5.9)


## Point de la carrosserie sous le pointeur : [côté, x vers l'arrière, y], ou rien.
func _touch(at: Vector2) -> Array:
	if rig == null:
		return []
	var from := rig.cam.project_ray_origin(at)
	var dir := rig.cam.project_ray_normal(at)
	var best := INF
	var out := []
	for n in car.model.nodes:
		var node: MeshInstance3D = car.model.nodes[n]
		if not node.visible or node.mesh == null or n in ["far", "fond", "floor", "boot", "bay", "interior", "steering"]:
			continue
		var inv := node.global_transform.affine_inverse()
		var a := inv * from
		var d := (inv.basis * dir).normalized()
		if not node.mesh.get_aabb().grow(0.02).intersects_ray(a, d):
			continue
		if not _meshes.has(node.mesh):
			_meshes[node.mesh] = node.mesh.generate_triangle_mesh()
		var hit: Dictionary = (_meshes[node.mesh] as TriangleMesh).intersect_ray(a, d)
		if hit.is_empty():
			continue
		var far := from.distance_to(node.global_transform * (hit["position"] as Vector3))
		if far >= best:
			continue
		best = far
		var to_car := _in_car(node)
		var p: Vector3 = to_car * (hit["position"] as Vector3)
		var normal: Vector3 = (to_car.basis * (hit["normal"] as Vector3)).normalized()
		if absf(normal.x) > absf(normal.y) * 0.9:
			out = ["droite" if p.x > 0.0 else "gauche", p.z, p.y]
		else:
			out = ["dessus", p.z, p.x]
	return out


## Prend l'autocollant sous le pointeur : il suit la souris.
func _seize(at: Vector2) -> bool:
	var spot := _touch(at)
	if spot.is_empty():
		return false
	var list := _stickers()
	var i := Livery.find(list, spot[0], spot[1], spot[2])
	if i < 0:
		return false
	_grab = Vector2(float(list[i]["x"]) - spot[1], float(list[i]["y"]) - spot[2])
	if i != _sticker:
		_sticker = i
		refresh()
	return true


func _slide(at: Vector2) -> void:
	var spot := _touch(at)
	var list := _stickers()
	if spot.is_empty() or _sticker < 0 or _sticker >= list.size():
		return
	var s: Dictionary = list[_sticker]
	if (spot[0] == "dessus") != (s["side"] == "dessus"):
		_grab = Vector2.ZERO                # il passe du flanc au capot, ou l'inverse
		s["side"] = "dessus" if spot[0] == "dessus" else "cotes"
		s["angle"] = 90.0 if spot[0] == "dessus" else 0.0
	elif s["side"] in ["gauche", "droite"] and spot[0] != s["side"]:
		s["side"] = spot[0]
	s["x"] = snappedf(spot[1] + _grab.x, 0.005)
	s["y"] = snappedf(spot[2] + _grab.y, 0.005)
	if s["side"] == "dessus" and absf(s["y"]) < 0.03:
		s["y"] = 0.0                        # s'aligne tout seul au milieu
	_keep_stickers(list, false)


## Clic sans glisser : l'autocollant choisi vient se poser là.
func _drop_at(at: Vector2) -> void:
	if _sticker < 0:
		return
	_grab = Vector2.ZERO
	_slide(at)
	_grab = Vector2.INF
	refresh()


func _sticker_button(s: Dictionary, wide: float, action: Callable, chosen := false) -> Button:
	var b := UIKit.button("", action, true, 13)
	b.custom_minimum_size = Vector2(wide, 46)
	b.tooltip_text = Livery.KINDS[s["kind"]]
	b.add_child(Livery.Icon.new(s))
	if chosen:
		b.add_theme_stylebox_override("normal", UIKit.style(Color(0.62, 0.31, 0.04, 1.0), 8, 7))
	return b


func _flow(box: Node) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 5)
	flow.add_theme_constant_override("v_separation", 5)
	box.add_child(flow)
	return flow


func _slider(box: Node, title: String, low: float, high: float, step: float, value: float, change: Callable) -> void:
	var row := HBoxContainer.new()
	box.add_child(row)
	var l := UIKit.label(title, 14, UIKit.MUTED)
	l.custom_minimum_size.x = 92
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size.y = 24
	s.value_changed.connect(change)
	row.add_child(s)


func _sticker_panel() -> void:
	var list := _stickers()
	if _sticker >= 0 and _sticker < list.size():
		_sticker_settings(list[_sticker], list)
	else:
		_sticker = -1
		_title(_left, "Ajouter")
		var flow := _flow(_left)
		for kind in Livery.KINDS:
			var sample := Livery.make(kind)
			if kind == "texte":
				sample["text"] = "Texte"
			sample["color"] = "f4f4f0" if kind in ["damier", "griffes", "taches"] else sample["color"]
			flow.add_child(_sticker_button(sample, 82.0 if Livery.width_of(sample) > 1.5 else 54.0, _add_sticker.bind(kind)))
	if not list.is_empty():
		_title(_left, "Sur ta voiture  (%d sur %d)" % [list.size(), Livery.MAX])
		var row := _flow(_left)
		for i in list.size():
			row.add_child(_sticker_button(list[i], 82.0 if Livery.width_of(list[i]) > 1.5 else 54.0, func(): _sticker = i; refresh(); _see_sticker(), i == _sticker))
	_confirm(int(PRICES["stickers"] * rate), "Coller tout ça", "frottement", "Bien marouflé, sans une bulle !",
		"Clique sur la voiture pour poser l'autocollant choisi, ou attrape-le et fais-le glisser. Une pièce remplacée perd ses autocollants, jusqu'à la prochaine peinture.")


func _sticker_settings(s: Dictionary, list: Array) -> void:
	var head := HBoxContainer.new()
	_left.add_child(head)
	var name_ := UIKit.label(Livery.KINDS[s["kind"]], 18, UIKit.ORANGE)
	name_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_)
	head.add_child(UIKit.button("Ajouter un autre", func(): _sticker = -1; refresh(), true, 13))
	if s["kind"] in ["texte", "numero"]:
		var line := LineEdit.new()
		line.text = s["text"]
		line.max_length = 28 if s["kind"] == "texte" else 3
		line.placeholder_text = "Écris ici"
		line.add_theme_font_size_override("font_size", 17)
		line.text_changed.connect(func(t: String): _set_sticker("text", t))
		_left.add_child(line)
		var fonts := _flow(_left)
		for id in Livery.FONTS:
			var b := UIKit.button(Livery.FONTS[id], func(): _set_sticker("font", id, true), true, 14)
			b.add_theme_font_override("font", Livery.font(id))
			if s.get("font", "course") == id:
				b.add_theme_stylebox_override("normal", UIKit.style(Color(0.62, 0.31, 0.04, 1.0), 8, 7))
			fonts.add_child(b)
	if not Livery.LOGOS.has(s["kind"]) and s["kind"] != "cocarde":
		_title(_left, "Couleur")
		var colors := GridContainer.new()
		colors.columns = 9
		colors.add_theme_constant_override("h_separation", 5)
		colors.add_theme_constant_override("v_separation", 5)
		_left.add_child(colors)
		for html in ["f4f4f0", "c9ccd0", "6b7078", "101012", "d8261c", "e2430c", "f28a12", "f2c012", "f6e27a",
				"2f9e44", "0b5d3b", "22b8cf", "1c62d6", "0a2458", "7a3fd1", "e8408c", "8a5a34", "b8934a"]:
			var c := Button.new()
			c.custom_minimum_size = Vector2(33, 28)
			for state in ["normal", "hover", "pressed", "focus"]:
				var st := UIKit.style(Color.html(html), 6, 4)
				st.set_border_width_all(3 if state != "normal" or s["color"] == html else 0)
				st.border_color = Color.WHITE
				c.add_theme_stylebox_override(state, st)
			c.pressed.connect(func(): _set_sticker("color", html, true))
			colors.add_child(c)
	_title(_left, "Où")
	var where := _flow(_left)
	for side in Livery.SIDES:
		var b := UIKit.button(Livery.SIDES[side], func(): _move_side(side), true, 13)
		if s["side"] == side:
			b.add_theme_stylebox_override("normal", UIKit.style(Color(0.62, 0.31, 0.04, 1.0), 8, 7))
		where.add_child(b)
	_slider(_left, "Taille", 0.05, 1.3, 0.01, float(s["size"]), func(v: float): _set_sticker("size", v))
	_slider(_left, "Inclinaison", -180.0, 180.0, 1.0, float(s["angle"]), func(v: float): _set_sticker("angle", v))
	var half: float = car.info["half_length"]
	_slider(_left, "Avant, arrière", -half, half, 0.01, float(s["x"]), func(v: float): _set_sticker("x", v))
	if s["side"] == "dessus":
		_slider(_left, "Gauche, droite", -0.8, 0.8, 0.01, float(s["y"]), func(v: float): _set_sticker("y", v))
	else:
		_slider(_left, "Bas, haut", 0.2, 1.4, 0.01, float(s["y"]), func(v: float): _set_sticker("y", v))
	var row := _flow(_left)
	row.add_child(UIKit.button("Copier", func():
		var copy := s.duplicate(true)
		copy["x"] = float(copy["x"]) + 0.25
		list.append(copy)
		_sticker = list.size() - 1
		_keep_stickers(list.slice(0, Livery.MAX)), list.size() < Livery.MAX, 14))
	row.add_child(UIKit.button("Mettre dessus", func():
		list.append(list.pop_at(_sticker))
		_sticker = list.size() - 1
		_keep_stickers(list), list.size() > 1, 14))
	row.add_child(UIKit.button("Retirer", func():
		list.remove_at(_sticker)
		_sticker = -1
		_keep_stickers(list), true, 14))


func _move_side(side: String) -> void:
	var list := _stickers()
	var s: Dictionary = list[_sticker]
	if (side == "dessus") != (s["side"] == "dessus"):
		s["x"] = -float(car.info["half_length"]) * 0.62 if side == "dessus" else 0.15
		s["y"] = 0.0 if side == "dessus" else 0.62
		s["angle"] = 90.0 if side == "dessus" else 0.0
	s["side"] = side
	_keep_stickers(list)
	_see_sticker()


func _rim_panel() -> void:
	_title(_left, "Modèle de jantes")
	var styles := {}
	for id in CarModel.RIMS:
		styles[CarModel.RIMS[id]] = id
	_choices(_left, styles, "rim_style")
	_title(_left, "Couleur")
	_swatches(_left, Data.RIM_COLORS, "rim")
	_mixer(_left, "rim")
	_confirm(int(PRICES["rims"] * rate), "Monter ces jantes", "cle_choc", "Quatre jantes montées, serrées en étoile.")


func _inside_panel() -> void:
	_title(_left, "Sièges")
	_swatches(_left, Data.SEAT_COLORS, "seat")
	_mixer(_left, "seat")
	_title(_left, "Vitres")
	_choices(_left, Data.TINTS, "tint")
	var price := 0
	if _draft.has("seat"):
		price += PRICES["seat"]
	if _draft.has("tint"):
		price += PRICES["tint"]
	_confirm(int((price if price > 0 else PRICES["seat"]) * rate), "Valider", "porte_ferme", "Intérieur refait.")


func _care_panel() -> void:
	var broken := _broken_windows()
	var flats: int = (car.look.get("burst", []) as Array).size()
	var rows := [
		["burnt", "Refaire la caisse brûlée", "Sablage, fils électriques, vitres et sièges d'occasion, puis on remonte pièce par pièce. Sans un sou, Marcel t'aide quand même.", car.model.burnt("body") > 0.02],
		["weeds", "Arracher l'herbe, la mousse et le lierre", "Des années dehors, et la nature s'installe. Un bon arrachage à la main.", _overgrown()],
		["wash", "Laver la voiture", "On voit enfin la couleur.", float(car.look["dirt"]) > 0.05],
		["rust", "Poncer et traiter la rouille", "La rouille perce la tôle et fait baisser la valeur. Une voiture très atteinte demande deux passages.", float(car.look["rust"]) > 0.05 or not _burnt_panels().is_empty()],
		["dents", "Redresser toute la carrosserie", "Marteau, tas et mastic : les bosses s'en vont, les roues voilées aussi.", not car.impacts.is_empty()],
		["glass", "Remplacer les vitres brisées (%d)" % broken, "Pare-brise étoilé, vitres en miettes : du verre neuf partout.", broken > 0],
		["caps", "Remettre les roues à l'identique", "Des enjoliveurs assortis à la place des jantes nues.", not (car.look.get("lost_caps", []) as Array).is_empty()],
		["wheel", "Changer la roue crevée" if flats < 2 else "Changer les %d roues crevées" % flats, "Cric, clé en croix et roue d'occasion : ça se fait même au bord de la route.", flats > 0],
		["align", "Régler le parallélisme", "Si la voiture tire d'un côté, les roues ne sont plus parallèles.", absf(float(car.look["alignment"])) > 0.05],
		["charge", "Recharger la batterie", "Quelques heures de chargeur.", car.has_part("battery") and car.cond("battery") < 0.95],
	]
	if not in_garage:                    # dehors, d'abord ce qu'on peut faire de ses mains
		rows = rows.filter(func(r: Array) -> bool: return r[0] in BY_HAND) + rows.filter(func(r: Array) -> bool: return not r[0] in BY_HAND)
	for r in rows:
		var price: int = _service_price(r[0])
		var here: bool = in_garage or r[0] in BY_HAND
		_left.add_child(UIKit.button("%s : %s" % [r[1], "gratuit" if price == 0 else "%d €" % price], _serve.bind(r[0]), here and r[3] and State.money >= price, 15))
		_left.add_child(UIKit.wrapped("Rien à faire." if not r[3] else (r[2] if here else "Au garage de Marcel."), 13))


func _broken_windows() -> int:
	var n := 0 if (car.look.get("stars", []) as Array).is_empty() else 1
	for id in range(2, 7):
		if car.model.window_broken(id):
			n += 1
	return n


func _overgrown() -> bool:
	if float(car.look.get("growth", 0.0)) > 0.02:
		return true
	return Data.PANELS.any(func(slot): return State.slots.get(slot) != null and float(State.slots[slot].get("growth", 0.0)) > 0.02)


func _service_price(id: String) -> int:
	if id == "wheel":                    # sans le sou, on se débrouille avec la roue de secours
		return mini(int(SERVICES[id]) * (car.look.get("burst", []) as Array).size(), State.money)
	if id == "burnt":                    # selon les dégâts ; un joueur sans argent n'est jamais bloqué
		return mini(int(40.0 + 310.0 * car.model.burnt("body")), State.money)
	return int(SERVICES[id]) * (maxi(1, _broken_windows()) if id == "glass" else 1)


func _burnt_panels() -> Array:
	return Data.PANELS.filter(func(slot: String) -> bool: return car.has_part(slot) and car.model.burnt(slot) > 0.05)


func _serve(id: String) -> void:
	var price := _service_price(id)
	if State.money < price:
		return
	State.add_money(-price, "Entretien")
	match id:
		"burnt":
			var helped := Blaze.rebuild(State.slots, car.look, State.money < 700)
			car.wear.rest()
			Son.play("marteau", -6.0)
			say("La caisse est saine, en apprêt gris. J'ai fouillé chez Gérard : de quoi la faire rouler. Le reste, c'est à toi." if helped
				else "La caisse est saine, en apprêt gris. Maintenant on remonte, pièce par pièce.")
		"weeds":
			car.look["growth"] = 0.0
			car.look["leaves"] = 0.0
			for slot in Data.PANELS:
				if State.slots.get(slot) != null:
					State.slots[slot].erase("growth")
			Son.play("arracher", -4.0)
			say("Un plein seau d'herbe et de mousse ! On revoit la voiture.")
		"glass":
			car.look["windows"] = []
			car.look["stars"] = []
			Son.play("porte_ferme", -6.0)
			say("Du verre neuf partout : plus un courant d'air.")
		"caps":
			car.look["lost_caps"] = []
			Son.play("cliquet", -6.0)
			say("Quatre roues pareilles, enfin.")
		"wash":
			car.look["dirt"] = 0.0
			Son.play("pompe", -8.0)
			say("Lavée ! On voit enfin la couleur.")
		"rust":
			car.look["rust"] = maxf(0.0, float(car.look["rust"]) - 0.6)
			for slot: String in _burnt_panels():             # tôle brûlée : poncée à blanc, elle retrouve une peinture
				State.slots[slot].erase("burnt")
				State.slots[slot]["cond"] = maxf(0.30, car.cond(slot))
			for slot in Data.PANELS:
				if State.slots.get(slot) != null and State.slots[slot].has("rust"):
					State.slots[slot]["rust"] = maxf(0.0, float(State.slots[slot]["rust"]) - 0.6)
			Son.play("frottement", -8.0)
			say("Poncée et traitée : la rouille recule.")
		"dents":
			car.clear_impacts()
			State.impacts = car.impacts
			for slot in Data.PANELS:
				if State.slots.get(slot) != null:
					State.slots[slot]["cond"] = maxf(float(State.slots[slot]["cond"]), 0.88)
			Son.play("marteau", -6.0)
			say("La tôle est de nouveau droite.")
		"wheel":
			car.fix_tires()
			Son.play("cle_choc" if in_garage else "cliquet", -6.0)
			say("Roue changée : elle ne tire plus de ce côté.")
		"align":
			car.look["alignment"] = 0.0
			Son.play("cliquet", -6.0)
			say("Parallélisme réglé : elle roule droit.")
		"charge":
			State.slots["battery"]["cond"] = minf(1.0, car.cond("battery") + 0.5)
			Son.play("ui_succes", -8.0)
			say("Batterie rechargée.")
	car.refresh_look()
	_apply()
	refresh()


func _fix_panel(slot: String) -> void:
	if State.money < 30 or State.slots.get(slot) == null:
		return
	State.add_money(-30, "Tôlerie")
	var part: Dictionary = State.slots[slot]
	part["cond"] = maxf(float(part["cond"]), 0.92)
	part["rust"] = 0.0
	for key in ["paint", "growth", "fold", "side"]:
		part.erase(key)
	# les chocs marqués sur ce panneau disparaissent
	var node: MeshInstance3D = car.model.nodes[slot]
	var box: AABB = (_in_car(node) * node.mesh.get_aabb()).grow(0.12)
	for i in range(car.impacts.size() - 1, -1, -1):
		var h: Array = car.impacts[i]
		if box.has_point(Vector3(h[0], h[1], h[2])):
			car.impacts.remove_at(i)
	car.model.refresh_impacts()
	State.impacts = car.impacts
	Son.play("marteau", -6.0)
	say("%s : redressé et repeint à la couleur de la voiture." % Data.PARTS[slot]["name"])
	_apply()
	refresh()
