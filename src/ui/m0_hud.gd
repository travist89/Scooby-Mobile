class_name M0Hud
extends CanvasLayer

@export var main_controller: Node
@export var vehicle: RallyVehicle
@export var mode_manager: PlayerModeManager
@export var vitals: PlayerVitals
@export var camera_director: CameraDirector
@export var ui_audio: UiAudioManager
@export var npc_dale: NpcInteractable

var _intox_vignette: ColorRect
var _tl_panel: PanelContainer
var _bl_panel: PanelContainer
var _proto_picker: OptionButton
var _proto_tag_lbl: Label
var _veh_buttons: Array[Button] = []
var _tire_buttons: Array[Button] = []
var _diff_buttons: Array[Button] = []
var _lift_btn: Button
var _map_btn: Button
var _mute_btn: Button
var _loc_lbl: Label
var _lock_slider: HSlider
var _lock_auto_chk: CheckBox
var _lock_lbl: Label
var _mode_badge: Label
var _cash_lbl: Label
var _vitals_bar_hunger: ProgressBar
var _vitals_bar_thirst: ProgressBar
var _vitals_bar_bac: ProgressBar
var _bac_lbl: Label
var _speed_lbl: Label
var _rpm_bar: ProgressBar
var _gear_lbl: Label
var _surface_lbl: Label
var _handbrake_lbl: Label
var _split_bar: ProgressBar
var _split_lbl: Label
var _wheel_lbls: Array[Label] = []
var _yaw_lbl: Label

var _wrench_overlay: PanelContainer
var _wrench_body: RichTextLabel
var _social_overlay: PanelContainer
var _dialogue_text: Label
var _scenario_note: String = "Current vehicle build"


func _ready() -> void:
	_build_ui()
	bind_signals()
	_refresh_buttons()


func bind_signals() -> void:
	if mode_manager != null and not mode_manager.mode_changed.is_connected(_on_mode_changed):
		mode_manager.mode_changed.connect(_on_mode_changed)
		_on_mode_changed(mode_manager.current_mode, mode_manager.previous_mode)
	if vehicle != null and not vehicle.preset_changed.is_connected(_on_preset_changed):
		vehicle.preset_changed.connect(_on_preset_changed)
	if vehicle != null and not vehicle.prototype_changed.is_connected(_on_prototype_changed):
		vehicle.prototype_changed.connect(_on_prototype_changed)
	_populate_prototype_picker()
	_refresh_buttons()


