extends Modal
## Le téléphone du joueur : un écran d'accueil et neuf applis. Le jeu continue derrière.

const Kit := preload("res://scripts/phone/phone_kit.gd")
const Page := preload("res://scripts/phone/phone_page.gd")
const Post := preload("res://scripts/phone/friend_post.gd")
const PhoneBook := preload("res://scripts/phone/phone_book.gd")
const WIDTH := 384.0
const TALL := 716.0
## Les applis : nom, dessin, couleur, page.
const APPS := {
	"amis": ["Amis", "amis", Color(0.13, 0.58, 0.32), "page_friends"],
	"messages": ["Messages", "message", Color(0.10, 0.44, 0.90), "page_texts"],
	"boulots": ["Boulots", "mallette", Color(0.80, 0.42, 0.06), "page_jobs"],
	"annonces": ["Annonces", "etiquette", Color(0.72, 0.20, 0.32), "page_ads"],
	"carte": ["Carte et taxi", "taxi", Color(0.74, 0.55, 0.04), "page_places"],
	"compte": ["Mon compte", "compte", Color(0.25, 0.33, 0.50), "page_money"],
	"meteo": ["Météo", "meteo", Color(0.16, 0.56, 0.74), "page_sky"],
	"photo": ["Photo", "photo", Color(0.36, 0.28, 0.58), "page_photos"],
	"marcel": ["Dépannage", "telephone", Color(0.62, 0.24, 0.12), "page_help"],
}

var game: Node
var post: Post
var app := ""                            # appli ouverte ; "" : l'accueil
var topic: Variant = null                # ce qu'on y regarde : un ami, une annonce…
var drafts := {}                         # ce qu'on est en train d'écrire, page par page

var _body: PanelContainer
var _clock: Label
var _name: Label
var _page: Page
var _pages := {}
var _stale := false
var _tick := 0.0


func _init(game_: Node, first := "") -> void:
	super("", "", 100.0, 100.0)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	game = game_
	post = game.courier
	app = first
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func _build() -> void:
	_body = PanelContainer.new()
	var shell := Kit.box(Color(0.03, 0.03, 0.035), 40, 9, 9)
	shell.set_border_width_all(2)
	shell.border_color = Color(0.33, 0.34, 0.37)
	shell.shadow_color = Color(0, 0, 0, 0.45)
	shell.shadow_size = 22
	_body.add_theme_stylebox_override("panel", shell)
	add_child(_body)
	var screen := PanelContainer.new()
	screen.add_theme_stylebox_override("panel", Kit.box(Kit.PAPER, 31, 12, 10))
	_body.add_child(screen)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	screen.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	_clock = UIKit.label("", 15, Kit.INK)
	_clock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_clock)
	top.add_child(Kit.icon("telephone", 14, Kit.SOFT))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	v.add_child(head)
	var back_button := UIKit.button("←", back)
	Kit._dress(back_button, Kit.WHITE, Kit.BLUE, Color(0.90, 0.94, 1.0))
	head.add_child(back_button)
	_name = UIKit.label("", 24, Kit.INK)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.clip_text = true
	head.add_child(_name)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 7)
	_scroll.add_child(content)
	way_out = UIKit.button("Ranger le téléphone", close)
	Kit._dress(way_out, Kit.PAPER, Kit.SOFT, Kit.LINE)
	v.add_child(way_out)


