extends Node3D

const PROP_LIFETIME := 180.0
var xr_interface: XRInterface
var xr_origin: XROrigin3D
var xr_camera: XRCamera3D
var spawn_menu: Node3D
var locomotion_speed := 3.5
var vertical_velocity := 0.0
var gravity_strength := 9.8
var jump_velocity := 4.5
var hand_jump_threshold := 1.8
var hand_jump_cooldown := 0.0
var floor_height := -0.58
var locomotion_velocity := Vector3.ZERO
var locomotion_acceleration := 24.0
var locomotion_braking := 30.0
var previous_left_hand := Vector3.ZERO
var previous_right_hand := Vector3.ZERO
var hand_history_ready := false
var arm_push_strength := 1.15
var hand_contact_radius := 0.55
var grapple_enabled := false
var grapple_active := false
var grapple_target := Vector3.ZERO
var left_controller: XRController3D
var right_controller: XRController3D
var left_held: RigidBody3D
var right_held: RigidBody3D
var left_nearby: Array[Node3D] = []
var right_nearby: Array[Node3D] = []

func _ready() -> void:
	# Start OpenXR before creating the tracked camera and controllers.
	xr_interface = XRServer.find_interface("OpenXR")
	if xr_interface:
		if not xr_interface.is_initialized():
			if not xr_interface.initialize():
				push_error("THGA LAB: OpenXR initialization failed.")
		if xr_interface.is_initialized():
			get_viewport().use_xr = true
			print("THGA LAB: OpenXR is active.")
		else:
			push_error("THGA LAB: OpenXR is not active; headset view cannot start.")
	else:
		push_error("THGA LAB: OpenXR interface was not found.")

	_build_lighting()
	_build_room()
	_build_xr_rig()
	_build_spawn_menu()

func _build_lighting() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.035, 0.045, 0.065)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.58, 0.65)
	environment.ambient_light_energy = 0.8
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -25, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	add_child(sun)

func _build_room() -> void:
	_add_static_box(Vector3(0, -0.15, 0), Vector3(16, 0.3, 16), Color(0.20, 0.22, 0.25))
	_add_static_box(Vector3(0, 2, -8), Vector3(16, 4, 0.25), Color(0.28, 0.30, 0.34))
	_add_static_box(Vector3(0, 2, 8), Vector3(16, 4, 0.25), Color(0.28, 0.30, 0.34))
	_add_static_box(Vector3(-8, 2, 0), Vector3(0.25, 4, 16), Color(0.28, 0.30, 0.34))
	_add_static_box(Vector3(8, 2, 0), Vector3(0.25, 4, 16), Color(0.28, 0.30, 0.34))
	for i in range(6):
		_spawn_prop(Vector3(-2.5 + float(i), 0.5, -1.5), Vector3(0.45, 0.45, 0.45), Color(0.9, 0.28 + i * 0.07, 0.12))

func _build_xr_rig() -> void:
	xr_origin = XROrigin3D.new()
	xr_origin.name = "XROrigin3D"
	add_child(xr_origin)
	xr_camera = XRCamera3D.new()
	xr_camera.name = "XRCamera3D"
	# The headset supplies the camera's real tracked height and position.
	xr_camera.position = Vector3.ZERO
	xr_camera.current = true
	xr_origin.add_child(xr_camera)
	left_controller = _make_controller(xr_origin, "LeftHand", "left_hand", true)
	right_controller = _make_controller(xr_origin, "RightHand", "right_hand", false)

func _make_controller(origin: XROrigin3D, node_name: String, tracker_name: String, is_left: bool) -> XRController3D:
	var controller := XRController3D.new()
	controller.name = node_name
	controller.tracker = StringName(tracker_name)
	origin.add_child(controller)
	var hand_mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.065
	sphere.height = 0.13
	hand_mesh.mesh = sphere
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.42, 0.12) if is_left else Color(0.95, 0.12, 0.12)
	hand_mesh.material_override = material
	controller.add_child(hand_mesh)
	var grab_area := Area3D.new()
	grab_area.name = "GrabArea"
	var shape_node := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.22
	shape_node.shape = shape
	grab_area.add_child(shape_node)
	controller.add_child(grab_area)
	if is_left:
		grab_area.body_entered.connect(_on_left_body_entered)
		grab_area.body_exited.connect(_on_left_body_exited)
		controller.button_pressed.connect(_on_left_button_pressed)
		controller.button_released.connect(_on_left_button_released)
	else:
		grab_area.body_entered.connect(_on_right_body_entered)
		grab_area.body_exited.connect(_on_right_body_exited)
		controller.button_pressed.connect(_on_right_button_pressed)
		controller.button_released.connect(_on_right_button_released)
	return controller

