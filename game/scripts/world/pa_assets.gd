extends RefCounted

# Weathered prison materials and illustrated props, baked once when the level loads.

const Primitives := preload("res://scripts/world/pa_primitives.gd")
const Tiles := preload("res://scripts/world/pa_tiles.gd")
const Props := preload("res://scripts/world/pa_props.gd")
const InmateArt := preload("res://scripts/world/inmate_art.gd")
const INK := Primitives.INK

var floors := {}
var walls := {}
var props := {}
var characters := {}
var items := {}
var light_glow: ImageTexture
var char_shadow: ImageTexture
var guard_torch: ImageTexture


func build_all() -> void:
	floors = Tiles.build_floors()
	walls = Tiles.build_walls()
	props = Props.build_props()
	_build_characters()
	items = Props.build_items(props)
	light_glow = Primitives.make_light_glow(128)


func _build_characters() -> void:
	char_shadow = Props.make_char_shadow()
	guard_torch = Props.make_guard_torch()
	for kind in InmateArt.PROFILES:
		characters[kind] = InmateArt.make_set(kind)
	characters["timber_carry"] = Props.make_timber_carry()
