class_name SurfaceMaterialResource
extends Resource

enum SurfaceType {
	DRY_ASPHALT,
	WET_PUDDLE,
	SLUSH_RIDGE,
	MUD_BOG,
	PACKED_SNOW,
	BLACK_ICE,
	DIRT_GRAVEL,
}

@export var surface_type: SurfaceType = SurfaceType.DRY_ASPHALT
@export var display_name: String = "Dry Asphalt"
@export var base_mu_long: float = 1.05
@export var base_mu_lat: float = 1.08
@export var rolling_resistance: float = 0.015
@export var viscous_drag_coeff: float = 0.0
@export var lateral_rut_pull: float = 0.0
@export_range(0.0, 1.0) var hydroplane_susceptibility: float = 0.0
@export var peak_slip_angle_scale: float = 1.0
@export_range(0.05, 0.85) var slip_falloff: float = 0.18
@export var fluid_depth_m: float = 0.0
@export var debug_color: Color = Color(0.28, 0.29, 0.31, 1.0)
