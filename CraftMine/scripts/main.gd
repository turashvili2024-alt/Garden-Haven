extends Node3D

const WORLD_SIZE := 18
const REACH := 6.0
const BLOCKS := ["Grass", "Dirt", "Stone", "Wood"]
const COLORS := [
	Color(0.34, 0.67, 0.25),
	Color(0.43, 0.27, 0.15),
	Color(0.48, 0.50, 0.53),
	Color(0.48, 0.30, 0.15)
]
var selected_block := 0
var block_nodes: Dictionary = {}
var move_vector := Vector2.ZERO
var look_touch := -1
var last_touch := Vector2.ZERO
var yaw := 0.0
var pitch := 0.0
var camera: Camera3D
var ray: RayCast3D
var status_label: Label
var hotbar_label: Label
var player: CharacterBody3D
var mouse_sensitivity := 0.0025

func _ready() -> void:
	_build_world()
	_build_player()
	_build_lighting()
	_build_ui()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_lighting() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.78, 0.86)
	env.ambient_light_energy = 0.65
	world_env.environment = env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)

func _build_world() -> void:
	for x in range(WORLD_SIZE):
		for z in range(WORLD_SIZE):
			var h := 3 + int(round(sin(float(x) * 0.42) * 1.2 + cos(float(z) * 0.31) * 1.1))
			h = clampi(h, 1, 6)
			for y in range(h):
				var kind := 0 if y == h - 1 else (1 if y >= h - 3 else 2)
				_add_block(Vector3i(x, y, z), kind, false)
	# A small stand of blocky trees gives the first world a recognizable landmark.
	for p in [Vector2i(3, 4), Vector2i(13, 5), Vector2i(5, 13), Vector2i(14, 14)]:
		var ground := _terrain_height(p.x, p.y)
		for y in range(ground, ground + 3):
			_add_block(Vector3i(p.x, y, p.y), 3, false)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for dy in range(2, 4):
					if abs(dx) + abs(dz) < 3:
						_add_block(Vector3i(p.x + dx, ground + dy, p.y + dz), 0, false)

func _terrain_height(x: int, z: int) -> int:
	return clampi(3 + int(round(sin(float(x) * 0.42) * 1.2 + cos(float(z) * 0.31) * 1.1)), 1, 6)

func _add_block(pos: Vector3i, kind: int, update_status := true) -> void:
	if block_nodes.has(pos):
		return
	var body := StaticBody3D.new()
	body.position = Vector3(pos) + Vector3.ONE * 0.5
	body.set_meta("block_pos", pos)
	body.set_meta("block_kind", kind)
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	mesh.mesh = cube
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLORS[kind]
	mat.roughness = 1.0
	mesh.material_override = mat
	body.add_child(mesh)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	block_nodes[pos] = body
	if update_status:
		_set_status("Block placed")

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.position = Vector3(9, 10, 9)
	add_child(player)
	var capsule := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.8
	capsule.shape = shape
	player.add_child(capsule)
	camera = Camera3D.new()
	camera.position = Vector3(0, 0.62, 0)
	camera.current = true
	player.add_child(camera)
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -REACH)
	ray.enabled = true
	camera.add_child(ray)

