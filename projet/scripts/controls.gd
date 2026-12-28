extends Node
## Actions clavier et manette. Les touches sont définies par leur position physique :
## sur un clavier AZERTY, les touches de déplacement sont donc Z Q S D.

const KEYS := {
	"throttle": [KEY_W, KEY_UP], "brake": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT],
	"right": [KEY_D, KEY_RIGHT], "handbrake": [KEY_SPACE], "jump": [KEY_SPACE], "interact": [KEY_E], "enter": [KEY_F],
	"camera": [KEY_C], "reset": [KEY_R], "lights": [KEY_L], "radio": [KEY_N], "map": [KEY_SEMICOLON, KEY_M], "blink_left": [KEY_Z], "blink_right": [KEY_X], "horn": [KEY_H], "gearbox": [KEY_T],
	"shift_up": [KEY_SHIFT], "shift_down": [KEY_CTRL], "run": [KEY_SHIFT], "pause": [KEY_ESCAPE],
	"accept": [KEY_O], "decline": [KEY_I], "chat": [KEY_ENTER, KEY_KP_ENTER], "players": [KEY_TAB], "phone": [KEY_P],
	# À pied : mêmes touches que la conduite, mais le stick gauche à la manette
	"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
}
const BUTTONS := {
	"handbrake": JOY_BUTTON_B, "jump": JOY_BUTTON_B, "interact": JOY_BUTTON_A, "enter": JOY_BUTTON_Y, "camera": JOY_BUTTON_X,
	"reset": JOY_BUTTON_BACK, "lights": JOY_BUTTON_DPAD_UP, "horn": JOY_BUTTON_LEFT_STICK,
	"gearbox": JOY_BUTTON_DPAD_DOWN, "radio": JOY_BUTTON_DPAD_RIGHT, "map": JOY_BUTTON_DPAD_LEFT, "shift_up": JOY_BUTTON_RIGHT_SHOULDER,
	"shift_down": JOY_BUTTON_LEFT_SHOULDER, "run": JOY_BUTTON_LEFT_SHOULDER, "pause": JOY_BUTTON_START,
	"phone": JOY_BUTTON_DPAD_UP,
	"accept": JOY_BUTTON_RIGHT_STICK, "chat": JOY_BUTTON_RIGHT_STICK,
}
const AXES := {
	"throttle": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "brake": [JOY_AXIS_TRIGGER_LEFT, 1.0],
	"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0],
	"move_forward": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0],
}


func _ready() -> void:
	# Manette dans les menus : A valide, B ferme la fenêtre
	for entry in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var menu_button := InputEventJoypadButton.new()
		menu_button.button_index = entry[1]
		InputMap.action_add_event(entry[0], menu_button)
	for action in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.15)
		for key in KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
		if BUTTONS.has(action):
			var b := InputEventJoypadButton.new()
			b.button_index = BUTTONS[action]
			InputMap.action_add_event(action, b)
		if AXES.has(action):
			var m := InputEventJoypadMotion.new()
			m.axis = AXES[action][0]
			m.axis_value = AXES[action][1]
			InputMap.action_add_event(action, m)


## Nom de la touche tel qu'il est écrit sur le clavier du joueur ; à la manette ou au doigt, le dessin du bouton.
func label(action: String) -> String:
	var drawn := Plateforme.label(action)
	if drawn != "":
		return drawn
	if action == "map":
		return "M"                         # posé à la place du M français et du M américain
	var physical: Key = KEYS[action][0]
	if physical == KEY_SPACE:
		return "Espace"
	if physical == KEY_ESCAPE:
		return "Échap"
	if physical == KEY_SHIFT:
		return "Maj"
	if physical == KEY_ENTER:
		return "Entrée"
	if physical == KEY_TAB:
		return "Tab"
	var code := KEY_NONE
	if DisplayServer.get_name() != "headless":
		code = DisplayServer.keyboard_get_keycode_from_physical(physical)
	if code == KEY_NONE:
		code = physical
	return OS.get_keycode_string(code)
