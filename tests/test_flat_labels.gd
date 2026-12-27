# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const VIEWPORT := Rect2(0, 0, 1280, 800)
const CENTRE := Vector2(640, 400)


## A label's box for its text as the overlay would measure it, in a stand-in monospace metric.
static func size_of(text: String) -> Vector2:
	var longest := 0
	var lines := text.split("\n")
	for line in lines:
		longest = maxi(longest, line.length())
	return Vector2(5.5 * longest + 12.0, 11.0 * lines.size() + 3.0)


static func item(kind: String, id: String, family: String, anchor: Vector2, radius: float, text: String) -> Dictionary:
	var short := text.get_slice("\n", 0)
	return {"kind": kind, "id": id, "family": family, "anchor": anchor, "radius": radius, "size": size_of(text), "text": text, "short": short, "short_size": size_of(short), "color": Color.WHITE}


static func on_ring(centre: Vector2, radius: float, index: int, count: int, phase: float = 0.0) -> Vector2:
	return centre + Vector2.from_angle(TAU * index / count + phase) * radius


## A fleet of the live size: the server, five workers, two caches, three substituters, 25
## evaluations with five builds each, two workers with twelve fleet nodes each on a tight ring.
static func live_fleet(shift: Vector2 = Vector2.ZERO) -> Array:
	var items := []
	var centre := CENTRE + shift
	items.append(item("sun", "", "headline", centre, 40.0, FlatLabels.text("sun", {"evaluations": 25, "workers": 5})))
	for w in 5:
		var role := Topology.ROLE_DISPATCHER if w < 2 else (Topology.ROLE_EXEC_HOST if w == 2 else "")
		var text := FlatLabels.text("worker", {"name": "w%d" % w, "role": role, "which": ["x86", "arm", "metal-1"][mini(w, 2)], "state": "connected", "jobs": w, "cpu": 10 * w, "guests": 2})
		items.append(item("worker", "w%d" % w, "headline", on_ring(centre, 220.0, w, 5), 14.0, text))
	for c in 2:
		items.append(item("cache", "c%d" % c, "band", on_ring(centre, 300.0, c, 2, 0.4), 12.0, FlatLabels.text("cache", {"name": "cache-%d" % c})))
	for b in 3:
		items.append(item("beacon", "b%d" % b, "band", on_ring(centre, 300.0, b, 3, 1.3), 10.0, FlatLabels.text("beacon", {"host": "host-%d.example" % b, "fetched": 40 * b})))
	for e in 25:
		var at := on_ring(centre, 120.0, e, 25)
		items.append(item("evaluation", "e%d" % e, "evaluations", at, 5.0, FlatLabels.text("evaluation", {"label": "eval-%d" % e, "phase": "building", "builds": 5, "counts": {"building": 2, "completed": 3}})))
		for d in 5:
			items.append(item("build", "e%d/d%d" % [e, d], "dots", on_ring(at, 11.0, d, 5), 3.0, FlatLabels.text("build", {"id": "0123456789abcdef", "state": "building"})))
	for w in 2:
		var worker: Vector2 = on_ring(centre, 220.0, w, 5)
		for m in 12:
			items.append(item("moon", "node-%d-%d" % [w, m], "worker:w%d" % w, on_ring(worker, 40.0, m, 12), 5.0, FlatLabels.text("moon", {"name": "node-%d-%d" % [w, m], "state": "idle" if m % 2 else "allocated", "jobs": m % 3})))
	return items


static func of_family(placed: Array, family: String) -> Array:
	return placed.filter(func(p: Dictionary) -> bool: return p["family"] == family)


