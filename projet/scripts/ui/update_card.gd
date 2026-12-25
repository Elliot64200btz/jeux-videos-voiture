class_name UpdateCard
extends PanelContainer
## Carte posée à droite de l'accueil quand il y a une mise à jour : ce qu'elle apporte, le bouton pour l'installer, puis l'avancement.
## Au premier lancement qui suit, elle rappelle ce qui est nouveau.

const WIDTH := 400.0
const LINES := 7                         # nouveautés montrées ; au-delà, leur nombre

## Cachée le temps d'un autre écran.
var away := false:
	set(value):
		away = value
		visible = not away and _box.get_child_count() > 0

var _updater: Updater
var _box := VBoxContainer.new()
var _bar: ProgressBar
var _neighbours: Array[Button] = []      # boutons de l'accueil, d'où l'on vient à la manette
var _home: Button


func _init(updater: Updater) -> void:
	_updater = updater
	add_theme_stylebox_override("panel", UIKit.style(Color(0.045, 0.055, 0.075, 0.9), 12, 22))
	_box.custom_minimum_size.x = WIDTH
	_box.add_theme_constant_override("separation", 10)
	add_child(_box)
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN


func _ready() -> void:
	offset_top = Retouche.corner(28, 24).y
	offset_right = -Retouche.corner(28, 24).x
	offset_left = offset_right
	_updater.changed.connect(_show)
	_show()


## La croix de la manette passe de la colonne de gauche à cette carte, et en revient sur « home ».
func reach_from(buttons: Array[Button], home: Button) -> void:
	_neighbours = buttons
	_home = home
	_show()


func _show() -> void:
	if _updater.state == Updater.LOADING and _bar != null:
		_bar.value = _updater.percent()
		return
	var had_focus := get_viewport() != null and get_viewport().gui_get_focus_owner() != null and _box.is_ancestor_of(get_viewport().gui_get_focus_owner())
	for old in _box.get_children():
		_box.remove_child(old)
		old.queue_free()
	_bar = null
	var action: Button = null
	match _updater.state:
		Updater.OFFER:
			_title("Mise à jour %s" % _updater.latest)
			_news(_updater.news)
			_line("Ta partie et tes réglages sont gardés.")
			action = UIKit.button("Installer (%s)" % Updater.megabytes(_updater.weight), _updater.install, true, 19)
		Updater.LOADING:
			_title("Mise à jour %s" % _updater.latest)
			_line("Téléchargement en cours. Tu peux jouer en attendant.")
			_bar = ProgressBar.new()
			_bar.custom_minimum_size.y = 16
			_bar.show_percentage = false
			_bar.add_theme_stylebox_override("background", UIKit.style(Color(0.17, 0.19, 0.23), 6, 0))
			_bar.add_theme_stylebox_override("fill", UIKit.style(UIKit.ORANGE, 6, 0))
			_bar.value = _updater.percent()
			_box.add_child(_bar)
		Updater.READY:
			_title("La mise à jour %s est prête" % _updater.latest)
			_news(_updater.news)
			_line("Elle s'ouvrira toute seule au prochain lancement du jeu.")
			action = UIKit.button("Relancer le jeu maintenant", _updater.restart, true, 19)
		Updater.FAILED:
			_title("Mise à jour %s interrompue" % _updater.latest)
			_line(_updater.trouble)
			action = UIKit.button("Réessayer", _updater.install, true, 19)
		Updater.TOO_BIG:
			_title("La version %s est sortie" % _updater.latest)
			_line("Elle change tout le jeu : il faut l'installer à part. Ta partie sera gardée.")
			action = UIKit.button("Voir comment faire", OS.shell_open.bind(Updater.PAGE), true, 19)
		_:
			if Depart.dropped != "":
				_title("Mise à jour %s mise de côté" % Depart.dropped)
				_line("Le jeu ne démarrait plus avec elle : il est revenu à la version d'avant. Ta partie est intacte.")
			else:
				var lines := Updater.fresh_news()
				if not lines.is_empty():
					_title("Nouveau dans la %s" % Depart.version)
					_news(lines)
	visible = not away and _box.get_child_count() > 0
	if action != null:
		_box.add_child(action)
		if _home != null:
			action.focus_neighbor_left = action.get_path_to(_home)
			for b in _neighbours:
				b.focus_neighbor_right = b.get_path_to(action)
	if had_focus and _home != null:
		(action if action != null else _home).grab_focus.call_deferred()


func _news(lines: PackedStringArray) -> void:
	for i in mini(LINES, lines.size()):
		_line("•  " + lines[i], UIKit.TEXT)
	if lines.size() > LINES:
		_line("et %d autres nouveautés" % (lines.size() - LINES))


func _title(text: String) -> void:
	_box.add_child(UIKit.label(text, 21, UIKit.ORANGE))


func _line(text: String, color := UIKit.MUTED) -> void:
	_box.add_child(UIKit.wrapped(text, 16, color))