func _process(delta: float) -> void:
	if not is_instance_valid(xr_origin) or not is_instance_valid(xr_camera) or not is_instance_valid(left_controller) or not is_instance_valid(right_controller):
		return

	# Gravity and floor support for the XR player origin.
	hand_jump_cooldown = maxf(0.0, hand_jump_cooldown - delta)
	if xr_origin.global_position.y > floor_height or vertical_velocity > 0.0:
		vertical_velocity -= gravity_strength * delta
		xr_origin.global_position.y += vertical_velocity * delta
		if xr_origin.global_position.y <= floor_height:
			xr_origin.global_position.y = floor_height
			vertical_velocity = 0.0
	else:
		xr_origin.global_position.y = floor_height
		vertical_velocity = 0.0

	# Gorilla-style arm locomotion: push against nearby solid surfaces with either hand.
	if not hand_history_ready:
		previous_left_hand = left_controller.global_position
		previous_right_hand = right_controller.global_position
		hand_history_ready = true
	else:
		var left_now := left_controller.global_position
		var right_now := right_controller.global_position
		var left_hand_velocity := (left_now - previous_left_hand) / maxf(delta, 0.0001)
		var right_hand_velocity := (right_now - previous_right_hand) / maxf(delta, 0.0001)
		var downward_throw_speed := maxf(-left_hand_velocity.y, -right_hand_velocity.y)
		# A quick downward hand throw from the floor creates a stronger jump.
		var grounded := xr_origin.global_position.y <= floor_height + 0.025 and vertical_velocity <= 0.0
		if grounded and hand_jump_cooldown <= 0.0 and downward_throw_speed >= hand_jump_threshold:
			vertical_velocity = minf(jump_velocity + (downward_throw_speed - hand_jump_threshold) * 1.15, 8.5)
			hand_jump_cooldown = 0.35
		var left_push := _get_hand_push(left_controller, previous_left_hand, left_now)
		var right_push := _get_hand_push(right_controller, previous_right_hand, right_now)
		# Smooth the arm-push velocity to reduce jitter without making movement sluggish.
		var push_delta := (left_push + right_push) * arm_push_strength
		var target_velocity := Vector3.ZERO
		if delta > 0.0001:
			target_velocity = (push_delta / delta).limit_length(7.0)
		var response := locomotion_acceleration if target_velocity.length_squared() > 0.0001 else locomotion_braking
		locomotion_velocity = locomotion_velocity.move_toward(target_velocity, response * delta)
		xr_origin.global_position += locomotion_velocity * delta
		# Refresh after moving the rig so tracking-origin movement is not mistaken for hand motion.
		previous_left_hand = left_controller.global_position
		previous_right_hand = right_controller.global_position

	if grapple_active:
		var pull := grapple_target - xr_origin.global_position
		if pull.length() <= 1.25:
			grapple_active = false
		else:
			xr_origin.global_position += pull.normalized() * 8.0 * delta

func _get_hand_push(hand: XRController3D, previous_position: Vector3, current_position: Vector3) -> Vector3:
	# Sweep a virtual palm from its previous tracked position to its new one.
	# When it hits the floor or a wall, move the rig opposite the hand stroke
	# so the palm stays planted instead of passing through the surface.
	var hand_motion := current_position - previous_position
	if hand_motion.length() < 0.0005:
		return Vector3.ZERO

	var palm_shape := SphereShape3D.new()
	palm_shape.radius = 0.12
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = palm_shape
	query.transform = Transform3D(Basis.IDENTITY, previous_position)
	query.motion = hand_motion
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = false

	var space := get_world_3d().direct_space_state
	var sweep := space.cast_motion(query)
	var hit_surface := not sweep.is_empty() and sweep[0] < 0.999

	# Also detect a palm that is already resting against or slightly inside a surface.
	if not hit_surface:
		query.transform = Transform3D(Basis.IDENTITY, current_position)
		query.motion = Vector3.ZERO
		hit_surface = not space.intersect_shape(query, 4).is_empty()

	if not hit_surface:
		return Vector3.ZERO

	return -hand_motion