func test_text_names_the_body_and_its_numbers_and_changes_with_its_state() -> void:
	equal(FlatLabels.text("moon", {"name": "arm-3", "state": "idle", "jobs": 0, "partition": "arm"}), "node arm-3\nidle · 0 jobs")
	check(FlatLabels.text("moon", {"name": "arm-3", "state": "allocated", "jobs": 2, "partition": "arm"}) != FlatLabels.text("moon", {"name": "arm-3", "state": "idle", "jobs": 0, "partition": "arm"}), "a node's label follows its state and jobs")
	equal(FlatLabels.text("worker", {"name": "disp", "role": Topology.ROLE_DISPATCHER, "which": "x86", "state": "connected", "jobs": 3, "cpu": 41.6}), "worker disp\ndispatches to x86\nconnected · 3 jobs · cpu 42%")
	equal(FlatLabels.text("worker", {"name": "plain", "role": "", "state": "offline", "jobs": 0}), "worker plain\noffline · 0 jobs")
	equal(FlatLabels.text("worker", {"name": "worker abcd1234", "role": "", "state": "connected", "jobs": 1}), "worker abcd1234\nconnected · 1 jobs", "the world's worker label already says worker")
	equal(FlatLabels.text("worker", {"name": "metal", "role": Topology.ROLE_EXEC_HOST, "which": "metal", "state": "connected", "guests": 4}), "exec host metal\nconnected · 4 guests")
	equal(FlatLabels.text("build", {"id": "0123456789abcdef", "state": "failed"}), "build 01234567\nfailed")
	equal(FlatLabels.text("cache", {"name": "main"}), "binary cache main\nfinished builds pushed here")
	equal(FlatLabels.text("beacon", {"host": "cache.example.org", "fetched": 12}), "substituter cache.example.org\n12 paths fetched")
	equal(FlatLabels.text("evaluation", {"label": "nightly", "phase": "building", "builds": 16, "counts": {"completed": 12, "failed": 1, "building": 3}}), "evaluation nightly\nbuilding · 16 builds\nbuilding 3 · ok 12 · failed 1")
	equal(FlatLabels.text("evaluation", {"label": "nightly", "phase": "queued", "builds": 0}), "evaluation nightly\nqueued · 0 builds")
	equal(FlatLabels.text("sun", {"evaluations": 2, "workers": 5}), "server\n2 evaluations · 5 workers")
	equal(FlatLabels.text("vm", {"name": "train", "host": "metal"}), "vm train\nguest of metal")
	for text in [FlatLabels.text("worker", {"name": "x", "role": "", "state": "connected", "jobs": 1}), FlatLabels.text("moon", {"name": "n", "state": "idle", "jobs": 0})]:
		check(not text.contains("  ") and text == text.strip_edges(), "clean text: %s" % text)


func test_a_familys_labels_share_a_column_at_a_fixed_pitch_in_the_bodies_order_and_hold_still() -> void:
	var items := live_fleet()
	var memory := {}
	var started := Time.get_ticks_usec()
	var placed := FlatLabels.place(items, VIEWPORT, memory)
	var first_pass := Time.get_ticks_usec() - started
	started = Time.get_ticks_usec()
	var again := FlatLabels.place(items, VIEWPORT, memory)
	print("flat labels: %d bodies, %d labelled, first pass %d us, settled pass %d us" % [items.size(), placed.size(), first_pass, Time.get_ticks_usec() - started])
	for family in ["headline", "band", "evaluations", "worker:w0", "worker:w1"]:
		var rows := of_family(placed, family)
		check(rows.size() >= 2, "%s has rows (%d)" % [family, rows.size()])
		var columns := {}
		for row in rows:
			var x: float = row["rect"].position.x
			if not columns.has(x):
				columns[x] = []
			columns[x].append(row)
		for x in columns:
			var column: Array = columns[x]
			var width: float = column[0]["rect"].size.x
			var pitch: float = column[0]["rect"].size.y + FlatLabels.ROW_GAP
			var top: float = column[0]["rect"].position.y
			for index in column.size():
				var rect: Rect2 = column[index]["rect"]
				equal(rect.size.x, width, "%s: every row the column's width" % family)
				near(fmod(rect.position.y - top, pitch), 0.0, 1e-3, "%s: rows at multiples of the pitch" % family)
				if index > 0:
					check(column[index - 1]["anchor"].y <= column[index]["anchor"].y, "%s: rows follow the bodies top to bottom" % family)
					check(column[index]["rect"].position.y > column[index - 1]["rect"].position.y, "%s: rows go down" % family)
				check(column[index]["leader"], "a row has its leader")
		check(columns.size() <= 2, "%s fits in one or two columns (%d)" % [family, columns.size()])
	equal(again.size(), placed.size())
	for index in placed.size():
		equal(again[index]["rect"], placed[index]["rect"], "%s holds still" % placed[index]["id"])
	var moved := FlatLabels.place(live_fleet(Vector2(0, 1)), VIEWPORT, memory)
	equal(moved.map(func(p: Dictionary) -> String: return p["id"]), placed.map(func(p: Dictionary) -> String: return p["id"]), "the order holds while the bodies drift")
	check(memory.has("headline#0") and memory.has("evaluations#0"), "the columns are remembered")
	FlatLabels.place(live_fleet().filter(func(it: Dictionary) -> bool: return it["family"] != "band"), VIEWPORT, memory)
	check(not memory.has("band#0"), "a family that left is forgotten")


