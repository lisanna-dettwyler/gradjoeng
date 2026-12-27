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
	return Vector2(7.0 * longest + 16.0, 14.0 * lines.size() + 6.0)


static func item(kind: String, id: String, anchor: Vector2, radius: float, text: String) -> Dictionary:
	var short := text.get_slice("\n", 0)
	return {"kind": kind, "id": id, "anchor": anchor, "radius": radius, "size": size_of(text), "text": text, "short": short, "short_size": size_of(short), "color": Color.WHITE}


static func on_ring(centre: Vector2, radius: float, index: int, count: int, phase: float = 0.0) -> Vector2:
	return centre + Vector2.from_angle(TAU * index / count + phase) * radius


## A fleet of the live size: the server, five workers, two caches, three substituters, 25
## evaluations with five builds each, two workers with twelve fleet nodes each on a tight ring.
static func live_fleet() -> Array:
	var items := []
	items.append(item("sun", "", CENTRE, 40.0, FlatLabels.text("sun", {"evaluations": 25, "workers": 5})))
	for w in 5:
		var role := Topology.ROLE_DISPATCHER if w < 2 else (Topology.ROLE_EXEC_HOST if w == 2 else "")
		var text := FlatLabels.text("worker", {"name": "w%d" % w, "role": role, "which": ["x86", "arm", "metal-1"][mini(w, 2)], "state": "connected", "jobs": w, "cpu": 10 * w, "guests": 2})
		items.append(item("worker", "w%d" % w, on_ring(CENTRE, 220.0, w, 5), 14.0, text))
	for c in 2:
		items.append(item("cache", "c%d" % c, on_ring(CENTRE, 300.0, c, 2, 0.4), 12.0, FlatLabels.text("cache", {"name": "cache-%d" % c})))
	for b in 3:
		items.append(item("beacon", "b%d" % b, on_ring(CENTRE, 300.0, b, 3, 1.3), 10.0, FlatLabels.text("beacon", {"host": "host-%d.example" % b, "fetched": 40 * b})))
	for e in 25:
		var at := on_ring(CENTRE, 120.0, e, 25)
		items.append(item("evaluation", "e%d" % e, at, 5.0, FlatLabels.text("evaluation", {"label": "eval-%d" % e, "phase": "building", "builds": 5, "counts": {"building": 2, "completed": 3}})))
		for d in 5:
			items.append(item("build", "e%d/d%d" % [e, d], on_ring(at, 11.0, d, 5), 3.0, FlatLabels.text("build", {"id": "0123456789abcdef", "state": "building"})))
	for w in 2:
		var worker: Vector2 = on_ring(CENTRE, 220.0, w, 5)
		for m in 12:
			items.append(item("moon", "node-%d-%d" % [w, m], on_ring(worker, 40.0, m, 12), 5.0, FlatLabels.text("moon", {"name": "node-%d-%d" % [w, m], "state": "idle" if m % 2 else "allocated", "jobs": m % 3, "partition": ["x86", "arm"][w]})))
	return items


static func body_rect(it: Dictionary) -> Rect2:
	return Rect2(it["anchor"] - Vector2.ONE * it["radius"], Vector2.ONE * it["radius"] * 2.0)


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


func test_the_first_ring_touches_the_body_and_the_outer_rings_need_a_leader() -> void:
	var size := Vector2(100, 40)
	var options := FlatLabels.candidates(Vector2(500, 300), 10.0, size)
	equal(options.size(), FlatLabels.FIRST_RING + 8 + 16 * (FlatLabels.RINGS - 2))
	equal(options[0], Rect2(Vector2(516, 280), size), "right of the body, centred on it")
	equal(options[1], Rect2(Vector2(384, 280), size), "left of the body")
	equal(options[2], Rect2(Vector2(450, 316), size), "under the body")
	equal(options[3], Rect2(Vector2(450, 244), size), "over the body")
	equal(FlatLabels.candidates(Vector2(500, 300), 3.0, size, FlatLabels.rings_for("build")).size(), FlatLabels.FIRST_RING, "a dot's label stays against it")
	for index in FlatLabels.FIRST_RING:
		check(not options[index].intersects(Rect2(490, 290, 20, 20)), "slot %d clears the body" % index)
	var outer: Rect2 = options[FlatLabels.FIRST_RING]
	check(outer.position.x > 516.0, "the second ring sits further out")
	var placed := FlatLabels.place([item("worker", "w", Vector2(500, 300), 10.0, "worker w\nconnected · 0 jobs")], VIEWPORT)
	equal(placed.size(), 1)
	equal(placed[0]["leader"], false, "a label against its body needs no leader")
	var crowd := []
	for index in 4:
		crowd.append(item("evaluation", "e%d" % index, Vector2(500, 300) + [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP][index] * 24.0, 6.0, "evaluation e%d\nbuilding · 3 builds" % index))
	crowd.append(item("worker", "w", Vector2(500, 300), 10.0, "worker w\nconnected · 0 jobs"))
	placed = FlatLabels.place(crowd, VIEWPORT)
	equal(placed.size(), 5, "every body of the crowd is labelled")
	check(placed.any(func(p: Dictionary) -> bool: return p["leader"]), "a crowded body's label moved out and got a leader")


