extends Node3D

const PLOT_COST := 5
const GROW_SECONDS := 18.0
const MAX_ENERGY := 12
const ENERGY_REGEN_SECONDS := 180.0
const REST_COOLDOWN_SECONDS := 60.0
const SEED_PRICE := 5
const FLOWER_SELL_PRICE := 15

var coins := 20
var energy := MAX_ENERGY
var seeds := 3
var last_energy_time := 0
var last_rest_time := 0
var ui_refresh_elapsed := 0.0
var selected_plot := 0
var plots: Array[Node3D] = []
var planted: Array[bool] = [false, false, false]
var growth: Array[float] = [0.0, 0.0, 0.0]
var flower_nodes: Array[Node3D] = []
var camera_rig: Node3D
var garden_camera: Camera3D
var dragging_camera := false
var last_pointer := Vector2.ZERO
var status_label: Label
var coins_label: Label
var energy_label: Label
var seed_label: Label
var plot_label: Label
var plant_button: Button
var water_button: Button
var select_button: Button
var shop_button: Button
var harvest_button: Button
var rest_button: Button

func _ready() -> void:
	_build_world()
	_build_garden()
	_load_progress()
	_build_decorations()
	_build_ui()
	_refresh_ui()

func _process(delta: float) -> void:
	_update_energy()
	ui_refresh_elapsed += delta
	if ui_refresh_elapsed >= 1.0:
		ui_refresh_elapsed = 0.0
		if is_instance_valid(status_label):
			_refresh_ui()
	for i in range(plots.size()):
		if planted[i] and growth[i] < 1.0:
			var previous_stage := int(growth[i] * 4.0)
			growth[i] = minf(1.0, growth[i] + delta / GROW_SECONDS)
			if int(growth[i] * 4.0) != previous_stage or growth[i] >= 1.0:
				_update_flower(i)
			if growth[i] >= 1.0:
				status_label.text = "A beautiful flower is ready to harvest and sell!"
				_save_progress()
				_refresh_ui()

func _unhandled_input(event: InputEvent) -> void:
	# Drag anywhere on the garden to orbit the view. UI buttons remain usable.
	if event is InputEventScreenTouch:
		dragging_camera = event.pressed
		last_pointer = event.position
	elif event is InputEventScreenDrag and dragging_camera:
		_orbit_camera(event.relative)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging_camera = event.pressed
			last_pointer = event.position
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_camera(0.9)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_camera(1.1)
	elif event is InputEventMouseMotion and dragging_camera:
		_orbit_camera(event.relative)
	elif event is InputEventMagnifyGesture:
		_zoom_camera(1.0 / event.factor)


func _orbit_camera(delta: Vector2) -> void:
	camera_rig.rotation.y -= delta.x * 0.006
	garden_camera.rotation_degrees.x = clampf(garden_camera.rotation_degrees.x - delta.y * 0.12, -48.0, -18.0)


func _zoom_camera(multiplier: float) -> void:
	var distance := garden_camera.position.length() * multiplier
	distance = clampf(distance, 9.0, 24.0)
	garden_camera.position = garden_camera.position.normalized() * distance


