extends Node3D

# --- Movement & Physics ---
const SPEED := 3.4
const JUMP := 4.4
const GRAVITY := 11.5

# --- Core Scene Nodes ---
var player := CharacterBody3D.new()
var cam := Camera3D.new()
var sun := DirectionalLight3D.new()
var sky_fill := DirectionalLight3D.new()
var porch_bounce := OmniLight3D.new()
var env := Environment.new()
var probe_ext := ReflectionProbe.new()
var probe_int := ReflectionProbe.new()

# --- Animated Surroundings (Tuned for crisp 60 FPS on Mobile!) ---
var snow_flurries: CPUParticles3D
var chimney_smoke: CPUParticles3D
var grass: MultiMeshInstance3D
var shrubs_mm: MultiMeshInstance3D
var pine_foliage_mm: MultiMeshInstance3D
var pine_trunk_mm: MultiMeshInstance3D
var pine_hero_foliage_mm: MultiMeshInstance3D
var pine_hero_trunk_mm: MultiMeshInstance3D
var oak_foliage_mm: MultiMeshInstance3D
var oak_trunk_mm: MultiMeshInstance3D
var birds: Array[Dictionary] = []

var lamps: Array[OmniLight3D] = []
var lamp_bases: Array[float] = []
var doors: Array = []
var keys: Array[Node3D] = []
var key_base_y: Array[float] = []

# --- Materials & Shaders ---
var wood_mats: Array[StandardMaterial3D] = []
var stone_mats: Array[StandardMaterial3D] = []
var grass_shader_mat: ShaderMaterial
var pine_foliage_mat: ShaderMaterial
var oak_foliage_mat: ShaderMaterial
var shrub_foliage_mat: ShaderMaterial
var ground_mat: ShaderMaterial

# --- Textures ---
var tex_door_closed: Texture2D
var tex_door_open: Texture2D
var tex_settings: Texture2D
var tex_jump: Texture2D
var tex_key: Texture2D
var tex_joy_base: Texture2D
var tex_joy_knob: Texture2D
var tex_reticle: Texture2D
var tex_panel_wood: Texture2D
var tex_pine_bough: Texture2D
var tex_oak_leaf: Texture2D
var tex_bark_albedo: Texture2D
var tex_bark_normal: Texture2D
var tex_wood_normal: Texture2D
var tex_stone_normal: Texture2D
var tex_ground_albedo: Texture2D
var tex_ground_normal: Texture2D
var tex_smoke_puff: Texture2D
var tex_snowflake: Texture2D

# --- Gameplay & Input State ---
var got := 0
var near_door: Dictionary = {}
var last_door_state := -1 # -1=none, 0=closed, 1=open
var door_notice_timer := 0.0
var door_notice_text := ""
var elapsed := 0.0
var yaw := 0.0
var pitch := 0.0
var move_id := -1
var look_id := -1
var move_from := Vector2.ZERO
var stick := Vector2.ZERO

# --- HUD / UI Nodes ---
var ui_layer: CanvasLayer
var key_label: Label
var fps_label: Label
var door_prompt_panel: PanelContainer
var door_prompt_label: Label
var jump_btn: TextureButton
var door_btn: TextureButton
var door_btn_label: Label
var door_btn_ring: Panel
var gear_btn: TextureButton
var joy_base: TextureRect
var joy_knob: TextureRect
var menu_overlay: ColorRect
var menu: PanelContainer
var preset_btns: Array[Button] = []
var toggle_shadows: CheckButton
var toggle_bloom: CheckButton
var toggle_reflections: CheckButton
var toggle_wind: CheckButton
var toggle_fps60: CheckButton

# --- Graphics Settings (Default: High — balanced moody RDR2 look @ 60 FPS) ---
var quality := 2 # 0=Low, 1=Mid, 2=High, 3=Ultra
var opt_shadows := true
var opt_bloom := true
var opt_reflections := true
var opt_wind := true
var opt_cap_60 := true
var fps_accum := 0.0
var fps_frames := 0


func _ready() -> void:
	_load_assets()
	_load_settings()
	_build_world()
	_build_house()
	_build_player()
	_build_ui()
	_apply_settings(false)


func _load_assets() -> void:
	tex_door_closed = load("res://assets/ui/btn_door_closed.png")
	tex_door_open = load("res://assets/ui/btn_door_open.png")
	tex_settings = load("res://assets/ui/btn_settings.png")
	tex_jump = load("res://assets/ui/btn_jump.png")
	tex_key = load("res://assets/ui/icon_key.png")
	tex_joy_base = load("res://assets/ui/joy_base.png")
	tex_joy_knob = load("res://assets/ui/joy_knob.png")
	tex_reticle = load("res://assets/ui/reticle.png")
	tex_panel_wood = load("res://assets/ui/panel_wood.png")

	tex_pine_bough = load("res://assets/textures/pine_bough.png")
	tex_oak_leaf = load("res://assets/textures/oak_leaf_cluster.png")
	tex_bark_albedo = load("res://assets/textures/bark_albedo.png")
	tex_bark_normal = load("res://assets/textures/bark_normal.png")
	tex_wood_normal = load("res://assets/textures/wood_normal.png")
	tex_stone_normal = load("res://assets/textures/stone_normal.png")
	tex_ground_albedo = load("res://assets/textures/ground_albedo.png")
	tex_ground_normal = load("res://assets/textures/ground_normal.png")
	tex_smoke_puff = load("res://assets/textures/smoke_puff.png")
	tex_snowflake = load("res://assets/textures/snowflake.png")


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		quality = clampi(int(cfg.get_value("video", "quality", 2)), 0, 3)
		opt_shadows = bool(cfg.get_value("video", "shadows", quality > 0))
		opt_bloom = bool(cfg.get_value("video", "bloom", quality >= 2))
		opt_reflections = bool(cfg.get_value("video", "reflections", quality >= 1))
		opt_wind = bool(cfg.get_value("video", "wind", quality >= 1))
		opt_cap_60 = bool(cfg.get_value("video", "cap_60", true))


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "shadows", opt_shadows)
	cfg.set_value("video", "bloom", opt_bloom)
	cfg.set_value("video", "reflections", opt_reflections)
	cfg.set_value("video", "wind", opt_wind)
	cfg.set_value("video", "cap_60", opt_cap_60)
	cfg.save("user://settings.cfg")


func _mat(color: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


# --- Shaders (Moody RDR2 Cold Alpine — High Contrast, Fast Mobile TBDR!) ---

func _make_ground_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_depth = 1.0;
uniform float uv_scale = 0.25;

varying vec3 wpos;

float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a, ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i), b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0)), d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz * uv_scale;
	vec3 tex_col = texture(albedo_tex, uv).rgb;
	float luma = dot(tex_col, vec3(0.299, 0.587, 0.114));
	// Deep rich RDR2 Big Valley / Grizzlies damp earth, dark moss & pine needles
	vec3 moss_soil = mix(vec3(0.11, 0.13, 0.12), vec3(0.20, 0.22, 0.18), luma * 1.15);
	float macro = vnoise(wpos.xz * 0.085) * 0.65 + vnoise(wpos.xz * 0.26) * 0.35;
	vec3 cold_ground = mix(moss_soil, moss_soil * vec3(0.84, 0.90, 0.96), macro * 0.5);

	// Winding damp muddy trail up to the front porch
	float wiggle = sin(wpos.z * 0.44) * 0.42;
	vec2 p = vec2(wpos.x + wiggle * 0.38, wpos.z);
	float d_path = seg_dist(p, vec2(2.3, 13.0), vec2(2.2, 2.2));
	float path_mask = smoothstep(2.0, 0.55, d_path) * smoothstep(-0.2, 2.1, wpos.z);
	float puddle = smoothstep(0.66, 0.84, vnoise(wpos.xz * 0.68)) * path_mask;
	vec3 mud_col = vec3(0.12, 0.10, 0.09) * (0.85 + 0.35 * luma);

	// Subtle patchy frost/snow drifts (NOT a blinding white sheet!)
	float clear_fac = smoothstep(3.5, 11.0, length(vec2((wpos.x - 0.5) * 0.72, wpos.z + 4.8)));
	float sn = vnoise(wpos.xz * 0.17 + vec2(3.1, 1.7)) * 0.62 + vnoise(wpos.xz * 0.48) * 0.38;
	float snow_mask = smoothstep(0.58, 0.80, sn + clear_fac * 0.12) * (1.0 - path_mask * 0.96);
	vec3 snow_col = vec3(0.48, 0.54, 0.60) * (0.86 + 0.22 * macro);

	vec3 col = mix(cold_ground, mud_col, path_mask * 0.88);
	col = mix(col, snow_col, snow_mask * 0.78);
	col = mix(col, vec3(0.08, 0.10, 0.12), puddle * 0.52);

	ALBEDO = col;
	float rough = mix(0.86, 0.44, path_mask * 0.75);
	rough = mix(rough, 0.12, puddle);
	rough = mix(rough, 0.68, snow_mask * 0.5);
	ROUGHNESS = rough;
	SPECULAR = mix(0.40, 0.82, max(puddle, snow_mask * 0.25));
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = normal_depth * (1.0 - puddle * 0.85);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("albedo_tex", tex_ground_albedo)
	sm.set_shader_parameter("normal_tex", tex_ground_normal)
	return sm


