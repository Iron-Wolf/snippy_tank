extends Control

@onready var winning_score:HSlider = get_node("%WinningScore")
@onready var winning_score_value:Label = get_node("%WinningScoreValue")
@onready var player_count:OptionButton = get_node("%PlayerCount")
@onready var control:OptionButton = get_node("%Control")
@onready var shot_cooldown:HSlider = get_node("%ShotCooldown")
@onready var shot_cooldown_value:Label = get_node("%ShotCooldownValue")
@onready var random_levels:Button = get_node("%RandomLevels")
@onready var rounds_by_level:HSlider = get_node("%RoundsByLevel")
@onready var rounds_by_level_value:Label = get_node("%RoundsByLevelValue")
@onready var power_up_timer:HSlider = get_node("%PowerUpTimer")
@onready var power_up_timer_value:Label = get_node("%PowerUpTimerValue")
@onready var master_volume:HSlider = get_node("%MasterVolume")
@onready var master_volume_value:Label = get_node("%MasterVolumeValue")
@onready var description:Label = get_node("%Description")
@onready var back_btn:Button = get_node("%BackBtn")
@onready var tab_container: TabContainer = get_node("TabContainer")
@onready var controls_list: VBoxContainer = get_node("%ControlsList")

## name of the tab to display when opened (set it before "add_child")
var initial_tab: String = ""

## displayed at the bottom (tooltips are only visible with a mouse)
const DEFAULT_HELP: String = \
	"D-Pad / Stick: move   A / Enter: select   B / Esc: back   LB / RB: change tab" + \
	"   Right stick: scroll"
const SCROLL_SPEED: float = 1500 # pixels / sec, with the stick fully tilted
const SCROLL_DEADZONE: float = 0.3
var SCHEME_HELP = {
	PlayerState.Scheme.SIMPLE: "SIMPLE: the tank goes where the left stick points " + \
		"(it turns by itself). The right stick aims the barrel. Best for new players.",
	PlayerState.Scheme.ARCADE: "ARCADE: drive it like a car. Left stick up = accelerate, " + \
		"down = brake / reverse, left / right = steer. The right stick aims the barrel.",
	PlayerState.Scheme.EXPERT: "EXPERT: real tank tracks. Left stick up / down = left track, " + \
		"right stick up / down = right track. The barrel is locked forward.",
}

#region controls remapping
const CONTROLS_FONT_SIZE: int = 30
const REMAP_TIMEOUT: float = 5.0 # sec (the only way to cancel with a gamepad)
const REMAP_AXIS_THRESHOLD: float = 0.6
const REMAP_COOLDOWN_MS: int = 300 # ignore inputs right after a remap
const ACTION_NAMES = {
	"move_left": "Move left", "move_right": "Move right",
	"move_up": "Move up", "move_down": "Move down",
	"aim_left": "Aim left", "aim_right": "Aim right",
	"aim_up": "Aim up", "aim_down": "Aim down",
	"shoot": "Shoot",
}
const MODE_NAMES = ["Keyboard", "Gamepad", "Keyboard + Gamepad"]

var _refreshers: Array[Callable] = [] # update texts after a change
var _action_labels: Dictionary = {} # Label -> input action name
var _remap_button: Button = null # null = not remapping
var _remap_player: int = 0
var _remap_action: String = ""
var _remap_kind: String = "" # "keyboard" or "joypad"
var _remap_time_left: float = 0
var _remap_axis_start: Dictionary = {} # "device:axis" -> value
var _remap_ignore_until: int = 0
#endregion

