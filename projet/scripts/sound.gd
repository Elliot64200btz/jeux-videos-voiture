extends Node
## Sons du jeu : bruitages, ambiance selon l'heure et la pluie, boutons, autoradio.

const DIR := "res://assets/sons/"
const STATIONS := [
	{"name": "Radio Bitume 98.4", "title": "Nationale 7", "file": "nationale"},
	{"name": "Nuit Blanche FM", "title": "Fauve", "file": "fauve"},
	{"name": "Garage Rock 101", "title": "Tôle froissée", "file": "tole"},
	{"name": "Radio Pluie", "title": "Pluie fine", "file": "pluie"},
	{"name": "Musette Loisirs", "title": "Le bal du samedi", "file": "bal"},
]
const BUSES := ["Voitures", "Ambiance", "Bruitages", "Radio", "Interface"]
const MUSIC_FOLDER := "user://musique"

signal radio_changed(text: String)

var radio_on := false
var station := 0
var volumes := {"Master": 1.0, "Voitures": 1.0, "Ambiance": 1.0, "Bruitages": 1.0, "Radio": 0.8, "Interface": 0.8}

var _cache := {}
var _flat: Array = []
var _space: Array = []
var _loops := {}
var _radio: AudioStreamPlayer
var _songs: Array = []          # musiques du joueur
var _song := 0
var _muffle: AudioEffectLowPassFilter
var _radio_muffle: AudioEffectLowPassFilter
var _radio_level := 0.0
var _inside := 0.0
var _last_hover := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in BUSES:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, b)
		AudioServer.set_bus_send(i, "Master")
	_muffle = _low_pass("Voitures")
	_radio_muffle = _low_pass("Radio")
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, limiter)
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_flat.append(p)
	for i in 14:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 5.0
		p.max_distance = 90.0
		p.bus = "Bruitages"
		add_child(p)
		_space.append(p)
	_radio = AudioStreamPlayer.new()
	_radio.bus = "Radio"
	_radio.finished.connect(_on_song_finished)
	add_child(_radio)
	for n in ["ambiance_jour", "ambiance_nuit", "pluie", "pluie_toit"]:
		var p := AudioStreamPlayer.new()
		p.stream = stream(n)
		p.bus = "Ambiance"
		p.volume_db = -80.0
		add_child(p)
		_loops[n] = p
	get_tree().node_added.connect(_on_node_added)
	apply_volumes()


func _low_pass(bus: String) -> AudioEffectLowPassFilter:
	var f := AudioEffectLowPassFilter.new()
	f.cutoff_hz = 20000.0
	f.resonance = 0.4
	AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), f)
	return f


func apply_volumes() -> void:
	for b in volumes:
		var i := AudioServer.get_bus_index(b)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(0.0001, volumes[b])))


func stream(n: String) -> AudioStream:
	if not _cache.has(n):
		_cache[n] = load(DIR + n + ".wav")
	return _cache[n]


# --- Bruitages --------------------------------------------------------------------------

func play(n: String, volume_db := 0.0, pitch := 1.0, bus := "Bruitages") -> void:
	for p: AudioStreamPlayer in _flat:
		if not p.playing:
			p.stream = stream(n)
			p.volume_db = volume_db
			p.pitch_scale = pitch
			p.bus = bus
			p.play()
			return


