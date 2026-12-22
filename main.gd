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
var dust_motes: CPUParticles3D
var grass: MultiMeshInstance3D
var pine_foliage_mm: MultiMeshInstance3D
var pine_trunk_mm: MultiMeshInstance3D
var oak_foliage_mm: MultiMeshInstance3D
var oak_trunk_mm: MultiMeshInstance3D
var lamps: Array[OmniLight3D] = []
var lamp_bases: Array[float] = []
var doors: Array = []
var keys: Array[Node3D] = []
var key_base_y: Array[float] = []

# --- Materials & Shaders ---
var wood_mats: Array[StandardMaterial3D] = []
var stone_mats: Array[StandardMaterial3D] = []
var glass_mats: Array[StandardMaterial3D] = []
var grass_shader_mat: ShaderMaterial
var pine_foliage_mat: ShaderMaterial
var oak_foliage_mat: ShaderMaterial
var ground_mat: ShaderMaterial

# --- Textures (Generated Assets) ---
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

# --- Gameplay & Input State ---
var got := 0
var near_door: Dictionary = {}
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
var joy_home := Vector2.ZERO
var menu_overlay: ColorRect
var menu: PanelContainer
var preset_btns: Array[Button] = []
var toggle_shadows: CheckButton
var toggle_bloom: CheckButton
var toggle_reflections: CheckButton
var toggle_wind: CheckButton
var toggle_fps60: CheckButton

# --- Graphics Settings (Default: High/RTX-tuned for smooth 60 FPS) ---
var quality := 3 # 0=Low, 1=Mid, 2=High, 3=RTX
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


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		quality = clampi(int(cfg.get_value("video", "quality", 3)), 0, 3)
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


# --- Shaders (Godot 4.8 Mobile-friendly, fast 60 FPS) ---

func _make_ground_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_depth = 0.85;
uniform float uv_scale = 0.22;

varying vec3 wpos;

float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a, ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz * uv_scale;
	vec3 col = texture(albedo_tex, uv).rgb;
	vec3 col_macro = texture(albedo_tex, wpos.xz * 0.045).rgb;
	col = mix(col, col_macro * vec3(1.06, 1.02, 0.90), 0.32);

	// Soft winding dirt footpath leading from spawn toward the front porch stairs
	float wiggle = sin(wpos.z * 0.45) * 0.45;
	vec2 p = vec2(wpos.x + wiggle * 0.4, wpos.z);
	float d_path = seg_dist(p, vec2(2.3, 12.0), vec2(2.2, 2.2));
	float d_porch = length(vec2((wpos.x - 0.5) * 0.65, wpos.z + 4.5));
	float path_mask = smoothstep(2.1, 0.65, d_path) * smoothstep(-0.5, 2.2, wpos.z);
	float clearing = smoothstep(10.5, 3.8, d_porch);
	vec3 dirt_col = vec3(0.32, 0.23, 0.14) * (0.85 + 0.3 * col_macro.r);

	col = mix(col, mix(col, dirt_col, 0.55), clearing * 0.45);
	col = mix(col, dirt_col * 1.12, path_mask * 0.85);

	ALBEDO = col;
	ROUGHNESS = mix(0.86, 0.72, path_mask * 0.6);
	SPECULAR = mix(0.38, 0.48, path_mask * 0.5);
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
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

uniform vec3 base_color : source_color = vec3(0.11, 0.15, 0.05);
uniform vec3 tip_color : source_color = vec3(0.52, 0.46, 0.18);
uniform vec3 sun_dir = vec3(-0.58, 0.38, 0.72);
uniform float wind_strength = 0.12;