func _ready() -> void:
	#region CONTROLS
	_build_controls()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	if initial_tab != "" and tab_container.has_node(initial_tab):
		tab_container.current_tab = tab_container.get_tab_idx_from_control(
			tab_container.get_node(initial_tab))
	#endregion
	
	#region GENERAL
	winning_score.value = GameState.winning_score
	winning_score_value.text = str(GameState.winning_score)
	winning_score.value_changed.connect(func(value: float):
		GameState.winning_score = int(value)
		winning_score_value.text = str(int(value)))
	
	for i in range(1, GameState.MAX_PLAYER+1):
		player_count.add_item(str(i))
	player_count.select(GameState.player_number-1)
	player_count.item_selected.connect(func(index: int):
		GameState.player_number = index+1
		_build_controls())
	#endregion
	
	#region GAMEPLAY
	for ctrl_scheme in PlayerState.Scheme:
		control.add_item(ctrl_scheme.capitalize())
		control.set_item_tooltip(control.item_count - 1, 
			SCHEME_HELP[PlayerState.Scheme[ctrl_scheme]])
	control.select(PlayerState.control_scheme)
	control.tooltip_text = SCHEME_HELP[PlayerState.control_scheme]
	control.item_selected.connect(func(index: int):
		PlayerState.control_scheme = index as PlayerState.Scheme
		control.tooltip_text = SCHEME_HELP[index]
		description.text = control.tooltip_text)
	# explain the highlighted scheme, while browsing the list with a gamepad
	control.get_popup().id_focused.connect(func(id: int):
		description.text = SCHEME_HELP.get(id, DEFAULT_HELP))
	
	shot_cooldown.value = PlayerState.shoot_timer
	shot_cooldown_value.text = "%.2fs" % PlayerState.shoot_timer
	shot_cooldown.value_changed.connect(func(value: float):
		PlayerState.shoot_timer = value if value != 0 else 0.01
		shot_cooldown_value.text = "%.2fs" % value)
	
	random_levels.button_pressed = GameState.random_levels
	_style_toggle(random_levels, GameState.random_levels)
	random_levels.toggled.connect(func(on: bool):
		GameState.random_levels = on
		_style_toggle(random_levels, on))
	
	rounds_by_level.value = GameState.max_round_by_level
	rounds_by_level_value.text = str(GameState.max_round_by_level)
	rounds_by_level.value_changed.connect(func(value: float):
		GameState.max_round_by_level = int(value)
		rounds_by_level_value.text = str(int(value)))
	
	power_up_timer.value = GameState.timer_power_up
	power_up_timer_value.text = "%ss" % GameState.timer_power_up
	power_up_timer.value_changed.connect(func(value: float):
		GameState.timer_power_up = int(value)
		power_up_timer_value.text = "%ss" % int(value))
	#endregion
	
	#region AUDIO
	master_volume.value = GameState.master_volume * 100
	master_volume_value.text = "%s%%" % int(master_volume.value)
	master_volume.value_changed.connect(func(value: float):
		GameState.set_master_volume(value / 100)
		master_volume_value.text = "%s%%" % int(value))
	#endregion
	
	back_btn.pressed.connect(_close)
	# Back can't lose the focus by going left / right / down
	back_btn.focus_neighbor_left = NodePath(".")
	back_btn.focus_neighbor_right = NodePath(".")
	back_btn.focus_neighbor_bottom = NodePath(".")
	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	tab_container.tab_changed.connect(func(_tab: int):
		_update_back_neighbor.call_deferred())
	back_btn.grab_focus() # temporary, in case the tab is not ready yet
	_focus_current_tab()

## ON/OFF button: green when ON, white (theme) when OFF
func _style_toggle(b: Button, on: bool) -> void:
	b.text = "ON" if on else "OFF"
	for style in ["normal", "hover", "pressed", "hover_pressed"]:
		if on:
			var sb: StyleBoxFlat = StyleBoxFlat.new()
			sb.bg_color = Color(0.3, 0.8, 0.35)
			sb.set_corner_radius_all(20)
			b.add_theme_stylebox_override(style, sb)
		else:
			b.remove_theme_stylebox_override(style)

func _close() -> void:
	if _remap_button != null or not visible:
		return
	# also mark the controls as "configured" (no auto-open next launch)
	InputConfig.save()
	GameState.reset_state()
	hide()

