# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FlatLabels
extends RefCounted
## The flat view's labels: the technical text of every body (its kind, its name, the one or two
## numbers that matter) and their placement on screen as tidy columns. The bodies come in
## families (the server with the workers, the cache band, the evaluations, each worker's fleet
## nodes, the dots); a family's labels stack in one column at a shared x with a fixed row pitch,
## the same width each, in the order the bodies sit top to bottom, a leader line from each row
## to its body (the view bends it). Columns go beside their family on the side of the window
## that carries the less label height so far (else the other side; on a side, outward from the
## family and inward from the window's edge), never over a body, a HUD box or another column,
## and keep their place between frames while it stays free. A family taller than the window
## continues in the next column; a column that finds no room at full size takes its first lines
## alone.

## At most this many labels a frame; the families come in rank order (the server and workers,
## the cache band, the evaluations, the fleet nodes, the dots), so the dots lose theirs first.
const MAX_LABELS := 160
## Pixels between a label and anything else, between rows of a column, between a family's bodies
## and its column, and between the candidate positions of a column.
const PAD := 2.0
const ROW_GAP := 1.0
const COLUMN_GAP := 10.0
const STEP := 16.0
## Candidate columns tried outward on each side of a family and inward from the window's edges,
## and the vertical shifts (of SHIFT pixels) tried around the family's centre. A family wider
## than WIDE of the window (the server with its ring of workers) prefers the window's edge.
const REACH := 20
const SHIFTS := 25
const SHIFT := 32.0
const WIDE := 0.5
const CELL := 64.0
const RANKS := {"sun": 0, "worker": 1, "cache": 2, "beacon": 3, "evaluation": 4, "moon": 5, "vm": 6, "build": 7}
## The evaluation's build counts in the order they are listed, with the word each state gets.
const COUNTS := [["building", "building"], ["completed", "ok"], ["substituted", "cached"], ["failed", "failed"], ["dependency_failed", "dep-failed"], ["retrying", "retrying"], ["queued", "queued"], ["created", "created"], ["waiting", "waiting"], ["timeout", "timeout"], ["aborted", "aborted"], ["skipped", "skipped"]]


static func rank(kind: String) -> int:
	return RANKS.get(kind, RANKS.size())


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


## Places the labels: `items` carry {kind, id, family, anchor, radius, size, short, short_size}
## (and whatever else the view wants back) per body. Returns each item placed, with its `rect`
## (the row's box: the column's x and width, the row's y), `leader` (always: a line to the body)
## and `short` (then its `text` is the first line), inside `viewport`, no two labels overlapping
## and none over a body or a `blocked` rectangle (the HUD's boxes). `memory` keeps each column's
## position between frames (family and chunk -> position) and is pruned of the columns that left.
static func place(items: Array, viewport: Rect2, memory: Dictionary = {}, blocked: Array[Rect2] = []) -> Array[Dictionary]:
	var taken := Grid.new()
	for rect in blocked:
		taken.add(rect)
	for item in items:
		taken.add(body_rect(item))
	var families := {}
	for item in items:
		var family := str(item.get("family", item["kind"]))
		if not families.has(family):
			families[family] = []
		families[family].append(item)
	var keys: Array = families.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return family_before(families[a], a, families[b], b))
	var result: Array[Dictionary] = []
	var seen := {}
	var sides := {"left": 0.0, "right": 0.0}
	for key in keys:
		if result.size() >= MAX_LABELS:
			break
		var members: Array = families[key]
		members.sort_custom(FlatLabels.before_in_column)
		result.append_array(_place_family(key, members.slice(0, MAX_LABELS - result.size()), viewport, taken, memory, seen, sides))
	for key in memory.keys():
		if not seen.has(key):
			memory.erase(key)
	return result


## The square a body covers on screen.
static func body_rect(item: Dictionary) -> Rect2:
	var radius: float = item["radius"]
	return Rect2(item["anchor"] - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)


## The families in rank order (the lowest rank among a family's bodies), then by name.
static func family_before(a: Array, a_key: String, b: Array, b_key: String) -> bool:
	var ra := family_rank(a)
	var rb := family_rank(b)
	return ra < rb if ra != rb else a_key < b_key


static func family_rank(members: Array) -> int:
	var best := RANKS.size()
	for item in members:
		best = mini(best, rank(item["kind"]))
	return best


## Rows follow the bodies top to bottom (left to right at a tie), then by id, so the order holds
## from frame to frame while the bodies keep their places.
static func before_in_column(a: Dictionary, b: Dictionary) -> bool:
	var pa: Vector2 = a["anchor"]
	var pb: Vector2 = b["anchor"]
	if pa.y != pb.y:
		return pa.y < pb.y
	if pa.x != pb.x:
		return pa.x < pb.x
	return str(a["id"]) < str(b["id"])