func _make_grass_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 base_color : source_color = vec3(0.08, 0.10, 0.08);
uniform vec3 tip_color : source_color = vec3(0.24, 0.29, 0.23);
uniform float wind_strength = 0.09;

varying float h_fac;
varying float inst_var;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	h_fac = clamp(1.0 - UV.y, 0.0, 1.0);
	inst_var = fract(sin(dot(wp.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float gust = sin(TIME * 0.85 + wp.x * 0.18 + wp.z * 0.12) * 0.5 + 0.5;
	float sway = sin(TIME * 2.1 + wp.x * 0.50 + wp.z * 0.35 + inst_var * 6.283);
	float bend = (sway * 0.6 + gust * 0.9) * wind_strength * h_fac * h_fac;
	VERTEX.x += bend;
	VERTEX.z += bend * 0.45;
}

void fragment() {
	vec3 c = mix(base_color, tip_color * (0.82 + 0.32 * inst_var), h_fac);
	ALBEDO = c;
	ROUGHNESS = 0.78;
	SPECULAR = 0.32;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	return sm


func _make_foliage_material(tex: Texture2D, tint: Color, wind: float, snow_amt: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint_color : source_color = vec3(0.32, 0.46, 0.42);
uniform float wind_amp = 0.10;
uniform float snow_amount = 0.16;
uniform float alpha_cut = 0.44;

varying float inst_hue;
varying float world_up;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	inst_hue = fract(sin(dot(wp.xz, vec2(37.17, 91.53))) * 15731.3);
	float tip = clamp(1.0 - UV.y, 0.0, 1.0);
	float h_w = clamp(VERTEX.y / 6.5, 0.25, 1.0);
	float gust = sin(TIME * 0.72 + wp.x * 0.12 + wp.z * 0.09) * 0.6 + 0.4;
	float sway = sin(TIME * 1.7 + wp.x * 0.28 + wp.z * 0.22 + inst_hue * 6.283 + VERTEX.y * 0.30);
	float disp = (sway * 0.65 + gust * 0.75) * wind_amp * tip * h_w;
	VERTEX.x += disp;
	VERTEX.z += disp * 0.55;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	world_up = clamp(wn.y, 0.0, 1.0);
}

void fragment() {
	vec4 tx = texture(leaf_tex, UV);
	ALPHA = tx.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	float luma = dot(tx.rgb, vec3(0.299, 0.587, 0.114));
	// Deep rich moody evergreen contrast — NOT chalky white!
	vec3 cooled = mix(vec3(luma) * vec3(0.68, 0.80, 0.86), tx.rgb, 0.68);
	vec3 col = cooled * tint_color * mix(0.78, 1.12, inst_hue);
	// Crisp subtle frost dusting on top-facing bough tips
	float snow = smoothstep(0.62, 0.94, world_up) * smoothstep(0.18, 0.78, 1.0 - UV.y) * snow_amount;
	col = mix(col, vec3(0.56, 0.63, 0.70), snow);
	ALBEDO = col;
	ROUGHNESS = mix(0.72, 0.58, snow);
	SPECULAR = mix(0.32, 0.48, snow);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("leaf_tex", tex)
	sm.set_shader_parameter("tint_color", tint)
	sm.set_shader_parameter("wind_amp", wind)
	sm.set_shader_parameter("snow_amount", snow_amt)
	return sm


# --- Procedural Realistic Geometry Builders (Optimized Polycount for 60 FPS!) ---

func _add_tube(st: SurfaceTool, pts: Array, radii: Array, segs: int, v_scale: float) -> void:
	var n := pts.size()
	if n < 2:
		return
	var rings: Array = []
	for i in n:
		var p_prev: Vector3 = pts[max(i - 1, 0)]
		var p_next: Vector3 = pts[min(i + 1, n - 1)]
		var p_cur: Vector3 = pts[i]
		var tangent := (p_next - p_prev).normalized()
		var up_ref := Vector3.RIGHT if absf(tangent.y) > 0.92 else Vector3.UP
		var side := tangent.cross(up_ref).normalized()
		var fwd := side.cross(tangent).normalized()
		var r: float = radii[i]
		var ring: Array[Vector3] = []
		var norms: Array[Vector3] = []
		for j in segs + 1:
			var a := TAU * float(j) / float(segs)
			var nrm := side * cos(a) + fwd * sin(a)
			var flute := 1.0 + (0.16 * sin(a * 4.0) if i == 0 else 0.0)
			ring.append(p_cur + nrm * r * flute)
			norms.append(nrm)
		rings.append([ring, norms, float(i) / float(n - 1) * v_scale])
	for i in n - 1:
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		for j in segs:
			var u0 := float(j) / float(segs)
			var u1 := float(j + 1) / float(segs)
			var v0: float = r0[2]
			var v1: float = r1[2]
			st.set_normal(r0[1][j]); st.set_uv(Vector2(u0, v0)); st.add_vertex(r0[0][j])
			st.set_normal(r1[1][j]); st.set_uv(Vector2(u0, v1)); st.add_vertex(r1[0][j])
			st.set_normal(r1[1][j + 1]); st.set_uv(Vector2(u1, v1)); st.add_vertex(r1[0][j + 1])
			st.set_normal(r0[1][j]); st.set_uv(Vector2(u0, v0)); st.add_vertex(r0[0][j])
			st.set_normal(r1[1][j + 1]); st.set_uv(Vector2(u1, v1)); st.add_vertex(r1[0][j + 1])
			st.set_normal(r0[1][j + 1]); st.set_uv(Vector2(u1, v0)); st.add_vertex(r0[0][j + 1])


func _add_curved_card(st: SurfaceTool, xf: Transform3D, width: float, length: float, arch: float, v_fold: float) -> void:
	# Clean 1x2 V-folded arched card = HALF the triangles of 2x2 while staying beautifully curved!
	var us: Array[float] = [0.0, 0.5, 1.0]
	var vs: Array[float] = [0.0, 1.0]
	var grid: Array = []
	var ngrid: Array = []
	for iy in 2:
		var row: Array[Vector3] = []
		var nrow: Array[Vector3] = []
		var t_len: float = 1.0 - vs[iy]
		var droop_y: float = -arch * t_len
		for ix in 3:
			var side: float = (us[ix] - 0.5) * 2.0
			var lx: float = side * width * 0.5
			var lz: float = t_len * length
			var ly: float = droop_y + absf(side) * v_fold
			row.append(xf * Vector3(lx, ly, lz))
			var n_local := Vector3(-side * 0.25, 0.94, -0.18 * t_len).normalized()
			nrow.append((xf.basis * n_local).normalized())
		grid.append(row)
		ngrid.append(nrow)
	for ix in 2:
		var p00: Vector3 = grid[0][ix]
		var p10: Vector3 = grid[0][ix + 1]
		var p01: Vector3 = grid[1][ix]
		var p11: Vector3 = grid[1][ix + 1]
		var n00: Vector3 = ngrid[0][ix]
		var n10: Vector3 = ngrid[0][ix + 1]
		var n01: Vector3 = ngrid[1][ix]
		var n11: Vector3 = ngrid[1][ix + 1]
		var uv00 := Vector2(us[ix], vs[0])
		var uv10 := Vector2(us[ix + 1], vs[0])
		var uv01 := Vector2(us[ix], vs[1])
		var uv11 := Vector2(us[ix + 1], vs[1])
		st.set_normal(n00); st.set_uv(uv00); st.add_vertex(p00)
		st.set_normal(n01); st.set_uv(uv01); st.add_vertex(p01)
		st.set_normal(n11); st.set_uv(uv11); st.add_vertex(p11)
		st.set_normal(n00); st.set_uv(uv00); st.add_vertex(p00)
		st.set_normal(n11); st.set_uv(uv11); st.add_vertex(p11)
		st.set_normal(n10); st.set_uv(uv10); st.add_vertex(p10)


func _build_pine_meshes() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var st_trunk := SurfaceTool.new()
	st_trunk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk_pts := [
		Vector3(0.0, -0.25, 0.0),
		Vector3(0.03, 2.2, 0.02),
		Vector3(-0.04, 5.2, -0.02),
		Vector3(0.03, 8.4, 0.02),
		Vector3(0.0, 11.0, 0.0),
	]
	_add_tube(st_trunk, trunk_pts, [0.40, 0.27, 0.19, 0.10, 0.03], 7, 4.5)

	# 3 weathered lower stubs
	for i in 3:
		var a := rng.randf() * TAU
		var by := rng.randf_range(1.8, 3.2)
		var dir := Vector3(cos(a), -0.22, sin(a))
		_add_tube(st_trunk, [Vector3(0, by, 0), Vector3(0, by, 0) + dir * 1.15], [0.055, 0.018], 4, 1.0)

	var st_leaf := SurfaceTool.new()
	st_leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Fuller, lower-overdraw 6-tier evergreen canopy (~23 cards per pine instead of 36!)
	var tiers := [
		{"y": 2.4, "n": 5, "w": 2.85, "l": 3.25, "pitch": 0.42, "arch": 0.72},
		{"y": 3.9, "n": 5, "w": 2.55, "l": 2.88, "pitch": 0.34, "arch": 0.62},
		{"y": 5.3, "n": 4, "w": 2.25, "l": 2.50, "pitch": 0.26, "arch": 0.50},
		{"y": 6.7, "n": 4, "w": 1.88, "l": 2.08, "pitch": 0.14, "arch": 0.38},
		{"y": 8.0, "n": 3, "w": 1.48, "l": 1.65, "pitch": -0.05, "arch": 0.26},
		{"y": 9.2, "n": 2, "w": 1.10, "l": 1.32, "pitch": -0.35, "arch": 0.14},
	]
	for ti in tiers.size():
		var t: Dictionary = tiers[ti]
		var n_b: int = t.n
		var base_a := ti * 0.78
		for bi in n_b:
			var a := base_a + TAU * float(bi) / float(n_b) + rng.randf_range(-0.18, 0.18)
			var y: float = t.y + rng.randf_range(-0.20, 0.20)
			var t_pitch: float = t.pitch
			var basis := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, t_pitch + rng.randf_range(-0.08, 0.08)) * Basis(Vector3.FORWARD, rng.randf_range(-0.12, 0.12))
			_add_curved_card(st_leaf, Transform3D(basis, Vector3(0.0, y, 0.0)), t.w * rng.randf_range(0.92, 1.12), t.l * rng.randf_range(0.92, 1.10), t.arch, 0.26)
	for ci in 2:
		var cb := Basis(Vector3.UP, PI * 0.5 * float(ci)) * Basis(Vector3.RIGHT, -1.44)
		_add_curved_card(st_leaf, Transform3D(cb, Vector3(0.0, 9.6, 0.0)), 1.15, 2.05, 0.08, 0.14)

	st_trunk.generate_tangents()
	return [st_trunk.commit(), st_leaf.commit()]


func _build_oak_meshes() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 202
	var st_trunk := SurfaceTool.new()
	st_trunk.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_tube(st_trunk, [
		Vector3(0.0, -0.25, 0.0),
		Vector3(0.05, 1.4, 0.03),
		Vector3(-0.04, 3.0, -0.04),
	], [0.42, 0.29, 0.18], 7, 2.4)

	var st_leaf := SurfaceTool.new()
	st_leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var limb_dirs := [
		Vector3(0.75, 0.85, 0.28).normalized(),
		Vector3(-0.72, 0.90, 0.35).normalized(),
		Vector3(0.18, 0.88, -0.78).normalized(),
		Vector3(-0.15, 0.95, 0.72).normalized(),
	]
	var anchor_pts: Array[Vector3] = [Vector3(0.0, 5.2, 0.0)]
	for li in limb_dirs.size():
		var d: Vector3 = limb_dirs[li]
		var start := Vector3(0.0, 2.4 + li * 0.20, 0.0)
		var tip := start + d * 2.65 + Vector3(0, 0.2, 0)
		_add_tube(st_trunk, [start, tip], [0.14, 0.05], 5, 1.5)
		anchor_pts.append(tip)

	# 15 lush slightly wider oak cards per tree (almost 50% less overdraw!)
	for ap in anchor_pts:
		for ci in 3:
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.68, 0.32)) * Basis(Vector3.FORWARD, rng.randf_range(-0.30, 0.30))
			var offset := Vector3(rng.randf_range(-0.42, 0.42), rng.randf_range(-0.22, 0.42), rng.randf_range(-0.42, 0.42))
			_add_curved_card(st_leaf, Transform3D(b, ap + offset), rng.randf_range(2.55, 3.25), rng.randf_range(2.45, 3.15), 0.28, 0.26)

	st_trunk.generate_tangents()
	return [st_trunk.commit(), st_leaf.commit()]


func _build_shrub_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.3
		var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -0.52)
		_add_curved_card(st, Transform3D(b, Vector3(0.0, 0.04, 0.0)), 1.15, 1.10, 0.28, 0.18)
	return st.commit()


