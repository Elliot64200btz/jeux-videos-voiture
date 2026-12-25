class_name FireCare
extends Node
## Le joueur face au feu : alertes, fumée dans l'habitacle, sortie d'urgence, extincteur, et Marcel qui remorque la carcasse.
## Quitter la voiture en vitesse passe par _jump_out() : c'est le seul endroit à changer pour un geste d'évacuation plus vif.

const REACH := 3.4                       # portée de la poudre, au-delà de la voiture
const EMPTYING := 12.0                   # secondes pour vider un extincteur plein
const POWER := 0.13                      # recul du feu par seconde de poudre

var main: Node
var spraying := false

var _car: GameCar
var _veil: ColorRect
var _smoked := 0.0                       # secondes passées dans la fumée
var _cough := 0.0
var _tow_in := 0.0
var _jet: CPUParticles3D
var _bottle: MeshInstance3D
var _hiss: AudioStreamPlayer3D


func setup(owner_: Node) -> void:
	main = owner_
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	_veil = ColorRect.new()
	_veil.color = Color(0.055, 0.050, 0.046, 0.0)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.visible = false
	layer.add_child(_veil)


func update(delta: float) -> void:
	var car: GameCar = main.car
	if car != _car:
		_follow(car)
	car.wear.held = main.events.active()
	CarFire.breeze = Vector3(0.93, 0.0, 0.37) * (0.3 + 4.0 * float(main.world.weather.wind))
	CarFire.day = clampf(sin((float(main.world.weather.hour) - 6.0) / 12.0 * PI) * 1.8, 0.0, 1.0)
	_breathe(delta)
	_spray(delta)
	if _tow_in > 0.0 and not main.events.active():
		_tow_in -= delta
		if _tow_in <= 0.0:
			main._tow(true)
			main.hud.tip("Marcel a ramené la carcasse au garage. Rien n'est perdu : Entretien, « Refaire la caisse brûlée », puis on remonte pièce par pièce. Si tu n'as plus un sou, il t'aide.")


func _follow(car: GameCar) -> void:
	_car = car
	_tow_in = 0.0
	car.wear.warned.connect(_on_warned)
	car.blaze.started.connect(_on_started)
	car.blaze.grown.connect(_on_grown)
	car.blaze.ended.connect(_on_ended)


# --- Alertes --------------------------------------------------------------------------------

## Témoins à côté du compteur.
func warnings() -> Array:
	var out: Array = []
	if _car == null or not is_instance_valid(_car):
		return out
	if _car.blaze.alight:
		out.append("AU FEU !")
	elif _car.wear.smoulder > 0.28:
		out.append("Odeur de brûlé")
	if _car.wear.leak > 0.0:
		out.append("Fuite d'essence")
	if _car.wear.knock > 0.10:
		out.append("Le moteur cliquette")
	return out


func _on_warned(id: String, text: String) -> void:
	if id in ["brule", "noir", "fuite"]:
		Son.play("bip", -6.0)
	main.hud.toast(text)


func _on_started(why: String) -> void:
	main.hud.toast("AU FEU ! Arrête-toi et sors vite : touche %s." % Controls.label("enter"))
	if why != "":
		main.hud.toast(why)
	main._tip_once("feu", "Un feu qui démarre s'éteint : à pied, près du capot, maintiens %s avec un extincteur (Josiane en vend). Sinon, éloigne-toi. La voiture reste à toi, même brûlée." % Controls.label("interact"))


func _on_grown(step: int) -> void:
	if step == 2 and main.driving:
		main.hud.toast("L'habitacle se remplit de fumée ! Sors !")
	elif step == 3:
		main.hud.toast("Tout brûle. Reste loin : les vitres et les pneus éclatent.")


func _on_ended(lost: bool) -> void:
	if lost:
		main.hud.toast("Il ne reste que la carcasse… Marcel arrive avec la dépanneuse.")
		_tow_in = 8.0
	else:
		main.hud.toast("Le feu est éteint. Laisse refroidir, puis passe à l'atelier : des pièces ont souffert.")


# --- Dans l'habitacle -------------------------------------------------------------------------

func _breathe(delta: float) -> void:
	var fire := _car.blaze
	var inside: bool = main.driving and fire.alight and fire.level > 0.30
	_smoked = _smoked + delta if inside else 0.0
	_cough -= delta
	if inside and _cough <= 0.0:
		_cough = randf_range(2.6, 4.6)
		Son.play("toux_%d" % (randi() % 2), -6.0, randf_range(0.94, 1.06))
	var thick := clampf(smoothstep(0.30, 0.75, fire.level) * 0.62 + _smoked * 0.022, 0.0, 0.88) if inside else 0.0
	_veil.color.a = move_toward(_veil.color.a, thick, delta * 0.4)
	_veil.visible = _veil.color.a > 0.004
	if inside and (_smoked > 13.0 or fire.level > 0.66):
		_jump_out()


