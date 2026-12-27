class_name MainM0
extends Node3D

@onready var vehicle: RallyVehicle = $RallyVehicle
@onready var player: PlayerController = $PlayerController
@onready var vitals: PlayerVitals = $PlayerVitals
@onready var mode_manager: PlayerModeManager = $PlayerModeManager
@onready var camera_director: CameraDirector = $CameraDirector
@onready var test_strip: TestStripBuilder = $TestStrip
@onready var hud: M0Hud = $M0Hud


func _ready() -> void:
	vehicle.player_vitals = vitals
	camera_director.vehicle = vehicle
	camera_director.player = player
	camera_director.player_vitals = vitals
	camera_director.npc_dale = test_strip.dale_npc

	mode_manager.vehicle = vehicle
	mode_manager.player = player
	mode_manager.camera_director = camera_director
	mode_manager.npc_dale = test_strip.dale_npc

	hud.vehicle = vehicle
	hud.mode_manager = mode_manager
	hud.vitals = vitals
	hud.camera_director = camera_director
	hud.npc_dale = test_strip.dale_npc
	hud.bind_signals()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("tire_summer"):
		vehicle.set_tire_preset(0)
	elif event.is_action_pressed("tire_all_season"):
		vehicle.set_tire_preset(1)
	elif event.is_action_pressed("tire_winter"):
		vehicle.set_tire_preset(2)
	elif event.is_action_pressed("diff_open"):
		vehicle.set_diff_preset(0)
	elif event.is_action_pressed("diff_viscous"):
		vehicle.set_diff_preset(1)
	elif event.is_action_pressed("diff_active_lock"):
		vehicle.set_diff_preset(2)
	elif event.is_action_pressed("toggle_lift"):
		vehicle.toggle_lift_struts()
	elif event.is_action_pressed("veh_awd"):
		vehicle.set_vehicle_archetype(RallyVehicle.VehicleArchetype.BOREALIS_AWD)
	elif event.is_action_pressed("veh_fwd"):
		vehicle.set_vehicle_archetype(RallyVehicle.VehicleArchetype.MINAMI_FWD)
	elif event.is_action_pressed("veh_rwd"):
		vehicle.set_vehicle_archetype(RallyVehicle.VehicleArchetype.SUTTER_RWD)
	elif event.is_action_pressed("reset_car"):
		vehicle.reset_to_start()
	elif event.is_action_pressed("flip_car"):
		vehicle.flip_upright()
	elif event.is_action_pressed("toggle_debug"):
		vehicle.show_debug_vectors = not vehicle.show_debug_vectors
	elif event.is_action_pressed("camera_toggle"):
		camera_director.cycle_drive_camera()
	elif event.is_action_pressed("enter_exit_car"):
		mode_manager.toggle_driving_on_foot()
	elif event.is_action_pressed("mode_wrench"):
		mode_manager.open_wrenching()
	elif event.is_action_pressed("mode_social"):
		mode_manager.open_social_dialogue()
	elif event.is_action_pressed("drink_beer"):
		vitals.drink_beer()
	elif event.is_action_pressed("drink_coffee"):
		vitals.drink_coffee()
	elif event.is_action_pressed("interact") and mode_manager.current_mode == PlayerModeManager.Mode.ON_FOOT:
		var target: Node = player.get_looked_interactable()
		if target is NpcInteractable:
			mode_manager.open_social_dialogue()
		elif player.global_position.distance_to(vehicle.global_position) < 4.5:
			mode_manager.open_wrenching()
	elif event.is_action_pressed("ui_cancel"):
		if mode_manager.current_mode == PlayerModeManager.Mode.WRENCHING or mode_manager.current_mode == PlayerModeManager.Mode.SOCIAL_DIALOGUE:
			mode_manager.exit_overlay()
		elif mode_manager.current_mode == PlayerModeManager.Mode.ON_FOOT:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
