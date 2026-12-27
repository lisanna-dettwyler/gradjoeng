# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name HostCard
extends Control
## The controls panel's card for a slurm node, drawn rather than written: one caption (name in the
## state's colour, state, partition, a mark while the server holds it selected), then a row per
## fact with a short label at the left and the value at the right: a cpu bar, a pip per job, the
## disk bar, the partition's hosts as tiles (this one outlined), the gate's slots (busy, idle,
## coming up to the target, the min mark), the pending queue as pips, HOLD / PAUSED badges only
## when set, the gate's trouble, and the newest inspect as a dot (the server's lines in the
## tooltip). Data from HostFacts.

const ROW := 15.0
const LABEL_WIDTH := 34.0
const VALUE_WIDTH := 58.0
const BAR_HEIGHT := 7.0
const TILE := 8.0
const PIP := 2.5
const GAP := 2.0
const MAX_CELLS := 24
const FONT_SIZE := 9
const BACK := Color(1, 1, 1, 0.1)
const COMING := Color(1, 1, 1, 0.22)

var data := {}
var inspection := {}
var selected := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	visible = false


func show_host(p_data: Dictionary, p_inspection: Dictionary = {}, p_selected: bool = false) -> void:
	data = p_data
	inspection = p_inspection
	selected = p_selected
	custom_minimum_size = Vector2(0.0, rows_of(data, inspection) * ROW + 2.0)
	tooltip_text = "\n".join(PackedStringArray(inspection.get("lines", []))) if not inspection.is_empty() else ""
	queue_redraw()


## The rows the card draws for this data: the caption, cpu, jobs, pool always; disk when known;
## slots and queue with the gate's numbers; the flags row only when a hold or a pause is on; the
## gate's trouble and the inspect when there is one.
static func rows_of(p_data: Dictionary, p_inspection: Dictionary) -> int:
	if p_data.is_empty():
		return 0
	var rows := 4
	if int(p_data.get("disk_pct", -1)) >= 0:
		rows += 1
	var gate: Dictionary = p_data.get("gate", {})
	if not gate.is_empty():
		rows += 2
		if flags_of(gate).size() > 0:
			rows += 1
	if str(p_data.get("gate_status", "")):
		rows += 1
	if not p_inspection.is_empty():
		rows += 1
	return rows


## The badges the gate's flags earn: HOLD with its end, PAUSED.
static func flags_of(gate: Dictionary) -> Array[String]:
	var flags: Array[String] = []
	var hold: Variant = gate.get("hold_until")
	if (hold is float or hold is int) and float(hold) > 0.0:
		flags.append("HOLD until %s" % Topology.clock(float(hold)))
	if gate.get("paused", false) is bool and gate.get("paused", false):
		flags.append("PAUSED")
	return flags


static func _number(gate: Dictionary, key: String) -> int:
	var value: Variant = gate.get(key)
	return int(value) if value is float or value is int else 0