func _build_grass_blade_mesh() -> ArrayMesh:
	# Finer, softer, natural outward-fanning alpine grass tuft (no thick vertical spikes!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var a := TAU * float(i) / 3.0 + 0.25
		var b := Basis(Vector3.UP, a)
		var lean := 0.14
		var p0l := b * Vector3(-0.024, 0.0, 0.02)
		var p0r := b * Vector3(0.024, 0.0, 0.02)
		var p1 := b * Vector3(0.0, 0.24, lean)
		var n := b * Vector3(0.0, 0.55, 0.83).normalized()
		st.set_normal(n); st.set_uv(Vector2(0, 1)); st.add_vertex(p0l)
		st.set_normal(n); st.set_uv(Vector2(1, 1)); st.add_vertex(p0r)
		st.set_normal(n); st.set_uv(Vector2(0.5, 0)); st.add_vertex(p1)
	return st.commit()


func _build_mountain_ring() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 56
	var inner_r := 64.0
	var outer_r := 124.0
	var rows := 4
	var grid: Array = []
	for ir in rows:
		var t_r := float(ir) / float(rows - 1)
		var rad := lerpf(inner_r, outer_r, t_r)
		var row: Array[Vector3] = []
		for j in segs + 1:
			var a := TAU * float(j) / float(segs)
			var n1 := sin(a * 3.0 + 0.4) * 0.5 + 0.5
			var n2 := sin(a * 7.0 - 1.1) * 0.5 + 0.5
			var n3 := sin(a * 13.0 + 2.3) * 0.5 + 0.5
			var ridge := (n1 * 0.50 + n2 * 0.30 + n3 * 0.20)
			var h := 0.0
			if ir == 0:
				h = -1.5
			elif ir == 1:
				h = 7.0 + ridge * 10.0
			elif ir == 2:
				h = 18.0 + ridge * 26.0
			else:
				h = 3.0 + ridge * 8.0
			row.append(Vector3(cos(a) * rad, h, sin(a) * rad - 5.0))
		grid.append(row)
	for ir in rows - 1:
		for j in segs:
			var p00: Vector3 = grid[ir][j]
			var p10: Vector3 = grid[ir][j + 1]
			var p01: Vector3 = grid[ir + 1][j]
			var p11: Vector3 = grid[ir + 1][j + 1]
			st.set_color(_ridge_col(p00.y)); st.add_vertex(p00)
			st.set_color(_ridge_col(p01.y)); st.add_vertex(p01)
			st.set_color(_ridge_col(p11.y)); st.add_vertex(p11)
			st.set_color(_ridge_col(p00.y)); st.add_vertex(p00)
			st.set_color(_ridge_col(p11.y)); st.add_vertex(p11)
			st.set_color(_ridge_col(p10.y)); st.add_vertex(p10)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _ridge_col(h: float) -> Color:
	var t := clampf((h + 1.0) / 38.0, 0.0, 1.0)
	return Color(0.11, 0.14, 0.18).lerp(Color(0.22, 0.27, 0.33), clampf(t * 1.4, 0.0, 1.0)).lerp(Color(0.56, 0.62, 0.68), maxf(0.0, t - 0.54) * 2.0)


