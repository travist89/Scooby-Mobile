class_name DrivetrainController
extends Node

var active_lock_manual: float = 0.35 # 0.0 = open, 1.0 = locked
var active_lock_auto: bool = true

var front_torque_ratio: float = 0.5
var effective_center_lock: float = 0.0
var torque_steer_nudge: float = 0.0 # Normalized steering pull for uneven FWD launches
var wheel_torques: Array[float] = [0.0, 0.0, 0.0, 0.0] # FL, FR, RL, RR


func distribute_torque(
	total_torque_nm: float,
	spec: DrivetrainSpecResource,
	handbrake_active: bool,
	fl: WheelController,
	fr: WheelController,
	rl: WheelController,
	rr: WheelController
) -> void:
	if spec == null:
		spec = DrivetrainSpecResource.new()

	var cap_fl: float = maxf(20.0, fl.traction_torque_cap)
	var cap_fr: float = maxf(20.0, fr.traction_torque_cap)
	var cap_rl: float = maxf(20.0, rl.traction_torque_cap)
	var cap_rr: float = maxf(20.0, rr.traction_torque_cap)

	var t_fl: float = 0.0
	var t_fr: float = 0.0
	var t_rl: float = 0.0
	var t_rr: float = 0.0
	torque_steer_nudge = 0.0

	match spec.drive_layout:
		DrivetrainSpecResource.DriveLayout.FWD:
			effective_center_lock = 0.0
			var f_pair: Vector2
			match spec.diff_type:
				DrivetrainSpecResource.DiffType.OPEN:
					f_pair = _split_open_axle(total_torque_nm, cap_fl, cap_fr)
				DrivetrainSpecResource.DiffType.VISCOUS:
					f_pair = _split_viscous_axle(
						total_torque_nm, fl.omega, fr.omega,
						spec.viscous_locking_coeff, spec.max_lock_torque_nm
					)
				_:
					f_pair = _split_helical_axle(total_torque_nm, cap_fl, cap_fr, spec.front_lsd_bias_ratio)
			t_fl = f_pair.x
			t_fr = f_pair.y
			t_rl = 0.0
			t_rr = 0.0
			# Classic FWD torque steer tug when uneven power hits the front tires
			var diff_t: float = t_fl - t_fr
			torque_steer_nudge = clampf((diff_t / 650.0) * spec.torque_steer_factor, -0.35, 0.35)
			front_torque_ratio = 1.0

		DrivetrainSpecResource.DriveLayout.RWD:
			effective_center_lock = 0.0
			var r_pair: Vector2
			match spec.diff_type:
				DrivetrainSpecResource.DiffType.OPEN:
					r_pair = _split_open_axle(total_torque_nm, cap_rl, cap_rr)
				DrivetrainSpecResource.DiffType.VISCOUS:
					r_pair = _split_viscous_axle(
						total_torque_nm, rl.omega, rr.omega,
						spec.viscous_locking_coeff, spec.max_lock_torque_nm
					)
				_:
					r_pair = _split_clutch_2way_axle(
						total_torque_nm, rl.omega, rr.omega,
						cap_rl, cap_rr, spec.rear_lsd_bias_ratio, spec.max_lock_torque_nm
					)
			t_fl = 0.0
			t_fr = 0.0
			t_rl = r_pair.x
			t_rr = r_pair.y
			front_torque_ratio = 0.0

		DrivetrainSpecResource.DriveLayout.AWD, _:
			var omega_f: float = 0.5 * (fl.omega + fr.omega)
			var omega_r: float = 0.5 * (rl.omega + rr.omega)
			var delta_fr: float = omega_f - omega_r

			match spec.diff_type:
				DrivetrainSpecResource.DiffType.OPEN:
					effective_center_lock = 0.0
					var axle_f_cap: float = 2.0 * minf(cap_fl, cap_fr)
					var axle_r_cap: float = 2.0 * minf(cap_rl, cap_rr)
					var center_min_cap: float = minf(axle_f_cap, axle_r_cap)
					var t_sign: float = signf(total_torque_nm)
					var t_abs: float = absf(total_torque_nm)

					var usable_axle_f: float = minf(t_abs * 0.5, center_min_cap * 1.05 + 65.0)
					var usable_axle_r: float = minf(t_abs * 0.5, center_min_cap * 1.05 + 65.0)

					var per_f: float = minf(usable_axle_f * 0.5, minf(cap_fl, cap_fr) + 65.0) * t_sign
					var per_r: float = minf(usable_axle_r * 0.5, minf(cap_rl, cap_rr) + 65.0) * t_sign

					t_fl = per_f
					t_fr = per_f
					t_rl = per_r
					t_rr = per_r

					var excess: float = t_abs - (absf(t_fl) + absf(t_fr) + absf(t_rl) + absf(t_rr))
					if excess > 10.0:
						var min_cap: float = minf(minf(cap_fl, cap_fr), minf(cap_rl, cap_rr))
						if cap_fl <= min_cap + 1.0:
							t_fl += excess * 0.45 * t_sign
						elif cap_fr <= min_cap + 1.0:
							t_fr += excess * 0.45 * t_sign
						elif cap_rl <= min_cap + 1.0:
							t_rl += excess * 0.45 * t_sign
						else:
							t_rr += excess * 0.45 * t_sign

				DrivetrainSpecResource.DiffType.VISCOUS:
					effective_center_lock = 0.0
					var t_front: float = total_torque_nm * spec.base_torque_split_front
					var t_rear: float = total_torque_nm * (1.0 - spec.base_torque_split_front)
					var tau_center: float = clampf(
						delta_fr * spec.viscous_locking_coeff,
						-spec.max_lock_torque_nm,
						spec.max_lock_torque_nm
					)
					t_front -= tau_center
					t_rear += tau_center
					var f_pair: Vector2 = _split_open_axle(t_front, cap_fl, cap_fr)
					t_fl = f_pair.x
					t_fr = f_pair.y
					var r_pair: Vector2 = _split_viscous_axle(
						t_rear, rl.omega, rr.omega,
						spec.viscous_locking_coeff * 0.65, spec.max_lock_torque_nm * 0.55
					)
					t_rl = r_pair.x
					t_rr = r_pair.y

				DrivetrainSpecResource.DiffType.LOCKED_4X4:
					# Part-time 4WD locked transfer case + heavy rear locker
					effective_center_lock = 1.0
					var t_front: float = total_torque_nm * spec.base_torque_split_front
					var t_rear: float = total_torque_nm * (1.0 - spec.base_torque_split_front)
					var tau_lock: float = clampf(delta_fr * 120.0, -spec.max_lock_torque_nm, spec.max_lock_torque_nm)
					t_front -= tau_lock
					t_rear += tau_lock
					var f_pair: Vector2 = _split_helical_axle(t_front, cap_fl, cap_fr, maxf(spec.front_lsd_bias_ratio, 3.0))
					var r_pair: Vector2 = _split_clutch_2way_axle(
						t_rear, rl.omega, rr.omega,
						cap_rl, cap_rr, maxf(spec.rear_lsd_bias_ratio, 4.2), spec.max_lock_torque_nm
					)
					t_fl = f_pair.x
					t_fr = f_pair.y
					t_rl = r_pair.x
					t_rr = r_pair.y

				DrivetrainSpecResource.DiffType.ON_DEMAND_AWD:
					# Front-biased slip-coupled AWD (88:12 cruising, smoothly couples rear up to 50:50 on front slip)
					var front_slip: float = maxf(0.0, omega_f - omega_r)
					var engage: float = clampf(front_slip / 8.0, 0.0, 1.0)
					effective_center_lock = engage
					var rear_share: float = clampf((1.0 - spec.base_torque_split_front) + engage * 0.38, 0.08, 0.48)
					var t_front: float = total_torque_nm * (1.0 - rear_share)
					var t_rear: float = total_torque_nm * rear_share
					var f_pair: Vector2 = _split_open_axle(t_front, cap_fl, cap_fr)
					var r_pair: Vector2 = _split_viscous_axle(
						t_rear, rl.omega, rr.omega,
						spec.viscous_locking_coeff * 0.65, spec.max_lock_torque_nm * 0.55
					)
					t_fl = f_pair.x
					t_fr = f_pair.y
					t_rl = r_pair.x
					t_rr = r_pair.y

				DrivetrainSpecResource.DiffType.ACTIVE_CENTER_LOCK, _:
					if spec.unlock_on_handbrake and handbrake_active:
						effective_center_lock = 0.0
					elif active_lock_auto:
						var slip_demand: float = clampf(absf(delta_fr) / 8.0, 0.0, 1.0)
						var throttle_demand: float = clampf(absf(total_torque_nm) / 1400.0, 0.0, 1.0)
						effective_center_lock = clampf(0.18 + 0.55 * slip_demand + 0.27 * throttle_demand, 0.15, 1.0)
					else:
						effective_center_lock = clampf(active_lock_manual, 0.0, 1.0)

					var base_f: float = spec.base_torque_split_front
					var t_front: float = total_torque_nm * base_f
					var t_rear: float = total_torque_nm * (1.0 - base_f)

					var lock_t_cap: float = spec.max_lock_torque_nm * effective_center_lock
					var speed_lock_t: float = clampf(delta_fr * 85.0 * effective_center_lock, -lock_t_cap, lock_t_cap)
					t_front -= speed_lock_t
					t_rear += speed_lock_t

					var total_cap: float = maxf(1.0, cap_fl + cap_fr + cap_rl + cap_rr)
					var cap_front_share: float = (cap_fl + cap_fr) / total_cap
					var blend_share: float = lerpf(base_f, cap_front_share, effective_center_lock * 0.72)
					t_front = lerpf(t_front, total_torque_nm * blend_share, effective_center_lock * 0.75)
					t_rear = lerpf(t_rear, total_torque_nm * (1.0 - blend_share), effective_center_lock * 0.75)

					var f_pair: Vector2 = _split_helical_axle(t_front, cap_fl, cap_fr, spec.front_lsd_bias_ratio)
					var r_pair: Vector2 = _split_helical_axle(t_rear, cap_rl, cap_rr, spec.rear_lsd_bias_ratio)
					t_fl = f_pair.x
					t_fr = f_pair.y
					t_rl = r_pair.x
					t_rr = r_pair.y

			var sum_f: float = absf(t_fl) + absf(t_fr)
			var sum_r: float = absf(t_rl) + absf(t_rr)
			var sum_all: float = sum_f + sum_r
			front_torque_ratio = (sum_f / sum_all) if sum_all > 5.0 else spec.base_torque_split_front

	fl.applied_drive_torque = t_fl
	fr.applied_drive_torque = t_fr
	rl.applied_drive_torque = t_rl
	rr.applied_drive_torque = t_rr

	wheel_torques[0] = t_fl
	wheel_torques[1] = t_fr
	wheel_torques[2] = t_rl
	wheel_torques[3] = t_rr


