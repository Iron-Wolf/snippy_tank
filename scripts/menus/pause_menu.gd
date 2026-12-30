class_name PauseMenu extends CanvasLayer
## In-game pause menu (Start / Enter / Esc). Built by code, so it can be
## added to any scene with: add_child(PauseMenu.new())

const THEME: Theme = preload("res://assets/ui/ui_main_theme.tres")
const MAIN_SCENE: String = "res://scenes/menus/main.tscn"

var _root: Control
var _resume_btn: Button

func _ready() -> void:
	layer = 100 # above everything
	process_mode = Node.PROCESS_MODE_ALWAYS # still works when the game is paused
	
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = THEME
	_root.visible = false
	add_child(_root)
	
	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0, 0, 0, 0.6)
	_root.add_child(bg)
	
	var box: VBoxContainer = VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.custom_minimum_size = Vector2(600, 0)
	box.add_theme_constant_override("separation", 30)
	_root.add_child(box)
	
	var title: Label = Label.new()
	title.text = "Pause"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_shadow_color", Color.BLACK)
	title.add_theme_constant_override("shadow_offset_x", 5)
	title.add_theme_constant_override("shadow_offset_y", 5)
	box.add_child(title)
	
	_resume_btn = _add_button(box, "Resume", resume)
	_add_button(box, "Main menu", _go_to_main)
	
	var help: Label = Label.new()
	help.text = "A / Enter: select    Start / Esc: resume"
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_font_size_override("font_size", 28)
	box.add_child(help)

func _add_button(parent: Control, text: String, callback: Callable) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 60)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _input(event: InputEvent) -> void:
	if _root.visible:
		Utils.press_focused_with_gamepad(get_viewport(), event)

func _unhandled_input(event: InputEvent) -> void:
	var toggle: bool = event.is_action_pressed("p_start") or \
		(event is InputEventKey and event.pressed and not event.echo \
		and event.keycode == KEY_ESCAPE)
	if not toggle and _root.visible and event.is_action_pressed("ui_cancel"):
		toggle = true # "B" on gamepad closes the menu
	if toggle:
		get_viewport().set_input_as_handled()
		if _root.visible:
			resume()
		else:
			pause()

func pause() -> void:
	_root.visible = true
	get_tree().paused = true
	_resume_btn.grab_focus()

func resume() -> void:
	_root.visible = false
	get_tree().paused = false
	get_viewport().gui_release_focus()

func _go_to_main() -> void:
	get_tree().paused = false
	GameState.reset_state()
	get_tree().change_scene_to_file(MAIN_SCENE)

func _notification(what: int) -> void:
	# browser tab hidden / window unfocused: pause automatically (itch.io)
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _root != null \
		and not _root.visible and is_inside_tree():
		pause()
