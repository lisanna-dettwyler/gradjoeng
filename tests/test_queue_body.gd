# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


static func fleet(queues: Array = []) -> Fleet:
	var script: GDScript = load("res://tests/test_queue_card.gd")
	var data: Dictionary = script.feed()
	if not queues.is_empty():
		data["merge_queues"] = queues
	return Fleet.parse(data)


func test_a_body_per_queue_sits_on_an_arc_beyond_the_caches_and_flashes_on_change() -> void:
	var bodies := QueueBodies.new()
	var fleet_ := fleet()
	bodies.place(fleet_.queues, 10.0)
	equal(bodies.order, ["org-a/repo-a"], "one body per queue, by repository")
	var body: QueueBodies.Body = bodies.bodies["org-a/repo-a"]
	equal([body.label, body.head, body.count, body.flash, body.born], ["proj-a", 42, 3, 1.0, 10.0], "the head is the entry at position 1")
	var slot := QueueBodies.slot(0, 1)
	equal(body.position, slot)
	var cache_slot := Bodies.band_slot(0, 1, true)
	check(is_equal_approx(slot.distance_to(Bodies.CACHE_BAND_CENTER), cache_slot.distance_to(Bodies.CACHE_BAND_CENTER) + QueueBodies.QUEUE_STEP), "QUEUE_STEP beyond the caches' arc")
	check((slot - Bodies.CACHE_BAND_CENTER).normalized().is_equal_approx((cache_slot - Bodies.CACHE_BAND_CENTER).normalized()), "on the same ray as the cache slot: the far half of the band")
	bodies.tick(1.0)
	check(body.flash < 1.0 and body.flash > 0.0, "the flash fades")
	bodies.tick(10.0)
	equal(body.flash, 0.0)
	# the same feed again: no flash; a new head flashes
	bodies.place(fleet_.queues, 11.0)
	equal(body.flash, 0.0, "nothing changed")
	var merged := fleet()
	merged.queues[0].entries = merged.queues[0].entries.slice(1)
	bodies.place(merged.queues, 12.0)
	equal([body.flash, body.head, body.count], [1.0, 43, 2], "the head merged: the body flashes")
	check(bodies.bodies["org-a/repo-a"] == body, "the body is kept")
	# two queues spread along the arc in label order; a queue gone from the feed leaves
	var two := fleet([{"project": "zed", "repo": "org-z/zed", "label": "zed", "branch": "main", "known": true, "entries": [], "total": 0},
		{"project": "proj-a", "repo": "org-a/repo-a", "label": "proj-a", "branch": "main", "known": true, "entries": [], "total": 0}])
	bodies.place(two.queues, 13.0)
	equal(bodies.order, ["org-a/repo-a", "org-z/zed"], "label order")
	equal([bodies.bodies["org-a/repo-a"].position, bodies.bodies["org-z/zed"].position], [QueueBodies.slot(0, 2), QueueBodies.slot(1, 2)])
	check(bodies.has("org-z/zed") and bodies.position_of("org-z/zed") == QueueBodies.slot(1, 2))
	bodies.place(fleet().queues, 14.0)
	equal(bodies.order, ["org-a/repo-a"], "the queue that left the feed is gone")
	check(not bodies.has("org-z/zed"))


func test_the_tree_has_a_row_per_queue_after_the_substituters() -> void:
	var world := World.new()
	world.substituters.observe("a.example", "upstream", 0.0)
	var rows := TreeLayout.rows(world, fleet(), null, 100)
	var kinds := rows.map(func(row: Dictionary) -> String: return row["kind"])
	equal(kinds, ["sun", "beacon", "queue", "ship", "ship", "ship"])
	var row: Dictionary = rows[2]
	equal([row["id"], row["name"], row["depth"], row["parent"], row["facts"]], ["org-a/repo-a", "proj-a", 1, TreeLayout.ROOT, "merge queue · 3 queued · main"])
	equal(row["color"], Palette.kind("queue"))
	equal(TreeLayout.PIXELS["queue"], 5.5)