func _build_spawn_menu() -> void:
	spawn_menu = Node3D.new()
	spawn_menu.name = "SpawnMenu"
	spawn_menu.position = Vector3(0, -0.12, -1.15)
	xr_camera.add_child(spawn_menu)
	var panel := MeshInstance3D.new()
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(1.42, 1.18, 0.035)
	panel.mesh = panel_mesh
	var panel_mat := StandardMaterial3D.new()
	panel_mat.albedo_color = Color(0.055, 0.07, 0.10, 0.94)
	panel_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	panel.material_override = panel_mat
	spawn_menu.add_child(panel)
	var heading := Label3D.new()
	heading.text = "THGA LAB  |  SPAWN MENU"
	heading.position = Vector3(0, 0.48, -0.03)
	heading.font_size = 27
	heading.pixel_size = 0.0018
	heading.modulate = Color(1.0, 0.45, 0.12)
	spawn_menu.add_child(heading)
	_add_menu_button("CUBE\nPhysics box", Vector3(-0.46, 0.23, -0.07), "cube")
	_add_menu_button("BALL\nBouncy sphere", Vector3(0, 0.23, -0.07), "ball")
	_add_menu_button("TALL BOX\nTall physics prop", Vector3(0.46, 0.23, -0.07), "tall")
	_add_menu_button("DUMMY\nTraining target", Vector3(-0.46, -0.12, -0.07), "dummy")
	_add_menu_button("GRAPPLE\nToggle pull tool", Vector3(0, -0.12, -0.07), "grapple")
	_add_menu_button("BATON\nPractice prop", Vector3(0.46, -0.12, -0.07), "baton")
	var hint := Label3D.new()
	hint.text = "Point RIGHT hand at an item + press TRIGGER  |  B closes menu"
	hint.position = Vector3(0, -0.49, -0.04)
	hint.font_size = 13
	hint.pixel_size = 0.0018
	hint.modulate = Color(0.8, 0.85, 0.9)
	spawn_menu.add_child(hint)
	var spawn_status := Label3D.new()
	spawn_status.name = "SpawnStatus"
	spawn_status.text = "READY: 6 ITEMS"
	spawn_status.position = Vector3(0, -0.30, -0.04)
	spawn_status.font_size = 13
	spawn_status.pixel_size = 0.0018
	spawn_status.modulate = Color(0.35, 1.0, 0.55)
	spawn_menu.add_child(spawn_status)
	var grapple_status := Label3D.new()
	grapple_status.name = "GrappleStatus"
	grapple_status.text = "GRAPPLE: OFF"
	grapple_status.position = Vector3(0, -0.38, -0.04)
	grapple_status.font_size = 13
	grapple_status.pixel_size = 0.0018
	grapple_status.modulate = Color(1.0, 0.7, 0.25)
	spawn_menu.add_child(grapple_status)
	spawn_menu.visible = true

func _add_menu_button(label_text: String, pos: Vector3, spawn_type: String) -> void:
	var button := StaticBody3D.new()
	button.position = pos
	button.set_meta("spawn_type", spawn_type)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.40, 0.25, 0.055)
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.85, 0.20, 0.07)
	mesh_instance.material_override = material
	button.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.42, 0.27, 0.10)
	collision.shape = shape
	button.add_child(collision)
	var label := Label3D.new()
	label.text = label_text
	label.position = Vector3(0, 0, -0.04)
	label.font_size = 15
	label.pixel_size = 0.0018
	button.add_child(label)
	spawn_menu.add_child(button)

