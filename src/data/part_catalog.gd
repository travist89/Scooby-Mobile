class_name PartCatalog
extends RefCounted

const SURFACE_DRY: String = "res://data/surfaces/dry_asphalt.tres"
const SURFACE_WET: String = "res://data/surfaces/wet_puddle.tres"
const SURFACE_SLUSH: String = "res://data/surfaces/slush_ridge.tres"
const SURFACE_MUD: String = "res://data/surfaces/mud_bog.tres"
const SURFACE_SNOW: String = "res://data/surfaces/packed_snow.tres"
const SURFACE_ICE: String = "res://data/surfaces/black_ice.tres"
const SURFACE_DIRT: String = "res://data/surfaces/dirt_gravel.tres"

const TIRE_SUMMER: String = "res://data/parts/tires/tire_summer.tres"
const TIRE_ALL_SEASON: String = "res://data/parts/tires/tire_all_season_ms.tres"
const TIRE_WINTER: String = "res://data/parts/tires/tire_winter.tres"

const DIFF_AWD_OPEN: String = "res://data/parts/drivetrain/diff_open_na.tres"
const DIFF_AWD_VISCOUS: String = "res://data/parts/drivetrain/diff_viscous_5mt.tres"
const DIFF_AWD_ACTIVE: String = "res://data/parts/drivetrain/diff_active_lock_6mt.tres"
const DIFF_FWD_HELICAL: String = "res://data/parts/drivetrain/diff_fwd_helical_5mt.tres"
const DIFF_RWD_CLUTCH: String = "res://data/parts/drivetrain/diff_rwd_clutch_5mt.tres"

const STRUTS_STOCK: String = "res://data/parts/suspension/struts_stock_rally.tres"
const STRUTS_TIMBERLINE_LIFT: String = "res://data/parts/suspension/struts_timberline_lift.tres"


static func get_tire_presets() -> Array[CarPartResource]:
	return [
		load(TIRE_SUMMER) as CarPartResource,
		load(TIRE_ALL_SEASON) as CarPartResource,
		load(TIRE_WINTER) as CarPartResource,
	]


static func get_diff_presets() -> Array[CarPartResource]:
	return [
		load(DIFF_AWD_OPEN) as CarPartResource,
		load(DIFF_AWD_VISCOUS) as CarPartResource,
		load(DIFF_AWD_ACTIVE) as CarPartResource,
	]


static func get_strut_presets() -> Array[CarPartResource]:
	return [
		load(STRUTS_STOCK) as CarPartResource,
		load(STRUTS_TIMBERLINE_LIFT) as CarPartResource,
	]


static func make_trans_for_layout(layout: int, tier_idx: int) -> CarPartResource:
	# tier_idx: 0 = Open, 1 = Viscous, 2 = Sport LSD / Active Center Lock
	if layout == DrivetrainSpecResource.DriveLayout.AWD:
		return get_diff_presets()[clampi(tier_idx, 0, 2)]

	if layout == DrivetrainSpecResource.DriveLayout.FWD:
		var base := (load(DIFF_FWD_HELICAL) as CarPartResource).duplicate(true) as CarPartResource
		var spec: DrivetrainSpecResource = base.drivetrain_spec
		if tier_idx == 0:
			base.id = &"trans_fwd_open_5mt"
			base.display_name = "Compact 5MT FWD (Open Diff)"
			spec.diff_type = DrivetrainSpecResource.DiffType.OPEN
			spec.front_lsd_bias_ratio = 1.0
			spec.torque_steer_factor = 0.08
		elif tier_idx == 1:
			base.id = &"trans_fwd_viscous_5mt"
			base.display_name = "Compact 5MT FWD (Viscous LSD)"
			spec.diff_type = DrivetrainSpecResource.DiffType.VISCOUS
			spec.viscous_locking_coeff = 24.0
			spec.max_lock_torque_nm = 320.0
			spec.torque_steer_factor = 0.16
		return base

	# RWD layout (Sutter Hauler)
	var rbase := (load(DIFF_RWD_CLUTCH) as CarPartResource).duplicate(true) as CarPartResource
	var rspec: DrivetrainSpecResource = rbase.drivetrain_spec
	if tier_idx == 0:
		rbase.id = &"trans_rwd_open_5mt"
		rbase.display_name = "Hauler 5MT RWD (Open Diff)"
		rspec.diff_type = DrivetrainSpecResource.DiffType.OPEN
		rspec.rear_lsd_bias_ratio = 1.0
	elif tier_idx == 1:
		rbase.id = &"trans_rwd_viscous_5mt"
		rbase.display_name = "Hauler 5MT RWD (Viscous LSD)"
		rspec.diff_type = DrivetrainSpecResource.DiffType.VISCOUS
		rspec.viscous_locking_coeff = 30.0
		rspec.max_lock_torque_nm = 420.0
	return rbase


