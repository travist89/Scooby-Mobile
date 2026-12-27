class_name CameraDirector
extends Node3D

enum DriveCamera {
	CHASE_DRIFT,
	COCKPIT,
	HOOD,
}

@export var vehicle: RallyVehicle
@export var player: PlayerController
@export var npc_dale: Node3D
@export var player_vitals: PlayerVitals

@onready var camera: Camera3D = $Camera3D

var drive_cam_mode: DriveCamera = DriveCamera.CHASE_DRIFT
var active_mode: int = PlayerModeManager.Mode.DRIVING

var _chase_yaw: float = 0.0
var _sway_time: float = 0.0


func _ready() -> void:
	if vehicle != null:
		_chase_yaw = vehicle.global_rotation.y
	if camera != null:
		camera.current = true
		camera.fov = 72.0


func set_mode(mode: int) -> void:
	active_mode = mode


func cycle_drive_camera() -> void:
	drive_cam_mode = ((int(drive_cam_mode) + 1) % 3) as DriveCamera


func get_drive_cam_label() -> String:
	match drive_cam_mode:
		DriveCamera.CHASE_DRIFT:
			return "Chase (Rally)"
		DriveCamera.COCKPIT:
			return "Cockpit"
		DriveCamera.HOOD:
			return "Hood"
		_:
			return "Chase"


func _process(dt: float) -> void:
	if camera == null:
		return

	var target_tf: Transform3D = camera.global_transform
	var target_fov: float = 72.0
	var lerp_speed: float = 10.0

	match active_mode:
		PlayerModeManager.Mode.DRIVING:
			if vehicle != null:
				match drive_cam_mode:
					DriveCamera.CHASE_DRIFT:
						# DiRT Rally drift chase cam blends car heading with velocity heading!
						var car_yaw: float = vehicle.global_rotation.y
						var desired_yaw: float = car_yaw
						var horiz_vel := Vector3(vehicle.linear_velocity.x, 0.0, vehicle.linear_velocity.z)
						if horiz_vel.length() > 4.5:
							var vel_yaw: float = atan2(-horiz_vel.x, -horiz_vel.z)
							var diff: float = wrapf(vel_yaw - car_yaw, -PI, PI)
							# Blend 35% toward drift travel direction so slides look epic and stay readable
							desired_yaw = car_yaw + clampf(diff, -0.85, 0.85) * 0.35
						_chase_yaw = lerp_angle(_chase_yaw, desired_yaw, minf(1.0, dt * 5.8))
						var cam_basis := Basis(Vector3.UP, _chase_yaw)
						var speed_pullback: float = clampf(vehicle.get_speed_mps() * 0.045, 0.0, 1.5)
						var cam_pos: Vector3 = vehicle.global_position + cam_basis * Vector3(0.0, 2.35 + speed_pullback * 0.15, 6.2 + speed_pullback)
						var look_target: Vector3 = vehicle.global_position + Vector3.UP * 0.85 - vehicle.global_basis.z * 2.2
						target_tf = Transform3D(Basis.looking_at(look_target - cam_pos, Vector3.UP), cam_pos)
						target_fov = clampf(70.0 + vehicle.get_speed_mps() * 0.42, 70.0, 86.0)
						lerp_speed = 11.0
					DriveCamera.COCKPIT:
						var cp_pos: Vector3 = vehicle.global_position + vehicle.global_basis * Vector3(-0.36, 0.92, -0.05)
						var cp_look: Vector3 = vehicle.global_position + vehicle.global_basis * Vector3(-0.30, 0.85, -8.0)
						target_tf = Transform3D(Basis.looking_at(cp_look - cp_pos, vehicle.global_basis.y), cp_pos)
						target_fov = 76.0
						lerp_speed = 28.0
					DriveCamera.HOOD:
						var h_pos: Vector3 = vehicle.global_position + vehicle.global_basis * Vector3(0.0, 0.88, -1.05)
						var h_look: Vector3 = vehicle.global_position + vehicle.global_basis * Vector3(0.0, 0.72, -12.0)
						target_tf = Transform3D(Basis.looking_at(h_look - h_pos, vehicle.global_basis.y), h_pos)
						target_fov = 78.0
						lerp_speed = 28.0

		PlayerModeManager.Mode.ON_FOOT:
			if player != null and player.head_pivot != null:
				target_tf = player.head_pivot.global_transform
				target_fov = 75.0
				lerp_speed = 32.0

		PlayerModeManager.Mode.WRENCHING:
			if vehicle != null:
				var w_pos: Vector3 = vehicle.global_position + vehicle.global_basis * Vector3(-2.8, 1.35, -2.0)
				var w_look: Vector3 = vehicle.global_position + vehicle.global_basis * Vector3(-0.35, 0.42, -1.25)
				target_tf = Transform3D(Basis.looking_at(w_look - w_pos, Vector3.UP), w_pos)
				target_fov = 58.0
				lerp_speed = 7.0

		PlayerModeManager.Mode.SOCIAL_DIALOGUE:
			if npc_dale != null:
				var d_pos: Vector3 = npc_dale.global_position + npc_dale.global_basis * Vector3(0.25, 1.55, 2.35)
				var d_look: Vector3 = npc_dale.global_position + Vector3(0.0, 1.42, 0.0)
				target_tf = Transform3D(Basis.looking_at(d_look - d_pos, Vector3.UP), d_pos)
				target_fov = 54.0
				lerp_speed = 7.0

	var t: float = minf(1.0, dt * lerp_speed)
	camera.global_transform = camera.global_transform.interpolate_with(target_tf, t)
	camera.fov = lerpf(camera.fov, target_fov, minf(1.0, dt * 6.0))

	# Subtle BAC sway / camera roll when intoxicated
	if player_vitals != null and player_vitals.bac > 0.02:
		_sway_time += dt * 1.65
		var d_amt: float = clampf((player_vitals.bac - 0.02) / 0.16, 0.0, 1.0)
		camera.rotation.z += sin(_sway_time) * 0.045 * d_amt
		camera.fov += sin(_sway_time * 0.7) * 2.2 * d_amt