func _split_open_axle(axle_torque: float, cap_l: float, cap_r: float) -> Vector2:
	var s: float = signf(axle_torque)
	var half: float = absf(axle_torque) * 0.5
	var limit: float = minf(cap_l, cap_r) + 65.0
	var base: float = minf(half, limit)
	var excess: float = half * 2.0 - base * 2.0
	var l_out: float = base
	var r_out: float = base
	if excess > 0.0:
		if cap_l <= cap_r:
			l_out += excess * 0.5
		else:
			r_out += excess * 0.5
	return Vector2(l_out * s, r_out * s)


func _split_viscous_axle(
	axle_torque: float,
	omega_l: float,
	omega_r: float,
	k_visc: float,
	max_transfer: float
) -> Vector2:
	var tau: float = clampf((omega_l - omega_r) * k_visc, -max_transfer, max_transfer)
	var half: float = axle_torque * 0.5
	return Vector2(half - tau, half + tau)


func _split_helical_axle(axle_torque: float, cap_l: float, cap_r: float, bias_ratio: float) -> Vector2:
	var s: float = signf(axle_torque)
	var mag: float = absf(axle_torque)
	var ratio: float = maxf(bias_ratio, 1.0)
	var max_l: float = minf(cap_l, cap_r * ratio + 45.0)
	var max_r: float = minf(cap_r, cap_l * ratio + 45.0)
	var cap_sum: float = max_l + max_r
	if cap_sum <= 1.0:
		return Vector2(axle_torque * 0.5, axle_torque * 0.5)
	var share_l: float = clampf(max_l / cap_sum, 0.15, 0.85)
	return Vector2(mag * share_l * s, mag * (1.0 - share_l) * s)


func _split_clutch_2way_axle(
	axle_torque: float,
	omega_l: float,
	omega_r: float,
	cap_l: float,
	cap_r: float,
	bias_ratio: float,
	max_lock_nm: float
) -> Vector2:
	# Aggressive 2-way clutch pack: strong bias toward gripping wheel + speed-sensitive lock
	var biased: Vector2 = _split_helical_axle(axle_torque, cap_l, cap_r, maxf(bias_ratio, 3.2))
	var tau_lock: float = clampf((omega_l - omega_r) * 58.0, -max_lock_nm * 0.7, max_lock_nm * 0.7)
	return Vector2(biased.x - tau_lock, biased.y + tau_lock)