func test_the_queued_pull_requests_wait_in_line_behind_the_gate_in_queue_order() -> void:
	var bodies := QueueBodies.new()
	var fleet_ := fleet()
	bodies.place(fleet_.queues, 0.0)
	var body: QueueBodies.Body = bodies.bodies["org-a/repo-a"]
	var numbers := []
	for entry in fleet_.queues[0].entries:
		numbers.append(int(entry["number"]))
	equal(Array(body.line), numbers, "the line is the queue order")
	equal(body.ships.size(), 3)
	var gate: Vector3 = body._orbit
	var outward := body.outward()
	check(is_zero_approx(outward.y) and is_equal_approx(outward.length(), 1.0), "the line runs level")
	check(outward.dot(gate) > 0.0, "away from the sun")
	var line := QueueBodies.line_of(outward)
	check(is_zero_approx(line.y) and line.dot(outward) > 0.5 and absf(line.cross(outward).y) > 0.3, "the line swings to the side of straight outward")
	var first: QueueBodies.Ship = body.ships[numbers[0]]
	var second: QueueBodies.Ship = body.ships[numbers[1]]
	equal([first.slot, second.slot, first.state, first.word, first.title, first.task, first.age_s], [0, 1, "LOCKED", "merging", "fix the thing", "proj-a-pr-42", 1800])
	check(first.home.is_equal_approx(QueueBodies.ship_slot(gate, outward, 0)) and second.home.is_equal_approx(QueueBodies.ship_slot(gate, outward, 1)))
	check(first.home.distance_to(gate) < second.home.distance_to(gate), "the head waits nearest the gate")
	check(is_equal_approx(second.home.distance_to(first.home), QueueBodies.SHIP_GAP))
	check(first.at.distance_to(gate) > first.home.distance_to(gate), "a new ship comes from further down the line")
	for _i in 200:
		bodies.tick(0.05)
	check(first.at.distance_to(first.home) < 0.05, "and eases into its place")
	var id := QueueBodies.ship_id("org-a/repo-a", numbers[0])
	equal([bodies.ship_of(id)["ship"], bodies.ship_at(id), bodies.ship_of("nope#1"), bodies.ship_at("org-a/repo-a#777")], [first, first.at, {}, null])
	equal([QueueBodies.ship_id("org-a/repo-a", 42), QueueBodies.repo_of("org-a/repo-a#42"), QueueBodies.number_of("org-a/repo-a#42"), QueueBodies.repo_of("plain")], ["org-a/repo-a#42", "org-a/repo-a", 42, ""])
	equal(bodies.ships().map(func(s: Dictionary) -> String: return s["id"]), numbers.map(func(n: int) -> String: return "org-a/repo-a#%d" % n))
	equal(Focus.parent_of("ship", "org-a/repo-a#42"), PackedStringArray(["queue", "org-a/repo-a"]), "a ship's gate is its parent")


func test_a_merged_entry_warps_through_the_gate_a_removed_one_drops_out_and_an_unknown_one_fades() -> void:
	var script: GDScript = load("res://tests/test_queue_card.gd")
	var data: Dictionary = script.feed()
	var entries: Array = data["merge_queues"][0]["entries"]
	var numbers := entries.map(func(e: Dictionary) -> int: return int(e["number"]))
	var bodies := QueueBodies.new()
	bodies.place(Fleet.parse(data).queues, 0.0)
	for _i in 100:
		bodies.tick(0.05)
	var body: QueueBodies.Body = bodies.bodies["org-a/repo-a"]
	var gate: Vector3 = body._orbit
	var outward := body.outward()
	var later: Dictionary = script.feed()
	later["merge_queues"][0]["entries"] = [entries[1]]
	later["merge_queues"][0]["total"] = 1
	later["merge_queues"][0]["left"] = [
		{"number": numbers[0], "title": "x", "state": "LOCKED", "word": "merging", "position": 1, "left_at": "2026-01-01T01:00:05Z", "merged": true, "pr_state": "merged", "merged_at": "2026-01-01T01:00:00Z", "error": ""},
		{"number": numbers[2], "state": "UNMERGEABLE", "position": 3, "merged": false, "pr_state": "open"}]
	var fleet_ := Fleet.parse(later)
	var left := fleet_.queues[0].left
	equal(left.size(), 2)
	equal([left[0]["merged"], left[0]["pr_state"], left[0]["merged_at"], left[0]["number"], left[1]["merged"], left[1]["pr_state"], left[1]["title"], left[1]["error"]], [true, "merged", "2026-01-01T01:00:00Z", numbers[0], false, "open", "", ""], "the feed's word on what became of them")
	bodies.place(fleet_.queues, 10.0)
	var merged: QueueBodies.Ship = body.ships[numbers[0]]
	var removed: QueueBodies.Ship = body.ships[numbers[2]]
	var stays: QueueBodies.Ship = body.ships[numbers[1]]
	equal([merged.fate, removed.fate, stays.fate, Array(body.line), stays.slot, body.pulse, body.warped, body.dropped], ["warp", "drop", "", [numbers[1]], 0, 1.0, 1, 1])
	equal([merged.pr_state, merged.merged_at, removed.pr_state], ["merged", "2026-01-01T01:00:00Z", "open"])
	var merged_from := merged.at
	var removed_from := removed.at
	bodies.tick(0.5)
	check(merged.at.distance_to(gate) < merged_from.distance_to(gate), "the merged ship flies toward the gate")
	check(is_equal_approx(merged.alpha(), 1.0), "whole as it goes")
	var slid := removed.at - removed_from
	check(absf(slid.dot(outward)) < 0.01 and Vector2(slid.x, slid.z).length() > 0.5, "the removed ship slides out sideways")
	check(removed.alpha() < 1.0 and removed.at.y < removed_from.y, "fading and sinking")
	check(body.pulse < 1.0, "the gate's pulse fades")
	var through := QueueBodies.fate_position(merged_from, gate, outward, "warp", 1.0)
	var ring := QueueBodies.ring_of(gate)
	check((through - ring).dot(outward) < 0.0 and is_equal_approx(through.distance_to(ring), QueueBodies.WARP_REACH), "a warp ends past the ring, toward the sun")
	check(is_equal_approx(QueueBodies.SHIP_LIFT, QueueLane.RING_AT * QueueLane.SIZE), "the line starts at the ring the view draws")
	for _i in 60:
		bodies.tick(0.05)
	equal(body.ships.keys(), [numbers[1]], "both are gone once their leaving is done")
	check(stays.at.distance_to(stays.home) < 0.1 and stays.home.is_equal_approx(QueueBodies.ship_slot(gate, outward, 0)), "the one that stays moved up to the head")
	var silent: Dictionary = script.feed()
	silent["merge_queues"][0]["entries"] = []
	silent["merge_queues"][0]["total"] = 0
	bodies.place(Fleet.parse(silent).queues, 20.0)
	equal([stays.fate, stays.pr_state, body.pulse, body.warped, body.dropped], ["fade", "unknown", 0.0, 1, 1], "a departure the feed says nothing about fades where it is")
	var fade_from := stays.at
	bodies.tick(0.9)
	check(stays.at.is_equal_approx(fade_from) and stays.alpha() < 1.0 and stays.alpha() > 0.0)
	bodies.place(Fleet.parse(data).queues, 30.0)
	var again: QueueBodies.Ship = body.ships[numbers[1]]
	equal([again.fate, again.born, again != stays], ["", 30.0, true], "the same number queued again is a new ship")