func _make_panel_style(bg: Color = Color(0.07, 0.09, 0.12, 0.80)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.corner_radius_top_left = 8
	s.corner_radius_top_right = 8
	s.corner_radius_bottom_left = 8
	s.corner_radius_bottom_right = 8
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	s.border_width_left = 1
	s.border_width_top = 1
	s.border_width_right = 1
	s.border_width_bottom = 1
	s.border_color = Color(0.32, 0.42, 0.56, 0.55)
	return s


func _build_ui() -> void:
	_intox_vignette = ColorRect.new()
	_intox_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_intox_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intox_vignette.color = Color(0.95, 0.65, 0.22, 0.0)
	add_child(_intox_vignette)

	# --- TOP LEFT: Vehicles / Tires / Diff / Active Lock / Lift / Actions ---
	_tl_panel = PanelContainer.new()
	_tl_panel.position = Vector2(14, 14)
	_tl_panel.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_tl_panel)

	var tl_v := VBoxContainer.new()
	tl_v.add_theme_constant_override("separation", 5)
	_tl_panel.add_child(tl_v)

	var title := Label.new()
	title.text = "FOOTHILLS WRENCHER — M0 TEST RIG"
	title.add_theme_font_size_override("font_size", 14)
	title.modulate = Color(0.98, 0.84, 0.38)
	tl_v.add_child(title)

	var proto_row := HBoxContainer.new()
	var prev_b := Button.new()
	prev_b.text = "<"
	prev_b.pressed.connect(func(): if vehicle: vehicle.cycle_prototype(-1))
	proto_row.add_child(prev_b)
	_proto_picker = OptionButton.new()
	_proto_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_proto_picker.custom_minimum_size = Vector2(235, 0)
	_proto_picker.item_selected.connect(func(idx: int): if vehicle: vehicle.load_prototype(idx))
	proto_row.add_child(_proto_picker)
	var next_b := Button.new()
	next_b.text = ">"
	next_b.pressed.connect(func(): if vehicle: vehicle.cycle_prototype(1))
	proto_row.add_child(next_b)
	tl_v.add_child(proto_row)

	_proto_tag_lbl = Label.new()
	_proto_tag_lbl.text = "AWD — Viscous 1.1:1"
	_proto_tag_lbl.add_theme_font_size_override("font_size", 11)
	_proto_tag_lbl.modulate = Color(0.62, 0.88, 1.0)
	tl_v.add_child(_proto_tag_lbl)

	var v_row := HBoxContainer.new()
	var v_names: Array[String] = ["[8] AWD", "[9] FWD", "[0] RWD"]
	for i in range(v_names.size()):
		var b := Button.new()
		b.text = v_names[i]
		b.toggle_mode = true
		var idx: int = i
		b.pressed.connect(func(): if vehicle: vehicle.set_vehicle_archetype(idx))
		v_row.add_child(b)
		_veh_buttons.append(b)
	tl_v.add_child(v_row)

	var t_row := HBoxContainer.new()
	var t_names: Array[String] = ["[1] Summer", "[2] M+S", "[3] Winter"]
	for i in range(t_names.size()):
		var b := Button.new()
		b.text = t_names[i]
		b.toggle_mode = true
		var idx: int = i
		b.pressed.connect(func(): if vehicle: vehicle.set_tire_preset(idx))
		t_row.add_child(b)
		_tire_buttons.append(b)
	tl_v.add_child(t_row)

	var d_row := HBoxContainer.new()
	var d_names: Array[String] = ["[4] Open", "[5] Viscous", "[6] Active Lock"]
	for i in range(d_names.size()):
		var b := Button.new()
		b.text = d_names[i]
		b.toggle_mode = true
		var idx: int = i
		b.pressed.connect(func(): if vehicle: vehicle.set_diff_preset(idx))
		d_row.add_child(b)
		_diff_buttons.append(b)
	tl_v.add_child(d_row)

	var lock_row := HBoxContainer.new()
	_lock_lbl = Label.new()
	_lock_lbl.text = "ACL 35%"
	_lock_lbl.custom_minimum_size = Vector2(78, 0)
	lock_row.add_child(_lock_lbl)
	_lock_slider = HSlider.new()
	_lock_slider.min_value = 0.0
	_lock_slider.max_value = 100.0
	_lock_slider.value = 35.0
	_lock_slider.custom_minimum_size = Vector2(115, 22)
	_lock_slider.value_changed.connect(func(v: float):
		if vehicle != null:
			vehicle.drivetrain.active_lock_auto = false
			vehicle.drivetrain.active_lock_manual = v / 100.0
			_lock_auto_chk.button_pressed = false
	)
	lock_row.add_child(_lock_slider)
	_lock_auto_chk = CheckBox.new()
	_lock_auto_chk.text = "Auto"
	_lock_auto_chk.button_pressed = true
	_lock_auto_chk.toggled.connect(func(on: bool):
		if vehicle != null:
			vehicle.drivetrain.active_lock_auto = on
	)
	lock_row.add_child(_lock_auto_chk)
	tl_v.add_child(lock_row)

	var act_row1 := HBoxContainer.new()
	_lift_btn = Button.new()
	_lift_btn.text = "[7] Lift: Stock"
	_lift_btn.pressed.connect(func(): if vehicle: vehicle.toggle_lift_struts())
	act_row1.add_child(_lift_btn)
	var dbg_btn := Button.new()
	dbg_btn.text = "[V] Forces"
	dbg_btn.pressed.connect(func(): if vehicle: vehicle.show_debug_vectors = not vehicle.show_debug_vectors)
	act_row1.add_child(dbg_btn)
	var rst_btn := Button.new()
	rst_btn.text = "[R] Reset"
	rst_btn.pressed.connect(func(): if vehicle: vehicle.reset_to_start())
	act_row1.add_child(rst_btn)
	tl_v.add_child(act_row1)

	var act_row2 := HBoxContainer.new()
	var walk_btn := Button.new()
	walk_btn.text = "[G] Exit"
	walk_btn.pressed.connect(func():
		if ui_audio: ui_audio.play_switch()
		if mode_manager: mode_manager.toggle_driving_on_foot()
	)
	act_row2.add_child(walk_btn)
	var cam_btn := Button.new()
	cam_btn.text = "[C] Cam"
	cam_btn.pressed.connect(func():
		if ui_audio: ui_audio.play_click()
		if camera_director: camera_director.cycle_drive_camera()
	)
	act_row2.add_child(cam_btn)
	var wr_btn := Button.new()
	wr_btn.text = "[F2] Wrench"
	wr_btn.pressed.connect(func():
		if ui_audio: ui_audio.play_menu(true)
		if mode_manager: mode_manager.open_wrenching()
	)
	act_row2.add_child(wr_btn)
	var sp_btn := Button.new()
	sp_btn.text = "[F3] Dale"
	sp_btn.pressed.connect(func():
		if ui_audio: ui_audio.play_menu(true)
		if mode_manager: mode_manager.open_social_dialogue()
	)
	act_row2.add_child(sp_btn)
	tl_v.add_child(act_row2)

	var act_row3 := HBoxContainer.new()
	_map_btn = Button.new()
	_map_btn.text = "[F4] Map: Nevada City"
	_map_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_btn.pressed.connect(func():
		if main_controller and main_controller.has_method("toggle_map"):
			main_controller.toggle_map()
	)
	act_row3.add_child(_map_btn)
	_mute_btn = Button.new()
	_mute_btn.text = "[M] Audio: ON"
	_mute_btn.pressed.connect(func():
		if ui_audio != null:
			update_mute_button_label(ui_audio.toggle_mute())
	)
	act_row3.add_child(_mute_btn)
	tl_v.add_child(act_row3)

	_loc_lbl = Label.new()
	_loc_lbl.text = "Elev 2,473 ft  |  Nevada City"
	_loc_lbl.add_theme_font_size_override("font_size", 11)
	_loc_lbl.modulate = Color(0.85, 0.92, 0.78)
	tl_v.add_child(_loc_lbl)

	# --- TOP RIGHT: Mode, Cash/Bills, Vitals, Beer/Coffee ---
	var tr := PanelContainer.new()
	tr.anchor_left = 1.0
	tr.anchor_right = 1.0
	tr.offset_left = -332.0
	tr.offset_right = -14.0
	tr.offset_top = 14.0
	tr.offset_bottom = 180.0
	tr.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(tr)

	var tr_v := VBoxContainer.new()
	tr_v.add_theme_constant_override("separation", 4)
	tr.add_child(tr_v)

	_mode_badge = Label.new()
	_mode_badge.text = "MODE: DRIVING"
	_mode_badge.modulate = Color(0.55, 0.88, 1.0)
	tr_v.add_child(_mode_badge)

	_cash_lbl = Label.new()
	_cash_lbl.text = "Cash: $240  |  Bills: $185"
	_cash_lbl.add_theme_font_size_override("font_size", 12)
	tr_v.add_child(_cash_lbl)

	_vitals_bar_hunger = _add_labeled_bar(tr_v, "Hunger", 78.0, 100.0)
	_vitals_bar_thirst = _add_labeled_bar(tr_v, "Thirst", 72.0, 100.0)
	var bac_row := HBoxContainer.new()
	_bac_lbl = Label.new()
	_bac_lbl.text = "BAC 0.000"
	_bac_lbl.custom_minimum_size = Vector2(82, 0)
	_bac_lbl.add_theme_font_size_override("font_size", 12)
	bac_row.add_child(_bac_lbl)
	_vitals_bar_bac = ProgressBar.new()
	_vitals_bar_bac.max_value = 0.25
	_vitals_bar_bac.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vitals_bar_bac.show_percentage = false
	bac_row.add_child(_vitals_bar_bac)
	tr_v.add_child(bac_row)

	var drink_row := HBoxContainer.new()
	var beer_b := Button.new()
	beer_b.text = "[B] Cold One (-$4)"
	beer_b.pressed.connect(func(): if vitals: vitals.drink_beer())
	drink_row.add_child(beer_b)
	var cof_b := Button.new()
	cof_b.text = "[H] Coffee (-$3)"
	cof_b.pressed.connect(func(): if vitals: vitals.drink_coffee())
	drink_row.add_child(cof_b)
	tr_v.add_child(drink_row)

	# --- BOTTOM LEFT: 4-Corner Telemetry ---
	_bl_panel = PanelContainer.new()
	_bl_panel.anchor_top = 1.0
	_bl_panel.anchor_bottom = 1.0
	_bl_panel.offset_left = 14.0
	_bl_panel.offset_right = 435.0
	_bl_panel.offset_top = -188.0
	_bl_panel.offset_bottom = -14.0
	_bl_panel.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_bl_panel)

	var bl_v := VBoxContainer.new()
	bl_v.add_theme_constant_override("separation", 3)
	_bl_panel.add_child(bl_v)

	var tele_h := Label.new()
	tele_h.text = "4-CORNER TELEMETRY   (Surf | Load | Slip | Hydro | Trq)"
	tele_h.add_theme_font_size_override("font_size", 12)
	tele_h.modulate = Color(0.75, 0.85, 0.96)
	bl_v.add_child(tele_h)

	for i in range(4):
		var wl := Label.new()
		wl.add_theme_font_size_override("font_size", 12)
		wl.text = "--"
		bl_v.add_child(wl)
		_wheel_lbls.append(wl)

	var split_row := HBoxContainer.new()
	_split_lbl = Label.new()
	_split_lbl.text = "F/R 50:50"
	_split_lbl.custom_minimum_size = Vector2(88, 0)
	_split_lbl.add_theme_font_size_override("font_size", 12)
	split_row.add_child(_split_lbl)
	_split_bar = ProgressBar.new()
	_split_bar.max_value = 100.0
	_split_bar.value = 50.0
	_split_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split_bar.show_percentage = false
	split_row.add_child(_split_bar)
	bl_v.add_child(split_row)

	_yaw_lbl = Label.new()
	_yaw_lbl.text = "Yaw: 0.0 deg/s"
	_yaw_lbl.add_theme_font_size_override("font_size", 12)
	bl_v.add_child(_yaw_lbl)

	# --- BOTTOM RIGHT: Speed / RPM / Gear / Surface ---
	var br := PanelContainer.new()
	br.anchor_left = 1.0
	br.anchor_right = 1.0
	br.anchor_top = 1.0
	br.anchor_bottom = 1.0
	br.offset_left = -282.0
	br.offset_right = -14.0
	br.offset_top = -158.0
	br.offset_bottom = -14.0
	br.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(br)

	var br_v := VBoxContainer.new()
	br_v.add_theme_constant_override("separation", 4)
	br.add_child(br_v)

	_surface_lbl = Label.new()
	_surface_lbl.text = "DRY ASPHALT"
	_surface_lbl.modulate = Color(0.98, 0.85, 0.38)
	_surface_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	br_v.add_child(_surface_lbl)

	var spd_gear := HBoxContainer.new()
	_speed_lbl = Label.new()
	_speed_lbl.text = "0 MPH\n0 KPH"
	_speed_lbl.add_theme_font_size_override("font_size", 22)
	_speed_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spd_gear.add_child(_speed_lbl)
	_gear_lbl = Label.new()
	_gear_lbl.text = "1"
	_gear_lbl.add_theme_font_size_override("font_size", 36)
	_gear_lbl.modulate = Color(0.45, 0.92, 0.65)
	spd_gear.add_child(_gear_lbl)
	br_v.add_child(spd_gear)

	_rpm_bar = ProgressBar.new()
	_rpm_bar.max_value = 7200.0
	_rpm_bar.show_percentage = false
	br_v.add_child(_rpm_bar)

	_handbrake_lbl = Label.new()
	_handbrake_lbl.text = "WASD Drive  |  Space Drift"
	_handbrake_lbl.add_theme_font_size_override("font_size", 11)
	_handbrake_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	br_v.add_child(_handbrake_lbl)

	_build_wrench_overlay()
	_build_social_overlay()