func _spawn_birds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	var wing_mat := _mat(Color(0.05, 0.06, 0.08), 0.9)
	wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.14, 0.08, 0.52)
	var wing_mesh := BoxMesh.new()
	wing_mesh.size = Vector3(0.68, 0.03, 0.26)
	for i in 6:
		var root := Node3D.new()
		_mesh(body_mesh, wing_mat, Vector3.ZERO, root).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lw_pivot := Node3D.new()
		var rw_pivot := Node3D.new()
		_mesh(wing_mesh, wing_mat, Vector3(-0.34, 0.0, 0.0), lw_pivot).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh(wing_mesh, wing_mat, Vector3(0.34, 0.0, 0.0), rw_pivot).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(lw_pivot)
		root.add_child(rw_pivot)
		add_child(root)
		birds.append({
			"node": root,
			"lw": lw_pivot,
			"rw": rw_pivot,
			"radius": rng.randf_range(16.0, 32.0),
			"height": rng.randf_range(14.0, 24.0),
			"speed": rng.randf_range(0.14, 0.24) * (1.0 if i % 2 == 0 else -1.0),
			"phase": rng.randf() * TAU,
			"flap": rng.randf_range(4.2, 6.0),
		})


func _multi_transforms(count: int, r_min: float, r_max: float, s_min: float, s_max: float, seed_val: int, keep_clear_pad := 5.6) -> Array[Transform3D]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var out: Array[Transform3D] = []
	var tries := 0
	while out.size() < count and tries < count * 8:
		tries += 1
		var a := rng.randf() * TAU
		var d := lerpf(r_min, r_max, pow(rng.randf(), 0.72))
		var p := Vector3(cos(a) * d, 0.0, sin(a) * d - 5.0)
		if absf(p.x) < keep_clear_pad and p.z > -18.5 and p.z < 7.0:
			continue
		if absf(p.x - 2.3) < 2.6 and p.z > 1.5 and p.z < 13.0:
			continue
		var s := rng.randf_range(s_min, s_max)
		var tilt_x := rng.randf_range(-0.04, 0.04)
		var tilt_z := rng.randf_range(-0.04, 0.04)
		var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.FORWARD, tilt_z)
		b = b.scaled(Vector3(s, s * rng.randf_range(0.92, 1.12), s))
		out.append(Transform3D(b, p))
	return out


