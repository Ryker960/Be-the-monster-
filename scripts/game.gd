extends Node3D
## BE THE MONSTER - prototype game shell.
## Movement functions are intentionally retained as the existing desktop test controls.

const PORT := 2456
const MAX_PLAYERS := 8

var is_monster := false
var grabbed_target: Node3D
var yaw := 0.0
var pitch := 0.0
var move_speed := 5.0
var gravity := 9.8
var status_label: Label
var lobby_label: Label
var menu_root: Control
var world_root: Node3D
var local_body: CharacterBody3D
var camera: Camera3D
var xr_origin: XROrigin3D
var xr_left: XRController3D
var xr_right: XRController3D
var mouse_captured := false
var round_hud: Label
var round_time := 300.0
var selected_monster_id := "grinner_gilla"
var monster_model_instance: Node3D

# Gorilla-style VR locomotion tuning.
var vr_hand_radius := 0.16
var vr_max_speed := 9.0
var vr_gravity := 9.8
var vr_ground_drag := 0.985
var vr_air_drag := 0.995
var previous_left_hand_pos := Vector3.ZERO
var previous_right_hand_pos := Vector3.ZERO
var left_hand_tracking_ready := false
var right_hand_tracking_ready := false
var left_hand_visual: MeshInstance3D
var right_hand_visual: MeshInstance3D

func _ready() -> void:
	_build_ui()
	_build_world()
	_try_start_xr()
	MatchManager.lobby_changed.connect(_on_lobby_changed)
	MatchManager.match_changed.connect(_on_match_changed)
	MatchManager.role_changed.connect(_on_role_changed)
	set_process(true)
	set_physics_process(true)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	menu_root = Control.new()
	menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(menu_root)
	var panel := PanelContainer.new()
	panel.position = Vector2(30, 30)
	panel.custom_minimum_size = Vector2(360, 640)
	menu_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var title := Label.new()
	title.text = "BE THE MONSTER"
	title.add_theme_font_size_override("font_size", 28)
	column.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "VR HORROR • MULTIPLAYER PROTOTYPE"
	column.add_child(subtitle)
	_add_button(column, "Play Test as Monster", func(): _start_round(true))
	_add_button(column, "Play Test as Survivor", func(): _start_round(false))
	var monster_heading := Label.new()
	monster_heading.text = "MONSTER SELECT"
	monster_heading.add_theme_font_size_override("font_size", 18)
	column.add_child(monster_heading)
	_add_button(column, "Grinner Gilla — FREE", func(): _select_monster("grinner_gilla"))
	_add_button(column, "Crush — LOCKED", func(): _select_monster("crush"))
	_add_button(column, "Robot — LOCKED", func(): _select_monster("robot"))
	_add_button(column, "Host Lobby", _host_game)
	_add_button(column, "Join Local Host", _join_game)
	_add_button(column, "Start Match (Host)", _start_network_match)
	_add_button(column, "Return to Lobby", func(): MatchManager.return_to_lobby(); menu_root.visible = true)
	_add_button(column, "Disconnect", func(): MatchManager.leave_game(); menu_root.visible = true)
	lobby_label = Label.new()
	lobby_label.text = "Not connected. Host a lobby or join a host."
	lobby_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(lobby_label)
	status_label = Label.new()
	status_label.text = "Backrooms is the planned launch map."
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status_label)
	var help := Label.new()
	help.text = "VR: push controller hands against floors and walls to move • Grip to grab • Desktop: WASD / E grab / F attack"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(help)
	round_hud = Label.new()
	round_hud.position = Vector2(30, 25)
	round_hud.add_theme_font_size_override("font_size", 24)
	layer.add_child(round_hud)