func _ready() -> void:
	post.watched = true
	game.hud.hold_tips(true)
	post.changed.connect(redraw)
	Plateforme.resized.connect(_place)
	_place()
	_show()
	_body.position.y += 90.0
	_body.modulate.a = 0.0
	var t := create_tween().set_parallel()
	t.tween_property(_body, "position:y", _body.position.y - 90.0, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(_body, "modulate:a", 1.0, 0.12)


func _exit_tree() -> void:
	post.watched = false
	game.hud.hold_tips(false)


func _place() -> void:
	var b := Plateforme.borders()
	var full := get_viewport().get_visible_rect().size
	var tall := minf(TALL, Plateforme.room().y - 16.0)
	_body.size = Vector2(WIDTH, tall)
	_body.custom_minimum_size = _body.size
	_body.position = Vector2(full.x - b.z - WIDTH - 26.0, b.y + (Plateforme.room().y - tall) * 0.5)


# --- Aller et venir ------------------------------------------------------------------------------------

func go(to: String, about: Variant = null) -> void:
	app = to
	topic = about
	_scroll.scroll_vertical = 0
	Son.play("ui_clic", -14.0, 1.2, "Interface")
	_show()


func back() -> void:
	if app == "":
		close()
	elif topic != null:
		go(app)
	else:
		go("")


## Redessine la page à la prochaine image : plusieurs nouvelles d'un coup ne la refont qu'une fois.
func redraw() -> void:
	_stale = true


func _show() -> void:
	_stale = false
	var typing := _typing()
	clear()
	_page = null
	if app == "":
		_name.text = ""
		_home()
	else:
		if not _pages.has(app):
			var p: Page = (load("res://scripts/phone/%s.gd" % APPS[app][3]) as GDScript).new()
			p.phone = self
			p.game = game
			_pages[app] = p
		_page = _pages[app]
		heading(APPS[app][0])
		_page.build(content, topic)
	(_name.get_parent() as Control).visible = app != ""
	_time()
	if typing:
		for e: LineEdit in content.find_children("*", "LineEdit", true, false):
			e.grab_focus()
			e.caret_column = e.text.length()


func _typing() -> bool:
	var on := get_viewport().gui_get_focus_owner()
	return on is LineEdit and content.is_ancestor_of(on)


## À la souris, rien n'est choisi d'avance : pas de cadre orange autour du premier bouton.
func _focus_first() -> void:
	if Plateforme.input == Profil.MANETTE and not _typing():
		super()


func heading(words: String) -> void:
	_name.text = words
	_name.add_theme_font_size_override("font_size", 24 if words.length() < 20 else (19 if words.length() < 27 else 16))


func _time() -> void:
	_clock.text = game.world.weather.clock_text()


func _process(delta: float) -> void:
	_tick += delta
	if _tick > 1.0:
		_tick = 0.0
		_time()
		if _page != null and _page.lively and not _typing():
			_stale = true
	if _stale:
		_show()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("phone"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()


## Ligne pour écrire, qui garde ce qu'on a tapé quand la page se redessine.
func writing(into: Container, key: String, hint: String, most: int, word: String, send: Callable) -> void:
	var line := HBoxContainer.new()
	var e := Kit.field(hint, str(drafts.get(key, "")), most)
	e.text_changed.connect(func(t: String) -> void: drafts[key] = t)
	var go_ := func(_t := "") -> void:
		var t := e.text.strip_edges()
		if t != "":
			drafts.erase(key)
			e.text = ""
			send.call(t)
	e.text_submitted.connect(go_)
	line.add_child(e)
	line.add_child(Kit.action(word, go_))
	into.add_child(line)
	(line.get_child(1) as Button).autowrap_mode = TextServer.AUTOWRAP_OFF


# --- L'accueil ----------------------------------------------------------------------------------------------

func _home() -> void:
	var hello := Kit.card(Color(0.10, 0.13, 0.19))
	var hour := UIKit.label(game.world.weather.clock_text(), 46, Color(1, 1, 1))
	hour.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hello.add_child(hour)
	var sky := UIKit.label("%s   ·   %d €" % [game.world.weather.label(), State.money], 16, Color(0.80, 0.84, 0.90))
	sky.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hello.add_child(sky)
	content.add_child(hello.get_parent())
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(grid)
	var counts := {"amis": post.asks.size(), "messages": post.waiting() - post.asks.size() + PhoneBook.unread()}
	for id: String in APPS:
		grid.add_child(_app_button(id, int(counts.get(id, 0))))


func _app_button(id: String, count: int) -> Control:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 3)
	var b := UIKit.button(Dessins.icon(APPS[id][1]), go.bind(id), true, 40)
	Kit._dress(b, APPS[id][2], Kit.WHITE, (APPS[id][2] as Color).lightened(0.15))
	b.custom_minimum_size = Vector2(78, 78)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(b)
	if count > 0:
		var dot := PanelContainer.new()
		dot.add_theme_stylebox_override("panel", Kit.box(Kit.RED, 12, 7, 1))
		dot.add_child(UIKit.label(str(count), 14, Kit.WHITE))
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(dot)
		dot.position = Vector2(60, -7)
	var l := UIKit.label(APPS[id][0], 14, Kit.INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	return v
