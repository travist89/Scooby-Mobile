class_name FitmentValidator
extends RefCounted

const RATIO_TOLERANCE: float = 0.03


static func validate_build(parts: Array[CarPartResource], chassis_gen: int) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var sketchy_mods: Array[String] = []
	var rigidity_mult: float = 1.0
	var drivetrain_ratio_error: float = 0.0

	var provided_tags: Dictionary = {}
	var by_slot: Dictionary = {}

	for part in parts:
		if part == null:
			continue
		by_slot[part.slot] = part
		for tag in part.provides_tags:
			provided_tags[tag] = true

	# 1. Chassis compatibility, required tags (+ workarounds), and conflicts
	for part in parts:
		if part == null:
			continue

		if not part.compatible_chassis.is_empty() and not part.compatible_chassis.has(chassis_gen):
			errors.append(
				"CHASSIS_MISMATCH: %s does not bolt into chassis '%s'."
				% [part.display_name, CarPartResource.ChassisGen.keys()[chassis_gen]]
			)

		for conflict_tag in part.conflicts_tags:
			if provided_tags.has(conflict_tag):
				errors.append(
					"TAG_CONFLICT: %s conflicts with installed tag '%s'."
					% [part.display_name, str(conflict_tag)]
				)

		for req_tag in part.requires_tags:
			if provided_tags.has(req_tag):
				continue
			var matched_workaround: FitmentWorkaroundResource = null
			for wa in part.workarounds:
				if wa != null and wa.missing_tag == req_tag and provided_tags.has(wa.alternative_tag):
					matched_workaround = wa
					break
			if matched_workaround != null:
				rigidity_mult *= matched_workaround.rigidity_multiplier
				if matched_workaround.is_sketchy_mod:
					var desc: String = (
						matched_workaround.label
						if not matched_workaround.label.is_empty()
						else str(matched_workaround.alternative_tag)
					)
					sketchy_mods.append(desc)
					warnings.append("SKETCHY_MOD: %s (%s)" % [desc, matched_workaround.advisory_warning])
				elif not matched_workaround.advisory_warning.is_empty():
					warnings.append("WORKAROUND: %s" % matched_workaround.advisory_warning)
			else:
				errors.append(
					"MISSING_REQUIREMENT: %s requires '%s'."
					% [part.display_name, str(req_tag)]
				)

	# 2. AWD drivetrain final drive / 1.1:1 transfer drop-gear ratio & housing checks
	var trans: CarPartResource = by_slot.get(CarPartResource.PartSlot.TRANSMISSION, null)
	var rear_diff: CarPartResource = by_slot.get(CarPartResource.PartSlot.REAR_DIFF, null)
	var rear_axles: CarPartResource = by_slot.get(CarPartResource.PartSlot.REAR_AXLES, null)

	if trans != null and trans.drivetrain_spec != null and trans.drivetrain_spec.drive_layout == DrivetrainSpecResource.DriveLayout.AWD:
		if rear_diff != null and rear_diff.drivetrain_spec != null:
			var drop: float = max(trans.drivetrain_spec.transfer_drop_ratio, 0.01)
			var eff_rear_needed: float = trans.drivetrain_spec.front_final_drive / drop
			var actual_rear: float = rear_diff.drivetrain_spec.rear_final_drive
			drivetrain_ratio_error = absf(eff_rear_needed - actual_rear)
			if drivetrain_ratio_error > RATIO_TOLERANCE:
				errors.append(
					"DRIVETRAIN_RATIO_MISMATCH: %s (%.3f / %.2f = %.3f rear) conflicts with %s (%.3f). Center diff WILL bind and overheat!"
					% [
						trans.display_name,
						trans.drivetrain_spec.front_final_drive,
						drop,
						eff_rear_needed,
						rear_diff.display_name,
						actual_rear,
					]
				)

	if rear_diff != null and rear_diff.drivetrain_spec != null and rear_axles != null and rear_axles.drivetrain_spec != null:
		var rd_h: int = rear_diff.drivetrain_spec.diff_housing
		var ax_h: int = rear_axles.drivetrain_spec.diff_housing
		if rd_h != DrivetrainSpecResource.DiffHousing.NONE and ax_h != DrivetrainSpecResource.DiffHousing.NONE and rd_h != ax_h:
			errors.append(
				"DIFF_HOUSING_MISMATCH: %s (%s) requires matching axles, got %s (%s)."
				% [
					rear_diff.display_name,
					DrivetrainSpecResource.DiffHousing.keys()[rd_h],
					rear_axles.display_name,
					DrivetrainSpecResource.DiffHousing.keys()[ax_h],
				]
			)

	# 3. Lug pattern (5x100 vs 5x114.3) & brake caliper clearance checks
	var wheels: CarPartResource = by_slot.get(CarPartResource.PartSlot.WHEELS, null)
	var f_knuckle: CarPartResource = by_slot.get(CarPartResource.PartSlot.FRONT_KNUCKLES, null)
	var r_knuckle: CarPartResource = by_slot.get(CarPartResource.PartSlot.REAR_KNUCKLES, null)
	var f_brakes: CarPartResource = by_slot.get(CarPartResource.PartSlot.FRONT_BRAKES, null)
	var r_brakes: CarPartResource = by_slot.get(CarPartResource.PartSlot.REAR_BRAKES, null)

	if wheels != null and wheels.brake_hub_spec != null:
		var w_spec: BrakeHubSpecResource = wheels.brake_hub_spec
		for knuckle in [f_knuckle, r_knuckle]:
			if knuckle == null or knuckle.brake_hub_spec == null:
				continue
			var k_lug: int = knuckle.brake_hub_spec.lug_pattern
			if w_spec.lug_pattern != BrakeHubSpecResource.LugPattern.NONE and k_lug != BrakeHubSpecResource.LugPattern.NONE and w_spec.lug_pattern != k_lug:
				if not provided_tags.has(&"adapter:5x100_to_5x114"):
					errors.append(
						"LUG_PATTERN_MISMATCH: %s (%s) does not fit %s (%s)."
						% [
							wheels.display_name,
							BrakeHubSpecResource.LugPattern.keys()[w_spec.lug_pattern],
							knuckle.display_name,
							BrakeHubSpecResource.LugPattern.keys()[k_lug],
						]
					)
		for brake in [f_brakes, r_brakes]:
			if brake == null or brake.brake_hub_spec == null:
				continue
			var b_spec: BrakeHubSpecResource = brake.brake_hub_spec
			if w_spec.wheel_diameter_in < b_spec.min_wheel_diameter_in:
				errors.append(
					"BRAKE_CLEARANCE_MISMATCH: %s (%d\") too small for %s (min %d\")."
					% [wheels.display_name, w_spec.wheel_diameter_in, brake.display_name, b_spec.min_wheel_diameter_in]
				)
			elif not w_spec.clears_caliper_tiers.is_empty() and not w_spec.clears_caliper_tiers.has(int(b_spec.caliper_clearance_tier)):
				errors.append(
					"BRAKE_CLEARANCE_MISMATCH: %s spokes hit %s caliper."
					% [wheels.display_name, brake.display_name]
				)

	# 4. Parking brake drum clearance (170mm compact vs 190mm heavy rear hubs)
	if r_brakes != null and r_brakes.brake_hub_spec != null and r_knuckle != null and r_knuckle.brake_hub_spec != null:
		var brake_drum: int = r_brakes.brake_hub_spec.parking_brake_drum_mm
		var knuckle_drum: int = r_knuckle.brake_hub_spec.parking_brake_drum_mm
		if brake_drum > 0 and knuckle_drum > 0 and brake_drum != knuckle_drum:
			var has_hybrid: bool = provided_tags.has(&"part:170mm_hybrid_rotor") or provided_tags.has(&"kit:190mm_adapter_shoes")
			if not has_hybrid:
				errors.append(
					"PARKING_BRAKE_DRUM_MISMATCH: %s (%dmm drum) won't engage %s (%dmm shoes) without hybrid rotor or adapter shoes."
					% [r_brakes.display_name, brake_drum, r_knuckle.display_name, knuckle_drum]
				)
			else:
				warnings.append("WORKAROUND: Using hybrid rotor / adapter shoes for 170mm↔190mm parking brake drum.")

	# 5. Suspension lift advisories (bolt-on crossover lift struts etc.)
	for strut in [by_slot.get(CarPartResource.PartSlot.FRONT_STRUTS, null), by_slot.get(CarPartResource.PartSlot.REAR_STRUTS, null)]:
		if strut == null or strut.suspension_spec == null:
			continue
		for rec_tag in strut.suspension_spec.recommended_tags:
			if not provided_tags.has(rec_tag):
				warnings.append(
					"ADVISORY: %s recommends '%s' to keep rear wheels centered & camber in spec."
					% [strut.display_name, str(rec_tag)]
				)

	return {
		"valid": errors.is_empty(),
		"errors": errors,
		"warnings": warnings,
		"sketchy_mods": sketchy_mods,
		"rigidity_mult": rigidity_mult,
		"drivetrain_ratio_error": drivetrain_ratio_error,
	}