static func make_rear_diff_160_3545() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"rear_diff_160_3545"
	p.display_name = "Compact-160 Rear Diff (3.545 VLSD)"
	p.slot = CarPartResource.PartSlot.REAR_DIFF
	p.era_years = "1998-2005"
	p.flavor_notes = "Matches the Sport 5MT 3.90 / 1.1:1 transfer drop-gear ratio."
	p.street_value_usd = 280
	p.mass_kg = 24.0
	p.requires_hoist = true
	p.socket_size_mm = 14
	p.fastener_count = 6
	p.torque_spec_nm = 69.0
	p.compatible_chassis = [CarPartResource.ChassisGen.BOREALIS_99, CarPartResource.ChassisGen.BOREALIS_02, CarPartResource.ChassisGen.TIMBERLINE_04]
	p.provides_tags = [&"housing:compact_160"]
	var spec := DrivetrainSpecResource.new()
	spec.diff_type = DrivetrainSpecResource.DiffType.VISCOUS
	spec.rear_final_drive = 3.545
	spec.diff_housing = DrivetrainSpecResource.DiffHousing.COMPACT_160
	spec.axle_interface = DrivetrainSpecResource.AxleInterface.FEMALE_CLIP
	spec.rear_lsd_bias_ratio = 1.9
	p.drivetrain_spec = spec
	return p


static func make_rear_diff_160_390() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"rear_diff_160_390"
	p.display_name = "Compact-160 Rear Diff (3.900 Open)"
	p.slot = CarPartResource.PartSlot.REAR_DIFF
	p.era_years = "1994-2001"
	p.flavor_notes = "Stock NA 3.90 rear. Matches Open 5MT — cooks a Sport 5MT viscous coupler if you forget the 1.1:1 drop gear!"
	p.street_value_usd = 160
	p.mass_kg = 23.0
	p.requires_hoist = true
	p.socket_size_mm = 14
	p.fastener_count = 6
	p.torque_spec_nm = 69.0
	p.compatible_chassis = [CarPartResource.ChassisGen.BOREALIS_99, CarPartResource.ChassisGen.BOREALIS_02, CarPartResource.ChassisGen.TIMBERLINE_04]
	p.provides_tags = [&"housing:compact_160"]
	var spec := DrivetrainSpecResource.new()
	spec.diff_type = DrivetrainSpecResource.DiffType.OPEN
	spec.rear_final_drive = 3.90
	spec.diff_housing = DrivetrainSpecResource.DiffHousing.COMPACT_160
	spec.axle_interface = DrivetrainSpecResource.AxleInterface.MALE_STUB
	p.drivetrain_spec = spec
	return p


