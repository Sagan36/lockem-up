extends RefCounted

const MapState := preload("res://scripts/world/map_state.gd")
const TILE := MapState.TILE
const INK := MapState.INK
const Art := MapState.Art
const Details := MapState.Details
const _DrawLayer := MapState._DrawLayer

var world: MapState


func _init(context: MapState) -> void:
	world = context
