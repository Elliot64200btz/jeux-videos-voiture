extends Node3D
## Le décor permanent des petits boulots du village et du Relais : les patrons à leur poste, les jardinières de la place,
## les bacs verts, et le chantier de Bernard dont le mur grandit à chaque journée de travail.

const FOUNTAIN := Vector3(14, 0.05, 32)
const BINS := Vector3(36.6, 0.05, 37.6)
const SITE := Vector3(18, 0, -4)
## patron : [place, cap, nom affiché]
const POSTS := {
	"solange": [Vector3(37.0, 0.05, 29.6), PI / 2, "Solange, la maire"],
	"lucien": [Vector3(-18.3, 0.08, 21.4), -PI / 2, "Lucien, du café"],
	"momo": [Vector3(321.6, 0.55, 434.0), 0.0, "Momo, du Relais"],
	"bernard": [Vector3(12.6, 0.02, 2.4), 0.6 + PI, "Bernard, à tout faire"],
	"yanis": [Vector3(484.0, 4.08, 191.6), PI, "Yanis, laveur de vitres"],
	"nadia": [Vector3(-17.4, 0.08, 14.9), 0.0, "Nadia"],
}
const LOOKS := {
	"solange": {"gender": 1, "skin": 1, "eyes": 2, "hair": 2, "hair_style": 2, "outfit": 1, "top": 1, "bottom": 1, "brows": 1, "beard": 0, "glasses": 0,
		"shapes": {"age": 0.55, "corpulence": 0.3, "joues": 0.3, "taille": 0.1}},
	"lucien": {"gender": 0, "skin": 1, "eyes": 1, "hair": 3, "hair_style": 1, "outfit": 0, "top": 5, "bottom": 1, "brows": 2, "beard": 1, "glasses": 0,
		"shapes": {"age": 0.6, "corpulence": 0.6, "ventre": 0.7, "joues": 0.4, "taille": -0.2}},
	"momo": {"gender": 0, "skin": 3, "eyes": 1, "hair": 0, "hair_style": 2, "outfit": 1, "top": 2, "bottom": 0, "brows": 2, "beard": 1, "glasses": 0,
		"shapes": {"age": 0.25, "corpulence": 0.1, "muscles": 0.3, "taille": 0.3}},
	"yanis": {"gender": 0, "skin": 2, "eyes": 1, "hair": 1, "hair_style": 6, "outfit": 2, "top": 3, "bottom": 1, "brows": 2, "beard": 1, "glasses": 0,
		"shapes": {"age": 0.2, "corpulence": -0.3, "muscles": 0.5, "epaules": 0.4, "visage_long": 0.3, "taille": 0.4}},
	"bernard": {"gender": 0, "skin": 2, "eyes": 3, "hair": 4, "hair_style": 1, "outfit": 1, "top": 4, "bottom": 2, "brows": 2, "beard": 2, "glasses": 0,
		"shapes": {"age": 0.65, "corpulence": 0.45, "muscles": 0.6, "epaules": 0.6, "taille": 0.4}},
}
const FLOWERS := [[Vector3(-0.9, 0.05, 20.4), PI / 2], [Vector3(8.0, 0.05, 19.0), 0.0], [Vector3(20.0, 0.05, 19.0), 0.0], [Vector3(32.8, 0.05, 20.6), PI / 2],
	[Vector3(33.2, 0.05, 41.0), PI / 2], [Vector3(20.0, 0.05, 45.6), 0.0], [Vector3(8.0, 0.05, 45.6), 0.0], [Vector3(-0.9, 0.05, 43.0), PI / 2]]
const LAWNS := [Rect2(36.4, 41.4, 14.0, 4.8), Rect2(38.0, 18.8, 12.6, 4.6)]
const ROW := 14                            # parpaings par rang
const WALL_ROWS := 11
const SEEN := 70.0
const SHADED := 28.0                       # plus loin, l'ombre d'un patron ne se remarque plus et coûte autant que lui

var game: Node
var _people := {}
var _fresh: MultiMesh
var _dry: MultiMesh
var _thirsty := {}                        # jardinières à arroser
var _shaded := {}                         # patron : son ombre est dessinée
var _wall: MultiMesh
var _wait := 0.0


func setup(owner_: Node) -> void:
	game = owner_
	for id: String in LOOKS:
		var n := NPC.new()
		n.position = POSTS[id][0]
		n.rotation.y = POSTS[id][1]
		add_child(n)
		n.setup(LOOKS[id], POSTS[id][2])
		n.player = game.avatar
		_people[id] = n
	_flower_beds()
	for k in 2:
		JobProps.put(self, "poubelle", BINS + Vector3(0.9, 0, 0.62 * k - 0.3), PI / 2 + PI, 60.0)
	_building_site()