func _input(event: InputEvent) -> void:
	if _remap_button != null:
		# waiting for a new binding: catch everything
		get_viewport().set_input_as_handled()
		_capture_remap(event)
		return
	if not is_visible_in_tree():
		return
	# "B" on gamepad or "Esc" on keyboard: go back
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
		return
	# switch tab with LB / RB
	if event is InputEventJoypadButton and event.pressed and \
		(event.button_index == JOY_BUTTON_LEFT_SHOULDER or \
		event.button_index == JOY_BUTTON_RIGHT_SHOULDER):
		var step: int = 1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1
		get_viewport().set_input_as_handled()
		tab_container.current_tab = wrapi(
			tab_container.current_tab + step, 0, tab_container.get_tab_count())
		_focus_current_tab()
		return
	# don't trigger the focused button with the press used to remap
	if event.is_action_pressed("ui_accept") and Time.get_ticks_msec() < _remap_ignore_until:
		get_viewport().set_input_as_handled()
		return
	Utils.press_focused_with_gamepad(get_viewport(), event)

## show the help of the focused element (tooltips need a mouse)
var _focused_slider: Range = null
func _on_focus_changed(node: Control) -> void:
	if node == null or not is_ancestor_of(node):
		return
	# sliders have no focus box on every Godot version: tint them
	if is_instance_valid(_focused_slider):
		_focused_slider.modulate = Color.WHITE
	_focused_slider = node as Range
	if _focused_slider != null:
		_focused_slider.modulate = Color(1, 0.85, 0)
	description.text = node.tooltip_text if node.tooltip_text != "" else DEFAULT_HELP

## "up" from Back goes to the last element of the current tab
func _update_back_neighbor() -> void:
	var focusables: Array[Control] = []
	_find_all_focusable(tab_container.get_current_tab_control(), focusables)
	if focusables.is_empty():
		back_btn.focus_neighbor_top = NodePath("")
		return
	var last: Control = focusables.back()
	back_btn.focus_neighbor_top = back_btn.get_path_to(last)
	last.focus_neighbor_bottom = last.get_path_to(back_btn)

func _process(delta: float) -> void:
	# live test: highlight the actions currently pressed
	for l: Label in _action_labels:
		var pressed: bool = Input.is_action_pressed(_action_labels[l])
		l.modulate = Color.YELLOW if pressed else Color.WHITE
	
	if _remap_button != null:
		_remap_time_left -= delta
		if _remap_time_left <= 0:
			_end_remap()
		else:
			_remap_button.text = "Press... (%s)" % ceili(_remap_time_left)
	else:
		_scroll_with_right_stick(delta)

## scroll the current tab (if it can scroll) with the right stick of any gamepad
func _scroll_with_right_stick(delta: float) -> void:
	var axis: float = 0
	for device in Input.get_connected_joypads():
		var v: float = Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y)
		if abs(v) > abs(axis):
			axis = v
	if abs(axis) < SCROLL_DEADZONE:
		return
	var scroll: ScrollContainer = _find_scroll(tab_container.get_current_tab_control())
	if scroll != null:
		scroll.scroll_vertical += int(axis * SCROLL_SPEED * delta)

func _find_scroll(node: Node) -> ScrollContainer:
	if node == null:
		return null
	for child in node.get_children():
		if child is ScrollContainer:
			return child
		var found: ScrollContainer = _find_scroll(child)
		if found != null:
			return found
	return null

func _exit_tree() -> void:
	if _remap_button != null:
		_set_ui_cancel_enabled(true)

#region CONTROLS
func _build_controls() -> void:
	if _remap_button != null:
		_end_remap()
	for child in controls_list.get_children():
		controls_list.remove_child(child)
		child.queue_free()
	_refreshers = []
	_action_labels = {}
	
	var help: Label = Label.new()
	help.text = "Select a binding then press a key / button (Esc or wait to cancel).\n" + \
		"Pressed actions are highlighted. LB/RB: change tab.\n" + \
		"Browser: press a button on each gamepad to make it detected."
	help.add_theme_font_size_override("font_size", CONTROLS_FONT_SIZE - 6)
	controls_list.add_child(help)
	
	for id in range(1, GameState.player_number + 1):
		_build_player_controls(id)
	_refresh_controls()
	if is_node_ready():
		_update_back_neighbor.call_deferred()

