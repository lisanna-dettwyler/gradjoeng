# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ListRows
extends Control
## The rows of the list as one drawn grid: a header row, then a row per body with its kind's glyph
## in the body's colour and its cells (kind, name, state, detail) at fixed columns, every cell cut
## to its column with an ellipsis, the cursor row marked and tinted. A click on a row picks it.
## The columns are measured in the font, so the grid stays aligned whatever the glyphs.

signal picked(index: int)

const ROW_HEIGHT := 15.0
const FONT_SIZE := 10
const ICON_SIZE := 9.0
const ICON_COLUMN := 16.0
## The columns in characters: kind, name, state; the detail takes the rest of the width.
const COLUMNS := [12, 30, 13]
const HEADERS := ["kind", "name", "state", "detail"]
const GAP := 1
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.55)
const CURSOR_FILL := Color(1, 1, 1, 0.08)

## {kind, color, cells: [kind, name, state, detail]} per row.
var rows: Array[Dictionary] = []
var cursor := -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func set_rows(p_rows: Array[Dictionary], p_cursor: int) -> void:
	rows = p_rows
	cursor = p_cursor
	custom_minimum_size.y = ROW_HEIGHT * (rows.size() + 1)
	queue_redraw()


## The rows as text, the cursor row marked (what a reader or a test sees).
func texts() -> PackedStringArray:
	var result := PackedStringArray()
	for index in rows.size():
		var cells: Array = rows[index]["cells"]
		var parts := PackedStringArray()
		for column in cells.size():
			parts.append(fit(str(cells[column]), COLUMNS[column]) if column < COLUMNS.size() else str(cells[column]))
		result.append(("▸ " if index == cursor else "  ") + " ".join(parts))
	return result


## The text cut to `width` characters with an ellipsis, padded to the width.
static func fit(text: String, width: int) -> String:
	return (text.left(width - 1) + "…" if text.length() > width else text).rpad(width)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var index := int(event.position.y / ROW_HEIGHT) - 1
		if index >= 0 and index < rows.size():
			accept_event()
			picked.emit(index)


func _draw() -> void:
	var font := Hud.monospace()
	var advance := font.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var columns := PackedFloat32Array([ICON_COLUMN])
	for width in COLUMNS:
		columns.append(columns[columns.size() - 1] + (width + GAP) * advance)
	var ascent := font.get_ascent(FONT_SIZE)
	var baseline := (ROW_HEIGHT - font.get_height(FONT_SIZE)) * 0.5 + ascent
	for column in HEADERS.size():
		draw_string(font, Vector2(columns[column], baseline), HEADERS[column], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM)
	for index in rows.size():
		var row := rows[index]
		var top := ROW_HEIGHT * (index + 1)
		var current := index == cursor
		if current:
			draw_rect(Rect2(0.0, top, size.x, ROW_HEIGHT), CURSOR_FILL)
		KindIcon.draw(self, str(row["kind"]), Vector2(ICON_COLUMN * 0.5, top + ROW_HEIGHT * 0.5), ICON_SIZE, row["color"])
		var cells: Array = row["cells"]
		for column in cells.size():
			var limit := (columns[column + 1] - columns[column]) if column + 1 < columns.size() else size.x - columns[column]
			var text := FleetPanel.fit_text(str(cells[column]), font, FONT_SIZE, limit - advance * GAP)
			var color := DetectionOverlay.ACCENT if current else TEXT
			draw_string(font, Vector2(columns[column], top + baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)
