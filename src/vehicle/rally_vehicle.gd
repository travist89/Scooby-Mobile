class_name RallyVehicle
extends RigidBody3D

enum VehicleArchetype {
	BOREALIS_AWD,
	MINAMI_FWD,
	SUTTER_RWD,
}

signal preset_changed(tire_name: String, diff_name: String, lift_active: bool)
signal prototype_changed(proto_idx: int, proto: VehiclePrototypeResource)

@export var player_vitals: PlayerVitals

@onready var part_assembly: PartAssembly = $PartAssembly
@onready var engine_sim: EngineSim = $EngineSim
@onready var drivetrain: DrivetrainController = $DrivetrainController
@onready var wheel_fl: WheelController = $WheelFL
@onready var wheel_fr: WheelController = $WheelFR
@onready var wheel_rl: WheelController = $WheelRL
@onready var wheel_rr: WheelController = $WheelRR
@onready var visual_body: Node3D = $VisualBody
@onready var debug_mesh_instance: MeshInstance3D = $DebugOverlay3D
@onready var audio_controller: VehicleAudioController = $VehicleAudioController

var brake_light_l: MeshInstance3D
var brake_light_r: MeshInstance3D

var wheels: Array[WheelController] = []
var tire_presets: Array[CarPartResource] = []
var strut_presets: Array[CarPartResource] = []
var prototypes: Array[VehiclePrototypeResource] = []

var active_prototype_idx: int = VehicleRegistry.DEFAULT_INDEX
var active_prototype: VehiclePrototypeResource
var archetype_idx: int = VehicleArchetype.BOREALIS_AWD
var tire_preset_idx: int = 1
var diff_preset_idx: int = 1
var is_lifted: bool = false
var is_player_driving: bool = true
var show_debug_vectors: bool = false

# Tunable physics params driven by active VehiclePrototypeResource
var _max_steer_low_deg: float = 34.0
var _max_steer_high_deg: float = 14.5
var _aero_drag_coeff: float = 0.44
var _countersteer_assist: float = 0.28
var _base_engine_spec: EngineSpecResource
var _base_drivetrain_spec: DrivetrainSpecResource
var _base_suspension_spec: SuspensionSpecResource
var _use_proto_drivetrain: bool = false
var _use_proto_suspension: bool = false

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
	angular_damp = 0.18
	collision_layer = 2 # Layer 2: VehicleChassis
	collision_mask = 1 | 4 # WorldRoad | FluidVolume

	wheels = [wheel_fl, wheel_fr, wheel_rl, wheel_rr]
	tire_presets = PartCatalog.get_tire_presets()
	strut_presets = PartCatalog.get_strut_presets()
	prototypes = VehicleRegistry.get_all()

	_brake_mat = StandardMaterial3D.new()
	_brake_mat.albedo_color = Color(0.45, 0.06, 0.05, 1.0)
	_brake_mat.emission_enabled = true
	_brake_mat.emission = Color(1.0, 0.15, 0.08, 1.0)
	_brake_mat.emission_energy_multiplier = 0.25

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
	if not prototypes.is_empty():
		load_prototype(VehicleRegistry.DEFAULT_INDEX)
	else:
		apply_active_specs()
	if audio_controller != null:
		audio_controller.set_vehicle(self)


func load_prototype(idx: int, keep_tire: bool = false) -> void:
	if prototypes.is_empty():
		return
	active_prototype_idx = posmod(idx, prototypes.size())
	var proto: VehiclePrototypeResource = prototypes[active_prototype_idx]
	active_prototype = proto

	# Update quick archetype index for compatibility
	if proto.id == &"fwd_compact_hatch" or proto.id == &"fwd_hot_hatch":
		archetype_idx = VehicleArchetype.MINAMI_FWD
	elif proto.id == &"rwd_pickup_truck" or proto.id == &"rwd_drift_coupe" or proto.id == &"rwd_muscle_sedan":
		archetype_idx = VehicleArchetype.SUTTER_RWD
	else:
		archetype_idx = VehicleArchetype.BOREALIS_AWD

	mass = maxf(proto.mass_kg, 400.0)
	center_of_mass = proto.center_of_mass
	_max_steer_low_deg = proto.max_steer_low_deg
	_max_steer_high_deg = proto.max_steer_high_deg
	_aero_drag_coeff = proto.aero_drag_coeff
	_countersteer_assist = proto.countersteer_assist

	# Reposition wheel corners to match prototype wheelbase & track
	if wheel_fl != null:
		wheel_fl.position = Vector3(-proto.track_half_x, proto.wheel_mount_y, -proto.wheelbase_half_z)
	if wheel_fr != null:
		wheel_fr.position = Vector3(proto.track_half_x, proto.wheel_mount_y, -proto.wheelbase_half_z)
	if wheel_rl != null:
		wheel_rl.position = Vector3(-proto.track_half_x, proto.wheel_mount_y, proto.wheelbase_half_z)
	if wheel_rr != null:
		wheel_rr.position = Vector3(proto.track_half_x, proto.wheel_mount_y, proto.wheelbase_half_z)

	_base_engine_spec = proto.engine_spec
	_base_drivetrain_spec = proto.drivetrain_spec
	_base_suspension_spec = proto.suspension_spec
	_use_proto_drivetrain = true
	_use_proto_suspension = true

	# Sync default diff preset indicator
	if proto.drivetrain_spec != null:
		var dt_val: int = int(proto.drivetrain_spec.diff_type)
		if dt_val == DrivetrainSpecResource.DiffType.OPEN:
			diff_preset_idx = 0
		elif dt_val == DrivetrainSpecResource.DiffType.VISCOUS or dt_val == DrivetrainSpecResource.DiffType.ON_DEMAND_AWD:
			diff_preset_idx = 1
		else:
			diff_preset_idx = 2
	is_lifted = (proto.suspension_spec != null and proto.suspension_spec.ride_height_delta_mm >= 35.0)

	# Keep PartAssembly synced for the Wrenching Inspector
	part_assembly.load_archetype_build(archetype_idx)
	if not keep_tire and proto.default_tire_idx >= 0 and proto.default_tire_idx < tire_presets.size():
		tire_preset_idx = proto.default_tire_idx
		part_assembly.swap_part(tire_presets[tire_preset_idx])

	_swap_visual_body(proto.body_scene_path)
	apply_active_specs()
	prototype_changed.emit(active_prototype_idx, proto)


