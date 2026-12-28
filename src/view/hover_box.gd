# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name HoverBox
extends Control
## A hover box: a few short lines drawn in a small panel beside the glyph under the pointer (or
## the job tile under the keyboard cursor) on the controls panel, after a short dwell. It sits
## outside the panel, to its left, level with the glyph, inside the window, so it never covers
## the controls; it follows the glyph while the pointer stays and goes with it.

const DWELL := 0.3
const FONT_SIZE := 9
const LINE := 12.0
const PAD := 6.0
const GAP := 6.0
const MAX_LINES := 8
const MAX_CHARS := 48
const FILL := Color(0.02, 0.02, 0.06, 0.94)
const EDGE := Color(0.78, 0.74, 1.0, 0.5)

var lines := PackedStringArray()


func _init() -> void:
	name = "HoverBox"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Shows `p_lines` beside `anchor` (the glyph's global rectangle), left of `avoid` (the panel's)
## when there is room, inside `bounds` (the window).
func show_lines(p_lines: PackedStringArray, anchor: Rect2, avoid: Rect2, bounds: Rect2) -> void:
	lines = clip(p_lines)
	if lines.is_empty():
		hide_box()
		return
	var box := size_of(lines)
	size = box
	global_position = position_of(box, anchor, avoid, bounds)
	visible = true
	queue_redraw()


func hide_box() -> void:
	visible = false
	lines = PackedStringArray()


## At most MAX_LINES lines of at most MAX_CHARS characters, the empty ones dropped.
static func clip(p_lines: PackedStringArray) -> PackedStringArray:
	var kept := PackedStringArray()
	for line in p_lines:
		var text := str(line).strip_edges()
		if text == "":
			continue
		if text.length() > MAX_CHARS:
			text = text.left(MAX_CHARS - 1) + "…"
		kept.append(text)
		if kept.size() == MAX_LINES:
			break
	return kept


static func size_of(p_lines: PackedStringArray) -> Vector2:
	var width := 0.0
	for index in p_lines.size():
		width = maxf(width, Hud.monospace(index == 0).get_string_size(p_lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	return Vector2(width + 2.0 * PAD, p_lines.size() * LINE + 2.0 * PAD - 2.0)


## Left of `avoid` when the box fits there, else right of it; level with the anchor's middle; kept
## inside `bounds`.
static func position_of(box: Vector2, anchor: Rect2, avoid: Rect2, bounds: Rect2) -> Vector2:
	var x := avoid.position.x - GAP - box.x
	if x < bounds.position.x:
		x = avoid.end.x + GAP
	x = clampf(x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - box.x))
	var y := anchor.get_center().y - box.y / 2.0
	y = clampf(y, bounds.position.y + 2.0, maxf(bounds.position.y + 2.0, bounds.end.y - box.y - 2.0))
	return Vector2(x, y)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), FILL)
	draw_rect(Rect2(Vector2.ZERO, size), EDGE, false, 1.0)
	var y := PAD + 9.0
	for index in lines.size():
		draw_string(Hud.monospace(index == 0), Vector2(PAD, y), lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, ControlsPanel.TEXT if index == 0 else ControlsPanel.DIM)
		y += LINE
