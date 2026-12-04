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


## Adds any missing default actions to the InputMap.
static func ensure_actions() -> void:
	for action: StringName in DEFAULTS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for keycode: int in DEFAULTS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = keycode
			InputMap.action_add_event(action, event)