func _add_labeled_bar(parent: VBoxContainer, label_text: String, val: float, max_val: float) -> ProgressBar:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(82, 0)
	lbl.add_theme_font_size_override("font_size", 12)
	row.add_child(lbl)
	var bar := ProgressBar.new()
	bar.max_value = max_val
	bar.value = val
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.show_percentage = false
	row.add_child(bar)
	parent.add_child(row)
	return bar


func _build_wrench_overlay() -> void:
	_wrench_overlay = PanelContainer.new()
	_wrench_overlay.anchor_left = 0.5
	_wrench_overlay.anchor_right = 0.5
	_wrench_overlay.anchor_top = 0.5
	_wrench_overlay.anchor_bottom = 0.5
	_wrench_overlay.offset_left = -360.0
	_wrench_overlay.offset_right = 360.0
	_wrench_overlay.offset_top = -205.0
	_wrench_overlay.offset_bottom = 205.0
	_wrench_overlay.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.11, 0.94)))
	_wrench_overlay.visible = false
	add_child(_wrench_overlay)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_wrench_overlay.add_child(v)

	var hdr := Label.new()
	hdr.text = "WRENCHING INSPECTOR  —  UNIVERSAL BOLT-ON FITMENT GRAPH"
	hdr.add_theme_font_size_override("font_size", 15)
	hdr.modulate = Color(0.98, 0.84, 0.36)
	v.add_child(hdr)

	var btns := HBoxContainer.new()
	var b1 := Button.new()
	b1.text = "Turbo + NA Xmem"
	b1.pressed.connect(func(): _test_scenario("turbo_na"))
	btns.add_child(b1)
	var b2 := Button.new()
	b2.text = "Turbo + Notched"
	b2.pressed.connect(func(): _test_scenario("turbo_notched"))
	btns.add_child(b2)
	var b3 := Button.new()
	b3.text = "5MT 1.1:1 Trap"
	b3.pressed.connect(func(): _test_scenario("drop_gear_trap"))
	btns.add_child(b3)
	var b4 := Button.new()
	b4.text = "5x114 on 5x100"
	b4.pressed.connect(func(): _test_scenario("lug_trap"))
	btns.add_child(b4)
	var b5 := Button.new()
	b5.text = "190mm on 170mm"
	b5.pressed.connect(func(): _test_scenario("drum_trap"))
	btns.add_child(b5)
	var b6 := Button.new()
	b6.text = "Restore Starter"
	b6.pressed.connect(func(): _test_scenario("restore"))
	btns.add_child(b6)
	v.add_child(btns)

	_wrench_body = RichTextLabel.new()
	_wrench_body.bbcode_enabled = true
	_wrench_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_wrench_body)

	var close_b := Button.new()
	close_b.text = "Close Inspector [Esc / F2]"
	close_b.pressed.connect(func(): if mode_manager: mode_manager.exit_overlay())
	v.add_child(close_b)