varying float h_fac;
varying float inst_var;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	h_fac = clamp(1.0 - UV.y, 0.0, 1.0);
	inst_var = fract(sin(dot(wp.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float sway = sin(TIME * 1.9 + wp.x * 0.45 + wp.z * 0.35 + inst_var * 6.283) * wind_strength;
	float gust = sin(TIME * 0.7 + wp.x * 0.14) * wind_strength * 0.6;
	VERTEX.x += (sway + gust) * h_fac * h_fac;
	VERTEX.z += sway * 0.45 * h_fac * h_fac;
}

void fragment() {
	vec3 c = mix(base_color, tip_color * (0.85 + 0.3 * inst_var), pow(h_fac, 1.15));
	ALBEDO = c;
	ROUGHNESS = 0.68;
	SPECULAR = 0.35;
	// Subtle golden-hour backlit translucency
	float sss = pow(max(dot(-VIEW, normalize(sun_dir)), 0.0), 3.0) * h_fac * 0.42;
	BACKLIGHT = tip_color * (0.35 + sss);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	return sm


func _make_foliage_material(tex: Texture2D, tint: Color, sss_color: Color, wind: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint_color : source_color = vec3(1.0);
uniform vec3 sss_tint : source_color = vec3(0.45, 0.48, 0.16);
uniform vec3 sun_dir = vec3(-0.58, 0.38, 0.72);
uniform float wind_amp = 0.09;
uniform float alpha_cut = 0.42;

varying float inst_hue;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	inst_hue = fract(sin(dot(wp.xz, vec2(37.17, 91.53))) * 15731.3);
	float tip = clamp(1.0 - UV.y, 0.0, 1.0);
	float sway = sin(TIME * 1.35 + wp.x * 0.32 + wp.z * 0.28 + inst_hue * 6.283 + VERTEX.y * 0.35);
	float gust = sin(TIME * 0.55 + wp.x * 0.1 + wp.z * 0.12) * 0.5;
	VERTEX.x += (sway + gust) * wind_amp * tip * (0.45 + 0.55 * clamp(VERTEX.y / 8.0, 0.0, 1.0));
	VERTEX.z += sway * 0.65 * wind_amp * tip;
}

void fragment() {
	vec4 tx = texture(leaf_tex, UV);
	ALPHA = tx.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	float warm = mix(0.88, 1.14, inst_hue);
	vec3 col = tx.rgb * tint_color * vec3(warm, mix(0.92, 1.08, inst_hue), mix(0.94, 0.88, inst_hue));
	ALBEDO = col;
	ROUGHNESS = 0.62;
	SPECULAR = 0.32;
	float back = pow(max(dot(-VIEW, normalize(sun_dir)), 0.0), 2.5);
	BACKLIGHT = sss_tint * (0.28 + back * 0.55) * tx.g;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("leaf_tex", tex)
	sm.set_shader_parameter("tint_color", tint)
	sm.set_shader_parameter("sss_tint", sss_color)
	sm.set_shader_parameter("wind_amp", wind)
	return sm


# --- Procedural Realistic Geometry Builders ---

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
			# Subtle root flare flutes at base
			var flute := 1.0
			if i == 0:
				flute = 1.0 + 0.16 * sin(a * 4.0)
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
			# Triangle 1
			st.set_normal(r0[1][j]); st.set_uv(Vector2(u0, v0)); st.add_vertex(r0[0][j])
			st.set_normal(r1[1][j]); st.set_uv(Vector2(u0, v1)); st.add_vertex(r1[0][j])
			st.set_normal(r1[1][j + 1]); st.set_uv(Vector2(u1, v1)); st.add_vertex(r1[0][j + 1])
			# Triangle 2
			st.set_normal(r0[1][j]); st.set_uv(Vector2(u0, v0)); st.add_vertex(r0[0][j])
			st.set_normal(r1[1][j + 1]); st.set_uv(Vector2(u1, v1)); st.add_vertex(r1[0][j + 1])
			st.set_normal(r0[1][j + 1]); st.set_uv(Vector2(u1, v0)); st.add_vertex(r0[0][j + 1])


func _add_curved_card(st: SurfaceTool, xf: Transform3D, width: float, length: float, arch: float, v_fold: float) -> void:
	# 2x2 grid card gently arched lengthwise and V-folded crosswise so it never looks flat!
	var us := [0.0, 0.5, 1.0]
	var vs := [0.0, 0.5, 1.0] # v=0 tip (UV.y=0), v=1 base stem (UV.y=1)
	var grid: Array = []
	var ngrid: Array = []
	for iy in 3:
		var row: Array[Vector3] = []
		var nrow: Array[Vector3] = []
		var t_len: float = 1.0 - vs[iy] # 0 at base, 1 at tip
		var droop_y := -arch * (t_len * t_len)
		for ix in 3:
			var side := (us[ix] - 0.5) * 2.0 # -1..1
			var lx := side * width * 0.5
			var lz := t_len * length
			var ly := droop_y + absf(side) * v_fold
			row.append(xf * Vector3(lx, ly, lz))
			var n_local := Vector3(-side * 0.28, 0.92, -0.22 * t_len).normalized()
			nrow.append((xf.basis * n_local).normalized())
		grid.append(row)
		ngrid.append(nrow)
	for iy in 2:
		for ix in 2:
			var p00: Vector3 = grid[iy][ix]
			var p10: Vector3 = grid[iy][ix + 1]
			var p01: Vector3 = grid[iy + 1][ix]
			var p11: Vector3 = grid[iy + 1][ix + 1]
			var n00: Vector3 = ngrid[iy][ix]
			var n10: Vector3 = ngrid[iy][ix + 1]
			var n01: Vector3 = ngrid[iy + 1][ix]
			var n11: Vector3 = ngrid[iy + 1][ix + 1]
			var uv00 := Vector2(us[ix], vs[iy])
			var uv10 := Vector2(us[ix + 1], vs[iy])
			var uv01 := Vector2(us[ix], vs[iy + 1])
			var uv11 := Vector2(us[ix + 1], vs[iy + 1])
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
	var trunk_pts: Array[Vector3] = [
		Vector3(0.0, -0.25, 0.0),
		Vector3(0.03, 1.8, 0.02),
		Vector3(-0.04, 4.2, -0.02),
		Vector3(0.05, 6.8, 0.04),
		Vector3(0.0, 9.2, 0.0),
		Vector3(0.0, 10.6, 0.0),
	]
	var trunk_r: Array[float] = [0.38, 0.27, 0.21, 0.14, 0.075, 0.035]
	_add_tube(st_trunk, trunk_pts, trunk_r, 8, 4.5)

	# Add 4 lower weathered branch stubs for silhouette realism
	for i in 4:
		var a := rng.randf() * TAU
		var by := rng.randf_range(1.9, 3.6)
		var dir := Vector3(cos(a), -0.18, sin(a))
		var b_pts: Array[Vector3] = [
			Vector3(0, by, 0),
			Vector3(0, by, 0) + dir * 0.65,
			Vector3(0, by, 0) + dir * 1.25 + Vector3(0, 0.12, 0),
		]
		_add_tube(st_trunk, b_pts, [0.06, 0.035, 0.015], 5, 1.2)

	var st_leaf := SurfaceTool.new()
	st_leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 7 tiered drooping whorls of arched photorealistic spruce boughs
	var tiers := [
		{"y": 2.4, "n": 6, "w": 2.35, "l": 2.95, "pitch": 0.42, "arch": 0.85},
		{"y": 3.7, "n": 6, "w": 2.20, "l": 2.65, "pitch": 0.36, "arch": 0.72},
		{"y": 5.0, "n": 5, "w": 1.98, "l": 2.30, "pitch": 0.28, "arch": 0.60},
		{"y": 6.2, "n": 5, "w": 1.72, "l": 1.95, "pitch": 0.18, "arch": 0.46},
		{"y": 7.4, "n": 4, "w": 1.44, "l": 1.60, "pitch": 0.06, "arch": 0.34},
		{"y": 8.5, "n": 4, "w": 1.12, "l": 1.25, "pitch": -0.12, "arch": 0.22},
		{"y": 9.4, "n": 3, "w": 0.84, "l": 1.05, "pitch": -0.35, "arch": 0.12},
	]
	for ti in tiers.size():
		var t: Dictionary = tiers[ti]
		var n_b: int = t.n
		var base_a := ti * 0.67
		for bi in n_b:
			var a := base_a + TAU * float(bi) / float(n_b) + rng.randf_range(-0.18, 0.18)
			var y: float = t.y + rng.randf_range(-0.22, 0.22)
			var basis := Basis(Vector3.UP, a)
			basis = basis * Basis(Vector3.RIGHT, t.pitch + rng.randf_range(-0.10, 0.10))
			basis = basis * Basis(Vector3.FORWARD, rng.randf_range(-0.14, 0.14))
			var xf := Transform3D(basis, Vector3(0.0, y, 0.0))
			_add_curved_card(st_leaf, xf, t.w * rng.randf_range(0.88, 1.14), t.l * rng.randf_range(0.88, 1.12), t.arch, 0.22)
	# Upright crown spire (3 crossed vertical sprays)
	for ci in 3:
		var cb := Basis(Vector3.UP, TAU * float(ci) / 3.0) * Basis(Vector3.RIGHT, -1.42)
		_add_curved_card(st_leaf, Transform3D(cb, Vector3(0.0, 9.5, 0.0)), 1.05, 1.85, 0.08, 0.12)

	st_trunk.generate_tangents()
	return [st_trunk.commit(), st_leaf.commit()]


func _build_oak_meshes() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 202
	var st_trunk := SurfaceTool.new()
	st_trunk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk_pts: Array[Vector3] = [
		Vector3(0.0, -0.25, 0.0),
		Vector3(0.05, 1.2, 0.03),
		Vector3(-0.04, 2.5, -0.05),
		Vector3(0.02, 3.6, 0.04),
	]
	_add_tube(st_trunk, trunk_pts, [0.42, 0.30, 0.24, 0.16], 8, 2.5)

	var st_leaf := SurfaceTool.new()
	st_leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 4 diverging main limbs with lush airy broadleaf canopy clusters
	var limb_dirs := [
		Vector3(0.75, 0.85, 0.28).normalized(),
		Vector3(-0.72, 0.90, 0.35).normalized(),
		Vector3(0.18, 0.88, -0.78).normalized(),
		Vector3(-0.15, 0.95, 0.72).normalized(),
	]
	var anchor_pts: Array[Vector3] = [Vector3(0.0, 5.4, 0.0)]
	for li in limb_dirs.size():
		var d: Vector3 = limb_dirs[li]
		var start := Vector3(0.0, 2.6 + li * 0.22, 0.0)
		var mid := start + d * 1.45 + Vector3(0, 0.15, 0)
		var tip := start + d * 2.85 + Vector3(0, 0.2, 0)
		_add_tube(st_trunk, [start, mid, tip], [0.15, 0.095, 0.045], 6, 1.6)
		anchor_pts.append(tip)
		anchor_pts.append(mid + Vector3(0, 0.6, 0))

	# Cluster curved leaf cards organically around limb tips + crown
	for ap in anchor_pts:
		var count := 3
		for ci in count:
			var yaw_a := rng.randf() * TAU
			var pitch_a := rng.randf_range(-0.75, 0.35)
			var roll_a := rng.randf_range(-0.35, 0.35)
			var offset := Vector3(rng.randf_range(-0.45, 0.45), rng.randf_range(-0.25, 0.5), rng.randf_range(-0.45, 0.45))
			var b := Basis(Vector3.UP, yaw_a) * Basis(Vector3.RIGHT, pitch_a) * Basis(Vector3.FORWARD, roll_a)
			var cw := rng.randf_range(2.15, 2.85)
			var cl := rng.randf_range(2.10, 2.80)
			_add_curved_card(st_leaf, Transform3D(b, ap + offset), cw, cl, 0.28, 0.24)

	st_trunk.generate_tangents()
	return [st_trunk.commit(), st_leaf.commit()]


func _build_grass_blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Crossed tuft of 3 gracefully tapered curved blades (looks much fuller at low count!)
	for i in 3:
		var a := TAU * float(i) / 3.0
		var b := Basis(Vector3.UP, a)
		var lean := 0.07
		var p0l := b * Vector3(-0.045, 0.0, 0.0)
		var p0r := b * Vector3(0.045, 0.0, 0.0)
		var p1l := b * Vector3(-0.030, 0.20, lean * 0.4)
		var p1r := b * Vector3(0.030, 0.20, lean * 0.4)
		var p2 := b * Vector3(0.0, 0.42, lean * 1.5)
		var n := b * Vector3(0.0, 0.35, 0.93).normalized()
		st.set_normal(n); st.set_uv(Vector2(0, 1)); st.add_vertex(p0l)
		st.set_normal(n); st.set_uv(Vector2(1, 1)); st.add_vertex(p0r)
		st.set_normal(n); st.set_uv(Vector2(1, 0.5)); st.add_vertex(p1r)
		st.set_normal(n); st.set_uv(Vector2(0, 1)); st.add_vertex(p0l)
		st.set_normal(n); st.set_uv(Vector2(1, 0.5)); st.add_vertex(p1r)
		st.set_normal(n); st.set_uv(Vector2(0, 0.5)); st.add_vertex(p1l)
		st.set_normal(n); st.set_uv(Vector2(0, 0.5)); st.add_vertex(p1l)
		st.set_normal(n); st.set_uv(Vector2(1, 0.5)); st.add_vertex(p1r)
		st.set_normal(n); st.set_uv(Vector2(0.5, 0)); st.add_vertex(p2)
	return st.commit()


func _build_mountain_ring() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 64
	var inner_r := 68.0
	var outer_r := 125.0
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
			var ridge := (n1 * 0.52 + n2 * 0.30 + n3 * 0.18)
			var h := 0.0
			if ir == 0:
				h = -1.5
			elif ir == 1:
				h = 5.5 + ridge * 9.0
			elif ir == 2:
				h = 14.0 + ridge * 24.0
			else:
				h = 2.0 + ridge * 8.0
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
	mat.roughness = 0.96
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _ridge_col(h: float) -> Color:
	var t := clampf((h + 1.0) / 34.0, 0.0, 1.0)
	return Color(0.14, 0.16, 0.14).lerp(Color(0.32, 0.28, 0.30), clampf(t * 1.4, 0.0, 1.0)).lerp(Color(0.62, 0.56, 0.54), maxf(0.0, t - 0.68) * 2.2)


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
		if absf(p.x) < keep_clear_pad and p.z > -18.0 and p.z < 6.5:
			continue
		# Keep spawn walking path clear
		if absf(p.x - 2.3) < 2.2 and p.z > 1.5 and p.z < 12.5:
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


func _build_world() -> void:
	# --- Golden-Hour Atmospheric Sky (RTX-like sunset glow) ---
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.30, 0.56)
	sky_mat.sky_horizon_color = Color(1.0, 0.65, 0.36)
	sky_mat.sky_curve = 0.14
	sky_mat.sky_energy_multiplier = 1.15
	sky_mat.ground_horizon_color = Color(0.68, 0.46, 0.28)
	sky_mat.ground_bottom_color = Color(0.12, 0.10, 0.08)
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.09
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_energy = 0.72
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.03
	env.tonemap_white = 5.5

	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_intensity = 0.58
	env.glow_strength = 0.90
	env.glow_bloom = 0.16
	env.glow_hdr_threshold = 0.92
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	env.fog_enabled = true
	env.fog_light_color = Color(0.90, 0.66, 0.42)
	env.fog_light_energy = 0.88
	env.fog_density = 0.0068
	env.fog_height = 1.5
	env.fog_height_density = 0.14
	env.fog_sun_scatter = 0.65
	env.fog_sky_affect = 0.18

	env.adjustment_enabled = true
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.08
	env.adjustment_brightness = 1.02

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# --- Key Sun Light (Golden Hour) ---
	sun.rotation_degrees = Vector3(-21, 42, 0)
	sun.light_color = Color(1.0, 0.78, 0.50)
	sun.light_energy = 2.05
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.35
	sun.shadow_blur = 1.15
	add_child(sun)

	# --- Fake RTGI Sky-Bounce Fill Light (cool shadow fill, zero shadow cost!) ---
	sky_fill.rotation_degrees = Vector3(-50, -138, 0)
	sky_fill.light_color = Color(0.45, 0.62, 0.92)
	sky_fill.light_energy = 0.34
	sky_fill.shadow_enabled = false
	add_child(sky_fill)

	# --- Warm Porch Ground-Bounce Fill (zero shadow cost!) ---
	porch_bounce.position = Vector3(1.5, 1.4, 2.2)
	porch_bounce.light_color = Color(1.0, 0.72, 0.42)
	porch_bounce.light_energy = 0.65
	porch_bounce.omni_range = 9.0
	porch_bounce.omni_attenuation = 1.4
	porch_bounce.shadow_enabled = false
	add_child(porch_bounce)

	# --- Dual Single-Shot Reflection Probes (RTX-like specular reflections at 0 ms/frame!) ---
	probe_ext.position = Vector3(0.0, 3.2, -5.5)
	probe_ext.size = Vector3(28.0, 14.0, 30.0)
	probe_ext.update_mode = ReflectionProbe.UPDATE_ONCE
	probe_ext.box_projection = true
	probe_ext.intensity = 1.15
	probe_ext.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	add_child(probe_ext)

	probe_int.position = Vector3(0.0, 2.3, -6.0)
	probe_int.size = Vector3(6.8, 5.0, 12.0)
	probe_int.update_mode = ReflectionProbe.UPDATE_ONCE
	probe_int.interior = true
	probe_int.box_projection = true
	probe_int.intensity = 1.05
	probe_int.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe_int.ambient_color = Color(0.32, 0.21, 0.12)
	probe_int.ambient_color_energy = 0.75
	add_child(probe_int)

	# --- Rich PBR Terrain with Dirt Footpath Shader ---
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

	# --- Wind-Animated Grass Tufts ---
	grass_shader_mat = _make_grass_material()
	var grass_xforms := _multi_transforms(4800, 3.2, 30.0, 0.75, 1.45, 77, 5.1)
	grass = _spawn_mm(_build_grass_blade_mesh(), grass_shader_mat, grass_xforms, false)

	# --- Photorealistic Multi-Species Forest (NO cone trees!) ---
	var bark_mat := StandardMaterial3D.new()
	bark_mat.albedo_texture = tex_bark_albedo
	bark_mat.normal_enabled = true
	bark_mat.normal_texture = tex_bark_normal
	bark_mat.normal_scale = 1.35
	bark_mat.roughness = 0.88

	pine_foliage_mat = _make_foliage_material(tex_pine_bough, Color(0.95, 1.0, 0.90), Color(0.38, 0.48, 0.18), 0.11)
	oak_foliage_mat = _make_foliage_material(tex_oak_leaf, Color(1.02, 0.98, 0.86), Color(0.68, 0.56, 0.18), 0.14)
	var sun_to_sky := sun.basis.z.normalized()
	grass_shader_mat.set_shader_parameter("sun_dir", sun_to_sky)
	pine_foliage_mat.set_shader_parameter("sun_dir", sun_to_sky)
	oak_foliage_mat.set_shader_parameter("sun_dir", sun_to_sky)

	var pine_pair := _build_pine_meshes()
	var pine_xforms := _multi_transforms(135, 11.5, 58.0, 0.78, 1.48, 303, 7.6)
	pine_trunk_mm = _spawn_mm(pine_pair[0], bark_mat, pine_xforms, true)
	pine_foliage_mm = _spawn_mm(pine_pair[1], pine_foliage_mat, pine_xforms, true)

	var oak_pair := _build_oak_meshes()
	var oak_xforms := _multi_transforms(48, 13.0, 52.0, 0.82, 1.32, 404, 8.8)
	oak_trunk_mm = _spawn_mm(oak_pair[0], bark_mat, oak_xforms, true)
	oak_foliage_mm = _spawn_mm(oak_pair[1], oak_foliage_mat, oak_xforms, true)

	# --- Scattered Forest Boulders ---
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.55
	rock_mesh.height = 0.75
	rock_mesh.radial_segments = 9
	rock_mesh.rings = 5
	var rock_mat := _mat(Color(0.36, 0.33, 0.30), 0.88)
	rock_mat.normal_enabled = true
	rock_mat.normal_texture = tex_stone_normal
	rock_mat.normal_scale = 1.2
	var rock_xforms := _multi_transforms(36, 6.5, 36.0, 0.55, 1.75, 505, 5.4)
	for i in rock_xforms.size():
		rock_xforms[i].origin.y = 0.08
	_spawn_mm(rock_mesh, rock_mat, rock_xforms, true)

	# --- Sculpted 360° Mountain Horizon Ring ---
	_build_mountain_ring()

	# --- Golden-Hour Drifting Dust Motes / Fireflies ---
	dust_motes = CPUParticles3D.new()
	dust_motes.position = Vector3(0.0, 2.2, -3.5)
	dust_motes.amount = 52
	dust_motes.lifetime = 6.5
	dust_motes.preprocess = 3.0
	dust_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust_motes.emission_box_extents = Vector3(13.0, 3.0, 14.0)
	dust_motes.gravity = Vector3(0.0, 0.04, 0.0)
	dust_motes.initial_velocity_min = 0.12
	dust_motes.initial_velocity_max = 0.38
	dust_motes.direction = Vector3(1.0, 0.25, 0.4)
	dust_motes.spread = 180.0
	dust_motes.scale_amount_min = 0.6
	dust_motes.scale_amount_max = 1.4
	var mote_mesh := SphereMesh.new()
	mote_mesh.radius = 0.024
	mote_mesh.height = 0.048
	mote_mesh.radial_segments = 6
	mote_mesh.rings = 3
	var mote_mat := StandardMaterial3D.new()
	mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote_mat.albedo_color = Color(1.0, 0.86, 0.52, 0.85)
	mote_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mote_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mote_mesh.material = mote_mat
	dust_motes.mesh = mote_mesh
	add_child(dust_motes)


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
			# real steps are replaced by smooth ramps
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
				m.metallic = 0.88
				m.roughness = 0.30
				m.metallic_specular = 0.65
			elif nm == "glass":
				m.roughness = 0.08
				m.metallic = 0.18
				m.metallic_specular = 0.85
				m.emission_enabled = true
				m.emission = Color(1.0, 0.64, 0.28)
				m.emission_energy_multiplier = 1.35
				glass_mats.append(m)
			elif nm == "lamp":
				m.roughness = 0.25
				m.emission_enabled = true
				m.emission = Color(1.0, 0.72, 0.32)
				m.emission_energy_multiplier = 4.2
				glass_mats.append(m)
			elif nm.begins_with("stone") or nm == "mortar":
				m.roughness = 0.84
				m.normal_texture = tex_stone_normal
				m.normal_scale = 1.05
				stone_mats.append(m)
			elif nm.begins_with("cloth"):
				m.roughness = 0.96
			elif nm.begins_with("shingle"):
				m.roughness = 0.86
				m.normal_texture = tex_wood_normal
				m.normal_scale = 0.85
				wood_mats.append(m)
			else:
				# Rich sunlit cabin wood, trim, siding, barrels, bark
				m.roughness = 0.66 if nm == "floor" else 0.74
				m.metallic_specular = 0.52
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

	# Smooth walking ramps: indoor stairs, rail guard, porch steps, annex steps
	_quad(Vector3(-1.95, 0.77, -8.86), Vector3(-0.45, 0.77, -8.86), Vector3(-0.45, 3.45, -5.19), Vector3(-1.95, 3.45, -5.19))
	_quad(Vector3(-0.45, 0.9, -8.3), Vector3(-0.45, 1.9, -8.3), Vector3(-0.45, 4.4, -5.25), Vector3(-0.45, 3.4, -5.25))
	_quad(Vector3(1.4, 0, 2.95), Vector3(3.0, 0, 2.95), Vector3(3.0, 0.77, 1.78), Vector3(1.4, 0.77, 1.78))
	_quad(Vector3(3.2, 0, -15), Vector3(3.2, 0, -13.9), Vector3(1.98, 0.77, -13.9), Vector3(1.98, 0.77, -15))

	# Warm flickering interior & porch lantern OmniLights
	for p in [Vector3(0.0, 2.6, -2.5), Vector3(0.0, 2.6, -8.0), Vector3(0.3, 2.4, -13.0)]:
		var l := OmniLight3D.new()
		l.position = p
		l.light_color = Color(1.0, 0.66, 0.32)
		l.light_energy = 1.65
		l.omni_range = 7.2
		l.omni_attenuation = 1.35
		add_child(l)
		lamps.append(l)
		lamp_bases.append(l.light_energy)

	# Polished metallic golden keys with soft hover + warm gleam
	var gold := _mat(Color(1.0, 0.80, 0.24), 0.16, 0.96)
	gold.emission_enabled = true
	gold.emission = Color(0.85, 0.56, 0.08)
	gold.emission_energy_multiplier = 0.85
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


# --- Custom Walnut & Brass HUD / Graphics UI ---

func _pill_style(bg_alpha := 0.78, border_alpha := 0.85, radius := 18) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.075, 0.05, bg_alpha)
	sb.border_color = Color(0.84, 0.65, 0.32, border_alpha)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0, 0, 0, 0.42)
	sb.shadow_size = 6
	return sb


func _btn_style(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = Color(0.56, 0.39, 0.15, 0.96)
		sb.border_color = Color(1.0, 0.85, 0.45, 1.0)
	else:
		sb.bg_color = Color(0.16, 0.11, 0.07, 0.92)
		sb.border_color = Color(0.68, 0.52, 0.28, 0.78)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 12
	sb.corner_radius_top_right = 12
	sb.corner_radius_bottom_left = 12
	sb.corner_radius_bottom_right = 12
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


func _make_badge_label(txt: String, font_sz := 16) -> Label:
	var l := Label.new()
	l.text = txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", Color(1.0, 0.92, 0.72))
	l.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.02, 0.95))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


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

	# --- Center Subtle Golden Reticle ---
	var ret := TextureRect.new()
	ret.texture = tex_reticle
	ret.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ret.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ret.modulate = Color(1, 1, 1, 0.72)
	ret.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(ret)
	_anchor_rect(ret, 0.5, 0.5, -10, -10, 20, 20)

	# --- Top-Left: Golden Key Counter Pill + Live FPS Badge ---
	var top_left := HBoxContainer.new()
	top_left.add_theme_constant_override("separation", 12)
	top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(top_left)
	_anchor_rect(top_left, 0.0, 0.0, 24, 20, 380, 60)

	var key_pill := PanelContainer.new()
	key_pill.add_theme_stylebox_override("panel", _pill_style(0.82, 0.90, 22))
	key_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_child(key_pill)
	var key_row := HBoxContainer.new()
	key_row.add_theme_constant_override("separation", 10)
	key_pill.add_child(key_row)
	var k_icon := TextureRect.new()
	k_icon.texture = tex_key
	k_icon.custom_minimum_size = Vector2(40, 40)
	k_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	k_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	key_row.add_child(k_icon)
	key_label = Label.new()
	key_label.text = "0 / 3"
	key_label.add_theme_font_size_override("font_size", 28)
	key_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.58))
	key_label.add_theme_color_override("font_outline_color", Color(0.10, 0.05, 0.02))
	key_label.add_theme_constant_override("outline_size", 4)
	key_row.add_child(key_label)

	var fps_pill := PanelContainer.new()
	fps_pill.add_theme_stylebox_override("panel", _pill_style(0.70, 0.65, 18))
	fps_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_child(fps_pill)
	fps_label = Label.new()
	fps_label.text = "60 FPS"
	fps_label.add_theme_font_size_override("font_size", 22)
	fps_label.add_theme_color_override("font_color", Color(0.55, 0.96, 0.62))
	fps_pill.add_child(fps_label)

	# --- Top-Right: ALWAYS VISIBLE Brass Settings / Graphics Button ---
	gear_btn = _make_icon_btn(tex_settings, 1.0, 0.0, -118, 18, 92)
	gear_btn.pressed.connect(func() -> void:
		_open_menu(not menu_overlay.visible))
	var gear_lbl := _make_badge_label("GRAPHICS", 14)
	ui_layer.add_child(gear_lbl)
	_anchor_rect(gear_lbl, 1.0, 0.0, -128, 110, 112, 24)

	# --- Bottom-Left: Visual Brass Virtual Joystick ---
	joy_base = TextureRect.new()
	joy_base.texture = tex_joy_base
	joy_base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	joy_base.modulate = Color(1, 1, 1, 0.42)
	joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(joy_base)
	_anchor_rect(joy_base, 0.0, 1.0, 36, -196, 156, 156)

	joy_knob = TextureRect.new()
	joy_knob.texture = tex_joy_knob
	joy_knob.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	joy_knob.modulate = Color(1, 1, 1, 0.52)
	joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(joy_knob)
	_anchor_rect(joy_knob, 0.0, 1.0, 36 + 44, -196 + 44, 68, 68)

	# --- Bottom-Right: ALWAYS VISIBLE Door Medallion + Jump Medallion ---
	door_btn_ring = Panel.new()
	var ring_sb := StyleBoxFlat.new()
	ring_sb.bg_color = Color(1.0, 0.78, 0.28, 0.0)
	ring_sb.border_color = Color(1.0, 0.84, 0.34, 0.95)
	ring_sb.border_width_left = 4
	ring_sb.border_width_right = 4
	ring_sb.border_width_top = 4
	ring_sb.border_width_bottom = 4
	ring_sb.corner_radius_top_left = 72
	ring_sb.corner_radius_top_right = 72
	ring_sb.corner_radius_bottom_left = 72
	ring_sb.corner_radius_bottom_right = 72
	door_btn_ring.add_theme_stylebox_override("panel", ring_sb)
	door_btn_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	door_btn_ring.pivot_offset = Vector2(70, 70)
	door_btn_ring.visible = false
	ui_layer.add_child(door_btn_ring)
	_anchor_rect(door_btn_ring, 1.0, 1.0, -328, -172, 140, 140)

	door_btn = _make_icon_btn(tex_door_closed, 1.0, 1.0, -320, -164, 124)
	door_btn.modulate = Color(1, 1, 1, 0.45)
	door_btn.pressed.connect(_toggle_door)
	door_btn_label = _make_badge_label("DOOR", 15)
	ui_layer.add_child(door_btn_label)
	_anchor_rect(door_btn_label, 1.0, 1.0, -320, -38, 124, 24)

	jump_btn = _make_icon_btn(tex_jump, 1.0, 1.0, -170, -176, 140)
	jump_btn.pressed.connect(_jump)
	var jump_lbl := _make_badge_label("JUMP", 15)
	ui_layer.add_child(jump_lbl)
	_anchor_rect(jump_lbl, 1.0, 1.0, -170, -36, 140, 24)

	# --- Contextual Door Prompt Pill (lower center) ---
	door_prompt_panel = PanelContainer.new()
	door_prompt_panel.add_theme_stylebox_override("panel", _pill_style(0.84, 0.95, 20))
	door_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	door_prompt_panel.visible = false
	ui_layer.add_child(door_prompt_panel)
	_anchor_rect(door_prompt_panel, 0.5, 1.0, -175, -96, 350, 48)
	door_prompt_label = Label.new()
	door_prompt_label.text = "Tap DOOR to Open"
	door_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	door_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	door_prompt_label.add_theme_font_size_override("font_size", 21)
	door_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.68))
	door_prompt_panel.add_child(door_prompt_label)

	# --- Polished Graphics Settings Modal (Walnut Wood + Brushed Brass) ---
	menu_overlay = ColorRect.new()
	menu_overlay.color = Color(0.03, 0.02, 0.01, 0.58)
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
	# Crisp brass outer frame wrapped around wood panel
	var frame := PanelContainer.new()
	var frame_sb := _pill_style(0.95, 1.0, 20)
	frame_sb.content_margin_left = 4
	frame_sb.content_margin_right = 4
	frame_sb.content_margin_top = 4
	frame_sb.content_margin_bottom = 4
	frame_sb.bg_color = Color(0.84, 0.65, 0.30, 0.95)
	frame.add_theme_stylebox_override("panel", frame_sb)
	menu_overlay.add_child(frame)
	frame.add_child(menu)
	menu.add_theme_stylebox_override("panel", panel_sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	vbox.custom_minimum_size = Vector2(560, 0)
	menu.add_child(vbox)

	var title := Label.new()
	title.text = "GRAPHICS SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.54))
	vbox.add_child(title)

	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 10)
	p_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(p_row)
	var names := ["Low", "Mid", "High", "RTX"]
	for i in 4:
		var pb := Button.new()
		pb.text = names[i]
		pb.custom_minimum_size = Vector2(126, 56)
		pb.add_theme_font_size_override("font_size", 22)
		pb.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
		pb.focus_mode = Control.FOCUS_NONE
		pb.pressed.connect(func() -> void:
			_apply_preset(i))
		p_row.add_child(pb)
		preset_btns.append(pb)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 10)
	vbox.add_child(grid)

	toggle_shadows = _make_toggle("Sun Shadows", opt_shadows, grid, func(v: bool) -> void: opt_shadows = v; _apply_settings(true))
	toggle_bloom = _make_toggle("Bloom & Sun Haze", opt_bloom, grid, func(v: bool) -> void: opt_bloom = v; _apply_settings(true))
	toggle_reflections = _make_toggle("Reflections", opt_reflections, grid, func(v: bool) -> void: opt_reflections = v; _apply_settings(true))
	toggle_wind = _make_toggle("Wind & Dust Motes", opt_wind, grid, func(v: bool) -> void: opt_wind = v; _apply_settings(true))
	toggle_fps60 = _make_toggle("Lock 60 FPS", opt_cap_60, grid, func(v: bool) -> void: opt_cap_60 = v; _apply_settings(true))

	var note := Label.new()
	note.text = "RTX mode uses baked sky probes & golden-hour shaders for 60 FPS."
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 15)
	note.add_theme_color_override("font_color", Color(0.86, 0.78, 0.62, 0.85))
	vbox.add_child(note)

	var done_btn := Button.new()
	done_btn.text = "DONE"
	done_btn.custom_minimum_size = Vector2(220, 56)
	done_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	done_btn.add_theme_font_size_override("font_size", 24)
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
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", Color(0.98, 0.90, 0.72))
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
		0: # Low
			opt_shadows = false; opt_bloom = false; opt_reflections = false; opt_wind = false
		1: # Mid
			opt_shadows = true; opt_bloom = false; opt_reflections = true; opt_wind = true
		2: # High
			opt_shadows = true; opt_bloom = true; opt_reflections = true; opt_wind = true
		3: # RTX Cinema (tuned for 60 FPS on modern Android!)
			opt_shadows = true; opt_bloom = true; opt_reflections = true; opt_wind = true
	_sync_menu_ui()
	_apply_settings(true)


