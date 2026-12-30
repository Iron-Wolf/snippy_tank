extends Node
## Players input bindings (keyboard and/or gamepad).
## The configuration is saved locally in "user://" (on Web, it's stored in the
## browser IndexedDB), so we don't need to remap on every launch.
## The InputMap actions "pX_<action>" are rebuilt from this configuration,
## so the gameplay code (player.gd) doesn't need to know about it.

const SAVE_PATH: String = "user://controls.cfg"
const SAVE_VERSION: int = 1
const DEADZONE: float = 0.5
const ACTIONS = [
	"move_left", "move_right", "move_up", "move_down",
	"aim_left", "aim_right", "aim_up", "aim_down",
	"shoot",
]

enum Mode {
	KEYBOARD,
	GAMEPAD,
	BOTH,
}

# names for the "standard" gamepad layout (Xbox like), by JoyButton index
const JOY_BUTTON_NAMES = [
	"A", "B", "X", "Y", "Back", "Guide", "Start", "L3", "R3",
	"LB", "RB", "D-Pad Up", "D-Pad Down", "D-Pad Left", "D-Pad Right",
]
const MAX_PAD_NAME_LENGTH: int = 25

## index 0 is player 1. Each entry :
## { "mode": Mode, "joy_device": int,
##   "keyboard": { action: binding }, "joypad": { action: binding } }
## binding = {"key": physical_keycode, "label": key_label (optional)}
##   or {"button": index} or {"axis": index, "value": -1.0|1.0}
##   (missing action = unbound)
var players: Array[Dictionary] = []
## "false" on the first launch (nothing saved yet)
var has_saved_config: bool = false
## the controls menu is opened only once per session, on the first launch
var first_setup_shown: bool = false

func _ready() -> void:
	_add_ui_joypad_buttons()
	_load()
	apply_all()

## Godot doesn't map the gamepad A / B buttons to "ui_accept" / "ui_cancel"
## by default. Add them, so every menu works natively with a gamepad
## (press buttons, open OptionButton lists, close popups with B...)
func _add_ui_joypad_buttons() -> void:
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var ev: InputEventJoypadButton = InputEventJoypadButton.new()
		ev.device = -1 # all devices
		ev.button_index = pair[1]
		if not InputMap.action_has_event(pair[0], ev):
			InputMap.action_add_event(pair[0], ev)

#region defaults
func _key(code: Key) -> Dictionary:
	return {"key": code}

func _axis(axis: JoyAxis, value: float) -> Dictionary:
	return {"axis": axis, "value": value}

func default_player(id: int) -> Dictionary:
	var mode: Mode = Mode.GAMEPAD
	var keyboard: Dictionary = {}
	# physical keys = position on the keyboard (QWERTY names), so it's
	# the same for everyone: WASD on QWERTY is ZQSD on AZERTY
	match id:
		1:
			mode = Mode.BOTH
			keyboard = {
				"move_left": _key(KEY_A), "move_right": _key(KEY_D),
				"move_up": _key(KEY_W), "move_down": _key(KEY_S),
				"aim_left": _key(KEY_LEFT), "aim_right": _key(KEY_RIGHT),
				"aim_up": _key(KEY_UP), "aim_down": _key(KEY_DOWN),
				"shoot": _key(KEY_SPACE),
			}
		2:
			mode = Mode.BOTH
			# K O L M (on AZERTY), "M" is at the ";" position on QWERTY
			keyboard = {
				"move_left": _key(KEY_K), "move_right": _key(KEY_SEMICOLON),
				"move_up": _key(KEY_O), "move_down": _key(KEY_L),
				"shoot": _key(KEY_P),
			}
	return {
		"mode": mode,
		"joy_device": id - 1,
		"keyboard": keyboard,
		"joypad": {
			"move_left": _axis(JOY_AXIS_LEFT_X, -1), "move_right": _axis(JOY_AXIS_LEFT_X, 1),
			"move_up": _axis(JOY_AXIS_LEFT_Y, -1), "move_down": _axis(JOY_AXIS_LEFT_Y, 1),
			"aim_left": _axis(JOY_AXIS_RIGHT_X, -1), "aim_right": _axis(JOY_AXIS_RIGHT_X, 1),
			"aim_up": _axis(JOY_AXIS_RIGHT_Y, -1), "aim_down": _axis(JOY_AXIS_RIGHT_Y, 1),
			"shoot": _axis(JOY_AXIS_TRIGGER_RIGHT, 1),
		},
	}