func _build_social_overlay() -> void:
	_social_overlay = PanelContainer.new()
	_social_overlay.anchor_left = 0.5
	_social_overlay.anchor_right = 0.5
	_social_overlay.anchor_top = 1.0
	_social_overlay.anchor_bottom = 1.0
	_social_overlay.offset_left = -315.0
	_social_overlay.offset_right = 315.0
	_social_overlay.offset_top = -206.0
	_social_overlay.offset_bottom = -24.0
	_social_overlay.add_theme_stylebox_override("panel", _make_panel_style(Color(0.11, 0.08, 0.06, 0.94)))
	_social_overlay.visible = false
	add_child(_social_overlay)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_social_overlay.add_child(v)

	var hdr := Label.new()
	hdr.text = "SALTY DALE — PENN VALLEY REGULAR"
	hdr.modulate = Color(0.98, 0.72, 0.35)
	v.add_child(hdr)

	_dialogue_text = Label.new()
	_dialogue_text.text = "\"Pull up a chair, kid. You still running those bald summers in January?\""
	_dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_dialogue_text)

	var row := HBoxContainer.new()
	var b_chat := Button.new()
	b_chat.text = "Talk Shop"
	b_chat.pressed.connect(func():
		if npc_dale != null:
			_dialogue_text.text = "\"" + npc_dale.get_next_banter() + "\""
	)
	row.add_child(b_chat)
	var b_beer := Button.new()
	b_beer.text = "Grab a Cold One (-$4)"
	b_beer.pressed.connect(func():
		if vitals != null and vitals.drink_beer():
			_dialogue_text.text = "\"Cheers! Just don't wrap the Borealis around the mailbox on Pleasant Valley Rd.\""
	)
	row.add_child(b_beer)
	var b_job := Button.new()
	b_job.text = "Ask About Mechanic Gigs"
	b_job.pressed.connect(func():
		if npc_dale != null:
			_dialogue_text.text = npc_dale.get_job_hook_text()
	)
	row.add_child(b_job)
	var b_leave := Button.new()
	b_leave.text = "Leave [Esc]"
	b_leave.pressed.connect(func(): if mode_manager: mode_manager.exit_overlay())
	row.add_child(b_leave)
	v.add_child(row)


