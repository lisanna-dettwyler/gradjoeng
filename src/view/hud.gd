# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Hud
extends CanvasLayer

const BANNER_HEADLINE := "Want to see your Nix Flake building?"
const MATRIX := "Matrix: @derdennisop:matrix.org"
const TITLE_COLOR := Color("c8beff")
const SUBTITLE_COLOR := Color("8c96be")
## The header box: its corner, text sizes, backdrop and border.
const HEADER_AT := Vector2(14, 14)
const HEADER_TITLE_SIZE := 18
const HEADER_ROW_SIZE := 12
const HEADER_LEGEND_SIZE := 11
const HEADER_FILL := Color(0.02, 0.02, 0.06, 0.62)
const HEADER_EDGE := Color(0.78, 0.74, 1.0, 0.35)
const HEADER_COLUMN_GAP := 14
const BANNER_COLOR := Color("e6dcff")
const HEADLINE_FADE := 20.0
## Fades after which the feed calls the stream quiet, and the alpha of that line.
const QUIET_AFTER := 3.0
const QUIET_ALPHA := 0.3
const LOG_GLOW := Color(1, 1, 1, 0.3)
const MESSAGE_FADE := 6.0
## Seconds a flashed hint (a key that was heard) stays under the header.
const FLASH_SECONDS := 2.5

const BACKDROP := Color(0, 0, 0, 0.6)

static var _font: SystemFont
static var _sans: SystemFont
static var _sans_bold: FontVariation

var _headlines: Array[Label] = []
var _messages: Array[Label] = []
var _banner: VBoxContainer
var _header: PanelContainer
var _title: Label
var _grid: GridContainer
var _row_labels: Array[Label] = []
var _row_values: Array[HBoxContainer] = []
var _legend: Label
var _contact: String
var _detections := DetectionScreen.new()
var _sensor := CanvasLayer.new()
var _feed := VBoxContainer.new()
var _traffic := VBoxContainer.new()
var _fleet: FleetPanel
var _controls: ControlsPanel
var _list: CelestialList
var _flash: Label
var _flash_until := 0.0
var _inset := 0.0
var _right_inset := 0.0
var _left_inset := 0.0
## Share of the window the headline feed may use before its lines wrap.
const FEED_SHARE := 0.55


func _init(banner: bool, dect: String) -> void:
	if banner:
		_banner = VBoxContainer.new()
		_contact = contact_line(dect)


static func contact_line(dect: String) -> String:
	return "%s   Dect: %s" % [MATRIX, dect] if dect else MATRIX


static func sans(bold: bool = false) -> Font:
	if _sans == null:
		_sans = SystemFont.new()
		_sans.font_names = PackedStringArray(["Inter", "DejaVu Sans", "sans-serif"])
		_sans_bold = FontVariation.new()
		_sans_bold.base_font = _sans
		_sans_bold.variation_embolden = 0.5
		_sans_bold.spacing_glyph = 2
	return _sans_bold if bold else _sans


static func monospace(bold: bool = false) -> Font:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = PackedStringArray(["DejaVu Sans Mono", "monospace"])
	if not bold:
		return _font
	var variation := FontVariation.new()
	variation.base_font = _font
	variation.variation_embolden = 0.8
	return variation


func _ready() -> void:
	var sensor := _sensor
	sensor.layer = -1
	sensor.add_child(_detections)
	add_child(sensor)
	_header = PanelContainer.new()
	_header.position = HEADER_AT
	_header.add_theme_stylebox_override("panel", _header_box())
	_header.mouse_filter = Control.MOUSE_FILTER_STOP
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = _label(Header.TITLE, HEADER_TITLE_SIZE, TITLE_COLOR, true)
	column.add_child(_title)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", HEADER_COLUMN_GAP)
	_grid.add_theme_constant_override("v_separation", 1)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_grid)
	_legend = _label("", HEADER_LEGEND_SIZE, SUBTITLE_COLOR)
	_legend.visible = false
	_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_legend.custom_minimum_size.x = 300.0
	column.add_child(_legend)
	_header.add_child(column)
	_header.mouse_entered.connect(func() -> void: _legend.visible = true)
	_header.mouse_exited.connect(func() -> void: _legend.visible = false)
	add_child(_header)
	_flash = _label("", 13, DetectionOverlay.ACCENT, true)
	_flash.visible = false
	add_child(_flash)

	var feed := _feed
	feed.grow_vertical = Control.GROW_DIRECTION_BEGIN
	feed.add_theme_constant_override("separation", 0)
	for i in World.MAX_HEADLINES:
		var line := _label("", 15, Color.WHITE)
		feed.add_child(line)
		_headlines.push_front(line)
	sensor.add_child(feed)

	var traffic := _traffic
	traffic.grow_vertical = Control.GROW_DIRECTION_BEGIN
	traffic.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	traffic.add_theme_constant_override("separation", 0)
	for i in World.MAX_MESSAGES:
		var line := _label("", 12, Color.WHITE)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_theme_color_override("font_shadow_color", LOG_GLOW)
		line.add_theme_constant_override("shadow_outline_size", 7)
		line.add_theme_constant_override("shadow_offset_x", 0)
		line.add_theme_constant_override("shadow_offset_y", 0)
		traffic.add_child(line)
		_messages.push_front(line)
	sensor.add_child(traffic)

	_place_bottom_feeds()

	if _banner:
		_build_banner()


