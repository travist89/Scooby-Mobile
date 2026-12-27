class_name RallyVehicle
extends RigidBody3D

enum VehicleArchetype {
	BOREALIS_AWD,
	MINAMI_FWD,
	SUTTER_RWD,
}

signal preset_changed(tire_name: String, diff_name: String, lift_active: bool)

@export var player_vitals: PlayerVitals

@onready var part_assembly: PartAssembly = $PartAssembly
@onready var engine_sim: EngineSim = $EngineSim
@onready var drivetrain: DrivetrainController = $DrivetrainController
@onready var wheel_fl: WheelController = $WheelFL
@onready var wheel_fr: WheelController = $WheelFR
@onready var wheel_rl: WheelController = $WheelRL
@onready var wheel_rr: WheelController = $WheelRR
@onready var visual_body: Node3D = $VisualBody
@onready var body_mesh: MeshInstance3D = $VisualBody/BodyMesh
@onready var cabin_mesh: MeshInstance3D = $VisualBody/CabinMesh
@onready var hood_scoop: MeshInstance3D = $VisualBody/HoodScoop
@onready var rear_wing: MeshInstance3D = $VisualBody/RearWing
@onready var brake_light_l: MeshInstance3D = $VisualBody/BrakeLightL
@onready var brake_light_r: MeshInstance3D = $VisualBody/BrakeLightR
@onready var debug_mesh_instance: MeshInstance3D = $DebugOverlay3D

var wheels: Array[WheelController] = []
var tire_presets: Array[CarPartResource] = []
var strut_presets: Array[CarPartResource] = []

var archetype_idx: int = VehicleArchetype.BOREALIS_AWD
var tire_preset_idx: int = 1 # Sierra M+S All-Season default
var diff_preset_idx: int = 1 # Mid tier (Viscous) default
var is_lifted: bool = false
var is_player_driving: bool = true
var show_debug_vectors: bool = false

# Live inputs
var throttle_input: float = 0.0
var brake_input: float = 0.0
var steer_input: float = 0.0
var handbrake_input: bool = false
var _smoothed_steer: float = 0.0
var _spawn_transform: Transform3D
var _bac_wobble_time: float = 0.0

var _debug_mesh: ImmediateMesh
var _debug_mat: StandardMaterial3D
var _brake_mat: StandardMaterial3D
var _body_mat: StandardMaterial3D

# Override inputs for headless tests
var external_control: bool = false
var ext_throttle: float = 0.0
var ext_brake: float = 0.0
var ext_steer: float = 0.0
var ext_handbrake: bool = false


func _ready() -> void:
	_spawn_transform = global_transform
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	linear_damp = 0.05
	angular_damp = 0.12
	collision_layer = 2 # Layer 2: VehicleChassis
	collision_mask = 1 | 4 # WorldRoad | FluidVolume

	wheels = [wheel_fl, wheel_fr, wheel_rl, wheel_rr]
	tire_presets = PartCatalog.get_tire_presets()
	strut_presets = PartCatalog.get_strut_presets()

	if body_mesh != null:
		_body_mat = StandardMaterial3D.new()
		_body_mat.metallic = 0.35
		_body_mat.roughness = 0.30
		body_mesh.material_override = _body_mat
		if hood_scoop != null:
			hood_scoop.material_override = _body_mat
		if rear_wing != null:
			rear_wing.material_override = _body_mat

	if brake_light_l != null:
		_brake_mat = StandardMaterial3D.new()
		_brake_mat.albedo_color = Color(0.45, 0.06, 0.05, 1.0)
		_brake_mat.emission_enabled = true
		_brake_mat.emission = Color(1.0, 0.15, 0.08, 1.0)
		_brake_mat.emission_energy_multiplier = 0.25
		brake_light_l.material_override = _brake_mat
		if brake_light_r != null:
			brake_light_r.material_override = _brake_mat

	if debug_mesh_instance != null:
		_debug_mesh = ImmediateMesh.new()
		_debug_mat = StandardMaterial3D.new()
		_debug_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_debug_mat.vertex_color_use_as_albedo = true
		_debug_mat.no_depth_test = true
		debug_mesh_instance.mesh = _debug_mesh
		debug_mesh_instance.material_override = _debug_mat
		debug_mesh_instance.top_level = true

	part_assembly.parts_changed.connect(_on_parts_changed)
	_apply_archetype_chassis()
	apply_active_specs()


func get_archetype_label() -> String:
	match archetype_idx:
		VehicleArchetype.MINAMI_FWD:
			return "Minami Compact '96 (FWD)"
		VehicleArchetype.SUTTER_RWD:
			return "Sutter Hauler '94 (RWD)"
		_:
			return "Hoshino Borealis '99 (AWD)"