func _add_button(parent: VBoxContainer, caption: String, action: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 38
	button.pressed.connect(action)
	parent.add_child(button)

func _build_world() -> void:
	world_root = Node3D.new()
	world_root.name = "GameWorld"
	add_child(world_root)
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.72, 0.68, 0.48)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.8, 0.78, 0.65)
	environment.ambient_light_energy = 0.8
	env.environment = environment
	world_root.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48, -25, 0)
	light.light_energy = 1.0
	world_root.add_child(light)

	var map_loaded := false
	var map_path := "res://maps/original_backrooms.glb"
	if ResourceLoader.exists(map_path):
		var map_scene := load(map_path) as PackedScene
		if map_scene:
			var map_instance := map_scene.instantiate()
			map_instance.name = "BackroomsMap"
			world_root.add_child(map_instance)
			_add_map_collisions(map_instance)
			map_loaded = true
			status_label.text = "Backrooms map loaded."
	if not map_loaded:
		status_label.text = "Backrooms map file missing. Upload it to res://maps/original_backrooms.glb."
		_make_box("TemporaryFloor", Vector3(0, -0.25, 0), Vector3(28, 0.5, 28), Color(0.12, 0.14, 0.17))
		for x in [-14.0, 14.0]:
			_make_box("Wall", Vector3(x, 2, 0), Vector3(0.5, 4, 28), Color(0.07, 0.09, 0.12))
		for z in [-14.0, 14.0]:
			_make_box("Wall", Vector3(0, 2, z), Vector3(28, 4, 0.5), Color(0.07, 0.09, 0.12))
		_make_box("CenterPlatform", Vector3(0, 0.2, -5), Vector3(5, 0.4, 3), Color(0.22, 0.08, 0.09))

	for p in [Vector3(0, 0, -4), Vector3(4, 0, -7), Vector3(-4, 0, -8)]:
		_make_survivor(p)
	_build_local_player()

func _add_map_collisions(node: Node) -> void:
	# Imported GLB meshes do not always contain physics shapes.
	# Generate static triangle collision so hands can push against the map.
	if node is MeshInstance3D and node.mesh:
		var has_static_collision := false
		for child in node.get_children():
			if child is StaticBody3D:
				has_static_collision = true
				break
		if not has_static_collision:
			(node as MeshInstance3D).create_trimesh_collision()
	for child in node.get_children():
		_add_map_collisions(child)

func _make_box(label: String, pos: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.position = pos
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	mesh.material_override = material
	body.add_child(mesh)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	world_root.add_child(body)

func _make_survivor(pos: Vector3) -> void:
	var survivor := CharacterBody3D.new()
	survivor.name = "SurvivorDummy"
	survivor.position = pos
	survivor.set_meta("is_survivor", true)
	var mesh := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	mesh.mesh = capsule
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.55, 0.8)
	mesh.material_override = mat
	mesh.position.y = 0.85
	survivor.add_child(mesh)
	var shape_node := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.7
	shape_node.shape = shape
	shape_node.position.y = 0.85
	survivor.add_child(shape_node)
	world_root.add_child(survivor)

func _build_local_player() -> void:
	local_body = CharacterBody3D.new()
	local_body.name = "LocalPlayer"
	local_body.position = Vector3(0, 0, 5)
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.7
	collision.shape = shape
	collision.position.y = 0.85
	local_body.add_child(collision)
	camera = Camera3D.new()
	camera.position.y = 1.55
	camera.current = true
	local_body.add_child(camera)
	world_root.add_child(local_body)

func _try_start_xr() -> void:
	var interface := XRServer.find_interface("OpenXR")
	if interface and not interface.is_initialized():
		interface.initialize()
	if interface and interface.is_initialized():
		get_viewport().use_xr = true
		camera.current = false
		xr_origin = XROrigin3D.new()
		xr_origin.name = "XROrigin3D"
		local_body.add_child(xr_origin)
		var camera_xr := XRCamera3D.new()
		camera_xr.name = "XRCamera"
		xr_origin.add_child(camera_xr)
		xr_left = XRController3D.new()
		xr_left.name = "LeftController"
		xr_left.tracker = &"left_hand"
		xr_origin.add_child(xr_left)
		xr_right = XRController3D.new()
		xr_right.name = "RightController"
		xr_right.tracker = &"right_hand"
		xr_origin.add_child(xr_right)
		left_hand_visual = _make_vr_hand_visual(xr_left, "LeftHandBall")
		right_hand_visual = _make_vr_hand_visual(xr_right, "RightHandBall")
		status_label.text = "Quest VR ready: push your controller hands against the floor and walls to move."
	else:
		status_label.text = "Desktop test mode. OpenXR is not initialized; enable the OpenXR plugin for Quest."
		get_viewport().use_xr = false

