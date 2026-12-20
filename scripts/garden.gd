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
var shop_overlay: ColorRect
var shop_buy_button: Button
var shop_info_label: Label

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

	var lawn := MeshInstance3D.new()
	var lawn_mesh := PlaneMesh.new()
	lawn_mesh.size = Vector2(22.0, 22.0)
	lawn.mesh = lawn_mesh
	lawn.position.y = -0.10
	lawn.material_override = _material(Color(0.34, 0.55, 0.29))
	add_child(lawn)
	# Soft, irregular stepping stones replace the old square path blocks.
	for step in range(8):
		var stone := _make_sphere(Color(0.72, 0.68, 0.56), Vector3(0.62, 0.07, 0.43))
		stone.position = Vector3(sin(float(step) * 0.55) * 0.22, -0.005, 8.0 - float(step) * 1.8)
		stone.rotation_degrees.y = float(step % 3) * 11.0
		add_child(stone)

	# A few simple shrubs make the garden feel less empty.
	for p in [Vector3(-7.0, 0.0, -5.0), Vector3(7.0, 0.0, -5.5), Vector3(-8.0, 0.0, 5.0), Vector3(8.0, 0.0, 5.0)]:
		for cluster in range(3):
			var shrub := _make_sphere(Color(0.20 + float(cluster) * 0.025, 0.40 + float(cluster) * 0.025, 0.21), Vector3(0.72, 0.72, 0.72))
			shrub.position = p + Vector3(float(cluster - 1) * 0.48, 0.48 + (0.12 if cluster == 1 else 0.0), 0.0)
			add_child(shrub)
		var trunk := _make_cylinder(Color(0.38, 0.25, 0.15), 0.12, 1.0)
		trunk.position = p + Vector3(0.0, 0.0, 0.0)
		add_child(trunk)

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
		var bed_rim := MeshInstance3D.new()
		var rim_mesh := CylinderMesh.new()
		rim_mesh.top_radius = 1.72
		rim_mesh.bottom_radius = 1.84
		rim_mesh.height = 0.34
		bed_rim.mesh = rim_mesh
		bed_rim.scale = Vector3(1.0, 1.0, 0.88)
		bed_rim.position.y = 0.12
		bed_rim.material_override = _material(Color(0.48, 0.30, 0.17))
		plot.add_child(bed_rim)
		var soil := MeshInstance3D.new()
		var soil_mesh := CylinderMesh.new()
		soil_mesh.top_radius = 1.62
		soil_mesh.bottom_radius = 1.62
		soil_mesh.height = 0.12
		soil.mesh = soil_mesh
		soil.scale = Vector3(1.0, 1.0, 0.88)
		soil.position.y = 0.31
		soil.material_override = _material(Color(0.27, 0.17, 0.11))
		plot.add_child(soil)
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

	var hud := PanelContainer.new()
	hud.position = Vector2(16, 14)
	hud.custom_minimum_size = Vector2(236, 144)
	hud.add_theme_stylebox_override("panel", _panel_style(Color(0.94, 0.95, 0.84, 0.94), 22))
	root.add_child(hud)
	var hud_stack := VBoxContainer.new()
	hud_stack.add_theme_constant_override("separation", 5)
	hud.add_child(hud_stack)

	var game_title := Label.new()
	game_title.text = "GARDEN HAVEN"
	game_title.add_theme_font_size_override("font_size", 19)
	game_title.add_theme_color_override("font_color", Color(0.17, 0.32, 0.20))
	hud_stack.add_child(game_title)

	coins_label = _make_hud_label(22)
	hud_stack.add_child(coins_label)
	energy_label = _make_hud_label(18)
	hud_stack.add_child(energy_label)
	seed_label = _make_hud_label(18)
	hud_stack.add_child(seed_label)
	plot_label = _make_hud_label(16)
	hud_stack.add_child(plot_label)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 12.0
	panel.offset_right = -12.0
	panel.offset_top = -174.0
	panel.offset_bottom = -10.0
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.93, 0.94, 0.84, 0.97), 24))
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
	status_label.add_theme_color_override("font_color", Color(0.10, 0.22, 0.13))
	status_label.add_theme_font_size_override("font_size", 16)
	root.add_child(status_label)
	status_label.text = "Welcome home. Choose a garden bed to begin."

	_build_shop_overlay(root)