## Un patron n'est là qu'à ses heures, et seulement si l'on est assez près pour le voir.
func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or not game.playing:
		return
	_wait = 0.5
	var me: Vector3 = game._player_position()
	for id: String in _people:
		var n: NPC = _people[id]
		var away := me.distance_to(POSTS[id][0])
		n.visible = JobBook.is_open(id, game.world.weather.hour) and away < SEEN
		if _shaded.get(id, true) != (away < SHADED):
			_shaded[id] = away < SHADED
			for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
				if not m.has_meta("ombre"):
					m.set_meta("ombre", m.cast_shadow)         # les cheveux ont leurs propres réglages
				var own: int = m.get_meta("ombre")
				if own == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
					m.visible = _shaded[id]
				else:
					m.cast_shadow = own as GeometryInstance3D.ShadowCastingSetting if _shaded[id] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.process_mode = Node.PROCESS_MODE_INHERIT if n.visible else Node.PROCESS_MODE_DISABLED


## Le patron devant lequel on est, ou "".
func boss_near(at: Vector3) -> String:
	for id: String in _people:
		if (_people[id] as NPC).visible and at.distance_to(POSTS[id][0]) < 2.6:
			return id
	return ""


func greet(id: String) -> void:
	(_people[id] as NPC).converse(3.0, "content")


# --- Jardinières ------------------------------------------------------------------------------------------------

func _flower_beds() -> void:
	_fresh = _batch("fleurs", FLOWERS.size(), Vector3(16, 0, 32), 75.0)
	_dry = _batch("fleurs_seches", FLOWERS.size(), Vector3(16, 0, 32), 75.0)
	for i in FLOWERS.size():
		JobProps.solid(self, FLOWERS[i][0] + Vector3(0, 0.12, 0), Vector3(0.8, 0.24, 0.28), FLOWERS[i][1])
		water(i, true)


## Plusieurs fois le même objet, dessinés d'un seul coup.
func _batch(what: String, count: int, middle: Vector3, far: float) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = JobProps.mesh(what)
	mm.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.position = middle
	node.visibility_range_end = far
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers = 2
	add_child(node)
	return mm


## Une jardinière fleurie, ou desséchée en attendant qu'on l'arrose.
func water(i: int, fresh: bool) -> void:
	var t := Transform3D(Basis(Vector3.UP, FLOWERS[i][1]), FLOWERS[i][0] - Vector3(16, 0, 32))
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), t.origin)
	_fresh.set_instance_transform(i, t if fresh else gone)
	_dry.set_instance_transform(i, gone if fresh else t)
	if fresh:
		_thirsty.erase(i)
	else:
		_thirsty[i] = true
	_dry.visible_instance_count = 0 if _thirsty.is_empty() else -1


# --- Le chantier --------------------------------------------------------------------------------------------------

func _building_site() -> void:
	JobProps.solid(self, SITE + Vector3(0, -0.04, 0), Vector3(8.6, 0.12, 5.6))
	var slab := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(8.6, 0.12, 5.6)
	slab.mesh = box
	slab.material_override = JobProps.paint(Color(0.42, 0.41, 0.39), 0.95)
	slab.position = SITE + Vector3(0, -0.04, 0)
	slab.visibility_range_end = 160.0
	add_child(slab)
	_wall = _batch("parpaing", ROW * WALL_ROWS, SITE, 120.0)
	refresh()
	_wall_body()


## Place du parpaing numéro k : trois côtés de la maison, rang par rang, en quinconce.
static func brick(k: int) -> Transform3D:
	var row := k / ROW
	var i := k % ROW
	var shift := 0.26 if row % 2 == 1 else 0.0
	return Transform3D(Basis(), SITE + Vector3(-3.65 + 0.52 * i + shift, 0.02 + 0.205 * row, -2.5))


## Parpaings déjà posés : ceux de Bernard, puis tous les tiens.
func bricks() -> int:
	return clampi(ROW * 2 + int(JobBook.book().get("bricks", 0)), 0, ROW * WALL_ROWS - 8)


func add_brick() -> void:
	JobBook.book()["bricks"] = int(JobBook.book().get("bricks", 0)) + 1
	_show_brick(mini(bricks(), ROW * WALL_ROWS) - 1)


func _show_brick(k: int) -> void:
	var t := brick(k)
	t.origin -= SITE
	_wall.set_instance_transform(k, t)
	_wall.visible_instance_count = bricks()


## Une autre partie, un autre mur.
func refresh() -> void:
	for k in ROW * WALL_ROWS:
		_show_brick(k)


func _wall_body() -> void:
	JobProps.solid(self, SITE + Vector3(0, 0.6, -2.5), Vector3(7.6, 1.2, 0.22))
