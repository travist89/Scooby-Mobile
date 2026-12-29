class_name NevadaCityWorld
extends Node3D

signal elevation_updated(elev_ft: float, road_name: String)

const DATA_DIR: String = "res://data/maps/nevada_city"

var dry_mat: SurfaceMaterialResource
var dirt_mat: SurfaceMaterialResource
var snow_mat: SurfaceMaterialResource

var manifest: Dictionary = {}
var heightmap: PackedFloat32Array = PackedFloat32Array()
var forest_mask: PackedByteArray = PackedByteArray()
var grid_size: int = 2049
var cell_size_m: float = 7.8125
var half_extent_m: float = 8000.0
var chunks_per_axis: int = 16
var chunk_cells: int = 128
var chunk_size_m: float = 1000.0
var origin_elev_m: float = 753.7
var snow_elev_real_m: float = 960.0

var tracked_target: Node3D
var dale_npc: NpcInteractable

var _detailed_chunks: Dictionary = {} # Vector2i -> Node3D
var _distant_chunks: Dictionary = {}  # Vector2i -> Node3D
var _current_center_chunk: Vector2i = Vector2i(-99, -99)
var _chunk_check_accum: float = 0.0
var _active_tree_positions: Array[Vector2] = []
var _active_tree_count: int = 0
var _active_pole_count: int = 0

var _terrain_mat: ShaderMaterial
var _asphalt_mat: ShaderMaterial
var _shoulder_mat: StandardMaterial3D
var _yellow_stripe_mat: StandardMaterial3D
var _white_stripe_mat: StandardMaterial3D
var _dirt_mat_vis: StandardMaterial3D
var _snow_mat_vis: StandardMaterial3D
var _bld_wall_mat: StandardMaterial3D
var _bld_roof_mat: StandardMaterial3D
var _bld_win_mat: StandardMaterial3D
var _bld_trim_mat: StandardMaterial3D
var _foliage_mat: StandardMaterial3D
var _bark_mat: StandardMaterial3D
var _oak_canopy_mat: StandardMaterial3D
var _pole_mat: StandardMaterial3D
var _wire_mat: StandardMaterial3D
var _pine_mesh: ArrayMesh
var _cedar_mesh: ArrayMesh
var _oak_mesh: ArrayMesh
var _bush_mesh: ArrayMesh
var _pole_mesh: ArrayMesh


func _ready() -> void:
	dry_mat = load(PartCatalog.SURFACE_DRY) as SurfaceMaterialResource
	dirt_mat = load(PartCatalog.SURFACE_DIRT) as SurfaceMaterialResource
	snow_mat = load(PartCatalog.SURFACE_SNOW) as SurfaceMaterialResource

	if not _load_baked_data():
		printerr("[NevadaCityWorld] Missing baked data in ", DATA_DIR)
		return
	_init_materials()

	var sp: Dictionary = manifest.get("spawn", {})
	var sp_pos := Vector3(float(sp.get("x", 0.0)), float(sp.get("y", 1.0)), float(sp.get("z", 0.0)))
	_update_streamed_chunks(sp_pos)
	_build_salty_dale(sp_pos, float(sp.get("yaw", 0.0)))


func _init_materials() -> void:
	var terrain_shader := Shader.new()
	terrain_shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float origin_elev_m = 753.7;
uniform float snow_elev_real_m = 960.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	return vnoise(p) * 0.65 + vnoise(p * 2.31 + vec2(17.4, 9.2)) * 0.35;
}

vec3 srgb_to_lin(vec3 c) {
	return pow(max(c, vec3(0.0)), vec3(2.2));
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float n_macro = fbm2(wp * 0.011);
	float n_mid = fbm2(wp * 0.065);
	float n_fine = vnoise(wp * 0.38);

	// Rich Sierra red-clay dirt base (authored in sRGB, converted to linear to match StandardMaterial3D)
	vec3 clay_deep = vec3(0.41, 0.19, 0.11);
	vec3 clay_warm = vec3(0.52, 0.26, 0.14);
	vec3 loam_dark = vec3(0.29, 0.14, 0.09);
	vec3 base_clay = mix(clay_deep, clay_warm, clamp(n_macro * 0.72 + n_fine * 0.28, 0.0, 1.0));
	base_clay = mix(base_clay, loam_dark, smoothstep(0.60, 0.88, n_mid) * 0.36);

	// Patchy pine-forest moss and green grass sitting on top of red dirt
	float flat_mask = smoothstep(0.76, 0.90, v_world_normal.y);
	float grass_patch = smoothstep(0.28, 0.62, n_macro * 0.62 + n_mid * 0.38);
	float green_amt = flat_mask * grass_patch * 0.84;
	vec3 grass_col = mix(vec3(0.18, 0.31, 0.11), vec3(0.28, 0.40, 0.15), n_mid);
	vec3 col = mix(base_clay, grass_col, green_amt);

	// Steep canyon cut banks expose Sierra granite blended with red clay streaks
	float rock_mask = 1.0 - smoothstep(0.62, 0.76, v_world_normal.y);
	vec3 granite = mix(vec3(0.36, 0.33, 0.30), vec3(0.46, 0.41, 0.36), n_mid);
	vec3 rock_col = mix(granite, clay_deep, n_fine * 0.30);
	col = mix(col, rock_col, rock_mask);

	// Subtle real-elevation snowline above 960m
	float real_h = origin_elev_m + v_world_pos.y;
	float snow_t = smoothstep(snow_elev_real_m - 70.0, snow_elev_real_m + 15.0, real_h);
	float snow_slope = smoothstep(0.60, 0.85, v_world_normal.y);
	vec3 snow_col = mix(vec3(0.80, 0.86, 0.92), vec3(0.90, 0.93, 0.96), n_mid);
	col = mix(col, snow_col, snow_t * snow_slope);

	ALBEDO = srgb_to_lin(col);
	ROUGHNESS = mix(0.96, 0.78, snow_t * snow_slope);
}
"""
	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = terrain_shader
	_terrain_mat.set_shader_parameter("origin_elev_m", origin_elev_m)
	_terrain_mat.set_shader_parameter("snow_elev_real_m", snow_elev_real_m)

	var asphalt_shader := Shader.new()
	asphalt_shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float macro = vnoise(wp * 0.055);
	float grain = vnoise(wp * 0.95);
	float dust_n = vnoise(wp * 0.14 + vec2(5.1, 13.7));
	vec3 dark_a = vec3(0.16, 0.16, 0.17);
	vec3 light_a = vec3(0.24, 0.23, 0.22);
	vec3 col = mix(dark_a, light_a, clamp(macro * 0.6 + grain * 0.4, 0.0, 1.0));
	// Subtle Sierra red-clay dust tracked across weathered rural asphalt
	vec3 red_dust = vec3(0.43, 0.22, 0.13);
	col = mix(col, red_dust, smoothstep(0.45, 0.90, dust_n) * 0.22);
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
	ROUGHNESS = mix(0.82, 0.94, dust_n);
}
"""
	_asphalt_mat = ShaderMaterial.new()
	_asphalt_mat.shader = asphalt_shader

	_shoulder_mat = StandardMaterial3D.new()
	_shoulder_mat.albedo_color = Color(0.44, 0.21, 0.12, 1.0)
	_shoulder_mat.roughness = 0.96

	_yellow_stripe_mat = StandardMaterial3D.new()
	_yellow_stripe_mat.albedo_color = Color(0.90, 0.72, 0.18, 1.0)
	_yellow_stripe_mat.roughness = 0.74

	_white_stripe_mat = StandardMaterial3D.new()
	_white_stripe_mat.albedo_color = Color(0.86, 0.85, 0.81, 1.0)
	_white_stripe_mat.roughness = 0.76

	_dirt_mat_vis = StandardMaterial3D.new()
	_dirt_mat_vis.albedo_color = Color(0.47, 0.23, 0.13, 1.0)
	_dirt_mat_vis.roughness = 0.96

	_snow_mat_vis = StandardMaterial3D.new()
	_snow_mat_vis.albedo_color = Color(0.88, 0.92, 0.97, 1.0)
	_snow_mat_vis.roughness = 0.74

	_bld_wall_mat = StandardMaterial3D.new()
	_bld_wall_mat.vertex_color_use_as_albedo = true
	_bld_wall_mat.roughness = 0.88

	_bld_roof_mat = StandardMaterial3D.new()
	_bld_roof_mat.vertex_color_use_as_albedo = true
	_bld_roof_mat.roughness = 0.84

	_bld_win_mat = StandardMaterial3D.new()
	_bld_win_mat.albedo_color = Color(0.10, 0.14, 0.19, 1.0)
	_bld_win_mat.roughness = 0.22
	_bld_win_mat.metallic = 0.35

	_bld_trim_mat = StandardMaterial3D.new()
	_bld_trim_mat.albedo_color = Color(0.20, 0.16, 0.13, 1.0)
	_bld_trim_mat.roughness = 0.86

	_foliage_mat = StandardMaterial3D.new()
	_foliage_mat.vertex_color_use_as_albedo = true
	_foliage_mat.roughness = 0.90

	_bark_mat = StandardMaterial3D.new()
	_bark_mat.vertex_color_use_as_albedo = false
	_bark_mat.albedo_color = Color(0.24, 0.18, 0.13, 1.0)
	_bark_mat.roughness = 0.96

	_oak_canopy_mat = StandardMaterial3D.new()
	_oak_canopy_mat.vertex_color_use_as_albedo = true
	_oak_canopy_mat.roughness = 0.88

	_pole_mat = StandardMaterial3D.new()
	_pole_mat.vertex_color_use_as_albedo = true
	_pole_mat.roughness = 0.92

	_wire_mat = StandardMaterial3D.new()
	_wire_mat.albedo_color = Color(0.08, 0.08, 0.09, 1.0)
	_wire_mat.roughness = 0.65
	_wire_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_pine_mesh = _build_pine_mesh()
	_cedar_mesh = _build_cedar_mesh()
	_oak_mesh = _build_oak_mesh()
	_bush_mesh = _build_bush_mesh()
	_pole_mesh = _build_pole_mesh()


