# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FlatLabels
extends RefCounted
## The flat view's labels: the technical text of every body (its kind, its name, the one or two
## numbers that matter) and their placement on screen so that no two labels overlap and none
## covers a body. Each body keeps the slot it found (one of the candidate positions around it)
## while that slot stays free, so the labels hold still between frames; a slot past the first
## ring needs a leader line to its body.

## At most this many labels a frame; the bodies come in rank order (the server, workers, caches,
## substituters, evaluations, fleet nodes, vms, builds), so the dots lose theirs first.
const MAX_LABELS := 160
## Pixels between a body's edge and its label, around a label that another may not enter, and
## between the rings of candidate slots.
const GAP := 6.0
const PAD := 3.0
const RING := 26.0
## The first ring's slots touch the body (right, left, below, above); the outer rings add the
## diagonals and need a leader line (a crowded ring of fleet nodes sends its labels far out). A
## build's dot only takes a slot against itself: a label far from a dot would say nothing.
const FIRST_RING := 4
const RINGS := 12
const DOT_RINGS := 1
const CELL := 64.0
## No slot remembered.
const NONE := -1
const RANKS := {"sun": 0, "worker": 1, "cache": 2, "beacon": 3, "evaluation": 4, "moon": 5, "vm": 6, "build": 7}
## The evaluation's build counts in the order they are listed, with the word each state gets.
const COUNTS := [["building", "building"], ["completed", "ok"], ["substituted", "cached"], ["failed", "failed"], ["dependency_failed", "dep-failed"], ["retrying", "retrying"], ["queued", "queued"], ["created", "created"], ["waiting", "waiting"], ["timeout", "timeout"], ["aborted", "aborted"], ["skipped", "skipped"]]


static func rank(kind: String) -> int:
	return RANKS.get(kind, RANKS.size())


static func rings_for(kind: String) -> int:
	return DOT_RINGS if kind == "build" else RINGS


## The label's lines for a body of `kind` from its fields: the first line names it (kind and
## name), the rest carry its numbers.
static func text(kind: String, f: Dictionary) -> String:
	var lines := PackedStringArray()
	match kind:
		"sun":
			lines.append("server")
			lines.append("%d evaluations · %d workers" % [int(f.get("evaluations", 0)), int(f.get("workers", 0))])
		"worker":
			var name := str(f.get("name", "")).trim_prefix("worker ")
			if f.get("role", "") == Topology.ROLE_EXEC_HOST:
				lines.append("exec host %s" % name)
				lines.append("%s · %d guests" % [f.get("state", ""), int(f.get("guests", 0))])
			else:
				lines.append("worker %s" % name)
				if f.get("role", "") == Topology.ROLE_DISPATCHER:
					lines.append("dispatches to %s" % f.get("which", ""))
				var load := "%s · %d jobs" % [f.get("state", ""), int(f.get("jobs", 0))]
				if f.get("cpu", null) != null:
					load += " · cpu %d%%" % roundi(float(f["cpu"]))
				lines.append(load)
		"moon":
			lines.append("node %s" % f.get("name", ""))
			lines.append("%s · %d jobs" % [f.get("state", ""), int(f.get("jobs", 0))])
		"build":
			lines.append("build %s" % str(f.get("id", "")).left(8))
			lines.append(str(f.get("state", "")))
		"cache":
			lines.append("binary cache %s" % f.get("name", ""))
			var fetched := int(f.get("fetched", 0))
			lines.append("finished builds pushed here" + (" · %d fetched" % fetched if fetched > 0 else ""))
		"beacon":
			lines.append("substituter %s" % f.get("host", ""))
			lines.append("%d paths fetched" % int(f.get("fetched", 0)))
		"evaluation":
			lines.append("evaluation %s" % f.get("label", ""))
			lines.append("%s · %d builds" % [f.get("phase", ""), int(f.get("builds", 0))])
			var counts := counts_text(f.get("counts", {}))
			if counts:
				lines.append(counts)
		"vm":
			lines.append("vm %s" % f.get("name", ""))
			if f.get("host", ""):
				lines.append("guest of %s" % f["host"])
		_:
			lines.append("%s %s" % [kind, f.get("name", "")])
	return "\n".join(lines)


## The evaluation's non-zero build counts, in COUNTS order: "building 2 · ok 12 · failed 1".
static func counts_text(counts: Dictionary) -> String:
	var parts := PackedStringArray()
	for pair in COUNTS:
		var n := int(counts.get(pair[0], 0))
		if n > 0:
			parts.append("%s %d" % [pair[1], n])
	return " · ".join(parts)


## The candidate rectangles for a label of `size` around a body at `anchor` with `radius` on
## screen: the first ring's four slots against the body, the second ring in eight directions,
## the rings beyond in sixteen, so a crowd's labels fan out.
static func candidates(anchor: Vector2, radius: float, size: Vector2, rings: int = RINGS) -> Array[Rect2]:
	var result: Array[Rect2] = []
	for ring in rings:
		var reach := radius + GAP + ring * RING
		for direction in directions_of(ring):
			result.append(Rect2(corner(anchor + direction * reach, direction, size), size))
	return result