func _physics_process(delta: float) -> void:
	var input_dir := Vector2.ZERO
	input_dir.x = float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	input_dir.y = float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
	input_dir += move_vector
	input_dir = input_dir.limit_length()
	var forward := -player.global_transform.basis.z
	var right := player.global_transform.basis.x
	var direction := (right * input_dir.x + forward * -input_dir.y)
	direction.y = 0
	direction = direction.normalized()
	player.velocity.x = direction.x * 5.2
	player.velocity.z = direction.z * 5.2
	if not player.is_on_floor():
		player.velocity.y -= 20.0 * delta
	elif Input.is_key_pressed(KEY_SPACE):
		player.velocity.y = 7.0
	player.move_and_slide()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_rotate_view(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_break_target()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_place_target()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventScreenTouch:
		if event.pressed and event.position.x > 260:
			look_touch = event.index
			last_touch = event.position
		elif not event.pressed and event.index == look_touch:
			look_touch = -1
	elif event is InputEventScreenDrag and event.index == look_touch:
		_rotate_view(event.position - last_touch)
		last_touch = event.position

func _rotate_view(delta: Vector2) -> void:
	yaw -= delta.x * mouse_sensitivity
	pitch = clampf(pitch - delta.y * mouse_sensitivity, -1.48, 1.48)
	player.rotation.y = yaw
	camera.rotation.x = pitch

func _break_target() -> void:
	ray.force_raycast_update()
	if ray.is_colliding():
		var hit := ray.get_collider()
		if hit is StaticBody3D and hit.has_meta("block_pos"):
			var pos: Vector3i = hit.get_meta("block_pos")
			block_nodes.erase(pos)
			hit.queue_free()
			_set_status("Mined " + BLOCKS[int(hit.get_meta("block_kind"))])

func _place_target() -> void:
	ray.force_raycast_update()
	if ray.is_colliding():
		var hit := ray.get_collider()
		if hit is StaticBody3D and hit.has_meta("block_pos"):
			var normal := ray.get_collision_normal()
			var p: Vector3i = hit.get_meta("block_pos")
			var target := p + Vector3i(roundi(normal.x), roundi(normal.y), roundi(normal.z))
			if target.distance_to(Vector3i(player.global_position)) > 1.5:
				_add_block(target, selected_block)

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var cross := Label.new()
	cross.text = "+"
	cross.add_theme_font_size_override("font_size", 30)
	cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cross.position = Vector2(-8, -20)
	ui.add_child(cross)
	status_label = Label.new()
	status_label.position = Vector2(18, 14)
	status_label.add_theme_font_size_override("font_size", 20)
	status_label.text = "CRAFTMINE  •  Explore and build"
	ui.add_child(status_label)
	hotbar_label = Label.new()
	hotbar_label.anchor_left = 0.5
	hotbar_label.anchor_right = 0.5
	hotbar_label.anchor_top = 1.0
	hotbar_label.anchor_bottom = 1.0
	hotbar_label.position = Vector2(-210, -72)
	hotbar_label.size = Vector2(420, 48)
	hotbar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hotbar_label.add_theme_font_size_override("font_size", 19)
	ui.add_child(hotbar_label)
	_update_hotbar()
	_add_touch_button(ui, "↑", Vector2(92, -176), Vector2(58, 58), "forward")
	_add_touch_button(ui, "↓", Vector2(92, -54), Vector2(58, 58), "back")
	_add_touch_button(ui, "←", Vector2(30, -115), Vector2(58, 58), "left")
	_add_touch_button(ui, "→", Vector2(154, -115), Vector2(58, 58), "right")
	_add_action_button(ui, "MINE", Vector2(-150, -118), _break_target)
	_add_action_button(ui, "PLACE", Vector2(-150, -58), _place_target)
	_add_action_button(ui, "JUMP", Vector2(-150, -178), func(): player.velocity.y = 7.0)

func _add_touch_button(layer: CanvasLayer, caption: String, offset: Vector2, button_size: Vector2, direction: String) -> void:
	var b := Button.new()
	b.text = caption
	b.size = button_size
	b.position = Vector2(24, 0) + offset
	b.anchor_top = 1.0
	b.anchor_bottom = 1.0
	b.modulate = Color(1, 1, 1, 0.78)
	b.button_down.connect(func(): _set_move(direction, true))
	b.button_up.connect(func(): _set_move(direction, false))
	layer.add_child(b)

func _set_move(direction: String, active: bool) -> void:
	var v := Vector2.ZERO
	match direction:
		"forward": v = Vector2(0, -1)
		"back": v = Vector2(0, 1)
		"left": v = Vector2(-1, 0)
		"right": v = Vector2(1, 0)
	move_vector += v if active else -v
	move_vector = move_vector.limit_length()

func _add_action_button(layer: CanvasLayer, caption: String, offset: Vector2, action: Callable) -> void:
	var b := Button.new()
	b.text = caption
	b.size = Vector2(112, 50)
	b.position = Vector2(0, 0) + offset
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.anchor_top = 1.0
	b.anchor_bottom = 1.0
	b.modulate = Color(1, 1, 1, 0.88)
	b.pressed.connect(action)
	layer.add_child(b)

func _update_hotbar() -> void:
	if is_instance_valid(hotbar_label):
		hotbar_label.text = "  1 Grass     2 Dirt     3 Stone     4 Wood  "
		hotbar_label.text += "  •  Selected: " + BLOCKS[selected_block]

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode >= KEY_1 and event.keycode <= KEY_4:
			selected_block = event.keycode - KEY_1
			_update_hotbar()

func _set_status(message: String) -> void:
	if is_instance_valid(status_label):
		status_label.text = "CRAFTMINE  •  " + message
