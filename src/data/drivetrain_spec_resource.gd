class_name DrivetrainSpecResource
extends Resource

enum DriveLayout {
	AWD,
	FWD,
	RWD,
}

enum DiffType {
	OPEN,
	VISCOUS,
	ACTIVE_CENTER_LOCK,
	HELICAL_LSD,
	CLUTCH_2WAY,
	LOCKED_4X4,
	ON_DEMAND_AWD,
}

enum DiffHousing {
	NONE,
	COMPACT_160,
	HEAVY_180,
}

enum AxleInterface {
	NONE,
	MALE_STUB,
	FEMALE_CLIP,
	HEAVY_180_SPLINE,
}

@export var drive_layout: DriveLayout = DriveLayout.AWD
@export var diff_type: DiffType = DiffType.OPEN
@export var front_final_drive: float = 3.90
@export var transfer_drop_ratio: float = 1.0
@export var rear_final_drive: float = 3.90
@export var diff_housing: DiffHousing = DiffHousing.NONE
@export var axle_interface: AxleInterface = AxleInterface.NONE
@export_range(0.0, 1.0) var base_torque_split_front: float = 0.50
@export var viscous_locking_coeff: float = 0.0
@export var max_lock_torque_nm: float = 0.0
@export var front_lsd_bias_ratio: float = 1.0
@export var rear_lsd_bias_ratio: float = 1.0
@export var active_lock_controllable: bool = false
@export var unlock_on_handbrake: bool = false
@export_range(0.0, 1.0) var torque_steer_factor: float = 0.0
