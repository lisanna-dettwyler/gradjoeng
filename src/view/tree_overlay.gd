# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name TreeOverlay
extends Control
## The tree view's lines and labels in screen space over the bodies (which glide into the rows
## themselves): an elbow from each parent down to its children, and beside each body one line in
## the plain monospace face, the name in the body's colour and the facts after it in grey, cut
## with an ellipsis at the column's edge. Everything fades with the tree's blend. It takes no
## mouse: the bodies keep their hover and click.

const FONT_PX := 10
const TEXT := Color("d2d6e0")
const DIM := Color("8c92a6")
const EDGE := Color(0.62, 0.66, 0.78, 0.5)
const EDGE_GAP := 2.0
const ELLIPSIS := "…"

var rows: Array[Dictionary] = []
var edges: Array[Dictionary] = []
var dropped := 0
var alpha := 0.0
var _by_key := {}


func _init() -> void:
	name = "TreeOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## The tree as TreeLayout.place laid it out, at `p_alpha` (0 hides the overlay).
func show_tree(placed: Dictionary, p_alpha: float) -> void:
	rows = placed.get("rows", [] as Array[Dictionary])
	edges = placed.get("edges", [] as Array[Dictionary])
	dropped = int(placed.get("dropped", 0))
	alpha = p_alpha
	_by_key.clear()
	for row in rows:
		_by_key[row["key"]] = row
	visible = alpha > 0.0
	queue_redraw()


func _draw() -> void:
	if alpha <= 0.0:
		return
	var slots := TreeLayout.slots
	var edge := Color(EDGE, EDGE.a * alpha)
	var lowest := {}
	for pair in edges:
		if slots.has(pair["parent"]) and slots.has(pair["child"]):
			lowest[pair["parent"]] = maxf(float(lowest.get(pair["parent"], -INF)), (slots[pair["child"]] as Vector2).y)
	for parent in lowest:
		var from: Vector2 = slots[parent]
		draw_line(Vector2(from.x, from.y + float(_by_key[parent]["radius"]) + EDGE_GAP), Vector2(from.x, lowest[parent]), edge, 1.0, true)
	for pair in edges:
		if not (slots.has(pair["parent"]) and slots.has(pair["child"])):
			continue
		var child: Vector2 = slots[pair["child"]]
		var parent_x: float = (slots[pair["parent"]] as Vector2).x
		draw_line(Vector2(parent_x, child.y), Vector2(child.x - float(_by_key[pair["child"]]["radius"]) - EDGE_GAP, child.y), edge, 1.0, true)
	var font := Fonts.regular()
	var glyph := maxf(font.get_string_size("M", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX).x, 1.0)
	var lift := (font.get_ascent(FONT_PX) - font.get_descent(FONT_PX)) / 2.0
	var last := Vector2.ZERO
	for row in rows:
		if not slots.has(row["key"]):
			continue
		var slot: Vector2 = slots[row["key"]]
		var at := Vector2(slot.x + float(row["radius"]) + TreeLayout.LABEL_GAP, slot.y + lift)
		last = at
		var name := str(row["name"])
		var facts := str(row["facts"])
		var room := floori(float(row["room"]) / glyph)
		var text := fit(name, facts, room)
		var color: Color = row["color"]
		draw_string(font, at, text["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX, Color(color.lightened(0.2), alpha))
		if text["facts"]:
			draw_string(font, at + Vector2(glyph * (text["name"].length() + 2), 0.0), text["facts"], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX, Color(TEXT, alpha * 0.85))
	if dropped > 0 and not rows.is_empty():
		draw_string(font, last + Vector2(0.0, FONT_PX + 4.0), "+%d more" % dropped, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX, Color(DIM, alpha))


## The name and the facts cut to `room` glyphs: the facts give way first (cut with an ellipsis,
## dropped when fewer than four glyphs would remain), then the name.
static func fit(name: String, facts: String, room: int) -> Dictionary:
	if room <= 0:
		return {"name": "", "facts": ""}
	if name.length() > room:
		return {"name": _cut(name, room), "facts": ""}
	var left := room - name.length() - 2
	if facts.is_empty() or left < 4:
		return {"name": name, "facts": ""}
	return {"name": name, "facts": _cut(facts, left)}


static func _cut(text: String, room: int) -> String:
	if text.length() <= room:
		return text
	return text.left(maxi(room - 1, 0)).rstrip(" ·") + ELLIPSIS
