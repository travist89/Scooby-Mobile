class_name TestStripBuilder
extends Node3D

var dry_mat: SurfaceMaterialResource
var wet_mat: SurfaceMaterialResource
var slush_mat: SurfaceMaterialResource
var mud_mat: SurfaceMaterialResource
var snow_mat: SurfaceMaterialResource
var ice_mat: SurfaceMaterialResource

var dale_npc: NpcInteractable


func _ready() -> void:
	dry_mat = load(PartCatalog.SURFACE_DRY) as SurfaceMaterialResource
	wet_mat = load(PartCatalog.SURFACE_WET) as SurfaceMaterialResource
	slush_mat = load(PartCatalog.SURFACE_SLUSH) as SurfaceMaterialResource
	mud_mat = load(PartCatalog.SURFACE_MUD) as SurfaceMaterialResource
	snow_mat = load(PartCatalog.SURFACE_SNOW) as SurfaceMaterialResource
	ice_mat = load(PartCatalog.SURFACE_ICE) as SurfaceMaterialResource

	_build_base_ground()
	_build_dry_asphalt_lane()
	_build_wet_puddle_zone()
	_build_slush_ridge_zone()
	_build_mud_bog_zone()
	_build_packed_snow_zone()
	_build_black_ice_zone()
	_build_drift_pad()
	_build_guardrails()
	_build_overhead_signs()
	_build_foothills_scenery()
	_build_salty_dale_corner()