#endregion

#region public API
func get_player(id: int) -> Dictionary:
	return players[id - 1]

func get_joy_device(id: int) -> int:
	return players[id - 1]["joy_device"]

func set_mode(id: int, mode: int) -> void:
	players[id - 1]["mode"] = clampi(mode, 0, Mode.size() - 1)
	_save_and_apply()

func set_joy_device(id: int, device: int) -> void:
	players[id - 1]["joy_device"] = device
	_save_and_apply()

func reset_player(id: int) -> void:
	players[id - 1] = default_player(id)
	_save_and_apply()

## bind "event" (key, joypad button or joypad axis) to the player's action
func set_binding_from_event(id: int, action: String, event: InputEvent) -> void:
	var binding: Dictionary = event_to_binding(event)
	if binding.is_empty():
		return
	var kind: String = "keyboard" if binding.has("key") else "joypad"
	if kind == "joypad":
		# the gamepad used to remap becomes the player's gamepad
		players[id - 1]["joy_device"] = event.device
	var device: int = players[id - 1]["joy_device"]
	# remove the same input everywhere else (keyboard is shared by everyone,
	# gamepad inputs only conflict on the same device)
	for p: Dictionary in players:
		if kind == "joypad" and p["joy_device"] != device:
			continue
		for a in ACTIONS:
			if _same_binding(p[kind].get(a, {}), binding):
				p[kind].erase(a)
	players[id - 1][kind][action] = binding
	# binding a device that is not used: enable it
	var mode: int = players[id - 1]["mode"]
	if (kind == "keyboard" and mode == Mode.GAMEPAD) \
		or (kind == "joypad" and mode == Mode.KEYBOARD):
		players[id - 1]["mode"] = Mode.BOTH
	_save_and_apply()