func test_a_fleet_of_the_live_size_gets_columns_that_never_overlap_nor_cover_a_body_or_a_box() -> void:
	var items := live_fleet()
	var box := Rect2(0, 0, 320, 180)
	var placed := FlatLabels.place(items, VIEWPORT, {}, [box] as Array[Rect2])
	for i in placed.size():
		var a: Rect2 = placed[i]["rect"]
		check(VIEWPORT.encloses(a), "%s on screen" % placed[i]["id"])
		check(not a.intersects(box), "%s stays out of the blocked box" % placed[i]["id"])
		for j in range(i + 1, placed.size()):
			check(not a.intersects(placed[j]["rect"]), "%s and %s overlap" % [placed[i]["id"], placed[j]["id"]])
		for it in items:
			check(not a.intersects(FlatLabels.body_rect(it)), "label %s covers body %s" % [placed[i]["id"], it["id"]])
	var ids := placed.map(func(p: Dictionary) -> String: return p["id"])
	for must in ["", "w0", "w1", "w2", "w3", "w4", "c0", "c1", "b0", "b1", "b2"]:
		check(ids.has(must), "%s labelled" % must)
	var evaluations := of_family(placed, "evaluations").size()
	var nodes := of_family(placed, "worker:w0").size() + of_family(placed, "worker:w1").size()
	var shortened := placed.filter(func(p: Dictionary) -> bool: return p["short"])
	print("flat labels: evaluations %d of 25, nodes %d of 24, dots %d of 125, short %d" % [evaluations, nodes, of_family(placed, "dots").size(), shortened.size()])
	for family in ["headline", "band", "evaluations", "worker:w0", "worker:w1", "dots"]:
		var columns := {}
		for row in of_family(placed, family):
			columns[row["rect"].position.x] = columns.get(row["rect"].position.x, 0) + 1
		print("  %s: %s" % [family, columns])
	equal(evaluations, 25, "every evaluation labelled")
	equal(nodes, 24, "every node labelled")
	check(placed.size() <= FlatLabels.MAX_LABELS, "at most the cap")
	for p in shortened:
		check(not str(p["text"]).contains("\n") and p["rect"].size.y == p["short_size"].y, "a short label is its first line alone")


func test_a_tall_family_continues_in_the_next_column_the_cap_holds_and_a_cramped_column_takes_first_lines() -> void:
	var many := []
	for index in FlatLabels.MAX_LABELS + 40:
		many.append(item("build", "d%d" % index, "dots", Vector2(20, 20 + index * 3.8), 3.0, "build %d\nbuilding" % index))
	var placed := FlatLabels.place(many, VIEWPORT)
	equal(placed.size(), FlatLabels.MAX_LABELS, "the cap holds")
	var xs := {}
	for p in placed:
		xs[p["rect"].position.x] = true
		check(not p["short"], "room enough for whole labels")
	check(xs.size() >= 4, "a family taller than the window takes several columns (%d)" % xs.size())
	var first_column: Array = placed.filter(func(p: Dictionary) -> bool: return p["rect"].position.x == placed[0]["rect"].position.x)
	check(first_column.size() >= 15, "a column runs the window's height (%d rows)" % first_column.size())
	var cramped := Rect2(0, 0, 125, 200)
	var crowd := []
	for index in 3:
		crowd.append(item("evaluation", "e%d" % index, "evaluations", Vector2(20, 40 + index * 50), 6.0, "evaluation e%d\nbuilding · 3 builds" % index))
	var rows := FlatLabels.place(crowd, cramped)
	equal(rows.size(), 3)
	for row in rows:
		equal([row["short"], row["text"]], [true, "evaluation %s" % row["id"]], "no room for the whole labels: the first lines alone")
		check(cramped.encloses(row["rect"]), "inside the small window")


