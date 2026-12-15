extends CharacterBody2D

const SPEED := 180.0
const MAX_TRAIL := 120
const SPRINT_MULT := 1.7
const SPRINT_ZOOM := 0.94      
const LEAN := 0.1
const DUST_Y := -30.0      

var sprinting := false
var _dust: CPUParticles2D
var _sprite_base := Vector2.ZERO
var _base_zoom := Vector2.ZERO
var _zoom_tween: Tween
var trail: Array[Vector2] = []

@export var art_faces_right := true   # side-view fallback

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
var facing := "down"

func _ready() -> void:
	add_to_group("player")
	for i in MAX_TRAIL:
		trail.append(global_position)
	_sprite_base = sprite.position
	_make_dust()

func _physics_process(_delta: float) -> void:
	var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	_update_sprint(dir)
	velocity = dir * SPEED * (SPRINT_MULT if sprinting else 1.0)

	move_and_slide()
	_update_animation(dir)

	if global_position.distance_to(trail.back()) > 1.0:
		trail.append(global_position)
		if trail.size() > MAX_TRAIL:
			trail.pop_front()

func _update_animation(dir: Vector2) -> void:
	if dir != Vector2.ZERO:
		if absf(dir.x) > absf(dir.y):
			facing = "right" if dir.x > 0 else "left"
		else:
			facing = "down" if dir.y > 0 else "up"

	var state := "walk" if dir != Vector2.ZERO else "idle"
	var directional := "%s_%s" % [state, facing]
	var frames := sprite.sprite_frames

	if frames.has_animation(directional):
		sprite.flip_h = false
		_play(directional)
	elif frames.has_animation(state):
		if facing == "left":
			sprite.flip_h = art_faces_right
		elif facing == "right":
			sprite.flip_h = not art_faces_right
		_play(state)

func _make_dust() -> void:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 1.0])
	fade.colors = PackedColorArray([Color(0.92, 0.86, 0.74, 0.95), Color(0.92, 0.86, 0.74, 0.0)])

	var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)  
	img.fill(Color.WHITE)
	var block := ImageTexture.create_from_image(img)

	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.3))

	_dust = CPUParticles2D.new()
	_dust.local_coords = false
	_dust.emitting = false
	_dust.texture = block
	_dust.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_dust.amount = 12
	_dust.lifetime = 0.45
	_dust.direction = Vector2(0, -1)
	_dust.spread = 60.0
	_dust.gravity = Vector2.ZERO
	_dust.initial_velocity_min = 10.0
	_dust.initial_velocity_max = 25.0
	_dust.damping_min = 20.0
	_dust.damping_max = 30.0
	_dust.scale_amount_min = 8.0        # size in pixels
	_dust.scale_amount_max = 16.0
	_dust.scale_amount_curve = shrink
	_dust.color_ramp = fade
	_dust.position = Vector2(0, DUST_Y)
	add_child(_dust)
	move_child(_dust, 0)            

func _update_sprint(dir: Vector2) -> void:
	var was := sprinting
	sprinting = dir != Vector2.ZERO and Input.is_action_pressed("sprint")
	sprite.speed_scale = 1.4 if sprinting else 1.0
	_dust.emitting = sprinting
	if sprinting != was:
		_zoom_camera(sprinting)
	var lean := LEAN * signf(dir.x) if sprinting and absf(dir.x) > 0.1 else 0.0   # lean into the run
	_set_lean(lerp_angle(sprite.rotation, lean, 0.25))

func _set_lean(angle: float) -> void:
	var tex := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame) if sprite.sprite_frames else null
	var feet := Vector2(0.0, tex.get_size().y * absf(sprite.scale.y) * 0.5 if tex else 0.0)
	sprite.rotation = angle
	sprite.position = _sprite_base + feet - feet.rotated(angle)

func _zoom_camera(sprint_on: bool) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	if _base_zoom == Vector2.ZERO:
		_base_zoom = cam.zoom
	if _zoom_tween:
		_zoom_tween.kill()
	_zoom_tween = create_tween()
	_zoom_tween.tween_property(cam, "zoom", _base_zoom * (SPRINT_ZOOM if sprint_on else 1.0), 0.35).set_trans(Tween.TRANS_SINE)

func _play(anim: String) -> void:
	if sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)

func stop() -> void:
	velocity = Vector2.ZERO
	if sprinting:
		sprinting = false
		sprite.speed_scale = 1.0
		_set_lean(0.0)
		_dust.emitting = false
		_zoom_camera(false)
	_update_animation(Vector2.ZERO)
