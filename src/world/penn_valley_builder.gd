class_name PennValleyBuilder
extends Node3D

var dry_mat: SurfaceMaterialResource
var wet_mat: SurfaceMaterialResource
var slush_mat: SurfaceMaterialResource
var mud_mat: SurfaceMaterialResource
var snow_mat: SurfaceMaterialResource
var ice_mat: SurfaceMaterialResource
var dirt_mat: SurfaceMaterialResource

var dale_npc: NpcInteractable


func _ready() -> void:
	dry_mat = load(PartCatalog.SURFACE_DRY) as SurfaceMaterialResource
	wet_mat = load(PartCatalog.SURFACE_WET) as SurfaceMaterialResource
	slush_mat = load(PartCatalog.SURFACE_SLUSH) as SurfaceMaterialResource
	mud_mat = load(PartCatalog.SURFACE_MUD) as SurfaceMaterialResource
	snow_mat = load(PartCatalog.SURFACE_SNOW) as SurfaceMaterialResource
	ice_mat = load(PartCatalog.SURFACE_ICE) as SurfaceMaterialResource
	dirt_mat = load(PartCatalog.SURFACE_DIRT) as SurfaceMaterialResource

	_build_foothills_terrain()
	_build_road_loop()
	_build_corner_aprons()
	_build_surface_features()
	_build_town_buildings()
	_build_signs_and_markers()
	_build_pines_and_hills()
	_build_salty_dale()


func _make_static_slab(
	slab_name: String,
	pos: Vector3,
	size: Vector3,
	color: Color,
	surface: SurfaceMaterialResource,
	roughness: float = 0.86,
	metallic: float = 0.0
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = slab_name
	body.position = pos
	body.collision_layer = 1 # WorldRoad
	body.collision_mask = 0
	body.set_meta("surface_material", surface)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	mi.material_override = mat
	body.add_child(mi)

	add_child(body)
	return body


func _make_fluid_volume(
	vol_name: String,
	pos: Vector3,
	size: Vector3,
	color: Color,
	surface: SurfaceMaterialResource,
	depth_m: float,
	alpha: float = 0.60,
	roughness: float = 0.12
) -> Area3D:
	var area := Area3D.new()
	area.name = vol_name
	area.position = pos
	area.collision_layer = 4 # FluidVolume
	area.collision_mask = 0
	area.monitoring = false
	area.monitorable = true
	area.set_meta("surface_material", surface)
	area.set_meta("fluid_depth_m", depth_m)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	area.add_child(col)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, minf(size.y, maxf(depth_m, 0.03)), size.z)
	mi.mesh = bm
	mi.position.y = -size.y * 0.5 + bm.size.y * 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.roughness = roughness
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	area.add_child(mi)

	add_child(area)
	return area