## On ne reste jamais dans une voiture en feu : elle s'arrête et le conducteur en sort, sans une égratignure.
func _jump_out() -> void:
	if main._boarding or main.events.active():
		return
	_car.controlled = false
	_car.park()
	if _car.linear_velocity.length() < 6.0:
		main.hud.toast("Tu tousses, tu n'y vois plus rien : tu sors juste à temps.")
		main.leave_fast()


# --- Extincteur ----------------------------------------------------------------------------------

func charge() -> float:
	return float(_car.look.get("extinguisher", 0.0)) if _car != null else 0.0


func _near(pos: Vector3) -> bool:
	return _car != null and _car.blaze.alight and pos.distance_to(_car.global_position) < float(_car.info["half_length"]) + REACH


## Ce qu'on peut faire, à pied, devant sa voiture en feu.
func offer(pos: Vector3) -> String:
	if not _near(pos):
		return ""
	if charge() <= 0.0:
		return "Pas d'extincteur ! Éloigne-toi du feu."
	return "[%s] Maintiens pour éteindre le feu (extincteur : %d %%)" % [Controls.label("interact"), ceili(charge() * 100.0)]


func _spray(delta: float) -> void:
	var avatar: Node3D = main.avatar
	spraying = not main.driving and main.modal == null and charge() > 0.0 and _near(avatar.global_position) and Input.is_action_pressed("interact")
	if spraying:
		_car.look["extinguisher"] = maxf(0.0, charge() - delta / EMPTYING)
		if charge() <= 0.0:
			main.hud.toast("L'extincteur est vide.")
		_car.blaze.douse(_car, POWER * delta)
	if spraying or _jet != null:
		aim(avatar.global_position, _car.global_transform * Vector3(0, 0.75, float(_car.info["cowl"][1]) - 0.35), spraying)


## Jet de poudre d'un point à un autre ; il sert aussi aux vues d'essai.
func aim(from: Vector3, to: Vector3, on: bool) -> void:
	if _jet == null:
		_build_jet()
	var hand := from + Vector3.UP * 1.05
	var way := to - hand
	_bottle.visible = on
	if on:
		_bottle.global_position = hand + way.limit_length(0.30) + Vector3.DOWN * 0.10
		_jet.global_position = hand + way.limit_length(0.45)
		_jet.look_at(to, Vector3.UP)
		_hiss.global_position = _jet.global_position
		if main != null:
			main.avatar.body.rotation.y = atan2(-way.x, -way.z)
			main.avatar.body.gesture("arroser", 0.3)
	_jet.emitting = on
	if _hiss.playing != on:
		_hiss.playing = on


func _build_jet() -> void:
	_jet = CPUParticles3D.new()
	var quad := QuadMesh.new()
	var powder := ShaderMaterial.new()                       # les bouffées simulées du feu, en blanc
	powder.shader = load("res://shaders/feu_fumee.gdshader")
	powder.set_shader_parameter("six_a", load("res://assets/textures/feu_fumee_a.png"))
	powder.set_shader_parameter("six_b", load("res://assets/textures/feu_fumee_b.png"))
	powder.set_shader_parameter("soot", Color(0.93, 0.93, 0.95))
	powder.set_shader_parameter("milk", 0.8)
	powder.render_priority = 2
	quad.material = powder
	_jet.mesh = quad
	_jet.amount = 80
	_jet.lifetime = 1.3
	_jet.local_coords = false
	_jet.emitting = false
	Puffs.asleep(_jet)
	_jet.direction = Vector3.FORWARD
	_jet.spread = 7.0
	_jet.initial_velocity_min = 5.5
	_jet.initial_velocity_max = 7.5
	_jet.damping_min = 3.0
	_jet.damping_max = 5.0
	_jet.gravity = Vector3(0, -0.4, 0)
	_jet.angle_max = 180.0
	_jet.anim_offset_max = 1.0
	_jet.scale_amount_min = 1.2
	_jet.scale_amount_max = 2.2
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.10), 0.0, 1.4)
	grow.add_point(Vector2(1, 1.0))
	_jet.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.10, 0.6, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.75), Color(0.95, 0.95, 0.97, 0.0)])
	_jet.color_ramp = fade
	_jet.layers = 2
	add_child(_jet)
	_bottle = MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.045
	tube.bottom_radius = 0.055
	tube.height = 0.34
	tube.radial_segments = 16
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.60, 0.03, 0.02)
	red.roughness = 0.35
	tube.material = red
	_bottle.mesh = tube
	add_child(_bottle)
	_hiss = AudioStreamPlayer3D.new()
	_hiss.stream = Son.stream("extincteur")
	_hiss.bus = "Bruitages"
	_hiss.unit_size = 4.0
	add_child(_hiss)
