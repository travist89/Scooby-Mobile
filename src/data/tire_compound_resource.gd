class_name TireCompoundResource
extends Resource

@export var compound_id: StringName = &"summer"
@export var display_name: String = "Summer Performance"
@export var radius_m: float = 0.325
@export var width_m: float = 0.215
@export var grip_dry: float = 1.06
@export var grip_wet: float = 0.78
@export var grip_slush: float = 0.42
@export var grip_mud: float = 0.38
@export var grip_snow: float = 0.32
@export var grip_ice: float = 0.58
@export var grip_dirt: float = 0.90
@export var peak_slip_ratio: float = 0.14
@export var peak_slip_angle_deg: float = 8.5
@export_range(0.1, 0.7) var tread_void_ratio: float = 0.22
@export var hydroplane_speed_mps: float = 15.0
@export var sidewall_color: Color = Color(0.95, 0.32, 0.20, 1.0)


func get_grip_multiplier(surface_type: int) -> float:
	match surface_type:
		SurfaceMaterialResource.SurfaceType.DRY_ASPHALT:
			return grip_dry
		SurfaceMaterialResource.SurfaceType.WET_PUDDLE:
			return grip_wet
		SurfaceMaterialResource.SurfaceType.SLUSH_RIDGE:
			return grip_slush
		SurfaceMaterialResource.SurfaceType.MUD_BOG:
			return grip_mud
		SurfaceMaterialResource.SurfaceType.PACKED_SNOW:
			return grip_snow
		SurfaceMaterialResource.SurfaceType.BLACK_ICE:
			return grip_ice
		SurfaceMaterialResource.SurfaceType.DIRT_GRAVEL:
			return grip_dirt
		_:
			return grip_dry
