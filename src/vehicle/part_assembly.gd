class_name PartAssembly
extends Node

signal parts_changed(validation_result: Dictionary)

@export var chassis_gen: CarPartResource.ChassisGen = CarPartResource.ChassisGen.BOREALIS_99

var installed_parts: Dictionary = {} # PartSlot -> CarPartResource
var last_validation: Dictionary = {}


func _ready() -> void:
	if installed_parts.is_empty():
		load_default_starter_build()


func load_default_starter_build() -> void:
	load_archetype_build(0)


func load_archetype_build(archetype: int) -> void:
	var tires: Array[CarPartResource] = PartCatalog.get_tire_presets()
	var struts: Array[CarPartResource] = PartCatalog.get_strut_presets()
	var active_tire: CarPartResource = get_part(CarPartResource.PartSlot.TIRES)
	if active_tire == null:
		active_tire = tires[1] # Sierra M+S All-Season default

	installed_parts.clear()
	match archetype:
		1: # Minami Compact '96 (FWD)
			chassis_gen = CarPartResource.ChassisGen.MINAMI_COMPACT
			installed_parts[CarPartResource.PartSlot.ENGINE] = PartCatalog.make_engine_i4_fwd()
			installed_parts[CarPartResource.PartSlot.TRANSMISSION] = PartCatalog.make_trans_for_layout(DrivetrainSpecResource.DriveLayout.FWD, 2)
			installed_parts[CarPartResource.PartSlot.FRONT_KNUCKLES] = PartCatalog.make_knuckle_160_5x100(false)
			installed_parts[CarPartResource.PartSlot.REAR_KNUCKLES] = PartCatalog.make_knuckle_160_5x100(true)
			installed_parts[CarPartResource.PartSlot.REAR_BRAKES] = PartCatalog.make_brakes_stock_rear()
			installed_parts[CarPartResource.PartSlot.FRONT_STRUTS] = struts[0]
			installed_parts[CarPartResource.PartSlot.REAR_STRUTS] = struts[0]
			installed_parts[CarPartResource.PartSlot.WHEELS] = PartCatalog.make_wheel_rally_16_5x100()
			installed_parts[CarPartResource.PartSlot.TIRES] = active_tire
		2: # Sutter Hauler '94 (RWD Pickup)
			chassis_gen = CarPartResource.ChassisGen.SUTTER_HAULER
			installed_parts[CarPartResource.PartSlot.ENGINE] = PartCatalog.make_engine_v6_truck()
			installed_parts[CarPartResource.PartSlot.TRANSMISSION] = PartCatalog.make_trans_for_layout(DrivetrainSpecResource.DriveLayout.RWD, 2)
			installed_parts[CarPartResource.PartSlot.REAR_DIFF] = PartCatalog.make_rear_diff_180_390()
			installed_parts[CarPartResource.PartSlot.REAR_AXLES] = PartCatalog.make_rear_axles_180()
			installed_parts[CarPartResource.PartSlot.FRONT_KNUCKLES] = PartCatalog.make_knuckle_180_5x114(false)
			installed_parts[CarPartResource.PartSlot.REAR_KNUCKLES] = PartCatalog.make_knuckle_180_5x114(true)
			installed_parts[CarPartResource.PartSlot.REAR_BRAKES] = PartCatalog.make_brakes_stock_rear()
			installed_parts[CarPartResource.PartSlot.FRONT_STRUTS] = struts[1] # Pickup ride height
			installed_parts[CarPartResource.PartSlot.REAR_STRUTS] = struts[1]
			installed_parts[CarPartResource.PartSlot.WHEELS] = PartCatalog.make_wheel_forged_17_5x114()
			installed_parts[CarPartResource.PartSlot.TIRES] = active_tire
		_: # Hoshino Borealis '99 (AWD)
			chassis_gen = CarPartResource.ChassisGen.BOREALIS_99
			installed_parts[CarPartResource.PartSlot.ENGINE] = PartCatalog.make_engine_b4_turbo()
			installed_parts[CarPartResource.PartSlot.CROSSMEMBER] = PartCatalog.make_crossmember_turbo()
			installed_parts[CarPartResource.PartSlot.TRANSMISSION] = PartCatalog.make_trans_for_layout(DrivetrainSpecResource.DriveLayout.AWD, 1)
			installed_parts[CarPartResource.PartSlot.REAR_DIFF] = PartCatalog.make_rear_diff_160_3545()
			installed_parts[CarPartResource.PartSlot.REAR_AXLES] = PartCatalog.make_rear_axles_160()
			installed_parts[CarPartResource.PartSlot.FRONT_KNUCKLES] = PartCatalog.make_knuckle_160_5x100(false)
			installed_parts[CarPartResource.PartSlot.REAR_KNUCKLES] = PartCatalog.make_knuckle_160_5x100(true)
			installed_parts[CarPartResource.PartSlot.REAR_BRAKES] = PartCatalog.make_brakes_stock_rear()
			installed_parts[CarPartResource.PartSlot.FRONT_STRUTS] = struts[0]
			installed_parts[CarPartResource.PartSlot.REAR_STRUTS] = struts[0]
			installed_parts[CarPartResource.PartSlot.WHEELS] = PartCatalog.make_wheel_rally_16_5x100()
			installed_parts[CarPartResource.PartSlot.TIRES] = active_tire
	revalidate()