## Puts a screen-space overlay (the moons' hover and click) under the feeds.
func attach_overlay(overlay: Control) -> void:
	_sensor.add_child(overlay)
	_sensor.move_child(overlay, 1)


## Shows the fleet band under the feeds; the feeds move up by its height while it is visible.
func attach_fleet(panel: FleetPanel) -> void:
	_fleet = panel
	_sensor.add_child(panel)
	_sensor.move_child(panel, 1)


## Shows the controls panel at the right edge, on this layer above everything; the traffic feed
## moves left of it.
func attach_controls(panel: ControlsPanel) -> void:
	_controls = panel
	add_child(panel)
	add_child(panel.tab)


## A short line under the header box, fading over FLASH_SECONDS: a key that was heard says so.
func flash(text: String) -> void:
	_flash.text = text
	_flash.position = Vector2(HEADER_AT.x, _header.position.y + _header.size.y + 6.0)
	_flash.visible = true
	_flash.modulate.a = 1.0
	_flash_until = Time.get_unix_time_from_system() + FLASH_SECONDS


func flashing() -> bool:
	return _flash.visible


## Shows the celestial list at the left edge under the header; the headline feed moves right of it.
func attach_list(panel: CelestialList) -> void:
	_list = panel
	add_child(panel)


func _place_bottom_feeds() -> void:
	_feed.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_feed.position += Vector2(18 + _left_inset, -18 - _inset)
	_traffic.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_traffic.position += Vector2(-18 - _right_inset, -18 - _inset)


func _build_banner() -> void:
	_banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banner.alignment = BoxContainer.ALIGNMENT_END
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", _backdrop())
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 8)
	for line in [_label(BANNER_HEADLINE, 48, BANNER_COLOR, true), _label(_contact, 24, SUBTITLE_COLOR)]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lines.add_child(line)
	panel.add_child(lines)
	_banner.add_child(panel)
	var spacer := Control.new()
	var fit_spacer := func() -> void: spacer.custom_minimum_size.y = 0.05 * get_window().size.y
	get_window().size_changed.connect(fit_spacer)
	fit_spacer.call()
	_banner.add_child(spacer)
	add_child(_banner)


func draw(world: World, transmission: Transmission, camera: Camera3D, fleet: Fleet = null, control: Dictionary = {}) -> void:
	_detections.track(world, camera)
	_fill_rows(Header.rows(Time.get_time_string_from_system(), fleet, world, transmission, control))
	var legend := Header.legend(world)
	if _legend.text != legend:
		_legend.text = legend
	var bottom := _fleet.height() if _fleet and _fleet.visible else 0.0
	var right_inset := _controls.size.x + ControlsPanel.MARGIN if _controls and _controls.visible else 0.0
	var left_inset := _list.size.x + CelestialList.MARGIN if _list and _list.visible else 0.0
	var inset := bottom
	if inset != _inset or right_inset != _right_inset or left_inset != _left_inset:
		_inset = inset
		_right_inset = right_inset
		_left_inset = left_inset
		_place_bottom_feeds()
	if _controls:
		_controls.set_inset(bottom)
	if _list:
		_list.set_inset(bottom)
	if _flash.visible:
		var left := _flash_until - Time.get_unix_time_from_system()
		_flash.modulate.a = clampf(left / FLASH_SECONDS * 2.0, 0.0, 1.0)
		_flash.visible = left > 0.0
	_fill(_headlines, world.headlines, world.time, HEADLINE_FADE, Palette.tone, world.describe, feed_width())
	_show_quiet(world)
	_fill(_messages, world.messages, world.time, MESSAGE_FADE, Palette.message, world.describe)
	if _banner:
		_banner.visible = world.banner > 0.0
		_banner.modulate.a = world.banner


