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
	equal(kinds, ["sun", "beacon", "queue"])
	var row: Dictionary = rows[2]
	equal([row["id"], row["name"], row["depth"], row["parent"], row["facts"]], ["org-a/repo-a", "proj-a", 1, TreeLayout.ROOT, "merge queue · 3 queued · main"])
	equal(row["color"], Palette.kind("queue"))
	equal(TreeLayout.PIXELS["queue"], 5.5)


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
	bodies.place([], 1.0)
	view.queues = []
	view.draw(world, Vector3(0, 0, 80))
	check(not lane.visible, "the lane of a queue that left the feed is hidden")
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
