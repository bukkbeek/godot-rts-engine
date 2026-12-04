class_name RTSInput
extends Object
## Default input actions. Created at runtime if the project does not define them,
## so the framework works without editing the Input Map. Rebind them in
## Project Settings > Input Map by adding actions with the same names.

const CAMERA_LEFT := &"rts_camera_left"
const CAMERA_RIGHT := &"rts_camera_right"
const CAMERA_FORWARD := &"rts_camera_forward"
const CAMERA_BACK := &"rts_camera_back"
const CAMERA_ROTATE_LEFT := &"rts_camera_rotate_left"
const CAMERA_ROTATE_RIGHT := &"rts_camera_rotate_right"
const QUEUE_MODIFIER := &"rts_queue"
const CANCEL := &"rts_cancel"
const SELECT_IDLE_WORKER := &"rts_select_idle_worker"
const DELETE := &"rts_delete"
const MENU := &"rts_menu"
const PAUSE := &"rts_pause"
const SPEED_UP := &"rts_speed_up"
const SPEED_DOWN := &"rts_speed_down"
## Command card slots, left to right and top to bottom: actions rts_card_0 ... rts_card_14.
## The default keys mirror the card's grid on the keyboard and avoid WASD, Q/E and P.
const CARD_KEYS: Array[Key] = [
	KEY_R, KEY_T, KEY_Y, KEY_U, KEY_I,
	KEY_F, KEY_G, KEY_H, KEY_J, KEY_K,
	KEY_Z, KEY_X, KEY_C, KEY_V, KEY_B,
]

const DEFAULTS := {
	CAMERA_LEFT: [KEY_A, KEY_LEFT],
	CAMERA_RIGHT: [KEY_D, KEY_RIGHT],
	CAMERA_FORWARD: [KEY_W, KEY_UP],
	CAMERA_BACK: [KEY_S, KEY_DOWN],
	CAMERA_ROTATE_LEFT: [KEY_Q],
	CAMERA_ROTATE_RIGHT: [KEY_E],
	QUEUE_MODIFIER: [KEY_SHIFT],
	CANCEL: [KEY_ESCAPE],
	SELECT_IDLE_WORKER: [KEY_PERIOD],
	DELETE: [KEY_DELETE],
	MENU: [KEY_F10],
	PAUSE: [KEY_P, KEY_PAUSE],
	SPEED_UP: [KEY_EQUAL, KEY_KP_ADD],
	SPEED_DOWN: [KEY_MINUS, KEY_KP_SUBTRACT],
}


## Action name of command card slot [param index].
static func card_action(index: int) -> StringName:
	return StringName("rts_card_%d" % index)


## The key shown on command card slot [param index] ("" when unbound).
static func card_key_label(index: int) -> String:
	var action := card_action(index)
	if not InputMap.has_action(action):
		return ""
	for event in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key != null:
			var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
			return OS.get_keycode_string(code)
	return ""


## Adds any missing default actions to the InputMap.
static func ensure_actions() -> void:
	for i in CARD_KEYS.size():
		var action := card_action(i)
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var event := InputEventKey.new()
			event.physical_keycode = CARD_KEYS[i]
			InputMap.action_add_event(action, event)
	for action: StringName in DEFAULTS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for keycode: int in DEFAULTS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = keycode
			InputMap.action_add_event(action, event)