func _add_outward_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward_hint: Vector3, col: Color) -> void:
	# Godot 4.6 front-face winding is CW from outside: (c - a) x (b - a) points along outward normal.
	var n: Vector3 = (c - a).cross(b - a)
	var v1: Vector3 = b
	var v2: Vector3 = c
	if n.dot(outward_hint) < 0.0:
		v1 = c
		v2 = b
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(v1)
	st.set_color(col)
	st.add_vertex(v2)


func _add_outward_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward_hint: Vector3, col: Color) -> void:
	_add_outward_tri(st, a, b, c, outward_hint, col)
	_add_outward_tri(st, a, c, d, outward_hint, col)


func _add_tapered_limb(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, segs: int, col: Color) -> void:
	var axis: Vector3 = p1 - p0
	if axis.length_squared() < 0.0001:
		return
	var dir: Vector3 = axis.normalized()
	var ref_up: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var u: Vector3 = dir.cross(ref_up).normalized()
	var v: Vector3 = dir.cross(u).normalized()
	for i in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var d0: Vector3 = u * cos(a0) + v * sin(a0)
		var d1: Vector3 = u * cos(a1) + v * sin(a1)
		var b0: Vector3 = p0 + d0 * r0
		var b1: Vector3 = p0 + d1 * r0
		var t0: Vector3 = p1 + d0 * r1
		var t1: Vector3 = p1 + d1 * r1
		var out_n: Vector3 = (d0 + d1).normalized()
		_add_outward_quad(st, b0, b1, t1, t0, out_n, col)


func _build_pine_mesh() -> ArrayMesh:
	# Multi-bough Sierra Ponderosa Pine (~26 m tall, clear trunk 0..5.8 m)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark_lo := Color(0.28, 0.17, 0.10)
	var bark_hi := Color(0.36, 0.22, 0.13)
	_add_tapered_limb(st, Vector3(0.0, -0.4, 0.0), Vector3(0.0, 2.2, 0.0), 0.72, 0.44, 8, bark_lo)
	_add_tapered_limb(st, Vector3(0.0, 2.0, 0.0), Vector3(0.0, 24.5, 0.0), 0.44, 0.12, 8, bark_hi)

	var rng := RandomNumberGenerator.new()
	rng.seed = 4401
	var whorls: int = 7
	var needle_tones: Array[Color] = [
		Color(0.07, 0.17, 0.08),
		Color(0.09, 0.21, 0.10),
		Color(0.11, 0.25, 0.11),
		Color(0.14, 0.29, 0.13),
	]
	for w in range(whorls):
		var t: float = float(w) / float(whorls - 1)
		var wy: float = lerpf(6.0, 21.6, t)
		var base_reach: float = lerpf(5.0, 1.65, pow(t, 0.85))
		var bough_count: int = 7 if w < 4 else 5
		var angle_offset: float = float(w) * 0.58
		var whorl_col: Color = needle_tones[mini(w / 2, needle_tones.size() - 1)]
		for b in range(bough_count):
			var ang: float = angle_offset + TAU * float(b) / float(bough_count) + rng.randf_range(-0.18, 0.18)
			var reach: float = base_reach * rng.randf_range(0.78, 1.24)
			var droop: float = rng.randf_range(-1.45, -0.35) * (1.0 - t * 0.55)
			var radial := Vector3(cos(ang), 0.0, sin(ang))
			var b_end: Vector3 = Vector3(0.0, wy + droop, 0.0) + radial * reach
			var b_mid: Vector3 = Vector3(0.0, wy + droop * 0.35 + 0.15, 0.0) + radial * (reach * 0.52)
			# Visible dark limb tucked under needle mass
			_add_tapered_limb(st, Vector3(0.0, wy + 0.25, 0.0), b_end * Vector3(0.88, 1.0, 0.88) + Vector3(0.0, 0.05, 0.0), 0.14, 0.05, 4, bark_lo)
			# Crisp ruffled drooping needle fans instead of smooth rounded bubbles
			var fan_r: float = reach * 0.54
			var fan_h: float = lerpf(1.75, 1.15, t)
			_add_fluted_tier_to_st(st, b_mid + Vector3(0.0, -0.15, 0.0), fan_r, fan_r * 0.28, fan_h, 8, rng, whorl_col.darkened(0.06))
			_add_fluted_tier_to_st(st, b_end + Vector3(0.0, -0.25, 0.0), fan_r * 0.85, fan_r * 0.18, fan_h * 0.85, 8, rng, whorl_col.lightened(0.05))
	# Crown leader tuft
	_add_fluted_tier_to_st(st, Vector3(0.0, 21.6, 0.0), 1.85, 0.15, 4.4, 8, rng, Color(0.13, 0.28, 0.12))
	st.generate_normals()
	return st.commit()


func _build_cedar_mesh() -> ArrayMesh:
	# Feathery Incense Cedar (~22 m tall, cascading dense tiers 3.5..22 m, fibrous red trunk)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.38, 0.20, 0.12)
	_add_tapered_limb(st, Vector3(0.0, -0.4, 0.0), Vector3(0.0, 20.5, 0.0), 0.62, 0.10, 7, bark)

	var rng := RandomNumberGenerator.new()
	rng.seed = 4402
	var tiers: int = 6
	for ti in range(tiers):
		var t: float = float(ti) / float(tiers - 1)
		var ty: float = lerpf(3.6, 17.8, t)
		var r_bot: float = lerpf(4.0, 1.45, t)
		var r_top: float = lerpf(1.3, 0.35, t)
		var h: float = lerpf(4.2, 3.0, t)
		var col := Color(0.13 + t * 0.04, 0.26 + t * 0.07, 0.13 + t * 0.02)
		_add_fluted_tier_to_st(st, Vector3(0.0, ty, 0.0), r_bot, r_top, h, 10, rng, col)
	_add_cone_to_st(st, Vector3(0.0, 19.2, 0.0), 1.25, 0.0, 3.2, 7, Color(0.17, 0.34, 0.15))
	st.generate_normals()
	return st.commit()