func _build_player_controls(id: int) -> void:
	var color: Color = [GameState.COLOR_1, GameState.COLOR_2,
		GameState.COLOR_3, GameState.COLOR_4][id - 1]
	
	# header: name | mode | gamepad | reset
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	controls_list.add_child(header)
	var title: Label = Label.new()
	title.text = "P%s" % id
	title.add_theme_color_override("font_color", color)
	title.add_theme_constant_override("outline_size", 8)
	header.add_child(title)
	var mode_btn: Button = _new_button(header)
	mode_btn.tooltip_text = "Input device(s) used by this player"
	mode_btn.pressed.connect(func():
		var mode: int = InputConfig.get_player(id)["mode"]
		InputConfig.set_mode(id, (mode + 1) % InputConfig.Mode.size())
		_refresh_controls())
	var pad_btn: Button = _new_button(header)
	pad_btn.tooltip_text = "Gamepad used by this player (press to switch)"
	pad_btn.pressed.connect(func():
		var pads: Array[int] = Input.get_connected_joypads()
		if pads.is_empty():
			return
		var i: int = pads.find(InputConfig.get_joy_device(id))
		InputConfig.set_joy_device(id, pads[(i + 1) % pads.size()])
		Input.start_joy_vibration(InputConfig.get_joy_device(id), 0.5, 0.5, 0.3)
		_refresh_controls())
	var reset_btn: Button = _new_button(header)
	reset_btn.text = "Reset"
	reset_btn.tooltip_text = "Restore the default controls of P%s" % id
	reset_btn.pressed.connect(func():
		InputConfig.reset_player(id)
		_refresh_controls())
	
	# bindings: action | keyboard | gamepad
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 20)
	controls_list.add_child(grid)
	for text in ["", "Keyboard", "Gamepad"]:
		var l: Label = Label.new()
		l.text = text
		l.add_theme_font_size_override("font_size", CONTROLS_FONT_SIZE)
		grid.add_child(l)
	var key_btns: Dictionary = {}
	var joy_btns: Dictionary = {}
	for action in InputConfig.ACTIONS:
		var l: Label = Label.new()
		l.text = ACTION_NAMES[action]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_font_size_override("font_size", CONTROLS_FONT_SIZE)
		grid.add_child(l)
		_action_labels[l] = "p%s_%s" % [id, action]
		key_btns[action] = _new_remap_button(grid, id, action, "keyboard")
		joy_btns[action] = _new_remap_button(grid, id, action, "joypad")
	controls_list.add_child(HSeparator.new())
	
	_refreshers.push_back(func():
		var p: Dictionary = InputConfig.get_player(id)
		mode_btn.text = MODE_NAMES[p["mode"]]
		pad_btn.text = InputConfig.joy_device_to_text(p["joy_device"])
		pad_btn.disabled = p["mode"] == InputConfig.Mode.KEYBOARD
		for action in InputConfig.ACTIONS:
			var kb: Button = key_btns[action]
			kb.text = InputConfig.binding_to_text(p["keyboard"].get(action, {}))
			# dim the inputs that are not used (still clickable)
			kb.modulate.a = 0.4 if p["mode"] == InputConfig.Mode.GAMEPAD else 1.0
			var jb: Button = joy_btns[action]
			jb.text = InputConfig.binding_to_text(p["joypad"].get(action, {}))
			jb.modulate.a = 0.4 if p["mode"] == InputConfig.Mode.KEYBOARD else 1.0)

func _new_button(parent: Control) -> Button:
	var b: Button = Button.new()
	b.add_theme_font_size_override("font_size", CONTROLS_FONT_SIZE)
	b.custom_minimum_size.x = 160
	parent.add_child(b)
	return b

