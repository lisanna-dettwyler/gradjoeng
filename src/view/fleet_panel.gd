# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FleetPanel
extends Control
## Band along the bottom: one tile per fleet host, a row per architecture (wrapping onto more
## rows once the tiles would get narrower than TILE_MIN_WIDTH, so every host keeps a readable
## name), colored by state, a pulsing puck per running job on its host, a glow on tiles whose
## load just changed, and a header with the counts, a start/finish meter with a sparkline, the
## activity ring's legend when the window has room, and a heartbeat dot for the feed.
## Hovering a puck or a tile names it; a click on a tile selects its host.

signal host_selected(name: String)
## The strip's toggle was clicked: the band moves on as `b` would (details, then hidden).
signal cycle_requested

const MARGIN := Vector2(14, 8)
const HEADER := 20.0
const ROW_LABEL := 52.0
const TILE := Vector2(64, 36)
## The narrowest tile that still carries its host's name; below it (down to TILE_FLOOR, when the
## rows would pass MAX_ROWS otherwise) the name is read by hovering.
const TILE_MIN_WIDTH := 40.0
const TILE_FLOOR := 20.0
const MAX_ROWS := 3
const GAP := 5.0
const NAME_SIZE := 9
const ROW_HEIGHT := TILE.y + NAME_SIZE + 8.0
const PUCK := 3.5
const PUCK_GAP := 9.0
const PUCK_PULSE := 0.9
const PUCK_RATE := 3.0
const BAR := 3.0
const BADGE := 8.0
const STALE_AFTER := 3.0
const BLINK := 0.6
const SPARK := Vector2(60, 10)
const TITLE := "SLURM FLEET"
const BACKDROP := Color(0, 0, 0, 0.55)
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.55)
const STALE := Color("ff5d5d")
## The feed's own staleness: a calm tone, not the red of a feed that answers nothing.
const CALM := Color(0.95, 0.85, 0.6, 0.85)
const TOOLTIP := Color(0.05, 0.05, 0.1, 0.92)
const TOOLTIP_SIZE := 10
const QUIET_STATES := ["drain", "down", "other"]
const QUIET := 0.45
## Rows a list in a tooltip shows before its "+N more" tail, the rows a whole tooltip may have, and
## the columns a single row may run before it wraps: a hover is a bounded panel, never one long line.
const LIST_ROWS := 12
const TOOLTIP_ROWS := 20
const WRAP_COLUMNS := 56

var _fleet := Fleet.new()
var _activity := FleetActivity.new()
var _interval := 5.0
var _outage := 0.0
var _tiles: Array[Dictionary] = []
## Fitted tile names by name and width (_name_text).
var _names := {}
const NAME_CACHE := 1024
var _pucks: Array[Dictionary] = []
var _tooltip: Array[Dictionary] = []
var _tooltip_at := Vector2.ZERO
## Whether the host tiles show under the strip; by default the band is the one-line strip alone.
var details := false
var _toggle_rect := Rect2()
var _strip_rect := Rect2()


func _init(interval: float) -> void:
	_interval = interval


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_fleet(fleet: Fleet) -> void:
	_fleet = fleet
	_fleet.received = Time.get_unix_time_from_system()
	_activity.observe(fleet, _fleet.received)
	queue_redraw()


## Seconds the feed has failed to answer; 0 clears it.
func show_outage(seconds: float) -> void:
	_outage = seconds


func fleet() -> Fleet:
	return _fleet


func activity() -> FleetActivity:
	return _activity


## Band height in pixels; the HUD lifts its bottom feeds by this much. The strip alone until the
## details are open; then a row per architecture, more where its tiles wrap.
func height() -> float:
	return height_for(rows_of(_fleet, _width()) if details else 0)


func _width() -> float:
	return get_viewport_rect().size.x if is_inside_tree() else 1152.0