func _make_vr_hand_visual(controller: XRController3D, visual_name: String) -> MeshInstance3D:
	var hand := MeshInstance3D.new()
	hand.name = visual_name
	var sphere := SphereMesh.new()
	sphere.radius = 0.11
	sphere.height = 0.22
	hand.mesh = sphere
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.15, 0.75, 1.0)
	material.emission_enabled = true
	material.emission = Color(0.04, 0.2, 0.35)
	hand.material_override = material
	controller.add_child(hand)
	return hand

func _start_round(monster: bool) -> void:
	is_monster = monster
	menu_root.visible = false
	status_label.text = "Local test role: " + ("MONSTER" if monster else "SURVIVOR")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	mouse_captured = true
	if monster:
		_attach_monster_model_if_present()

func _select_monster(monster_id: String) -> void:
	if monster_id != "grinner_gilla":
		status_label.text = monster_id.capitalize() + " is locked. Grinner Gilla is the free starter monster."
		return
	selected_monster_id = monster_id
	status_label.text = "Selected monster: Grinner Gilla."
	if is_monster:
		_attach_monster_model_if_present()

func _attach_monster_model_if_present() -> void:
	if not local_body:
		return
	if is_instance_valid(monster_model_instance):
		monster_model_instance.queue_free()
		monster_model_instance = null
	if selected_monster_id == "robot":
		monster_model_instance = _build_robot_model()
		local_body.add_child(monster_model_instance)
		status_label.text = "Robot selected. Original procedural Robot prototype loaded."
		return
	var model_path := "res://models/monster__grinner_gilla.glb"
	if selected_monster_id == "crush":
		model_path = "res://models/monster__crush.glb"
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed:
			monster_model_instance = packed.instantiate()
			monster_model_instance.name = "MonsterModel"
			local_body.add_child(monster_model_instance)
			monster_model_instance.position = Vector3.ZERO
			_play_monster_animation("Idle")
			return
	status_label.text = "Missing monster model: " + model_path + ". Upload the GLB to the models folder."

func _play_monster_animation(animation_name: String) -> void:
	if not is_instance_valid(monster_model_instance):
		return
	var players := monster_model_instance.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	var player := players[0] as AnimationPlayer
	if player and player.has_animation(animation_name):
		player.play(animation_name)

func _build_robot_model() -> Node3D:
	var root := Node3D.new()
	root.name = "OriginalRobotMonster"
	var steel := Color(0.16, 0.19, 0.23)
	var dark := Color(0.045, 0.055, 0.07)
	var red := Color(0.95, 0.035, 0.025)
	_make_robot_part(root, "Torso", Vector3(0, 1.05, 0), Vector3(0.85, 1.0, 0.48), steel)
	_make_robot_part(root, "Head", Vector3(0, 1.82, -0.02), Vector3(0.62, 0.52, 0.52), dark)
	_make_robot_part(root, "Jaw", Vector3(0, 1.58, -0.3), Vector3(0.48, 0.16, 0.16), steel)
	_make_robot_part(root, "LeftEye", Vector3(-0.16, 1.88, -0.29), Vector3(0.11, 0.09, 0.035), red)
	_make_robot_part(root, "RightEye", Vector3(0.16, 1.88, -0.29), Vector3(0.11, 0.09, 0.035), red)
	_make_robot_part(root, "LeftArm", Vector3(-0.62, 1.15, 0), Vector3(0.28, 0.9, 0.3), dark)
	_make_robot_part(root, "RightArm", Vector3(0.62, 1.15, 0), Vector3(0.28, 0.9, 0.3), dark)
	_make_robot_part(root, "LeftLeg", Vector3(-0.24, 0.35, 0), Vector3(0.3, 0.7, 0.36), dark)
	_make_robot_part(root, "RightLeg", Vector3(0.24, 0.35, 0), Vector3(0.3, 0.7, 0.36), dark)
	var saw := MeshInstance3D.new()
	saw.name = "BuiltInSaw"
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.34
	wheel.bottom_radius = 0.34
	wheel.height = 0.12
	saw.mesh = wheel
	var saw_mat := StandardMaterial3D.new()
	saw_mat.albedo_color = Color(0.48, 0.52, 0.56)
	saw_mat.metallic = 0.85
	saw_mat.roughness = 0.25
	saw.material_override = saw_mat
	saw.position = Vector3(0.78, 0.92, -0.05)
	saw.rotation_degrees.z = 90
	root.add_child(saw)
	for i in range(10):
		var tooth := MeshInstance3D.new()
		var tooth_mesh := BoxMesh.new()
		tooth_mesh.size = Vector3(0.11, 0.09, 0.15)
		tooth.mesh = tooth_mesh
		tooth.material_override = saw_mat
		var angle := TAU * float(i) / 10.0
		tooth.position = Vector3(0.78 + cos(angle) * 0.34, 0.92 + sin(angle) * 0.34, -0.05)
		root.add_child(tooth)
	return root