func _build_world() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.28, 0.55, 0.78)
	sky_material.sky_horizon_color = Color(0.78, 0.86, 0.78)
	sky_material.ground_bottom_color = Color(0.22, 0.28, 0.18)
	sky_material.ground_horizon_color = Color(0.58, 0.68, 0.48)
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.84, 0.78)
	environment.ambient_light_energy = 0.8
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)

	camera_rig = Node3D.new()
	camera_rig.position = Vector3.ZERO
	add_child(camera_rig)

	garden_camera = Camera3D.new()
	garden_camera.position = Vector3(0.0, 8.8, 12.5)
	garden_camera.rotation_degrees = Vector3(-31.0, 0.0, 0.0)
	garden_camera.current = true
	garden_camera.fov = 48.0
	camera_rig.add_child(garden_camera)

	_add_box(self, Vector3(0.0, -0.35, 0.0), Vector3(22.0, 0.5, 22.0), Color(0.30, 0.48, 0.27))
	_add_box(self, Vector3(0.0, -0.07, 2.0), Vector3(2.0, 0.12, 13.0), Color(0.73, 0.62, 0.43))

	# A few simple shrubs make the garden feel less empty.
	for p in [Vector3(-7.0, 0.0, -5.0), Vector3(7.0, 0.0, -5.5), Vector3(-8.0, 0.0, 5.0), Vector3(8.0, 0.0, 5.0)]:
		var shrub := _make_sphere(Color(0.20, 0.42, 0.22), Vector3(1.15, 1.0, 1.0))
		shrub.position = p + Vector3(0.0, 0.45, 0.0)
		add_child(shrub)

func _build_decorations() -> void:
	# A simple timber fence frames the garden without crowding the play area.
	var fence_wood := Color(0.48, 0.31, 0.19)
	for side in [-1.0, 1.0]:
		for step in range(9):
			var z := -9.0 + float(step) * 2.25
			_add_box(self, Vector3(side * 9.7, 0.48, z), Vector3(0.22, 1.0, 0.22), fence_wood)
		_add_box(self, Vector3(side * 9.7, 0.78, 0.0), Vector3(0.16, 0.16, 18.0), fence_wood)
		_add_box(self, Vector3(side * 9.7, 0.38, 0.0), Vector3(0.16, 0.14, 18.0), fence_wood)
	for step in range(9):
		var x := -9.0 + float(step) * 2.25
		_add_box(self, Vector3(x, 0.48, -9.7), Vector3(0.22, 1.0, 0.22), fence_wood)
		_add_box(self, Vector3(x, 0.48, 9.7), Vector3(0.22, 1.0, 0.22), fence_wood)
	_add_box(self, Vector3(0.0, 0.78, -9.7), Vector3(18.0, 0.16, 0.16), fence_wood)
	_add_box(self, Vector3(0.0, 0.38, -9.7), Vector3(18.0, 0.14, 0.16), fence_wood)
	_add_box(self, Vector3(0.0, 0.78, 9.7), Vector3(18.0, 0.16, 0.16), fence_wood)
	_add_box(self, Vector3(0.0, 0.38, 9.7), Vector3(18.0, 0.14, 0.16), fence_wood)

	# Softly colored stepping stones sit on the garden path.
	var stone_colors := [Color(0.72, 0.69, 0.59), Color(0.66, 0.66, 0.57), Color(0.77, 0.72, 0.62)]
	for step in range(6):
		var stone := _add_box(self, Vector3(0.0, 0.015, 7.0 - float(step) * 2.1), Vector3(1.15, 0.10, 0.82), stone_colors[step % stone_colors.size()])
		stone.rotation_degrees.y = -8.0 if step % 2 == 0 else 7.0