## A family's labels, in as many columns as the window's height takes (each chunk a column of
## its own), each column at full size when it finds room, else with the first lines alone; each
## column goes to the side of the window with the less label height so far (`sides`, which it
## then adds its own height to).
static func _place_family(key: String, members: Array, viewport: Rect2, taken: Grid, memory: Dictionary, seen: Dictionary, sides: Dictionary = {"left": 0.0, "right": 0.0}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var line := 0.0
	for item in members:
		line = maxf(line, item["size"].y)
	var rows := maxi(1, floori((viewport.size.y - 2.0 * COLUMN_GAP + ROW_GAP) / (line + ROW_GAP)))
	var chunk := 0
	var start := 0
	var previous := Rect2()
	while start < members.size():
		var part: Array = members.slice(start, start + rows)
		var column_key := "%s#%d" % [key, chunk]
		seen[column_key] = true
		var side := emptier_side(sides)
		var placed := _place_column(column_key, part, viewport, taken, memory, false, previous, side)
		if placed.is_empty():
			placed = _place_column(column_key, part, viewport, taken, memory, true, previous, side)
		if placed.is_empty():
			memory.erase(column_key)
		else:
			previous = placed[0]["rect"].merge(placed[placed.size() - 1]["rect"])
			sides[side_of(previous, viewport)] += previous.size.y + COLUMN_GAP
		result.append_array(placed)
		start += rows
		chunk += 1
	return result


## One column: the widest label sets the width, the tallest the pitch; the remembered position
## first, then under the family's previous column, then the candidates (`side` first); the first
## that is inside the window and clear of everything wins.
static func _place_column(key: String, members: Array, viewport: Rect2, taken: Grid, memory: Dictionary, short: bool, previous: Rect2 = Rect2(), side: String = "right") -> Array[Dictionary]:
	var width := 0.0
	var line := 0.0
	for item in members:
		var size: Vector2 = item["short_size"] if short and item.has("short_size") else item["size"]
		width = maxf(width, size.x)
		line = maxf(line, size.y)
	var pitch := line + ROW_GAP
	var size := Vector2(width, pitch * members.size() - ROW_GAP)
	var candidates := column_candidates(bounds_of(members), size, viewport, side)
	if previous.has_area():
		candidates.push_front(Vector2(previous.position.x, previous.end.y + COLUMN_GAP))
	if memory.has(key):
		candidates.push_front(memory[key])
	for at in candidates:
		var rect := Rect2(at, size)
		if not viewport.encloses(rect) or not taken.clear_of(rect.grow(PAD)):
			continue
		memory[key] = at
		taken.add(rect)
		var rows: Array[Dictionary] = []
		for index in members.size():
			var row: Dictionary = members[index].duplicate()
			row["rect"] = Rect2(at + Vector2(0.0, index * pitch), Vector2(width, line))
			row["leader"] = true
			row["short"] = short
			if short and row.has("short"):
				row["text"] = members[index]["short"]
			rows.append(row)
		return rows
	return []


## The box around a family's bodies.
static func bounds_of(members: Array) -> Rect2:
	var bounds := body_rect(members[0])
	for item in members:
		bounds = bounds.merge(body_rect(item))
	return bounds


## Where a column of `size` may go for a family inside `bounds`: on `side` first, then the other;
## on a side, beside the family stepping outward, then from the window's edge stepping inward (a
## family wider than half the window takes the edge first); at each x the column centred on the
## family, then shifted up and down (kept inside the window).
static func column_candidates(bounds: Rect2, size: Vector2, viewport: Rect2, side: String = "right") -> Array[Vector2]:
	var xs := side_xs(bounds, size, viewport, side)
	xs.append_array(side_xs(bounds, size, viewport, "left" if side == "right" else "right"))
	var top := viewport.position.y + COLUMN_GAP
	var bottom := viewport.end.y - COLUMN_GAP - size.y
	var centred := clampf(bounds.get_center().y - size.y * 0.5, top, maxf(top, bottom))
	var ys := PackedFloat32Array([centred])
	for shift in range(1, SHIFTS + 1):
		for y in [centred - shift * SHIFT, centred + shift * SHIFT]:
			var kept := clampf(y, top, maxf(top, bottom))
			if not ys.has(kept):
				ys.append(kept)
	var result: Array[Vector2] = []
	for x in xs:
		for y in ys:
			result.append(Vector2(x, y))
	return result


## The xs a column of `size` may take on one side of its family: beside the family stepping
## outward, then from the window's edge on that side stepping inward (the edge first for a family
## wider than half the window).
static func side_xs(bounds: Rect2, size: Vector2, viewport: Rect2, side: String) -> PackedFloat32Array:
	var beside := PackedFloat32Array()
	var edge := PackedFloat32Array()
	for step in REACH:
		if side == "right":
			beside.append(bounds.end.x + COLUMN_GAP + step * STEP)
			edge.append(viewport.end.x - COLUMN_GAP - size.x - step * STEP)
		else:
			beside.append(bounds.position.x - COLUMN_GAP - size.x - step * STEP)
			edge.append(viewport.position.x + COLUMN_GAP + step * STEP)
	var xs := PackedFloat32Array()
	if bounds.size.x > viewport.size.x * WIDE:
		xs.append_array(edge)
		xs.append_array(beside)
	else:
		xs.append_array(beside)
		xs.append_array(edge)
	return xs


## The side of the window with the less label height so far (the right at a tie).
static func emptier_side(sides: Dictionary) -> String:
	return "left" if sides["left"] < sides["right"] else "right"


## The side of the window a column's centre lies on.
static func side_of(rect: Rect2, viewport: Rect2) -> String:
	return "left" if rect.get_center().x < viewport.get_center().x else "right"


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