func _add_stripe(pos: Vector3, size: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.78
	mi.material_override = mat
	add_child(mi)


func _build_foothills_terrain() -> void:
	# Wide drivable foothills meadow floor (y top = -0.04 so road slabs sit cleanly at y = 0.0!)
	# Uses Dirt/Gravel physics so even if you rally wide off-road you never fall through or get stuck!
	_make_static_slab(
		"FoothillsGround",
		Vector3(120.0, -0.54, -100.0),
		Vector3(760.0, 1.0, 760.0),
		Color(0.32, 0.35, 0.22),
		dirt_mat,
		0.96
	)


func _build_road_loop() -> void:
	# Segment 1: Penn Valley Dr (West Town Main Strip, x=0, z=+40..-240, Dry Asphalt, 20m wide)
	_make_static_slab(
		"PennValleyDr",
		Vector3(0.0, -0.25, -100.0),
		Vector3(20.0, 0.50, 280.0),
		Color(0.22, 0.23, 0.25),
		dry_mat,
		0.86
	)
	for i in range(28):
		_add_stripe(Vector3(0.0, 0.008, 30.0 - float(i) * 9.5), Vector3(0.22, 0.01, 4.0), Color(0.92, 0.78, 0.20))

	# Segment 2: Spenceville Dirt Rally Rd (North Eastbound, x=0..+240, z=-240, Dirt/Gravel, 20m wide)
	_make_static_slab(
		"SpencevilleDirtRd",
		Vector3(120.0, -0.245, -240.0),
		Vector3(240.0, 0.50, 20.0),
		Color(0.54, 0.41, 0.29),
		dirt_mat,
		0.94
	)

	# Segment 3: Hwy 20 Upper Foothills Snow Pass (East Return, x=+240, z=-240..+40, 20m wide)
	# North part (z=-240..-160): Dirt transition
	_make_static_slab(
		"Hwy20_DirtApproach",
		Vector3(240.0, -0.245, -200.0),
		Vector3(20.0, 0.50, 80.0),
		Color(0.54, 0.41, 0.29),
		dirt_mat,
		0.94
	)
	# Middle part (z=-160..-30): Packed Snow Rally Pass
	_make_static_slab(
		"Hwy20_SnowPass",
		Vector3(240.0, -0.238, -95.0),
		Vector3(22.0, 0.50, 130.0),
		Color(0.88, 0.92, 0.97),
		snow_mat,
		0.76
	)
	# South-East approach (z=-30..+40): Dry Asphalt back to Pleasant Valley Rd
	_make_static_slab(
		"Hwy20_SouthAsphalt",
		Vector3(240.0, -0.25, 5.0),
		Vector3(20.0, 0.50, 70.0),
		Color(0.22, 0.23, 0.25),
		dry_mat,
		0.86
	)

	# Segment 4: Pleasant Valley Rd (South Return to Town, x=+240..0, z=+40, Dry Asphalt, 20m wide)
	_make_static_slab(
		"PleasantValleyRd",
		Vector3(120.0, -0.25, 40.0),
		Vector3(240.0, 0.50, 20.0),
		Color(0.22, 0.23, 0.25),
		dry_mat,
		0.86
	)
	for i in range(24):
		_add_stripe(Vector3(10.0 + float(i) * 9.5, 0.008, 40.0), Vector3(4.0, 0.01, 0.22), Color(0.92, 0.78, 0.20))

	# Shortcut Cross-Road: Mill Creek Gravel Lane (z = -100, x = 0..+240, fast Dirt/Gravel rally stage!)
	_make_static_slab(
		"MillCreekGravelLane",
		Vector3(120.0, -0.244, -100.0),
		Vector3(240.0, 0.50, 15.0),
		Color(0.50, 0.39, 0.27),
		dirt_mat,
		0.94
	)


func _build_corner_aprons() -> void:
	# Generous 36x36 junctions so fast rally entries feel wide and forgiving
	_make_static_slab("Junction_SW", Vector3(0.0, -0.248, 40.0), Vector3(36.0, 0.50, 36.0), Color(0.23, 0.24, 0.26), dry_mat, 0.86)
	_make_static_slab("Junction_SE", Vector3(240.0, -0.248, 40.0), Vector3(36.0, 0.50, 36.0), Color(0.23, 0.24, 0.26), dry_mat, 0.86)
	_make_static_slab("Junction_NW", Vector3(0.0, -0.242, -240.0), Vector3(36.0, 0.50, 36.0), Color(0.50, 0.39, 0.28), dirt_mat, 0.92)
	_make_static_slab("Junction_NE", Vector3(240.0, -0.242, -240.0), Vector3(36.0, 0.50, 36.0), Color(0.50, 0.39, 0.28), dirt_mat, 0.92)


func _build_surface_features() -> void:
	# Asymmetric rain puddle on north end of Penn Valley Dr (left lane)
	_make_fluid_volume(
		"TownRainPuddle",
		Vector3(-4.8, 0.14, -175.0),
		Vector3(9.6, 0.28, 38.0),
		Color(0.12, 0.34, 0.56),
		wet_mat,
		0.042,
		0.58,
		0.06
	)

	# Fun red-clay mud turnout off Spenceville Dirt Rd (optional shortcut/drift bowl)
	_make_static_slab(
		"SpencevilleMudTurnout",
		Vector3(120.0, -0.235, -264.0),
		Vector3(56.0, 0.50, 28.0),
		Color(0.38, 0.22, 0.13),
		mud_mat,
		0.92
	)
	_make_fluid_volume(
		"SpencevilleMudVolume",
		Vector3(120.0, 0.16, -264.0),
		Vector3(52.0, 0.32, 24.0),
		Color(0.38, 0.21, 0.11),
		mud_mat,
		0.085,
		0.66,
		0.38
	)

	# Slush transition patch entering Hwy 20 Snow Pass
	_make_fluid_volume(
		"Hwy20SlushPatch",
		Vector3(240.0, 0.14, -158.0),
		Vector3(20.0, 0.28, 22.0),
		Color(0.66, 0.72, 0.78),
		slush_mat,
		0.06,
		0.56,
		0.45
	)

	# Glossy escapable Black Ice crest patch on Hwy 20 Snow Pass (left lane)
	_make_static_slab(
		"Hwy20BlackIcePatch",
		Vector3(235.5, -0.230, -82.0),
		Vector3(9.5, 0.50, 32.0),
		Color(0.12, 0.16, 0.22),
		ice_mat,
		0.09,
		0.25
	)

	# Rally slalom cones along Hwy 20 Snow Pass
	for i in range(5):
		_add_cone(Vector3(240.0 + (4.5 if i % 2 == 0 else -4.5), 0.02, -136.0 + float(i) * 20.0))


func _add_cone(pos: Vector3) -> void:
	var c := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.06
	cm.bottom_radius = 0.24
	cm.height = 0.62
	c.mesh = cm
	c.position = pos + Vector3(0.0, 0.31, 0.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.98, 0.42, 0.08)
	m.roughness = 0.45
	c.material_override = m
	add_child(c)


func _make_building(b_name: String, pos: Vector3, size: Vector3, wall_color: Color, roof_color: Color, sign_text: String, sign_offset: Vector3, sign_rot_y: float) -> void:
	var b := StaticBody3D.new()
	b.name = b_name
	b.position = pos
	b.collision_layer = 1
	b.collision_mask = 0

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position.y = size.y * 0.5
	b.add_child(col)

	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	body.mesh = bm
	body.position.y = size.y * 0.5
	var wm := StandardMaterial3D.new()
	wm.albedo_color = wall_color
	wm.roughness = 0.85
	body.material_override = wm
	b.add_child(body)

	var roof := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(size.x + 1.2, 0.65, size.z + 1.2)
	roof.mesh = rm
	roof.position.y = size.y + 0.32
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = roof_color
	rmat.roughness = 0.72
	roof.material_override = rmat
	b.add_child(roof)

	var lbl := Label3D.new()
	lbl.text = sign_text
	lbl.position = sign_offset
	lbl.rotation.y = sign_rot_y
	lbl.font_size = 54
	lbl.pixel_size = 0.014
	lbl.modulate = Color(0.98, 0.94, 0.82)
	lbl.outline_size = 8
	b.add_child(lbl)

	add_child(b)


func _build_town_buildings() -> void:
	# West side of Penn Valley Dr
	_make_building("FoothillsGarage", Vector3(-19.5, 0.0, -10.0), Vector3(11.0, 5.2, 16.0), Color(0.62, 0.58, 0.50), Color(0.24, 0.27, 0.30), "FOOTHILLS GARAGE\n(HOME SHOP)", Vector3(5.65, 4.3, 0.0), deg_to_rad(90.0))
	_make_building("PennValleySaloon", Vector3(-19.5, 0.0, -56.0), Vector3(11.0, 5.8, 18.0), Color(0.46, 0.27, 0.16), Color(0.22, 0.16, 0.12), "PENN VALLEY SALOON\nCOLD ONES & DART BOARD", Vector3(5.65, 4.8, 0.0), deg_to_rad(90.0))
	_make_building("TownHall", Vector3(-19.5, 0.0, -140.0), Vector3(10.0, 5.0, 15.0), Color(0.58, 0.52, 0.44), Color(0.25, 0.22, 0.20), "FEED & HARDWARE", Vector3(5.15, 4.0, 0.0), deg_to_rad(90.0))

	# East side of Penn Valley Dr
	_make_building("AutoPartsShop", Vector3(19.5, 0.0, -40.0), Vector3(11.0, 5.0, 17.0), Color(0.28, 0.38, 0.48), Color(0.18, 0.22, 0.26), "AUTO PARTS & TIRES\nLOST & FOUND BIN", Vector3(-5.65, 4.2, 0.0), deg_to_rad(-90.0))
	_make_building("GeneralStore", Vector3(19.5, 0.0, -135.0), Vector3(10.0, 4.6, 14.0), Color(0.68, 0.64, 0.54), Color(0.28, 0.32, 0.24), "GENERAL STORE\nCOFFEE & SNACKS", Vector3(-5.15, 3.8, 0.0), deg_to_rad(-90.0))


func _build_signs_and_markers() -> void:
	_add_road_sign(Vector3(0.0, 0.0, -28.0), 0.0, "PENN VALLEY DR  (TOWN LOOP)\n[8-0] 10 Cars  |  [F4] Proving Ground  |  [M] Mute")
	_add_road_sign(Vector3(16.0, 0.0, -236.0), deg_to_rad(-90.0), "SPENCEVILLE DIRT RD  →  GRAVEL RALLY STAGE")
	_add_road_sign(Vector3(240.0, 0.0, -166.0), 0.0, "HWY 20 SNOW PASS  —  SLUSH / SNOW / ICE")
	_add_road_sign(Vector3(120.0, 0.0, 40.0), deg_to_rad(90.0), "PLEASANT VALLEY RD  ←  BACK TO TOWN")


func _add_road_sign(pos: Vector3, rot_y: float, text: String) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = rot_y
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.32, 0.34, 0.36)
	for xp in [-11.5, 11.5]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.3, 6.2, 0.3)
		post.mesh = pm
		post.position = Vector3(xp, 3.1, 0.0)
		post.material_override = pmat
		g.add_child(post)
	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(23.5, 1.35, 0.24)
	bar.mesh = bm
	bar.position = Vector3(0.0, 5.7, 0.0)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.09, 0.29, 0.19)
	bmat.roughness = 0.6
	bar.material_override = bmat
	g.add_child(bar)
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = Vector3(0.0, 5.72, 0.16)
	lbl.font_size = 52
	lbl.pixel_size = 0.011
	lbl.modulate = Color(0.97, 0.96, 0.92)
	lbl.outline_size = 7
	g.add_child(lbl)
	add_child(g)