func _build_garden() -> void:
	for i in range(3):
		var plot := Node3D.new()
		plot.position = Vector3((i - 1) * 4.2, 0.0, -1.5)
		add_child(plot)
		_add_box(plot, Vector3.ZERO, Vector3(3.4, 0.38, 3.4), Color(0.43, 0.27, 0.16))
		_add_box(plot, Vector3(0.0, 0.22, 0.0), Vector3(3.05, 0.12, 3.05), Color(0.25, 0.16, 0.10))
		plots.append(plot)
		var flower := Node3D.new()
		flower.position = Vector3(0.0, 0.28, 0.0)
		plot.add_child(flower)
		flower_nodes.append(flower)
		flower.visible = false

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

	coins_label = Label.new()
	coins_label.position = Vector2(24, 14)
	coins_label.add_theme_font_size_override("font_size", 25)
	coins_label.add_theme_color_override("font_color", Color(0.12, 0.20, 0.12))
	root.add_child(coins_label)

	energy_label = Label.new()
	energy_label.position = Vector2(24, 48)
	energy_label.add_theme_font_size_override("font_size", 20)
	energy_label.add_theme_color_override("font_color", Color(0.12, 0.20, 0.12))
	root.add_child(energy_label)

	seed_label = Label.new()
	seed_label.position = Vector2(24, 78)
	seed_label.add_theme_font_size_override("font_size", 19)
	seed_label.add_theme_color_override("font_color", Color(0.12, 0.20, 0.12))
	root.add_child(seed_label)

	plot_label = Label.new()
	plot_label.position = Vector2(24, 108)
	plot_label.add_theme_font_size_override("font_size", 19)
	plot_label.add_theme_color_override("font_color", Color(0.12, 0.20, 0.12))
	root.add_child(plot_label)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 12.0
	panel.offset_right = -12.0
	panel.offset_top = -174.0
	panel.offset_bottom = -10.0
	root.add_child(panel)

	var button_rows := VBoxContainer.new()
	button_rows.add_theme_constant_override("separation", 8)
	panel.add_child(button_rows)

	var row_one := HBoxContainer.new()
	row_one.add_theme_constant_override("separation", 8)
	button_rows.add_child(row_one)
	var row_two := HBoxContainer.new()
	row_two.add_theme_constant_override("separation", 8)
	button_rows.add_child(row_two)

	select_button = _make_button("Next Bed", Color(0.40, 0.53, 0.43))
	select_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	select_button.pressed.connect(_on_select_pressed)
	row_one.add_child(select_button)

	plant_button = _make_button("Plant", Color(0.33, 0.58, 0.34))
	plant_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plant_button.pressed.connect(_on_plant_pressed)
	row_one.add_child(plant_button)

	water_button = _make_button("Water", Color(0.30, 0.52, 0.72))
	water_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	water_button.pressed.connect(_on_water_pressed)
	row_one.add_child(water_button)

	shop_button = _make_button("Shop", Color(0.65, 0.48, 0.25))
	shop_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_button.pressed.connect(_on_shop_pressed)
	row_two.add_child(shop_button)

	harvest_button = _make_button("Sell Bloom", Color(0.57, 0.42, 0.62))
	harvest_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	harvest_button.pressed.connect(_on_harvest_pressed)
	row_two.add_child(harvest_button)

	rest_button = _make_button("Rest +3", Color(0.34, 0.55, 0.56))
	rest_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rest_button.pressed.connect(_on_rest_pressed)
	row_two.add_child(rest_button)

	status_label = Label.new()
	status_label.anchor_left = 0.0
	status_label.anchor_right = 1.0
	status_label.anchor_top = 1.0
	status_label.anchor_bottom = 1.0
	status_label.offset_left = 22.0
	status_label.offset_right = -22.0
	status_label.offset_top = -210.0
	status_label.offset_bottom = -178.0
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 18)
	status_label.add_theme_color_override("font_color", Color(0.12, 0.20, 0.12))
	root.add_child(status_label)
	status_label.text = "Welcome to your garden. Choose a bed to begin."

func _make_button(caption: String, color: Color) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(0.0, 64.0)
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", Color.WHITE)
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = 16
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_left = 16
	style.corner_radius_bottom_right = 16
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	button.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate()
	hover.bg_color = color.lightened(0.12)
	button.add_theme_stylebox_override("hover", hover)
	return button

func _on_select_pressed() -> void:
	selected_plot = (selected_plot + 1) % plots.size()
	status_label.text = "Selected garden bed %d." % (selected_plot + 1)
	_refresh_ui()

func _on_plant_pressed() -> void:
	if planted[selected_plot]:
		status_label.text = "This bed already has a flower growing."
		return
	if seeds <= 0:
		status_label.text = "No seeds left. Visit the shop for more."
		return
	if energy < 1:
		status_label.text = "You're out of energy. Rest and come back soon."
		return
	seeds -= 1
	energy -= 1
	planted[selected_plot] = true
	growth[selected_plot] = 0.05
	flower_nodes[selected_plot].visible = true
	_update_flower(selected_plot)
	status_label.text = "A little seed is growing. Give it some water!"
	_save_progress()
	_refresh_ui()

