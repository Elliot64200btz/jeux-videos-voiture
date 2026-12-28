extends Job
## Base des travaux d'entretien : des endroits à traiter un par un en maintenant la touche, avec un outil qui s'épuise.

const EARLY := 0.25                       # part du temps qui reste pour toucher la prime

var spots: Array = []                     # {at : où se tenir, look : ce qu'on regarde, done, part : 0 à 1, mark : 0 à 1}
var verb := "Travailler"                  # texte de l'action
var work := "frotter"                     # geste pendant qu'on maintient
var hold := 1.5
var near := 1.6
var uses := 0                             # endroits faits avec un seul plein ; 0 : sans fin
var left := 0
var refill_at := Vector3.INF
var refill_reach := 2.8
var refill := ""                          # texte pour refaire le plein
var empty := ""                           # rappel quand il est vide
var aim := false                          # il faut lâcher au bon moment pour finir proprement
var boss_at := Vector3.ZERO
var pay := 5.0                            # euros par endroit
var said := ""

var _busy := -1
var _swing := -1.0                        # aiguille du geste final ; négative : pas encore


func add_spot(at: Vector3, look: Vector3, more := {}) -> void:
	var s := {"at": at, "look": look, "done": false, "part": 0.0, "mark": 1.0}
	s.merge(more, true)
	spots.append(s)


# --- À remplir par chaque travail --------------------------------------------------------------------------

func working(_i: int, _delta: float) -> void:
	pass


func completed(_i: int) -> void:
	pass


func refilled() -> void:
	pass


## Phrase du patron à la fin, selon la qualité.
func verdict(_quality: float) -> String:
	return ""


func label_of(_i: int) -> String:
	return verb


# --- Commandes -----------------------------------------------------------------------------------------------

func offer(at: Vector3) -> Array:
	if _busy >= 0:
		return []
	var i := _closest(at)
	if uses > 0 and left < uses and (i < 0 or left <= 0) and _flat(at, refill_at) < refill_reach:
		return [refill, _refill]
	if i >= 0:
		if uses > 0 and left <= 0:
			return [empty, Callable()]
		return ["%s (maintiens%s)" % [label_of(i), ", puis relâche dans le vert" if aim else ""], _begin_spot.bind(i)]
	if at.distance_to(boss_at) < 2.6 and count_done() > 0:
		return ["Se faire payer", finish]
	return []


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _closest(at: Vector3) -> int:
	var best := -1
	var best_d := near
	for i in spots.size():
		if not spots[i]["done"] and _ready_for(i):
			var d := _flat(at, spots[i]["at"])
			if d < best_d:
				best_d = d
				best = i
	return best


## Cet endroit se fait-il maintenant ? (le lavage a un ordre)
func _ready_for(_i: int) -> bool:
	return true


func _begin_spot(i: int) -> void:
	_busy = i
	_swing = -1.0
	game.avatar.enabled = false
	gesture(work)


func tick(delta: float) -> void:
	if limit > 0.0 and seconds > limit * 1.6 and _busy < 0:
		said = "Il se fait tard : on s'arrête là."
		finish()
		return
	if _busy < 0:
		return
	var s: Dictionary = spots[_busy]
	var a: PlayerAvatar = game.avatar
	var to: Vector3 = s["look"] - a.global_position
	a.body.rotation.y = lerp_angle(a.body.rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 10.0))
	var held := Input.is_action_pressed("interact")
	if _swing >= 0.0:
		_swing = fmod(_swing + delta * 0.75, 2.0)
		if not held:
			s["mark"] = clampf(1.15 - absf(_needle() - 0.5) * 2.6, 0.0, 1.0)
			_complete()
		return
	if not held:
		_let_go()
		return
	s["part"] = minf(1.0, float(s["part"]) + delta / hold)
	working(_busy, delta)
	if float(s["part"]) >= 1.0:
		if aim:
			_swing = 0.0
		else:
			_complete()


## Va-et-vient de 0 à 1 et retour.
func _needle() -> float:
	return _swing if _swing <= 1.0 else 2.0 - _swing


func _let_go() -> void:
	_busy = -1
	_swing = -1.0
	game.avatar.enabled = true
	if arms != null:
		gesture("porter")
	else:
		stop_gesture()


func _complete() -> void:
	var i := _busy
	spots[i]["done"] = true
	left -= 1
	Son.play("declic", -8.0, 1.1)
	_let_go()
	completed(i)
	if count_done() == spots.size():
		all_done()


func all_done() -> void:
	said = "Tout est fait ! Va te faire payer par %s." % JobBook.BOSSES[boss]["name"]
	game._on_place_chosen([JobBook.BOSSES[boss]["name"], Vector2(boss_at.x, boss_at.z)])


func _refill() -> void:
	left = uses
	gesture("ramasser")
	refilled()


func count_done() -> int:
	return spots.filter(func(s: Dictionary) -> bool: return s["done"]).size()


# --- Feuille, carte et paie --------------------------------------------------------------------------------------

func note() -> String:
	return said


func gauge() -> Array:
	if _busy < 0:
		return []
	if _swing >= 0.0:
		var good := absf(_needle() - 0.5) < 0.13
		return ["Relâche au milieu !" , _needle(), Color(0.40, 0.88, 0.45) if good else UIKit.ORANGE]
	return [label_of(_busy), float(spots[_busy]["part"]), UIKit.ORANGE]


func goals() -> Array:
	var out: Array = []
	for i in spots.size():
		if not spots[i]["done"] and _ready_for(i):
			out.append([Vector2(spots[i]["at"].x, spots[i]["at"].z), ""])
	if out.is_empty():
		out.append([Vector2(boss_at.x, boss_at.z), JobBook.BOSSES[boss]["name"]])
	elif uses > 0 and left <= 0:
		out.append([Vector2(refill_at.x, refill_at.z), "Ici"])
	return out


func due() -> int:
	return int(count_done() * pay * 0.6)


func quality() -> float:
	var sum := 0.0
	for s in spots:
		sum += float(s["mark"]) if s["done"] else 0.0
	var late := clampf((seconds - limit) / limit, 0.0, 0.6) * 0.4 if limit > 0.0 else 0.0
	return clampf(sum / maxi(1, spots.size()) - late, 0.0, 1.0)


func finish() -> void:
	var q := quality()
	var n := count_done()
	var lines: Array = [["%d sur %d" % [n, spots.size()], int(round(n * pay * (0.55 + 0.45 * q) * JobBook.raise(boss)))]]
	if n == spots.size() and limit > 0.0 and seconds < limit * (1.0 - EARLY):
		lines.append(["Prime : vite fait, bien fait", 8])
	jobs.finish(q, lines, "%s : %s" % [JobBook.BOSSES[boss]["name"], verdict(q)])


func tidy() -> void:
	game.avatar.enabled = true
	super()