static func make_rear_diff_180_390() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"rear_diff_180_390"
	p.display_name = "Heavy-180 Rear Diff (3.900 Helical)"
	p.slot = CarPartResource.PartSlot.REAR_DIFF
	p.era_years = "2003-2007"
	p.flavor_notes = "Beefy rally rear pumpkin. Needs Heavy-180 axles & 190mm hubs."
	p.street_value_usd = 750
	p.mass_kg = 32.0
	p.requires_hoist = true
	p.socket_size_mm = 17
	p.fastener_count = 6
	p.torque_spec_nm = 80.0
	p.compatible_chassis = [CarPartResource.ChassisGen.BOREALIS_99, CarPartResource.ChassisGen.BOREALIS_02, CarPartResource.ChassisGen.TIMBERLINE_04]
	p.provides_tags = [&"housing:heavy_180"]
	var spec := DrivetrainSpecResource.new()
	spec.diff_type = DrivetrainSpecResource.DiffType.HELICAL_LSD
	spec.rear_final_drive = 3.90
	spec.diff_housing = DrivetrainSpecResource.DiffHousing.HEAVY_180
	spec.axle_interface = DrivetrainSpecResource.AxleInterface.HEAVY_180_SPLINE
	spec.rear_lsd_bias_ratio = 3.2
	p.drivetrain_spec = spec
	return p


static func make_rear_axles_160() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"axles_compact_160"
	p.display_name = "Compact-160 Rear Half-Shafts"
	p.slot = CarPartResource.PartSlot.REAR_AXLES
	p.socket_size_mm = 32
	p.fastener_count = 2
	p.torque_spec_nm = 190.0
	var spec := DrivetrainSpecResource.new()
	spec.diff_housing = DrivetrainSpecResource.DiffHousing.COMPACT_160
	spec.axle_interface = DrivetrainSpecResource.AxleInterface.FEMALE_CLIP
	p.drivetrain_spec = spec
	return p


static func make_rear_axles_180() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"axles_heavy_180"
	p.display_name = "Heavy-180 Rear Half-Shafts"
	p.slot = CarPartResource.PartSlot.REAR_AXLES
	p.socket_size_mm = 32
	p.fastener_count = 2
	p.torque_spec_nm = 220.0
	var spec := DrivetrainSpecResource.new()
	spec.diff_housing = DrivetrainSpecResource.DiffHousing.HEAVY_180
	spec.axle_interface = DrivetrainSpecResource.AxleInterface.HEAVY_180_SPLINE
	p.drivetrain_spec = spec
	return p


static func make_engine_b4_turbo() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"engine_b4_20t"
	p.display_name = "B4-20T 2.0L Flat-4 Turbo"
	p.slot = CarPartResource.PartSlot.ENGINE
	p.era_years = "1998-2005"
	p.flavor_notes = "227 hp of unequal-length flat-4 thrum. Needs turbo up-pipe clearance!"
	p.street_value_usd = 1400
	p.mass_kg = 148.0
	p.requires_hoist = true
	p.socket_size_mm = 14
	p.fastener_count = 8
	p.torque_spec_nm = 50.0
	p.magnetic_tray_group = &"engine_bay"
	p.compatible_chassis = [CarPartResource.ChassisGen.BOREALIS_99, CarPartResource.ChassisGen.BOREALIS_02, CarPartResource.ChassisGen.TIMBERLINE_04]
	p.provides_tags = [&"engine:turbo"]
	p.requires_tags = [&"clearance:turbo_uppipe"]
	var wa := FitmentWorkaroundResource.new()
	wa.missing_tag = &"clearance:turbo_uppipe"
	wa.alternative_tag = &"mod:notched_na_crossmember"
	wa.is_sketchy_mod = true
	wa.label = "Angle-grinder notch NA crossmember for up-pipe"
	wa.rigidity_multiplier = 0.85
	wa.reliability_penalty = 0.18
	wa.advisory_warning = "Front subframe rigidity -15%; welds rattle over Penn Valley washboard!"
	p.workarounds = [wa]
	var eng := EngineSpecResource.new()
	eng.peak_torque_nm = 305.0
	eng.peak_torque_rpm = 4000.0
	eng.redline_rpm = 7200.0
	eng.is_turbo = true
	p.engine_spec = eng
	return p