func _on_water_pressed() -> void:
	if not planted[selected_plot]:
		status_label.text = "Plant a seed here first."
		return
	if growth[selected_plot] >= 1.0:
		status_label.text = "This flower is ready to harvest!"
		return
	if energy < 1:
		status_label.text = "You're out of energy. Rest and come back soon."
		return
	energy -= 1
	growth[selected_plot] = minf(1.0, growth[selected_plot] + 0.28)
	_update_flower(selected_plot)
	status_label.text = "Watered! Your flower is growing."
	if growth[selected_plot] >= 1.0:
		status_label.text = "Beautiful bloom! Harvest it to earn %d coins." % FLOWER_SELL_PRICE
	_save_progress()
	_refresh_ui()

func _on_shop_pressed() -> void:
	if coins < SEED_PRICE:
		status_label.text = "Seeds cost %d coins. Sell a bloom first." % SEED_PRICE
		return
	coins -= SEED_PRICE
	seeds += 1
	status_label.text = "Bought a seed! You now have %d." % seeds
	_save_progress()
	_refresh_ui()

func _on_harvest_pressed() -> void:
	if not planted[selected_plot] or growth[selected_plot] < 1.0:
		status_label.text = "Let this flower finish growing before harvesting."
		return
	if energy < 1:
		status_label.text = "You're out of energy. Rest and come back soon."
		return
	energy -= 1
	coins += FLOWER_SELL_PRICE
	planted[selected_plot] = false
	growth[selected_plot] = 0.0
	flower_nodes[selected_plot].visible = false
	status_label.text = "Flower sold for %d coins. Lovely work!" % FLOWER_SELL_PRICE
	_save_progress()
	_refresh_ui()

func _on_rest_pressed() -> void:
	var now := int(Time.get_unix_time_from_system())
	if energy >= MAX_ENERGY:
		status_label.text = "Your energy is already full."
		return
	if last_rest_time > 0 and now - last_rest_time < REST_COOLDOWN_SECONDS:
		var remaining := int(REST_COOLDOWN_SECONDS - (now - last_rest_time))
		status_label.text = "Take a little break. Rest is ready in %d sec." % remaining
		return
	energy = mini(MAX_ENERGY, energy + 3)
	last_rest_time = now
	last_energy_time = now
	status_label.text = "You took a breather and restored 3 energy."
	_save_progress()
	_refresh_ui()

func _update_energy() -> void:
	var now := int(Time.get_unix_time_from_system())
	if last_energy_time <= 0:
		last_energy_time = now
		return
	if energy >= MAX_ENERGY:
		last_energy_time = now
		return
	var elapsed := maxi(0, now - last_energy_time)
	var restored := int(float(elapsed) / ENERGY_REGEN_SECONDS)
	if restored > 0:
		energy = mini(MAX_ENERGY, energy + restored)
		last_energy_time += int(float(restored) * ENERGY_REGEN_SECONDS)
		if energy >= MAX_ENERGY:
			last_energy_time = now
		_save_progress()
		_refresh_ui()

func _load_progress() -> void:
	var save := ConfigFile.new()
	if save.load("user://garden_haven.cfg") != OK:
		return
	coins = int(save.get_value("garden", "coins", coins))
	seeds = int(save.get_value("garden", "seeds", seeds))
	energy = clampi(int(save.get_value("garden", "energy", energy)), 0, MAX_ENERGY)
	last_energy_time = int(save.get_value("garden", "last_energy_time", int(Time.get_unix_time_from_system())))
	last_rest_time = int(save.get_value("garden", "last_rest_time", 0))
	var saved_planted: Array = save.get_value("garden", "planted", [])
	var saved_growth: Array = save.get_value("garden", "growth", [])
	for i in range(mini(plots.size(), mini(saved_planted.size(), saved_growth.size()))):
		planted[i] = bool(saved_planted[i])
		growth[i] = clampf(float(saved_growth[i]), 0.0, 1.0)
		if planted[i]:
			flower_nodes[i].visible = true
			_update_flower(i)