func play_at(n: String, where: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	for p: AudioStreamPlayer3D in _space:
		if not p.playing:
			p.stream = stream(n)
			p.global_position = where
			p.volume_db = volume_db
			p.pitch_scale = pitch
			p.play()
			return


func step(ground: String, where: Vector3, running: bool) -> void:
	play_at("pas_%s_%d" % [ground, randi() % 4], where, -7.0 if running else -13.0, randf_range(0.93, 1.07))


## Tous les boutons du jeu cliquent.
func _on_node_added(n: Node) -> void:
	if n is BaseButton:
		n.pressed.connect(func(): play("ui_clic", -8.0, 1.0, "Interface"))
		n.mouse_entered.connect(_hover)
		n.focus_entered.connect(_hover)


func _hover() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_hover > 60:
		_last_hover = now
		play("ui_survol", -14.0, 1.0, "Interface")


# --- Ambiance -----------------------------------------------------------------------------

## inside : 1 dans l'habitacle, 0 dehors. night et rain : 0 à 1.
func set_scene(inside: float, night: float, rain: float) -> void:
	_inside = inside
	_muffle.cutoff_hz = lerpf(20000.0, 1500.0, sqrt(inside))
	var shut := 1.0 - 0.75 * inside
	var calm := 1.0 - 0.7 * rain
	_level("ambiance_jour", (1.0 - night) * shut * calm * 0.55)
	_level("ambiance_nuit", night * shut * calm * 0.55)
	_level("pluie", rain * (1.0 - 0.7 * inside) * 0.8)
	_level("pluie_toit", rain * inside * 0.75)


func _level(n: String, amount: float) -> void:
	var p: AudioStreamPlayer = _loops[n]
	if amount > 0.004:
		p.volume_db = linear_to_db(amount)
		if not p.playing:
			p.play(randf() * 3.0)
	elif p.playing:
		p.stop()


# --- Autoradio -------------------------------------------------------------------------------

func toggle_radio() -> void:
	radio_on = not radio_on
	play("bip", -22.0, 1.6)
	if radio_on:
		_tune()
	else:
		_radio.stop()
		radio_changed.emit("Radio éteinte")


func next_station() -> void:
	if not radio_on:
		toggle_radio()
		return
	station = (station + 1) % (STATIONS.size() + (1 if not my_songs().is_empty() else 0))
	play("radio_change", -14.0)
	_tune()


func _tune() -> void:
	if station < STATIONS.size():
		var s: Dictionary = STATIONS[station]
		var music: AudioStreamOggVorbis = load("res://assets/musique/%s.ogg" % s["file"])
		music.loop = true
		_radio.stream = music
		# les stations continuent d'émettre pendant qu'on ne les écoute pas
		_radio.play(fmod(Time.get_ticks_msec() * 0.001 + station * 17.0, music.get_length()))
		radio_changed.emit("%s  ·  %s" % [s["name"], s["title"]])
	else:
		_play_song()


## Musiques du joueur : fichiers MP3, OGG ou WAV déposés dans son dossier.
func my_songs() -> Array:
	DirAccess.make_dir_recursive_absolute(MUSIC_FOLDER)
	_songs = []
	for f in DirAccess.get_files_at(MUSIC_FOLDER):
		if f.get_extension().to_lower() in ["mp3", "ogg", "wav"]:
			_songs.append(f)
	return _songs


func _play_song() -> void:
	if my_songs().is_empty():
		station = 0
		_tune()
		return
	_song = _song % _songs.size()
	var path := MUSIC_FOLDER.path_join(_songs[_song])
	var music: AudioStream = null
	match path.get_extension().to_lower():
		"mp3": music = AudioStreamMP3.load_from_file(path)
		"ogg": music = AudioStreamOggVorbis.load_from_file(path)
		"wav": music = AudioStreamWAV.load_from_file(path)
	if music == null:
		radio_changed.emit("Fichier illisible : " + _songs[_song])
		return
	_radio.stream = music
	_radio.play()
	radio_changed.emit("Mes musiques  ·  " + _songs[_song].get_basename())


func _on_song_finished() -> void:
	if radio_on and station >= STATIONS.size():
		_song += 1
		_play_song()


func open_music_folder() -> void:
	DirAccess.make_dir_recursive_absolute(MUSIC_FOLDER)
	OS.shell_open(ProjectSettings.globalize_path(MUSIC_FOLDER))


## driving : on est dans la voiture ; sinon la musique s'entend étouffée, de près seulement.
func place_radio(driving: bool, distance: float, powered: bool, delta: float) -> void:
	var goal := 0.0
	if radio_on and powered:
		goal = 1.0 if driving else 0.35 * clampf(1.0 - distance / 14.0, 0.0, 1.0)
	_radio_level = move_toward(_radio_level, goal, delta * 2.5)
	_radio.volume_db = linear_to_db(maxf(0.0001, _radio_level * 0.6))
	_radio_muffle.cutoff_hz = lerpf(_radio_muffle.cutoff_hz, 20000.0 if driving else 650.0, minf(1.0, delta * 6.0))