func _sync_menu_ui() -> void:
	for i in preset_btns.size():
		var sb := _btn_style(i == quality)
		preset_btns[i].add_theme_stylebox_override("normal", sb)
		preset_btns[i].add_theme_stylebox_override("hover", _btn_style(true))
		preset_btns[i].add_theme_stylebox_override("pressed", _btn_style(true))
	if toggle_shadows: toggle_shadows.set_pressed_no_signal(opt_shadows)
	if toggle_bloom: toggle_bloom.set_pressed_no_signal(opt_bloom)
	if toggle_reflections: toggle_reflections.set_pressed_no_signal(opt_reflections)
	if toggle_wind: toggle_wind.set_pressed_no_signal(opt_wind)
	if toggle_fps60: toggle_fps60.set_pressed_no_signal(opt_cap_60)


func _apply_settings(save := true) -> void:
	var vp := get_viewport()
	vp.scaling_3d_scale = [0.62, 0.78, 0.90, 1.0][quality]
	# Keep MSAA off on Low/Mid for guaranteed 60 FPS; 2X on RTX only if phone handles it
	vp.msaa_3d = Viewport.MSAA_2X if quality == 3 else Viewport.MSAA_DISABLED
	Engine.max_fps = 60 if opt_cap_60 else 0

	sun.shadow_enabled = opt_shadows
	sun.directional_shadow_max_distance = [20.0, 28.0, 42.0, 56.0][quality]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality >= 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
	RenderingServer.directional_shadow_atlas_set_size(4096 if quality == 3 else 2048, true)

	sky_fill.visible = quality >= 1
	porch_bounce.visible = quality >= 1

	env.glow_enabled = opt_bloom
	env.fog_enabled = quality >= 1
	env.fog_sun_scatter = 0.65 if opt_bloom else 0.15
	env.adjustment_enabled = quality >= 1
	env.ambient_light_energy = 0.85 if not opt_reflections else 0.72

	probe_ext.visible = opt_reflections
	probe_int.visible = opt_reflections

	grass.multimesh.visible_instance_count = mini([600, 2000, 3400, 4800][quality], grass.multimesh.instance_count)
	dust_motes.visible = opt_wind and quality >= 1
	dust_motes.emitting = opt_wind and quality >= 1

	if grass_shader_mat:
		grass_shader_mat.set_shader_parameter("wind_strength", 0.13 if opt_wind else 0.0)
	if pine_foliage_mat:
		pine_foliage_mat.set_shader_parameter("wind_amp", 0.11 if opt_wind else 0.0)
	if oak_foliage_mat:
		oak_foliage_mat.set_shader_parameter("wind_amp", 0.14 if opt_wind else 0.0)

	for i in lamps.size():
		lamps[i].visible = quality >= 1
		lamps[i].shadow_enabled = false # keep 60 FPS steady on Mobile Vulkan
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
	joy_base.modulate = Color(1, 1, 1, 0.42)
	joy_knob.modulate = Color(1, 1, 1, 0.52)
	_anchor_rect(joy_base, 0.0, 1.0, 36, -196, 156, 156)
	_anchor_rect(joy_knob, 0.0, 1.0, 36 + 44, -196 + 44, 68, 68)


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
			# Let TextureButtons handle their own tap cleanly
			return
		elif event.position.x < get_viewport().get_visible_rect().size.x * 0.45:
			move_id = event.index
			move_from = event.position
			joy_base.modulate = Color(1, 1, 1, 0.88)
			joy_knob.modulate = Color(1, 1, 1, 0.98)
			joy_base.anchor_left = 0; joy_base.anchor_right = 0; joy_base.anchor_top = 0; joy_base.anchor_bottom = 0
			joy_knob.anchor_left = 0; joy_knob.anchor_right = 0; joy_knob.anchor_top = 0; joy_knob.anchor_bottom = 0
			joy_base.position = move_from - Vector2(78, 78)
			joy_knob.position = move_from - Vector2(34, 34)
		else:
			look_id = event.index
	elif event is InputEventScreenDrag:
		if event.index == move_id:
			var delta_v := (event.position - move_from)
			var clamped := delta_v.limit_length(74.0)
			stick = clamped / 74.0
			joy_knob.position = move_from + clamped - Vector2(34, 34)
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

	# Live FPS Counter (updated twice per second for crisp readability)
	fps_accum += delta
	fps_frames += 1
	if fps_accum >= 0.45:
		var fps := int(round(float(fps_frames) / fps_accum))
		fps_label.text = "%d FPS" % fps
		if fps >= 54:
			fps_label.add_theme_color_override("font_color", Color(0.55, 0.96, 0.62))
		elif fps >= 36:
			fps_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.40))
		else:
			fps_label.add_theme_color_override("font_color", Color(1.0, 0.50, 0.42))
		fps_accum = 0.0
		fps_frames = 0

	# Organic warm lantern flicker
	if quality >= 1:
		for i in lamps.size():
			var fl := 1.0 + sin(elapsed * 7.3 + i * 2.1) * 0.06 + sin(elapsed * 13.7 + i * 4.3) * 0.03
			lamps[i].light_energy = lamp_bases[i] * fl

	# Detect nearest cabin door (generous range so controls feel effortless!)
	near_door = {}
	var best_d := 999.0
	for d in doors:
		var c: Vector3 = d.center
		var dist := Vector2(player.position.x - c.x, player.position.z - c.z).length()
		if dist < 2.85 and absf(player.position.y - c.y) < 2.3 and dist < best_d:
			best_d = dist
			near_door = d

	# Always-visible Door button dynamically swaps icon + glows when in range!
	if not near_door.is_empty():
		var is_open: bool = near_door.open
		door_btn.texture_normal = tex_door_open if is_open else tex_door_closed
		door_btn.modulate = Color(1.0, 1.0, 1.0, 1.0)
		door_btn_label.text = "CLOSE" if is_open else "OPEN"
		door_btn_ring.visible = true
		var pulse := 1.0 + sin(elapsed * 5.0) * 0.055
		door_btn_ring.scale = Vector2(pulse, pulse)
	else:
		door_btn.texture_normal = tex_door_closed
		door_btn.modulate = Color(0.92, 0.88, 0.82, 0.46)
		door_btn_label.text = "DOOR"
		door_btn_ring.visible = false

	# Lower-center contextual prompt badge
	if door_notice_timer > 0.0:
		door_notice_timer -= delta
		door_prompt_panel.visible = true
		door_prompt_label.text = door_notice_text
	elif not near_door.is_empty():
		door_prompt_panel.visible = true
		var verb := "Close" if near_door.open else "Open"
		door_prompt_label.text = "%s %s  •  Tap DOOR" % [verb, near_door.name]
	else:
		door_prompt_panel.visible = false

	# Spin & float golden keys, check pickup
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
