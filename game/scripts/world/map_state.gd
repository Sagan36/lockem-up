extends Node2D

# Cutaway prison renderer using the server's movement grid as its floor plan.

const PAAssets := preload("res://scripts/world/pa_assets.gd")
const WaterShader := preload("res://shaders/water_ocean.gdshader")
const RayLightShader := preload("res://shaders/ray_light.gdshader")
const MAP_PATH := "res://maps/cell_block.json"
const Art := preload("res://scripts/world/inmate_art.gd")
const Details := preload("res://scripts/world/wing_details.gd")
var furnishings := {}
var power_pos: Array
var pier_origin := Vector2.ZERO
const TILE := 48.0
const INK := Color("201813")

var assets := PAAssets.new()
var flow: Dictionary
var map_version: int
var layout: Array
var sectors: Dictionary
var points: Dictionary
var raw_doors: Dictionary = {}
var door_defs := {}
var door_nodes := {}
var inmate_grilles: Array[Node2D] = []
var door_cells := {}
var sight_grid := PackedByteArray()
var panel_sprite: Sprite2D
var previous_doors: Array = []
var previous_panel := ""

var map_w := 0
var map_h := 0
var floor_sectors := {}
var world_tint: CanvasModulate
var ocean_backdrop: ColorRect
var ocean_mat: ShaderMaterial
var floor_layer: Node2D
var static_shadow_layer: Node2D
var shadow_layer: Node2D
var wall_layer: Node2D
var cone_layer: Node2D
var entities_layer: Node2D
var ray_light_layer: Node2D
var dynamic_light_layer: Node2D
var overlay_layer: Node2D
var speech_layer: Node2D
var unshaded := CanvasItemMaterial.new()
var ray_light_mat: ShaderMaterial
var dynamic_light_mat: ShaderMaterial
var dynamic_state := {}
var light_sources: Array = []
var light_cache_dirty := true
var last_light_phase := ""
var last_light_blackout := false
var shadow_vec := Vector2(10.0, 12.0)
var shadow_alpha := 0.28

var player_nodes := {}
var guard_nodes := {}
var npc_nodes := {}
var speech_bubbles := {}
var camera_nodes := {}
var ceiling_lights: Array[CanvasItem] = []
var item_nodes := {}
var distractor_nodes := {}
var activity_labels := {}
var power_label: Label
var tunnel_entry_node: Node2D
var tunnel_exit_node: Node2D
var boat_sprite: Sprite2D
var boat_hull_label: Label
var boat_test_node: Node2D
var anim_time := 0.0
var target_phase := "free_time"
var blackout_active := false
var local_talking := false


class _DrawLayer:
	extends Node2D
	var draw_cb: Callable

	func _draw() -> void:
		if draw_cb.is_valid():
			draw_cb.call(self)


func _is_wall(x: int, z: int) -> bool:
	if z < 0 or z >= map_h:
		return false
	var line: String = str(layout[z])
	if x < 0 or x >= line.length():
		return false
	return line[x] == "#"


func _add_sprite(
	tex: Texture2D, pos: Vector2, target_size: Vector2, z_idx: int, rot := 0.0
) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.position = pos
	sp.rotation = rot
	sp.z_index = z_idx
	sp.texture_filter = (
		CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if tex is AtlasTexture
		else CanvasItem.TEXTURE_FILTER_LINEAR
	)
	if tex and tex.get_width() > 0 and tex.get_height() > 0:
		sp.scale = Vector2(
			target_size.x / float(tex.get_width()), target_size.y / float(tex.get_height())
		)
	add_child(sp)
	return sp


func _place_fixture(at: Vector2, kind: String) -> void:
	var unit := _DrawLayer.new()
	unit.position = at
	unit.z_index = 12
	unit.draw_cb = Details.fixture.bind(kind, assets.props)
	add_child(unit)


func _register_cage_lamp(pos: Vector2) -> void:
	var base := _add_sprite(assets.props["cage_lamp"], pos, Vector2(36, 29), 23)
	var halo := Sprite2D.new()
	halo.texture = assets.light_glow
	halo.material = ray_light_mat
	halo.position.y = 5.0 / base.scale.y
	halo.scale = Vector2(1.6, 1.7)
	base.add_child(halo)
	ceiling_lights.append(halo)


func _style_tag(label: Label, font_size: int) -> void:
	label.material = unshaded
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", INK)
	label.add_theme_constant_override("outline_size", 4)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _guard_position(gid: String, guard: Dictionary) -> Vector2:
	var node: Node2D = guard_nodes.get(gid)
	return node.position if node else world_position(guard.pos)


func _player_position(role: String, fallback: Array) -> Vector2:
	var node: Node2D = player_nodes.get(role)
	if is_instance_valid(node) and node.visible:
		return node.position
	return world_position(fallback)


# Grid DDA. Distances to the next vertical and horizontal boundaries are in pixels.
# The one-cell solid rim lets every ray stop without scanning strings or door lists.
func _sight_ray(origin: Vector2, dir: Vector2, reach: float) -> Vector2:
	var x := floori(origin.x / TILE)
	var y := floori(origin.y / TILE)
	if x < 0 or y < 0 or x >= map_w or y >= map_h:
		return origin
	var stride := map_w + 2
	var cell := (y + 1) * stride + x + 1
	if sight_grid[cell]:
		return origin
	var step_x := 1 if dir.x > 0 else -1
	var step_y := stride if dir.y > 0 else -stride
	var dx := TILE / absf(dir.x) if dir.x != 0.0 else INF
	var dy := TILE / absf(dir.y) if dir.y != 0.0 else INF
	var tx := ((x + int(dir.x > 0)) * TILE - origin.x) / dir.x if dir.x != 0.0 else INF
	var ty := ((y + int(dir.y > 0)) * TILE - origin.y) / dir.y if dir.y != 0.0 else INF
	while minf(tx, ty) < reach:
		var distance := minf(tx, ty)
		if absf(tx - ty) < 0.00001:
			# The server counts grazing either solid corner as an intersection.
			if sight_grid[cell + step_x] or sight_grid[cell + step_y]:
				return origin + dir * distance
			cell += step_x + step_y
			tx += dx
			ty += dy
		elif tx < ty:
			cell += step_x
			tx += dx
		else:
			cell += step_y
			ty += dy
		if sight_grid[cell]:
			return origin + dir * distance
	return origin + dir * reach


func world_position(coords: Array) -> Vector2:
	return Vector2(float(coords[0]), float(coords[1])) * TILE
