# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FlatOverlay
extends Control
## The flat view's labels in screen space: the rows of FlatLabels' columns, one box per body in
## the plain monospace face, left-aligned, the first line (kind and name) in the body's colour
## and the numbers under it in grey, a thin bar of the body's colour at the left edge, a straight
## leader line from the row's near edge to the body, a frame around the followed body's label.
## It takes no mouse.

const FONT_PX := 11
const PADDING := Vector2(5.0, 3.0)
const BAR := 2.0
const BAR_GAP := 4.0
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
			var start: Vector2 = label["anchor"]
			var end := leader_end(label["rect"], start)
			var direction := (end - start).normalized()
			draw_line(start + direction * float(label["radius"]), end, LEADER, 1.0, true)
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


## Where the leader line ends: the middle of the row's left edge for a body left of the column,
## of its right edge for a body right of it, else the nearest point of the edge.
static func leader_end(rect: Rect2, from: Vector2) -> Vector2:
	if from.x < rect.position.x:
		return Vector2(rect.position.x, rect.get_center().y)
	if from.x > rect.end.x:
		return Vector2(rect.end.x, rect.get_center().y)
	return Vector2(clampf(from.x, rect.position.x, rect.end.x), clampf(from.y, rect.position.y, rect.end.y))