func _add_fluted_tier_to_st(st: SurfaceTool, base: Vector3, r_bot: float, r_top: float, h: float, segs: int, rng: RandomNumberGenerator, col: Color) -> void:
	var bot_pts: Array[Vector3] = []
	var top_pts: Array[Vector3] = []
	for i in range(segs):
		var ang: float = TAU * float(i) / float(segs)
		var flare: float = 1.20 if (i % 2 == 0) else 0.78
		var jitter: float = rng.randf_range(0.90, 1.12)
		var drop: float = rng.randf_range(-0.55, 0.05) if (i % 2 == 0) else 0.25
		bot_pts.append(base + Vector3(cos(ang) * r_bot * flare * jitter, drop, sin(ang) * r_bot * flare * jitter))
		top_pts.append(base + Vector3(cos(ang) * r_top * jitter, h, sin(ang) * r_top * jitter))
	var center_bot := base + Vector3(0.0, 0.2, 0.0)
	for i in range(segs):
		var ni: int = (i + 1) % segs
		var out_dir: Vector3 = ((bot_pts[i] + bot_pts[ni]) * 0.5 - Vector3(base.x, base.y + h * 0.35, base.z)).normalized()
		_add_outward_quad(st, bot_pts[i], bot_pts[ni], top_pts[ni], top_pts[i], out_dir, col.lightened(0.04 if (i % 2 == 0) else -0.06))
		_add_outward_tri(st, bot_pts[i], center_bot, bot_pts[ni], Vector3.DOWN, col.darkened(0.28))


func _build_oak_mesh() -> ArrayMesh:
	# Multi-surface Foothill Oak / Autumn Maple:
	#   Surface 0: dark leaning trunk + 4 angled primary limbs (_bark_mat, ignores instance color)
	#   Surface 1: 10 overlapping canopy clusters arching toward +Z (_oak_canopy_mat, instance-tinted)
	var st_bark := SurfaceTool.new()
	st_bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.24, 0.18, 0.13)
	var p_root := Vector3(0.0, -0.45, 0.0)
	var p_fork := Vector3(0.0, 4.4, 0.85)
	_add_tapered_limb(st_bark, p_root, Vector3(0.0, 1.8, 0.2), 0.68, 0.46, 7, bark)
	_add_tapered_limb(st_bark, Vector3(0.0, 1.6, 0.18), p_fork, 0.46, 0.30, 7, bark)

	var limb_ends: Array[Vector3] = [
		Vector3(-2.6, 7.2, 0.35),
		Vector3(2.4, 7.5, 1.35),
		Vector3(0.2, 8.1, 3.85),   # Strong road-overhanging limb (+Z)
		Vector3(-0.7, 8.8, 1.90),  # Upper arching crown limb
	]
	for lend in limb_ends:
		_add_tapered_limb(st_bark, p_fork, lend, 0.24, 0.09, 5, bark)
	st_bark.generate_normals()
	var mesh: ArrayMesh = st_bark.commit()
	mesh.surface_set_material(0, _bark_mat)

	var st_leaf := SurfaceTool.new()
	st_leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clusters: Array = [
		[Vector3(-2.8, 7.5, 0.3), Vector3(2.3, 1.8, 2.2), 0.88],
		[Vector3(-1.8, 8.4, -0.3), Vector3(2.1, 1.7, 2.0), 0.84],
		[Vector3(2.5, 7.8, 1.4), Vector3(2.4, 1.9, 2.3), 0.94],
		[Vector3(1.8, 8.8, 0.7), Vector3(2.0, 1.6, 2.0), 0.98],
		[Vector3(0.2, 8.2, 4.1), Vector3(2.7, 1.8, 2.6), 1.00],  # Overhanging canopy lobe
		[Vector3(1.2, 7.6, 3.2), Vector3(2.1, 1.5, 2.1), 0.92],
		[Vector3(-1.2, 7.7, 2.8), Vector3(2.1, 1.5, 2.2), 0.90],
		[Vector3(-0.6, 9.4, 1.8), Vector3(2.5, 1.9, 2.4), 1.00],
		[Vector3(0.4, 9.8, 2.6), Vector3(2.2, 1.6, 2.1), 0.96],
		[Vector3(0.0, 8.5, 1.1), Vector3(2.8, 1.9, 2.5), 0.86],
	]
	for cl in clusters:
		var shade: float = float(cl[2])
		_add_blob_to_st(st_leaf, cl[0] as Vector3, cl[1] as Vector3, Color(shade, shade * 0.96, shade * 0.90))
	st_leaf.generate_normals()
	st_leaf.commit(mesh)
	mesh.surface_set_material(1, _oak_canopy_mat)
	return mesh


func _build_bush_mesh() -> ArrayMesh:
	# Multi-stem manzanita / chaparral shrub
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem := Color(0.36, 0.16, 0.11) # Distinctive reddish manzanita bark
	_add_tapered_limb(st, Vector3(0.0, -0.1, 0.0), Vector3(0.65, 0.85, 0.35), 0.09, 0.04, 4, stem)
	_add_tapered_limb(st, Vector3(0.0, -0.1, 0.0), Vector3(-0.55, 0.90, 0.45), 0.08, 0.04, 4, stem)
	_add_tapered_limb(st, Vector3(0.0, -0.1, 0.0), Vector3(0.10, 0.78, -0.60), 0.08, 0.04, 4, stem)
	var tufts: Array = [
		[Vector3(0.0, 0.78, 0.0), Vector3(1.15, 0.65, 1.05), Color(0.24, 0.34, 0.16)],
		[Vector3(0.82, 0.72, 0.40), Vector3(0.95, 0.56, 0.90), Color(0.31, 0.37, 0.17)],
		[Vector3(-0.74, 0.78, 0.48), Vector3(0.88, 0.58, 0.85), Color(0.22, 0.31, 0.15)],
		[Vector3(0.18, 0.68, -0.78), Vector3(0.92, 0.54, 0.86), Color(0.35, 0.36, 0.18)],
		[Vector3(-0.42, 0.46, -0.35), Vector3(0.82, 0.46, 0.78), Color(0.27, 0.33, 0.16)],
		[Vector3(0.42, 1.05, -0.12), Vector3(0.76, 0.48, 0.72), Color(0.34, 0.40, 0.19)],
	]
	for tf in tufts:
		_add_blob_to_st(st, tf[0] as Vector3, tf[1] as Vector3, tf[2] as Color)
	st.generate_normals()
	return st.commit()


func _build_pole_mesh() -> ArrayMesh:
	# 9.5 m tapered wooden utility pole + 2.2 m crossarm + 3 pale ceramic insulators
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood := Color(0.34, 0.25, 0.17)
	var cross_wood := Color(0.30, 0.22, 0.15)
	var ceramic := Color(0.74, 0.82, 0.86)
	_add_tapered_limb(st, Vector3(0.0, -1.2, 0.0), Vector3(0.0, 9.5, 0.0), 0.19, 0.12, 7, wood)
	_add_box_to_st(st, Vector3(0.0, 8.70, 0.16), Vector3(2.25, 0.14, 0.14), cross_wood)
	for ix in [-0.90, 0.0, 0.90]:
		_add_tapered_limb(st, Vector3(ix, 8.77, 0.16), Vector3(ix, 9.02, 0.16), 0.075, 0.055, 6, ceramic)
	st.generate_normals()
	return st.commit()


func _add_box_to_st(st: SurfaceTool, center: Vector3, size: Vector3, col: Color) -> void:
	var h: Vector3 = size * 0.5
	var c000 := center + Vector3(-h.x, -h.y, -h.z)
	var c100 := center + Vector3(h.x, -h.y, -h.z)
	var c110 := center + Vector3(h.x, h.y, -h.z)
	var c010 := center + Vector3(-h.x, h.y, -h.z)
	var c001 := center + Vector3(-h.x, -h.y, h.z)
	var c101 := center + Vector3(h.x, -h.y, h.z)
	var c111 := center + Vector3(h.x, h.y, h.z)
	var c011 := center + Vector3(-h.x, h.y, h.z)
	_add_outward_quad(st, c000, c100, c110, c010, Vector3.FORWARD, col)
	_add_outward_quad(st, c101, c001, c011, c111, Vector3.BACK, col)
	_add_outward_quad(st, c001, c000, c010, c011, Vector3.LEFT, col)
	_add_outward_quad(st, c100, c101, c111, c110, Vector3.RIGHT, col)
	_add_outward_quad(st, c010, c110, c111, c011, Vector3.UP, col)
	_add_outward_quad(st, c001, c101, c100, c000, Vector3.DOWN, col)


func _add_cone_to_st(st: SurfaceTool, base: Vector3, r_bot: float, r_top: float, h: float, segs: int, col: Color) -> void:
	for i in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var p0 := base + Vector3(cos(a0) * r_bot, 0.0, sin(a0) * r_bot)
		var p1 := base + Vector3(cos(a1) * r_bot, 0.0, sin(a1) * r_bot)
		var t0 := base + Vector3(cos(a0) * r_top, h, sin(a0) * r_top)
		var t1 := base + Vector3(cos(a1) * r_top, h, sin(a1) * r_top)
		var out_n := Vector3(cos((a0 + a1) * 0.5), 0.25, sin((a0 + a1) * 0.5)).normalized()
		if r_top > 0.01:
			_add_outward_quad(st, p0, p1, t1, t0, out_n, col)
		else:
			_add_outward_tri(st, p0, p1, t0, out_n, col)


