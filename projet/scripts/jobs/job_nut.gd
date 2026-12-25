class_name JobNut
extends MeshInstance3D
## Une vis que l'on tourne vraiment : elle cède d'un coup, se dévisse, se revisse à la main, puis se serre au couple.
## À gauche on dévisse, à droite on visse. Trop fort, elle casse ; pas assez, elle se desserrera.

const BREAK := 1.6                       # fois le bon couple

var home := Vector3.ZERO
var axis := Vector3.LEFT                 # par où elle sort
var out := 0.0                           # 0 : au contact ; 1 : sortie
var torque := 0.0                        # newtons-mètres
var goal := 110.0
var stuck := 0.0                         # effort qu'il reste à fournir pour la débloquer (radians)
var travel := 7.0                        # radians entre « au contact » et « sortie »
var broken := false
var angle := 0.0
var _frame := Basis()


func setup(at: Vector3, direction: Vector3, target: float, tight: bool, size := 1.0) -> JobNut:
	home = at
	axis = direction.normalized()
	goal = target
	mesh = Workshop._hex()
	material_override = Workshop._steel
	layers = 2
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var side := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.UP).normalized()
	_frame = Basis(side, axis, side.cross(axis)).scaled_local(Vector3.ONE * size)
	if tight:
		torque = goal
		stuck = 0.9
	else:
		out = 1.0
	place()
	return self


## Tourne de "by" radians. Rend ce qui vient d'arriver : "cede", "sortie", "contact", "clic", "casse" ou "".
func turn(by: float) -> String:
	if broken:
		return ""
	var what := ""
	if by < 0.0:
		if stuck > 0.0 and torque > 0.0:
			stuck += by
			angle += by * 0.12                      # la clé force, la vis bouge à peine
			if stuck <= 0.0:
				torque = 0.0
				what = "cede"
		elif torque > 0.0:
			torque = maxf(0.0, torque + by * goal / 3.4)
			angle += by
		elif out < 1.0:
			out = minf(1.0, out - by / travel)
			angle += by
			if out >= 1.0:
				what = "sortie"
	elif by > 0.0:
		if out > 0.0:
			out = maxf(0.0, out - by / travel)
			angle += by
			if out <= 0.0:
				what = "contact"
		else:
			var before := torque
			torque += by * goal / 3.4
			stuck = 0.0
			angle += by * 0.5
			if torque > goal * BREAK:
				broken = true
				what = "casse"
			elif before < goal and torque >= goal:
				what = "clic"
	place()
	return what


func place() -> void:
	visible = out < 1.0 or torque > 0.0
	# la tête pointe vers l'extérieur ; vissée vers la droite quand on la regarde de face
	transform = Transform3D(_frame * Basis(Vector3.UP, -angle), home + axis * (0.002 + out * 0.034 + (0.012 if broken else 0.0)))


## De 0 à 1 : bien serrée, un peu mou, trop fort, cassée.
func grade() -> float:
	if broken:
		return 0.0
	var r := torque / goal
	if r >= 0.9 and r <= 1.12:
		return 1.0
	if r > 1.12:
		return 0.7 if r <= 1.3 else 0.4
	return 0.7 if r >= 0.75 else 0.25


func verdict() -> String:
	if broken:
		return "cassée"
	var r := torque / goal
	return "trop serrée" if r > 1.12 else ("un peu molle" if r < 0.9 else "")
