extends SceneTree

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	print("=== FOOTHILLS WRENCHER M0 TEST SUITE ===")
	_test_fitment_validator()
	call_deferred("_run_live_scene_tests")


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] ", msg)
	else:
		_failed += 1
		printerr("[FAIL] ", msg)


func _has_substring(arr: Array, needle: String) -> bool:
	for item in arr:
		if str(item).contains(needle):
			return true
	return false


func _test_fitment_validator() -> void:
	var tires: Array[CarPartResource] = PartCatalog.get_tire_presets()
	var diffs: Array[CarPartResource] = PartCatalog.get_diff_presets()
	var struts: Array[CarPartResource] = PartCatalog.get_strut_presets()

	# 1. B4-20T + uncut NA crossmember -> FAIL
	var res_na: Dictionary = FitmentValidator.validate_build([
		PartCatalog.make_engine_b4_turbo(),
		PartCatalog.make_crossmember_na(),
	], CarPartResource.ChassisGen.BOREALIS_99)
	_assert(not bool(res_na["valid"]), "B4-20T + uncut NA crossmember fails validation")
	_assert(_has_substring(res_na["errors"], "clearance:turbo_uppipe"), "B4-20T error names clearance:turbo_uppipe")

	# 2. B4-20T + notched NA crossmember -> VALID with sketchy mod & rigidity < 1.0
	var res_notch: Dictionary = FitmentValidator.validate_build([
		PartCatalog.make_engine_b4_turbo(),
		PartCatalog.make_crossmember_na_notched(),
	], CarPartResource.ChassisGen.BOREALIS_99)
	_assert(bool(res_notch["valid"]), "B4-20T + notched NA crossmember passes via workaround")
	_assert((res_notch["sketchy_mods"] as Array).size() > 0, "Notched crossmember records sketchy mod")
	_assert(float(res_notch["rigidity_mult"]) < 0.99, "Notched crossmember reduces rigidity multiplier")

	# 3. B4-20T + turbo crossmember -> CLEAN VALID
	var res_turbo: Dictionary = FitmentValidator.validate_build([
		PartCatalog.make_engine_b4_turbo(),
		PartCatalog.make_crossmember_turbo(),
	], CarPartResource.ChassisGen.BOREALIS_99)
	_assert(bool(res_turbo["valid"]) and (res_turbo["sketchy_mods"] as Array).is_empty(), "B4-20T + turbo crossmember passes cleanly")

	# 4. Sport 5MT (3.90 / 1.1) + 3.90 Compact-160 -> DRIVETRAIN_RATIO_MISMATCH
	var res_5mt_bad: Dictionary = FitmentValidator.validate_build([
		diffs[1],
		PartCatalog.make_rear_diff_160_390(),
	], CarPartResource.ChassisGen.BOREALIS_99)
	_assert(not bool(res_5mt_bad["valid"]) and _has_substring(res_5mt_bad["errors"], "DRIVETRAIN_RATIO_MISMATCH"), "Sport 5MT 1.1:1 + 3.90 rear triggers DRIVETRAIN_RATIO_MISMATCH")

	var res_5mt_ok: Dictionary = FitmentValidator.validate_build([
		diffs[1],
		PartCatalog.make_rear_diff_160_3545(),
	], CarPartResource.ChassisGen.BOREALIS_99)
	_assert(bool(res_5mt_ok["valid"]), "Sport 5MT 1.1:1 + 3.545 rear passes")

	# 5. Rally 6MT Active Lock (3.90 / 1.0) + 3.545 -> FAIL; + 3.90 Heavy-180 + axles -> PASS
	var res_6mt_bad: Dictionary = FitmentValidator.validate_build([
		diffs[2],
		PartCatalog.make_rear_diff_160_3545(),
	], CarPartResource.ChassisGen.BOREALIS_99)
	_assert(not bool(res_6mt_bad["valid"]) and _has_substring(res_6mt_bad["errors"], "DRIVETRAIN_RATIO_MISMATCH"), "Rally 6MT + 3.545 rear triggers DRIVETRAIN_RATIO_MISMATCH")

	var res_6mt_ok: Dictionary = FitmentValidator.validate_build([
		diffs[2],
		PartCatalog.make_rear_diff_180_390(),
		PartCatalog.make_rear_axles_180(),
	], CarPartResource.ChassisGen.BOREALIS_99)
	_assert(bool(res_6mt_ok["valid"]), "Rally 6MT + 3.90 Heavy-180 + Heavy-180 axles passes")

	# 6. 5x114.3 wheel on 5x100 hub -> LUG_PATTERN_MISMATCH
	var res_lug_bad: Dictionary = FitmentValidator.validate_build([
		PartCatalog.make_wheel_forged_17_5x114(),
		PartCatalog.make_knuckle_160_5x100(false),
	], CarPartResource.ChassisGen.BOREALIS_99)
	_assert(not bool(res_lug_bad["valid"]) and _has_substring(res_lug_bad["errors"], "LUG_PATTERN_MISMATCH"), "5x114.3 wheel on 5x100 knuckle triggers LUG_PATTERN_MISMATCH")

	# 7. Gold Big-4 190mm rear brake on 170mm knuckle -> PARKING_BRAKE_DRUM_MISMATCH
	var res_drum_bad: Dictionary = FitmentValidator.validate_build([
		PartCatalog.make_brakes_big4pot_rear(),
		PartCatalog.make_knuckle_160_5x100(true),
		PartCatalog.make_wheel_forged_17_5x114(),
	], CarPartResource.ChassisGen.BOREALIS_99)
	_assert(not bool(res_drum_bad["valid"]) and _has_substring(res_drum_bad["errors"], "PARKING_BRAKE_DRUM_MISMATCH"), "190mm rear brake on 170mm knuckle triggers PARKING_BRAKE_DRUM_MISMATCH")

	# 8. Timberline lift struts on Borealis -> VALID with trailing-arm advisory warning
	var res_lift: Dictionary = FitmentValidator.validate_build([
		struts[1],
	], CarPartResource.ChassisGen.BOREALIS_99)
	_assert(bool(res_lift["valid"]) and _has_substring(res_lift["warnings"], "spacer:trailing_arm"), "Timberline lift struts pass with trailing-arm advisory")

	# 9. Tire grip ordering assertions
	var t_sum: TireCompoundResource = tires[0].tire_spec
	var t_ms: TireCompoundResource = tires[1].tire_spec
	var t_win: TireCompoundResource = tires[2].tire_spec
	_assert(t_sum.grip_dry > t_ms.grip_dry and t_ms.grip_dry > t_win.grip_dry, "Dry grip ordering: Summer > M+S > Winter")
	_assert(t_win.grip_snow > t_ms.grip_snow and t_ms.grip_snow > t_sum.grip_snow, "Snow grip ordering: Winter > M+S > Summer")