func _test_scenario(kind: String) -> void:
	if vehicle == null or vehicle.part_assembly == null:
		return
	var pa: PartAssembly = vehicle.part_assembly
	pa.load_archetype_build(0) # Borealis AWD platform for swap traps
	match kind:
		"turbo_na":
			pa.swap_part(PartCatalog.make_crossmember_na())
			_scenario_note = "Scenario: B4-20T Turbo into NA Borealis (Uncut Crossmember)"
		"turbo_notched":
			pa.swap_part(PartCatalog.make_crossmember_na_notched())
			_scenario_note = "Scenario: B4-20T + Sketchy Angle-Grinder Notched Crossmember"
		"drop_gear_trap":
			pa.swap_part(PartCatalog.get_diff_presets()[1], false)
			pa.swap_part(PartCatalog.make_rear_diff_160_390())
			_scenario_note = "Scenario: Sport 5MT (3.90 / 1.1:1 drop) + 3.90 Rear Diff TRAP"
		"lug_trap":
			pa.swap_part(PartCatalog.make_wheel_forged_17_5x114())
			_scenario_note = "Scenario: 5x114.3 Forged Mesh Wheels on 5x100 Knuckles"
		"drum_trap":
			pa.swap_part(PartCatalog.make_brakes_big4pot_rear())
			_scenario_note = "Scenario: Gold Big-4 190mm Rear Calipers on 170mm Hub"
		_:
			pa.load_archetype_build(vehicle.archetype_idx)
			_scenario_note = "Restored Current Build (%s)" % vehicle.get_archetype_label()
	_refresh_wrench_text()


