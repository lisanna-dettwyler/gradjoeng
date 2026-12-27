# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FlatOverlay
extends Control
## The flat view's labels in screen space: the rows of FlatLabels' columns, one box per body in
## the plain monospace face, left-aligned, the first line (kind and name) in the body's colour
## and the numbers under it in grey, a thin bar of the body's colour at the left edge, a bent
## leader line from the row's near edge to the body (level to the column's rail, a 45° diagonal,
## level into the body; every row of a column bends on the same rail), a frame around the
## followed body's label. It takes no mouse.

const FONT_PX := 9
const PADDING := Vector2(3.0, 1.0)
const BAR := 2.0
const BAR_GAP := 3.0
## How far out from the column's near edge the leaders bend.
const RAIL := 6.0
const BACKDROP := Color(0.04, 0.045, 0.06, 0.84)
const TEXT := Color("d2d6e0")
const LEADER := Color(0.75, 0.78, 0.86, 0.6)
const FRAME := Color(1.0, 1.0, 1.0, 0.9)
## Measured sizes are kept per text; the table is emptied when it grows past this.
const SIZE_CACHE := 4000

var labels: Array[Dictionary] = []
var selected := ""
var _sizes := {}


func _init() -> void:
	name = "FlatOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## The box a label needs for `text` (the text's lines plus the padding and the colour bar).
func measure(text: String) -> Vector2:
	if not _sizes.has(text):
		if _sizes.size() >= SIZE_CACHE:
			_sizes.clear()
		var font := Fonts.regular()
		_sizes[text] = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX) + PADDING * 2.0 + Vector2(BAR + BAR_GAP, 0.0)
	return _sizes[text]


## The labels placed this frame (FlatLabels.place) and the "kind:id" of the followed body.
func show_labels(placed: Array[Dictionary], p_selected: String) -> void:
	labels = placed
	selected = p_selected
	queue_redraw()


func _draw() -> void:
	var font := Fonts.regular()
	var line := font.get_height(FONT_PX)
	var ascent := font.get_ascent(FONT_PX)
	# every leader first, then every box: a leader that passes another row runs under its backdrop
	for label in labels:
		if label["leader"]:
			draw_polyline(leader_points(label["rect"], label["anchor"], float(label["radius"])), LEADER, 1.0, true)
	for label in labels:
		var rect: Rect2 = label["rect"]
		var color: Color = label["color"]
		draw_rect(rect, BACKDROP)
		draw_rect(Rect2(rect.position, Vector2(BAR, rect.size.y)), color)
		if "%s:%s" % [label["kind"], label["id"]] == selected:
			draw_rect(rect, FRAME, false, 1.0)
		var lines: PackedStringArray = str(label["text"]).split("\n")
		var at := rect.position + Vector2(BAR + BAR_GAP + PADDING.x, PADDING.y + ascent)
		for index in lines.size():
			draw_string(font, at + Vector2(0.0, index * line), lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX, color if index == 0 else TEXT)


## The leader's points from the row to the body's edge: a level stub from the row's near edge to
## the column's rail (RAIL out from the edge, so every row of the column bends at the same x), a
## 45° diagonal to the body's height, then level into the body. A body too near the rail for the
## diagonal gets a right angle instead (along the rail to the body's height, then level); a body
## in the gap itself gets a straight line from the rail; a body above or under the column a
## straight line from the nearest point of the row's edge.
static func leader_points(rect: Rect2, body: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var y := rect.get_center().y
	if body.x >= rect.position.x and body.x <= rect.end.x:
		points.append(leader_end(rect, body))
		_append_edge(points, body, radius)
		return points
	var sign := -1.0 if body.x < rect.position.x else 1.0
	var edge := rect.position.x if sign < 0.0 else rect.end.x
	var rail := edge + sign * RAIL
	var reach := (body.x - rail) * sign
	var dy := body.y - y
	points.append(Vector2(edge, y))
	points.append(Vector2(rail, y))
	if absf(dy) >= 0.5 and reach - radius >= absf(dy):
		points.append(Vector2(rail + sign * absf(dy), body.y))
	elif absf(dy) >= 0.5 and reach - radius > 0.0:
		points.append(Vector2(rail, body.y))
	_append_edge(points, body, radius)
	return points


## The leader's last point: the body's edge toward the point before it, skipped when the line is
## there already.
static func _append_edge(points: PackedVector2Array, body: Vector2, radius: float) -> void:
	var last := points[points.size() - 1]
	var edge := body + (last - body).normalized() * radius
	if edge.distance_to(last) > 0.5:
		points.append(edge)


## The middle of the row's left edge for a body left of the column, of its right edge for a body
## right of it, else the nearest point of the edge.
static func leader_end(rect: Rect2, from: Vector2) -> Vector2:
	if from.x < rect.position.x:
		return Vector2(rect.position.x, rect.get_center().y)
	if from.x > rect.end.x:
		return Vector2(rect.end.x, rect.get_center().y)
	return Vector2(clampf(from.x, rect.position.x, rect.end.x), clampf(from.y, rect.position.y, rect.end.y))