func _add_blob_to_st(st: SurfaceTool, center: Vector3, radii: Vector3, col: Color) -> void:
	# Outward-wound low-poly rounded canopy cluster (fixes inverted normals!)
	var segs: int = 8
	var rings: Array[float] = [-1.0, -0.30, 0.40, 1.0]
	for ri in range(rings.size() - 1):
		var y0: float = rings[ri]
		var y1: float = rings[ri + 1]
		var r0: float = sqrt(maxf(0.0, 1.0 - y0 * y0))
		var r1: float = sqrt(maxf(0.0, 1.0 - y1 * y1))
		for i in range(segs):
			var a0: float = TAU * float(i) / float(segs)
			var a1: float = TAU * float(i + 1) / float(segs)
			var p00 := center + Vector3(cos(a0) * r0 * radii.x, y0 * radii.y, sin(a0) * r0 * radii.z)
			var p10 := center + Vector3(cos(a1) * r0 * radii.x, y0 * radii.y, sin(a1) * r0 * radii.z)
			var p01 := center + Vector3(cos(a0) * r1 * radii.x, y1 * radii.y, sin(a0) * r1 * radii.z)
			var p11 := center + Vector3(cos(a1) * r1 * radii.x, y1 * radii.y, sin(a1) * r1 * radii.z)
			var out_n: Vector3 = ((p00 + p10 + p01 + p11) * 0.25 - center).normalized()
			if ri == 0:
				_add_outward_tri(st, p00, p11, p01, out_n, col.darkened(0.18))
			elif ri == rings.size() - 2:
				_add_outward_tri(st, p00, p10, p01, out_n, col.lightened(0.06))
			else:
				_add_outward_quad(st, p00, p10, p11, p01, out_n, col)


func _load_baked_data() -> bool:
	var m_path: String = DATA_DIR + "/manifest.json"
	var h_path: String = DATA_DIR + "/heightmap.f32"
	var fm_path: String = DATA_DIR + "/forest_mask.u8"
	if not FileAccess.file_exists(m_path) or not FileAccess.file_exists(h_path):
		return false

	var mf := FileAccess.open(m_path, FileAccess.READ)
	var parsed = JSON.parse_string(mf.get_as_text())
	mf.close()
	if not (parsed is Dictionary):
		return false
	manifest = parsed as Dictionary

	origin_elev_m = float(manifest.get("origin_elev_m", 753.7))
	half_extent_m = float(manifest.get("half_extent_m", 8000.0))
	grid_size = int(manifest.get("grid_size", 2049))
	cell_size_m = float(manifest.get("cell_size_m", 7.8125))
	chunks_per_axis = int(manifest.get("chunks_per_axis", 16))
	chunk_cells = int(manifest.get("chunk_cells", 128))
	chunk_size_m = float(manifest.get("chunk_size_m", 1000.0))
	snow_elev_real_m = float(manifest.get("snow_elev_real_m", 960.0))

	var hf := FileAccess.open(h_path, FileAccess.READ)
	heightmap = hf.get_buffer(hf.get_length()).to_float32_array()
	hf.close()

	if FileAccess.file_exists(fm_path):
		var fmf := FileAccess.open(fm_path, FileAccess.READ)
		forest_mask = fmf.get_buffer(fmf.get_length())
		fmf.close()

	return heightmap.size() == grid_size * grid_size


func get_spawn_transform() -> Transform3D:
	var sp: Dictionary = manifest.get("spawn", {})
	var sx: float = float(sp.get("x", 0.0))
	var sz: float = float(sp.get("z", 0.0))
	var sy: float = sample_height(sx, sz) + 0.96
	var yaw: float = float(sp.get("yaw", 0.0))
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(sx, sy, sz))


func sample_height(x: float, z: float) -> float:
	if heightmap.is_empty():
		return 0.0
	var gx: float = clampf((x + half_extent_m) / cell_size_m, 0.0, float(grid_size - 1) - 0.001)
	var gz: float = clampf((z + half_extent_m) / cell_size_m, 0.0, float(grid_size - 1) - 0.001)
	var ix: int = int(gx)
	var iz: int = int(gz)
	var fx: float = gx - float(ix)
	var fz: float = gz - float(iz)
	var h00: float = heightmap[iz * grid_size + ix]
	var h10: float = heightmap[iz * grid_size + ix + 1]
	var h01: float = heightmap[(iz + 1) * grid_size + ix]
	var h11: float = heightmap[(iz + 1) * grid_size + ix + 1]
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)


func sample_forest_mask(x: float, z: float) -> int:
	if forest_mask.is_empty():
		return 2
	var ix: int = clampi(int(round((x + half_extent_m) / cell_size_m)), 0, grid_size - 1)
	var iz: int = clampi(int(round((z + half_extent_m) / cell_size_m)), 0, grid_size - 1)
	return int(forest_mask[iz * grid_size + ix])


func _is_clear_for_trunk(x: float, z: float) -> int:
	# Check strict 3x3 neighborhood around trunk cell so NO tree ever touches asphalt/buildings!
	if forest_mask.is_empty():
		return 2
	var ix_c: int = int(round((x + half_extent_m) / cell_size_m))
	var iz_c: int = int(round((z + half_extent_m) / cell_size_m))
	if ix_c < 1 or ix_c >= grid_size - 1 or iz_c < 1 or iz_c >= grid_size - 1:
		return 0
	var center_val: int = int(forest_mask[iz_c * grid_size + ix_c])
	if center_val == 0:
		return 0
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if int(forest_mask[(iz_c + dz) * grid_size + (ix_c + dx)]) == 0:
				return 0
	return center_val


func _find_road_lean_yaw(x: float, z: float, fallback_yaw: float) -> float:
	# Scan immediate mask ring to orient overhanging oak crowns TOWARD the adjacent road!
	if forest_mask.is_empty():
		return fallback_yaw
	var ix_c: int = int(round((x + half_extent_m) / cell_size_m))
	var iz_c: int = int(round((z + half_extent_m) / cell_size_m))
	var vx: float = 0.0
	var vz: float = 0.0
	var found: bool = false
	for dz in range(-2, 3):
		var iz: int = iz_c + dz
		if iz < 0 or iz >= grid_size:
			continue
		for dx in range(-2, 3):
			var ix: int = ix_c + dx
			if ix < 0 or ix >= grid_size:
				continue
			if int(forest_mask[iz * grid_size + ix]) == 0:
				vx += float(dx)
				vz += float(dz)
				found = true
	if found and (vx * vx + vz * vz) > 0.01:
		return atan2(vx, vz)
	return fallback_yaw


func get_elevation_ft(world_y: float) -> float:
	return (origin_elev_m + world_y) * 3.28084


func get_active_tree_count() -> int:
	return _active_tree_count


func get_active_pole_count() -> int:
	return _active_pole_count


func verify_zero_trees_on_roads() -> bool:
	for p in _active_tree_positions:
		if sample_forest_mask(p.x, p.y) == 0:
			return false
	return true


func _world_to_chunk(pos: Vector3) -> Vector2i:
	var cx: int = clampi(int(floor((pos.x + half_extent_m) / chunk_size_m)), 0, chunks_per_axis - 1)
	var cz: int = clampi(int(floor((pos.z + half_extent_m) / chunk_size_m)), 0, chunks_per_axis - 1)
	return Vector2i(cx, cz)


func _process(dt: float) -> void:
	if tracked_target == null or heightmap.is_empty():
		return
	_chunk_check_accum += dt
	if _chunk_check_accum < 0.35:
		return
	_chunk_check_accum = 0.0
	var c_idx: Vector2i = _world_to_chunk(tracked_target.global_position)
	if c_idx != _current_center_chunk:
		_update_streamed_chunks(tracked_target.global_position)
	var sp: Dictionary = manifest.get("spawn", {})
	elevation_updated.emit(get_elevation_ft(tracked_target.global_position.y), str(sp.get("road_name", "Nevada City")))