func get_drive_layout() -> int:
	var d_spec: DrivetrainSpecResource = part_assembly.get_active_drivetrain()
	if d_spec != null:
		return int(d_spec.drive_layout)
	return DrivetrainSpecResource.DriveLayout.AWD


func _apply_archetype_chassis() -> void:
	match archetype_idx:
		VehicleArchetype.MINAMI_FWD:
			mass = 1060.0
			# Front-heavy compact hatch (~63/37 weight distribution)
			center_of_mass = Vector3(0.0, -0.06, -0.44)
			if _body_mat != null:
				_body_mat.albedo_color = Color(0.76, 0.14, 0.14, 1.0)
			if hood_scoop != null:
				hood_scoop.visible = false
			if rear_wing != null:
				rear_wing.visible = false
			if cabin_mesh != null:
				cabin_mesh.position = Vector3(0.0, 0.84, 0.42)
				cabin_mesh.scale = Vector3(0.96, 1.0, 1.05)
			if body_mesh != null:
				body_mesh.scale = Vector3(0.96, 0.96, 0.88)
		VehicleArchetype.SUTTER_RWD:
			mass = 1660.0
			# Taller foothills pickup with light empty rear bed
			center_of_mass = Vector3(0.0, 0.06, -0.38)
			if _body_mat != null:
				_body_mat.albedo_color = Color(0.15, 0.34, 0.21, 1.0)
			if hood_scoop != null:
				hood_scoop.visible = false
			if rear_wing != null:
				rear_wing.visible = false
			if cabin_mesh != null:
				cabin_mesh.position = Vector3(0.0, 0.96, -0.32)
				cabin_mesh.scale = Vector3(1.04, 1.12, 0.68)
			if body_mesh != null:
				body_mesh.scale = Vector3(1.06, 1.08, 1.08)
		_:
			mass = 1340.0
			# Low flat-4 center of mass, rally sedan balance
			center_of_mass = Vector3(0.0, -0.18, -0.12)
			if _body_mat != null:
				_body_mat.albedo_color = Color(0.08, 0.24, 0.56, 1.0)
			if hood_scoop != null:
				hood_scoop.visible = true
			if rear_wing != null:
				rear_wing.visible = true
			if cabin_mesh != null:
				cabin_mesh.position = Vector3(0.0, 0.84, 0.18)
				cabin_mesh.scale = Vector3(1.0, 1.0, 1.0)
			if body_mesh != null:
				body_mesh.scale = Vector3(1.0, 1.0, 1.0)


func set_vehicle_archetype(idx: int) -> void:
	archetype_idx = clampi(idx, 0, 2)
	is_lifted = (archetype_idx == VehicleArchetype.SUTTER_RWD)
	diff_preset_idx = 2 if archetype_idx != VehicleArchetype.BOREALIS_AWD else 1
	_apply_archetype_chassis()
	part_assembly.load_archetype_build(archetype_idx)
	apply_active_specs()


func apply_active_specs() -> void:
	var t_spec: TireCompoundResource = part_assembly.get_active_tire()
	var s_spec: SuspensionSpecResource = part_assembly.get_active_suspension()
	var d_spec: DrivetrainSpecResource = part_assembly.get_active_drivetrain()
	var e_spec: EngineSpecResource = part_assembly.get_active_engine()

	for w in wheels:
		if w != null:
			w.apply_part_specs(t_spec, s_spec)

	if engine_sim != null:
		engine_sim.engine_spec = e_spec
		if d_spec != null:
			engine_sim.use_six_speed = (d_spec.diff_type == DrivetrainSpecResource.DiffType.ACTIVE_CENTER_LOCK)
			engine_sim.final_drive = maxf(d_spec.front_final_drive, d_spec.rear_final_drive)

	var t_name: String = t_spec.display_name if t_spec != null else "Unknown"
	var d_part: CarPartResource = part_assembly.get_part(CarPartResource.PartSlot.TRANSMISSION)
	var d_name: String = d_part.display_name if d_part != null else "Unknown"
	preset_changed.emit(t_name, d_name, is_lifted)


func _on_parts_changed(_validation: Dictionary) -> void:
	apply_active_specs()


func set_tire_preset(idx: int) -> void:
	if idx < 0 or idx >= tire_presets.size():
		return
	tire_preset_idx = idx
	part_assembly.swap_part(tire_presets[idx])


func set_diff_preset(idx: int) -> void:
	diff_preset_idx = clampi(idx, 0, 2)
	var layout: int = get_drive_layout()
	var trans_part: CarPartResource = PartCatalog.make_trans_for_layout(layout, diff_preset_idx)
	part_assembly.swap_part(trans_part, true)


