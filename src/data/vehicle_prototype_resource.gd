class_name VehiclePrototypeResource
extends Resource

@export var id: StringName = &""
@export var display_name: String = ""
@export var category_tag: String = ""
@export_multiline var flavor_blurb: String = ""

@export_group("Chassis & Handling")
@export var mass_kg: float = 1340.0
@export var center_of_mass: Vector3 = Vector3(0.0, -0.18, -0.12)
@export var track_half_x: float = 0.82
@export var wheelbase_half_z: float = 1.28
@export var wheel_mount_y: float = 0.16
@export var max_steer_low_deg: float = 34.0
@export var max_steer_high_deg: float = 14.5
@export var aero_drag_coeff: float = 0.44
@export var countersteer_assist: float = 0.28

@export_group("Specs & Visual")
@export var engine_spec: EngineSpecResource
@export var drivetrain_spec: DrivetrainSpecResource
@export var suspension_spec: SuspensionSpecResource
@export var default_tire_idx: int = 1
@export var body_scene_path: String = ""