func _refresh_wrench_text() -> void:
	if _wrench_body == null or vehicle == null:
		return
	var res: Dictionary = vehicle.part_assembly.last_validation
	var ok: bool = bool(res.get("valid", false))
	var txt: String = "[b]%s[/b]\n" % _scenario_note
	txt += "Fitment Status: %s  |  Rigidity: %.0f%%\n\n" % [
		"[color=#55ee88]VALID[/color]" if ok else "[color=#ff6655]INCOMPATIBLE[/color]",
		float(res.get("rigidity_mult", 1.0)) * 100.0,
	]
	var errs: Array = res.get("errors", [])
	for e in errs:
		txt += "[color=#ff7766]• ERROR: %s[/color]\n" % str(e)
	var warns: Array = res.get("warnings", [])
	for w in warns:
		txt += "[color=#f2c94c]• %s[/color]\n" % str(w)
	txt += "\n[b]Installed Parts (Auto-Match Socket & Torque Spec):[/b]\n"
	for p in vehicle.part_assembly.get_all_parts():
		txt += "  [%dmm | %.0f Nm] %s\n" % [p.socket_size_mm, p.torque_spec_nm, p.display_name]
	_wrench_body.text = txt


func _on_mode_changed(new_mode: int, _old_mode: int) -> void:
	var in_wrench: bool = (new_mode == PlayerModeManager.Mode.WRENCHING)
	var in_social: bool = (new_mode == PlayerModeManager.Mode.SOCIAL_DIALOGUE)
	if _wrench_overlay != null:
		_wrench_overlay.visible = in_wrench
		if in_wrench:
			_refresh_wrench_text()
	if _social_overlay != null:
		_social_overlay.visible = in_social
	# Hide corner panels when overlays are up so 1280x720 has zero overlap
	if _tl_panel != null:
		_tl_panel.visible = not in_wrench
	if _bl_panel != null:
		_bl_panel.visible = (not in_wrench and not in_social)
	if _mode_badge != null and mode_manager != null:
		_mode_badge.text = "MODE: " + mode_manager.get_mode_label()