func _build_pines_and_hills() -> void:
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.30, 0.20, 0.12)
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.14, 0.27, 0.15)
	leaf_mat.roughness = 0.92
	var hill_mat := StandardMaterial3D.new()
	hill_mat.albedo_color = Color(0.26, 0.31, 0.20)
	hill_mat.roughness = 0.96

	# Distant foothills ridge mounds framing the horizon
	var hill_coords: Array[Vector3] = [
		Vector3(-190, -14, -120), Vector3(120, -18, -420), Vector3(450, -16, -120),
		Vector3(120, -20, 260), Vector3(410, -14, -360), Vector3(-160, -16, -340),
	]
	for hc in hill_coords:
		var mound := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 120.0
		sm.height = 95.0
		mound.mesh = sm
		mound.position = hc
		mound.scale = Vector3(1.6, 0.85, 1.4)
		mound.material_override = hill_mat
		add_child(mound)

	# Scattered ponderosa pines outside the road corridors & buildings
	var rng := RandomNumberGenerator.new()
	rng.seed = 95946
	for _i in range(110):
		var tx: float = rng.randf_range(-110.0, 350.0)
		var tz: float = rng.randf_range(-330.0, 120.0)
		# Keep all 4 road corridors, cross road, and town pads clear
		if absf(tx) < 30.0 and tz > -265.0 and tz < 65.0:
			continue
		if absf(tx - 240.0) < 28.0 and tz > -265.0 and tz < 65.0:
			continue
		if absf(tz + 240.0) < 28.0 and tx > -25.0 and tx < 265.0:
			continue
		if absf(tz - 40.0) < 28.0 and tx > -25.0 and tx < 265.0:
			continue
		if absf(tz + 100.0) < 18.0 and tx > -10.0 and tx < 250.0:
			continue
		if tx > 80.0 and tx < 160.0 and tz < -242.0 and tz > -290.0:
			continue

		var h: float = rng.randf_range(8.0, 15.0)
		var tree := Node3D.new()
		tree.position = Vector3(tx, -0.04, tz)
		var trunk := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.22
		tm.bottom_radius = 0.36
		tm.height = h * 0.35
		trunk.mesh = tm
		trunk.position.y = h * 0.175
		trunk.material_override = trunk_mat
		tree.add_child(trunk)
		var crown := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = rng.randf_range(2.2, 3.6)
		cm.height = h * 0.78
		crown.mesh = cm
		crown.position.y = h * 0.62
		crown.material_override = leaf_mat
		tree.add_child(crown)
		add_child(tree)


func _build_salty_dale() -> void:
	var npc := NpcInteractable.new()
	npc.name = "SaltyDale"
	npc.position = Vector3(-7.6, 0.0, -6.5)
	npc.rotation.y = deg_to_rad(125.0)

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.75
	col.shape = cap
	col.position.y = 0.88
	npc.add_child(col)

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

	var cooler := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.75, 0.45, 0.46)
	cooler.mesh = cm
	cooler.position = Vector3(-6.8, 0.225, -7.2)
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.82, 0.14, 0.12)
	cmat.roughness = 0.4
	cooler.material_override = cmat
	add_child(cooler)