func _make_button(caption: String, color: Color) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(0.0, 64.0)
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", Color(0.98, 0.98, 0.91))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = 18
	style.corner_radius_top_right = 18
	style.corner_radius_bottom_left = 18
	style.corner_radius_bottom_right = 18
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	button.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate()
	hover.bg_color = color.lightened(0.12)
	button.add_theme_stylebox_override("hover", hover)
	var pressed := style.duplicate()
	pressed.bg_color = color.darkened(0.12)
	button.add_theme_stylebox_override("pressed", pressed)
	var disabled := style.duplicate()
	disabled.bg_color = Color(0.48, 0.53, 0.47, 0.75)
	button.add_theme_stylebox_override("disabled", disabled)
	return button

func _panel_style(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	style.shadow_color = Color(0.08, 0.15, 0.08, 0.18)
	style.shadow_size = 8
	return style

func _make_hud_label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(0.17, 0.27, 0.18))
	return label

func _build_shop_overlay(root: Control) -> void:
	shop_overlay = ColorRect.new()
	shop_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shop_overlay.color = Color(0.04, 0.10, 0.06, 0.62)
	shop_overlay.visible = false
	shop_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(shop_overlay)

	var card := PanelContainer.new()
	card.anchor_left = 0.08
	card.anchor_right = 0.92
	card.anchor_top = 0.22
	card.anchor_bottom = 0.78
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.96, 0.95, 0.84), 28))
	shop_overlay.add_child(card)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	card.add_child(content)

	var title := Label.new()
	title.text = "THE GARDEN SHOP"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 25)
	title.add_theme_color_override("font_color", Color(0.18, 0.34, 0.21))
	content.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Little things to help your garden grow"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.add_theme_color_override("font_color", Color(0.36, 0.43, 0.32))
	content.add_child(subtitle)

	var seed_card := PanelContainer.new()
	seed_card.add_theme_stylebox_override("panel", _panel_style(Color(0.88, 0.91, 0.77), 18))
	content.add_child(seed_card)
	var seed_content := VBoxContainer.new()
	seed_content.add_theme_constant_override("separation", 6)
	seed_card.add_child(seed_content)

	var seed_title := Label.new()
	seed_title.text = "🌼  Wildflower seed packet"
	seed_title.add_theme_font_size_override("font_size", 19)
	seed_title.add_theme_color_override("font_color", Color(0.18, 0.30, 0.18))
	seed_content.add_child(seed_title)

	shop_info_label = Label.new()
	shop_info_label.text = "A small packet with 3 seeds. Plant them in any empty bed."
	shop_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shop_info_label.add_theme_font_size_override("font_size", 15)
	shop_info_label.add_theme_color_override("font_color", Color(0.29, 0.37, 0.27))
	seed_content.add_child(shop_info_label)

	shop_buy_button = _make_button("BUY 3 SEEDS  ·  5 COINS", Color(0.29, 0.52, 0.33))
	shop_buy_button.custom_minimum_size = Vector2(0.0, 54.0)
	shop_buy_button.pressed.connect(_on_buy_seed_pressed)
	seed_content.add_child(shop_buy_button)

	var close_button := _make_button("Close shop", Color(0.48, 0.53, 0.43))
	close_button.custom_minimum_size = Vector2(0.0, 48.0)
	close_button.pressed.connect(func(): shop_overlay.visible = false)
	content.add_child(close_button)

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
	shop_overlay.visible = true
	shop_buy_button.disabled = coins < SEED_PRICE
	shop_info_label.text = "A packet with 3 wildflower seeds. You have %d seeds.\nPrice: %d coins." % [seeds, SEED_PRICE]

func _on_buy_seed_pressed() -> void:
	if coins < SEED_PRICE:
		shop_info_label.text = "Not enough coins yet. Sell a flower to earn more."
		shop_buy_button.disabled = true
		return
	coins -= SEED_PRICE
	seeds += 3
	status_label.text = "Seed packet purchased! +3 seeds."
	shop_info_label.text = "Purchase complete! You now have %d seeds." % seeds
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
	shop_button.disabled = false
	if is_instance_valid(shop_overlay) and shop_overlay.visible:
		shop_buy_button.disabled = coins < SEED_PRICE
	rest_button.disabled = energy >= MAX_ENERGY or (last_rest_time > 0 and int(Time.get_unix_time_from_system()) - last_rest_time < REST_COOLDOWN_SECONDS)
