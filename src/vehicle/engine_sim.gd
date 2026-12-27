class_name EngineSim
extends Node

const GEAR_RATIOS_5MT: Array[float] = [3.454, 1.947, 1.366, 0.972, 0.738]
const GEAR_RATIOS_6MT: Array[float] = [3.636, 2.375, 1.761, 1.346, 1.062, 0.756]
const REVERSE_RATIO: float = -3.333

var engine_spec: EngineSpecResource
var use_six_speed: bool = false
var final_drive: float = 3.90

var current_gear: int = 1 # -1 = R, 0 = N, 1..6 = forward
var rpm: float = 950.0
var boost_factor: float = 0.0
var shift_cooldown: float = 0.0
var last_wheel_torque_nm: float = 0.0


func get_gear_ratios() -> Array[float]:
	return GEAR_RATIOS_6MT if use_six_speed else GEAR_RATIOS_5MT


func get_gear_label() -> String:
	if current_gear == -1:
		return "R"
	if current_gear == 0:
		return "N"
	return str(current_gear)


func reset() -> void:
	current_gear = 1
	rpm = 950.0
	boost_factor = 0.0
	shift_cooldown = 0.0
	last_wheel_torque_nm = 0.0


func compute_torque(
	throttle: float,
	brake_input: float,
	avg_wheel_omega: float,
	forward_speed_mps: float,
	dt: float
) -> float:
	if engine_spec == null:
		engine_spec = EngineSpecResource.new()

	var ratios: Array[float] = get_gear_ratios()
	var max_gear: int = ratios.size()

	# Auto-direction switching for approachable M0 keyboard testing
	if current_gear >= 1 and forward_speed_mps < 1.2 and brake_input > 0.25 and throttle < 0.1:
		current_gear = -1
		shift_cooldown = 0.2
	elif current_gear == -1 and forward_speed_mps > -1.2 and throttle > 0.25 and brake_input < 0.1:
		current_gear = 1
		shift_cooldown = 0.2

	# Clamp gear index safely if switching between 5MT and 6MT
	if current_gear > max_gear:
		current_gear = max_gear

	var active_ratio: float = 0.0
	if current_gear == -1:
		active_ratio = REVERSE_RATIO
	elif current_gear >= 1:
		active_ratio = ratios[current_gear - 1]

	var wheel_driven_rpm: float = absf(avg_wheel_omega) * absf(active_ratio) * final_drive * 60.0 / TAU
	var eff_throttle: float = brake_input if current_gear == -1 else throttle
	var target_rpm: float = maxf(engine_spec.idle_rpm, wheel_driven_rpm)
	# Slip clutch off the line so engine launches cleanly without bogging
	if eff_throttle > 0.05 and target_rpm < 2400.0:
		target_rpm = maxf(target_rpm, lerpf(engine_spec.idle_rpm, 3100.0, eff_throttle))

	rpm = lerpf(rpm, clampf(target_rpm, engine_spec.idle_rpm, engine_spec.redline_rpm + 150.0), minf(1.0, dt * 12.0))

	# Auto-shift in forward gears (rally-tuned shift points)
	shift_cooldown = maxf(0.0, shift_cooldown - dt)
	if current_gear >= 1 and shift_cooldown <= 0.0:
		if rpm > 6550.0 and current_gear < max_gear and eff_throttle > 0.25:
			current_gear += 1
			shift_cooldown = 0.28
		elif wheel_driven_rpm < 2500.0 and current_gear > 1:
			current_gear -= 1
			shift_cooldown = 0.24

	# Recompute active ratio post-shift
	if current_gear == -1:
		active_ratio = REVERSE_RATIO
	elif current_gear >= 1:
		active_ratio = ratios[current_gear - 1]

	# Turbo spool curve
	var target_boost: float = 0.0
	if engine_spec.is_turbo and eff_throttle > 0.15:
		var spool_t: float = clampf((rpm - engine_spec.boost_threshold_rpm) / 1400.0, 0.0, 1.0)
		target_boost = spool_t * eff_throttle
	boost_factor = lerpf(boost_factor, target_boost, minf(1.0, dt * 3.8))

	# Torque curve shape (generous midrange + mild top-end roll-off)
	var rpm_norm: float = clampf(rpm / engine_spec.redline_rpm, 0.0, 1.05)
	var base_shape: float = 0.62 + 0.38 * sin(clampf(rpm_norm * 1.15, 0.0, 1.0) * PI * 0.85)
	var turbo_bonus: float = 1.0 + 0.32 * boost_factor if engine_spec.is_turbo else 1.0
	var engine_torque_nm: float = engine_spec.peak_torque_nm * base_shape * turbo_bonus * 0.82 * eff_throttle

	# Soft rev limiter cut
	if rpm >= engine_spec.redline_rpm:
		engine_torque_nm *= 0.15

	# Engine braking when coasting
	if eff_throttle < 0.05 and absf(avg_wheel_omega) > 2.0:
		var sign_dir: float = -1.0 if current_gear == -1 else 1.0
		last_wheel_torque_nm = -signf(avg_wheel_omega) * 110.0 * absf(sign_dir)
		return last_wheel_torque_nm

	var drivetrain_eff: float = 0.86
	# Output signed wheel torque across all 4 wheels combined
	var out_torque: float = engine_torque_nm * active_ratio * final_drive * drivetrain_eff
	# Reverse throttle uses brake input and drives backward
	if current_gear == -1 and brake_input > 0.05:
		out_torque = -absf(engine_torque_nm * absf(REVERSE_RATIO) * final_drive * drivetrain_eff)

	last_wheel_torque_nm = out_torque
	return out_torque