func _step_physics(frames: int) -> void:
	for _i in range(frames):
		await physics_frame


func _run_live_scene_tests() -> void:
	var packed: PackedScene = load("res://scenes/main_m0.tscn") as PackedScene
	_assert(packed != null, "Loaded res://scenes/main_m0.tscn")
	var main: MainM0 = packed.instantiate() as MainM0
	root.add_child(main)

	await _step_physics(80)

	var v: RallyVehicle = main.vehicle
	_assert(is_finite(v.global_position.x) and is_finite(v.global_position.y) and is_finite(v.global_position.z), "Vehicle transform is finite after settling")
	var grounded_count: int = 0
	for w in v.wheels:
		if w.is_grounded:
			grounded_count += 1
	_assert(grounded_count == 4, "All 4 wheels grounded on Dry Asphalt (%d/4)" % grounded_count)
	var stock_y: float = v.global_position.y
	_assert(stock_y > 0.25 and stock_y < 1.1, "Stock ride height reasonable (y=%.3f)" % stock_y)

	# Lift test
	v.toggle_lift_struts()
	await _step_physics(80)
	var lift_y: float = v.global_position.y
	var delta_mm: float = (lift_y - stock_y) * 1000.0
	_assert(delta_mm > 25.0, "Timberline lift raises settled height by %.1f mm (> 25 mm)" % delta_mm)
	v.toggle_lift_struts()
	await _step_physics(60)

	# Asymmetric wet puddle hydroplaning yaw test
	v.set_tire_preset(0)
	v.external_control = true
	v.ext_throttle = 0.2
	v.ext_brake = 0.0
	v.ext_steer = 0.0
	v.ext_handbrake = false
	v.reset_to_start(Transform3D(Basis.IDENTITY, Vector3(0.0, stock_y, -135.0)))
	v.linear_velocity = Vector3(0.0, 0.0, -24.0)
	await _step_physics(32)
	var fl_h: float = v.wheel_fl.hydroplane_factor
	var fr_h: float = v.wheel_fr.hydroplane_factor
	var yaw_rate: float = absf(v.angular_velocity.y)
	_assert(fl_h > 0.15, "WheelFL hydroplanes in left puddle (%.2f > 0.15)" % fl_h)
	_assert(fr_h < 0.02, "WheelFR stays dry on right lane (%.2f < 0.02)" % fr_h)
	_assert(yaw_rate > 0.04, "Asymmetric puddle induces yaw rate (%.3f rad/s > 0.04)" % yaw_rate)

	# AWD Open vs Active Center Lock on split-mu (Black Ice left / Dry right)
	v.set_tire_preset(1)
	v.set_diff_preset(0)
	v.reset_to_start(Transform3D(Basis.IDENTITY, Vector3(0.0, stock_y, -525.0)))
	v.ext_throttle = 1.0
	v.linear_velocity = Vector3.ZERO
	await _step_physics(25)
	var open_right_torque: float = absf(v.wheel_fr.applied_drive_torque) + absf(v.wheel_rr.applied_drive_torque)

	v.set_diff_preset(2)
	v.drivetrain.active_lock_auto = false
	v.drivetrain.active_lock_manual = 1.0
	v.reset_to_start(Transform3D(Basis.IDENTITY, Vector3(0.0, stock_y, -525.0)))
	v.ext_throttle = 1.0
	v.linear_velocity = Vector3.ZERO
	await _step_physics(25)
	var acl_right_torque: float = absf(v.wheel_fr.applied_drive_torque) + absf(v.wheel_rr.applied_drive_torque)
	_assert(
		acl_right_torque > open_right_torque * 1.4,
		"Active Center Lock delivers more torque to gripping right side on split-mu (%.0f Nm vs Open %.0f Nm)"
		% [acl_right_torque, open_right_torque]
	)

	# --- NEW: FWD Minami Compact archetype assertions ---
	v.set_vehicle_archetype(RallyVehicle.VehicleArchetype.MINAMI_FWD)
	v.reset_to_start(Transform3D(Basis.IDENTITY, Vector3(0.0, stock_y + 0.04, 0.0)))
	v.ext_throttle = 1.0
	await _step_physics(25)
	_assert(absf(v.mass - 1060.0) < 1.0, "Minami Compact FWD sets mass to 1060 kg")
	_assert(is_equal_approx(v.drivetrain.front_torque_ratio, 1.0), "Minami FWD routes 100%% torque to front (ratio=%.2f)" % v.drivetrain.front_torque_ratio)
	_assert(is_zero_approx(v.wheel_rl.applied_drive_torque) and is_zero_approx(v.wheel_rr.applied_drive_torque), "Minami FWD rear wheels receive 0 Nm drive torque")
	_assert(absf(v.wheel_fl.applied_drive_torque) > 50.0, "Minami FWD front wheels driven under throttle")

	# --- NEW: RWD Sutter Hauler pickup archetype assertions ---
	v.set_vehicle_archetype(RallyVehicle.VehicleArchetype.SUTTER_RWD)
	v.set_diff_preset(0) # RWD Open
	v.reset_to_start(Transform3D(Basis.IDENTITY, Vector3(0.0, stock_y + 0.08, -525.0)))
	v.ext_throttle = 1.0
	await _step_physics(25)
	var rwd_open_rr: float = absf(v.wheel_rr.applied_drive_torque)
	_assert(absf(v.mass - 1660.0) < 1.0, "Sutter Hauler RWD sets mass to 1660 kg")
	_assert(is_equal_approx(v.drivetrain.front_torque_ratio, 0.0), "Sutter RWD routes 100%% torque to rear (ratio=%.2f)" % v.drivetrain.front_torque_ratio)
	_assert(is_zero_approx(v.wheel_fl.applied_drive_torque) and is_zero_approx(v.wheel_fr.applied_drive_torque), "Sutter RWD front wheels receive 0 Nm drive torque")

	v.set_diff_preset(2) # RWD 2-Way Clutch LSD
	v.reset_to_start(Transform3D(Basis.IDENTITY, Vector3(0.0, stock_y + 0.08, -525.0)))
	v.ext_throttle = 1.0
	await _step_physics(25)
	var rwd_lsd_rr: float = absf(v.wheel_rr.applied_drive_torque)
	_assert(
		rwd_lsd_rr > rwd_open_rr * 1.4,
		"RWD 2-Way Clutch LSD sends more torque to gripping RR wheel on split-mu (%.0f Nm vs Open %.0f Nm)"
		% [rwd_lsd_rr, rwd_open_rr]
	)

	# Switch back to AWD Borealis and verify clean transforms
	v.set_vehicle_archetype(RallyVehicle.VehicleArchetype.BOREALIS_AWD)
	v.reset_to_start(Transform3D(Basis.IDENTITY, Vector3(0.0, stock_y + 0.04, 0.0)))
	await _step_physics(20)
	_assert(absf(v.mass - 1340.0) < 1.0 and is_finite(v.global_position.y), "Switched back to Borealis AWD cleanly (1340 kg)")

	# Mode transitions & vitals
	var mm: PlayerModeManager = main.mode_manager
	mm.set_mode(PlayerModeManager.Mode.ON_FOOT)
	_assert(mm.current_mode == PlayerModeManager.Mode.ON_FOOT and main.player.is_active, "Mode transition DRIVING -> ON_FOOT")
	mm.open_wrenching()
	_assert(mm.current_mode == PlayerModeManager.Mode.WRENCHING, "Mode transition ON_FOOT -> WRENCHING")
	mm.open_social_dialogue()
	_assert(mm.current_mode == PlayerModeManager.Mode.SOCIAL_DIALOGUE, "Mode transition WRENCHING -> SOCIAL_DIALOGUE")
	mm.set_mode(PlayerModeManager.Mode.DRIVING)
	_assert(mm.current_mode == PlayerModeManager.Mode.DRIVING and not main.player.is_active, "Mode transition SOCIAL_DIALOGUE -> DRIVING")

	var start_cash: int = main.vitals.cash_usd
	main.vitals.drink_beer()
	_assert(main.vitals.bac > 0.03 and main.vitals.cash_usd == start_cash - 4, "drink_beer() increases BAC and deducts $4")
	main.vitals.drink_coffee()
	_assert(main.vitals.bac < 0.02 and main.vitals.cash_usd == start_cash - 7, "drink_coffee() lowers BAC and deducts $3")

	main.queue_free()
	print("=== SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	if _failed == 0:
		print("ALL M0 TESTS PASSED")
		quit(0)
	else:
		quit(1)