func test_the_labels_are_small_and_the_columns_take_both_sides_of_the_window() -> void:
	var overlay := FlatOverlay.new()
	var two := overlay.measure("node arm-3\nidle · 0 jobs")
	var three := overlay.measure("worker disp\ndispatches to x86\nconnected · 3 jobs · cpu 42%")
	overlay.free()
	print("flat label boxes: two lines %s, three lines %s" % [two, three])
	check(two.y + FlatLabels.ROW_GAP <= 28.0, "a two-line row's pitch stays small (%s)" % two.y)
	check(two.x <= 80.0, "a two-line label stays narrow (%s)" % two.x)
	check(three.y <= 38.0, "a three-line label stays low (%s)" % three.y)
	equal(FlatLabels.emptier_side({"left": 0.0, "right": 0.0}), "right", "the right side first")
	equal(FlatLabels.emptier_side({"left": 120.0, "right": 90.0}), "right")
	equal(FlatLabels.emptier_side({"left": 20.0, "right": 90.0}), "left")
	var right_first := FlatLabels.column_candidates(Rect2(600, 380, 80, 40), Vector2(60, 100), VIEWPORT, "right")
	var left_first := FlatLabels.column_candidates(Rect2(600, 380, 80, 40), Vector2(60, 100), VIEWPORT, "left")
	check(right_first[0].x > 680.0 and left_first[0].x < 600.0, "the side asked for comes first")
	equal(right_first.size(), left_first.size(), "both sides are always on offer")
	var placed := FlatLabels.place(live_fleet(), VIEWPORT)
	var sides := {"left": 0, "right": 0}
	var columns := {}
	for row in placed:
		columns["%s@%s" % [row["family"], row["rect"].position.x]] = row["rect"]
	for key in columns:
		sides[FlatLabels.side_of(columns[key], VIEWPORT)] += 1
	print("flat labels: columns per side %s" % sides)
	check(sides["left"] >= 2 and sides["right"] >= 2, "columns on both sides of the window (%s)" % sides)


func test_leaders_bend_on_the_columns_rail_at_45_degrees_and_line_up() -> void:
	var rect := Rect2(400, 100, 80, 20)
	var far := FlatOverlay.leader_points(rect, Vector2(300, 150), 5.0)
	equal(Array(far), [Vector2(400, 110), Vector2(394, 110), Vector2(354, 150), Vector2(305, 150)], "level to the rail, 45° to the body's height, level into its edge")
	var near := FlatOverlay.leader_points(rect, Vector2(380, 150), 5.0)
	equal(Array(near), [Vector2(400, 110), Vector2(394, 110), Vector2(394, 150), Vector2(385, 150)], "too near for the diagonal: a right angle along the rail")
	var right := FlatOverlay.leader_points(rect, Vector2(600, 90), 5.0)
	equal(Array(right), [Vector2(480, 110), Vector2(486, 110), Vector2(506, 90), Vector2(595, 90)], "mirrored for a body right of the column")
	var other := FlatOverlay.leader_points(Rect2(400, 130, 80, 20), Vector2(200, 300), 5.0)
	equal(other[1].x, far[1].x, "every row of the column bends on the same rail")
	equal(other[2] - other[1], Vector2(-160, 160), "the diagonal runs at 45°")
	var under := FlatOverlay.leader_points(rect, Vector2(440, 200), 5.0)
	equal(Array(under), [Vector2(440, 120), Vector2(440, 195)], "a body under the column gets a straight drop")
	var level := FlatOverlay.leader_points(rect, Vector2(300, 110), 5.0)
	equal(Array(level), [Vector2(400, 110), Vector2(394, 110), Vector2(305, 110)], "a body at the row's height: one level line, no doubled point")
	var in_gap := FlatOverlay.leader_points(rect, Vector2(397, 140), 1.0)
	equal(in_gap.size(), 3, "a body in the gap gets a straight line from the rail")