func test_a_ship_is_a_body_of_the_list_and_a_row_of_the_tree_under_its_gate() -> void:
	var world := World.new()
	var fleet_ := fleet()
	var queue := fleet_.queues[0]
	var head: Dictionary = queue.entries[0]
	var id := QueueBodies.ship_id(queue.repo, int(head["number"]))
	var ships := Celestials.entries(world, null, false, fleet_.queues).filter(func(e: Celestials.Entry) -> bool: return e.kind == "ship")
	equal(ships.size(), 3, "a body per queued pull request")
	equal([ships[0].id, ships[0].name, ships[0].state, ships[0].label, ships[0].color], [id, "#%d %s" % [int(head["number"]), str(head["title"])], str(head["word"]), "pull request", QueueFacts.color_of(str(head["state"]))])
	check(ships[0].detail.begins_with("proj-a · 1/3"), ships[0].detail)
	var described := Celestials.describe(world, null, "ship", id, fleet_.queues)
	equal([described.kind, described.id, described.name], ["ship", id, ships[0].name])
	equal(Celestials.describe(world, null, "ship", "org-a/repo-a#777", fleet_.queues), null)
	var rows := TreeLayout.rows(world, fleet_, null, 100)
	var kinds := rows.map(func(row: Dictionary) -> String: return row["kind"])
	equal(kinds, ["sun", "queue", "ship", "ship", "ship"])
	equal([rows[2]["id"], rows[2]["depth"], rows[2]["parent"], rows[2]["name"], rows[2]["color"]], [id, 2, rows[1]["key"], ships[0].name, ships[0].color])
	equal(TreeLayout.PIXELS["ship"], 3.5)
	check(Palette.kind("ship") != Palette.kind("nope"), "a ship has a colour of its kind")