func _make_static_slab(
	slab_name: String,
	pos: Vector3,
	size: Vector3,
	color: Color,
	surface: SurfaceMaterialResource,
	roughness: float = 0.85,
	metallic: float = 0.0,
	alpha: float = 1.0
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = slab_name
	body.position = pos
	body.collision_layer = 1 # Layer 1: WorldRoad
	body.collision_mask = 0
	body.set_meta("surface_material", surface)

	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	col.shape = box_shape
	body.add_child(col)

	var mesh_inst := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh_inst.mesh = box_mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.roughness = roughness
	mat.metallic = metallic
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh_inst.material_override = mat
	body.add_child(mesh_inst)

	add_child(body)
	return body


func _make_fluid_volume(
	vol_name: String,
	pos: Vector3,
	size: Vector3,
	color: Color,
	surface: SurfaceMaterialResource,
	depth_m: float,
	roughness: float = 0.12,
	alpha: float = 0.62
) -> Area3D:
	var area := Area3D.new()
	area.name = vol_name
	area.position = pos
	area.collision_layer = 4 # Layer 3: FluidVolume
	area.collision_mask = 0
	area.monitoring = false
	area.monitorable = true
	area.set_meta("surface_material", surface)
	area.set_meta("fluid_depth_m", depth_m)

	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	col.shape = box_shape
	area.add_child(col)

	var mesh_inst := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(size.x, minf(size.y, maxf(depth_m, 0.03)), size.z)
	mesh_inst.mesh = box_mesh
	mesh_inst.position = Vector3(0.0, -size.y * 0.5 + box_mesh.size.y * 0.5, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.roughness = roughness
	mat.metallic = 0.15 if roughness < 0.2 else 0.0
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh_inst.material_override = mat
	area.add_child(mesh_inst)

	add_child(area)
	return area


func _build_base_ground() -> void:
	# Wide NorCal foothills surrounding earth skirt so nothing looks like floatingvoid
	var skirt := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(560.0, 960.0)
	skirt.mesh = plane
	skirt.position = Vector3(0.0, -0.06, -300.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.28, 0.30, 0.21, 1.0)
	m.roughness = 0.96
	skirt.material_override = m
	add_child(skirt)


func _build_dry_asphalt_lane() -> void:
	# Full underlying base slab (y top = 0.0) spanning z=+30 to z=-650
	_make_static_slab(
		"BaseDryAsphalt",
		Vector3(0.0, -0.25, -310.0),
		Vector3(48.0, 0.5, 680.0),
		Color(0.22, 0.23, 0.25),
		dry_mat,
		0.86
	)

	# White edge lines & dashed yellow centerline on dry launch section
	for i in range(18):
		var z_pos: float = 15.0 - float(i) * 8.0
		_add_stripe(Vector3(0.0, 0.008, z_pos), Vector3(0.22, 0.01, 3.6), Color(0.92, 0.78, 0.20))
	for x_edge in [-12.0, 12.0]:
		_add_stripe(Vector3(x_edge, 0.008, -295.0), Vector3(0.20, 0.01, 630.0), Color(0.90, 0.90, 0.92))


func _add_stripe(pos: Vector3, size: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.75
	mi.material_override = mat
	add_child(mi)


func _build_wet_puddle_zone() -> void:
	# Zone 2: z = -120 to -210
	# Offset LEFT-LANE puddle (x = -12..0, z = -125..-170) for ASYMMETRIC HYDROPLANING YAW!
	_make_fluid_volume(
		"WetPuddle_LeftAsymmetric",
		Vector3(-6.0, 0.16, -147.5),
		Vector3(12.0, 0.32, 45.0),
		Color(0.12, 0.34, 0.56),
		wet_mat,
		0.048,
		0.06,
		0.62
	)
	# Full-width puddle (z = -176..-206)
	_make_fluid_volume(
		"WetPuddle_FullWidth",
		Vector3(0.0, 0.16, -191.0),
		Vector3(24.0, 0.32, 30.0),
		Color(0.11, 0.31, 0.52),
		wet_mat,
		0.052,
		0.06,
		0.66
	)


func _build_slush_ridge_zone() -> void:
	# Zone 3: z = -210 to -300
	# Slush shoulder deck
	_make_fluid_volume(
		"SlushField",
		Vector3(0.0, 0.18, -255.0),
		Vector3(24.0, 0.36, 86.0),
		Color(0.64, 0.70, 0.76),
		slush_mat,
		0.075,
		0.48,
		0.58
	)

	# Physical raised plow berm along x = 0 (convex sloped prism 9cm tall, 2.8m wide)
	var berm := StaticBody3D.new()
	berm.name = "SlushRidgeBerm"
	berm.collision_layer = 1
	berm.collision_mask = 0
	berm.set_meta("surface_material", slush_mat)

	var pts := PackedVector3Array([
		Vector3(-1.6, 0.0, -214.0),
		Vector3(1.6, 0.0, -214.0),
		Vector3(-1.6, 0.0, -296.0),
		Vector3(1.6, 0.0, -296.0),
		Vector3(-0.35, 0.095, -218.0),
		Vector3(0.35, 0.095, -218.0),
		Vector3(-0.35, 0.095, -292.0),
		Vector3(0.35, 0.095, -292.0),
	])
	var col := CollisionShape3D.new()
	var convex := ConvexPolygonShape3D.new()
	convex.points = pts
	col.shape = convex
	berm.add_child(col)

	var mesh_inst := MeshInstance3D.new()
	var arr_mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Left slope
	st.add_vertex(Vector3(-1.6, 0.0, -214.0))
	st.add_vertex(Vector3(-0.35, 0.095, -218.0))
	st.add_vertex(Vector3(-0.35, 0.095, -292.0))
	st.add_vertex(Vector3(-1.6, 0.0, -214.0))
	st.add_vertex(Vector3(-0.35, 0.095, -292.0))
	st.add_vertex(Vector3(-1.6, 0.0, -296.0))
	# Top cap
	st.add_vertex(Vector3(-0.35, 0.095, -218.0))
	st.add_vertex(Vector3(0.35, 0.095, -218.0))
	st.add_vertex(Vector3(0.35, 0.095, -292.0))
	st.add_vertex(Vector3(-0.35, 0.095, -218.0))
	st.add_vertex(Vector3(0.35, 0.095, -292.0))
	st.add_vertex(Vector3(-0.35, 0.095, -292.0))
	# Right slope
	st.add_vertex(Vector3(0.35, 0.095, -218.0))
	st.add_vertex(Vector3(1.6, 0.0, -214.0))
	st.add_vertex(Vector3(1.6, 0.0, -296.0))
	st.add_vertex(Vector3(0.35, 0.095, -218.0))
	st.add_vertex(Vector3(1.6, 0.0, -296.0))
	st.add_vertex(Vector3(0.35, 0.095, -292.0))
	st.generate_normals()
	st.commit(arr_mesh)
	mesh_inst.mesh = arr_mesh
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.75, 0.79, 0.84, 1.0)
	bmat.roughness = 0.65
	mesh_inst.material_override = bmat
	berm.add_child(mesh_inst)
	add_child(berm)


func _build_mud_bog_zone() -> void:
	# Zone 4: z = -300 to -390 (NorCal red clay turnout; bypass strip along right edge x=+14..+22)
	_make_static_slab(
		"MudBogFloor",
		Vector3(-4.0, -0.23, -345.0),
		Vector3(32.0, 0.50, 90.0),
		Color(0.34, 0.19, 0.11),
		mud_mat,
		0.92
	)
	_make_fluid_volume(
		"MudBogVolume",
		Vector3(-4.0, 0.20, -345.0),
		Vector3(32.0, 0.40, 86.0),
		Color(0.38, 0.20, 0.10),
		mud_mat,
		0.14,
		0.38,
		0.72
	)


func _build_packed_snow_zone() -> void:
	# Zone 5: z = -390 to -500 (wide Tahoe corduroy snow corridor + slalom cones)
	_make_static_slab(
		"PackedSnowCorridor",
		Vector3(0.0, -0.23, -445.0),
		Vector3(46.0, 0.50, 110.0),
		Color(0.88, 0.92, 0.97),
		snow_mat,
		0.78
	)
	# Slalom cones for AWD drift testing
	for i in range(6):
		var z_cone: float = -408.0 - float(i) * 14.0
		var x_cone: float = 4.5 if (i % 2 == 0) else -4.5
		_add_cone(Vector3(x_cone, 0.02, z_cone))


func _build_black_ice_zone() -> void:
	# Zone 6: z = -500 to -600
	# Split-mu! Left side (x = -18..0) is Black Ice; Right side (x = 0..+18) is Dry/Packed Snow strip
	# Full Black Ice main sheet from z = -500..-555 on left half and z = -555..-600 full width
	_make_static_slab(
		"BlackIce_SplitLeft",
		Vector3(-9.0, -0.225, -527.5),
		Vector3(18.0, 0.50, 55.0),
		Color(0.09, 0.11, 0.15),
		ice_mat,
		0.08,
		0.28
	)
	_make_static_slab(
		"BlackIce_FullWidth",
		Vector3(0.0, -0.225, -577.5),
		Vector3(40.0, 0.50, 45.0),
		Color(0.09, 0.11, 0.15),
		ice_mat,
		0.08,
		0.28
	)
	# Visual glossy center seam label marker
	_add_stripe(Vector3(0.0, 0.032, -527.5), Vector3(0.18, 0.01, 54.0), Color(0.95, 0.45, 0.15))


func _build_drift_pad() -> void:
	# Wide Packed Snow drift pad off to the right of the start apron for instant DiRT Rally donuts
	_make_static_slab(
		"SnowDriftPad",
		Vector3(52.0, -0.23, -15.0),
		Vector3(56.0, 0.50, 72.0),
		Color(0.86, 0.90, 0.96),
		snow_mat,
		0.76
	)
	for i in range(4):
		var ang: float = float(i) * TAU / 4.0
		_add_cone(Vector3(52.0 + cos(ang) * 14.0, 0.02, -15.0 + sin(ang) * 14.0))


func _add_cone(pos: Vector3) -> void:
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.22
	cm.height = 0.58
	cone.mesh = cm
	cone.position = pos + Vector3(0.0, 0.29, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.98, 0.42, 0.08)
	mat.roughness = 0.45
	cone.material_override = mat
	add_child(cone)


func _build_guardrails() -> void:
	# Outer containment rails along the west edge and east edge (skipping drift pad opening)
	_make_static_slab("GuardrailWest", Vector3(-24.2, 0.55, -310.0), Vector3(0.5, 1.1, 680.0), Color(0.62, 0.64, 0.68), dry_mat, 0.5, 0.5)
	_make_static_slab("GuardrailEastFar", Vector3(24.2, 0.55, -352.0), Vector3(0.5, 1.1, 595.0), Color(0.62, 0.64, 0.68), dry_mat, 0.5, 0.5)
	_make_static_slab("GuardrailNorthEnd", Vector3(0.0, 0.55, -650.0), Vector3(49.0, 1.1, 0.5), Color(0.62, 0.64, 0.68), dry_mat, 0.5, 0.5)
	_make_static_slab("GuardrailSouthEnd", Vector3(0.0, 0.55, 30.0), Vector3(49.0, 1.1, 0.5), Color(0.62, 0.64, 0.68), dry_mat, 0.5, 0.5)


func _build_overhead_signs() -> void:
	_add_gantry(-36.0, "PENN VALLEY PROVING GROUND  |  ELEV 1,400 FT\n[8-0] Car (AWD/FWD/RWD)   [1-3] Tires   [4-6] Diff   [7] Lift")
	_add_gantry(-118.0, "ZONE 2: WET PUDDLE (LEFT LANE = ASYMMETRIC YAW)")
	_add_gantry(-210.0, "ZONE 3: SLUSH RIDGE (CROSS THE 9cm PLOW BERM)")
	_add_gantry(-298.0, "ZONE 4: NORCAL RED-CLAY MUD BOG")
	_add_gantry(-390.0, "ZONE 5: PACKED SNOW & DRIFT SLALOM")
	_add_gantry(-498.0, "ZONE 6: BLACK ICE  |  LEFT = ICE, RIGHT = DRY (SPLIT-µ)")
	_add_gantry(-602.0, "TURNAROUND APRON  —  [R] RESET TO START")


func _add_gantry(z_pos: float, text: String) -> void:
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.32, 0.34, 0.36)
	for x_p in [-13.5, 13.5]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.32, 6.2, 0.32)
		post.mesh = pm
		post.position = Vector3(x_p, 3.1, z_pos)
		post.material_override = post_mat
		add_child(post)

	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(27.4, 1.35, 0.25)
	bar.mesh = bm
	bar.position = Vector3(0.0, 5.7, z_pos)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.09, 0.29, 0.19)
	bmat.roughness = 0.6
	bar.material_override = bmat
	add_child(bar)

	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = Vector3(0.0, 5.72, z_pos + 0.16)
	lbl.font_size = 56
	lbl.pixel_size = 0.011
	lbl.modulate = Color(0.97, 0.96, 0.92)
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.04, 0.1, 0.06)
	add_child(lbl)


