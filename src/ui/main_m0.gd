class_name MainM0
extends Node3D

@onready var nevada_city: NevadaCityWorld = $NevadaCity
@onready var test_strip: TestStripBuilder = $TestStrip
@onready var vehicle: RallyVehicle = $RallyVehicle
@onready var player: PlayerController = $PlayerController
@onready var vitals: PlayerVitals = $PlayerVitals
@onready var mode_manager: PlayerModeManager = $PlayerModeManager
@onready var camera_director: CameraDirector = $CameraDirector
@onready var ui_audio: UiAudioManager = $UiAudioManager
@onready var hud: M0Hud = $M0Hud

var active_map_id: String = "nevada_city"


func _ready() -> void:
	vehicle.player_vitals = vitals
	camera_director.vehicle = vehicle
	camera_director.player = player
	camera_director.player_vitals = vitals
	mode_manager.vehicle = vehicle
	mode_manager.player = player
	mode_manager.camera_director = camera_director

	if nevada_city != null:
		nevada_city.tracked_target = vehicle
		nevada_city.elevation_updated.connect(_on_elevation_updated)

	hud.main_controller = self
	hud.vehicle = vehicle
	hud.mode_manager = mode_manager
	hud.vitals = vitals
	hud.camera_director = camera_director
	hud.ui_audio = ui_audio

	set_active_map("nevada_city", true)
	hud.bind_signals()


func _exit_tree() -> void:
	if nevada_city != null and nevada_city.get_parent() == null:
		nevada_city.free()
	if test_strip != null and test_strip.get_parent() == null:
		test_strip.free()


func _on_elevation_updated(elev_ft: float, road_name: String) -> void:
	if hud != null and active_map_id == "nevada_city":
		hud.update_location_label("Elev %.0f ft  |  %s" % [elev_ft, road_name])


func set_active_map(map_id: String, reset_car: bool = true) -> void:
	active_map_id = map_id
	if map_id == "test_strip":
		if nevada_city != null and nevada_city.get_parent() == self:
			remove_child(nevada_city)
		if test_strip != null and test_strip.get_parent() != self:
			add_child(test_strip)
			move_child(test_strip, 2)
		camera_director.npc_dale = test_strip.dale_npc if test_strip else null
		mode_manager.npc_dale = test_strip.dale_npc if test_strip else null
		hud.npc_dale = test_strip.dale_npc if test_strip else null
		if reset_car and vehicle != null:
			vehicle.reset_to_start(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.62, 0.0)))
		if hud != null:
			hud.update_location_label("Proving Ground Strip")
	else:
		active_map_id = "nevada_city"
		if test_strip != null and test_strip.get_parent() == self:
			remove_child(test_strip)
		if nevada_city != null and nevada_city.get_parent() != self:
			add_child(nevada_city)
			move_child(nevada_city, 2)
		camera_director.npc_dale = nevada_city.dale_npc if nevada_city else null
		mode_manager.npc_dale = nevada_city.dale_npc if nevada_city else null
		hud.npc_dale = nevada_city.dale_npc if nevada_city else null
		if reset_car and vehicle != null and nevada_city != null:
			var sp_tf: Transform3D = nevada_city.get_spawn_transform()
			vehicle._spawn_transform = sp_tf
			vehicle.reset_to_start(sp_tf)
		if hud != null and nevada_city != null:
			hud.update_location_label("Elev %.0f ft  |  Broad Street" % nevada_city.get_elevation_ft(vehicle.global_position.y))

	if hud != null:
		hud.update_map_button_label(active_map_id)