func _save_progress() -> void:
	var save := ConfigFile.new()
	save.set_value("garden", "coins", coins)
	save.set_value("garden", "seeds", seeds)
	save.set_value("garden", "energy", energy)
	save.set_value("garden", "last_energy_time", last_energy_time)
	save.set_value("garden", "last_rest_time", last_rest_time)
	save.set_value("garden", "planted", planted)
	save.set_value("garden", "growth", growth)
	var error := save.save("user://garden_haven.cfg")
	if error != OK:
		push_warning("Garden Haven could not save progress.")


func _update_flower(index: int) -> void:
	var flower := flower_nodes[index]
	for child in flower.get_children():
		child.queue_free()
	if not planted[index]:
		return
	var amount := growth[index]
	var stem_height := 0.35 + amount * 1.25
	var stem := _make_cylinder(Color(0.20, 0.48, 0.22), 0.07, stem_height)
	stem.position.y = stem_height * 0.5
	flower.add_child(stem)
	var leaf := _make_sphere(Color(0.25, 0.58, 0.27), Vector3(0.35, 0.12, 0.18))
	leaf.position = Vector3(0.18, stem_height * 0.55, 0.0)
	flower.add_child(leaf)
	if amount > 0.28:
		var bloom := Node3D.new()
		bloom.position.y = stem_height
		flower.add_child(bloom)
		var petal_color := Color(0.96, 0.48, 0.62) if index == 0 else (Color(0.98, 0.78, 0.34) if index == 1 else Color(0.72, 0.60, 0.94))
		var petal_scale := 0.12 + amount * 0.20
		for petal in range(6):
			var angle := TAU * float(petal) / 6.0
			var part := _make_sphere(petal_color, Vector3(petal_scale, petal_scale * 0.7, petal_scale))
			part.position = Vector3(cos(angle) * petal_scale * 1.25, 0.0, sin(angle) * petal_scale * 1.25)
			bloom.add_child(part)
		var center := _make_sphere(Color(0.98, 0.83, 0.35), Vector3(petal_scale * 0.75, petal_scale * 0.75, petal_scale * 0.75))
		bloom.add_child(center)

func _make_sphere(color: Color, scale_value: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	instance.mesh = mesh
	instance.scale = scale_value
	instance.material_override = _material(color)
	return instance

func _make_cylinder(color: Color, radius: float, height_value: float) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 1.2
	mesh.height = height_value
	instance.mesh = mesh
	instance.material_override = _material(color)
	return instance

func _add_box(parent: Node3D, pos: Vector3, dimensions: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = _material(color)
	parent.add_child(instance)
	return instance

func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material

func _refresh_ui() -> void:
	coins_label.text = "Coins: %d" % coins
	energy_label.text = "Energy: %d / %d" % [energy, MAX_ENERGY]
	seed_label.text = "Seeds: %d" % seeds
	plot_label.text = "Garden bed %d of %d" % [selected_plot + 1, plots.size()]
	plant_button.disabled = planted[selected_plot] or seeds <= 0 or energy < 1
	plant_button.text = "Growing..." if planted[selected_plot] else "Plant"
	water_button.disabled = not planted[selected_plot] or growth[selected_plot] >= 1.0 or energy < 1
	harvest_button.disabled = not planted[selected_plot] or growth[selected_plot] < 1.0 or energy < 1
	shop_button.disabled = coins < SEED_PRICE
	rest_button.disabled = energy >= MAX_ENERGY or (last_rest_time > 0 and int(Time.get_unix_time_from_system()) - last_rest_time < REST_COOLDOWN_SECONDS)
