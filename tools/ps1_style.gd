extends Node
class_name PS1Style
## Reusable PS1 style rail for any 3D scene. Add as a child of the scene root.
## No scene wiring, no autoload, no content decisions — technical rail only.

@export var resolution: Vector2i = Vector2i(270, 480)
@export var levels: int = 8
@export var dither_strength: float = 1.0
@export var enabled_at_start: bool = true

const SHADER_PATH: String = "res://shaders/ps1_style.gdshader"

var _layer: CanvasLayer = null
var _rect: ColorRect = null
var _mat: ShaderMaterial = null


func _ready() -> void:
	var sh: Shader = load(SHADER_PATH) as Shader
	if sh == null:
		push_warning("PS1Style: shader missing at " + SHADER_PATH)
		return
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("u_resolution", Vector2(resolution))
	_mat.set_shader_parameter("u_levels", levels)
	_mat.set_shader_parameter("u_dither", dither_strength)
	_layer = CanvasLayer.new()
	_layer.layer = 100
	_rect = ColorRect.new()
	_rect.material = _mat
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_rect)
	add_child(_layer)
	_layer.visible = enabled_at_start


func set_enabled(value: bool) -> void:
	if _layer != null:
		_layer.visible = value


## Step 5: explode named part nodes outward from the model center, keeping
## the original transforms for restore. Works with GLB part-node schemas that
## verify_glb_assets.py already enforces (required_nodes).
func explode_parts(parts: Array[Node3D], amount: float) -> void:
	if parts.is_empty():
		return
	var center: Vector3 = Vector3.ZERO
	for p in parts:
		center += p.position
	center /= float(parts.size())
	for p in parts:
		var dir: Vector3 = p.position - center
		if dir.length_squared() < 0.000001:
			dir = Vector3.UP
		p.position = p.position + dir.normalized() * amount


## Step 6: cheap pose variation by rotating named parts around their own
## origin — no skeleton, no re-export, deterministic per part index.
func apply_pose(parts: Array[Node3D], pose_index: int, spread_deg: float) -> void:
	for i in range(parts.size()):
		var angle: float = deg_to_rad(spread_deg * float(((pose_index + i) % 3) - 1))
		parts[i].rotation.y = angle