func _spawn_mm(mesh: Mesh, mat: Material, xforms: Array[Transform3D], cast_shadow := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _make_particle_quad_mat(tex: Texture2D, col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.albedo_color = col
	return m


func _build_world() -> void:
	# --- Moody Stormy RDR2 Cold Alpine Sky (NO blinding white blowout!) ---
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.12, 0.18, 0.27)
	sky_mat.sky_horizon_color = Color(0.45, 0.53, 0.62)
	sky_mat.sky_curve = 0.20
	sky_mat.sky_energy_multiplier = 0.92
	sky_mat.ground_horizon_color = Color(0.32, 0.37, 0.42)
	sky_mat.ground_bottom_color = Color(0.10, 0.12, 0.14)
	sky_mat.sun_angle_max = 14.0
	sky_mat.sun_curve = 0.10
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.88
	env.ambient_light_energy = 0.62
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0

	# Selective bloom: ONLY bright warm cabin lanterns & windows softly glow!
	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_intensity = 0.38
	env.glow_strength = 0.72
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.25
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# Subtle crisp slate-blue alpine fog for depth WITHOUT washing out trees
	env.fog_enabled = true
	env.fog_light_color = Color(0.40, 0.48, 0.56)
	env.fog_light_energy = 0.72
	env.fog_density = 0.0062
	env.fog_height = 1.6
	env.fog_height_density = 0.07
	env.fog_sun_scatter = 0.25
	env.fog_sky_affect = 0.32

	env.adjustment_enabled = true
	env.adjustment_contrast = 1.14
	env.adjustment_saturation = 0.84
	env.adjustment_brightness = 1.0

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# --- Crisp Cool Winter Sun (tuned bias eliminates wall speckles!) ---
	sun.rotation_degrees = Vector3(-29, 36, 0)
	sun.light_color = Color(0.84, 0.90, 1.0)
	sun.light_energy = 1.38
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 2.0
	sun.shadow_blur = 0.95
	add_child(sun)

	# --- Cool Sky-Bounce Fill Light (zero shadow cost!) ---
	sky_fill.rotation_degrees = Vector3(-52, -144, 0)
	sky_fill.light_color = Color(0.42, 0.54, 0.72)
	sky_fill.light_energy = 0.44
	sky_fill.shadow_enabled = false
	add_child(sky_fill)

	# --- Cozy Warm Porch Spill (dramatic cold-vs-warm cabin contrast!) ---
	porch_bounce.position = Vector3(1.1, 1.8, 1.1)
	porch_bounce.light_color = Color(1.0, 0.58, 0.24)
	porch_bounce.light_energy = 1.25
	porch_bounce.omni_range = 7.2
	porch_bounce.omni_attenuation = 1.45
	porch_bounce.shadow_enabled = false
	add_child(porch_bounce)

	# --- Dual Single-Shot Reflection Probes (0 ms per frame!) ---
	probe_ext.position = Vector3(0.0, 3.2, -5.5)
	probe_ext.size = Vector3(28.0, 14.0, 30.0)
	probe_ext.update_mode = ReflectionProbe.UPDATE_ONCE
	probe_ext.box_projection = true
	probe_ext.intensity = 1.10
	probe_ext.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	add_child(probe_ext)

	probe_int.position = Vector3(0.0, 2.3, -6.0)
	probe_int.size = Vector3(6.8, 5.0, 12.0)
	probe_int.update_mode = ReflectionProbe.UPDATE_ONCE
	probe_int.interior = true
	probe_int.box_projection = true
	probe_int.intensity = 1.05
	probe_int.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe_int.ambient_color = Color(0.32, 0.20, 0.11)
	probe_int.ambient_color_energy = 0.80
	add_child(probe_int)

	# --- Rich Damp Forest Terrain w/ Mud Puddles & Subtle Frost ---
	var plane := PlaneMesh.new()
	plane.size = Vector2(260, 260)
	ground_mat = _make_ground_material()
	var gm := _mesh(plane, ground_mat, Vector3(0, -0.01, 0))
	gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(cs)
	add_child(floor_body)

	# --- Soft Fine Ground Grass Tufts (low count = super fast!) ---
	grass_shader_mat = _make_grass_material()
	var grass_xforms := _multi_transforms(1900, 3.5, 24.0, 0.85, 1.35, 77, 5.5)
	grass = _spawn_mm(_build_grass_blade_mesh(), grass_shader_mat, grass_xforms, false)

	# --- Deep Moody Evergreen Forest (Split trunks/hero shadows for 60 FPS!) ---
	var bark_mat := StandardMaterial3D.new()
	bark_mat.albedo_texture = tex_bark_albedo
	bark_mat.albedo_color = Color(0.68, 0.68, 0.72)
	bark_mat.normal_enabled = true
	bark_mat.normal_texture = tex_bark_normal
	bark_mat.normal_scale = 1.2
	bark_mat.roughness = 0.82

	pine_foliage_mat = _make_foliage_material(tex_pine_bough, Color(0.34, 0.48, 0.44), 0.10, 0.18)
	oak_foliage_mat = _make_foliage_material(tex_oak_leaf, Color(0.46, 0.52, 0.42), 0.13, 0.10)
	shrub_foliage_mat = _make_foliage_material(tex_pine_bough, Color(0.30, 0.42, 0.36), 0.12, 0.14)

	var pine_pair := _build_pine_meshes()
	# Hero near ring keeps shadows off foliage to eliminate wall speckle aliasing + huge FPS gain!
	var pine_hero_xf := _multi_transforms(26, 12.2, 23.0, 0.92, 1.38, 301, 9.2)
	var pine_far_xf := _multi_transforms(68, 22.0, 56.0, 0.95, 1.62, 303, 9.5)
	pine_hero_trunk_mm = _spawn_mm(pine_pair[0], bark_mat, pine_hero_xf, true)
	pine_hero_foliage_mm = _spawn_mm(pine_pair[1], pine_foliage_mat, pine_hero_xf, false)
	pine_trunk_mm = _spawn_mm(pine_pair[0], bark_mat, pine_far_xf, false)
	pine_foliage_mm = _spawn_mm(pine_pair[1], pine_foliage_mat, pine_far_xf, false)

	var oak_pair := _build_oak_meshes()
	var oak_xforms := _multi_transforms(26, 14.5, 48.0, 0.88, 1.35, 404, 10.2)
	oak_trunk_mm = _spawn_mm(oak_pair[0], bark_mat, oak_xforms, true)
	oak_foliage_mm = _spawn_mm(oak_pair[1], oak_foliage_mat, oak_xforms, false)

	# --- Swaying Low Forest Shrubs / Ferns ---
	var shrub_xforms := _multi_transforms(56, 6.8, 28.0, 0.65, 1.25, 606, 5.6)
	shrubs_mm = _spawn_mm(_build_shrub_mesh(), shrub_foliage_mat, shrub_xforms, false)

	# --- Wet Slate Forest Boulders ---
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.52
	rock_mesh.height = 0.66
	rock_mesh.radial_segments = 8
	rock_mesh.rings = 4
	var rock_mat := _mat(Color(0.22, 0.25, 0.28), 0.72)
	rock_mat.normal_enabled = true
	rock_mat.normal_texture = tex_stone_normal
	rock_mat.normal_scale = 1.25
	var rock_xforms := _multi_transforms(28, 6.6, 32.0, 0.55, 1.65, 505, 5.6)
	for i in rock_xforms.size():
		rock_xforms[i].origin.y = 0.05
	_spawn_mm(rock_mesh, rock_mat, rock_xforms, true)

	# --- Snow-Capped Moody Mountain Ridge Ring ---
	_build_mountain_ring()

	# --- Soaring Circling Ravens / Hawks ---
	_spawn_birds()

	# --- Light Falling Snow Flurries (zero heavy alpha overdraw!) ---
	snow_flurries = CPUParticles3D.new()
	snow_flurries.position = Vector3(0.0, 7.2, -2.0)
	snow_flurries.amount = 78
	snow_flurries.lifetime = 5.5
	snow_flurries.preprocess = 3.5
	snow_flurries.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow_flurries.emission_box_extents = Vector3(16.0, 1.2, 16.0)
	snow_flurries.direction = Vector3(0.55, -1.0, 0.3)
	snow_flurries.spread = 20.0
	snow_flurries.gravity = Vector3(0.18, -0.28, 0.1)
	snow_flurries.initial_velocity_min = 0.85
	snow_flurries.initial_velocity_max = 1.5
	snow_flurries.scale_amount_min = 0.55
	snow_flurries.scale_amount_max = 1.15
	var flake_q := QuadMesh.new()
	flake_q.size = Vector2(0.068, 0.068)
	flake_q.material = _make_particle_quad_mat(tex_snowflake, Color(0.90, 0.95, 1.0, 0.72))
	snow_flurries.mesh = flake_q
	snow_flurries.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(snow_flurries)

	# --- Curling Woodsmoke Rising from Stone Chimney Top (1.08, 7.75, -4.94) ---
	chimney_smoke = CPUParticles3D.new()
	chimney_smoke.position = Vector3(1.08, 7.82, -4.94)
	chimney_smoke.amount = 20
	chimney_smoke.lifetime = 8.0
	chimney_smoke.preprocess = 5.0
	chimney_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	chimney_smoke.emission_sphere_radius = 0.20
	chimney_smoke.direction = Vector3(0.42, 1.0, 0.16)
	chimney_smoke.spread = 14.0
	chimney_smoke.gravity = Vector3(0.16, 0.12, 0.05)
	chimney_smoke.initial_velocity_min = 0.55
	chimney_smoke.initial_velocity_max = 0.92
	var smoke_curve := Curve.new()
	smoke_curve.add_point(Vector2(0.0, 0.35))
	smoke_curve.add_point(Vector2(0.45, 0.95))
	smoke_curve.add_point(Vector2(1.0, 1.75))
	chimney_smoke.scale_amount_curve = smoke_curve
	var smoke_ramp := Gradient.new()
	smoke_ramp.set_color(0, Color(0.45, 0.49, 0.54, 0.0))
	smoke_ramp.add_point(0.16, Color(0.45, 0.49, 0.54, 0.52))
	smoke_ramp.add_point(0.65, Color(0.56, 0.60, 0.65, 0.26))
	smoke_ramp.set_color(1, Color(0.60, 0.64, 0.70, 0.0))
	chimney_smoke.color_ramp = smoke_ramp
	var smoke_q := QuadMesh.new()
	smoke_q.size = Vector2(1.35, 1.35)
	smoke_q.material = _make_particle_quad_mat(tex_smoke_puff, Color(1, 1, 1, 1))
	chimney_smoke.mesh = smoke_q
	chimney_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(chimney_smoke)


func _faces(mi: MeshInstance3D, xf: Transform3D, part: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for i in range(0, ix.size(), 3):
			var a := xf * v[ix[i]]
			var b := xf * v[ix[i + 1]]
			var c := xf * v[ix[i + 2]]
			var m := (a + b + c) / 3.0
			if part == "Interior" and m.x < -0.35 and m.z > -8.65 and m.z < -5.14 and m.y > 0.8 and m.y < 4.2:
				continue
			if part == "Porch" and m.x > 1.3 and m.x < 3.1 and m.z > 1.78 and m.y < 0.75:
				continue
			if part == "Annex" and m.x > 1.98 and m.y < 0.76 and m.z > -15.1 and m.z < -13.8:
				continue
			out.append_array(PackedVector3Array([a, b, c]))
	return out


func _body(faces: PackedVector3Array, parent: Node) -> void:
	if faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	var body := StaticBody3D.new()
	body.add_child(cs)
	parent.add_child(body)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_body(PackedVector3Array([a, b, c, a, c, d]), self)


func _build_house() -> void:
	var house: Node3D = load("res://house.glb").instantiate()
	add_child(house)
	var seen_mats := {}
	for mi: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
		var part := String(mi.name)
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if m == null or seen_mats.has(m):
				continue
			seen_mats[m] = true
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			var nm := m.resource_name.to_lower()
			if nm in ["iron", "barrel_iron"]:
				m.metallic = 0.90
				m.roughness = 0.26
				m.metallic_specular = 0.72
			elif nm == "glass":
				m.roughness = 0.08
				m.metallic = 0.16
				m.metallic_specular = 0.85
				m.emission_enabled = true
				m.emission = Color(1.0, 0.56, 0.20)
				m.emission_energy_multiplier = 1.85
			elif nm == "lamp":
				m.roughness = 0.22
				m.emission_enabled = true
				m.emission = Color(1.0, 0.68, 0.26)
				m.emission_energy_multiplier = 4.2
			elif nm.begins_with("stone") or nm == "mortar":
				m.roughness = 0.74
				m.normal_texture = tex_stone_normal
				m.normal_scale = 1.15
				stone_mats.append(m)
			elif nm.begins_with("cloth"):
				m.roughness = 0.95
			elif nm.begins_with("shingle"):
				m.roughness = 0.76
				m.metallic_specular = 0.48
				m.normal_texture = tex_wood_normal
				m.normal_scale = 0.90
				wood_mats.append(m)
			else:
				m.roughness = 0.58 if nm == "floor" else 0.68
				m.metallic_specular = 0.54
				m.normal_texture = tex_wood_normal
				m.normal_scale = 0.72
				wood_mats.append(m)

		if part.begins_with("Door_"):
			_body(_faces(mi, Transform3D.IDENTITY, part), mi)
			var closed_center := mi.global_transform * mi.get_aabb().get_center()
			var label_name := part.replace("Door_", "") + " Door"
			doors.append({
				"node": mi,
				"center": closed_center,
				"name": label_name,
				"open": false,
				"tween": null,
			})
		elif not part.contains("Roof"):
			_body(_faces(mi, mi.global_transform, part), self)

	# Smooth walking ramps
	_quad(Vector3(-1.95, 0.77, -8.86), Vector3(-0.45, 0.77, -8.86), Vector3(-0.45, 3.45, -5.19), Vector3(-1.95, 3.45, -5.19))
	_quad(Vector3(-0.45, 0.9, -8.3), Vector3(-0.45, 1.9, -8.3), Vector3(-0.45, 4.4, -5.25), Vector3(-0.45, 3.4, -5.25))
	_quad(Vector3(1.4, 0, 2.95), Vector3(3.0, 0, 2.95), Vector3(3.0, 0.77, 1.78), Vector3(1.4, 0.77, 1.78))
	_quad(Vector3(3.2, 0, -15), Vector3(3.2, 0, -13.9), Vector3(1.98, 0.77, -13.9), Vector3(1.98, 0.77, -15))

	# Warm flickering cabin lanterns
	for p in [Vector3(0.0, 2.6, -2.5), Vector3(0.0, 2.6, -8.0), Vector3(0.3, 2.4, -13.0)]:
		var l := OmniLight3D.new()
		l.position = p
		l.light_color = Color(1.0, 0.62, 0.26)
		l.light_energy = 2.2
		l.omni_range = 7.8
		l.omni_attenuation = 1.35
		add_child(l)
		lamps.append(l)
		lamp_bases.append(l.light_energy)

	# Polished golden keys gleaming brightly in the cold mist
	var gold := _mat(Color(1.0, 0.80, 0.24), 0.16, 0.96)
	gold.emission_enabled = true
	gold.emission = Color(0.95, 0.62, 0.10)
	gold.emission_energy_multiplier = 1.05
	for p in [Vector3(4.4, 1.05, 3.2), Vector3(0.6, 1.75, -14.0), Vector3(0.9, 4.15, -2.8)]:
		var k := Node3D.new()
		k.position = p
		add_child(k)
		var ring := TorusMesh.new()
		ring.inner_radius = 0.06
		ring.outer_radius = 0.12
		_mesh(ring, gold, Vector3.ZERO, k).rotation.x = PI / 2
		for d in [[Vector3(0.04, 0.22, 0.04), Vector3(0, -0.21, 0)], [Vector3(0.1, 0.04, 0.04), Vector3(0.05, -0.3, 0)]]:
			var bm := BoxMesh.new()
			bm.size = d[0]
			_mesh(bm, gold, d[1], k)
		keys.append(k)
		key_base_y.append(p.y)


func _build_player() -> void:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.25
	cap.height = 1.4
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.position.y = 0.7
	player.add_child(cs)
	player.floor_max_angle = deg_to_rad(50)
	player.floor_snap_length = 0.35
	player.position = Vector3(2.3, 0.1, 6.2)
	cam.position.y = 1.42
	cam.fov = 72
	cam.near = 0.08
	cam.far = 260.0
	player.add_child(cam)
	add_child(player)


# --- Refined Sleek Walnut & Brass HUD ---

func _pill_style(bg_alpha := 0.80, border_alpha := 0.78, radius := 16) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.06, 0.055, bg_alpha)
	sb.border_color = Color(0.80, 0.64, 0.36, border_alpha)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	sb.shadow_color = Color(0, 0, 0, 0.38)
	sb.shadow_size = 5
	return sb


func _caption_pill(txt: String, ax: float, ay: float, left: float, top: float, w: float) -> Label:
	var p := PanelContainer.new()
	var sb := _pill_style(0.76, 0.55, 10)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(p)
	_anchor_rect(p, ax, ay, left, top, w, 24)
	var l := Label.new()
	l.text = txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(0.96, 0.89, 0.72))
	p.add_child(l)
	return l


