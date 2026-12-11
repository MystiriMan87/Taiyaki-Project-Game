extends Control

@onready var buttons: Control = $Center
@onready var settings_menu = $SettingsMenu

var _at_title := true
var _press: Label
var _blink: Tween
var _stars: Control
var _star_list: Array = []

func _ready() -> void:
	%Play.pressed.connect(_play)
	%Settings.pressed.connect(_show_settings)
	%Quit.pressed.connect(get_tree().quit)
	settings_menu.closed.connect(_show_buttons)
	Game.show_cracks(false)
	if not Game.booted:
		Game.booted = true
		Game.crt_power_on()
	_build_backdrop()
	_style_buttons()
	_build_texts()
	buttons.hide()
	
func _process(delta: float) -> void:
	for s in _star_list:
		s["p"].x = fposmod(s["p"].x - s["s"] * delta, 1.0)
	_stars.queue_redraw()
	
func _unhandled_input(event: InputEvent) -> void:
	if not _at_title:
		return
	if (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton) \
			and event.is_pressed() and not event.is_echo():
		_at_title = false
		get_viewport().set_input_as_handled()
		Audio.play("confirm")
		_blink.kill()
		_press.hide()
		buttons.modulate.a = 0.0
		_show_buttons()
		create_tween().tween_property(buttons, "modulate:a", 1.0, 0.4)
		
func _play() -> void:
	SceneFade.change_scene("res://Scenes/overworld.tscn")
	
func _show_settings() -> void:
	buttons.hide()
	settings_menu.open()
	
func _show_buttons() -> void:
	buttons.show()
	%Play.grab_focus()
	
# --- retro dressing -------------------------------------------

func _build_backdrop() -> void:
	for i in 70:
		_star_list.append({"p": Vector2(randf(), randf()), "s": randf_range(0.005, 0.03), "z": randi_range(2, 4)})
	_stars = Control.new()
	_stars.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stars)
	move_child(_stars, $Background.get_index() + 1)
	_stars.draw.connect(func():
		var t := Time.get_ticks_msec() * 0.003
		for s in _star_list:
			var a := 0.35 + 0.4 * sin(t + s["p"].x * 20.0)
			_stars.draw_rect(Rect2(s["p"] * _stars.size, Vector2.ONE * s["z"]), Color(1, 1, 1, a)))
			
func _style_buttons() -> void:
	for b in [%Play, %Settings, %Quit]:
		var base: String = b.text
		b.flat = true
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_color_override("font_color", Color(0.65, 0.7, 0.7))
		b.add_theme_color_override("font_focus_color", Color(1, 0.9, 0.5))
		b.focus_entered.connect(func(): b.text = "> " + base)
		b.focus_exited.connect(func(): b.text = base)
		
func _build_texts() -> void:
	_press = Label.new()
	_press.text = "PRESS START"
	_press.add_theme_font_size_override("font_size", 28)
	_press.add_theme_color_override("font_outline_color", Color.BLACK)
	_press.add_theme_constant_override("outline_size", 6)
	add_child(_press)
	_press.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 140)
	_press.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_blink = create_tween().set_loops()
	_blink.tween_callback(func(): _press.visible = true)
	_blink.tween_interval(0.6)
	_blink.tween_callback(func(): _press.visible = false)
	_blink.tween_interval(0.4)
	
	var foot := Label.new()
	foot.text = "(C) 2026 TAIYAKI     V0.1"
	foot.add_theme_font_size_override("font_size", 14)
	foot.modulate.a = 0.6
	add_child(foot)
	foot.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 24)
	foot.grow_horizontal = Control.GROW_DIRECTION_BOTH
	
	var pulse := create_tween().set_loops()
	pulse.tween_property($Title, "self_modulate", Color(1, 0.85, 0.4), 1.2)
	pulse.tween_property($Title, "self_modulate", Color.WHITE, 1.2)