func test_the_view_draws_a_lane_per_queue_and_hides_the_lane_of_a_queue_that_left() -> void:
	var view := WorldView.new()
	view._ready()
	var world := World.new()
	var bodies := QueueBodies.new()
	var fleet_ := fleet()
	bodies.place(fleet_.queues, 0.0)
	view.queues = fleet_.queues
	view.queue_bodies = bodies
	view.draw(world, Vector3(0, 0, 80))
	equal(view.lanes.keys(), ["org-a/repo-a"], "a lane per queue")
	var lane: QueueLane = view.lanes["org-a/repo-a"]
	check(lane.visible)
	equal(lane.position, bodies.position_of("org-a/repo-a"))
	equal(lane._cells.size(), QueueLane.SLOTS)
	equal(lane._cells[0].albedo_color, Color(QueueFacts.color_of("LOCKED"), 1.0), "the head cell wears the head's state colour")
	equal(lane._cells[1].albedo_color, Color(QueueFacts.color_of("AWAITING_CHECKS"), 1.0))
	equal(lane._cells[2].albedo_color, Color(QueueFacts.color_of("UNMERGEABLE"), 1.0))
	equal(lane._cells[3].albedo_color, Color(QueueLane.EMPTY, 1.0), "the rest are empty")
	check(QueueLane.lit(0, true, 1.0) > QueueLane.lit(1, true, 1.0) and QueueLane.lit(1, true, 0.0) > QueueLane.lit(4, false, 0.0), "the head is brightest, an empty cell dimmest")
	equal(view.ship_nodes.size(), 3, "a ship per queued pull request")
	var head: Dictionary = fleet_.queues[0].entries[0]
	var head_id := QueueBodies.ship_id("org-a/repo-a", int(head["number"]))
	var ship_node: MeshInstance3D = view.ship_nodes[head_id]
	check(ship_node.visible and ship_node.mesh is CapsuleMesh)
	equal(ship_node.position, bodies.bodies["org-a/repo-a"].ships[int(head["number"])].at, "where the model puts it")
	equal(ship_node.material_override.emission, Color(QueueFacts.color_of("LOCKED"), 1.0), "in its state's colour")
	var number_label: Label3D = null
	for label in view.labels._labels:
		if label.visible and label.text == "#%d" % int(head["number"]):
			number_label = label
	check(number_label != null, "its number beneath")
	check(QueueLane.shimmer(0.0, 1.0) > QueueLane.shimmer(0.0, 0.0), "a warp's pulse lifts the portal's light")
	bodies.bodies["org-a/repo-a"].pulse = 1.0
	view.draw(world, Vector3(0, 0, 80))
	check(lane._ring.emission_energy_multiplier > QueueLane.presence(3, 0.0) + QueueLane.PULSE_LIGHT - 0.01 and lane._ring_node.scale.x > 1.3, "the ring lights and swells on a warp")
	check(lane.get_node("Ring") != null and lane.get_node("Portal") != null, "a ring and a portal between the posts")
	bodies.place([], 1.0)
	view.queues = []
	view.draw(world, Vector3(0, 0, 80))
	check(not lane.visible, "the lane of a queue that left the feed is hidden")
	equal(view.ship_nodes.size(), 0, "its ships go with it")
	view.free()


func test_an_empty_queue_is_a_lit_gate_with_its_name_on_the_plate_at_the_caches_label_size() -> void:
	var script: GDScript = load("res://tests/test_queue_card.gd")
	var queue: Dictionary = script.feed()["merge_queues"][0]
	queue["entries"] = []
	queue["total"] = 0
	var view := WorldView.new()
	view._ready()
	var world := World.new()
	var bodies := QueueBodies.new()
	var fleet_ := fleet([queue])
	bodies.place(fleet_.queues, 0.0)
	view.queues = fleet_.queues
	view.queue_bodies = bodies
	view.draw(world, Vector3(0, 0, 80))
	var lane: QueueLane = view.lanes["org-a/repo-a"]
	check(QueueLane.presence(0, 0.0) > QueueLane.presence(3, 0.0), "an empty gate carries a steady light, a filled one rests")
	check(QueueLane.presence(3, 1.0) > QueueLane.presence(3, 0.0), "the flash adds")
	equal(lane._gate.emission, Color(Palette.kind("queue"), 1.0), "the gate glows in the queue's colour")
	check(lane._gate.emission_energy_multiplier >= QueueLane.PRESENCE_EMPTY, "lit while empty")
	equal(lane._plate.emission, Color(Palette.kind("queue"), 1.0), "so does the plate")
	for cell in lane._cells:
		equal(cell.albedo_color, Color(QueueLane.EMPTY, 1.0), "every cell empty")
	check(lane.get_node("PostL") != null and lane.get_node("PostR") != null and lane.get_node("Plate") != null, "two posts and a plate")
	var name_label: Label3D = null
	var depth_label: Label3D = null
	for label in view.labels._labels:
		if label.visible and label.text == "proj-a":
			name_label = label
		if label.visible and label.text == "0 queued":
			depth_label = label
	check(name_label != null, "the project's name is drawn")
	check(depth_label != null, "and the depth")
	equal(name_label.modulate.a, 1.0, "the name at full strength")
	var expected := LabelPool.PIXEL_SIZE * WorldView.CACHE_TEXT * LabelPool.scale_for(name_label.position.distance_to(view.labels.eye), view.labels.reference)
	check(is_equal_approx(name_label.pixel_size, expected), "at the caches' label size")
	var plate: Vector3 = lane.transform * Vector3(0, QueueLane.PLATE_AT, 0)
	check(name_label.position.distance_to(plate) < 0.5, "on the plate: %s vs %s" % [name_label.position, plate])
	check(depth_label.position.y > lane.position.y, "the depth over the gate")
	check(depth_label.modulate.a >= 0.85, "the depth at full strength")
	view.free()