func update_map_button_label(map_id: String) -> void:
	if _map_btn != null:
		_map_btn.text = "[F4] Map: Proving Ground" if map_id == "test_strip" else "[F4] Map: Nevada City"


func update_location_label(text: String) -> void:
	if _loc_lbl != null:
		_loc_lbl.text = text


func update_mute_button_label(muted: bool) -> void:
	if _mute_btn != null:
		_mute_btn.text = "[M] Audio: OFF" if muted else "[M] Audio: ON"


func _on_preset_changed(_t: String, _d: String, _l: bool) -> void:
	_refresh_buttons()


func _on_prototype_changed(proto_idx: int, proto: VehiclePrototypeResource) -> void:
	if _proto_picker != null and _proto_picker.item_count > proto_idx:
		_proto_picker.select(proto_idx)
	if _proto_tag_lbl != null and proto != null:
		_proto_tag_lbl.text = "%s  |  %.0f kg  |  %s" % [proto.category_tag, proto.mass_kg, proto.flavor_blurb.left(46)]
	_refresh_buttons()


func _populate_prototype_picker() -> void:
	if _proto_picker == null or vehicle == null:
		return
	_proto_picker.clear()
	for i in range(vehicle.prototypes.size()):
		var p: VehiclePrototypeResource = vehicle.prototypes[i]
		_proto_picker.add_item("%d. %s" % [i + 1, p.display_name], i)
	if _proto_picker.item_count > vehicle.active_prototype_idx:
		_proto_picker.select(vehicle.active_prototype_idx)
	if _proto_tag_lbl != null and vehicle.active_prototype != null:
		_proto_tag_lbl.text = "%s  |  %.0f kg" % [vehicle.active_prototype.category_tag, vehicle.active_prototype.mass_kg]