func _new_remap_button(parent: Control, id: int, action: String, kind: String) -> Button:
	var b: Button = _new_button(parent)
	b.custom_minimum_size.x = 260
	b.tooltip_text = "P%s - %s (%s): press A / Enter, then the new key or button.\n" % \
		[id, ACTION_NAMES[action], kind] + \
		"Wait 5 seconds (or Esc) to cancel."
	b.pressed.connect(func(): _start_remap(b, id, action, kind))
	return b

func _refresh_controls() -> void:
	for r: Callable in _refreshers:
		r.call()

func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_refresh_controls()

func _start_remap(b: Button, id: int, action: String, kind: String) -> void:
	if _remap_button != null:
		return
	_remap_button = b
	_remap_player = id
	_remap_action = action
	_remap_kind = kind
	_remap_time_left = REMAP_TIMEOUT
	# ignore the press used to select the button
	_remap_ignore_until = Time.get_ticks_msec() + REMAP_COOLDOWN_MS
	# keep the axis rest values (triggers can rest at -1, sticks can drift)
	_remap_axis_start = {}
	for device in Input.get_connected_joypads():
		for axis in range(JOY_AXIS_MAX):
			_remap_axis_start["%s:%s" % [device, axis]] = \
				Input.get_joy_axis(device, axis as JoyAxis)
	# the Popup closes itself on "ui_cancel" (B on gamepad), so disable it
	_set_ui_cancel_enabled(false)

func _capture_remap(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_end_remap() # click = cancel
		return
	if Time.get_ticks_msec() < _remap_ignore_until:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_end_remap()
		elif _remap_kind == "keyboard":
			_apply_remap(event)
	elif _remap_kind == "joypad":
		if event is InputEventJoypadButton and event.pressed:
			_apply_remap(event)
		elif event is InputEventJoypadMotion:
			var start: float = _remap_axis_start.get(
				"%s:%s" % [event.device, event.axis], 0.0)
			if abs(event.axis_value) > REMAP_AXIS_THRESHOLD and \
				abs(event.axis_value - start) > REMAP_AXIS_THRESHOLD:
				_apply_remap(event)

func _apply_remap(event: InputEvent) -> void:
	InputConfig.set_binding_from_event(_remap_player, _remap_action, event)
	_end_remap()

func _end_remap() -> void:
	_remap_button = null
	# avoid triggering the focused button with the same press
	_remap_ignore_until = Time.get_ticks_msec() + REMAP_COOLDOWN_MS
	_set_ui_cancel_enabled(true)
	_refresh_controls()

var _ui_cancel_events: Array[InputEvent] = []
func _set_ui_cancel_enabled(enabled: bool) -> void:
	if enabled:
		for ev in _ui_cancel_events:
			InputMap.action_add_event("ui_cancel", ev)
		_ui_cancel_events = []
	elif _ui_cancel_events.is_empty():
		_ui_cancel_events = InputMap.action_get_events("ui_cancel")
		InputMap.action_erase_events("ui_cancel")

## after a tab change: the new tab is only visible on the next frame,
## and "grab_focus" does nothing on a hidden Control (= focus lost)
func _focus_current_tab() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_focus_first(tab_container.get_current_tab_control())
	_update_back_neighbor()

## give the focus to the first focusable Button (for keyboard/gamepad users)
func _focus_first(node: Node) -> void:
	var target: Control = _find_focusable(node)
	if target != null and target.is_visible_in_tree():
		target.grab_focus()
	else:
		back_btn.grab_focus()

func _find_focusable(node: Node) -> Control:
	var all: Array[Control] = []
	_find_all_focusable(node, all)
	return null if all.is_empty() else all[0]

func _find_all_focusable(node: Node, result: Array[Control]) -> void:
	if node == null:
		return
	for child in node.get_children():
		if child is Control and child.visible:
			if (child is BaseButton or child is Range) and \
				child.focus_mode == Control.FOCUS_ALL and \
				not (child is BaseButton and child.disabled):
				result.push_back(child)
			_find_all_focusable(child, result)
#endregion