func _make_robot_part(parent: Node3D, part_name: String, part_position: Vector3, part_size: Vector3, part_color: Color) -> void:
	var part := MeshInstance3D.new()
	part.name = part_name
	var mesh := BoxMesh.new()
	mesh.size = part_size
	part.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = part_color
	material.metallic = 0.7
	material.roughness = 0.4
	part.material_override = material
	part.position = part_position
	parent.add_child(part)

func _host_game() -> void:
	var err: Error = MatchManager.host_game()
	status_label.text = "Host result: " + str(err) + ". Share your public server address only after server hosting is configured."

func _join_game() -> void:
	var err: Error = MatchManager.join_game("127.0.0.1")
	status_label.text = "Join result: " + str(err) + ". Localhost only works on the same device."

func _start_network_match() -> void:
	MatchManager.start_match()

func _on_lobby_changed(message: String) -> void:
	lobby_label.text = message

func _on_match_changed(message: String) -> void:
	status_label.text = message
	if MatchManager.current_phase == "round":
		menu_root.visible = false
		round_hud.text = MatchManager.current_map + " • " + MatchManager.get_local_role()

func _on_role_changed(role: String) -> void:
	is_monster = role == "Monster"
	round_hud.text = MatchManager.current_map + " • " + role
	if is_monster:
		_attach_monster_model_if_present()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not mouse_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		mouse_captured = true
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		mouse_captured = false
	if event is InputEventMouseMotion and mouse_captured and camera:
		yaw -= event.relative.x * 0.0025
		pitch = clampf(pitch - event.relative.y * 0.0025, -1.35, 1.35)
		local_body.rotation.y = yaw
		camera.rotation.x = pitch
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E:
			_toggle_grab()
		elif event.keycode == KEY_F:
			_attack()

func _physics_process(delta: float) -> void:
	if not local_body or menu_root.visible:
		return
	if xr_origin and xr_origin.visible and get_viewport().use_xr:
		_update_vr_locomotion(delta)
		_update_vr_grab()
	else:
		_update_desktop_movement(delta)
	if grabbed_target and is_instance_valid(grabbed_target):
		var hold_camera := camera
		if get_viewport().use_xr and xr_origin:
			hold_camera = xr_origin.get_node_or_null("XRCamera") as Camera3D
		if hold_camera:
			var hold_point := hold_camera.global_position + (-hold_camera.global_transform.basis.z * 1.25) + Vector3.DOWN * 0.15
			grabbed_target.global_position = grabbed_target.global_position.lerp(hold_point, minf(1.0, delta * 12.0))

func _vr_hand_touches_world(hand_position: Vector3) -> bool:
	var sphere := SphereShape3D.new()
	sphere.radius = vr_hand_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, hand_position)
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = false
	if local_body:
		query.exclude = [local_body.get_rid()]
	var space := get_world_3d().direct_space_state
	return not space.intersect_shape(query, 8).is_empty()