func _build_foothills_scenery() -> void:
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.30, 0.20, 0.12)
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.14, 0.26, 0.15)
	leaf_mat.roughness = 0.9

	var rng := RandomNumberGenerator.new()
	rng.seed = 4205
	for i in range(64):
		var side: float = -1.0 if (i % 2 == 0) else 1.0
		var z_t: float = rng.randf_range(-640.0, 20.0)
		var x_t: float = side * rng.randf_range(31.0, 90.0)
		# Keep the snow drift pad clear
		if x_t > 22.0 and z_t > -56.0 and z_t < 24.0:
			continue
		var h: float = rng.randf_range(7.0, 14.0)
		var tree := Node3D.new()
		tree.position = Vector3(x_t, 0.0, z_t)

		var trunk := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.22
		tm.bottom_radius = 0.35
		tm.height = h * 0.35
		trunk.mesh = tm
		trunk.position.y = h * 0.175
		trunk.material_override = trunk_mat
		tree.add_child(trunk)

		var crown := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = rng.randf_range(2.1, 3.4)
		cm.height = h * 0.78
		crown.mesh = cm
		crown.position.y = h * 0.6
		crown.material_override = leaf_mat
		tree.add_child(crown)

		add_child(tree)


func _build_salty_dale_corner() -> void:
	# Place Salty Dale + beer cooler on the start apron to the left of spawn
	var npc := NpcInteractable.new()
	npc.name = "SaltyDale"
	npc.position = Vector3(-5.8, 0.0, -3.5)
	npc.rotation.y = deg_to_rad(130.0)

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.75
	col.shape = cap
	col.position.y = 0.88
	npc.add_child(col)

	# Simple stylized character mesh (flannel torso, jeans, beanie, head)
	var jeans := MeshInstance3D.new()
	var jm := BoxMesh.new()
	jm.size = Vector3(0.42, 0.75, 0.26)
	jeans.mesh = jm
	jeans.position.y = 0.38
	var jmat := StandardMaterial3D.new()
	jmat.albedo_color = Color(0.18, 0.26, 0.42)
	jeans.material_override = jmat
	npc.add_child(jeans)

	var flannel := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.52, 0.64, 0.30)
	flannel.mesh = fm
	flannel.position.y = 1.07
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.68, 0.16, 0.14)
	flannel.material_override = fmat
	npc.add_child(flannel)

	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.18
	hm.height = 0.36
	head.mesh = hm
	head.position.y = 1.56
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.86, 0.69, 0.56)
	head.material_override = hmat
	npc.add_child(head)

	var beanie := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.195
	bm.height = 0.22
	beanie.mesh = bm
	beanie.position.y = 1.66
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.16, 0.36, 0.20)
	beanie.material_override = bmat
	npc.add_child(beanie)

	var lbl := Label3D.new()
	lbl.text = "Salty Dale\n[F3] Talk & Cooler"
	lbl.position = Vector3(0.0, 2.25, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 38
	lbl.outline_size = 6
	npc.add_child(lbl)

	add_child(npc)
	dale_npc = npc

	# Red cooler next to Dale
	var cooler := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.75, 0.45, 0.46)
	cooler.mesh = cm
	cooler.position = Vector3(-5.0, 0.225, -4.1)
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.82, 0.14, 0.12)
	cmat.roughness = 0.4
	cooler.material_override = cmat
	add_child(cooler)
