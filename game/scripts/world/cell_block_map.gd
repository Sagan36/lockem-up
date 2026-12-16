extends Node2D

const ATLAS := preload("res://assets/2d/tiles/cell_block.png")
const MAP_PATH := "res://maps/cell_block.json"
const TILE_SIZE := 16
const ATLAS_COLUMNS := 8
const WALL_X := 4
const WALL_Y := 5
const BARS_Y := 6
const DOOR_CLOSED := 7
const DOOR_OPEN := 9
const PANEL := {"idle": 11, "active": 12, "error": 13, "accepted": 14}
const SIGNAL_POINT := 15
const FIRST_AVATAR := 16
const BARS_X := 19
const YARD_GROUND := 20
const YARD_PATH := 22
const YARD_COVER := 23
const DOORS := "nsABY"

var map_version: int
var layout: Array
var panel_cell := Vector2i.ZERO
var door_cells := {}
var previous_doors: Array = []
var previous_panel := ""

@onready var tiles: TileMapLayer = $Tiles


func build() -> bool:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	if not data is Dictionary or not data.get("layout") is Array or not data.has("version"):
		push_error("Cell Block map is missing or incompatible.")
		return false
	map_version = int(data.version)
	layout = data.layout
	tiles.tile_set = make_tileset()
	for y in layout.size():
		var line: String = layout[y]
		for x in line.length():
			var cell := Vector2i(x, y)
			var mark := line[x]
			var variant := int((x * 17 + y * 19) % 7 < 2)
			var index := (2 if mark in [":", "m"] else 0) + variant
			match mark:
				"#":
					var horizontal := x > 0 and ("#=" + DOORS).contains(line[x - 1])
					horizontal = horizontal or (x + 1 < line.length() and ("#=" + DOORS).contains(line[x + 1]))
					index = WALL_X if horizontal else WALL_Y
				"|":
					index = BARS_Y
				"=":
					index = BARS_X
				"P":
					panel_cell = cell
					index = PANEL.idle
				"+":
					index = SIGNAL_POINT
				"c":
					index = YARD_GROUND + variant
				"y":
					index = YARD_PATH
				"X":
					index = YARD_COVER
			if DOORS.contains(mark):
				door_cells[cell] = mark
				index = door_tile(cell, false)
			tiles.set_cell(cell, 0, atlas_cell(index))
	return true


func atlas_cell(index: int) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i(index % ATLAS_COLUMNS, index / ATLAS_COLUMNS)


func make_tileset() -> TileSet:
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i.ONE * TILE_SIZE
	var source := TileSetAtlasSource.new()
	source.texture = ATLAS
	source.texture_region_size = tile_set.tile_size
	tile_set.add_source(source, 0)
	for index in range(FIRST_AVATAR):
		source.create_tile(atlas_cell(index))
	for index in range(BARS_X, YARD_COVER + 1):
		source.create_tile(atlas_cell(index))
	return tile_set


func door_tile(cell: Vector2i, open: bool) -> int:
	var first_half: bool = cell.x == 0 or layout[cell.y][cell.x - 1] != door_cells[cell]
	return (DOOR_OPEN if open else DOOR_CLOSED) + int(not first_half)


func update_props(open_doors: Array, panel: String) -> void:
	if open_doors != previous_doors:
		for cell: Vector2i in door_cells:
			tiles.set_cell(cell, 0, atlas_cell(door_tile(cell, door_cells[cell] in open_doors)))
		previous_doors = open_doors
	if panel != previous_panel:
		tiles.set_cell(panel_cell, 0, atlas_cell(PANEL[panel]))
		previous_panel = panel


func avatar(index: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = ATLAS
	sprite.region_enabled = true
	sprite.region_rect = Rect2(Vector2(atlas_cell(FIRST_AVATAR + index) * TILE_SIZE), Vector2.ONE * TILE_SIZE)
	sprite.region_filter_clip_enabled = true
	sprite.hide()
	add_child(sprite)
	return sprite


func world_position(coords: Array) -> Vector2:
	return Vector2(float(coords[0]), float(coords[1])) * TILE_SIZE


func world_size() -> Vector2i:
	return Vector2i(layout[0].length(), layout.size()) * TILE_SIZE