func _select_spawn_menu_item() -> void:
	var from := right_controller.global_position
	var to := from + (-right_controller.global_basis.z * 5.0)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var collider = hit.get("collider")
	if collider is Node and collider.has_meta("spawn_type"):
		var kind: String = collider.get_meta("spawn_type")
		var pos := xr_camera.global_position - xr_camera.global_basis.z * 1.0
		match kind:
			"cube":
				_spawn_prop(pos, Vector3(0.35, 0.35, 0.35), Color(1.0, 0.42, 0.10))
			"ball":
				_spawn_prop(pos, Vector3(0.38, 0.38, 0.38), Color(0.95, 0.12, 0.12), true)
			"tall":
				_spawn_prop(pos, Vector3(0.3, 0.65, 0.3), Color(0.95, 0.65, 0.12))
			"dummy":
				_spawn_dummy(pos)
			"grapple":
				grapple_enabled = not grapple_enabled
				var status_label := spawn_menu.get_node_or_null("GrappleStatus") as Label3D
				if status_label:
					status_label.text = "GRAPPLE: " + ("ON" if grapple_enabled else "OFF")
			"baton":
				_spawn_prop(pos, Vector3(0.12, 0.8, 0.12), Color(0.95, 0.48, 0.08))
		var status_label := spawn_menu.get_node_or_null("SpawnStatus") as Label3D
		if status_label:
			status_label.text = "SELECTED: " + kind.to_upper()


func _spawn_dummy(pos: Vector3) -> void:
	var dummy := StaticBody3D.new()
	dummy.name = "TrainingDummy"
	dummy.position = pos
	dummy.set_meta("training_dummy", true)
	dummy.set_meta("hits", 0)
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color(0.12, 0.55, 0.95)
	var torso := MeshInstance3D.new()
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.22
	torso_mesh.height = 0.9
	torso.mesh = torso_mesh
	torso.position = Vector3(0, 1.05, 0)
	torso.material_override = blue
	dummy.add_child(torso)
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.17
	head.mesh = head_mesh
	head.position = Vector3(0, 1.62, 0)
	head.material_override = blue
	dummy.add_child(head)
	for side in [-1.0, 1.0]:
		var arm := MeshInstance3D.new()
		var arm_mesh := CapsuleMesh.new()
		arm_mesh.radius = 0.09
		arm_mesh.height = 0.65
		arm.mesh = arm_mesh
		arm.position = Vector3(side * 0.31, 1.12, 0)
		arm.rotation.z = side * -0.35
		arm.material_override = blue
		dummy.add_child(arm)
		var leg := MeshInstance3D.new()
		var leg_mesh := CapsuleMesh.new()
		leg_mesh.radius = 0.11
		leg_mesh.height = 0.72
		leg.mesh = leg_mesh
		leg.position = Vector3(side * 0.13, 0.38, 0)
		leg.material_override = blue
		dummy.add_child(leg)
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.9
	collision.shape = capsule
	collision.position = Vector3(0, 0.95, 0)
	dummy.add_child(collision)
	var counter := Label3D.new()
	counter.name = "HitCounter"
	counter.text = "0 TAGS"
	counter.position = Vector3(0, 1.95, 0)
	counter.font_size = 22
	counter.pixel_size = 0.003
	counter.modulate = Color(1, 1, 1)
	dummy.add_child(counter)
	add_child(dummy)

func _fire_tagger() -> void:
	var from := right_controller.global_position
	var to := from + (-right_controller.global_basis.z * 18.0)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var point: Vector3 = hit.position
	var marker := MeshInstance3D.new()
	var marker_mesh := SphereMesh.new()
	marker_mesh.radius = 0.055
	marker_mesh.height = 0.11
	marker.mesh = marker_mesh
	var marker_mat := StandardMaterial3D.new()
	marker_mat.albedo_color = Color(0.15, 0.95, 1.0)
	marker_mat.emission_enabled = true
	marker_mat.emission = Color(0.1, 0.8, 1.0)
	marker.material_override = marker_mat
	marker.global_position = point
	add_child(marker)
	get_tree().create_timer(0.35).timeout.connect(marker.queue_free)
	var collider = hit.get("collider")
	if collider is Node and collider.has_meta("training_dummy"):
		var count := int(collider.get_meta("hits")) + 1
		collider.set_meta("hits", count)
		var counter := collider.get_node_or_null("HitCounter") as Label3D
		if counter:
			counter.text = str(count) + " TAGS"
		for child in collider.get_children():
			if child is MeshInstance3D and child.name != "HitCounter":
				var mat := StandardMaterial3D.new()
				mat.albedo_color = Color(0.12, 0.55, 0.95) if count % 2 == 0 else Color(0.95, 0.55, 0.12)
				child.material_override = mat