func _update_streamed_chunks(focus_pos: Vector3) -> void:
	var center: Vector2i = _world_to_chunk(focus_pos)
	_current_center_chunk = center

	var want_detailed: Dictionary = {}
	var want_distant: Dictionary = {}
	for cz in range(maxi(0, center.y - 3), mini(chunks_per_axis, center.y + 4)):
		for cx in range(maxi(0, center.x - 3), mini(chunks_per_axis, center.x + 4)):
			var k := Vector2i(cx, cz)
			if absi(cx - center.x) <= 1 and absi(cz - center.y) <= 1:
				want_detailed[k] = true
			else:
				want_distant[k] = true

	var changed: bool = false
	for k in _detailed_chunks.keys():
		if not want_detailed.has(k):
			var n: Node3D = _detailed_chunks[k]
			n.queue_free()
			_detailed_chunks.erase(k)
			changed = true

	for k in _distant_chunks.keys():
		if not want_distant.has(k):
			var n: Node3D = _distant_chunks[k]
			n.queue_free()
			_distant_chunks.erase(k)

	if changed:
		_active_tree_positions.clear()
		_active_tree_count = 0
		_active_pole_count = 0

	for k in want_detailed.keys():
		if not _detailed_chunks.has(k):
			var node: Node3D = _build_chunk(k.x, k.y, true)
			add_child(node)
			_detailed_chunks[k] = node

	for k in want_distant.keys():
		if not _distant_chunks.has(k):
			var node: Node3D = _build_chunk(k.x, k.y, false)
			add_child(node)
			_distant_chunks[k] = node