## The strip's badges: one per host state present, in the fleet's state order, {state, count, color}.
static func badges(fleet: Fleet) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var by_state := fleet.counts()
	for state in Fleet.STATES:
		if by_state.has(state):
			result.append({"state": state, "count": int(by_state[state]), "color": Palette.fleet(state)})
	return result


static func meter_short(started: int, finished: int) -> String:
	return "+%d −%d" % [started, finished]


## The strip's toggle names the key and what it does next: the host tiles, then hiding the band.
static func toggle_text(open: bool) -> String:
	return "▾ b hide" if open else "▸ b details"


## Whether the feed is answering on time with something to show (then the strip shows the dot alone).
func healthy(now: float) -> bool:
	return _outage <= 0.0 and _fleet.error.is_empty() and not _fleet.stale and not stale() and now - _fleet.received >= 0.0


## The strip's hover: the counts in words, the meter, the feed's age.
func strip_tooltip(now: float) -> Array[Dictionary]:
	return [{"text": _fleet.summary(), "dim": false},
		{"text": meter_text(_activity.started_per_minute(now), _activity.finished_per_minute(now), _fleet.running_jobs().size()), "dim": true},
		{"text": age_text(), "dim": true}]


static func height_for(rows: int) -> float:
	return MARGIN.y * 2.0 + HEADER + rows * ROW_HEIGHT


static func tile_width(available: float, columns: int) -> float:
	if columns < 1:
		return TILE.x
	return clampf((available + GAP) / columns - GAP, TILE_FLOOR, TILE.x)


## The tiles per row for `count` hosts in `available` pixels: all on one row while each keeps
## TILE_MIN_WIDTH, else as many rows as that takes, the hosts spread evenly over them; past
## MAX_ROWS the tiles narrow (to TILE_FLOOR at the least, nameless) so the band keeps its height
## and the view its room.
static func columns_for(available: float, count: int) -> int:
	if count < 1:
		return 0
	var most := maxi(1, floori((available + GAP) / (TILE_MIN_WIDTH + GAP)))
	if count <= most:
		return count
	var rows := ceili(float(count) / most)
	if rows > MAX_ROWS:
		var tight := maxi(1, floori((available + GAP) / (TILE_FLOOR + GAP)))
		rows = maxi(MAX_ROWS, ceili(float(count) / tight))
	return ceili(float(count) / rows)


static func rows_for(available: float, count: int) -> int:
	var columns := columns_for(available, count)
	return ceili(float(count) / columns) if columns > 0 else 0


## The rows every architecture's tiles take together in a band `width` wide.
static func rows_of(fleet: Fleet, width: float) -> int:
	var rows := 0
	for group in fleet.groups():
		rows += maxi(1, rows_for(width - MARGIN.x - ROW_LABEL - MARGIN.x, group["hosts"].size()))
	return rows


## The legend of the moons' activity rings: a swatch and a word per state (down and failed share a colour).
static func legend() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for state in FleetMoons.ACTIVITY_ORDER:
		if state == "failed":
			continue
		result.append({"state": state, "word": state, "color": FleetMoons.ACTIVITY_COLORS[state]})
	return result