func _refresh_buttons() -> void:
	if vehicle == null:
		return
	for i in range(_veh_buttons.size()):
		_veh_buttons[i].button_pressed = (i == vehicle.archetype_idx)
	for i in range(_tire_buttons.size()):
		_tire_buttons[i].button_pressed = (i == vehicle.tire_preset_idx)
	var layout: int = vehicle.get_drive_layout()
	if layout == DrivetrainSpecResource.DriveLayout.FWD:
		_diff_buttons[0].text = "[4] FWD Open"
		_diff_buttons[1].text = "[5] FWD Viscous"
		_diff_buttons[2].text = "[6] FWD Helical"
	elif layout == DrivetrainSpecResource.DriveLayout.RWD:
		_diff_buttons[0].text = "[4] RWD Open"
		_diff_buttons[1].text = "[5] RWD Viscous"
		_diff_buttons[2].text = "[6] 2-Way LSD"
	else:
		_diff_buttons[0].text = "[4] Open"
		_diff_buttons[1].text = "[5] Viscous"
		_diff_buttons[2].text = "[6] Active Lock"
	for i in range(_diff_buttons.size()):
		_diff_buttons[i].button_pressed = (i == vehicle.diff_preset_idx)
	if _lift_btn != null:
		_lift_btn.text = "[7] Lift: +45mm" if vehicle.is_lifted else "[7] Lift: Stock"


func _process(_dt: float) -> void:
	if vehicle != null:
		var mps: float = vehicle.get_speed_mps()
		_speed_lbl.text = "%.0f MPH\n%.0f KPH" % [mps * 2.23694, mps * 3.6]
		_rpm_bar.max_value = vehicle.engine_sim.engine_spec.redline_rpm if vehicle.engine_sim.engine_spec else 7200.0
		_rpm_bar.value = vehicle.engine_sim.rpm
		_gear_lbl.text = vehicle.engine_sim.get_gear_label()
		_surface_lbl.text = vehicle.get_primary_surface_name().to_upper()
		if vehicle.handbrake_input:
			_handbrake_lbl.text = "HANDBRAKE ENGAGED"
			_handbrake_lbl.modulate = Color(1.0, 0.35, 0.25)
		else:
			var cam_s: String = camera_director.get_drive_cam_label() if camera_director else "Chase"
			_handbrake_lbl.text = "%s | %s" % [vehicle.get_archetype_label().split(" ")[0], cam_s]
			_handbrake_lbl.modulate = Color(0.80, 0.85, 0.90)

		var lock_pct: float = vehicle.drivetrain.effective_center_lock * 100.0
		var is_acl: bool = (vehicle.get_drive_layout() == DrivetrainSpecResource.DriveLayout.AWD and vehicle.diff_preset_idx == 2)
		if is_acl:
			_lock_lbl.text = "ACL %.0f%%" % lock_pct
			_lock_slider.editable = true
			_lock_auto_chk.disabled = false
			if vehicle.drivetrain.active_lock_auto:
				_lock_slider.set_value_no_signal(lock_pct)
		else:
			_lock_lbl.text = "ACL N/A"
			_lock_slider.editable = false
			_lock_auto_chk.disabled = true

		var names: Array[String] = ["FL", "FR", "RL", "RR"]
		for i in range(4):
			var w: WheelController = vehicle.wheels[i]
			_wheel_lbls[i].text = "%s: %-11s | %4.0fN | Slip %3.0f%% | H:%2.0f%% | %4.0fNm" % [
				names[i],
				w.current_surface_name.left(11),
				w.normal_load,
				clampf(absf(w.slip_ratio) * 100.0, 0.0, 199.0),
				w.hydroplane_factor * 100.0,
				w.applied_drive_torque,
			]
		var f_pct: float = vehicle.drivetrain.front_torque_ratio * 100.0
		_split_bar.value = f_pct
		_split_lbl.text = "F/R %2.0f:%2.0f" % [f_pct, 100.0 - f_pct]
		_yaw_lbl.text = "Yaw Rate: %.1f deg/s" % rad_to_deg(vehicle.angular_velocity.y)

	if vitals != null:
		_cash_lbl.text = "Cash: $%d  |  Bills: $%d" % [vitals.cash_usd, vitals.bills_due_usd]
		_vitals_bar_hunger.value = vitals.hunger
		_vitals_bar_thirst.value = vitals.thirst
		_vitals_bar_bac.value = vitals.bac
		_bac_lbl.text = "BAC %.3f" % vitals.bac
		var intox_a: float = clampf((vitals.bac - 0.02) / 0.22, 0.0, 0.26)
		_intox_vignette.color.a = intox_a