func toggle_lift_struts() -> void:
	is_lifted = not is_lifted
	var strut_part: CarPartResource = strut_presets[1] if is_lifted else strut_presets[0]
	part_assembly.swap_part(strut_part)


func set_player_driving(driving: bool) -> void:
	is_player_driving = driving
	if not driving:
		throttle_input = 0.0
		brake_input = 0.25
		steer_input = 0.0
		handbrake_input = true


func reset_to_start(target_transform: Transform3D = Transform3D()) -> void:
	var tf: Transform3D = _spawn_transform if target_transform == Transform3D() else target_transform
	global_transform = tf
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, tf)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_smoothed_steer = 0.0
	if engine_sim != null:
		engine_sim.reset()
	for w in wheels:
		if w != null:
			w.reset_state()


func flip_upright() -> void:
	var yaw: float = global_rotation.y
	global_position += Vector3.UP * 1.15
	global_rotation = Vector3(0.0, yaw, 0.0)
	linear_velocity *= 0.2
	angular_velocity = Vector3.ZERO


func get_speed_mps() -> float:
	return linear_velocity.length()


func get_forward_speed_mps() -> float:
	return linear_velocity.dot(-global_basis.z)


func get_primary_surface_name() -> String:
	for w in wheels:
		if w != null and w.is_grounded:
			return w.current_surface_name
	return "Airborne"


func get_max_hydroplane() -> float:
	var m: float = 0.0
	for w in wheels:
		if w != null:
			m = maxf(m, w.hydroplane_factor)
	return m


func _physics_process(dt: float) -> void:
	_read_inputs(dt)

	# 1. Anti-roll bars couple left/right wheel compression
	var susp: SuspensionSpecResource = part_assembly.get_active_suspension()
	var arb_k: float = susp.anti_roll_stiffness if susp != null else 11000.0
	var arb_f: float = (wheel_fl.compression - wheel_fr.compression) * arb_k
	wheel_fl.arb_force = arb_f
	wheel_fr.arb_force = -arb_f
	var arb_r: float = (wheel_rl.compression - wheel_rr.compression) * arb_k * 0.92
	wheel_rl.arb_force = arb_r
	wheel_rr.arb_force = -arb_r

	# 2. Compute speed-sensitive steering + rally countersteer assist + FWD torque steer
	var fwd_speed: float = get_forward_speed_mps()
	var speed_abs: float = absf(fwd_speed)
	var max_steer_rad: float = lerpf(deg_to_rad(34.0), deg_to_rad(14.5), clampf(speed_abs / 36.0, 0.0, 1.0))

	var bac_steer_offset: float = 0.0
	var bac_smooth_penalty: float = 1.0
	if player_vitals != null and player_vitals.bac > 0.025 and is_player_driving:
		_bac_wobble_time += dt * 1.4
		var drunk_t: float = clampf((player_vitals.bac - 0.025) / 0.14, 0.0, 1.0)
		bac_steer_offset = sin(_bac_wobble_time) * 0.14 * drunk_t + sin(_bac_wobble_time * 2.3) * 0.06 * drunk_t
		bac_smooth_penalty = lerpf(1.0, 0.48, drunk_t)

	var target_steer: float = clampf(steer_input + bac_steer_offset + drivetrain.torque_steer_nudge, -1.0, 1.0)
	_smoothed_steer = lerpf(_smoothed_steer, target_steer, minf(1.0, dt * 8.5 * bac_smooth_penalty))

	var final_steer_rad: float = _smoothed_steer * max_steer_rad

	if fwd_speed > 4.0 and not external_control:
		var vel_local: Vector3 = global_basis.inverse() * linear_velocity
		var slide_angle: float = atan2(-vel_local.x, maxf(-vel_local.z, 2.0))
		if absf(slide_angle) > deg_to_rad(6.0) and absf(steer_input) < 0.25:
			final_steer_rad += clampf(-slide_angle * 0.28, -deg_to_rad(14.0), deg_to_rad(14.0))

	wheel_fl.steer_angle_rad = final_steer_rad
	wheel_fr.steer_angle_rad = final_steer_rad
	wheel_rl.steer_angle_rad = 0.0
	wheel_rr.steer_angle_rad = 0.0

	# 3. Step suspension & surface queries
	for w in wheels:
		w.step_suspension(self, dt)

	# 4. Brakes (front biased slightly for crisp trail-braking)
	var foot_brake: float = brake_input
	if engine_sim.current_gear == -1 and brake_input > 0.1 and fwd_speed < 0.5:
		foot_brake = 0.0
	wheel_fl.brake_torque_nm = foot_brake * WheelController.MAX_BRAKE_TORQUE_NM * 1.15
	wheel_fr.brake_torque_nm = foot_brake * WheelController.MAX_BRAKE_TORQUE_NM * 1.15
	wheel_rl.brake_torque_nm = foot_brake * WheelController.MAX_BRAKE_TORQUE_NM * 0.78
	wheel_rr.brake_torque_nm = foot_brake * WheelController.MAX_BRAKE_TORQUE_NM * 0.78
	for w in wheels:
		w.handbrake_active = handbrake_input

	# 5. Engine & Differential Torque Distribution (average omega over DRIVEN wheels only!)
	var d_spec: DrivetrainSpecResource = part_assembly.get_active_drivetrain()
	var layout: int = int(d_spec.drive_layout) if d_spec != null else DrivetrainSpecResource.DriveLayout.AWD
	var avg_omega: float = 0.0
	if layout == DrivetrainSpecResource.DriveLayout.FWD:
		avg_omega = 0.5 * (wheel_fl.omega + wheel_fr.omega)
	elif layout == DrivetrainSpecResource.DriveLayout.RWD:
		avg_omega = 0.5 * (wheel_rl.omega + wheel_rr.omega)
	else:
		avg_omega = 0.25 * (wheel_fl.omega + wheel_fr.omega + wheel_rl.omega + wheel_rr.omega)

	var total_torque: float = engine_sim.compute_torque(throttle_input, brake_input, avg_omega, fwd_speed, dt)
	drivetrain.distribute_torque(total_torque, d_spec, handbrake_input, wheel_fl, wheel_fr, wheel_rl, wheel_rr)

	# 6. Apply tire & fluid forces
	for w in wheels:
		w.step_tire_forces(self, dt)

	# 7. Aerodynamic drag + subtle downforce
	var v_sq: float = linear_velocity.length_squared()
	if v_sq > 0.2:
		var aero_drag: Vector3 = -linear_velocity.normalized() * (0.44 * v_sq)
		apply_central_force(aero_drag)
		apply_central_force(-global_basis.y * (0.18 * v_sq))

	# 8. Visual polish
	if _brake_mat != null:
		_brake_mat.emission_energy_multiplier = 3.2 if (brake_input > 0.1 or handbrake_input) else 0.25
	_update_debug_vectors()


