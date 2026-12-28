# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name QueueLane
extends Node3D
## A merge queue as a lane: a gate facing the sun in the band beside the caches' satellites and
## the substituters' stacks, a different shape again so the kinds tell apart at a glance (the
## list's glyph is the same lane): a rail with SLOTS cells along it between two posts, and a name
## plate beneath for the project. The cells fill from the head with the queued pull requests in
## their state's colour (merging, ready, checks, queued, stuck), the head cell glowing, the empty
## cells dim; the whole lane lights as the queue changes. An empty queue is no less a body: its
## gate and plate carry the queue's own colour at a steady light, so it shows at a glance with
## nothing in it, and the cells take the light over once entries come.

const SLOTS := 5
const CELL := Vector3(0.3, 0.3, 0.3)
const GAP := 0.14
const RAIL := Color("8a8f98")
const EMPTY := Color("2a2f45")
const SIZE := 3.0
## The gate's posts at the rail's ends and the name plate under the rail.
const POST := Vector3(0.1, 0.9, 0.1)
const PLATE := Vector3(2.4, 0.5, 0.05)
const PLATE_DROP := 0.95
## Where the rail lies, the posts end and the plate sits, in the lane's own units from its centre
## (the view hangs the depth over TOP and the name on PLATE_AT).
const RAIL_AT := -CELL.y / 2.0 - 0.08
const TOP := RAIL_AT + POST.y
const PLATE_AT := -CELL.y / 2.0 - PLATE_DROP
const GLOW_REST := 0.15
const GLOW_HEAD := 1.6
const GLOW_FLASH := 1.8
## The gate's light (posts, rail and plate): steady for an empty queue, a rest for a filled one
## whose cells carry the light; the flash adds to both.
const PRESENCE_EMPTY := 1.1
const PRESENCE_FILLED := 0.3
const PRESENCE_FLASH := 0.8

var _cells: Array[StandardMaterial3D] = []
var _gate: StandardMaterial3D
var _plate: StandardMaterial3D


func _init() -> void:
	_gate = _metal(RAIL, 0.8, 0.5)
	_gate.emission_enabled = true
	var length := SLOTS * (CELL.x + GAP) + GAP
	var rail := BoxMesh.new()
	rail.size = Vector3(length, 0.06, 0.12)
	_part("Rail", rail, _gate, Vector3(0, RAIL_AT, 0))
	for side in [-1.0, 1.0]:
		var post := BoxMesh.new()
		post.size = POST
		_part("Post%s" % ("L" if side < 0.0 else "R"), post, _gate, Vector3(side * (length + POST.x) / 2.0, RAIL_AT + POST.y / 2.0, 0))
	_plate = _metal(EMPTY, 0.2, 0.6)
	_plate.emission_enabled = true
	var plate := BoxMesh.new()
	plate.size = PLATE
	_part("Plate", plate, _plate, Vector3(0, PLATE_AT, 0))
	for index in SLOTS:
		var cell := BoxMesh.new()
		cell.size = CELL
		var material := _metal(EMPTY, 0.4, 0.5)
		material.emission_enabled = true
		_cells.append(material)
		_part("Cell%d" % index, cell, material, Vector3((index - (SLOTS - 1) / 2.0) * (CELL.x + GAP), 0, 0))


## How bright a cell glows: the head carries its own light and the flash, the rest a share of the
## flash, an empty cell nothing but the rest.
static func lit(index: int, filled: bool, flash: float) -> float:
	if not filled:
		return GLOW_REST * 0.5
	return GLOW_REST + (GLOW_HEAD if index == 0 else 0.0) + GLOW_FLASH * flash / float(index + 1)


## How bright the gate and the plate glow: an empty queue's steady light, a filled queue's rest
## (its cells carry the light), plus the flash.
static func presence(filled: int, flash: float) -> float:
	return (PRESENCE_EMPTY if filled == 0 else PRESENCE_FILLED) + PRESENCE_FLASH * flash


## The lane at `at` facing the sun, its cells in the entries' colours from the head (the rest
## empty), lit by the flash; the gate and plate in `color`, the queue's own.
func place(at: Vector3, flash: float, colors: Array, size: float, color: Color) -> void:
	transform = Transform3D(Basis.looking_at(-at, Vector3.UP).scaled(Vector3.ONE * size), at)
	for index in _cells.size():
		var material := _cells[index]
		var filled := index < colors.size()
		var cell_color: Color = colors[index] if filled else EMPTY
		material.albedo_color = Color(cell_color, 1.0)
		material.emission = Color(cell_color if filled else color, 1.0)
		material.emission_energy_multiplier = lit(index, filled, flash)
	var light := presence(colors.size(), flash)
	_gate.albedo_color = Color(RAIL if not colors.is_empty() else color.darkened(0.3), 1.0)
	_gate.emission = Color(color, 1.0)
	_gate.emission_energy_multiplier = light
	_plate.albedo_color = Color(color.darkened(0.6), 1.0)
	_plate.emission = Color(color, 1.0)
	_plate.emission_energy_multiplier = light * 0.25


func _part(part_name: String, mesh: Mesh, material: Material, offset: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = part_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = offset
	add_child(instance)
	return instance


func _metal(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material