func test_a_fleet_of_the_live_size_gets_labels_that_never_overlap_nor_cover_a_body() -> void:
	var items := live_fleet()
	var started := Time.get_ticks_usec()
	var placed := FlatLabels.place(items, VIEWPORT)
	var first_pass := Time.get_ticks_usec() - started
	var slots := {}
	FlatLabels.place(items, VIEWPORT, slots)
	started = Time.get_ticks_usec()
	FlatLabels.place(items, VIEWPORT, slots, false)
	print("flat labels: %d bodies, %d labelled, first pass %d us, settled pass %d us" % [items.size(), placed.size(), first_pass, Time.get_ticks_usec() - started])
	for i in placed.size():
		var a: Rect2 = placed[i]["rect"]
		check(VIEWPORT.encloses(a), "%s on screen" % placed[i]["id"])
		for j in range(i + 1, placed.size()):
			check(not a.intersects(placed[j]["rect"]), "%s and %s overlap" % [placed[i]["id"], placed[j]["id"]])
		for it in items:
			check(not a.intersects(body_rect(it)), "label %s covers body %s" % [placed[i]["id"], it["id"]])
	var ids := placed.map(func(p: Dictionary) -> String: return p["id"])
	for must in ["", "w0", "w1", "w2", "w3", "w4", "c0", "c1", "b0", "b1", "b2"]:
		check(ids.has(must), "%s labelled" % must)
	var evaluations := ids.filter(func(id: String) -> bool: return id.begins_with("e") and not "/" in id).size()
	var nodes := ids.filter(func(id: String) -> bool: return id.begins_with("node-")).size()
	var shortened := placed.filter(func(p: Dictionary) -> bool: return p["short"])
	print("flat labels: evaluations %d of 25, nodes %d of 24, short %d" % [evaluations, nodes, shortened.size()])
	check(evaluations == 25, "every evaluation labelled, got %d" % evaluations)
	check(nodes >= 18, "nearly every node of a tight ring labelled, got %d of 24" % nodes)
	check(placed.size() <= FlatLabels.MAX_LABELS, "at most the cap")
	for p in shortened:
		check(not str(p["text"]).contains("\n") and p["rect"].size == p["short_size"], "a short label is its first line alone")
	var box := Rect2(0, 0, 320, 180)
	var kept_clear := FlatLabels.place(items, VIEWPORT, {}, true, [box] as Array[Rect2])
	check(kept_clear.size() >= placed.size() - 6, "the fleet is still labelled around a blocked box (%d vs %d)" % [kept_clear.size(), placed.size()])
	for p in kept_clear:
		check(not p["rect"].intersects(box), "label %s stays out of the blocked box" % p["id"])


func test_a_body_keeps_its_slot_while_it_stays_free_and_leaves_it_when_it_goes() -> void:
	var items := live_fleet()
	var slots := {}
	var first := FlatLabels.place(items, VIEWPORT, slots)
	var again := FlatLabels.place(items, VIEWPORT, slots)
	equal(again.size(), first.size())
	for i in first.size():
		equal(again[i]["rect"], first[i]["rect"], "%s holds still" % first[i]["id"])
	equal(slots.size(), first.size(), "every placed body remembers its slot")
	check(slots.has("w0"), "the slots are remembered")
	var fewer := items.filter(func(it: Dictionary) -> bool: return it["id"] != "w0")
	FlatLabels.place(fewer, VIEWPORT, slots)
	check(not slots.has("w0"), "a body that left is forgotten")
	var far := FlatLabels.place([item("worker", "gone", Vector2(-500, -500), 10.0, "worker gone\nconnected · 0 jobs")], VIEWPORT, slots)
	equal(far.size(), 0, "a body off the screen has no label")
	var many := []
	for index in FlatLabels.MAX_LABELS + 40:
		many.append(item("build", "d%d" % index, Vector2(40 + (index % 21) * 60, 40 + (index / 21) * 50), 3.0, "d%d" % (index % 10)))
	equal(FlatLabels.place(many, VIEWPORT).size(), FlatLabels.MAX_LABELS, "the cap holds")
	var crowd := []
	for index in 6:
		crowd.append(item("evaluation", "e%d" % index, Vector2(600 + index * 2, 400), 5.0, "evaluation e%d\nbuilding · 3 builds" % index))
	var slots2 := {}
	var quick := FlatLabels.place(crowd, VIEWPORT, slots2, false)
	var whole := FlatLabels.place(crowd, VIEWPORT, slots2, true)
	check(quick.size() < whole.size(), "a quick pass only tries the first ring for a body without a slot (%d < %d)" % [quick.size(), whole.size()])
	equal(FlatLabels.place(crowd, VIEWPORT, slots2, false).size(), whole.size(), "a slot once found is kept on a quick pass")
	equal([FlatLabels.short_slot(FlatLabels.NONE), FlatLabels.short_slot(3), FlatLabels.short_slot(-2), FlatLabels.short_slot(-7)], [FlatLabels.NONE, FlatLabels.NONE, 0, 5], "a short slot is told from none and from a whole label's")