func _btn_style(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = Color(0.54, 0.38, 0.16, 0.96)
		sb.border_color = Color(1.0, 0.85, 0.45, 1.0)
	else:
		sb.bg_color = Color(0.13, 0.10, 0.08, 0.92)
		sb.border_color = Color(0.64, 0.50, 0.28, 0.65)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _anchor_rect(ctrl: Control, anchor_x: float, anchor_y: float, left: float, top: float, w: float, h: float) -> void:
	ctrl.anchor_left = anchor_x
	ctrl.anchor_right = anchor_x
	ctrl.anchor_top = anchor_y
	ctrl.anchor_bottom = anchor_y
	ctrl.offset_left = left
	ctrl.offset_top = top
	ctrl.offset_right = left + w
	ctrl.offset_bottom = top + h


func _make_icon_btn(tex: Texture2D, anchor_x: float, anchor_y: float, left: float, top: float, sz: float) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = tex
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.focus_mode = Control.FOCUS_NONE
	b.pivot_offset = Vector2(sz * 0.5, sz * 0.5)
	ui_layer.add_child(b)
	_anchor_rect(b, anchor_x, anchor_y, left, top, sz, sz)
	return b


func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	# --- Center Crisp Minimal Reticle ---
	var ret := TextureRect.new()
	ret.texture = tex_reticle
	ret.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ret.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ret.modulate = Color(1, 1, 1, 0.58)
	ret.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(ret)
	_anchor_rect(ret, 0.5, 0.5, -8, -8, 16, 16)

	# --- Top-Left: Sleek Key Counter + Live FPS Badge ---
	var top_left := HBoxContainer.new()
	top_left.add_theme_constant_override("separation", 10)
	top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(top_left)
	_anchor_rect(top_left, 0.0, 0.0, 26, 22, 320, 48)

	var key_pill := PanelContainer.new()
	key_pill.add_theme_stylebox_override("panel", _pill_style(0.78, 0.72, 18))
	key_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_child(key_pill)
	var key_row := HBoxContainer.new()
	key_row.add_theme_constant_override("separation", 8)
	key_pill.add_child(key_row)
	var k_icon := TextureRect.new()
	k_icon.texture = tex_key
	k_icon.custom_minimum_size = Vector2(30, 30)
	k_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	k_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	key_row.add_child(k_icon)
	key_label = Label.new()
	key_label.text = "0 / 3"
	key_label.add_theme_font_size_override("font_size", 22)
	key_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.62))
	key_row.add_child(key_label)

	var fps_pill := PanelContainer.new()
	fps_pill.add_theme_stylebox_override("panel", _pill_style(0.68, 0.45, 16))
	fps_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_child(fps_pill)
	fps_label = Label.new()
	fps_label.text = "60 FPS"
	fps_label.add_theme_font_size_override("font_size", 17)
	fps_label.add_theme_color_override("font_color", Color(0.55, 0.96, 0.62))
	fps_pill.add_child(fps_label)

	# --- Top-Right: Refined Brass Graphics Button + Pill Label ---
	gear_btn = _make_icon_btn(tex_settings, 1.0, 0.0, -104, 20, 74)
	gear_btn.pressed.connect(func() -> void:
		_open_menu(not menu_overlay.visible))
	_caption_pill("GRAPHICS", 1.0, 0.0, -110, 98, 86)

	# --- Bottom-Left: Crisp Virtual Joystick w/ Dark Backing Disc ---
	var joy_backing := Panel.new()
	var j_sb := StyleBoxFlat.new()
	j_sb.bg_color = Color(0.05, 0.05, 0.06, 0.28)
	j_sb.corner_radius_top_left = 74
	j_sb.corner_radius_top_right = 74
	j_sb.corner_radius_bottom_left = 74
	j_sb.corner_radius_bottom_right = 74
	joy_backing.add_theme_stylebox_override("panel", j_sb)
	joy_backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(joy_backing)
	_anchor_rect(joy_backing, 0.0, 1.0, 40, -184, 144, 144)

	joy_base = TextureRect.new()
	joy_base.texture = tex_joy_base
	joy_base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	joy_base.modulate = Color(1, 1, 1, 0.72)
	joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(joy_base)
	_anchor_rect(joy_base, 0.0, 1.0, 40, -184, 144, 144)

	joy_knob = TextureRect.new()
	joy_knob.texture = tex_joy_knob
	joy_knob.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	joy_knob.modulate = Color(1, 1, 1, 0.85)
	joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(joy_knob)
	_anchor_rect(joy_knob, 0.0, 1.0, 40 + 40, -184 + 40, 64, 64)

	# --- Bottom-Right: Balanced Door & Jump Medallions w/ Pill Badges ---
	door_btn_ring = Panel.new()
	var ring_sb := StyleBoxFlat.new()
	ring_sb.bg_color = Color(1.0, 0.78, 0.28, 0.0)
	ring_sb.border_color = Color(1.0, 0.84, 0.34, 0.95)
	ring_sb.border_width_left = 3
	ring_sb.border_width_right = 3
	ring_sb.border_width_top = 3
	ring_sb.border_width_bottom = 3
	ring_sb.corner_radius_top_left = 64
	ring_sb.corner_radius_top_right = 64
	ring_sb.corner_radius_bottom_left = 64
	ring_sb.corner_radius_bottom_right = 64
	door_btn_ring.add_theme_stylebox_override("panel", ring_sb)
	door_btn_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	door_btn_ring.pivot_offset = Vector2(58, 58)
	door_btn_ring.visible = false
	ui_layer.add_child(door_btn_ring)
	_anchor_rect(door_btn_ring, 1.0, 1.0, -292, -172, 116, 116)

	door_btn = _make_icon_btn(tex_door_closed, 1.0, 1.0, -286, -166, 104)
	door_btn.modulate = Color(0.95, 0.92, 0.88, 0.56)
	door_btn.pressed.connect(_toggle_door)
	door_btn_label = _caption_pill("DOOR", 1.0, 1.0, -270, -56, 72)

	jump_btn = _make_icon_btn(tex_jump, 1.0, 1.0, -152, -172, 114)
	jump_btn.pressed.connect(_jump)
	_caption_pill("JUMP", 1.0, 1.0, -131, -54, 72)

	# --- Contextual Door Prompt Pill ---
	door_prompt_panel = PanelContainer.new()
	door_prompt_panel.add_theme_stylebox_override("panel", _pill_style(0.84, 0.88, 18))
	door_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	door_prompt_panel.visible = false
	ui_layer.add_child(door_prompt_panel)
	_anchor_rect(door_prompt_panel, 0.5, 1.0, -160, -82, 320, 42)
	door_prompt_label = Label.new()
	door_prompt_label.text = "Tap DOOR to Open"
	door_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	door_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	door_prompt_label.add_theme_font_size_override("font_size", 18)
	door_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.68))
	door_prompt_panel.add_child(door_prompt_label)

	# --- Refined Graphics Settings Modal ---
	menu_overlay = ColorRect.new()
	menu_overlay.color = Color(0.02, 0.03, 0.04, 0.66)
	menu_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	menu_overlay.visible = false
	ui_layer.add_child(menu_overlay)

	menu = PanelContainer.new()
	var panel_sb := StyleBoxTexture.new()
	panel_sb.texture = tex_panel_wood
	panel_sb.texture_margin_left = 12
	panel_sb.texture_margin_right = 12
	panel_sb.texture_margin_top = 12
	panel_sb.texture_margin_bottom = 12
	panel_sb.content_margin_left = 26
	panel_sb.content_margin_right = 26
	panel_sb.content_margin_top = 20
	panel_sb.content_margin_bottom = 20
	var frame := PanelContainer.new()
	var frame_sb := _pill_style(0.95, 1.0, 18)
	frame_sb.content_margin_left = 3
	frame_sb.content_margin_right = 3
	frame_sb.content_margin_top = 3
	frame_sb.content_margin_bottom = 3
	frame_sb.bg_color = Color(0.80, 0.62, 0.30, 0.95)
	frame.add_theme_stylebox_override("panel", frame_sb)
	menu_overlay.add_child(frame)
	frame.add_child(menu)
	menu.add_theme_stylebox_override("panel", panel_sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.custom_minimum_size = Vector2(540, 0)
	menu.add_child(vbox)

	var title := Label.new()
	title.text = "GRAPHICS SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.56))
	vbox.add_child(title)

	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 10)
	p_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(p_row)
	var names := ["Low", "Mid", "High", "Ultra"]
	for i in 4:
		var pb := Button.new()
		pb.text = names[i]
		pb.custom_minimum_size = Vector2(120, 50)
		pb.add_theme_font_size_override("font_size", 20)
		pb.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
		pb.focus_mode = Control.FOCUS_NONE
		pb.pressed.connect(func() -> void:
			_apply_preset(i))
		p_row.add_child(pb)
		preset_btns.append(pb)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(grid)

	toggle_shadows = _make_toggle("Sun Shadows", opt_shadows, grid, func(v: bool) -> void: opt_shadows = v; _apply_settings(true))
	toggle_bloom = _make_toggle("Bloom & Fog", opt_bloom, grid, func(v: bool) -> void: opt_bloom = v; _apply_settings(true))
	toggle_reflections = _make_toggle("Reflections", opt_reflections, grid, func(v: bool) -> void: opt_reflections = v; _apply_settings(true))
	toggle_wind = _make_toggle("Snow, Smoke & Wind", opt_wind, grid, func(v: bool) -> void: opt_wind = v; _apply_settings(true))
	toggle_fps60 = _make_toggle("Lock 60 FPS", opt_cap_60, grid, func(v: bool) -> void: opt_cap_60 = v; _apply_settings(true))

	var note := Label.new()
	note.text = "High preset is tuned for crisp RDR2 visuals & smooth 60 FPS."
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 14)
	note.add_theme_color_override("font_color", Color(0.86, 0.78, 0.62, 0.85))
	vbox.add_child(note)

	var done_btn := Button.new()
	done_btn.text = "DONE"
	done_btn.custom_minimum_size = Vector2(200, 50)
	done_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	done_btn.add_theme_font_size_override("font_size", 21)
	done_btn.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
	done_btn.add_theme_stylebox_override("normal", _btn_style(true))
	done_btn.add_theme_stylebox_override("hover", _btn_style(true))
	done_btn.add_theme_stylebox_override("pressed", _btn_style(false))
	done_btn.focus_mode = Control.FOCUS_NONE
	done_btn.pressed.connect(func() -> void: _open_menu(false))
	vbox.add_child(done_btn)

	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	frame.grow_horizontal = Control.GROW_DIRECTION_BOTH
	frame.grow_vertical = Control.GROW_DIRECTION_BOTH
	_sync_menu_ui()


