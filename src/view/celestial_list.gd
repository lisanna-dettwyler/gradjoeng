# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CelestialList
extends PanelContainer
## The list of every selectable body, at the left edge under the header: a search box, a row per
## body (kind, name, state, detail) with a cursor, the builds behind the filter. Keyboard first:
## typing filters, up/down (j/k outside the box) move, Enter selects (the camera locks on the body),
## Tab leaves the box, Esc closes; a click on a row selects it too. The model decides what is
## listed; this draws it and emits the choice.

signal selected(kind: String, id: String, name: String)
signal closed
## Esc pressed inside the filter box: the owner closes the topmost panel (this one, usually).
signal escaped

const WIDTH := 660.0
const MARGIN := 10.0
## Below the header box.
const TOP := 196.0
const ROWS := 22
const COLUMNS := [11, 30, 13]
const DETAIL_WIDTH := 40
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.55)
const FILL := Color(0.02, 0.02, 0.06, 0.82)
const EDGE := Color(0.78, 0.74, 1.0, 0.35)
const PLACEHOLDER := "type to filter (words, kind:moon) · esc closes"
const HINT := "↑↓ or j k move · enter selects · tab leaves the box · / returns · esc closes"

var model := Celestials.new()
var listing := Celestials.Listing.new()
var search: LineEdit
var count_label: Label
var note_label: Label
var row_buttons: Array[Button] = []
var _inset := 0.0
var _first := 0


func _init() -> void:
	name = "CelestialList"
	add_theme_stylebox_override("panel", ControlsPanel._box(FILL, EDGE))
	custom_minimum_size = Vector2(WIDTH, 0.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_layout()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	add_child(column)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	title_row.add_child(ControlsPanel._label("CELESTIALS", 12, DetectionOverlay.ACCENT, true))
	count_label = ControlsPanel._label("", 10, DIM)
	title_row.add_child(count_label)
	column.add_child(title_row)
	search = LineEdit.new()
	search.placeholder_text = PLACEHOLDER
	search.add_theme_font_override("font", Hud.monospace())
	search.add_theme_font_size_override("font_size", 11)
	search.text_changed.connect(set_query)
	search.gui_input.connect(_on_search_input)
	column.add_child(search)
	column.add_child(ControlsPanel._label(_columns("kind", "name", "state", "detail"), 10, DIM))
	for _i in ROWS:
		var button := ControlsPanel._button("", 11)
		button.visible = false
		button.flat = true
		button.clip_text = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		var index := row_buttons.size()
		button.pressed.connect(func() -> void: _pick(_first + index))
		row_buttons.append(button)
		column.add_child(button)
	note_label = ControlsPanel._label("", 10, DIM)
	note_label.visible = false
	column.add_child(note_label)
	var hint := ControlsPanel._label(HINT, 9, DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)


func _ready() -> void:
	_layout()


func _layout() -> void:
	set_anchors_preset(Control.PRESET_LEFT_WIDE)
	offset_left = MARGIN
	offset_right = MARGIN + WIDTH
	offset_top = TOP
	offset_bottom = -_inset - MARGIN


## The fleet band's height: the list stops above it.
func set_inset(bottom: float) -> void:
	_inset = bottom
	offset_bottom = -bottom - MARGIN


func open() -> void:
	visible = true
	if is_inside_tree():
		search.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	if is_inside_tree():
		get_viewport().gui_release_focus()
	closed.emit()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func set_query(text: String) -> void:
	model.query = text
	model.cursor = 0
	if search.text != text:
		search.text = text


## Once a frame while visible: the rows for the query, the cursor's window of ROWS rows.
func refresh(world: World, moons: FleetMoons) -> void:
	listing = Celestials.list(world, moons, model.query)
	var count := listing.rows.size()
	model.clamp_cursor(count)
	count_label.text = "%d listed" % count + (" · %d builds behind the filter" % listing.builds_total if listing.builds_total else "")
	_first = clampi(model.cursor - ROWS / 2, 0, maxi(count - ROWS, 0))
	for index in ROWS:
		var at := _first + index
		var shown := at < count
		row_buttons[index].visible = shown
		if shown:
			var entry := listing.rows[at]
			var current := at == model.cursor
			row_buttons[index].text = ("▸ " if current else "  ") + _columns(Celestials.label_of(entry.kind), Celestials.short_name(entry.kind, entry.name), entry.state, entry.detail)
			row_buttons[index].add_theme_color_override("font_color", DetectionOverlay.ACCENT if current else TEXT)
	var notes := PackedStringArray()
	if listing.hidden_builds > 0:
		notes.append("%d more builds: narrow the filter" % listing.hidden_builds)
	elif model.query.is_empty():
		notes.append("builds appear once you type a filter")
	note_label.text = "\n".join(notes)
	note_label.visible = not notes.is_empty()


func current() -> Celestials.Entry:
	return listing.rows[model.cursor] if model.cursor < listing.rows.size() else null


## Enter, or a click on a row: the camera locks on the body.
func select_current() -> void:
	var entry := current()
	if entry:
		selected.emit(entry.kind, entry.id, entry.name)


## A key outside the search box (and the navigation keys inside it): true when taken.
func key(keycode: int) -> bool:
	var count := listing.rows.size()
	match keycode:
		KEY_UP, KEY_K:
			model.move(-1, count)
		KEY_DOWN, KEY_J:
			model.move(1, count)
		KEY_PAGEUP:
			model.move(-ROWS, count)
		KEY_PAGEDOWN:
			model.move(ROWS, count)
		KEY_HOME:
			model.cursor = 0
		KEY_END:
			model.cursor = maxi(count - 1, 0)
		KEY_ENTER, KEY_KP_ENTER:
			select_current()
		KEY_ESCAPE:
			close()
		KEY_SLASH:
			if is_inside_tree():
				search.grab_focus()
		_:
			return false
	return true


## Inside the box, typing filters; the navigation keys go to the list and Tab hands the keys back
## to the view (so j/k move and the panels' keys work) without closing the list.
func _on_search_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	match event.keycode:
		KEY_ESCAPE:
			search.accept_event()
			escaped.emit()
		KEY_UP, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN, KEY_ENTER, KEY_KP_ENTER:
			key(event.keycode)
			search.accept_event()
		KEY_TAB:
			search.release_focus()
			search.accept_event()


func _pick(at: int) -> void:
	if at < listing.rows.size():
		model.cursor = at
		select_current()


static func _columns(kind: String, name: String, state: String, detail: String) -> String:
	return "%s %s %s %s" % [_fit(kind, COLUMNS[0]), _fit(name, COLUMNS[1]), _fit(state, COLUMNS[2]), detail.left(DETAIL_WIDTH)]


static func _fit(text: String, width: int) -> String:
	return (text.left(width - 1) + "…" if text.length() > width else text).rpad(width)