static func make_engine_i4_fwd() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"engine_i4_16v"
	p.display_name = "I4-16V 1.6L High-Rev NA"
	p.slot = CarPartResource.PartSlot.ENGINE
	p.era_years = "1994-2002"
	p.flavor_notes = "Screams to 8,000 RPM and gets 36 MPG. Featherlight nose makes FWD trail-braking hilarious."
	p.street_value_usd = 620
	p.mass_kg = 108.0
	p.requires_hoist = true
	p.socket_size_mm = 12
	p.fastener_count = 6
	p.torque_spec_nm = 44.0
	p.compatible_chassis = [CarPartResource.ChassisGen.MINAMI_COMPACT]
	p.provides_tags = [&"engine:na_i4"]
	var eng := EngineSpecResource.new()
	eng.peak_torque_nm = 205.0
	eng.peak_torque_rpm = 5600.0
	eng.redline_rpm = 8000.0
	eng.is_turbo = false
	eng.exhaust_pitch = 1.35
	p.engine_spec = eng
	return p


static func make_engine_v6_truck() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"engine_v6_3400"
	p.display_name = "V6-3400 Foothills Torque"
	p.slot = CarPartResource.PartSlot.ENGINE
	p.era_years = "1992-2004"
	p.flavor_notes = "Lazy low-end grunt built for hauling firewood, broken motors, and sideways exits from the tavern parking lot."
	p.street_value_usd = 980
	p.mass_kg = 186.0
	p.requires_hoist = true
	p.socket_size_mm = 14
	p.fastener_count = 8
	p.torque_spec_nm = 58.0
	p.compatible_chassis = [CarPartResource.ChassisGen.SUTTER_HAULER]
	p.provides_tags = [&"engine:v6_truck"]
	var eng := EngineSpecResource.new()
	eng.peak_torque_nm = 345.0
	eng.peak_torque_rpm = 3100.0
	eng.redline_rpm = 5600.0
	eng.is_turbo = false
	eng.exhaust_pitch = 0.78
	p.engine_spec = eng
	return p


static func make_crossmember_na() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"crossmember_na_base"
	p.display_name = "NA Base Front Crossmember"
	p.slot = CarPartResource.PartSlot.CROSSMEMBER
	p.era_years = "1994-2001"
	p.socket_size_mm = 17
	p.fastener_count = 4
	p.torque_spec_nm = 105.0
	p.provides_tags = [&"crossmember:na"]
	return p


static func make_crossmember_na_notched() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"crossmember_na_notched"
	p.display_name = "Notched NA Crossmember (Backyard Cut)"
	p.slot = CarPartResource.PartSlot.CROSSMEMBER
	p.era_years = "1994-2001"
	p.flavor_notes = "Billy's cutoff-wheel special. Smells like burnt rattle-can paint and passes zero inspections."
	p.socket_size_mm = 17
	p.fastener_count = 4
	p.torque_spec_nm = 95.0
	p.provides_tags = [&"crossmember:na", &"mod:notched_na_crossmember"]
	return p


static func make_crossmember_turbo() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"crossmember_turbo_spec"
	p.display_name = "Turbo Front Crossmember"
	p.slot = CarPartResource.PartSlot.CROSSMEMBER
	p.era_years = "1998-2007"
	p.socket_size_mm = 17
	p.fastener_count = 4
	p.torque_spec_nm = 105.0
	p.provides_tags = [&"crossmember:turbo", &"clearance:turbo_uppipe"]
	return p


static func make_knuckle_160_5x100(is_rear: bool = false) -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"knuckle_160_5x100_rear" if is_rear else &"knuckle_160_5x100_front"
	p.display_name = "5x100 Rear Knuckle (170mm)" if is_rear else "5x100 Front Knuckle"
	p.slot = CarPartResource.PartSlot.REAR_KNUCKLES if is_rear else CarPartResource.PartSlot.FRONT_KNUCKLES
	p.socket_size_mm = 19
	p.fastener_count = 4
	p.torque_spec_nm = 135.0
	var spec := BrakeHubSpecResource.new()
	spec.lug_pattern = BrakeHubSpecResource.LugPattern.PCD_5X100
	spec.parking_brake_drum_mm = 170 if is_rear else 0
	p.brake_hub_spec = spec
	return p


