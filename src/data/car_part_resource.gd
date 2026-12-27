class_name CarPartResource
extends Resource

enum PartSlot {
	CHASSIS,
	ENGINE,
	CROSSMEMBER,
	TRANSMISSION,
	CENTER_DIFF,
	REAR_DIFF,
	FRONT_AXLES,
	REAR_AXLES,
	FRONT_KNUCKLES,
	REAR_KNUCKLES,
	FRONT_BRAKES,
	REAR_BRAKES,
	FRONT_STRUTS,
	REAR_STRUTS,
	WHEELS,
	TIRES,
}

enum ChassisGen {
	BOREALIS_99,
	BOREALIS_02,
	TIMBERLINE_04,
	MINAMI_COMPACT,
	SUTTER_HAULER,
}

@export var id: StringName = &""
@export var display_name: String = ""
@export var slot: PartSlot = PartSlot.TIRES
@export var era_years: String = "1994-2007"
@export_multiline var flavor_notes: String = ""
@export var street_value_usd: int = 0

@export_group("Physical & UX")
@export var mass_kg: float = 10.0
@export var com_offset_local: Vector3 = Vector3.ZERO
@export var requires_hoist: bool = false
@export var socket_size_mm: int = 14
@export var fastener_count: int = 4
@export var torque_spec_nm: float = 55.0
@export var magnetic_tray_group: StringName = &"general"
@export var mesh_scene: PackedScene

@export_group("Fitment Graph")
@export var compatible_chassis: Array[int] = []
@export var provides_tags: Array[StringName] = []
@export var requires_tags: Array[StringName] = []
@export var conflicts_tags: Array[StringName] = []
@export var workarounds: Array[FitmentWorkaroundResource] = []

@export_group("Mechanical Spec Payload")
@export var engine_spec: EngineSpecResource
@export var drivetrain_spec: DrivetrainSpecResource
@export var brake_hub_spec: BrakeHubSpecResource
@export var suspension_spec: SuspensionSpecResource
@export var tire_spec: TireCompoundResource
