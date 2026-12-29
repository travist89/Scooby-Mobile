class_name WheelController
extends Node3D

@export var wheel_label: String = "FL"
@export var is_front: bool = true
@export var is_left: bool = true
@export var is_steerable: bool = false

const WHEEL_INERTIA: float = 1.35
const CAST_RADIUS: float = 0.22
const MAX_BRAKE_TORQUE_NM: float = 1450.0
const HANDBRAKE_TORQUE_NM: float = 2400.0

@onready var suspension_cast: ShapeCast3D = $SuspensionCast
@onready var depth_probe: Area3D = $DepthProbe
@onready var wheel_visual: Node3D = $WheelVisual
@onready var stripe_mesh: MeshInstance3D = $WheelVisual/SidewallStripe

var tire_spec: TireCompoundResource
var suspension_spec: SuspensionSpecResource
var default_surface: SurfaceMaterialResource

var compression: float = 0.0
var prev_compression: float = 0.0
var spring_len: float = 0.40
var steer_angle_rad: float = 0.0
var omega: float = 0.0
var spin_angle: float = 0.0
var arb_force: float = 0.0

# Inputs set by DrivetrainController / SubieVehicle
var applied_drive_torque: float = 0.0
var brake_torque_nm: float = 0.0
var handbrake_active: bool = false

# Live telemetry
var is_grounded: bool = false
var normal_load: float = 0.0
var effective_normal_load: float = 0.0
var traction_torque_cap: float = 80.0
var slip_ratio: float = 0.0
var slip_angle_deg: float = 0.0
var hydroplane_factor: float = 0.0
var current_fluid_depth_m: float = 0.0
var current_surface_name: String = "Air"
var current_surface_type: int = SurfaceMaterialResource.SurfaceType.DRY_ASPHALT
var current_mu_eff: float = 0.0
var contact_point_world: Vector3 = Vector3.ZERO
var last_force_world: Vector3 = Vector3.ZERO
var last_normal_force_world: Vector3 = Vector3.ZERO
var last_lat_force_world: Vector3 = Vector3.ZERO
var last_long_force_world: Vector3 = Vector3.ZERO
var current_v_long: float = 0.0
var current_v_lat: float = 0.0

var _stripe_mat: StandardMaterial3D


func _ready() -> void:
	default_surface = load(PartCatalog.SURFACE_DRY) as SurfaceMaterialResource
	if suspension_cast != null:
		var sphere := SphereShape3D.new()
		sphere.radius = CAST_RADIUS
		suspension_cast.shape = sphere
		suspension_cast.collision_mask = 1 # Layer 1: WorldRoad
		suspension_cast.exclude_parent = false
		suspension_cast.max_results = 4
	if depth_probe != null:
		depth_probe.collision_mask = 4 # Layer 3: FluidVolume
		depth_probe.monitoring = true
	if stripe_mesh != null:
		_stripe_mat = StandardMaterial3D.new()
		_stripe_mat.albedo_color = Color(0.26, 0.62, 0.96, 1.0)
		_stripe_mat.roughness = 0.45
		stripe_mesh.material_override = _stripe_mat


func apply_part_specs(t_spec: TireCompoundResource, s_spec: SuspensionSpecResource) -> void:
	tire_spec = t_spec
	suspension_spec = s_spec
	if tire_spec != null and _stripe_mat != null:
		_stripe_mat.albedo_color = tire_spec.sidewall_color
	if suspension_spec != null and suspension_cast != null:
		suspension_cast.target_position = Vector3(0.0, -(suspension_spec.rest_length_m + 0.16), 0.0)


func reset_state() -> void:
	compression = 0.0
	prev_compression = 0.0
	spring_len = suspension_spec.rest_length_m if suspension_spec != null else 0.40
	omega = 0.0
	steer_angle_rad = 0.0
	applied_drive_torque = 0.0
	brake_torque_nm = 0.0
	handbrake_active = false
	hydroplane_factor = 0.0
	slip_ratio = 0.0
	slip_angle_deg = 0.0
	normal_load = 0.0
	last_force_world = Vector3.ZERO


