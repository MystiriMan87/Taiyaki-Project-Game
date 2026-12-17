extends Node

const BATTLE_SCENE := preload("res://Scenes/battle.tscn")
const SWIRL_PATH := "res://Shaders/swirl.gdshader"
const CRT_SHADER := preload("res://Shaders/crt.gdshader")

const PANEL := Color(0.10, 0.07, 0.08, 0.97)
const ACCENT := Color(0.72, 0.16, 0.20)
const HILITE := Color(0.86, 0.35, 0.30)
const BONE := Color(0.93, 0.89, 0.80)

var crt_layer: CanvasLayer
var crt_enabled := true : set = set_crt
var crack := 0.0
var _crack_mat: ShaderMaterial
var _crack_tween: Tween

var taiyaki := 3
const TAIYAKI_HEAL := 0.4

var overworld: Node
var party: Array[CharacterStats] = []
var party_hp: Dictionary = {}
var party_mp: Dictionary = {}
var pending_defeated: Node = null
var _transitioning := false

var booted := false

var _fx_layer: CanvasLayer
var _fx_rect: ColorRect
var _swirl_mat: ShaderMaterial

var feed_goal := 10
var _feed_box: VBoxContainer
var _feed_bar: ProgressBar

const MAX_LEVEL := 50
const MAX_PARTY := 3
var party_level: Dictionary = {}
var party_xp: Dictionary = {}

var using_pad := false

var reserve: Array[CharacterStats] = []
var seen: Dictionary = {}
var _species_cache: Array[CharacterStats] = []

var flags: Dictionary = {}


func _ready() -> void:
	_setup_joypad()
	_fx_layer = CanvasLayer.new()
	_fx_layer.layer = 100
	add_child(_fx_layer)
	_fx_rect = ColorRect.new()
	_fx_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_rect.visible = false
	_fx_layer.add_child(_fx_rect)
	if ResourceLoader.exists(SWIRL_PATH):
		_swirl_mat = ShaderMaterial.new()
		_swirl_mat.shader = load(SWIRL_PATH)
		_fx_rect.material = _swirl_mat
	else:
		_fx_rect.color = Color.BLACK   # fallback: plain fade if the shader file is missing
	
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	crt_enabled = cfg.get_value("video", "crt", true)
	_build_crt()
	_build_feed_bar()
	
func _setup_joypad() -> void:
	InputMap.action_erase_events("ui_accept")
	InputMap.action_erase_events("ui_cancel")
	for key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		var k := InputEventKey.new()
		k.physical_keycode = key
		InputMap.action_add_event("ui_accept", k)
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	InputMap.action_add_event("ui_cancel", esc)
	for e in InputMap.action_get_events("ui_cancel"):
		print("ui_cancel event: ", e)
	
	var dirs := {
		"left": [JOY_AXIS_LEFT_X, -1.0, JOY_BUTTON_DPAD_LEFT],
		"right": [JOY_AXIS_LEFT_X, 1.0, JOY_BUTTON_DPAD_RIGHT],
		"up": [JOY_AXIS_LEFT_Y, -1.0, JOY_BUTTON_DPAD_UP], 
		"down": [JOY_AXIS_LEFT_Y, 1.0, JOY_BUTTON_DPAD_DOWN],
	}
	for d in dirs: 
		for prefix in ["ui_", "move_"]:
			var action: String = prefix + d
			if not InputMap.has_action(action):
				continue
			var stick := InputEventJoypadMotion.new()
			stick.axis = dirs[d][0]
			stick.axis_value = dirs[d][1]
			var dpad := InputEventJoypadButton.new()
			dpad.button_index = dirs[d][2]
			InputMap.action_add_event(action, stick)
			InputMap.action_add_event(action, dpad)
			InputMap.action_set_deadzone(action, 0.3)
			
	if not InputMap.has_action("sprint"):
		InputMap.add_action("sprint")
		var shift := InputEventKey.new()
		shift.physical_keycode = KEY_SHIFT
		InputMap.action_add_event("sprint", shift)
	_add_pad_button("sprint", JOY_BUTTON_B)
			
	_add_pad_button("ui_accept", JOY_BUTTON_A)
	_add_pad_button("interact", JOY_BUTTON_A)
	_add_pad_button("ui_cancel", JOY_BUTTON_B)
	_add_pad_button("ui_cancel", JOY_BUTTON_START)
	