## One grid row (a label, then one label per value segment) per header row, reused across frames;
## rows beyond this frame's are hidden, and the tones come from Header.TONES.
func _fill_rows(rows: Array[Dictionary]) -> void:
	while _row_labels.size() < rows.size():
		var label := _label("", HEADER_ROW_SIZE, SUBTITLE_COLOR)
		var values := HBoxContainer.new()
		values.add_theme_constant_override("separation", 0)
		values.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_grid.add_child(label)
		_grid.add_child(values)
		_row_labels.append(label)
		_row_values.append(values)
	for index in _row_labels.size():
		var label := _row_labels[index]
		var values := _row_values[index]
		if index >= rows.size():
			label.visible = false
			values.visible = false
			continue
		label.visible = true
		values.visible = true
		var entry: Dictionary = rows[index]
		if label.text != entry["label"]:
			label.text = entry["label"]
		_fill_segments(values, entry["segments"])


func _fill_segments(box: HBoxContainer, segments: Array[Dictionary]) -> void:
	while box.get_child_count() < segments.size():
		box.add_child(_label("", HEADER_ROW_SIZE, Color.WHITE))
	for index in box.get_child_count():
		var label: Label = box.get_child(index)
		if index >= segments.size():
			label.visible = false
			continue
		label.visible = true
		var part: Dictionary = segments[index]
		if label.text != part["text"]:
			label.text = part["text"]
		var tone: Color = Header.TONES.get(part["tone"], Header.TONES["text"])
		if label.get_theme_color("font_color") != tone:
			label.add_theme_color_override("font_color", tone)


## The width the headline feed has before a line wraps: its share of the window, less the panels
## at its side.
func feed_width() -> float:
	var window := get_viewport().get_visible_rect().size.x if get_viewport() else 1152.0
	return maxf(240.0, (window - _left_inset - _right_inset) * FEED_SHARE - 18.0)


func _fill(labels: Array[Label], lines: Array[Bodies.Headline], now: float, fade_time: float, color_of: Callable, describe: Callable, width: float = 0.0) -> void:
	var measure := Callable()
	if width > 0.0 and not labels.is_empty():
		var font := labels[0].get_theme_font("font")
		var size := labels[0].get_theme_font_size("font_size")
		measure = func(text: String) -> float: return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	for row in labels.size():
		var label := labels[row]
		if row >= lines.size():
			label.text = ""
			continue
		var line := lines[row]
		var text: String = describe.call(line)
		label.text = TextWrap.join(TextWrap.wrap(text, width, line.indent, measure)) if width > 0.0 else text
		var fade := maxf(1.0 - (now - line.born) / fade_time, 0.15) * (1.0 - row * 0.05)
		label.modulate = Color(color_of.call(line.tone), fade)


## The bottom line of the feed says so when no headline has come yet or every one has long faded,
## so a quiet stream never looks like a missing feed.
func _show_quiet(world: World) -> void:
	if _headlines.is_empty():
		return
	var label := _headlines[0]
	if world.headlines.is_empty():
		label.text = "no headlines yet"
	elif world.time - world.headlines[0].born > HEADLINE_FADE * QUIET_AFTER:
		label.text = "quiet for " + quiet_text(world.time - world.headlines[0].born)
	else:
		return
	label.modulate = Color(1, 1, 1, QUIET_ALPHA)


static func quiet_text(seconds: float) -> String:
	var whole := int(seconds)
	if whole < 60:
		return "%ds" % whole
	if whole < 3600:
		return "%dm" % (whole / 60)
	return "%dh%02dm" % [whole / 3600, (whole % 3600) / 60]


func _header_box() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = HEADER_FILL
	style.border_color = HEADER_EDGE
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 12
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 9
	return style


func _backdrop() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = BACKDROP
	style.set_content_margin_all(24)
	return style


func _label(text: String, size: int, color: Color, bold: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", monospace(bold))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