func get_active_surface_and_depth(hit_collider: Object) -> Dictionary:
	var surface: SurfaceMaterialResource = default_surface
	var depth_m: float = 0.0

	if hit_collider != null and hit_collider.has_meta("surface_material"):
		var meta_surf = hit_collider.get_meta("surface_material")
		if meta_surf is SurfaceMaterialResource:
			surface = meta_surf as SurfaceMaterialResource
			depth_m = maxf(depth_m, surface.fluid_depth_m)

	# Fluid volume Areas (standing water puddle, slush berm, mud bog) override surface feel
	if depth_probe != null:
		var best_depth: float = depth_m
		var areas: Array[Area3D] = depth_probe.get_overlapping_areas()
		for area in areas:
			if area == null:
				continue
			if area.has_meta("surface_material"):
				var area_surf = area.get_meta("surface_material")
				if area_surf is SurfaceMaterialResource:
					var s := area_surf as SurfaceMaterialResource
					var d: float = float(area.get_meta("fluid_depth_m", s.fluid_depth_m))
					if d >= best_depth:
						best_depth = d
						surface = s
		depth_m = best_depth

	return {"surface": surface, "depth_m": depth_m}


func step_suspension(vehicle: RigidBody3D, dt: float) -> void:
	if suspension_spec == null:
		suspension_spec = SuspensionSpecResource.new()
	if tire_spec == null:
		tire_spec = TireCompoundResource.new()

	var rest_len: float = suspension_spec.rest_length_m
	var max_travel: float = suspension_spec.max_travel_m
	suspension_cast.target_position = Vector3(0.0, -(rest_len + 0.12), 0.0)
	suspension_cast.force_shapecast_update()

	prev_compression = compression
	last_normal_force_world = Vector3.ZERO
	last_lat_force_world = Vector3.ZERO
	last_long_force_world = Vector3.ZERO
	last_force_world = Vector3.ZERO

	if not suspension_cast.is_colliding():
		is_grounded = false
		compression = lerpf(compression, 0.0, minf(1.0, dt * 10.0))
		spring_len = rest_len
		normal_load = 0.0
		effective_normal_load = 0.0
		hydroplane_factor = 0.0
		current_fluid_depth_m = 0.0
		current_surface_name = "Air"
		current_mu_eff = 0.0
		traction_torque_cap = 25.0
		if depth_probe != null:
			depth_probe.global_position = global_position - global_basis.y * (rest_len + tire_spec.radius_m * 0.65)
		update_visual(dt)
		return

	# Use closest hit
	var hit_idx: int = 0
	var closest_frac: float = suspension_cast.get_closest_collision_safe_fraction()
	var total_cast_dist: float = rest_len + 0.12
	var center_dist: float = closest_frac * total_cast_dist
	# Sphere bottom is center_dist + CAST_RADIUS, which corresponds to tire contact minus tire_radius
	var raw_spring_len: float = clampf(center_dist + CAST_RADIUS - tire_spec.radius_m, 0.04, rest_len)
	is_grounded = true
	spring_len = raw_spring_len
	compression = clampf(rest_len - spring_len, 0.0, max_travel)
	contact_point_world = suspension_cast.get_collision_point(hit_idx)

	# Keep fluid probe right at the contact patch
	if depth_probe != null:
		depth_probe.global_position = contact_point_world + Vector3.UP * 0.04

	var hit_collider: Object = suspension_cast.get_collider(hit_idx)
	var surf_info: Dictionary = get_active_surface_and_depth(hit_collider)
	var surface: SurfaceMaterialResource = surf_info["surface"] as SurfaceMaterialResource
	current_fluid_depth_m = float(surf_info["depth_m"])
	current_surface_name = surface.display_name
	current_surface_type = int(surface.surface_type)

	# Compute suspension spring + asymmetric damper + bumpstop force
	var comp_vel: float = (compression - prev_compression) / maxf(dt, 0.0001)
	comp_vel = clampf(comp_vel, -10.0, 10.0)
	var damp_coeff: float = suspension_spec.bump_damping_ns_m if comp_vel >= 0.0 else suspension_spec.rebound_damping_ns_m
	var spring_f: float = compression * suspension_spec.spring_rate_n_m
	# Progressive bumpstop past 82% travel
	var travel_ratio: float = compression / maxf(max_travel, 0.05)
	if travel_ratio > 0.82:
		var bs_t: float = (travel_ratio - 0.82) / 0.18
		spring_f += bs_t * bs_t * suspension_spec.spring_rate_n_m * 0.45

	normal_load = maxf(0.0, spring_f + comp_vel * damp_coeff + arb_force)
	# Cap extreme impact spike for numerical stability
	normal_load = minf(normal_load, 26000.0)

	# Compute contact patch velocity in world & wheel basis
	var wheel_basis: Basis = global_basis.rotated(global_basis.y, steer_angle_rad)
	var fwd: Vector3 = -wheel_basis.z # Godot forward is -Z
	var right: Vector3 = wheel_basis.x
	var up: Vector3 = global_basis.y

	var contact_offset: Vector3 = contact_point_world - vehicle.global_position
	var vel_world: Vector3 = vehicle.linear_velocity + vehicle.angular_velocity.cross(contact_offset)
	current_v_long = vel_world.dot(fwd)
	current_v_lat = vel_world.dot(right)

	# Hydroplaning computation (speed^2 + tread void evacuation)
	hydroplane_factor = 0.0
	if surface.hydroplane_susceptibility > 0.0 and current_fluid_depth_m > 0.005:
		var v_hydro: float = tire_spec.hydroplane_speed_mps * (0.65 + 0.72 * tire_spec.tread_void_ratio)
		var speed_ratio: float = (absf(current_v_long) - 0.55 * v_hydro) / maxf(0.55 * v_hydro, 3.5)
		var depth_scale: float = clampf(current_fluid_depth_m / 0.04, 0.3, 1.35)
		hydroplane_factor = clampf(speed_ratio, 0.0, 0.92) * surface.hydroplane_susceptibility * depth_scale
		hydroplane_factor = clampf(hydroplane_factor, 0.0, 0.92)

	effective_normal_load = normal_load * (1.0 - 0.86 * hydroplane_factor)

	# Combined grip coefficients
	var grip_mult: float = tire_spec.get_grip_multiplier(current_surface_type)
	var mu_long: float = surface.base_mu_long * grip_mult
	var lat_balance: float = 1.02 if is_front else 0.94
	var mu_lat: float = surface.base_mu_lat * grip_mult * lat_balance
	current_mu_eff = mu_long * (1.0 - 0.86 * hydroplane_factor)
	traction_torque_cap = maxf(25.0, mu_long * effective_normal_load * tire_spec.radius_m)

	# Apply vertical suspension force at wheel mount (projected onto world up / hit normal blend)
	var hit_normal: Vector3 = suspension_cast.get_collision_normal(hit_idx)
	var susp_dir: Vector3 = up.lerp(hit_normal, 0.65).normalized()
	last_normal_force_world = susp_dir * normal_load
	var mount_offset: Vector3 = global_position - vehicle.global_position
	vehicle.apply_force(last_normal_force_world, mount_offset)