func _update_vr_locomotion(delta: float) -> void:
	if not xr_left or not xr_right or delta <= 0.0:
		return
	var left_pos := xr_left.global_position
	var right_pos := xr_right.global_position
	var push_motion := Vector3.ZERO
	if left_hand_tracking_ready and _vr_hand_touches_world(left_pos):
		push_motion += previous_left_hand_pos - left_pos
	if right_hand_tracking_ready and _vr_hand_touches_world(right_pos):
		push_motion += previous_right_hand_pos - right_pos
	previous_left_hand_pos = left_pos
	previous_right_hand_pos = right_pos
	left_hand_tracking_ready = true
	right_hand_tracking_ready = true

	# Moving a planted hand backward pushes the player's body forward.
	if push_motion.length() > 0.0005:
		local_body.velocity += push_motion / delta
		var horizontal := Vector2(local_body.velocity.x, local_body.velocity.z)
		if horizontal.length() > vr_max_speed:
			horizontal = horizontal.normalized() * vr_max_speed
			local_body.velocity.x = horizontal.x
			local_body.velocity.z = horizontal.y
		local_body.velocity.y = clampf(local_body.velocity.y, -vr_max_speed, vr_max_speed)

	if not local_body.is_on_floor():
		local_body.velocity.y -= vr_gravity * delta
	else:
		if local_body.velocity.y < 0.0:
			local_body.velocity.y = 0.0
		local_body.velocity.x *= vr_ground_drag
		local_body.velocity.z *= vr_ground_drag
	local_body.velocity.x *= vr_air_drag
	local_body.velocity.z *= vr_air_drag
	local_body.move_and_slide()

func _update_desktop_movement(delta: float) -> void:
	var input := Vector2(
		Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left"),
		Input.get_action_strength("ui_down") - Input.get_action_strength("ui_up")
	)
	if Input.is_key_pressed(KEY_W): input.y -= 1.0
	if Input.is_key_pressed(KEY_S): input.y += 1.0
	if Input.is_key_pressed(KEY_A): input.x -= 1.0
	if Input.is_key_pressed(KEY_D): input.x += 1.0
	var direction := (local_body.transform.basis * Vector3(input.x, 0, input.y)).normalized()
	local_body.velocity.x = direction.x * move_speed
	local_body.velocity.z = direction.z * move_speed
	if not local_body.is_on_floor():
		local_body.velocity.y -= 9.8 * delta
	else:
		local_body.velocity.y = 0
	local_body.move_and_slide()

func _toggle_grab() -> void:
	if not is_monster:
		return
	if grabbed_target:
		_release_grab()
		return
	var nearest: Node3D
	var nearest_distance := 2.2
	for candidate in world_root.get_children():
		if candidate is Node3D and candidate.has_meta("is_survivor"):
			var distance := camera.global_position.distance_to(candidate.global_position + Vector3.UP)
			if distance < nearest_distance:
				nearest_distance = distance
				nearest = candidate
	if nearest:
		grabbed_target = nearest
		status_label.text = "Survivor grabbed. Press E to release, F for a takedown."

func _release_grab() -> void:
	grabbed_target = null
	status_label.text = "Released."

func _attack() -> void:
	if not is_monster or not grabbed_target:
		return
	if selected_monster_id == "crush":
		_play_monster_animation("Kill")
		status_label.text = "Crush: Hammer Smash! Stylized takedown effect."
	elif selected_monster_id == "robot":
		status_label.text = "Robot: Rippersaw! Stylized saw takedown effect."
	else:
		_play_monster_animation("Kill")
		status_label.text = "Grinner Gilla takedown!"
	grabbed_target.queue_free()
	grabbed_target = null
	status_label.text += " Networked elimination still needs multiplayer syncing."

func _update_vr_grab() -> void:
	if not is_monster or not xr_right:
		return
	if xr_right.is_button_pressed("grip_click"):
		if not grabbed_target:
			_try_grab_near_hand(xr_right.global_position)
	elif grabbed_target and not xr_right.is_button_pressed("grip_click"):
		_release_grab()

func _try_grab_near_hand(hand_position: Vector3) -> void:
	var nearest: Node3D
	var nearest_distance := 0.65
	for candidate in world_root.get_children():
		if candidate is Node3D and candidate.has_meta("is_survivor"):
			var distance := hand_position.distance_to(candidate.global_position + Vector3.UP)
			if distance < nearest_distance:
				nearest_distance = distance
				nearest = candidate
	if nearest:
		grabbed_target = nearest
		status_label.text = "Right-hand grab test. Release grip to let go."
