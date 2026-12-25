class_name Manettes
extends RefCounted
## Les manettes : leur marque, et le dessin du bouton qui sert à une action.

## Boutons et axes de Godot, dans les noms de Dessins.KEYS.
const BUTTONS := {JOY_BUTTON_A: "a", JOY_BUTTON_B: "b", JOY_BUTTON_X: "x", JOY_BUTTON_Y: "y", JOY_BUTTON_BACK: "back", JOY_BUTTON_GUIDE: "guide",
	JOY_BUTTON_START: "start", JOY_BUTTON_LEFT_STICK: "l3", JOY_BUTTON_RIGHT_STICK: "r3", JOY_BUTTON_LEFT_SHOULDER: "l1", JOY_BUTTON_RIGHT_SHOULDER: "r1",
	JOY_BUTTON_DPAD_UP: "up", JOY_BUTTON_DPAD_DOWN: "down", JOY_BUTTON_DPAD_LEFT: "left", JOY_BUTTON_DPAD_RIGHT: "right"}
const AXES := {JOY_AXIS_TRIGGER_LEFT: "l2", JOY_AXIS_TRIGGER_RIGHT: "r2", JOY_AXIS_LEFT_X: "lstick", JOY_AXIS_LEFT_Y: "lstick",
	JOY_AXIS_RIGHT_X: "rstick", JOY_AXIS_RIGHT_Y: "rstick"}
const NAMES := {
	"xbox": ["xbox", "x-box", "xinput", "microsoft"],
	"playstation": ["playstation", "dualshock", "dualsense", "ps3", "ps4", "ps5", "sony", "wireless controller"],
	"nintendo": ["nintendo", "switch", "joy-con", "joycon", "pro controller"],
	"deck": ["steam deck", "steam controller", "valve"],
}
const MAKERS := {1118: "xbox", 1356: "playstation", 1406: "nintendo", 10462: "deck"}


## Marque d'une manette, d'après son nom puis son fabricant ; une manette inconnue a presque toujours les lettres d'une Xbox.
static func brand_of(title: String, maker := 0) -> String:
	var low := title.to_lower()
	for brand: String in NAMES:
		for word: String in NAMES[brand]:
			if low.contains(word):
				return brand
	return MAKERS.get(maker, "xbox")


static func brand(device: int) -> String:
	return brand_of(Input.get_joy_name(device), int(Input.get_joy_info(device).get("vendor_id", 0)))


## Le bouton (dans les noms de Dessins.KEYS) qui déclenche une action, ou "" si la manette n'en a pas.
static func key_of(action: String) -> String:
	if not InputMap.has_action(action):
		return ""
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			return BUTTONS.get((event as InputEventJoypadButton).button_index, "")
		if event is InputEventJoypadMotion:
			return AXES.get((event as InputEventJoypadMotion).axis, "")
	return ""


static func is_known(device: int) -> bool:
	return Input.is_joy_known(device)