func _build_crt() -> void:
	crt_layer = CanvasLayer.new()
	crt_layer.layer = 100
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = CRT_SHADER
	_crack_mat = mat 
	mat.set_shader_parameter("crack_visible", 0.0)
	mat.set_shader_parameter("crack", 0.0)
	mat.set_shader_parameter("crack_flash", 0.0)
	mat.set_shader_parameter("crack_origin", Vector2(0.5, 0.5))
	mat.set_shader_parameter("crack_tex", _make_crack_texture())
	rect.material = mat
	crt_layer.add_child(rect)
	add_child(crt_layer)
	crt_layer.visible = crt_enabled
	
func show_cracks(on: bool) -> void:
	if _crack_mat:
		create_tween().tween_property(_crack_mat, "shader_parameter/crack_visible", 1.0 if on else 0.0, 0.3)
	
func _make_crack_texture() -> ImageTexture:
	var img := Image.create(1024, 1024, false, Image.FORMAT_L8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 7:  
		_crack_branch(img, Vector2(512, 512), TAU * i / 7.0 + rng.randf_range(-0.35, 0.35), 0, rng)
	return ImageTexture.create_from_image(img)

func _crack_branch(img: Image, pos: Vector2, ang: float, depth: int, rng: RandomNumberGenerator) -> void:
	for step in 256 / (depth + 1):
		if rng.randf() < 0.04:                      
			ang += rng.randf_range(-0.5, 0.5)
		ang += rng.randf_range(-0.04, 0.04)         
		pos += Vector2.from_angle(ang) * 2.0
		if pos.x < 2 or pos.y < 2 or pos.x > 1021 or pos.y > 1021:
			return
		img.fill_rect(Rect2i(Vector2i(pos), Vector2i(2, 2)), Color.WHITE)
		if depth < 1 and rng.randf() < 0.012:       
			_crack_branch(img, pos, ang + rng.randf_range(0.5, 1.0) * (1.0 if rng.randf() < 0.5 else -1.0), depth + 1, rng)
	
func crt_power_on() -> void:
	if _crack_mat == null:
		return
	_crack_mat.set_shader_parameter("power_on", 0.0)
	create_tween().tween_property(_crack_mat, "shader_parameter/power_on", 1.0, 0.7).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

func set_crack(level: float, flash := true) -> void:
	level = clampf(level, 0.0, 1.0)
	if _crack_mat == null or is_equal_approx(level, crack):
		return
	if crack <= 0.0:
		_crack_mat.set_shader_parameter("crack_origin", Vector2(randf_range(0.3, 0.7), randf_range(0.3, 0.7)))
	var worse := level > crack
	var delta := level - crack
	crack = level
	if _crack_tween:
		_crack_tween.kill()
	_crack_tween = create_tween().set_parallel()
	_crack_tween.tween_property(_crack_mat, "shader_parameter/crack", crack, 0.3)
	if worse and flash:
		shake_screen(clampf(0.012 + delta * 0.1, 0.012, 0.04), 0.4)
		_crack_mat.set_shader_parameter("crack_flash", 1.0)
		_crack_tween.tween_property(_crack_mat, "shader_parameter/crack_flash", 0.0, 0.25)
		
func crack_for(hp: float, max_hp: float) -> float:
	return pow(1.0 - hp / max_hp, 2.0) * 0.9   

func sync_crack() -> void:
	if party.is_empty():
		return
	var h: CharacterStats = party[0]
	set_crack(crack_for(party_hp.get(h, h.max_hp), h.max_hp), false)

func shake_screen(strength := 0.01, time := 0.3) -> void:
	if _crack_mat == null:
		return
	var tw := create_tween()
	tw.tween_method(func(t: float):
		var s := strength * (1.0 - t)
		_crack_mat.set_shader_parameter("shake", Vector2(randf_range(-s, s), randf_range(-s, s))), 0.0, 1.0, time)
	tw.tween_callback(func(): _crack_mat.set_shader_parameter("shake", Vector2.ZERO))
	

func set_crt(on: bool) -> void:
	crt_enabled = on
	if crt_layer:
		crt_layer.visible = on

func _add_pad_button(action: String, button: JoyButton) -> void:
	if not InputMap.has_action(action):
		return
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
	
func _input(event: InputEvent) -> void:
	
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		using_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		using_pad = false
	
	
func heal_party() -> void:
	party_hp.clear()
	party_mp.clear()
	sync_crack()
	
func remove_member(s: CharacterStats) -> void:
	party.erase(s)
	party_hp.erase(s)
	party_mp.erase(s)
	party_level.erase(s)
	party_xp.erase(s)
	reserve.erase(s)

func start_battle(enemies: Array[CharacterStats], background: Texture2D = null) -> void:
	if party.is_empty() or party.has(null):
		push_warning("Game.party is empty or contains null.")
		return
	if _transitioning:
		return
	_transitioning = true
	overworld.process_mode = Node.PROCESS_MODE_DISABLED
	await _transition(0.0, 1.0, 1.0)

	var battle = BATTLE_SCENE.instantiate()
	overworld.hide()
	get_tree().root.add_child(battle)
	battle.finished.connect(_on_battle_finished.bind(battle))
	battle.setup(party, enemies)
	if background:
		battle.set_background(background)

	await _transition(1.0, 0.0, 0.7)
	battle.begin.emit()
	_transitioning = false

func _on_battle_finished(won: bool, battle: Node) -> void:
	await _transition(0.0, 1.0, 0.6)
	battle.queue_free()
	if won:
		if is_instance_valid(pending_defeated):
			pending_defeated.queue_free()
		pending_defeated = null
		overworld.show()
		overworld.process_mode = Node.PROCESS_MODE_INHERIT
		if overworld.has_method("refresh_followers"):
			overworld.refresh_followers()
	else:
		pending_defeated = null
		party_hp.clear()
		sync_crack()
		party_mp.clear()
		get_tree().reload_current_scene()
	await _transition(1.0, 0.0, 0.6)

func _transition(from: float, to: float, duration: float) -> void:
	_fx_rect.visible = true
	var tw := create_tween()
	if _swirl_mat:
		tw.tween_method(func(v: float): _swirl_mat.set_shader_parameter("progress", v), from, to, duration)
	else:
		_fx_rect.modulate.a = from
		tw.tween_property(_fx_rect, "modulate:a", to, duration)
	await tw.finished
	if to <= 0.0:
		_fx_rect.visible = false
		
func has_member(member_name: String) -> bool:
	for s in party + reserve:
		if s != null and s.display_name == member_name:
			return true
	return false
	
func recruit(s: CharacterStats) -> bool:
	var r: CharacterStats = s.duplicate()
	r.recruitable = false
	r.is_recruit = true
	party_hp[r] = r.max_hp
	party_mp[r] = r.max_mp
	seen[s.display_name] = true
	if party.size() < MAX_PARTY:
		party.append(r)
		return true
	reserve.append(r)
	return false
	
func add_from_reserve(m: CharacterStats) -> void:
	if party.size() < MAX_PARTY and reserve.has(m):
		reserve.erase(m)
		party.append(m)
		
func move_to_reserve(party_index: int) -> void:
	if party_index <= 0 or party_index >= party.size():
		return
	reserve.append(party[party_index])
	party.remove_at(party_index)

func swap_member(party_index: int, incoming: CharacterStats) -> void:
	if party_index <= 0 or party_index >= party.size() or not reserve.has(incoming):
		return
	var outgoing: CharacterStats = party[party_index]
	party[party_index] = incoming
	reserve.erase(incoming)
	reserve.append(outgoing)
	
func get_recruitable_species() -> Array[CharacterStats]:
	if not _species_cache.is_empty():
		return _species_cache
	var dir := DirAccess.open("res://Data")
	if dir == null:
		return _species_cache
	for f in dir.get_files():
		var fname: String = f.trim_suffix(".remap")
		if not fname.ends_with(".tres"):
			continue
		var res: Resource = load("res://Data/" + fname)
		if res is CharacterStats and (res as CharacterStats).recruitable:
			_species_cache.append(res as CharacterStats)
	return _species_cache
	
func get_level(s: CharacterStats) -> int:
	return party_level.get(s, 1)

func xp_to_next(level: int) -> int:
	return int(25 * pow(level, 1.6))  # Lv1->2: 25, Lv2->3: 75, Lv3->4: 139...
	
func award_xp(s: CharacterStats, amount: int) -> Dictionary:
	var lvl: int = get_level(s)
	var xp: int = party_xp.get(s, 0) + amount
	var gain := {"levels": 0, "hp": 0, "mp": 0, "attack": 0, "defense": 0, "magic": 0}
	while lvl < MAX_LEVEL and xp >= xp_to_next(lvl):
		xp -= xp_to_next(lvl)
		lvl += 1
		gain["levels"] += 1
		gain["hp"] += s.hp_growth
		gain["mp"] += s.mp_growth
		gain["attack"] += s.attack_growth
		gain["defense"] += s.defense_growth
		gain["magic"] += s.magic_growth
		s.max_hp += s.hp_growth
		s.max_mp += s.mp_growth
		s.attack += s.attack_growth
		s.defense += s.defense_growth
		s.magic += s.magic_growth
	party_level[s] = lvl
	party_xp[s] = xp
	if gain["levels"] > 0:
		party_hp[s] = mini(party_hp.get(s, s.max_hp) + gain["hp"], s.max_hp)
		party_mp[s] = mini(party_mp.get(s, s.max_mp) + gain["mp"], s.max_mp)
	return gain
	
func _members_named(n: String) -> Array[CharacterStats]:
	var out: Array[CharacterStats] = []
	for s in reserve:
		if s.display_name == n and s.evolves_into:
			out.append(s)
	for i in range(1, party.size()):
		if party[i].display_name == n and party[i].evolves_into:
			out.append(party[i])
	return out
	
func get_merges() -> Array[CharacterStats]:
	var out: Array[CharacterStats] = []
	var done := {}
	for s in reserve + party:
		if s.evolves_into and not done.has(s.display_name):
			done[s.display_name] = true
			if _members_named(s.display_name).size() >= s.evolve_count:
				out.append(s)
	return out

func merge(n: String) -> CharacterStats:
	var pool := _members_named(n)
	var used := pool.slice(0, pool[0].evolve_count)
	var result: CharacterStats = pool[0].evolves_into.duplicate()
	result.is_recruit = true
	result.recruitable = false
	var slot := -1
	for m in used:
		var i := party.find(m)
		if i > 0 and slot == -1:
			slot = i
	for m in used:
		remove_member(m)
	if slot != -1:
		party.insert(mini(slot, party.size()), result)
	else:
		reserve.append(result)
	party_hp[result] = result.max_hp
	party_mp[result] = result.max_mp
	flags["has_mergred"] = true
	if flags.get("quest_accepted", false):
		flags["quest_done"] = true
	return result
	
func _build_feed_bar() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	
	_feed_box = VBoxContainer.new()
	_feed_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 16)
	_feed_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed_box.modulate.a = 0.0
	layer.add_child(_feed_box)
	
	var label := Label.new()
	label.text = "Feed the Fog"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	_feed_box.add_child(label)
	
	_feed_bar = ProgressBar.new()
	_feed_bar.custom_minimum_size = Vector2(360, 18)
	_feed_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = ACCENT
	var back := StyleBoxFlat.new()
	back.bg_color = PANEL
	back.border_color = ACCENT
	back.set_border_width_all(2)
	_feed_bar.add_theme_stylebox_override("fill", fill)
	_feed_bar.add_theme_stylebox_override("background", back)
	_feed_box.add_child(_feed_bar)
	
func setup_feed(goal: int) -> void: 
	feed_goal = goal
	_feed_bar.max_value = goal
	_feed_bar.value = flags.get("feed_points", 0)
	
func show_feed_bar(on: bool) -> void:
	create_tween().tween_property(_feed_box, "modulate:a", 1.0 if on else 0.0, 0.5)
	
func add_feed(points: int) -> void:
	flags["feed_points"] = flags.get("feed_points", 0) + points
	create_tween().tween_property(_feed_bar, "value", flags["feed_points"], 0.6)
	if flags["feed_points"] >= feed_goal:
		flags["fog_fed"] = true