func _read_inputs(dt: float) -> void:
	if external_control:
		throttle_input = ext_throttle
		brake_input = ext_brake
		steer_input = ext_steer
		handbrake_input = ext_handbrake
		return

	if not is_player_driving:
		throttle_input = 0.0
		brake_input = 0.25
		steer_input = 0.0
		handbrake_input = true
		return

	throttle_input = Input.get_action_strength("throttle")
	brake_input = Input.get_action_strength("brake")
	steer_input = Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
	handbrake_input = Input.is_action_pressed("handbrake")

	if Input.is_action_pressed("center_lock_up"):
		drivetrain.active_lock_auto = false
		drivetrain.active_lock_manual = clampf(drivetrain.active_lock_manual + dt * 0.85, 0.0, 1.0)
	elif Input.is_action_pressed("center_lock_down"):
		drivetrain.active_lock_auto = false
		drivetrain.active_lock_manual = clampf(drivetrain.active_lock_manual - dt * 0.85, 0.0, 1.0)


func _update_debug_vectors() -> void:
	if _debug_mesh == null:
		return
	_debug_mesh.clear_surfaces()
	if not show_debug_vectors:
		return

	_debug_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for w in wheels:
		if w == null or not w.is_grounded:
			continue
		var p0: Vector3 = w.contact_point_world + Vector3.UP * 0.05
		_debug_mesh.surface_set_color(Color(0.2, 0.95, 0.35))
		_debug_mesh.surface_add_vertex(p0)
		_debug_mesh.surface_add_vertex(p0 + w.last_normal_force_world * 0.00025)
		_debug_mesh.surface_set_color(Color(0.2, 0.8, 1.0))
		_debug_mesh.surface_add_vertex(p0)
		_debug_mesh.surface_add_vertex(p0 + w.last_lat_force_world * 0.00035)
		var c_long: Color = Color(1.0, 0.2, 0.2) if w.hydroplane_factor > 0.15 else Color(1.0, 0.72, 0.15)
		_debug_mesh.surface_set_color(c_long)
		_debug_mesh.surface_add_vertex(p0)
		_debug_mesh.surface_add_vertex(p0 + w.last_long_force_world * 0.00035)
	_debug_mesh.surface_end()
