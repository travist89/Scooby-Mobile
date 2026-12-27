class_name SurfaceZone
extends Node

@export var surface_material: SurfaceMaterialResource
@export var fluid_depth_m: float = 0.0


func _ready() -> void:
	var p: Node = get_parent()
	if p != null and surface_material != null:
		p.set_meta("surface_material", surface_material)
		if fluid_depth_m > 0.0:
			p.set_meta("fluid_depth_m", fluid_depth_m)
		elif surface_material.fluid_depth_m > 0.0:
			p.set_meta("fluid_depth_m", surface_material.fluid_depth_m)
