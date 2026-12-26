# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FleetPanel
extends Control
## Band along the bottom: one tile per fleet host, a row per architecture, colored by state,
## a puck per running job on its host and a header with the counts. Hovering a puck or a tile names it.

const MARGIN := Vector2(18, 10)
const HEADER := 24.0
const ROW_LABEL := 70.0
const TILE := Vector2(76, 44)
const TILE_MIN_WIDTH := 28.0
const GAP := 6.0
const NAME_SIZE := 10
const ROW_HEIGHT := TILE.y + NAME_SIZE + 8.0
const PUCK := 3.5
const PUCK_GAP := 9.0
const BAR := 3.0
const STALE_AFTER := 3.0
const TITLE := "SLURM FLEET"
const BACKDROP := Color(0, 0, 0, 0.55)
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.55)
const STALE := Color("ff5d5d")
const TOOLTIP := Color(0.05, 0.05, 0.1, 0.92)

var _fleet := Fleet.new()
var _interval := 5.0
var _tiles: Array[Dictionary] = []
var _pucks: Array[Dictionary] = []
var _tooltip := ""
var _tooltip_at := Vector2.ZERO
var _second := 0


func _init(interval: float) -> void:
	_interval = interval


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_fleet(fleet: Fleet) -> void:
	_fleet = fleet
	_fleet.received = Time.get_unix_time_from_system()
	queue_redraw()


func fleet() -> Fleet:
	return _fleet


## Band height in pixels; the HUD lifts its bottom feeds by this much.
func height() -> float:
	return height_for(_fleet.groups().size())


static func height_for(rows: int) -> float:
	return MARGIN.y * 2.0 + HEADER + rows * ROW_HEIGHT


static func tile_width(available: float, columns: int) -> float:
	if columns < 1:
		return TILE.x
	return clampf((available + GAP) / columns - GAP, TILE_MIN_WIDTH, TILE.x)


static func fit_text(text: String, font: Font, font_size: int, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		return text
	var kept := text
	while kept.length() > 1 and font.get_string_size(kept + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		kept = kept.left(kept.length() - 1)
	return kept + "…"


func stale() -> bool:
	return _fleet.received == 0.0 or Time.get_unix_time_from_system() - _fleet.received > STALE_AFTER * _interval


func age_text() -> String:
	if _fleet.received == 0.0:
		return "waiting for feed"
	return "polled %ds ago" % int(Time.get_unix_time_from_system() - _fleet.received)


func _process(_delta: float) -> void:
	var mouse := get_viewport().get_mouse_position()
	var tooltip := _tooltip_under(mouse)
	var second := int(Time.get_unix_time_from_system())
	if tooltip != _tooltip or second != _second:
		_tooltip = tooltip
		_tooltip_at = mouse
		_second = second
		queue_redraw()


func _tooltip_under(mouse: Vector2) -> String:
	for puck in _pucks:
		if mouse.distance_to(puck["center"]) <= PUCK + 3.0:
			var job: Fleet.Job = puck["job"]
			return "%s · %s · %s%s" % [Fleet.short_name(job.name), Fleet.elapsed_text(job.elapsed_s), job.node, " · " + job.user if job.user else ""]
	for tile in _tiles:
		if tile["rect"].has_point(mouse):
			var host: Fleet.Host = tile["host"]
			return "%s · %s · %d/%d cpus · %d jobs" % [host.name, host.state, host.cpus_alloc, host.cpus_total, _fleet.jobs_on(host).size()]
	return ""


func _draw() -> void:
	_tiles.clear()
	_pucks.clear()
	var size := get_viewport_rect().size
	var top := size.y - height()
	draw_rect(Rect2(0, top, size.x, height()), BACKDROP)
	_draw_header(top, size.x)
	var y := top + MARGIN.y + HEADER
	for group in _fleet.groups():
		_draw_row(group, y, size.x)
		y += ROW_HEIGHT
	if _tooltip:
		_draw_tooltip()


func _draw_header(top: float, width: float) -> void:
	var baseline := top + MARGIN.y + 13.0
	var title := TITLE + (" // " + _fleet.label.to_upper() if _fleet.label else "")
	draw_string(Hud.sans(true), Vector2(MARGIN.x, baseline), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(DetectionOverlay.ACCENT, 0.95))
	var title_width := Hud.sans(true).get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(Hud.monospace(), Vector2(MARGIN.x + title_width + 16.0, baseline), _fleet.summary(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TEXT)
	var status := age_text()
	var color := DIM
	if _fleet.error:
		status = "feed error: " + _fleet.error.left(60)
		color = STALE
	elif stale():
		status = "NO FEED · " + status
		color = STALE
	draw_string(Hud.monospace(), Vector2(width - MARGIN.x - 500.0, baseline), status, HORIZONTAL_ALIGNMENT_RIGHT, 500.0, 12, color)


func _draw_row(group: Dictionary, y: float, width: float) -> void:
	var hosts: Array = group["hosts"]
	var arch: String = group["arch"]
	draw_string(Hud.monospace(), Vector2(MARGIN.x, y + TILE.y / 2.0 + 4.0), arch if arch else "?", HORIZONTAL_ALIGNMENT_LEFT, ROW_LABEL - 8.0, 12, DIM)
	var left := MARGIN.x + ROW_LABEL
	var tile_w := tile_width(width - left - MARGIN.x, hosts.size())
	for index in hosts.size():
		var host: Fleet.Host = hosts[index]
		_draw_tile(host, Rect2(left + index * (tile_w + GAP), y, tile_w, TILE.y))


func _draw_tile(host: Fleet.Host, rect: Rect2) -> void:
	var color := Palette.fleet(host.state)
	draw_rect(rect, Palette.shade(color, 0.3))
	draw_rect(rect, color, false, 1.5)
	if host.cpus_total > 0:
		var fraction := clampf(float(host.cpus_alloc) / host.cpus_total, 0.0, 1.0)
		draw_rect(Rect2(rect.position.x + 2.0, rect.end.y - BAR - 2.0, (rect.size.x - 4.0) * fraction, BAR), color)
	var per_row := maxi(1, int((rect.size.x - 8.0) / PUCK_GAP))
	var jobs := _fleet.jobs_on(host)
	for index in jobs.size():
		var center := rect.position + Vector2(7.0 + (index % per_row) * PUCK_GAP, 9.0 + (index / per_row) * PUCK_GAP)
		if center.y > rect.end.y - BAR - 8.0:
			draw_string(Hud.monospace(), Vector2(center.x - 3.0, center.y - 2.0), "+%d" % (jobs.size() - index), HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, TEXT)
			break
		draw_circle(center, PUCK, Palette.PROGRESS)
		_pucks.append({"center": center, "job": jobs[index]})
	draw_string(Hud.monospace(), Vector2(rect.position.x, rect.end.y + NAME_SIZE + 3.0), fit_text(host.name, Hud.monospace(), NAME_SIZE, rect.size.x), HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, TEXT)
	_tiles.append({"rect": rect, "host": host})


func _draw_tooltip() -> void:
	var font := Hud.monospace()
	var text_size := font.get_string_size(_tooltip, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	var box := Rect2(_tooltip_at + Vector2(12.0, -text_size.y - 18.0), text_size + Vector2(16.0, 10.0))
	box.position.x = minf(box.position.x, get_viewport_rect().size.x - box.size.x - 4.0)
	draw_rect(box, TOOLTIP)
	draw_rect(box, Color(DetectionOverlay.ACCENT, 0.6), false, 1.0)
	draw_string(font, box.position + Vector2(8.0, text_size.y + 1.0), _tooltip, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