func event_to_binding(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		var code: Key = event.physical_keycode
		if code == KEY_NONE:
			code = event.keycode
		# keep the label of the user keyboard layout, for display only
		return {"key": code, "label": event.key_label}
	if event is InputEventJoypadButton:
		return {"button": event.button_index}
	if event is InputEventJoypadMotion:
		return _axis(event.axis, 1.0 if event.axis_value > 0 else -1.0)
	return {}

func _same_binding(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	if a.has("key") and b.has("key"):
		return int(a["key"]) == int(b["key"])
	if a.has("button") and b.has("button"):
		return int(a["button"]) == int(b["button"])
	if a.has("axis") and b.has("axis"):
		return int(a["axis"]) == int(b["axis"]) \
			and signf(float(a["value"])) == signf(float(b["value"]))
	return false

func binding_to_text(b: Dictionary) -> String:
	if b.has("key"):
		var label: Key = int(b.get("label", KEY_NONE)) as Key
		if label == KEY_NONE:
			# default binding: try to display it with the user keyboard layout
			label = DisplayServer.keyboard_get_keycode_from_physical(int(b["key"]) as Key)
		if label == KEY_NONE:
			label = int(b["key"]) as Key
		return OS.get_keycode_string(label)
	if b.has("button"):
		var i: int = int(b["button"])
		return JOY_BUTTON_NAMES[i] if i < JOY_BUTTON_NAMES.size() else "Button %s" % i
	if b.has("axis"):
		var a: int = int(b["axis"])
		var positive: bool = float(b["value"]) > 0
		match a:
			JOY_AXIS_LEFT_X: return "L-Stick " + ("Right" if positive else "Left")
			JOY_AXIS_LEFT_Y: return "L-Stick " + ("Down" if positive else "Up")
			JOY_AXIS_RIGHT_X: return "R-Stick " + ("Right" if positive else "Left")
			JOY_AXIS_RIGHT_Y: return "R-Stick " + ("Down" if positive else "Up")
			JOY_AXIS_TRIGGER_LEFT: return "LT"
			JOY_AXIS_TRIGGER_RIGHT: return "RT"
		return "Axis %s %s" % [a, "+" if positive else "-"]
	return "---"

func joy_device_to_text(device: int) -> String:
	if not Input.get_connected_joypads().has(device):
		return "Pad %s (not detected)" % (device + 1)
	var pad_name: String = Input.get_joy_name(device)
	if pad_name.length() > MAX_PAD_NAME_LENGTH:
		pad_name = pad_name.substr(0, MAX_PAD_NAME_LENGTH) + "..."
	return "Pad %s: %s" % [device + 1, pad_name]
#endregion

#region InputMap
func apply_all() -> void:
	for id in range(1, players.size() + 1):
		apply_player(id)

## rebuild the "pX_<action>" actions of the player
func apply_player(id: int) -> void:
	var p: Dictionary = players[id - 1]
	for action in ACTIONS:
		var action_name: String = "p%s_%s" % [id, action]
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name, DEADZONE)
		InputMap.action_erase_events(action_name)
		InputMap.action_set_deadzone(action_name, DEADZONE)
		if p["mode"] != Mode.GAMEPAD:
			var ev: InputEvent = _binding_to_event(p["keyboard"].get(action, {}), -1)
			if ev: InputMap.action_add_event(action_name, ev)
		if p["mode"] != Mode.KEYBOARD:
			var ev: InputEvent = _binding_to_event(p["joypad"].get(action, {}), p["joy_device"])
			if ev: InputMap.action_add_event(action_name, ev)

func _binding_to_event(b: Dictionary, device: int) -> InputEvent:
	if b.has("key"):
		var k: InputEventKey = InputEventKey.new()
		k.device = -1 # all devices
		k.physical_keycode = int(b["key"]) as Key
		return k
	if b.has("button"):
		var jb: InputEventJoypadButton = InputEventJoypadButton.new()
		jb.device = device
		jb.button_index = int(b["button"]) as JoyButton
		return jb
	if b.has("axis"):
		var jm: InputEventJoypadMotion = InputEventJoypadMotion.new()
		jm.device = device
		jm.axis = int(b["axis"]) as JoyAxis
		jm.axis_value = float(b["value"])
		return jm
	return null
#endregion

#region save / load
func _save_and_apply() -> void:
	save()
	apply_all()

func save() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("meta", "version", SAVE_VERSION)
	for id in range(1, players.size() + 1):
		var section: String = "player_%s" % id
		var p: Dictionary = players[id - 1]
		cfg.set_value(section, "mode", p["mode"])
		cfg.set_value(section, "joy_device", p["joy_device"])
		cfg.set_value(section, "keyboard", p["keyboard"])
		cfg.set_value(section, "joypad", p["joypad"])
	var err: Error = cfg.save(SAVE_PATH)
	if err != OK:
		Utils.log_error("cannot save controls (error %s)" % err)
	else:
		has_saved_config = true

func _load() -> void:
	players = []
	for id in range(1, GameState.MAX_PLAYER + 1):
		players.push_back(default_player(id))
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return # first launch: keep defaults
	if cfg.get_value("meta", "version", 0) != SAVE_VERSION:
		return # old format: keep defaults
	has_saved_config = true
	for id in range(1, GameState.MAX_PLAYER + 1):
		var section: String = "player_%s" % id
		if not cfg.has_section(section):
			continue
		var p: Dictionary = players[id - 1]
		p["mode"] = clampi(int(cfg.get_value(section, "mode", p["mode"])), 0, Mode.size() - 1)
		p["joy_device"] = int(cfg.get_value(section, "joy_device", p["joy_device"]))
		var keyboard = cfg.get_value(section, "keyboard", p["keyboard"])
		if keyboard is Dictionary:
			p["keyboard"] = keyboard
		var joypad = cfg.get_value(section, "joypad", p["joypad"])
		if joypad is Dictionary:
			p["joypad"] = joypad
#endregion
