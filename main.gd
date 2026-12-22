extends Node3D

const SPEED := 3.0
const JUMP := 4.2
const GRAVITY := 11.0
var player := CharacterBody3D.new()
var cam := Camera3D.new()
var sun := DirectionalLight3D.new()
var env := Environment.new()
var grass: MultiMeshInstance3D
var lamps: Array[OmniLight3D] = []
var doors: Array = []
var keys: Array[Node3D] = []
var wood_mats: Array[StandardMaterial3D] = []
var got := 0
var near_door: Dictionary = {}
var yaw := 0.0
var pitch := 0.0
var move_id := -1
var look_id := -1
var move_from := Vector2.ZERO
var stick := Vector2.ZERO
var info: Label
var jump_btn: Button
var door_btn: Button
var gear_btn: Button
var menu: PanelContainer
var quality := 1

func _ready() -> void:
	_build_world()
	_build_house()
	_build_player()
	_build_ui()
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		quality = cfg.get_value("video", "quality", 1)
	_apply_quality(quality)

func _mat(color: Color, rough := 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m

func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _cone(r: float, h: float, top := 0.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = top
	c.height = h
	c.radial_segments = 8
	c.rings = 1
	return c

func _multi(mesh: Mesh, mat: Material, count: int, r_min: float, r_max: float, y: float, seed_value: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in count:
		var p := Vector3.ZERO
		# keep the house and its porch clear
		while p == Vector3.ZERO or (absf(p.x) < 5.0 and p.z > -16.5 and p.z < 4.0):
			var a := rng.randf() * TAU
			var d := rng.randf_range(r_min, r_max)
			p = Vector3(cos(a) * d, y, sin(a) * d - 5.0)
		var s := rng.randf_range(0.7, 1.4)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), p * Vector3(1, s, 1)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	add_child(mi)
	return mi

func _noise_tex(a: Color, c: Color, freq: float) -> NoiseTexture2D:
	var t := NoiseTexture2D.new()
	t.seamless = true
	t.noise = FastNoiseLite.new()
	t.noise.frequency = freq
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, c)
	t.color_ramp = g
	return t

func _build_world() -> void:
	# golden-hour western look
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.36, 0.58)
	sky_mat.sky_horizon_color = Color(0.95, 0.66, 0.42)
	sky_mat.ground_horizon_color = Color(0.6, 0.45, 0.32)
	sky_mat.ground_bottom_color = Color(0.16, 0.12, 0.08)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_light_color = Color(0.82, 0.6, 0.43)
	env.fog_density = 0.011
	env.fog_sky_affect = 0.15
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.92
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun.rotation_degrees = Vector3(-24, 38, 0)
	sun.light_color = Color(1.0, 0.77, 0.52)
	sun.light_energy = 1.6
	add_child(sun)

	var plane := PlaneMesh.new()
	plane.size = Vector2(240, 240)
	var dirt := _mat(Color.WHITE, 1.0)
	dirt.albedo_texture = _noise_tex(Color(0.2, 0.16, 0.08), Color(0.4, 0.34, 0.17), 0.02)
	dirt.uv1_scale = Vector3(30, 30, 1)
	_mesh(plane, dirt, Vector3(0, -0.01, 0))
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(cs)
	add_child(floor_body)

	grass = _multi(_cone(0.04, 0.32), _mat(Color(0.5, 0.45, 0.2)), 6000, 3.0, 28.0, 0.15, 1)
	_multi(_cone(0.22, 3.0, 0.14), _mat(Color(0.2, 0.12, 0.07)), 220, 17.0, 60.0, 1.5, 2)
	_multi(_cone(1.5, 5.0), _mat(Color(0.09, 0.17, 0.1)), 220, 17.0, 60.0, 4.5, 2)
	for i in 14:
		var a := TAU * i / 14.0
		_mesh(_cone(32.0, 18.0 + (i * 7) % 13, 3.0), _mat(Color(0.27, 0.24, 0.27)), Vector3(cos(a) * 110, 7, sin(a) * 110))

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
	var bumps := _noise_tex(Color.BLACK, Color.WHITE, 0.08)
	bumps.as_normal_map = true
	bumps.bump_strength = 3.0
	for mi: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
		var part := String(mi.name)
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if m == null or m in wood_mats:
				continue
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.85
			m.normal_texture = bumps
			m.normal_scale = 0.5
			wood_mats.append(m)
			if m.resource_name in ["glass", "lamp"]:
				m.emission_enabled = true
				m.emission = Color(1.0, 0.6, 0.25)
				m.emission_energy_multiplier = 0.7
		if part.begins_with("Door_"):
			_body(_faces(mi, Transform3D.IDENTITY, part), mi)
			var center := mi.global_transform * mi.get_aabb().get_center()
			doors.append({"node": mi, "center": center, "open": false})
		elif not part.contains("Roof"):
			_body(_faces(mi, mi.global_transform, part), self)
	# indoor stairs, open side rail, porch steps, annex steps
	_quad(Vector3(-1.95, 0.77, -8.86), Vector3(-0.45, 0.77, -8.86), Vector3(-0.45, 3.45, -5.19), Vector3(-1.95, 3.45, -5.19))
	_quad(Vector3(-0.45, 0.9, -8.3), Vector3(-0.45, 1.9, -8.3), Vector3(-0.45, 4.4, -5.25), Vector3(-0.45, 3.4, -5.25))
	_quad(Vector3(1.4, 0, 2.95), Vector3(3.0, 0, 2.95), Vector3(3.0, 0.77, 1.78), Vector3(1.4, 0.77, 1.78))
	_quad(Vector3(3.2, 0, -15), Vector3(3.2, 0, -13.9), Vector3(1.98, 0.77, -13.9), Vector3(1.98, 0.77, -15))
	for p in [Vector3(0.0, 2.6, -2.5), Vector3(0.0, 2.6, -8.0), Vector3(0.3, 2.4, -13.0)]:
		var l := OmniLight3D.new()
		l.position = p
		l.light_color = Color(1.0, 0.65, 0.33)
		l.omni_range = 5.5
		add_child(l)
		lamps.append(l)
	var gold := _mat(Color(1.0, 0.76, 0.2), 0.25)
	gold.metallic = 0.8
	gold.emission_enabled = true
	gold.emission = Color(0.6, 0.4, 0.05)
	for p in [Vector3(4.4, 1.0, 3.2), Vector3(0.6, 1.75, -14.0), Vector3(0.9, 4.15, -2.8)]:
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
	player.position = Vector3(2.4, 0.1, 6.0)
	cam.position.y = 1.4
	cam.fov = 70
	cam.near = 0.08
	player.add_child(cam)
	add_child(player)

