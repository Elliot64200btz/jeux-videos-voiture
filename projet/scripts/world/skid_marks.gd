class_name SkidMarks
extends MultiMeshInstance3D
## Traces de gomme et sillons laissés par les pneus. Un seul objet pour tout le monde : les plus anciennes traces s'effacent d'abord.

const ROOM := 2600                       # nombre de bouts de trace gardés
const STEP := 0.34                       # longueur d'un bout, en mètres
const FROM := 0.42                       # en dessous, le pneu crisse sans marquer

static var here: SkidMarks

var _last := {}                          # roue -> [point, largeur déjà posée]
var _next := 0


func _init() -> void:
	name = "Traces"
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/trace.gdshader")
	quad.material = m
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.instance_count = ROOM
	multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3(-6000, -200, -6000), Vector3(12000, 1200, 12000))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layers = 2                            # comme la fumée : ni dans les reflets ni dans le miroir
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED


func _enter_tree() -> void:
	here = self


func _exit_tree() -> void:
	if here == self:
		here = null


## Appelé à chaque image pour chaque roue. "much" : 0 accroché, 1 pleine glisse.
static func roll(wheel: Node3D, point: Vector3, up: Vector3, width: float, much: float, kind: String) -> void:
	if here == null:
		return
	if much < FROM or kind == "":
		here._last.erase(wheel.get_instance_id())
		return
	here._draw_on(wheel.get_instance_id(), point, up, width, much, kind)


func _draw_on(key: int, point: Vector3, up: Vector3, width: float, much: float, kind: String) -> void:
	if not _last.has(key):
		_last[key] = point
		return
	var from: Vector3 = _last[key]
	var way := point - from
	var length := way.length()
	if length < STEP:
		return
	_last[key] = point
	if length > 6.0:                       # la voiture a été replacée
		return
	var side := up.cross(way / length).normalized()
	var strength := clampf((much - FROM) / (1.0 - FROM), 0.0, 1.0)
	var pieces := maxi(1, int(roundf(length / STEP)))
	for k in pieces:
		var a := from + way * (float(k) / pieces)
		var b := from + way * (float(k + 1) / pieces)
		var middle := (a + b) * 0.5 + up * 0.012
		multimesh.set_instance_transform(_next, Transform3D(Basis(side * width, up, -(b - a) * 1.06), middle))
		# rouge : force de la trace ; vert : 0 gomme sur bitume, 1 terre retournée ; bleu : hasard
		multimesh.set_instance_color(_next, Color(0.30 + 0.70 * strength, 0.0 if kind == "Road" else 1.0, randf(), 1.0))
		_next = (_next + 1) % ROOM
		multimesh.visible_instance_count = maxi(multimesh.visible_instance_count, _next if _next > 0 else ROOM)


func wipe() -> void:
	_last.clear()
	_next = 0
	multimesh.visible_instance_count = 0
