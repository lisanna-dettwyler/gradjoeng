# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CardRows
extends RefCounted
## The rows a fact card draws (FactCard), built here from numbers so the models (HostFacts,
## WorkerFacts) describe a body without drawing it: a bar, pips, tiles, badges, or a dot with a
## word; and the rows every slurm gate earns (slots, queue, flags).

const COLOR_COMING := Color(1, 1, 1, 0.22)


static func bar(label: String, share: float, color: Color, value: String) -> Dictionary:
	return {"label": label, "kind": "bar", "share": clampf(share, 0.0, 1.0), "color": color, "value": value}


## `count` pips of one colour; a dot each, or a square (shape "square").
static func pips(label: String, count: int, color: Color, value: String, shape: String = "dot") -> Dictionary:
	var items: Array[Dictionary] = []
	for _index in maxi(count, 0):
		items.append({"shape": shape, "color": color})
	return pips_of(label, items, value)


static func pips_of(label: String, items: Array[Dictionary], value: String) -> Dictionary:
	return {"label": label, "kind": "pips", "items": items, "value": value}


static func tile(color: Color, fill: bool = true, outline: bool = false, mark: bool = false) -> Dictionary:
	return {"color": color, "fill": fill, "outline": outline, "mark": mark}


## Tiles in a row; `tick` draws the accent tick after that many tiles (-1 for none).
static func tiles(label: String, items: Array[Dictionary], value: String, tick: int = -1) -> Dictionary:
	return {"label": label, "kind": "tiles", "items": items, "value": value, "tick": tick}


static func badges(label: String, items: Array[String], tone: Color) -> Dictionary:
	return {"label": label, "kind": "badges", "items": items, "tone": tone}


static func dot(label: String, color: Color, text: String) -> Dictionary:
	return {"label": label, "kind": "dot", "color": color, "text": text}


## A span of seconds as a short word: 42s, 10m, 1h02.
static func age(seconds: float) -> String:
	var total := int(maxf(seconds, 0.0))
	if total < 60:
		return "%ds" % total
	if total < 3600:
		return "%dm" % (total / 60)
	return "%dh%02d" % [total / 3600, (total % 3600) / 60]


static func number(gate: Dictionary, key: String) -> int:
	var value: Variant = gate.get(key)
	return int(value) if value is float or value is int else 0


## The badges a gate's flags earn: HOLD with its end, PAUSED.
static func flags_of(gate: Dictionary) -> Array[String]:
	var flags: Array[String] = []
	var hold: Variant = gate.get("hold_until")
	if (hold is float or hold is int) and float(hold) > 0.0:
		flags.append("HOLD until %s" % Topology.clock(float(hold)))
	if gate.get("paused", false) is bool and gate.get("paused", false):
		flags.append("PAUSED")
	return flags


## A slurm partition gate's rows: the slots (busy, idle, coming up to the target tick, the min
## mark), the pending queue, and the flags when a hold or a pause is on; nothing without numbers.
static func slurm_gate(gate: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if gate.is_empty():
		return rows
	var replicas := number(gate, "replicas")
	var target := number(gate, "target")
	var busy := number(gate, "busy")
	var floor_ := number(gate, "min")
	var cap := maxi(number(gate, "max"), maxi(replicas, target))
	var cells: Array[Dictionary] = []
	for index in cap:
		var cell: Dictionary
		if index < busy:
			cell = tile(Palette.fleet("allocated"))
		elif index < replicas:
			cell = tile(Palette.fleet("idle"))
		elif index < target:
			cell = tile(COLOR_COMING, false)
		else:
			cell = tile(Color(1, 1, 1, 0.1))
		cell["mark"] = floor_ > 0 and index == floor_ - 1
		cells.append(cell)
	rows.append(tiles("slots", cells, "%d/%d → %d" % [replicas, cap, target], target))
	var pending := number(gate, "pending_jobs")
	rows.append(pips("queue", pending, Palette.state("queued"), "%d · %d cpus" % [pending, number(gate, "pending_cpus")]))
	var flags := flags_of(gate)
	if flags.size() > 0:
		rows.append(badges("", flags, Header.TONES["warn"]))
	return rows