static func fit_text(text: String, font: Font, font_size: int, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		return text
	var kept := text
	while kept.length() > 1 and font.get_string_size(kept + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		kept = kept.left(kept.length() - 1)
	return kept + "…"


static func meter_text(started: int, finished: int, running: int) -> String:
	return "+%d/-%d per min · %d running" % [started, finished, running]


## Points of a sparkline over the trail, left to right, scaled into a box of the given size.
static func sparkline(trail: PackedInt32Array, size: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	if trail.size() < 2:
		return points
	var top := 1
	for value in trail:
		top = maxi(top, value)
	for index in trail.size():
		points.append(Vector2(size.x * index / (trail.size() - 1), size.y - size.y * trail[index] / top))
	return points


func stale() -> bool:
	return _fleet.received == 0.0 or Time.get_unix_time_from_system() - _fleet.received > STALE_AFTER * _interval


func age_text() -> String:
	if _outage > 0.0:
		return "reconnecting %ds" % int(_outage)
	if _fleet.received == 0.0:
		return "waiting for feed"
	var age := int(Time.get_unix_time_from_system() - _fleet.received)
	return "stale %ds" % age if stale() else "polled %ds ago" % age


## The status at the header's right: the feed's age, or `reconnecting` while it answers nothing,
## `feed error` while it answers with nothing to show, `fleet stale Ns` (calm) while the feed itself
## says its snapshot is old, `stale` while its answers stop coming.
func status_line(now: float) -> Dictionary:
	var status := age_text()
	var color := DIM
	var dot := TelemetryPanel.NOMINAL
	if _outage > 0.0:
		color = STALE
		dot = TelemetryPanel.DEGRADED
	elif _fleet.error:
		status = "feed error: " + _fleet.error.left(60)
		color = STALE
		dot = TelemetryPanel.DEGRADED
	elif _fleet.stale:
		status = FleetHealth.marker(_fleet)
		color = CALM
		dot = DIM
	elif stale():
		color = STALE
		dot = DIM
	elif now - _fleet.received < BLINK:
		dot = Color.WHITE.lerp(TelemetryPanel.NOMINAL, (now - _fleet.received) / BLINK)
	return {"text": status, "color": color, "dot": dot}


func _process(_delta: float) -> void:
	if not visible:
		return
	var mouse := get_viewport().get_mouse_position()
	var tooltip := _tooltip_under(mouse)
	if tooltip != _tooltip:
		_tooltip = tooltip
		_tooltip_at = mouse
	queue_redraw()


## Tooltip lines of a job puck: the job, then what it builds when the feed knows, or else what it
## does, every list one item per row.
static func job_tooltip(job: Fleet.Job) -> Array[Dictionary]:
	var lines: Array[Dictionary] = [{"text": "%s · %s · %s%s" % [Fleet.short_name(job.name), job.node, Fleet.elapsed_text(job.elapsed_s), " · " + job.user if job.user else ""], "dim": false}]
	if job.building_kind != "live" and job.activity:
		lines.append_array(activity_lines(job.activity, job.activity_kind))
	if job.building_kind == "":
		return bounded(lines)
	if job.building.is_empty():
		if not job.activity:
			lines.append({"text": "no build running" + (" · log %s" % size_text(job.log_bytes) if job.log_bytes > 0 else ""), "dim": true})
		return bounded(lines)
	lines.append_array(build_lines(job.building, job.building_more, "building now:" if job.building_kind == "live" else "last started:"))
	return bounded(lines)


static func build_lines(names: PackedStringArray, more: int, heading: String) -> Array[Dictionary]:
	return list_lines(heading, names, more)


## A heading row, then one row per item up to LIST_ROWS, then "+N more" for the rest (the items
## folded here plus `more`, the ones the feed already left out).
static func list_lines(heading: String, items: PackedStringArray, more: int = 0) -> Array[Dictionary]:
	var lines: Array[Dictionary] = [{"text": heading, "dim": true}]
	var shown := mini(items.size(), LIST_ROWS)
	for index in shown:
		lines.append({"text": items[index], "dim": false})
	var rest := items.size() - shown + more
	if rest > 0:
		lines.append({"text": "+%d more" % rest, "dim": true})
	return lines


## The feed's activity line as rows: `copying in: a, b, c (+8) · 2 derivations` becomes the heading,
## one item per row, `+8 more` and the suffix as its own dim row. A text without items (`waiting for
## its output · …`, an error) stays one row, wrapped when long.
static func activity_lines(activity: String, kind: String = "") -> Array[Dictionary]:
	var colon := activity.find(": ")
	if kind == "error" or colon < 0:
		return wrapped([{"text": activity, "dim": false}])
	var heading := activity.substr(0, colon + 1)
	var rest := activity.substr(colon + 2)
	var suffix := ""
	var dot := rest.find(" · ")
	if dot >= 0:
		suffix = rest.substr(dot + 3)
		rest = rest.substr(0, dot)
	var more := 0
	var folded := RegEx.create_from_string("\\s*\\(\\+(\\d+)\\)$").search(rest)
	if folded:
		more = int(folded.get_string(1))
		rest = rest.substr(0, folded.get_start())
	var items := PackedStringArray()
	for item in rest.split(", ", false):
		items.append(item.strip_edges())
	var lines := list_lines(heading, items, more)
	if suffix:
		lines.append({"text": suffix, "dim": true})
	return lines


## Rows longer than WRAP_COLUMNS break at spaces into several rows of the same tone.
static func wrapped(lines: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for line in lines:
		var text: String = line["text"]
		while text.length() > WRAP_COLUMNS:
			var cut := text.rfind(" ", WRAP_COLUMNS)
			if cut <= 0:
				cut = WRAP_COLUMNS
			result.append({"text": text.substr(0, cut).strip_edges(), "dim": line["dim"]})
			text = text.substr(cut).strip_edges()
		result.append({"text": text, "dim": line["dim"]})
	return result


## At most TOOLTIP_ROWS rows: the tail folds into one "+N more" row.
static func bounded(lines: Array[Dictionary]) -> Array[Dictionary]:
	if lines.size() <= TOOLTIP_ROWS:
		return lines
	var kept := lines.slice(0, TOOLTIP_ROWS - 1)
	kept.append({"text": "+%d more" % (lines.size() - kept.size()), "dim": true})
	return kept


## The room the swatches of a tooltip's lines take (0 without one).
static func swatch_width(lines: Array[Dictionary]) -> float:
	for line in lines:
		if line.has("color"):
			return BADGE + 5.0
	return 0.0


static func size_text(bytes: int) -> String:
	if bytes < 1000:
		return "%d B" % bytes
	if bytes < 1000000:
		return "%d kB" % (bytes / 1000)
	return "%.1f MB" % (bytes / 1000000.0)


func _tooltip_under(mouse: Vector2) -> Array[Dictionary]:
	if _strip_rect.has_point(mouse) and not _toggle_rect.has_point(mouse) and not _fleet.hosts.is_empty():
		return strip_tooltip(Time.get_unix_time_from_system())
	for puck in _pucks:
		if mouse.distance_to(puck["center"]) <= PUCK + 3.0:
			return job_tooltip(puck["job"])
	for tile in _tiles:
		if tile["rect"].has_point(mouse):
			var host: Fleet.Host = tile["host"]
			var jobs := _fleet.jobs_on(host)
			return host_tooltip(host, jobs.size(), FleetMoons.activity_shares(host, jobs))
	return []


## Tooltip lines of a host tile: the host, its ring's arcs (a swatch, the state and its share
## each, `ring` the shares when given), what it does when nothing builds, then what it builds or
## built last.
static func host_tooltip(host: Fleet.Host, jobs: int, ring: PackedFloat32Array = PackedFloat32Array()) -> Array[Dictionary]:
	var lines: Array[Dictionary] = [{"text": "%s · %s · %d/%d cpus · %d jobs" % [host.name, host.state, host.cpus_alloc, host.cpus_total, jobs], "dim": false}]
	for arc in FleetMoons.activity_legend(ring):
		lines.append({"text": "%s %d%%" % [arc["word"], roundi(arc["share"] * 100.0)], "dim": false, "color": arc["color"]})
	if host.building_kind != "live" and host.activity:
		lines.append_array(activity_lines(host.activity, host.activity_kind))
	if host.building.is_empty():
		return bounded(lines)
	lines.append_array(build_lines(host.building, host.building_more, "building now:" if host.building_kind == "live" else "built last:"))
	return bounded(lines)


func _draw() -> void:
	_tiles.clear()
	_pucks.clear()
	var now := Time.get_unix_time_from_system()
	var size := get_viewport_rect().size
	var top := size.y - height()
	draw_rect(Rect2(0, top, size.x, height()), BACKDROP)
	_draw_header(top, size.x, now)
	if details:
		var y := top + MARGIN.y + HEADER
		for group in _fleet.groups():
			_draw_row(group, y, size.x, now)
			y += ROW_HEIGHT * maxi(1, rows_for(size.x - MARGIN.x - ROW_LABEL - MARGIN.x, group["hosts"].size()))
	if _tooltip:
		_draw_tooltip()


## The strip: the title, a badge per host state (a square in the state's colour and the count), the
## running jobs as a puck and the pending ones as a hollow dot with their counts, the jobs started
## and finished per minute with the sparkline of the running count; at the right the details
## toggle and the heartbeat dot, with the feed's trouble in words only while there is some. A
## fleet without a node says so in words.
func _draw_header(top: float, width: float, now: float) -> void:
	var baseline := top + MARGIN.y + 11.0
	_strip_rect = Rect2(0.0, top, width, MARGIN.y + HEADER)
	var title := TITLE + (" // " + _fleet.label.to_upper() if _fleet.label else "")
	draw_string(Hud.sans(true), Vector2(MARGIN.x, baseline), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(DetectionOverlay.ACCENT, 0.95))
	var x := MARGIN.x + Hud.sans(true).get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0
	if _fleet.hosts.is_empty():
		draw_string(Hud.monospace(), Vector2(x, baseline), _fleet.summary(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT)
		x += Hud.monospace().get_string_size(_fleet.summary(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 18.0
	else:
		x = _draw_badges(x, baseline)
	var meter := meter_short(_activity.started_per_minute(now), _activity.finished_per_minute(now))
	draw_string(Hud.monospace(), Vector2(x, baseline), meter, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Palette.PROGRESS)
	x += Hud.monospace().get_string_size(meter, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 8.0
	var points := sparkline(_activity.trail, SPARK)
	if points.size() >= 2:
		var origin := Vector2(x, baseline - SPARK.y)
		for index in points.size():
			points[index] += origin
		draw_polyline(points, Color(Palette.PROGRESS, 0.8), 1.0, true)
	var right := width - MARGIN.x
	var toggle := toggle_text(details)
	var toggle_width := Hud.monospace().get_string_size(toggle, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	_toggle_rect = Rect2(right - toggle_width - 6.0, top + MARGIN.y - 2.0, toggle_width + 12.0, HEADER)
	draw_string(Hud.monospace(), Vector2(right - toggle_width, baseline), toggle, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(DetectionOverlay.ACCENT, 0.9))
	right -= toggle_width + 22.0
	var line := status_line(now)
	var dot: Color = line["dot"]
	draw_circle(Vector2(right - 4.0, baseline - 4.0), 3.0 + (1.5 if now - _fleet.received < BLINK and not stale() else 0.0), dot)
	if not healthy(now):
		draw_string(Hud.monospace(), Vector2(right - 14.0 - 500.0, baseline), line["text"], HORIZONTAL_ALIGNMENT_RIGHT, 500.0, 10, line["color"])
	elif details:
		_draw_legend(x + SPARK.x + 24.0, right - 14.0, baseline)


## The ring legend between `left` and `right` on the baseline, right-aligned, only when it fits.
func _draw_legend(left: float, right: float, baseline: float) -> void:
	var font := Hud.monospace()
	var entries := legend()
	var width := 0.0
	for entry in entries:
		width += BADGE + 4.0 + font.get_string_size(entry["word"], HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 10.0
	if right - left < width:
		return
	var x := right - width
	for entry in entries:
		draw_rect(Rect2(x, baseline - 8.0, BADGE, BADGE), entry["color"])
		x += BADGE + 4.0
		draw_string(font, Vector2(x, baseline), entry["word"], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, DIM)
		x += font.get_string_size(entry["word"], HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 10.0


## The badges from x along the baseline; the x after them.
func _draw_badges(x: float, baseline: float) -> float:
	var font := Hud.monospace()
	for badge in badges(_fleet):
		draw_rect(Rect2(x, baseline - 8.5, BADGE, BADGE), badge["color"])
		x += BADGE + 4.0
		var count := str(badge["count"])
		draw_string(font, Vector2(x, baseline), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT)
		x += font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0
	x += 6.0
	draw_circle(Vector2(x + PUCK, baseline - 4.5), PUCK, Palette.PROGRESS)
	x += PUCK * 2.0 + 4.0
	var running := str(_fleet.running_jobs().size())
	draw_string(font, Vector2(x, baseline), running, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT)
	x += font.get_string_size(running, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0
	var pending := _fleet.pending_jobs()
	if pending > 0:
		draw_arc(Vector2(x + PUCK, baseline - 4.5), PUCK, 0.0, TAU, 24, DIM, 1.0)
		x += PUCK * 2.0 + 4.0
		var waiting := str(pending)
		draw_string(font, Vector2(x, baseline), waiting, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DIM)
		x += font.get_string_size(waiting, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0
	return x + 8.0


func _draw_row(group: Dictionary, y: float, width: float, now: float) -> void:
	var hosts: Array = group["hosts"]
	var arch: String = group["arch"]
	draw_string(Hud.monospace(), Vector2(MARGIN.x, y + TILE.y / 2.0 + 4.0), arch if arch else "?", HORIZONTAL_ALIGNMENT_LEFT, ROW_LABEL - 8.0, 10, DIM)
	for tile in row_tiles(hosts, width, y):
		_draw_tile(tile["host"], tile["rect"], now)


## The host tiles of a fleet in a band `width` wide whose top edge is at `top`: {rect, host} in the
## band's own (viewport) coordinates, the same rects `_draw` paints, row by row.
static func tiles_of(fleet: Fleet, width: float, top: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var y := top + MARGIN.y + HEADER
	for group in fleet.groups():
		result.append_array(row_tiles(group["hosts"], width, y))
		y += ROW_HEIGHT * maxi(1, rows_for(width - MARGIN.x - ROW_LABEL - MARGIN.x, group["hosts"].size()))
	return result


## An architecture's tiles, a host each, left to right after the row label, wrapping onto the
## next row (ROW_HEIGHT down) once a row holds columns_for() of them.
static func row_tiles(hosts: Array, width: float, y: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var left := MARGIN.x + ROW_LABEL
	var columns := columns_for(width - left - MARGIN.x, hosts.size())
	var tile_w := tile_width(width - left - MARGIN.x, columns)
	for index in hosts.size():
		var row := index / columns if columns > 0 else 0
		var column := index % columns if columns > 0 else 0
		result.append({"rect": Rect2(left + column * (tile_w + GAP), y + row * ROW_HEIGHT, tile_w, TILE.y), "host": hosts[index]})
	return result


## The host whose tile holds `point` ("" when none).
static func host_in(tiles: Array[Dictionary], point: Vector2) -> String:
	for tile in tiles:
		if tile["rect"].has_point(point):
			return tile["host"].name
	return ""


func host_at(point: Vector2) -> String:
	if not details:
		return ""
	var size := get_viewport_rect().size
	return host_in(tiles_of(_fleet, size.x, size.y - height()), point)


## Whether a point lies on the band.
func covers(point: Vector2) -> bool:
	return visible and point.y >= get_viewport_rect().size.y - height()


## A click on the strip's toggle does what `b` does next (the details, then hiding the band); a click
## on a host tile selects it: the camera follows its moon and the controls take it.
func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _toggle_rect.has_point(event.position):
		get_viewport().set_input_as_handled()
		cycle_requested.emit()
		queue_redraw()
		return
	var name := host_at(event.position)
	if name:
		get_viewport().set_input_as_handled()
		host_selected.emit(name)


func _draw_tile(host: Fleet.Host, rect: Rect2, now: float) -> void:
	var quiet := host.state in QUIET_STATES
	var color := Palette.fleet(host.state)
	var pulse := _activity.host_pulse(host.name, now)
	var dim := FleetHealth.DIM if _fleet.stale else 1.0
	var alpha := (QUIET if quiet else 1.0) * dim
	draw_rect(rect, Color(Palette.shade(color, 0.3 + 0.25 * pulse), alpha))
	draw_rect(rect, Color(color, alpha), false, 1.5 + 2.0 * pulse)
	if host.cpus_total > 0:
		var fraction := clampf(float(host.cpus_alloc) / host.cpus_total, 0.0, 1.0)
		draw_rect(Rect2(rect.position.x + 2.0, rect.end.y - BAR - 2.0, (rect.size.x - 4.0) * fraction, BAR), Color(color, alpha))
	var per_row := maxi(1, int((rect.size.x - 8.0) / PUCK_GAP))
	var jobs := _fleet.jobs_on(host)
	for index in jobs.size():
		var center := rect.position + Vector2(7.0 + (index % per_row) * PUCK_GAP, 9.0 + (index / per_row) * PUCK_GAP)
		if center.y > rect.end.y - BAR - 8.0:
			draw_string(Hud.monospace(), Vector2(center.x - 3.0, center.y - 2.0), "+%d" % (jobs.size() - index), HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, TEXT)
			break
		var beat := 0.5 + 0.5 * sin(now * PUCK_RATE + index * 1.7 + rect.position.x * 0.05)
		var puck_alpha := (0.55 + 0.45 * beat) * (QUIET if quiet else 1.0) * dim
		draw_circle(center, PUCK + PUCK_PULSE * beat, Color(Palette.PROGRESS, puck_alpha))
		_pucks.append({"center": center, "job": jobs[index]})
	if rect.size.x >= TILE_MIN_WIDTH:
		draw_string(Hud.monospace(), Vector2(rect.position.x, rect.end.y + NAME_SIZE + 3.0), _name_text(host.name, rect.size.x), HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, Color(TEXT, alpha))
	_tiles.append({"rect": rect, "host": host})


## A host's name fitted to its tile, measured once per name and tile width (the band draws every
## tile every frame).
func _name_text(name: String, width: float) -> String:
	var key := "%s|%d" % [name, int(width)]
	if not _names.has(key):
		if _names.size() >= NAME_CACHE:
			_names.clear()
		_names[key] = fit_text(name, Hud.monospace(), NAME_SIZE, width)
	return _names[key]


func _draw_tooltip() -> void:
	var font := Hud.monospace()
	var row := font.get_height(TOOLTIP_SIZE) + 2.0
	var width := 0.0
	for line in _tooltip:
		width = maxf(width, font.get_string_size(line["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, TOOLTIP_SIZE).x)
	var text_size := Vector2(width + swatch_width(_tooltip), row * _tooltip.size())
	var box := Rect2(_tooltip_at + Vector2(12.0, -text_size.y - 18.0), text_size + Vector2(14.0, 8.0))
	box.position.x = minf(box.position.x, get_viewport_rect().size.x - box.size.x - 4.0)
	box.position.y = maxf(box.position.y, 4.0)
	draw_rect(box, TOOLTIP)
	draw_rect(box, Color(DetectionOverlay.ACCENT, 0.6), false, 1.0)
	draw_tooltip_lines(self, font, box, row, _tooltip)


## The lines of a tooltip in its box: a line with a `color` carries a swatch of it before its text.
static func draw_tooltip_lines(canvas: CanvasItem, font: Font, box: Rect2, row: float, lines: Array[Dictionary]) -> void:
	for index in lines.size():
		var line: Dictionary = lines[index]
		var at := box.position + Vector2(7.0, row * (index + 1) - 1.0)
		if line.has("color"):
			canvas.draw_rect(Rect2(at.x, at.y - 8.0, BADGE, BADGE), line["color"])
			at.x += BADGE + 5.0
		canvas.draw_string(font, at, line["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, TOOLTIP_SIZE, DIM if line["dim"] else TEXT)