func _button(text: String, preset: int, offset: Vector2, size: Vector2, parent: Node) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 28)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	b.set_anchors_preset(preset)
	b.position += offset
	b.size = size
	return b

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	info = Label.new()
	info.text = "Find the 3 golden keys  -  0 / 3"
	info.add_theme_font_size_override("font_size", 30)
	info.position = Vector2(24, 20)
	ui.add_child(info)
	jump_btn = _button("JUMP", Control.PRESET_BOTTOM_RIGHT, Vector2(-200, -180), Vector2(160, 130), ui)
	door_btn = _button("DOOR", Control.PRESET_BOTTOM_RIGHT, Vector2(-390, -150), Vector2(160, 100), ui)
	gear_btn = _button("Settings", Control.PRESET_TOP_RIGHT, Vector2(-190, 20), Vector2(170, 70), ui)
	menu = PanelContainer.new()
	ui.add_child(menu)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	menu.add_child(box)
	var title := Label.new()
	title.text = "Graphics"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	for i in 4:
		var b := Button.new()
		b.text = ["Low", "Mid", "High", "Close"][i]
		b.custom_minimum_size = Vector2(320, 70)
		b.add_theme_font_size_override("font_size", 28)
		b.pressed.connect(func() -> void:
			if i < 3:
				_apply_quality(i)
			menu.hide())
		box.add_child(b)
	menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	menu.hide()

func _apply_quality(q: int) -> void:
	quality = q
	var vp := get_viewport()
	vp.scaling_3d_scale = [0.6, 0.8, 1.0][q]
	vp.msaa_3d = Viewport.MSAA_2X if q == 2 else Viewport.MSAA_DISABLED
	sun.shadow_enabled = q > 0
	sun.directional_shadow_max_distance = 45.0 if q == 2 else 22.0
	RenderingServer.directional_shadow_atlas_set_size(4096 if q == 2 else 2048, true)
	env.glow_enabled = q == 2
	env.adjustment_enabled = q > 0
	grass.multimesh.visible_instance_count = [0, 2000, 6000][q]
	for l in lamps:
		l.visible = q > 0
		l.shadow_enabled = q == 2
	for m in wood_mats:
		m.normal_enabled = q == 2
	var cfg := ConfigFile.new()
	cfg.set_value("video", "quality", q)
	cfg.save("user://settings.cfg")

func _jump() -> void:
	if player.is_on_floor():
		player.velocity.y = JUMP

func _toggle_door() -> void:
	if near_door.is_empty():
		return
	var c: Vector3 = near_door.center
	if near_door.open and Vector2(c.x - player.position.x, c.z - player.position.z).length() < 0.75:
		info.text = "Step out of the doorway first"
		return
	near_door.open = not near_door.open
	create_tween().tween_property(near_door.node, "rotation:y", deg_to_rad(-95) if near_door.open else 0.0, 0.6)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			_jump()
		elif event.keycode == KEY_E:
			_toggle_door()
		elif event.keycode == KEY_ESCAPE:
			menu.visible = not menu.visible
	if event is InputEventScreenTouch:
		if not event.pressed:
			if event.index == move_id:
				move_id = -1
				stick = Vector2.ZERO
			if event.index == look_id:
				look_id = -1
		elif menu.visible:
			return
		elif gear_btn.get_global_rect().has_point(event.position):
			menu.show.call_deferred()
			move_id = -1
			stick = Vector2.ZERO
		elif jump_btn.get_global_rect().has_point(event.position):
			_jump()
		elif door_btn.visible and door_btn.get_global_rect().has_point(event.position):
			_toggle_door()
		elif event.position.x < get_viewport().get_visible_rect().size.x * 0.45:
			move_id = event.index
			move_from = event.position
		else:
			look_id = event.index
	elif event is InputEventScreenDrag:
		if event.index == move_id:
			stick = ((event.position - move_from) / 90.0).limit_length(1.0)
		elif event.index == look_id:
			yaw -= event.relative.x * 0.005
			pitch = clampf(pitch - event.relative.y * 0.005, -1.3, 1.3)

func _physics_process(delta: float) -> void:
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
	near_door = {}
	for d in doors:
		if player.position.distance_to(Vector3(d.center.x, player.position.y, d.center.z)) < 1.8 and absf(player.position.y - 0.77) < 1.0:
			near_door = d
	door_btn.visible = not near_door.is_empty()
	for k in keys:
		k.rotate_y(delta * 2.0)
		if k.visible and (player.position + Vector3.UP).distance_to(k.position) < 0.9:
			k.visible = false
			got += 1
			info.text = "Keys  %d / 3" % got if got < 3 else "You found all 3 keys!"
