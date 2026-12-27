class_name PlayerModeManager
extends Node

enum Mode {
	DRIVING,
	ON_FOOT,
	WRENCHING,
	SOCIAL_DIALOGUE,
}

signal mode_changed(new_mode: Mode, previous_mode: Mode)

@export var vehicle: RallyVehicle
@export var player: PlayerController
@export var camera_director: CameraDirector
@export var npc_dale: NpcInteractable

var current_mode: Mode = Mode.DRIVING
var previous_mode: Mode = Mode.DRIVING


func _ready() -> void:
	set_mode(Mode.DRIVING)


func set_mode(new_mode: Mode) -> void:
	if new_mode == current_mode:
		return
	var old_mode: Mode = current_mode
	if old_mode == Mode.DRIVING or old_mode == Mode.ON_FOOT:
		previous_mode = old_mode
	current_mode = new_mode

	if vehicle != null:
		vehicle.set_player_driving(current_mode == Mode.DRIVING)

	if player != null:
		if current_mode == Mode.ON_FOOT:
			if old_mode == Mode.DRIVING and vehicle != null:
				player.place_beside_vehicle(vehicle)
			player.set_active(true)
			if not DisplayServer.get_name().begins_with("headless"):
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		else:
			player.set_active(false)
			if not DisplayServer.get_name().begins_with("headless"):
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if camera_director != null:
		camera_director.set_mode(current_mode)

	mode_changed.emit(current_mode, old_mode)


func toggle_driving_on_foot() -> void:
	if current_mode == Mode.DRIVING:
		set_mode(Mode.ON_FOOT)
	elif current_mode == Mode.ON_FOOT:
		set_mode(Mode.DRIVING)
	else:
		set_mode(Mode.DRIVING)


func open_wrenching() -> void:
	if current_mode == Mode.WRENCHING:
		set_mode(previous_mode)
	else:
		set_mode(Mode.WRENCHING)


func open_social_dialogue() -> void:
	if current_mode == Mode.SOCIAL_DIALOGUE:
		set_mode(previous_mode)
	else:
		set_mode(Mode.SOCIAL_DIALOGUE)


func exit_overlay() -> void:
	if current_mode == Mode.WRENCHING or current_mode == Mode.SOCIAL_DIALOGUE:
		set_mode(previous_mode)


func get_mode_label() -> String:
	match current_mode:
		Mode.DRIVING:
			return "DRIVING"
		Mode.ON_FOOT:
			return "ON FOOT"
		Mode.WRENCHING:
			return "WRENCHING"
		Mode.SOCIAL_DIALOGUE:
			return "SOCIAL"
		_:
			return "UNKNOWN"
