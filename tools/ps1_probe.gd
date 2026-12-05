extends Node
## PS1 rail probe — Node scene (not SceneTree) so get_viewport().get_texture()
## works, matching the proven tools/diag.gd capture path.
## Env: PS1_GLB, PS1_OUT, PS1_FRAMES (default 12)

const STYLE_SCRIPT: String = "res://tools/ps1_style.gd"

func _ready() -> void:
	var glb: String = OS.get_environment("PS1_GLB")
	var out: String = OS.get_environment("PS1_OUT")
	if glb.is_empty() or out.is_empty():
		print("PS1_PROBE: FAIL env PS1_GLB/PS1_OUT missing")
		get_tree().quit(1)
		return
	var packed: PackedScene = load(glb) as PackedScene
	if packed == null:
		print("PS1_PROBE: FAIL not a PackedScene")
		get_tree().quit(1)
		return
	var model: Node3D = packed.instantiate() as Node3D
	if model == null:
		print("PS1_PROBE: FAIL root not Node3D")
		get_tree().quit(1)
		return
	add_child(model)
	# Camera + light: the probe scene has none, so without these the viewport
	# renders only the clear color and the PS1 shader shows a dot grid on empty.
	var cam: Camera3D = Camera3D.new()
	cam.name = "PS1Cam"
	cam.global_position = Vector3(0.0, 0.6, 2.6)
	cam.far = 100.0
	add_child(cam)
	cam.look_at(Vector3(0.0, 0.4, 0.0), Vector3.UP)
	cam.current = true
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation = Vector3(deg_to_rad(-35.0), deg_to_rad(25.0), 0.0)
	add_child(light)
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.35, 0.4, 0.5)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.8)
	env.ambient_light_energy = 1.2
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var style_script: GDScript = load(STYLE_SCRIPT) as GDScript
	var style: Node = style_script.new()
	style.set("resolution", Vector2i(270, 480))
	style.set("levels", 8)
	add_child(style)
	var parts: Array[Node3D] = []
	for c in model.find_children("*", "Node3D", true, false):
		if c is Node3D:
			parts.append(c as Node3D)
	style.call("explode_parts", parts, 0.06)
	style.call("apply_pose", parts, 1, 12.0)
	var frames: int = 12
	if OS.get_environment("PS1_FRAMES") != "":
		frames = int(OS.get_environment("PS1_FRAMES"))
	for _i in range(frames):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img == null:
		print("PS1_PROBE: FAIL null image")
		get_tree().quit(1)
		return
	var err: int = img.save_png(out)
	print("PS1_PROBE: PASS parts=%d out=%s err=%d" % [parts.size(), out, err])
	get_tree().quit(0)