func _make_toggle(label_txt: String, initial: bool, parent: Node, cb: Callable) -> CheckButton:
	var t := CheckButton.new()
	t.text = label_txt
	t.button_pressed = initial
	t.add_theme_font_size_override("font_size", 18)
	t.add_theme_color_override("font_color", Color(0.98, 0.90, 0.74))
	t.focus_mode = Control.FOCUS_NONE
	t.toggled.connect(cb)
	parent.add_child(t)
	return t


func _open_menu(show_it: bool) -> void:
	menu_overlay.visible = show_it
	if show_it:
		move_id = -1
		look_id = -1
		stick = Vector2.ZERO
		_reset_joystick_visual()
		_sync_menu_ui()


func _apply_preset(q: int) -> void:
	quality = q
	match q:
		0:
			opt_shadows = false; opt_bloom = false; opt_reflections = false; opt_wind = false
		1:
			opt_shadows = true; opt_bloom = false; opt_reflections = true; opt_wind = true
		2:
			opt_shadows = true; opt_bloom = true; opt_reflections = true; opt_wind = true
		3:
			opt_shadows = true; opt_bloom = true; opt_reflections = true; opt_wind = true
	_sync_menu_ui()
	_apply_settings(true)


func _sync_menu_ui() -> void:
	for i in preset_btns.size():
		preset_btns[i].add_theme_stylebox_override("normal", _btn_style(i == quality))
		preset_btns[i].add_theme_stylebox_override("hover", _btn_style(true))
		preset_btns[i].add_theme_stylebox_override("pressed", _btn_style(true))
	if toggle_shadows: toggle_shadows.set_pressed_no_signal(opt_shadows)
	if toggle_bloom: toggle_bloom.set_pressed_no_signal(opt_bloom)
	if toggle_reflections: toggle_reflections.set_pressed_no_signal(opt_reflections)
	if toggle_wind: toggle_wind.set_pressed_no_signal(opt_wind)
	if toggle_fps60: toggle_fps60.set_pressed_no_signal(opt_cap_60)


func _apply_settings(save := true) -> void:
	var vp := get_viewport()
	# Fast TBDR scaling with MSAA DISABLED (MSAA kills mobile alpha-scissor FPS!)
	vp.scaling_3d_scale = [0.58, 0.70, 0.80, 0.92][quality]
	vp.msaa_3d = Viewport.MSAA_DISABLED
	Engine.max_fps = 60 if opt_cap_60 else 0

	sun.shadow_enabled = opt_shadows
	sun.directional_shadow_max_distance = [18.0, 24.0, 30.0, 38.0][quality]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality == 3 else DirectionalLight3D.SHADOW_ORTHOGONAL
	RenderingServer.directional_shadow_atlas_set_size(2048 if quality >= 2 else 1024, true)

	sky_fill.visible = quality >= 1
	porch_bounce.visible = quality >= 1

	env.glow_enabled = opt_bloom
	env.fog_enabled = quality >= 1
	env.fog_density = 0.0062 if opt_bloom else 0.0042
	env.adjustment_enabled = quality >= 1
	env.ambient_light_energy = 0.76 if not opt_reflections else 0.62

	probe_ext.visible = opt_reflections
	probe_int.visible = opt_reflections

	grass.multimesh.visible_instance_count = mini([350, 900, 1400, 1900][quality], grass.multimesh.instance_count)
	shrubs_mm.visible = quality >= 1
	pine_foliage_mm.visible = quality >= 0

	var anim_on := opt_wind and quality >= 1
	snow_flurries.visible = anim_on
	snow_flurries.emitting = anim_on
	chimney_smoke.visible = opt_wind
	chimney_smoke.emitting = opt_wind
	if not opt_wind:
		grass_shader_mat.set_shader_parameter("wind_strength", 0.0)
		pine_foliage_mat.set_shader_parameter("wind_amp", 0.0)
		oak_foliage_mat.set_shader_parameter("wind_amp", 0.0)
		shrub_foliage_mat.set_shader_parameter("wind_amp", 0.0)

	for i in lamps.size():
		lamps[i].visible = quality >= 1
		lamps[i].shadow_enabled = false
	for m in wood_mats:
		m.normal_enabled = quality >= 2
	for m in stone_mats:
		m.normal_enabled = quality >= 1

	if save:
		_save_settings()


# --- Actions ---

