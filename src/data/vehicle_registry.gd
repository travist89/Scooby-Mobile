class_name VehicleRegistry
extends RefCounted

const PROTOTYPE_PATHS: Array[String] = [
	"res://data/vehicles/fwd_compact_hatch.tres",
	"res://data/vehicles/fwd_hot_hatch.tres",
	"res://data/vehicles/rwd_drift_coupe.tres",
	"res://data/vehicles/rwd_muscle_sedan.tres",
	"res://data/vehicles/rwd_pickup_truck.tres",
	"res://data/vehicles/awd_4x4_part_time_truck.tres",
	"res://data/vehicles/awd_open_commuter.tres",
	"res://data/vehicles/awd_viscous_rally.tres",
	"res://data/vehicles/awd_active_lock_rally.tres",
	"res://data/vehicles/awd_ondemand_crossover.tres",
]

const DEFAULT_INDEX: int = 7 # Hoshino Borealis Turbo '02 (AWD Viscous 1.1:1)


static func get_all() -> Array[VehiclePrototypeResource]:
	var out: Array[VehiclePrototypeResource] = []
	for path in PROTOTYPE_PATHS:
		var res := load(path) as VehiclePrototypeResource
		if res != null:
			out.append(res)
	return out


static func get_by_index(idx: int) -> VehiclePrototypeResource:
	var all: Array[VehiclePrototypeResource] = get_all()
	if all.is_empty():
		return null
	return all[clampi(idx, 0, all.size() - 1)]


static func count() -> int:
	return PROTOTYPE_PATHS.size()