func toggle_map() -> void:
	var next_id: String = "test_strip" if active_map_id == "nevada_city" else "nevada_city"
	set_active_map(next_id, true)
	if ui_audio != null:
		ui_audio.play_confirm()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("tire_summer"):
		vehicle.set_tire_preset(0)
		if ui_audio: ui_audio.play_click()
	elif event.is_action_pressed("tire_all_season"):
		vehicle.set_tire_preset(1)
		if ui_audio: ui_audio.play_click()
	elif event.is_action_pressed("tire_winter"):
		vehicle.set_tire_preset(2)
		if ui_audio: ui_audio.play_click()
	elif event.is_action_pressed("diff_open"):
		vehicle.set_diff_preset(0)
		if ui_audio: ui_audio.play_switch()
	elif event.is_action_pressed("diff_viscous"):
		vehicle.set_diff_preset(1)
		if ui_audio: ui_audio.play_switch()
	elif event.is_action_pressed("diff_active_lock"):
		vehicle.set_diff_preset(2)
		if ui_audio: ui_audio.play_switch()
	elif event.is_action_pressed("toggle_lift"):
		vehicle.toggle_lift_struts()
		if ui_audio: ui_audio.play_toggle(vehicle.is_lifted)
	elif event.is_action_pressed("veh_awd"):
		vehicle.set_vehicle_archetype(RallyVehicle.VehicleArchetype.BOREALIS_AWD)
		if ui_audio: ui_audio.play_confirm()
	elif event.is_action_pressed("veh_fwd"):
		vehicle.set_vehicle_archetype(RallyVehicle.VehicleArchetype.MINAMI_FWD)
		if ui_audio: ui_audio.play_confirm()
	elif event.is_action_pressed("veh_rwd"):
		vehicle.set_vehicle_archetype(RallyVehicle.VehicleArchetype.SUTTER_RWD)
		if ui_audio: ui_audio.play_confirm()
	elif event.is_action_pressed("reset_car"):
		vehicle.reset_to_start()
		if ui_audio: ui_audio.play_back()
	elif event.is_action_pressed("flip_car"):
		vehicle.flip_upright()
		if ui_audio: ui_audio.play_switch()
	elif event.is_action_pressed("toggle_debug"):
		vehicle.show_debug_vectors = not vehicle.show_debug_vectors
		if ui_audio: ui_audio.play_toggle(vehicle.show_debug_vectors)
	elif event.is_action_pressed("camera_toggle"):
		camera_director.cycle_drive_camera()
		if ui_audio: ui_audio.play_click()
	elif event.is_action_pressed("enter_exit_car"):
		mode_manager.toggle_driving_on_foot()
		if ui_audio: ui_audio.play_switch()
	elif event.is_action_pressed("mode_wrench"):
		mode_manager.open_wrenching()
		if ui_audio: ui_audio.play_menu(mode_manager.current_mode == PlayerModeManager.Mode.WRENCHING)
	elif event.is_action_pressed("mode_social"):
		mode_manager.open_social_dialogue()
		if ui_audio: ui_audio.play_menu(mode_manager.current_mode == PlayerModeManager.Mode.SOCIAL_DIALOGUE)
	elif event.is_action_pressed("toggle_map"):
		toggle_map()
	elif event.is_action_pressed("toggle_mute"):
		if ui_audio != null:
			var muted: bool = ui_audio.toggle_mute()
			hud.update_mute_button_label(muted)
	elif event.is_action_pressed("drink_beer"):
		if vitals.drink_beer() and ui_audio:
			ui_audio.play_confirm()
	elif event.is_action_pressed("drink_coffee"):
		if vitals.drink_coffee() and ui_audio:
			ui_audio.play_confirm()
	elif event.is_action_pressed("interact") and mode_manager.current_mode == PlayerModeManager.Mode.ON_FOOT:
		var target: Node = player.get_looked_interactable()
		if target is NpcInteractable:
			mode_manager.open_social_dialogue()
		elif player.global_position.distance_to(vehicle.global_position) < 4.5:
			mode_manager.open_wrenching()
	elif event.is_action_pressed("ui_cancel"):
		if mode_manager.current_mode == PlayerModeManager.Mode.WRENCHING or mode_manager.current_mode == PlayerModeManager.Mode.SOCIAL_DIALOGUE:
			mode_manager.exit_overlay()
			if ui_audio: ui_audio.play_back()
		elif mode_manager.current_mode == PlayerModeManager.Mode.ON_FOOT:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
