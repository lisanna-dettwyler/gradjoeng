# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name QueueLane
extends Node3D
## A merge queue as a lane: a rail with SLOTS cells along it, facing the sun in the band beside
## the caches' satellites and the substituters' stacks, a different shape again so the kinds tell
## apart at a glance (the list's glyph is the same lane). The cells fill from the head with the
## queued pull requests in their state's colour (merging, ready, checks, queued, stuck), the head
## cell glowing, the empty cells dark; the whole lane lights as the queue changes.

const SLOTS := 5
const CELL := Vector3(0.3, 0.3, 0.3)
const GAP := 0.14
const RAIL := Color("8a8f98")
const EMPTY := Color("2a2f45")
const SIZE := 2.2
const GLOW_REST := 0.15
const GLOW_HEAD := 1.6
const GLOW_FLASH := 1.8

var _cells: Array[StandardMaterial3D] = []


func _init() -> void:
	var rail := BoxMesh.new()
	rail.size = Vector3(SLOTS * (CELL.x + GAP) + GAP, 0.06, 0.12)
	_part("Rail", rail, _metal(RAIL, 0.8, 0.5), Vector3(0, -CELL.y / 2.0 - 0.05, 0))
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


## The lane at `at` facing the sun, its cells in the entries' colours from the head (the rest
## empty), lit by the flash.
func place(at: Vector3, flash: float, colors: Array, size: float = SIZE) -> void:
	transform = Transform3D(Basis.looking_at(-at, Vector3.UP).scaled(Vector3.ONE * size), at)
	for index in _cells.size():
		var material := _cells[index]
		var filled := index < colors.size()
		var color: Color = colors[index] if filled else EMPTY
		material.albedo_color = Color(color, 1.0)
		material.emission = Color(color if filled else RAIL, 1.0)
		material.emission_energy_multiplier = lit(index, filled, flash)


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