func swap_part(part: CarPartResource, auto_match_companion: bool = false) -> void:
	if part == null:
		return
	installed_parts[part.slot] = part
	if auto_match_companion and part.slot == CarPartResource.PartSlot.TRANSMISSION and part.drivetrain_spec != null:
		if part.drivetrain_spec.drive_layout == DrivetrainSpecResource.DriveLayout.AWD:
			if part.drivetrain_spec.diff_type == DrivetrainSpecResource.DiffType.ACTIVE_CENTER_LOCK:
				installed_parts[CarPartResource.PartSlot.REAR_DIFF] = PartCatalog.make_rear_diff_180_390()
				installed_parts[CarPartResource.PartSlot.REAR_AXLES] = PartCatalog.make_rear_axles_180()
			elif part.drivetrain_spec.diff_type == DrivetrainSpecResource.DiffType.VISCOUS:
				installed_parts[CarPartResource.PartSlot.REAR_DIFF] = PartCatalog.make_rear_diff_160_3545()
				installed_parts[CarPartResource.PartSlot.REAR_AXLES] = PartCatalog.make_rear_axles_160()
			else:
				installed_parts[CarPartResource.PartSlot.REAR_DIFF] = PartCatalog.make_rear_diff_160_390()
				installed_parts[CarPartResource.PartSlot.REAR_AXLES] = PartCatalog.make_rear_axles_160()
	if part.slot == CarPartResource.PartSlot.FRONT_STRUTS:
		installed_parts[CarPartResource.PartSlot.REAR_STRUTS] = part
	revalidate()


func get_part(slot: CarPartResource.PartSlot) -> CarPartResource:
	return installed_parts.get(slot, null) as CarPartResource


func get_all_parts() -> Array[CarPartResource]:
	var arr: Array[CarPartResource] = []
	for p in installed_parts.values():
		if p != null:
			arr.append(p as CarPartResource)
	return arr


func get_active_tire() -> TireCompoundResource:
	var p: CarPartResource = get_part(CarPartResource.PartSlot.TIRES)
	return p.tire_spec if p != null else null


func get_active_drivetrain() -> DrivetrainSpecResource:
	var p: CarPartResource = get_part(CarPartResource.PartSlot.TRANSMISSION)
	return p.drivetrain_spec if p != null else null


func get_active_suspension() -> SuspensionSpecResource:
	var p: CarPartResource = get_part(CarPartResource.PartSlot.FRONT_STRUTS)
	return p.suspension_spec if p != null else null


func get_active_engine() -> EngineSpecResource:
	var p: CarPartResource = get_part(CarPartResource.PartSlot.ENGINE)
	return p.engine_spec if p != null else null


func revalidate() -> Dictionary:
	last_validation = FitmentValidator.validate_build(get_all_parts(), int(chassis_gen))
	parts_changed.emit(last_validation)
	return last_validation
