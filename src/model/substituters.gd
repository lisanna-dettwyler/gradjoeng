# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Substituters
extends RefCounted
## The sources substituted builds come from, as beacons at the rim: there is no fixed list. A
## source gets its beacon, its colour (from the palette, in order of first appearance) and its
## glyph the first time a substitution from it is seen, keeps them for the session, and the
## beacons re-space themselves along the rim as more appear. Pure simulation, no nodes.

## The beacons' ring (beyond the worker ring), the arc's middle and the angle between beacons.
const RING := 54.0
const BASE_ANGLE := 3.75
const STEP := 0.22
const HEIGHT := 3.0
const PALETTE := [Color("ff9ee0"), Color("7fffb5"), Color("ffd27f"), Color("b5b5ff"), Color("ff9a7a"), Color("7fe7ff"), Color("f0ff7a"), Color("ff7ab8")]
## The source of a substitution nothing attributes.
const UNKNOWN := "unknown source"
## Names a beacon's hover lists, newest first.
const RECENT := 12
## Words a glyph skips: the part of a name that tells the sources apart comes first.
const GENERIC := ["cache", "org", "com", "io", "net", "www", "the", "a", "binary"]


class Entry:
	var id := ""
	var display := ""
	var kind := ""
	var glyph := ""
	var color := Color.WHITE
	var index := 0
	var position := Vector3.ZERO
	var flash := 0.0
	## Streaks seen in this session, and the feed's count over its own window.
	var count := 0
	var total := 0
	var recent: PackedStringArray = []
	var born := 0.0


var entries := {}
var order: Array[String] = []


## The source's entry, made on its first use: the next colour of the palette, its glyph, a slot at
## the rim; every beacon moves to its new slot when a source is added.
func observe(source: String, kind: String = "", now: float = 0.0) -> Entry:
	var id := source if source else UNKNOWN
	if entries.has(id):
		var known: Entry = entries[id]
		if kind and not known.kind:
			known.kind = kind
		return known
	var entry := Entry.new()
	entry.id = id
	entry.display = id
	entry.kind = kind
	entry.glyph = glyph_of(id)
	entry.index = order.size()
	entry.color = color_of(entry.index)
	entry.born = now
	entry.flash = 1.0
	entries[id] = entry
	order.append(id)
	_place()
	return entry


## A streak leaves the source's beacon: the beacon pulses and remembers the name.
func streak(source: String, kind: String, name: String, now: float) -> Entry:
	var entry := observe(source, kind, now)
	entry.flash = 1.0
	entry.count += 1
	if name:
		entry.recent.insert(0, name)
		if entry.recent.size() > RECENT:
			entry.recent.resize(RECENT)
	return entry


## The feed's count for a source over its window (the source appears if it is new).
func set_total(source: String, kind: String, total: int, now: float = 0.0) -> void:
	observe(source, kind, now).total = maxi(total, 0)


func update(dt: float) -> void:
	for entry in entries.values():
		entry.flash *= pow(0.1, dt)


## The entries in order of first appearance.
func ordered() -> Array:
	var result := []
	for id in order:
		result.append(entries[id])
	return result


func is_empty() -> bool:
	return entries.is_empty()


static func color_of(index: int) -> Color:
	return PALETTE[maxi(index, 0) % PALETTE.size()]


## The beacon's slot: the beacons spread evenly about the arc's middle, one STEP apart.
static func position_of(index: int, count: int) -> Vector3:
	var angle := BASE_ANGLE + (index - (maxi(count, 1) - 1) / 2.0) * STEP
	return Vector3(cos(angle) * RING, HEIGHT, sin(angle) * RING)


## Two letters that tell a source apart: the first word of its name that is not generic
## (`cache.nixos.org` -> `Ni`, `FlakeHub` -> `Fl`, `our cache` -> `Ou`), `?` for an empty name.
static func glyph_of(display: String) -> String:
	var words := display.replace(".", " ").replace("-", " ").replace("_", " ").replace("/", " ").split(" ", false)
	var picked := ""
	for word in words:
		if word.to_lower() not in GENERIC:
			picked = word
			break
	if picked.is_empty() and not words.is_empty():
		picked = words[0]
	if picked.is_empty():
		return "?"
	return picked.left(2).capitalize() if picked.length() > 1 else picked.to_upper()


## The legend's text: every source with its session count (and the feed's total when it is larger).
func legend_text() -> String:
	if entries.is_empty():
		return ""
	var parts := PackedStringArray()
	for entry in ordered():
		var shown: int = maxi(entry.count, entry.total)
		parts.append("%s ×%d" % [entry.display, shown] if shown > 0 else entry.display)
	return "substituters: " + " · ".join(parts)


## A beacon's hover: the source, its kind and counts, then what came from it last, newest first.
static func tooltip(entry: Entry) -> Array[Dictionary]:
	var lines: Array[Dictionary] = [{"text": "%s · %s" % [entry.display, kind_text(entry.kind)], "dim": false}]
	var counts := "%d streaked in this session" % entry.count
	if entry.total > 0:
		counts += " · %d in the feed's window" % entry.total
	lines.append({"text": counts, "dim": true})
	if not entry.recent.is_empty():
		lines.append_array(FleetPanel.list_lines("came from here:", entry.recent))
	return FleetPanel.bounded(lines)


static func kind_text(kind: String) -> String:
	match kind:
		"upstream":
			return "upstream cache"
		"cache":
			return "cache of the instance"
		_:
			return "source unknown"


func _place() -> void:
	for index in order.size():
		entries[order[index]].position = position_of(index, order.size())
