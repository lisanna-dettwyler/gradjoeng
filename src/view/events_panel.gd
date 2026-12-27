# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name EventsPanel
extends PanelContainer
## The operator's event stream along the bottom: the newest lines last, each in its class's
## colour, lit while its effect plays on a body; `↑`/`↓`, page keys scroll back, `End` returns
## to the live tail. Closed, a one-line ticker shows the latest line.

signal toggled(open: bool)

const HEIGHT := 232.0
const MARGIN := 10.0
const ROWS := 11
const TITLE := "PEBBLE EVENTS"
const HINT := "newest at the bottom · ↑/↓ page keys scroll · end: live · esc closes"

var ticker: Label
var title_label := Label.new()
var status_label := Label.new()
var rows: Array[Label] = []
## Rows scrolled back from the live tail: 0 shows the newest.
var scroll := 0
var _bottom := 0.0
var _left := 0.0
var _right := 0.0
var _rows_box := VBoxContainer.new()


func _init() -> void:
	name = "EventsPanel"
	add_theme_stylebox_override("panel", ControlsPanel._box(ControlsPanel.FILL, ControlsPanel.EDGE))
	mouse_filter = Control.MOUSE_FILTER_STOP
	_layout()
	visibility_changed.connect(_on_visibility_changed)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 3)
	add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	ControlsPanel._style(title_label, 12, DetectionOverlay.ACCENT, true)
	title_label.text = TITLE
	head.add_child(title_label)
	ControlsPanel._style(status_label, 10, ControlsPanel.DIM)
	status_label.text = HINT
	head.add_child(status_label)
	column.add_child(head)
	_rows_box.add_theme_constant_override("separation", 1)
	column.add_child(_rows_box)
	for _i in ROWS:
		var row := ControlsPanel._label("", 11, ControlsPanel.TEXT)
		row.clip_text = true
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.append(row)
		_rows_box.add_child(row)
	ticker = ControlsPanel._label("", 11, ControlsPanel.DIM)
	ticker.name = "EventsTicker"
	ticker.clip_text = true
	ticker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ticker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ticker.visible = false
	_layout_ticker()


func _ready() -> void:
	_layout()
	_layout_ticker()


## Along the bottom, above the fleet band, between the list and the controls panel.
func _layout() -> void:
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	offset_left = MARGIN + _left
	offset_right = -MARGIN - _right
	offset_bottom = -_bottom - MARGIN
	offset_top = offset_bottom - HEIGHT


func _layout_ticker() -> void:
	if ticker == null:
		return
	ticker.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	ticker.offset_left = 200.0
	ticker.offset_right = -200.0
	ticker.offset_bottom = -_bottom - 4.0
	ticker.offset_top = ticker.offset_bottom - 18.0


func set_insets(bottom: float, left: float, right: float) -> void:
	if bottom == _bottom and left == _left and right == _right:
		return
	_bottom = bottom
	_left = left
	_right = right
	_layout()
	_layout_ticker()


func toggle() -> void:
	visible = not visible
	toggled.emit(visible)


func _on_visibility_changed() -> void:
	if visible:
		scroll = 0


## The scroll keys while the panel shows: true when taken.
func key(keycode: int, count: int = -1) -> bool:
	var top := maxi(count - ROWS, 0) if count >= 0 else 1 << 30
	match keycode:
		KEY_UP:
			scroll = mini(scroll + 1, top)
		KEY_DOWN:
			scroll = maxi(scroll - 1, 0)
		KEY_PAGEUP:
			scroll = mini(scroll + ROWS, top)
		KEY_PAGEDOWN:
			scroll = maxi(scroll - ROWS, 0)
		KEY_HOME:
			scroll = top
		KEY_END:
			scroll = 0
		_:
			return false
	return true


## The rows shown now: the newest at the bottom, `scroll` rows back from the end.
static func window(count: int, scroll_: int) -> Array[int]:
	var last := clampi(count - scroll_, 0, count)
	return [maxi(last - ROWS, 0), last]


## Once a frame: the window of lines, each in its class's colour and lit while its effect plays;
## the ticker (shown while the panel is closed) carries the latest line.
func refresh(events: PebbleEvents, effects: BodyEffects, failing_for: float = 0.0, configured: bool = true) -> void:
	var count := events.events.size()
	scroll = clampi(scroll, 0, maxi(count - ROWS, 0))
	var span := window(count, scroll)
	for index in ROWS:
		var at := span[0] + index
		var row := rows[index]
		var shown := at < span[1]
		row.visible = shown or index < ROWS
		if not shown:
			row.text = ""
			row.remove_theme_stylebox_override("normal")
			continue
		var event := events.events[at]
		var style := BodyEffects.style_of(event.cls)
		row.text = event.line()
		var lit := effects.line_playing(event.seq)
		row.add_theme_color_override("font_color", style["color"] if lit or event.cls != "info" else ControlsPanel.TEXT)
		if lit:
			row.add_theme_stylebox_override("normal", ControlsPanel._box(Color(style["color"], 0.22), Color(style["color"], 0.6)))
		else:
			row.remove_theme_stylebox_override("normal")
	var status := HINT
	if not configured:
		status = "no event feed: start with --url (or --events-url)"
	elif failing_for > 0.0:
		status = "event feed unreachable for %d s" % int(failing_for)
	elif events.error:
		status = "feed: %s" % events.error
	elif scroll > 0:
		status = "%d lines back · end returns to the live tail" % scroll
	status_label.text = status
	var latest := events.latest()
	ticker.text = latest.line() if latest else ""
	ticker.visible = not visible and latest != null
	if latest:
		var style := BodyEffects.style_of(latest.cls)
		ticker.add_theme_color_override("font_color", Color(style["color"], 0.8) if effects.line_playing(latest.seq) else ControlsPanel.DIM)


func row_texts() -> PackedStringArray:
	var texts := PackedStringArray()
	for row in rows:
		if row.text != "":
			texts.append(row.text)
	return texts


func lit_rows() -> PackedStringArray:
	var texts := PackedStringArray()
	for row in rows:
		if row.has_theme_stylebox_override("normal"):
			texts.append(row.text)
	return texts