func step_tire_forces(vehicle: RigidBody3D, dt: float) -> void:
	if not is_grounded or tire_spec == null:
		# Free-spin decay in air
		var net_air_t: float = applied_drive_torque - signf(omega) * (brake_torque_nm if absf(omega) > 0.1 else 0.0)
		omega += (net_air_t / WHEEL_INERTIA) * dt
		omega *= maxf(0.0, 1.0 - dt * 1.2)
		update_visual(dt)
		return

	var hit_idx: int = 0
	var hit_collider: Object = suspension_cast.get_collider(hit_idx) if suspension_cast.is_colliding() else null
	var surf_info: Dictionary = get_active_surface_and_depth(hit_collider)
	var surface: SurfaceMaterialResource = surf_info["surface"] as SurfaceMaterialResource

	var wheel_basis: Basis = global_basis.rotated(global_basis.y, steer_angle_rad)
	var fwd: Vector3 = -wheel_basis.z
	var right: Vector3 = wheel_basis.x
	var up: Vector3 = global_basis.y

	var grip_mult: float = tire_spec.get_grip_multiplier(current_surface_type)
	var mu_long: float = surface.base_mu_long * grip_mult
	var lat_balance: float = 1.02 if is_front else 0.94
	var mu_lat: float = surface.base_mu_lat * grip_mult * lat_balance

	var r: float = maxf(tire_spec.radius_m, 0.2)
	var v_long_denom: float = maxf(absf(current_v_long), 1.6)
	var v_lat_denom: float = maxf(absf(current_v_long), 1.35)

	# Slip ratio & slip angle (zero cleanly when essentially parked)
	if absf(current_v_long) < 0.35 and absf(omega * r) < 0.35:
		slip_ratio = 0.0
	else:
		slip_ratio = clampf((omega * r - current_v_long) / v_long_denom, -3.5, 3.5)
	var alpha_rad: float = atan2(-current_v_lat, v_lat_denom)
	slip_angle_deg = rad_to_deg(alpha_rad)

	# Peak & falloff normalized curves (wider peak on snow, sharper cliff on black ice)
	var peak_kappa: float = maxf(tire_spec.peak_slip_ratio, 0.06)
	var peak_alpha: float = deg_to_rad(maxf(tire_spec.peak_slip_angle_deg, 4.0) * surface.peak_slip_angle_scale)

	var lat_falloff: float = surface.slip_falloff if is_front else minf(0.82, surface.slip_falloff + 0.05)
	var long_norm: float = _pacejka_lite(slip_ratio / peak_kappa, surface.slip_falloff)
	var lat_norm: float = _pacejka_lite(alpha_rad / peak_alpha, lat_falloff)

	# Smooth gradual rear lateral taper under heavy wheelspin (no abrupt spinout cliff)
	if not is_front:
		var spin_t: float = clampf((absf(slip_ratio) - 0.30) / 0.90, 0.0, 1.0)
		lat_norm *= lerpf(1.0, 0.80, spin_t)

	# Handbrake kicks rear out cleanly for hairpins without infinite spinouts
	if handbrake_active and not is_front:
		lat_norm *= 0.35

	var max_f_long: float = effective_normal_load * mu_long
	var max_f_lat: float = effective_normal_load * mu_lat

	var f_long: float = long_norm * max_f_long
	var f_lat: float = lat_norm * max_f_lat

	# Combined-slip friction ellipse clamp (throttle oversteer emerges naturally!)
	if max_f_long > 1.0 and max_f_lat > 1.0:
		var rx: float = f_long / max_f_long
		var ry: float = f_lat / max_f_lat
		var combined: float = sqrt(rx * rx + ry * ry)
		if combined > 1.0:
			f_long /= combined
			f_lat /= combined

	# Low-speed static stability so the parked car doesn't creep
	var speed_mag: float = sqrt(current_v_long * current_v_long + current_v_lat * current_v_lat)
	if speed_mag < 0.8:
		var damp_scale: float = speed_mag / 0.8
		f_lat *= (0.45 + 0.55 * damp_scale)

	# Rolling resistance + fluid displacement drag (creates genuine ASYMMETRIC YAW in wet puddles!)
	var f_roll: float = -signf(current_v_long) * surface.rolling_resistance * normal_load * minf(1.0, absf(current_v_long) / 0.6)
	var f_fluid_drag: float = 0.0
	var f_rut_pull: float = 0.0
	if current_fluid_depth_m > 0.004:
		var tread_drag_factor: float = clampf(1.3 - 0.72 * tire_spec.tread_void_ratio, 0.7, 1.25)
		f_fluid_drag = -surface.viscous_drag_coeff * current_fluid_depth_m * current_v_long * absf(current_v_long) * tread_drag_factor
		# Clamp fluid drag so slow/fast entries remain smooth and physical (never trap player)
		f_fluid_drag = clampf(f_fluid_drag, -2200.0, 2200.0)
		# Add linear slush/mud bog resistance
		f_fluid_drag += -surface.viscous_drag_coeff * current_fluid_depth_m * 4.5 * current_v_long * tread_drag_factor
		f_fluid_drag = clampf(f_fluid_drag, -2400.0, 2400.0)

		# Lateral rut / slush ridge shear pull when straddling or crossing diagonally
		if surface.lateral_rut_pull > 0.0 and absf(current_v_long) > 1.5:
			var side_sign: float = -1.0 if is_left else 1.0
			var ridge_osc: float = sin(contact_point_world.z * 0.55 + (0.0 if is_left else 1.1))
			f_rut_pull = (side_sign * 0.55 + ridge_osc * 0.45) * surface.lateral_rut_pull * tread_drag_factor * clampf(absf(current_v_long) / 14.0, 0.0, 1.0)

	# Wheel rotational dynamics: integrate omega from drive torque, tire reaction, and brakes
	var total_brake_t: float = brake_torque_nm + (HANDBRAKE_TORQUE_NM if (handbrake_active and not is_front) else 0.0)
	var reaction_t: float = f_long * r
	var net_t: float = applied_drive_torque - reaction_t

	if total_brake_t > 0.0:
		if absf(omega) < 0.8 and absf(net_t) < total_brake_t:
			omega = 0.0
		else:
			var b_dir: float = -signf(omega) if absf(omega) > 0.05 else -signf(net_t)
			net_t += b_dir * total_brake_t

	omega += (net_t / WHEEL_INERTIA) * dt
	# Keep omega finite and gently coupled at very low speeds when coasting
	omega = clampf(omega, -180.0, 220.0)
	if absf(applied_drive_torque) < 25.0 and total_brake_t < 10.0 and absf(current_v_long) < 0.5:
		omega = lerpf(omega, 0.0, minf(1.0, dt * 8.0))

	# Compose horizontal force (slightly raised above ground plane to prevent unnatural curb-flip)
	var force_long_vec: Vector3 = fwd * (f_long + f_roll + f_fluid_drag)
	var force_lat_vec: Vector3 = right * (f_lat + f_rut_pull)
	last_long_force_world = force_long_vec
	last_lat_force_world = force_lat_vec
	last_force_world = last_normal_force_world + force_long_vec + force_lat_vec

	var apply_offset: Vector3 = (contact_point_world + up * 0.14) - vehicle.global_position
	vehicle.apply_force(force_long_vec + force_lat_vec, apply_offset)

	update_visual(dt)


func _pacejka_lite(x: float, falloff: float) -> float:
	# Smooth curve peaking near |x| = 1.0, then settling to (1 - falloff) at high slip
	var ax: float = absf(x)
	var s: float = signf(x)
	if ax <= 1.0:
		# Smooth S-rise to 1.0
		return s * (1.5 * ax - 0.5 * ax * ax * ax)
	var over: float = clampf((ax - 1.0) / 2.2, 0.0, 1.0)
	return s * lerpf(1.0, 1.0 - falloff, over)


func update_visual(dt: float) -> void:
	if wheel_visual == null:
		return
	var r: float = tire_spec.radius_m if tire_spec != null else 0.325
	wheel_visual.position = Vector3(0.0, -spring_len, 0.0)
	spin_angle = wrapf(spin_angle - omega * dt, -PI * 100.0, PI * 100.0)
	wheel_visual.rotation = Vector3(spin_angle, steer_angle_rad, 0.0)
	# Ensure radius matches compound subtly if changed
	var scale_val: float = r / 0.325
	wheel_visual.scale = Vector3(1.0, scale_val, scale_val)