static func make_knuckle_180_5x114(is_rear: bool = false) -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"knuckle_180_5x114_rear" if is_rear else &"knuckle_180_5x114_front"
	p.display_name = "5x114.3 Heavy Rear Knuckle (190mm)" if is_rear else "5x114.3 Heavy Front Knuckle"
	p.slot = CarPartResource.PartSlot.REAR_KNUCKLES if is_rear else CarPartResource.PartSlot.FRONT_KNUCKLES
	p.socket_size_mm = 19
	p.fastener_count = 4
	p.torque_spec_nm = 145.0
	var spec := BrakeHubSpecResource.new()
	spec.lug_pattern = BrakeHubSpecResource.LugPattern.PCD_5X114_3
	spec.parking_brake_drum_mm = 190 if is_rear else 0
	p.brake_hub_spec = spec
	return p


static func make_brakes_big4pot_rear() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"brakes_big4_gold_rear"
	p.display_name = "Gold Big-4 Rear Calipers (190mm)"
	p.slot = CarPartResource.PartSlot.REAR_BRAKES
	p.era_years = "2003-2007"
	p.socket_size_mm = 14
	p.fastener_count = 4
	p.torque_spec_nm = 65.0
	var spec := BrakeHubSpecResource.new()
	spec.parking_brake_drum_mm = 190
	spec.caliper_clearance_tier = BrakeHubSpecResource.CaliperTier.BIG_4POT_GOLD
	spec.min_wheel_diameter_in = 17
	p.brake_hub_spec = spec
	return p


static func make_brakes_stock_rear() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"brakes_slider_rear_170"
	p.display_name = "Stock Single-Piston Rear (170mm)"
	p.slot = CarPartResource.PartSlot.REAR_BRAKES
	p.socket_size_mm = 14
	p.fastener_count = 4
	p.torque_spec_nm = 52.0
	var spec := BrakeHubSpecResource.new()
	spec.parking_brake_drum_mm = 170
	spec.caliper_clearance_tier = BrakeHubSpecResource.CaliperTier.STANDARD_SLIDER
	spec.min_wheel_diameter_in = 15
	p.brake_hub_spec = spec
	return p


static func make_wheel_rally_16_5x100() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"wheel_rally_16_5x100"
	p.display_name = "Rally 16x6.5 Alloy (5x100)"
	p.slot = CarPartResource.PartSlot.WHEELS
	p.socket_size_mm = 19
	p.fastener_count = 20
	p.torque_spec_nm = 100.0
	var spec := BrakeHubSpecResource.new()
	spec.lug_pattern = BrakeHubSpecResource.LugPattern.PCD_5X100
	spec.wheel_diameter_in = 16
	spec.clears_caliper_tiers = [
		BrakeHubSpecResource.CaliperTier.STANDARD_SLIDER,
		BrakeHubSpecResource.CaliperTier.SPORT_4POT_2POT,
	]
	p.brake_hub_spec = spec
	return p


static func make_wheel_forged_17_5x114() -> CarPartResource:
	var p := CarPartResource.new()
	p.id = &"wheel_forged_17_5x114"
	p.display_name = "Forged Mesh 17x8 (5x114.3)"
	p.slot = CarPartResource.PartSlot.WHEELS
	p.socket_size_mm = 19
	p.fastener_count = 20
	p.torque_spec_nm = 100.0
	var spec := BrakeHubSpecResource.new()
	spec.lug_pattern = BrakeHubSpecResource.LugPattern.PCD_5X114_3
	spec.wheel_diameter_in = 17
	spec.clears_caliper_tiers = [
		BrakeHubSpecResource.CaliperTier.STANDARD_SLIDER,
		BrakeHubSpecResource.CaliperTier.SPORT_4POT_2POT,
		BrakeHubSpecResource.CaliperTier.BIG_4POT_GOLD,
	]
	p.brake_hub_spec = spec
	return p