## The directions of a ring's slots: the four sides first, then the diagonals, then the
## sixteenths, in a fixed order so a slot index means the same every frame.
static func directions_of(ring: int) -> Array[Vector2]:
	var result: Array[Vector2] = [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]
	if ring == 0:
		return result
	for eighth in [1, 3, 5, 7]:
		result.append(Vector2.from_angle(TAU * eighth / 8.0))
	if ring >= 2:
		for sixteenth in [1, 3, 5, 7, 9, 11, 13, 15]:
			result.append(Vector2.from_angle(TAU * sixteenth / 16.0))
	return result


## The label's top-left for a point on the side `direction` of the body: the label starts at the
## point when the direction points right, ends at it pointing left, is centred on it across the
## other axis; a slanted direction slides the label along so its edge meets the point.
static func corner(point: Vector2, direction: Vector2, size: Vector2) -> Vector2:
	return point - size * Vector2(0.5 - 0.5 * clampf(direction.x * 2.0, -1.0, 1.0), 0.5 - 0.5 * clampf(direction.y * 2.0, -1.0, 1.0))


## Places the labels: `items` carry {kind, id, anchor, radius, size} (and whatever else the view
## wants back) per body; with `short` and `short_size` (the first line alone) a body whose whole
## label finds no room gets that line instead. Returns each item placed, with its `rect`, whether
## it needs a `leader` line and whether it is `short` (then its `text` is the short line), inside
## `viewport`, no two labels overlapping and none over a body. `slots` remembers each body's slot
## between frames (id -> candidate index, -2 - index for a short label's) and is pruned of the
## bodies that left. A body with a slot tries it first and searches all of them when it is
## blocked; a body without one searches them all on a `full` pass and only the first ring
## otherwise, so a crowd of dots that found no room does not cost every frame. No label enters
## a `blocked` rectangle (the HUD's boxes).
static func place(items: Array, viewport: Rect2, slots: Dictionary = {}, full: bool = true, blocked: Array[Rect2] = []) -> Array[Dictionary]:
	var ordered := items.duplicate()
	ordered.sort_custom(FlatLabels.before)
	var taken := Grid.new()
	for rect in blocked:
		taken.add(rect)
	for item in ordered:
		var radius: float = item["radius"]
		taken.add(Rect2(item["anchor"] - Vector2.ONE * radius, Vector2.ONE * radius * 2.0))
	var result: Array[Dictionary] = []
	var seen := {}
	for item in ordered:
		if result.size() >= MAX_LABELS:
			break
		var id: String = item["id"]
		seen[id] = true
		var remembered: int = slots.get(id, NONE)
		var rings := rings_for(item["kind"])
		var options := candidates(item["anchor"], item["radius"], item["size"], rings)
		var found := _find(options, remembered if remembered >= 0 else NONE, full, viewport, taken)
		var short := false
		if found < 0 and item.has("short_size"):
			options = candidates(item["anchor"], item["radius"], item["short_size"], rings)
			found = _find(options, short_slot(remembered), full, viewport, taken)
			short = found >= 0
		if found < 0:
			slots.erase(id)
			continue
		slots[id] = -found - 2 if short else found
		taken.add(options[found])
		var placed: Dictionary = item.duplicate()
		placed["rect"] = options[found]
		placed["leader"] = found >= FIRST_RING
		placed["short"] = short
		if short:
			placed["text"] = item["short"]
		result.append(placed)
	for id in slots.keys():
		if not seen.has(id):
			slots.erase(id)
	return result


## A remembered short label's slot index, NONE when the memory is of a whole label or nothing.
static func short_slot(remembered: int) -> int:
	return -remembered - 2 if remembered <= -2 else NONE


## The first free slot among `options`: the remembered one first (then all of them), else all of
## them on a full pass, else the first ring only; -1 when none is free.
static func _find(options: Array[Rect2], remembered: int, full: bool, viewport: Rect2, taken: Grid) -> int:
	var order: Array = range(options.size()) if full or remembered >= 0 else range(mini(FIRST_RING, options.size()))
	if remembered >= 0 and remembered < options.size():
		order.erase(remembered)
		order.push_front(remembered)
	for index in order:
		var rect: Rect2 = options[index]
		if viewport.encloses(rect) and taken.clear_of(rect.grow(PAD)):
			return index
	return -1


## Rank first (the server before the workers before the dots), then top to bottom, left to
## right, then by id, so the order and with it the placement is the same frame after frame.
static func before(a: Dictionary, b: Dictionary) -> bool:
	var ra := rank(a["kind"])
	var rb := rank(b["kind"])
	if ra != rb:
		return ra < rb
	var pa: Vector2 = a["anchor"]
	var pb: Vector2 = b["anchor"]
	if pa.y != pb.y:
		return pa.y < pb.y
	if pa.x != pb.x:
		return pa.x < pb.x
	return str(a["id"]) < str(b["id"])


## The rectangles taken so far, bucketed by CELL-sized squares so a candidate is checked
## against its neighbours only.
class Grid:
	var _cells := {}

	func add(rect: Rect2) -> void:
		for key in _keys(rect):
			if not _cells.has(key):
				_cells[key] = []
			_cells[key].append(rect)

	func clear_of(rect: Rect2) -> bool:
		for key in _keys(rect):
			for other in _cells.get(key, []):
				if rect.intersects(other):
					return false
		return true

	static func _keys(rect: Rect2) -> Array:
		var keys := []
		var x0 := floori(rect.position.x / CELL)
		var y0 := floori(rect.position.y / CELL)
		var x1 := floori(rect.end.x / CELL)
		var y1 := floori(rect.end.y / CELL)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				keys.append(Vector2i(x, y))
		return keys