func _build_chunk(cx: int, cz: int, detailed: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Chunk_%d_%d_%s" % [cx, cz, "HD" if detailed else "LOD"]

	var start_ix: int = cx * chunk_cells
	var start_iz: int = cz * chunk_cells
	var x0: float = -half_extent_m + float(start_ix) * cell_size_m
	var z0: float = -half_extent_m + float(start_iz) * cell_size_m
	var step_cells: int = 2 if detailed else 8
	var samples_per_side: int = (chunk_cells / step_cells) + 1
	var step_m: float = cell_size_m * float(step_cells)

	# 1. Terrain visual mesh (vertex-colored foothills + granite + snowline)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for gz in range(samples_per_side - 1):
		var iz0: int = start_iz + gz * step_cells
		var iz1: int = iz0 + step_cells
		var wz0: float = z0 + float(gz) * step_m
		var wz1: float = wz0 + step_m
		for gx in range(samples_per_side - 1):
			var ix0: int = start_ix + gx * step_cells
			var ix1: int = ix0 + step_cells
			var wx0: float = x0 + float(gx) * step_m
			var wx1: float = wx0 + step_m
			var h00: float = heightmap[iz0 * grid_size + ix0]
			var h10: float = heightmap[iz0 * grid_size + ix1]
			var h01: float = heightmap[iz1 * grid_size + ix0]
			var h11: float = heightmap[iz1 * grid_size + ix1]
			var slope: float = maxf(absf(h10 - h00), absf(h01 - h00)) / step_m
			var col: Color = _terrain_color(0.25 * (h00 + h10 + h01 + h11), slope)
			var p00 := Vector3(wx0, h00, wz0)
			var p10 := Vector3(wx1, h10, wz0)
			var p01 := Vector3(wx0, h01, wz1)
			var p11 := Vector3(wx1, h11, wz1)
			st.set_color(col)
			st.add_vertex(p00)
			st.set_color(col)
			st.add_vertex(p10)
			st.set_color(col)
			st.add_vertex(p11)
			st.set_color(col)
			st.add_vertex(p00)
			st.set_color(col)
			st.add_vertex(p11)
			st.set_color(col)
			st.add_vertex(p01)
	st.generate_normals()
	var t_mesh_inst := MeshInstance3D.new()
	t_mesh_inst.mesh = st.commit()
	t_mesh_inst.material_override = _terrain_mat
	root.add_child(t_mesh_inst)

	if not detailed:
		return root

	# 2. Exact HeightMapShape3D terrain collision (129x129 at 7.8125m spacing!)
	var hm_shape := HeightMapShape3D.new()
	var side: int = chunk_cells + 1
	hm_shape.map_width = side
	hm_shape.map_depth = side
	var map_data := PackedFloat32Array()
	map_data.resize(side * side)
	for gz in range(side):
		var iz: int = start_iz + gz
		for gx in range(side):
			var ix: int = start_ix + gx
			map_data[gz * side + gx] = heightmap[iz * grid_size + ix]
	hm_shape.map_data = map_data

	var t_body := StaticBody3D.new()
	t_body.collision_layer = 1 # WorldRoad
	t_body.collision_mask = 0
	t_body.set_meta("surface_material", dirt_mat)
	t_body.position = Vector3(x0 + chunk_size_m * 0.5, 0.0, z0 + chunk_size_m * 0.5)
	t_body.scale = Vector3(cell_size_m, 1.0, cell_size_m)
	var t_col := CollisionShape3D.new()
	t_col.shape = hm_shape
	t_body.add_child(t_col)
	root.add_child(t_body)

	# 3. Load chunk OSM roads & buildings
	var c_path: String = "%s/chunks/c_%d_%d.json" % [DATA_DIR, cx, cz]
	if FileAccess.file_exists(c_path):
		var f := FileAccess.open(c_path, FileAccess.READ)
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if parsed is Dictionary:
			var d := parsed as Dictionary
			_build_chunk_roads(root, d.get("roads", []))
			_build_chunk_buildings(root, d.get("buildings", []))

	# 4. Dense heavily-wooded Sierra forest with strict road/building clearance!
	_build_chunk_forest(root, cx, cz, x0, z0)
	return root


func _terrain_color(h_rel: float, slope: float) -> Color:
	var real_h: float = origin_elev_m + h_rel
	if slope > 0.58:
		return Color(0.41, 0.39, 0.35) # Cut bank / canyon granite
	if real_h >= snow_elev_real_m:
		return Color(0.86, 0.90, 0.95)
	if real_h >= snow_elev_real_m - 70.0:
		var t: float = (real_h - (snow_elev_real_m - 70.0)) / 70.0
		return Color(0.28, 0.31, 0.18).lerp(Color(0.82, 0.86, 0.91), t)
	var shade: float = clampf((h_rel + 180.0) / 480.0, 0.0, 1.0)
	# Warm autumn Sierra forest floor (pine needle brown + muted olive)
	return Color(0.24, 0.25, 0.14).lerp(Color(0.36, 0.32, 0.18), shade)


func _build_chunk_roads(parent: Node3D, roads: Array) -> void:
	var st_asphalt := SurfaceTool.new()
	var st_dirt := SurfaceTool.new()
	var st_snow := SurfaceTool.new()
	var st_shoulder := SurfaceTool.new()
	var st_yellow := SurfaceTool.new()
	var st_white := SurfaceTool.new()
	var st_wires := SurfaceTool.new()
	st_asphalt.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_dirt.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_snow.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_shoulder.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_yellow.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_white.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_wires.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_a: bool = false
	var has_d: bool = false
	var has_s: bool = false
	var has_sh: bool = false
	var has_y: bool = false
	var has_w: bool = false
	var has_wires: bool = false
	var pole_xforms: Array[Transform3D] = []
	var placed_pole_xz: Array[Vector2] = []

	for r_var in roads:
		var r := r_var as Dictionary
		var pts: Array = r.get("pts", [])
		if pts.size() < 2:
			continue
		var surf: String = str(r.get("surface", "asphalt"))
		var half_w: float = float(r.get("width", 8.0)) * 0.5
		var hw: String = str(r.get("hw", "residential"))
		var wants_poles: bool = (surf == "asphalt") and (hw == "trunk" or hw == "primary" or hw == "secondary" or hw == "tertiary" or hw == "residential")
		var pole_accum_m: float = 16.0
		var way_poles: Array[Transform3D] = []
		var st_target: SurfaceTool = st_asphalt
		if surf == "dirt":
			st_target = st_dirt
			has_d = true
		elif surf == "snow":
			st_target = st_snow
			has_s = true
		else:
			has_a = true
		var lift: float = 0.28 # Smoothly above carved shelf, stitched seamlessly by sloped shoulders!
		var shoulder_w: float = 4.2

		for i in range(pts.size() - 1):
			var pa: Array = pts[i]
			var pb: Array = pts[i + 1]
			# Sample continuous carved heightmap at every point so ALL intersections match seamlessly (zero curb steps!)
			var a := Vector3(float(pa[0]), sample_height(float(pa[0]), float(pa[2])) + lift, float(pa[2]))
			var b := Vector3(float(pb[0]), sample_height(float(pb[0]), float(pb[2])) + lift, float(pb[2]))
			var seg: Vector3 = b - a
			var horiz := Vector3(seg.x, 0.0, seg.z)
			var seg_len: float = horiz.length()
			if seg_len < 0.5:
				continue
			var dir_h: Vector3 = horiz / seg_len
			var right: Vector3 = dir_h.cross(Vector3.UP).normalized()
			var a_l := a - right * half_w
			var a_r := a + right * half_w
			var b_l := b - right * half_w
			var b_r := b + right * half_w
			st_target.add_vertex(a_l)
			st_target.add_vertex(b_r)
			st_target.add_vertex(a_r)
			st_target.add_vertex(a_l)
			st_target.add_vertex(b_l)
			st_target.add_vertex(b_r)

			# Tapered red-clay dirt shoulders stitching road seamlessly into hillside cut banks
			has_sh = true
			var a_lo := a_l - right * shoulder_w
			a_lo.y = sample_height(a_lo.x, a_lo.z) - 0.18
			var b_lo := b_l - right * shoulder_w
			b_lo.y = sample_height(b_lo.x, b_lo.z) - 0.18
			var a_ro := a_r + right * shoulder_w
			a_ro.y = sample_height(a_ro.x, a_ro.z) - 0.18
			var b_ro := b_r + right * shoulder_w
			b_ro.y = sample_height(b_ro.x, b_ro.z) - 0.18
			st_shoulder.add_vertex(a_lo)
			st_shoulder.add_vertex(b_l)
			st_shoulder.add_vertex(a_l)
			st_shoulder.add_vertex(a_lo)
			st_shoulder.add_vertex(b_lo)
			st_shoulder.add_vertex(b_l)
			st_shoulder.add_vertex(a_r)
			st_shoulder.add_vertex(b_ro)
			st_shoulder.add_vertex(a_ro)
			st_shoulder.add_vertex(a_r)
			st_shoulder.add_vertex(b_r)
			st_shoulder.add_vertex(b_ro)

			# Place wooden utility poles every ~52 m along right shoulder of paved roads
			if wants_poles:
				pole_accum_m += seg_len
				while pole_accum_m >= 52.0:
					var back_m: float = pole_accum_m - 52.0
					var frac: float = clampf(1.0 - back_m / seg_len, 0.0, 1.0)
					pole_accum_m -= 52.0
					var p_road: Vector3 = a.lerp(b, frac)
					var p_pos: Vector3 = p_road + right * (half_w + 2.2)
					var p_xz := Vector2(p_pos.x, p_pos.z)
					var too_close: bool = false
					for prev_xz in placed_pole_xz:
						if prev_xz.distance_squared_to(p_xz) < 324.0: # 18 m spacing guard
							too_close = true
							break
					if too_close:
						continue
					p_pos.y = sample_height(p_pos.x, p_pos.z)
					var pole_yaw: float = atan2(dir_h.x, dir_h.z)
					var p_xf := Transform3D(Basis(Vector3.UP, pole_yaw), p_pos)
					pole_xforms.append(p_xf)
					way_poles.append(p_xf)
					placed_pole_xz.append(p_xz)

			# Double yellow centerlines & solid white edge lines on paved roads
			if surf == "asphalt":
				var sl := Vector3.UP * 0.03
				if hw == "trunk" or hw == "primary" or hw == "secondary" or hw == "tertiary":
					has_y = true
					for off in [-0.14, 0.14]:
						var c_off: Vector3 = right * off + sl
						st_yellow.add_vertex(a + c_off - right * 0.06)
						st_yellow.add_vertex(b + c_off + right * 0.06)
						st_yellow.add_vertex(a + c_off + right * 0.06)
						st_yellow.add_vertex(a + c_off - right * 0.06)
						st_yellow.add_vertex(b + c_off - right * 0.06)
						st_yellow.add_vertex(b + c_off + right * 0.06)
				has_w = true
				for side in [-1.0, 1.0]:
					var e_off: Vector3 = right * (side * (half_w - 0.25)) + sl
					st_white.add_vertex(a + e_off - right * 0.07)
					st_white.add_vertex(b + e_off + right * 0.07)
					st_white.add_vertex(a + e_off + right * 0.07)
					st_white.add_vertex(a + e_off - right * 0.07)
					st_white.add_vertex(b + e_off - right * 0.07)
					st_white.add_vertex(b + e_off + right * 0.07)

		# Connect consecutive poles along this road way with 3 sagging overhead power lines
		for pi in range(way_poles.size() - 1):
			var xf0: Transform3D = way_poles[pi]
			var xf1: Transform3D = way_poles[pi + 1]
			var span: float = xf0.origin.distance_to(xf1.origin)
			if span > 95.0 or span < 6.0:
				continue
			has_wires = true
			for ix in [-0.90, 0.0, 0.90]:
				var w0: Vector3 = xf0 * Vector3(ix, 9.00, 0.16)
				var w1: Vector3 = xf1 * Vector3(ix, 9.00, 0.16)
				var wire_segs: int = 4
				var sag_m: float = 0.55 * clampf(span / 52.0, 0.4, 1.4)
				var wire_dir: Vector3 = (w1 - w0).normalized()
				var wire_right: Vector3 = wire_dir.cross(Vector3.UP).normalized() * 0.024
				for ws in range(wire_segs):
					var t0: float = float(ws) / float(wire_segs)
					var t1: float = float(ws + 1) / float(wire_segs)
					var p0: Vector3 = w0.lerp(w1, t0) - Vector3.UP * (sag_m * 4.0 * t0 * (1.0 - t0))
					var p1: Vector3 = w0.lerp(w1, t1) - Vector3.UP * (sag_m * 4.0 * t1 * (1.0 - t1))
					var w_up: Vector3 = Vector3.UP * 0.024
					# Crossed vertical + horizontal ribbons so wires read clearly from street & aerial angles
					st_wires.add_vertex(p0 - w_up)
					st_wires.add_vertex(p1 + w_up)
					st_wires.add_vertex(p0 + w_up)
					st_wires.add_vertex(p0 - w_up)
					st_wires.add_vertex(p1 - w_up)
					st_wires.add_vertex(p1 + w_up)
					st_wires.add_vertex(p0 - wire_right)
					st_wires.add_vertex(p1 + wire_right)
					st_wires.add_vertex(p0 + wire_right)
					st_wires.add_vertex(p0 - wire_right)
					st_wires.add_vertex(p1 - wire_right)
					st_wires.add_vertex(p1 + wire_right)

	if has_a:
		_commit_road_surface(parent, "RoadsAsphalt", st_asphalt, _asphalt_mat, dry_mat)
	if has_d:
		_commit_road_surface(parent, "RoadsDirt", st_dirt, _dirt_mat_vis, dirt_mat)
	if has_s:
		_commit_road_surface(parent, "RoadsSnow", st_snow, _snow_mat_vis, snow_mat)
	if has_sh:
		_commit_road_surface(parent, "RoadsShoulder", st_shoulder, _shoulder_mat, dirt_mat)
	if has_y:
		st_yellow.generate_normals()
		var ymi := MeshInstance3D.new()
		ymi.mesh = st_yellow.commit()
		ymi.material_override = _yellow_stripe_mat
		parent.add_child(ymi)
	if has_w:
		st_white.generate_normals()
		var wmi := MeshInstance3D.new()
		wmi.mesh = st_white.commit()
		wmi.material_override = _white_stripe_mat
		parent.add_child(wmi)
	if not pole_xforms.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _pole_mesh
		mm.instance_count = pole_xforms.size()
		for i in range(pole_xforms.size()):
			mm.set_instance_transform(i, pole_xforms[i])
		var pmi := MultiMeshInstance3D.new()
		pmi.name = "UtilityPoles"
		pmi.multimesh = mm
		pmi.material_override = _pole_mat
		parent.add_child(pmi)
		_active_pole_count += pole_xforms.size()
	if has_wires:
		st_wires.generate_normals()
		var wire_mi := MeshInstance3D.new()
		wire_mi.name = "PowerLines"
		wire_mi.mesh = st_wires.commit()
		wire_mi.material_override = _wire_mat
		wire_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(wire_mi)


func _commit_road_surface(parent: Node3D, node_name: String, st: SurfaceTool, vis_mat: Material, phys_surf: SurfaceMaterialResource) -> void:
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1 # WorldRoad
	body.collision_mask = 0
	body.set_meta("surface_material", phys_surf)
	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	body.add_child(col)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = vis_mat
	body.add_child(mi)
	parent.add_child(body)


func _build_chunk_buildings(parent: Node3D, buildings: Array) -> void:
	if buildings.is_empty():
		return
	var st_wall := SurfaceTool.new()
	var st_roof := SurfaceTool.new()
	var st_win := SurfaceTool.new()
	var st_trim := SurfaceTool.new()
	st_wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_win.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_wins: bool = false
	var palette: Array[Color] = [
		Color(0.76, 0.69, 0.58), # Sunlit Gold Country cream stucco
		Color(0.58, 0.31, 0.21), # Historic red brick
		Color(0.80, 0.78, 0.73), # Warm white Victorian siding
		Color(0.52, 0.40, 0.29), # Cedar timber cottage
		Color(0.64, 0.57, 0.47), # Sandstone masonry
	]

	var b_idx: int = 0
	for b_var in buildings:
		var b := b_var as Dictionary
		var cx: float = float(b.get("cx", 0.0))
		var cz: float = float(b.get("cz", 0.0))
		var ref_y: float = float(b.get("y", sample_height(cx, cz)))
		var raw_h: float = maxf(float(b.get("h", 5.5)), 3.6)
		var y_base: float = ref_y - 3.5 # Deep foundation skirt prevents floating on steep slopes
		var y_top: float = ref_y + raw_h
		var hw: float = maxf(float(b.get("w", 8.0)) * 0.5, 2.0)
		var hd: float = maxf(float(b.get("d", 8.0)) * 0.5, 2.0)
		var col: Color = palette[b_idx % palette.size()]
		var roof_col := Color(0.24, 0.19, 0.16) if (b_idx % 2 == 0) else Color(0.32, 0.21, 0.17)
		var trim_col := Color(0.22, 0.18, 0.14)
		b_idx += 1

		var c00 := Vector3(cx - hw, y_base, cz - hd)
		var c10 := Vector3(cx + hw, y_base, cz - hd)
		var c11 := Vector3(cx + hw, y_base, cz + hd)
		var c01 := Vector3(cx - hw, y_base, cz + hd)
		var t00 := Vector3(cx - hw, y_top, cz - hd)
		var t10 := Vector3(cx + hw, y_top, cz - hd)
		var t11 := Vector3(cx + hw, y_top, cz + hd)
		var t01 := Vector3(cx - hw, y_top, cz + hd)

		# All 4 walls with explicit outward normals (fixes missing walls from inverted winding!)
		_add_outward_quad(st_wall, c00, c10, t10, t00, Vector3.FORWARD, col)
		_add_outward_quad(st_wall, c10, c11, t11, t10, Vector3.RIGHT, col)
		_add_outward_quad(st_wall, c11, c01, t01, t11, Vector3.BACK, col)
		_add_outward_quad(st_wall, c01, c00, t00, t01, Vector3.LEFT, col)

		# Dark-framed window bands along lower & upper stories on all 4 walls
		var win_stories: int = 2 if raw_h >= 6.4 else 1
		for si in range(win_stories):
			var wy0: float = ref_y + (1.3 if si == 0 else 4.2)
			var wy1: float = wy0 + 1.45
			if wy1 >= y_top - 0.35:
				continue
			has_wins = true
			_add_window_band(st_trim, st_win, Vector3(cx - hw, wy0, cz - hd), Vector3(cx + hw, wy0, cz - hd), wy1 - wy0, Vector3.FORWARD, trim_col)
			_add_window_band(st_trim, st_win, Vector3(cx + hw, wy0, cz - hd), Vector3(cx + hw, wy0, cz + hd), wy1 - wy0, Vector3.RIGHT, trim_col)
			_add_window_band(st_trim, st_win, Vector3(cx + hw, wy0, cz + hd), Vector3(cx - hw, wy0, cz + hd), wy1 - wy0, Vector3.BACK, trim_col)
			_add_window_band(st_trim, st_win, Vector3(cx - hw, wy0, cz + hd), Vector3(cx - hw, wy0, cz - hd), wy1 - wy0, Vector3.LEFT, trim_col)

		# Complete pitched gabled roof + underside soffits + both gable triangles with outward normals
		var ridge_h: float = clampf(minf(hw, hd) * 0.56, 1.4, 3.8)
		var ov: float = 0.42
		if hw >= hd:
			var rl := Vector3(cx - hw - ov, y_top + ridge_h, cz)
			var rr := Vector3(cx + hw + ov, y_top + ridge_h, cz)
			var rl_in := Vector3(cx - hw, y_top + ridge_h, cz)
			var rr_in := Vector3(cx + hw, y_top + ridge_h, cz)
			var e00 := t00 + Vector3(-ov, -0.14, -ov)
			var e10 := t10 + Vector3(ov, -0.14, -ov)
			var e11 := t11 + Vector3(ov, -0.14, ov)
			var e01 := t01 + Vector3(-ov, -0.14, ov)
			var n_front := Vector3(0.0, hd + ov, -ridge_h).normalized()
			var n_back := Vector3(0.0, hd + ov, ridge_h).normalized()
			_add_outward_quad(st_roof, e00, e10, rr, rl, n_front, roof_col)
			_add_outward_quad(st_roof, e11, e01, rl, rr, n_back, roof_col)
			# Solid underside soffits so eaves never appear hollow from below
			_add_outward_quad(st_roof, e00, e10, rr, rl, -n_front, roof_col.darkened(0.35))
			_add_outward_quad(st_roof, e11, e01, rl, rr, -n_back, roof_col.darkened(0.35))
			_add_outward_tri(st_wall, t00, rl_in, t01, Vector3.LEFT, col)
			_add_outward_tri(st_wall, t10, t11, rr_in, Vector3.RIGHT, col)
		else:
			var rf := Vector3(cx, y_top + ridge_h, cz - hd - ov)
			var rb := Vector3(cx, y_top + ridge_h, cz + hd + ov)
			var rf_in := Vector3(cx, y_top + ridge_h, cz - hd)
			var rb_in := Vector3(cx, y_top + ridge_h, cz + hd)
			var e00 := t00 + Vector3(-ov, -0.14, -ov)
			var e10 := t10 + Vector3(ov, -0.14, -ov)
			var e11 := t11 + Vector3(ov, -0.14, ov)
			var e01 := t01 + Vector3(-ov, -0.14, ov)
			var n_left := Vector3(-(hw + ov), ridge_h, 0.0).normalized()
			var n_right := Vector3(hw + ov, ridge_h, 0.0).normalized()
			_add_outward_quad(st_roof, e01, e00, rf, rb, n_left, roof_col)
			_add_outward_quad(st_roof, e10, e11, rb, rf, n_right, roof_col)
			_add_outward_quad(st_roof, e01, e00, rf, rb, -n_left, roof_col.darkened(0.35))
			_add_outward_quad(st_roof, e10, e11, rb, rf, -n_right, roof_col.darkened(0.35))
			_add_outward_tri(st_wall, t00, t10, rf_in, Vector3.FORWARD, col)
			_add_outward_tri(st_wall, t11, t01, rb_in, Vector3.BACK, col)

	st_wall.generate_normals()
	var wmi := MeshInstance3D.new()
	wmi.mesh = st_wall.commit()
	wmi.material_override = _bld_wall_mat
	parent.add_child(wmi)

	st_roof.generate_normals()
	var rmi := MeshInstance3D.new()
	rmi.mesh = st_roof.commit()
	rmi.material_override = _bld_roof_mat
	parent.add_child(rmi)

	if has_wins:
		st_trim.generate_normals()
		var tmi := MeshInstance3D.new()
		tmi.mesh = st_trim.commit()
		tmi.material_override = _bld_trim_mat
		parent.add_child(tmi)

		st_win.generate_normals()
		var gmi := MeshInstance3D.new()
		gmi.mesh = st_win.commit()
		gmi.material_override = _bld_win_mat
		parent.add_child(gmi)


func _add_window_band(st_trim: SurfaceTool, st_win: SurfaceTool, p0: Vector3, p1: Vector3, win_h: float, out_n: Vector3, trim_col: Color) -> void:
	var seg: Vector3 = p1 - p0
	var length: float = seg.length()
	if length < 3.0:
		return
	var dir: Vector3 = seg / length
	var margin: float = 0.85
	var usable: float = length - margin * 2.0
	var count: int = maxi(1, int(floor(usable / 2.8)))
	var step: float = usable / float(count)
	var win_w: float = minf(1.25, step * 0.52)
	var frame_pad: float = 0.13
	var up := Vector3.UP
	var glass_col := Color(0.11, 0.15, 0.20)
	for i in range(count):
		var c_dist: float = margin + (float(i) + 0.5) * step
		var center_bot: Vector3 = p0 + dir * c_dist
		# Dark window frame slightly off wall
		var f_off: Vector3 = out_n * 0.045
		var fh0: Vector3 = center_bot - dir * (win_w * 0.5 + frame_pad) - up * frame_pad + f_off
		var fh1: Vector3 = center_bot + dir * (win_w * 0.5 + frame_pad) - up * frame_pad + f_off
		var fh2: Vector3 = fh1 + up * (win_h + frame_pad * 2.0)
		var fh3: Vector3 = fh0 + up * (win_h + frame_pad * 2.0)
		_add_outward_quad(st_trim, fh0, fh1, fh2, fh3, out_n, trim_col)
		# Dark reflective glass pane just ahead of frame
		var g_off: Vector3 = out_n * 0.085
		var g0: Vector3 = center_bot - dir * (win_w * 0.5) + g_off
		var g1: Vector3 = center_bot + dir * (win_w * 0.5) + g_off
		var g2: Vector3 = g1 + up * win_h
		var g3: Vector3 = g0 + up * win_h
		_add_outward_quad(st_win, g0, g1, g2, g3, out_n, glass_col)


func _build_chunk_forest(parent: Node3D, cx: int, cz: int, x0: float, z0: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 39261 + cx * 131 + cz * 977

	var pine_xforms: Array[Transform3D] = []
	var cedar_xforms: Array[Transform3D] = []
	var oak_xforms: Array[Transform3D] = []
	var oak_colors: Array[Color] = []
	var bush_xforms: Array[Transform3D] = []

	var autumn_palette: Array[Color] = [
		Color(0.24, 0.36, 0.14), # Foothill live oak green
		Color(0.32, 0.42, 0.16), # Warm olive oak
		Color(0.76, 0.56, 0.16), # Golden autumn oak/maple
		Color(0.80, 0.40, 0.13), # Autumn amber-orange
		Color(0.62, 0.31, 0.14), # Russet fall foliage
	]

	# Sample densely (7,500 candidates per 1 km² chunk) with strict 3x3 clearance!
	for _i in range(7500):
		if pine_xforms.size() >= 1500 and cedar_xforms.size() >= 950 and oak_xforms.size() >= 850 and bush_xforms.size() >= 1200:
			break
		var px: float = x0 + rng.randf_range(6.0, chunk_size_m - 6.0)
		var pz: float = z0 + rng.randf_range(6.0, chunk_size_m - 6.0)
		var m_val: int = _is_clear_for_trunk(px, pz)
		if m_val == 0:
			continue
		var py: float = sample_height(px, pz)
		var roll: float = rng.randf()

		if m_val == 1:
			# Roadside overhang band: arching autumn oaks, cedars, pines & thick cut-bank scrub!
			if roll < 0.46 and oak_xforms.size() < 850:
				var lean_yaw: float = _find_road_lean_yaw(px, pz, rng.randf_range(0.0, TAU))
				var s: float = rng.randf_range(0.88, 1.32)
				var b := Basis(Vector3.UP, lean_yaw).scaled(Vector3(s, s * rng.randf_range(0.92, 1.18), s))
				oak_xforms.append(Transform3D(b, Vector3(px, py - 0.35, pz)))
				oak_colors.append(autumn_palette[rng.randi() % autumn_palette.size()])
				_active_tree_positions.append(Vector2(px, pz))
			elif roll < 0.64 and cedar_xforms.size() < 950:
				var s: float = rng.randf_range(0.82, 1.30)
				var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.9, 1.22), s))
				cedar_xforms.append(Transform3D(b, Vector3(px, py - 0.40, pz)))
				_active_tree_positions.append(Vector2(px, pz))
			elif roll < 0.78 and pine_xforms.size() < 1500:
				var s: float = rng.randf_range(0.85, 1.32)
				var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.9, 1.25), s))
				pine_xforms.append(Transform3D(b, Vector3(px, py - 0.45, pz)))
				_active_tree_positions.append(Vector2(px, pz))
			elif bush_xforms.size() < 1200:
				var s: float = rng.randf_range(0.80, 1.65)
				var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.75, 1.25), s))
				bush_xforms.append(Transform3D(b, Vector3(px, py - 0.15, pz)))
		else:
			# Deep forest hillside: dense Sierra conifer mix + oaks + thick manzanita understory
			if roll < 0.38 and pine_xforms.size() < 1500:
				var s: float = rng.randf_range(0.78, 1.48)
				var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.88, 1.32), s))
				pine_xforms.append(Transform3D(b, Vector3(px, py - 0.50, pz)))
				_active_tree_positions.append(Vector2(px, pz))
			elif roll < 0.62 and cedar_xforms.size() < 950:
				var s: float = rng.randf_range(0.80, 1.42)
				var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.88, 1.28), s))
				cedar_xforms.append(Transform3D(b, Vector3(px, py - 0.45, pz)))
				_active_tree_positions.append(Vector2(px, pz))
			elif roll < 0.80 and oak_xforms.size() < 850:
				var s: float = rng.randf_range(0.82, 1.38)
				var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.9, 1.2), s))
				oak_xforms.append(Transform3D(b, Vector3(px, py - 0.40, pz)))
				oak_colors.append(autumn_palette[rng.randi() % autumn_palette.size()])
				_active_tree_positions.append(Vector2(px, pz))
			elif bush_xforms.size() < 1200:
				var s: float = rng.randf_range(0.80, 1.70)
				var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s))
				bush_xforms.append(Transform3D(b, Vector3(px, py - 0.15, pz)))

	_active_tree_count += pine_xforms.size() + cedar_xforms.size() + oak_xforms.size()

	if not pine_xforms.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _pine_mesh
		mm.instance_count = pine_xforms.size()
		for i in range(pine_xforms.size()):
			mm.set_instance_transform(i, pine_xforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _foliage_mat
		parent.add_child(mmi)

	if not cedar_xforms.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _cedar_mesh
		mm.instance_count = cedar_xforms.size()
		for i in range(cedar_xforms.size()):
			mm.set_instance_transform(i, cedar_xforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _foliage_mat
		parent.add_child(mmi)

	if not oak_xforms.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _oak_mesh
		mm.instance_count = oak_xforms.size()
		for i in range(oak_xforms.size()):
			mm.set_instance_transform(i, oak_xforms[i])
			mm.set_instance_color(i, oak_colors[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		# Keep per-surface materials (_bark_mat ignores instance tint; _oak_canopy_mat tints leaves!)
		parent.add_child(mmi)

	if not bush_xforms.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _bush_mesh
		mm.instance_count = bush_xforms.size()
		for i in range(bush_xforms.size()):
			mm.set_instance_transform(i, bush_xforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _foliage_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)


func _build_salty_dale(spawn_pos: Vector3, spawn_yaw: float) -> void:
	var sp_basis := Basis(Vector3.UP, spawn_yaw)
	var side_pos: Vector3 = spawn_pos - sp_basis.x * 5.2 - sp_basis.z * 7.5
	side_pos.y = spawn_pos.y - 0.65

	var npc := NpcInteractable.new()
	npc.name = "SaltyDale"
	npc.position = side_pos
	npc.rotation.y = spawn_yaw + deg_to_rad(130.0)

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
	lbl.text = "Salty Dale\n[F3] Nevada City Local"
	lbl.position = Vector3(0.0, 2.25, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 38
	lbl.outline_size = 6
	npc.add_child(lbl)

	add_child(npc)
	dale_npc = npc

	var banner := Label3D.new()
	banner.text = "DOWNTOWN NEVADA CITY, CA  |  ELEV %.0f FT\n5-MILE REAL TERRAIN & OVERHANGING SIERRA FOREST" % get_elevation_ft(spawn_pos.y)
	banner.position = spawn_pos - sp_basis.z * 16.0 + Vector3.UP * 5.2
	banner.rotation.y = spawn_yaw
	banner.font_size = 58
	banner.pixel_size = 0.013
	banner.modulate = Color(0.98, 0.94, 0.78)
	banner.outline_size = 10
	banner.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(banner)
