class_name PlayerController
extends CharacterBody3D

const WALK_SPEED: float = 4.8
const GRAVITY: float = 18.0
const MOUSE_SENS: float = 0.0024

@onready var head_pivot: Node3D = $HeadPivot
@onready var interact_ray: RayCast3D = $HeadPivot/InteractRay

var is_active: bool = false
var _pitch: float = 0.0


func _ready() -> void:
	collision_layer = 8 # Layer 4: PlayerBody
	collision_mask = 1 | 2 # WorldRoad | VehicleChassis
	if interact_ray != null:
		interact_ray.collision_mask = 16 # Layer 5: Interactable
		interact_ray.target_position = Vector3(0.0, 0.0, -3.2)
	set_active(false)


func set_active(active: bool) -> void:
	is_active = active
	visible = active
	set_physics_process(active)
	set_process_unhandled_input(active)
	var col := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col != null:
		col.disabled = not active


func place_beside_vehicle(vehicle: Node3D) -> void:
	if vehicle == null:
		return
	var door_pos: Vector3 = vehicle.global_position - vehicle.global_basis.x * 2.1 + Vector3.UP * 0.85
	global_position = door_pos
	velocity = Vector3.ZERO
	# Look toward the vehicle
	var to_car: Vector3 = vehicle.global_position - global_position
	to_car.y = 0.0
	if to_car.length_squared() > 0.01:
		rotation.y = atan2(-to_car.x, -to_car.z)
	_pitch = 0.0
	if head_pivot != null:
		head_pivot.rotation.x = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not is_active:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENS)
		_pitch = clampf(_pitch - event.relative.y * MOUSE_SENS, -1.2, 1.2)
		if head_pivot != null:
			head_pivot.rotation.x = _pitch


func _physics_process(dt: float) -> void:
	if not is_active:
		return
	if not is_on_floor():
		velocity.y -= GRAVITY * dt

	var move_fwd: float = Input.get_action_strength("throttle") - Input.get_action_strength("brake")
	var move_side: float = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
	var dir: Vector3 = (-global_basis.z * move_fwd + global_basis.x * move_side)
	dir.y = 0.0
	if dir.length_squared() > 1.0:
		dir = dir.normalized()

	velocity.x = dir.x * WALK_SPEED
	velocity.z = dir.z * WALK_SPEED
	move_and_slide()


func get_looked_interactable() -> Node:
	if not is_active or interact_ray == null:
		return null
	interact_ray.force_raycast_update()
	if interact_ray.is_colliding():
		return interact_ray.get_collider() as Node
	return null
