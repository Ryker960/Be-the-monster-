extends Node3D
## BE THE MONSTER - first playable foundation.
## Desktop controls: WASD move, mouse look, E grab/release, F attack.
## VR: XR controllers are detected when an OpenXR interface is active.
## Online: Host/Join uses ENet; this is an early networking foundation.

const PORT := 2456
const MAX_PLAYERS := 8

var players: Dictionary = {}
var is_monster := false
var grabbed_target: Node3D
var yaw := 0.0
var pitch := 0.0
var move_speed := 5.0
var gravity := 9.8
var velocity := Vector3.ZERO
var status_label: Label
var menu_root: Control
var world_root: Node3D
var local_body: CharacterBody3D
var camera: Camera3D
var xr_origin: XROrigin3D
var xr_left: XRController3D
var xr_right: XRController3D
var mouse_captured := false

func _ready() -> void:
	_build_ui()
	_build_world()
	_try_start_xr()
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
	panel.custom_minimum_size = Vector2(310, 320)
	menu_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	var title := Label.new()
	title.text = "BE THE MONSTER"
	title.add_theme_font_size_override("font_size", 28)
	column.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "VR HORROR • EARLY PLAYABLE BUILD"
	column.add_child(subtitle)
	_add_button(column, "Play as Monster", func(): _start_round(true))
	_add_button(column, "Play as Survivor", func(): _start_round(false))
	_add_button(column, "Host Online Match", _host_game)
	_add_button(column, "Join Local Match", _join_game)
	status_label = Label.new()
	status_label.text = "Choose a mode. Online play is an early test."
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status_label)
	var help := Label.new()
	help.text = "WASD move • Mouse look • E grab/release • F attack • Esc free mouse"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(help)

func _add_button(parent: VBoxContainer, caption: String, action: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 42
	button.pressed.connect(action)
	parent.add_child(button)

func _build_world() -> void:
	world_root = Node3D.new()
	world_root.name = "Test_Arena"
	add_child(world_root)
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.018, 0.025, 0.04)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.45, 0.5, 0.62)
	environment.ambient_light_energy = 0.7
	env.environment = environment
	world_root.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48, -25, 0)
	light.light_energy = 1.2
	world_root.add_child(light)
	_make_box("Floor", Vector3(0, -0.25, 0), Vector3(28, 0.5, 28), Color(0.12, 0.14, 0.17))
	for x in [-14.0, 14.0]:
		_make_box("Wall", Vector3(x, 2, 0), Vector3(0.5, 4, 28), Color(0.07, 0.09, 0.12))
	for z in [-14.0, 14.0]:
		_make_box("Wall", Vector3(0, 2, z), Vector3(28, 4, 0.5), Color(0.07, 0.09, 0.12))
	_make_box("CenterPlatform", Vector3(0, 0.2, -5), Vector3(5, 0.4, 3), Color(0.22, 0.08, 0.09))
	_make_survivor(Vector3(0, 0, -4))
	_make_survivor(Vector3(4, 0, -7))
	_make_survivor(Vector3(-4, 0, -8))
	_build_local_player()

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
	if interface and interface.is_initialized():
		status_label.text = "OpenXR is active."
		xr_origin = XROrigin3D.new()
		xr_origin.name = "XROrigin3D"
		world_root.add_child(xr_origin)
		var camera_xr := XRCamera3D.new()
		xr_origin.add_child(camera_xr)
		xr_left = XRController3D.new()
		xr_left.tracker = "left_hand"
		xr_origin.add_child(xr_left)
		xr_right = XRController3D.new()
		xr_right.tracker = "right_hand"
		xr_origin.add_child(xr_right)
	else:
		status_label.text = "Desktop test mode. Enable OpenXR in Godot for Quest VR."

func _start_round(monster: bool) -> void:
	is_monster = monster
	menu_root.visible = false
	local_body.visible = true
	status_label.text = "You are the " + ("MONSTER" if monster else "SURVIVOR")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	mouse_captured = true
	if monster:
		_attach_monster_model_if_present()

func _attach_monster_model_if_present() -> void:
	var model_path := "res://models/monster__rot.glb"
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed:
			var model := packed.instantiate()
			model.name = "MonsterModel"
			local_body.add_child(model)
			model.position = Vector3.ZERO
			status_label.text = "Monster model loaded. Grip a survivor to grab."

func _host_game() -> void:
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(PORT, MAX_PLAYERS)
	if error != OK:
		status_label.text = "Host failed: " + str(error)
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	status_label.text = "Hosting on port " + str(PORT) + ". Share your network address with a friend."

func _join_game() -> void:
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client("127.0.0.1", PORT)
	if error != OK:
		status_label.text = "Join failed: " + str(error)
		return
	multiplayer.multiplayer_peer = peer
	status_label.text = "Trying to join 127.0.0.1. Change the address in game.gd to join another host."

func _on_peer_connected(id: int) -> void:
	status_label.text = "Player connected: " + str(id)

func _on_peer_disconnected(id: int) -> void:
	status_label.text = "Player disconnected: " + str(id)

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
	if xr_origin and xr_origin.visible:
		_update_vr_grab()
	else:
		_update_desktop_movement(delta)
	if grabbed_target and is_instance_valid(grabbed_target):
		var hold_point := camera.global_position + (-camera.global_transform.basis.z * 1.25) + Vector3.DOWN * 0.15
		grabbed_target.global_position = grabbed_target.global_position.lerp(hold_point, minf(1.0, delta * 12.0))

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
		local_body.velocity.y -= gravity * delta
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
		status_label.text = "Survivor grabbed. Press E to release, F for a stylized takedown."

func _release_grab() -> void:
	grabbed_target = null
	status_label.text = "Released."

func _attack() -> void:
	if not is_monster or not grabbed_target:
		return
	# Non-graphic placeholder: play the imported Kill animation when available.
	var animation_player := _find_animation_player(local_body)
	if animation_player and animation_player.has_animation("Kill"):
		animation_player.play("Kill")
	grabbed_target.queue_free()
	grabbed_target = null
	status_label.text = "Takedown! Survivor respawn placeholder."

func _find_animation_player(root: Node) -> AnimationPlayer:
	for child in root.get_children():
		if child is AnimationPlayer:
			return child
		var found := _find_animation_player(child)
		if found:
			return found
	return null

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
		status_label.text = "Right-hand grab! Release grip to let go."