func _draw() -> void:
	if data.is_empty():
		return
	var font := Hud.monospace()
	var bold := Hud.monospace(true)
	var width := size.x
	var y := 0.0
	var state := str(data.get("state", "other"))
	var state_color := Palette.fleet(state)
	# the caption
	var name := str(data.get("name", ""))
	draw_rect(Rect2(0.0, y + 3.0, TILE, TILE), state_color)
	draw_string(bold, Vector2(TILE + 5.0, y + 11.0), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, state_color)
	var after := TILE + 5.0 + bold.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 6.0
	var caption := "%s · %s" % [state, str(data.get("partition", ""))]
	if data.get("dispatcher", ""):
		caption += " · via %s" % data["dispatcher"]
	draw_string(font, Vector2(after, y + 11.0), caption, HORIZONTAL_ALIGNMENT_LEFT, int(width - after - (56.0 if selected else 0.0)), FONT_SIZE, ControlsPanel.DIM)
	if selected:
		_badge(Vector2(width - 54.0, y + 2.0), "SELECTED", DetectionOverlay.ACCENT)
	y += ROW
	# cpu
	var total := int(data.get("cpus_total", 0))
	var used := int(data.get("cpus_alloc", 0))
	_label(y, "cpu")
	_bar(y, float(used) / maxi(total, 1), Palette.cpu(100.0 * used / maxi(total, 1)))
	_value(y, "%d/%d" % [used, total])
	y += ROW
	# jobs
	var jobs := int(data.get("jobs", 0))
	_label(y, "jobs")
	_pips(y, jobs, Palette.fleet("allocated"))
	_value(y, str(jobs))
	y += ROW
	# disk
	var disk := int(data.get("disk_pct", -1))
	if disk >= 0:
		_label(y, "disk")
		_bar(y, disk / 100.0, Header.TONES["warn"] if disk >= 75 else Palette.fleet("idle"))
		_value(y, "%d%%" % disk)
		y += ROW
	# the pool's hosts
	var pool: Array = data.get("pool", [])
	_label(y, "pool")
	var own := int(data.get("own", -1))
	for index in mini(pool.size(), MAX_CELLS):
		var rect := Rect2(LABEL_WIDTH + index * (TILE + GAP), y + 3.0, TILE, TILE)
		draw_rect(rect, Palette.fleet(str(pool[index])))
		if index == own:
			draw_rect(rect.grow(1.0), DetectionOverlay.ACCENT, false, 1.0)
	_value(y, "%d hosts" % pool.size())
	y += ROW
	# the gate
	var gate: Dictionary = data.get("gate", {})
	if not gate.is_empty():
		var cap := maxi(_number(gate, "max"), maxi(_number(gate, "replicas"), _number(gate, "target")))
		var busy := _number(gate, "busy")
		var replicas := _number(gate, "replicas")
		var target := _number(gate, "target")
		var floor_ := _number(gate, "min")
		_label(y, "slots")
		for index in mini(cap, MAX_CELLS):
			var rect := Rect2(LABEL_WIDTH + index * (TILE + GAP), y + 3.0, TILE, TILE)
			if index < busy:
				draw_rect(rect, Palette.fleet("allocated"))
			elif index < replicas:
				draw_rect(rect, Palette.fleet("idle"))
			elif index < target:
				draw_rect(rect, COMING, false, 1.0)
			else:
				draw_rect(rect, BACK)
			if index == floor_ - 1 and floor_ > 0:
				draw_rect(Rect2(rect.position.x, rect.end.y + 1.0, TILE, 1.0), ControlsPanel.TEXT)
		var tick_x := LABEL_WIDTH + target * (TILE + GAP) - GAP / 2.0
		draw_line(Vector2(tick_x, y + 1.0), Vector2(tick_x, y + 3.0 + TILE + 1.0), DetectionOverlay.ACCENT, 1.0)
		_value(y, "%d/%d → %d" % [replicas, cap, target])
		y += ROW
		var pending := _number(gate, "pending_jobs")
		_label(y, "queue")
		_pips(y, pending, Palette.state("queued"))
		_value(y, "%d · %d cpus" % [pending, _number(gate, "pending_cpus")])
		y += ROW
		var flags := flags_of(gate)
		if flags.size() > 0:
			var x := LABEL_WIDTH
			for flag in flags:
				x += _badge(Vector2(x, y + 2.0), flag, Header.TONES["warn"]) + 6.0
			y += ROW
	var trouble := str(data.get("gate_status", ""))
	if trouble:
		_label(y, "gate")
		draw_circle(Vector2(LABEL_WIDTH + 4.0, y + 7.0), 3.0, Header.TONES["warn"])
		draw_string(font, Vector2(LABEL_WIDTH + 12.0, y + 11.0), trouble, HORIZONTAL_ALIGNMENT_LEFT, int(width - LABEL_WIDTH - 12.0), FONT_SIZE, ControlsPanel.DIM)
		y += ROW
	if not inspection.is_empty():
		_label(y, "pod")
		var ok: bool = inspection.get("ok", false)
		draw_circle(Vector2(LABEL_WIDTH + 4.0, y + 7.0), 3.0, Header.TONES["good"] if ok else Header.TONES["bad"])
		var lines: Array = Array(inspection.get("lines", []))
		var summary := str(inspection.get("summary", "")) if inspection.get("summary", "") else (str(lines[0]) if lines.size() > 0 else "")
		var text := "%s · %s" % [str(inspection.get("at", "")), summary] if summary else str(inspection.get("at", ""))
		draw_string(font, Vector2(LABEL_WIDTH + 12.0, y + 11.0), text, HORIZONTAL_ALIGNMENT_LEFT, int(width - LABEL_WIDTH - 12.0), FONT_SIZE, ControlsPanel.TEXT)


func _label(y: float, text: String) -> void:
	draw_string(Hud.monospace(), Vector2(0.0, y + 11.0), text, HORIZONTAL_ALIGNMENT_LEFT, int(LABEL_WIDTH), FONT_SIZE, ControlsPanel.DIM)


func _value(y: float, text: String) -> void:
	draw_string(Hud.monospace(), Vector2(size.x - VALUE_WIDTH, y + 11.0), text, HORIZONTAL_ALIGNMENT_RIGHT, int(VALUE_WIDTH), FONT_SIZE, ControlsPanel.TEXT)


func _bar(y: float, share: float, color: Color) -> void:
	var left := LABEL_WIDTH
	var width := size.x - VALUE_WIDTH - 6.0 - left
	draw_rect(Rect2(left, y + 3.5, width, BAR_HEIGHT), BACK)
	draw_rect(Rect2(left, y + 3.5, width * clampf(share, 0.0, 1.0), BAR_HEIGHT), color)


func _pips(y: float, count: int, color: Color) -> void:
	for index in mini(count, MAX_CELLS):
		draw_circle(Vector2(LABEL_WIDTH + PIP + index * (PIP * 2.0 + GAP), y + 7.0), PIP, color)
	if count > MAX_CELLS:
		draw_string(Hud.monospace(), Vector2(LABEL_WIDTH + MAX_CELLS * (PIP * 2.0 + GAP) + 2.0, y + 11.0), "+%d" % (count - MAX_CELLS), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, ControlsPanel.DIM)


## A small outlined word in a tone; its width.
func _badge(at: Vector2, text: String, tone: Color) -> float:
	var width := Hud.monospace(true).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x + 8.0
	draw_rect(Rect2(at, Vector2(width, 11.0)), Color(tone, 0.18))
	draw_rect(Rect2(at, Vector2(width, 11.0)), Color(tone, 0.8), false, 1.0)
	draw_string(Hud.monospace(true), at + Vector2(4.0, 9.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, tone)
	return width