func _fire_grapple() -> void:
	var from := right_controller.global_position
	var to := from + (-right_controller.global_basis.z * 25.0)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		grapple_target = hit.position
		grapple_active = true

func _add_static_box(pos: Vector3, size: Vector3, tint: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	mesh_instance.material_override = material
	body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)
	add_child(body)

func _spawn_prop(pos: Vector3, size: Vector3, tint: Color, sphere: bool = false) -> void:
	var body := RigidBody3D.new()
	body.name = "SandboxProp"
	body.position = pos
	body.mass = 1.0
	body.continuous_cd = true
	var mesh_instance := MeshInstance3D.new()
	if sphere:
		var mesh := SphereMesh.new()
		mesh.radius = size.x * 0.5
		mesh.height = size.x
		mesh_instance.mesh = mesh
	else:
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.8
	mesh_instance.material_override = material
	body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	if sphere:
		var shape := SphereShape3D.new()
		shape.radius = size.x * 0.5
		collision.shape = shape
	else:
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
	body.add_child(collision)
	add_child(body)
	get_tree().create_timer(PROP_LIFETIME).timeout.connect(body.queue_free)

func _nearest_prop(items: Array[Node3D]) -> RigidBody3D:
	var nearest: RigidBody3D
	var best := INF
	for item in items:
		if is_instance_valid(item) and item is RigidBody3D:
			var distance := item.global_position.distance_to(left_controller.global_position)
			if distance < best:
				best = distance
				nearest = item
	return nearest

func _grab_from(items: Array[Node3D], controller: XRController3D) -> RigidBody3D:
	var nearest: RigidBody3D
	var best := INF
	for item in items:
		if is_instance_valid(item) and item is RigidBody3D:
			var distance := item.global_position.distance_to(controller.global_position)
			if distance < best:
				best = distance
				nearest = item
	if nearest and best <= 0.35:
		nearest.freeze = true
		nearest.reparent(controller, true)
		nearest.position = Vector3(0, 0, -0.22)
		return nearest
	return null

func _release(body: RigidBody3D, controller: XRController3D) -> void:
	if is_instance_valid(body):
		body.reparent(self, true)
		body.freeze = false
		body.linear_velocity = -controller.global_basis.z * 2.0

func _on_left_body_entered(body: Node3D) -> void:
	if body not in left_nearby: left_nearby.append(body)
func _on_left_body_exited(body: Node3D) -> void:
	left_nearby.erase(body)
func _on_right_body_entered(body: Node3D) -> void:
	if body not in right_nearby: right_nearby.append(body)
func _on_right_body_exited(body: Node3D) -> void:
	right_nearby.erase(body)

func _on_left_button_pressed(button: StringName) -> void:
	if button == &"ax_button" and xr_origin.global_position.y <= floor_height + 0.02:
		vertical_velocity = jump_velocity
		return
	if button == &"grip_click":
		left_held = _grab_from(left_nearby, left_controller)
	elif button == &"trigger_click":
		_spawn_prop(left_controller.global_position - left_controller.global_basis.z * 0.45, Vector3(0.35, 0.35, 0.35), Color(1.0, 0.45, 0.12))

func _on_left_button_released(button: StringName) -> void:
	if button == &"grip_click":
		_release(left_held, left_controller)
		left_held = null

func _on_right_button_pressed(button: StringName) -> void:
	if button == &"by_button":
		spawn_menu.visible = not spawn_menu.visible
	elif button == &"grip_click":
		right_held = _grab_from(right_nearby, right_controller)
	elif button == &"trigger_click":
		if spawn_menu.visible:
			_select_spawn_menu_item()
		elif grapple_enabled:
			_fire_grapple()
		else:
			_fire_tagger()
	elif button == &"ax_button":
		_spawn_prop(right_controller.global_position - right_controller.global_basis.z * 0.45, Vector3(0.3, 0.5, 0.3), Color(0.95, 0.65, 0.12))

func _on_right_button_released(button: StringName) -> void:
	if button == &"grip_click":
		_release(right_held, right_controller)
		right_held = null