func cycle_prototype(step: int) -> void:
	load_prototype(active_prototype_idx + step)


func _swap_visual_body(scene_path: String) -> void:
	if visual_body == null or scene_path.is_empty():
		return
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return
	for child in visual_body.get_children():
		visual_body.remove_child(child)
		child.queue_free()
	var body_inst: Node = packed.instantiate()
	visual_body.add_child(body_inst)
	brake_light_l = body_inst.find_child("BrakeLightL", true, false) as MeshInstance3D
	brake_light_r = body_inst.find_child("BrakeLightR", true, false) as MeshInstance3D
	if brake_light_l != null:
		brake_light_l.material_override = _brake_mat
	if brake_light_r != null:
		brake_light_r.material_override = _brake_mat


func get_archetype_label() -> String:
	if active_prototype != null:
		return "%s (%s)" % [active_prototype.display_name, active_prototype.category_tag]
	return "Hoshino Borealis Turbo '02"


func get_drive_layout() -> int:
	var d_spec: DrivetrainSpecResource = _get_active_drivetrain_spec()
	if d_spec != null:
		return int(d_spec.drive_layout)
	return DrivetrainSpecResource.DriveLayout.AWD


func _get_active_engine_spec() -> EngineSpecResource:
	if _base_engine_spec != null:
		return _base_engine_spec
	return part_assembly.get_active_engine()


func _get_active_drivetrain_spec() -> DrivetrainSpecResource:
	if _use_proto_drivetrain and _base_drivetrain_spec != null:
		return _base_drivetrain_spec
	return part_assembly.get_active_drivetrain()


func _get_active_suspension_spec() -> SuspensionSpecResource:
	if _use_proto_suspension and _base_suspension_spec != null:
		return _base_suspension_spec
	return part_assembly.get_active_suspension()


func set_vehicle_archetype(idx: int) -> void:
	# Quick hotkey mapping: 0 = AWD Rally, 1 = FWD Hatch, 2 = RWD Pickup
	match idx:
		VehicleArchetype.MINAMI_FWD:
			load_prototype(0) # fwd_compact_hatch
		VehicleArchetype.SUTTER_RWD:
			load_prototype(4) # rwd_pickup_truck
		_:
			load_prototype(7) # awd_viscous_rally


func apply_active_specs() -> void:
	var t_spec: TireCompoundResource = part_assembly.get_active_tire()
	var s_spec: SuspensionSpecResource = _get_active_suspension_spec()
	var d_spec: DrivetrainSpecResource = _get_active_drivetrain_spec()
	var e_spec: EngineSpecResource = _get_active_engine_spec()

	for w in wheels:
		if w != null:
			w.apply_part_specs(t_spec, s_spec)

	if engine_sim != null:
		engine_sim.engine_spec = e_spec
		if d_spec != null:
			engine_sim.use_six_speed = (d_spec.diff_type == DrivetrainSpecResource.DiffType.ACTIVE_CENTER_LOCK)
			engine_sim.final_drive = maxf(d_spec.front_final_drive, d_spec.rear_final_drive)

	var t_name: String = t_spec.display_name if t_spec != null else "Unknown"
	var d_name: String = active_prototype.category_tag if (active_prototype != null and _use_proto_drivetrain) else "Custom"
	if not _use_proto_drivetrain:
		var d_part: CarPartResource = part_assembly.get_part(CarPartResource.PartSlot.TRANSMISSION)
		if d_part != null:
			d_name = d_part.display_name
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
	_use_proto_drivetrain = false
	var layout: int = get_drive_layout()
	var trans_part: CarPartResource = PartCatalog.make_trans_for_layout(layout, diff_preset_idx)
	part_assembly.swap_part(trans_part, true)


func toggle_lift_struts() -> void:
	is_lifted = not is_lifted
	_use_proto_suspension = false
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
	var susp: SuspensionSpecResource = _get_active_suspension_spec()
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
	var max_steer_rad: float = lerpf(deg_to_rad(_max_steer_low_deg), deg_to_rad(_max_steer_high_deg), clampf(speed_abs / 36.0, 0.0, 1.0))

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
		# Smooth progressive countersteer assist starting at 14 deg so slides stay catchable and planted
		if absf(slide_angle) > deg_to_rad(14.0) and absf(steer_input) < 0.25:
			final_steer_rad += clampf(-slide_angle * 0.22, -deg_to_rad(14.0), deg_to_rad(14.0))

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
	var d_spec: DrivetrainSpecResource = _get_active_drivetrain_spec()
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
		var aero_drag: Vector3 = -linear_velocity.normalized() * (_aero_drag_coeff * v_sq)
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