func _jump() -> void:
	if player.is_on_floor():
		player.velocity.y = JUMP


func _toggle_door() -> void:
	if near_door.is_empty():
		door_notice_text = "Walk closer to a cabin door"
		door_notice_timer = 1.8
		return
	var c: Vector3 = near_door.center
	if near_door.open and Vector2(c.x - player.position.x, c.z - player.position.z).length() < 0.72:
		door_notice_text = "Step out of the doorway first"
		door_notice_timer = 2.0
		return
	near_door.open = not near_door.open
	var old_tw = near_door.get("tween")
	if old_tw is Tween and old_tw.is_valid():
		old_tw.kill()
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(near_door.node, "rotation:y", deg_to_rad(-95.0) if near_door.open else 0.0, 0.58)
	near_door["tween"] = tw


func _point_in_hud(pos: Vector2) -> bool:
	if gear_btn.get_global_rect().grow(10).has_point(pos):
		return true
	if jump_btn.get_global_rect().grow(10).has_point(pos):
		return true
	if door_btn.get_global_rect().grow(10).has_point(pos):
		return true
	return false


func _reset_joystick_visual() -> void:
	joy_base.modulate = Color(1, 1, 1, 0.72)
	joy_knob.modulate = Color(1, 1, 1, 0.85)
	_anchor_rect(joy_base, 0.0, 1.0, 40, -184, 144, 144)
	_anchor_rect(joy_knob, 0.0, 1.0, 40 + 40, -184 + 40, 64, 64)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			_jump()
		elif event.keycode == KEY_E:
			_toggle_door()
		elif event.keycode == KEY_ESCAPE:
			_open_menu(not menu_overlay.visible)
		return

	if menu_overlay.visible:
		return

	if event is InputEventScreenTouch:
		if not event.pressed:
			if event.index == move_id:
				move_id = -1
				stick = Vector2.ZERO
				_reset_joystick_visual()
			if event.index == look_id:
				look_id = -1
		elif _point_in_hud(event.position):
			return
		elif event.position.x < get_viewport().get_visible_rect().size.x * 0.45:
			move_id = event.index
			move_from = event.position
			joy_base.modulate = Color(1, 1, 1, 0.95)
			joy_knob.modulate = Color(1, 1, 1, 1.0)
			joy_base.anchor_left = 0; joy_base.anchor_right = 0; joy_base.anchor_top = 0; joy_base.anchor_bottom = 0
			joy_knob.anchor_left = 0; joy_knob.anchor_right = 0; joy_knob.anchor_top = 0; joy_knob.anchor_bottom = 0
			joy_base.position = move_from - Vector2(72, 72)
			joy_knob.position = move_from - Vector2(32, 32)
		else:
			look_id = event.index
	elif event is InputEventScreenDrag:
		if event.index == move_id:
			var delta_v: Vector2 = event.position - move_from
			var clamped: Vector2 = delta_v.limit_length(68.0)
			stick = clamped / 68.0
			joy_knob.position = move_from + clamped - Vector2(32, 32)
		elif event.index == look_id:
			yaw -= event.relative.x * 0.0052
			pitch = clampf(pitch - event.relative.y * 0.0052, -1.32, 1.32)


func _physics_process(delta: float) -> void:
	if menu_overlay.visible:
		return
	var dir := stick
	dir.x += float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	dir.y += float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	dir = dir.limit_length(1.0)
	var v := Basis(Vector3.UP, yaw) * Vector3(dir.x, 0, dir.y) * SPEED
	player.velocity.x = v.x
	player.velocity.z = v.z
	if not player.is_on_floor():
		player.velocity.y -= GRAVITY * delta
	player.move_and_slide()
	player.rotation.y = yaw
	cam.rotation.x = pitch


func _process(delta: float) -> void:
	elapsed += delta

	# Live FPS Counter
	fps_accum += delta
	fps_frames += 1
	if fps_accum >= 0.45:
		var fps := int(round(float(fps_frames) / fps_accum))
		fps_label.text = "%d FPS" % fps
		if fps >= 50:
			fps_label.add_theme_color_override("font_color", Color(0.55, 0.96, 0.62))
		elif fps >= 32:
			fps_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.40))
		else:
			fps_label.add_theme_color_override("font_color", Color(1.0, 0.50, 0.42))
		fps_accum = 0.0
		fps_frames = 0

	# Breathing alpine wind gusts driving trees, shrubs & grass together
	if opt_wind:
		var gust := 1.0 + sin(elapsed * 0.42) * 0.30 + sin(elapsed * 1.15) * 0.12
		grass_shader_mat.set_shader_parameter("wind_strength", 0.09 * gust)
		pine_foliage_mat.set_shader_parameter("wind_amp", 0.10 * gust)
		oak_foliage_mat.set_shader_parameter("wind_amp", 0.13 * gust)
		shrub_foliage_mat.set_shader_parameter("wind_amp", 0.12 * gust)

	# Animate soaring mountain ravens/hawks
	for b in birds:
		var b_speed: float = b.speed
		var b_phase: float = b.phase
		var b_height: float = b.height
		var b_flap: float = b.flap
		var rad: float = b.radius
		var ang: float = elapsed * b_speed + b_phase
		var pos := Vector3(cos(ang) * rad, b_height + sin(elapsed * 0.8 + b_phase) * 1.6, sin(ang) * rad - 5.0)
		var next_ang: float = ang + (0.08 if b_speed > 0.0 else -0.08)
		var next_pos := Vector3(cos(next_ang) * rad, pos.y, sin(next_ang) * rad - 5.0)
		var bn: Node3D = b.node
		bn.position = pos
		bn.look_at(next_pos, Vector3.UP)
		var glide: float = smoothstep(-0.15, 0.45, sin(elapsed * 0.55 + b_phase))
		var flap: float = sin(elapsed * b_flap + b_phase) * 0.55 * glide
		(b.lw as Node3D).rotation.z = flap
		(b.rw as Node3D).rotation.z = -flap

	# Organic warm cabin lantern flicker
	if quality >= 1:
		for i in lamps.size():
			var fl := 1.0 + sin(elapsed * 7.3 + i * 2.1) * 0.05 + sin(elapsed * 13.7 + i * 4.3) * 0.03
			lamps[i].light_energy = lamp_bases[i] * fl

	# Detect nearest cabin door
	near_door = {}
	var best_d := 999.0
	for d in doors:
		var c: Vector3 = d.center
		var dist := Vector2(player.position.x - c.x, player.position.z - c.z).length()
		if dist < 2.85 and absf(player.position.y - c.y) < 2.3 and dist < best_d:
			best_d = dist
			near_door = d

	# Update Door button state only when it changes (avoids per-frame texture swaps)
	var new_state := -1 if near_door.is_empty() else (1 if near_door.open else 0)
	if new_state != last_door_state:
		last_door_state = new_state
		if new_state == -1:
			door_btn.texture_normal = tex_door_closed
			door_btn.modulate = Color(0.95, 0.92, 0.88, 0.56)
			door_btn_label.text = "DOOR"
			door_btn_ring.visible = false
		elif new_state == 0:
			door_btn.texture_normal = tex_door_closed
			door_btn.modulate = Color(1.0, 1.0, 1.0, 1.0)
			door_btn_label.text = "OPEN"
			door_btn_ring.visible = true
		else:
			door_btn.texture_normal = tex_door_open
			door_btn.modulate = Color(1.0, 1.0, 1.0, 1.0)
			door_btn_label.text = "CLOSE"
			door_btn_ring.visible = true

	if new_state != -1:
		var pulse := 1.0 + sin(elapsed * 5.0) * 0.05
		door_btn_ring.scale = Vector2(pulse, pulse)

	if door_notice_timer > 0.0:
		door_notice_timer -= delta
		door_prompt_panel.visible = true
		door_prompt_label.text = door_notice_text
	elif not near_door.is_empty():
		door_prompt_panel.visible = true
		var verb: String = "Close" if near_door.open else "Open"
		door_prompt_label.text = "%s %s  •  Tap DOOR" % [verb, near_door.name]
	else:
		door_prompt_panel.visible = false

	# Spin & float golden keys
	for i in keys.size():
		var k := keys[i]
		if not k.visible:
			continue
		k.rotate_y(delta * 2.2)
		k.position.y = key_base_y[i] + sin(elapsed * 2.6 + i * 1.9) * 0.09
		if (player.position + Vector3.UP).distance_to(k.position) < 1.05:
			k.visible = false
			got += 1
			key_label.text = "%d / 3" % got if got < 3 else "3 / 3  ★"
			if got == 3:
				door_notice_text = "You found all 3 golden keys!"
				door_notice_timer = 5.0
