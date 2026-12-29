extends "res://scripts/story/arrival.gd".Ride
## L'arrivée en taxi et la casse, reprises dans la bande-annonce : sans bandes noires ni dialogues.

const Film := preload("res://tests/_pub_film.gd")
const Story := preload("res://scripts/story/story.gd")
const BAR := 60.0 / 126.0 * 4.0
const PARTS := {"arrivee": [["nationale", 1.0], ["passager", 0.75], ["trottoir", 0.75], ["casse", 2.0]], "casse": [["casse", 2.0]]}
const LINES := {"nationale": ["Tu débarques", "800 euros en poche"], "casse": ["Trouve ton épave", ""]}

var card: CanvasLayer
var _row: Story


func pick(part: String) -> void:
	var by_name := {}
	for s: Dictionary in shots:
		by_name[s["name"]] = s
	shots = []
	for row: Array in PARTS[part]:
		var s: Dictionary = by_name[row[0]].duplicate(true)
		s["for"] = float(row[1]) * BAR
		s.erase("says")
		if Film.get_tall():
			var f: Variant = s.get("fov", 45.0)
			s["fov"] = [Film.opened(f[0], 1.5), Film.opened(f[1], 1.5)] if f is Array else Film.opened(f, 1.5)
		shots.append(s)


func park(owner_: Node) -> void:
	State.story = {"step": "choix"}
	_row = Story.new()
	_row.set_process(false)
	_row._mine = -1
	owner_.add_child(_row)
	for i in Story.CARS.size():
		_row._heaps.append(null)
		_row._park(i)


func _changed(s: Dictionary) -> void:
	super(s)
	_screen.visible = false
	card.clear()
	if LINES.has(s["name"]):
		card.say(0.10, minf(float(s["for"]) - 0.05, 3.0), LINES[s["name"]][0], LINES[s["name"]][1])


func _extra(s: Dictionary, u: float, real: float) -> void:
	super(s, u, real)
	card.play_at(_shot_time)
