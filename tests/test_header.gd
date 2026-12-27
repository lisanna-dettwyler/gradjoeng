# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func fleet() -> Fleet:
	return Fleet.parse({"nodes": [
		{"name": "arm-0", "arch": "aarch64", "state": "allocated"},
		{"name": "arm-1", "arch": "aarch64", "state": "idle"},
		{"name": "arm-2", "arch": "aarch64", "state": "draining"},
		{"name": "x86-0", "arch": "x86_64", "state": "mixed"},
		{"name": "x86-1", "arch": "x86_64", "state": "down"},
	]})


func test_title_carries_the_console_the_instance_and_the_badges() -> void:
	equal(Header.join(Header.title_line("greydient", {})), "pebble-dash 2 · greydient")
	var line := Header.title_line("greydient", {"mode": "dry-run", "armed_for": 42.7, "hold": true, "alerts": 2})
	equal(Header.join(line), "pebble-dash 2 · greydient   DRY-RUN   ARMED 42s   HOLD   ALERT ×2")
	equal(line.map(func(part: Dictionary) -> String: return part["tone"]), ["title", "dim", "good", "bad", "bad", "bad"])
	equal(Header.title_line("", {"mode": "real"})[1]["tone"], "warn", "the real mode is amber")


func test_pool_counts_per_pool() -> void:
	var pools := Header.pool_counts(fleet())
	equal(pools.keys(), ["arm", "x86"])
	equal(pools["arm"], {"up": 3, "busy": 1, "idle": 1, "drained": 1, "down": 0})
	equal(pools["x86"], {"up": 1, "busy": 1, "idle": 0, "drained": 0, "down": 1})
	equal(Header.pool_text("arm", pools["arm"]), "arm 3 up · 1 busy · 1 idle · 1 drained")
	equal(Header.pool_text("x86", pools["x86"]), "x86 1 up · 1 busy · 0 idle · 1 down")


func test_evaluation_text_counts_the_newest_active_evaluation() -> void:
	var world := World.new()
	equal(Header.evaluation_text(world)[0]["text"], "no evaluation in flight")
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	world.update(1.0)
	world.apply(Effects.EvaluationChanged.new("e2", "building"))
	for i in 3:
		world.apply(Effects.BuildChanged.new("b%d" % i, "e2", "building"))
	world.apply(Effects.BuildChanged.new("b9", "e2", "queued"))
	world.apply(Effects.BuildChanged.new("b8", "e2", "failed"))
	world.apply(Effects.BuildChanged.new("b7", "e2", "dependency_failed"))
	var line := Header.evaluation_text(world)
	equal(Header.join(line), "evals 2 in flight   builds 3 building · 1 queued · 2 failed")
	equal(line.back()["tone"], "bad")
	world.apply(Effects.EvaluationChanged.new("e2", "completed"))
	world.apply(Effects.EvaluationChanged.new("e1", "failed"))
	equal(Header.evaluation_text(world)[0]["text"], "no evaluation in flight")


func test_status_line_lists_pools_evaluations_control_fields_and_the_link() -> void:
	var transmission := Transmission.new()
	var line := Header.status_line("10:15:00 PM", fleet(), World.new(), transmission, {})
	equal(Header.join(line), "10:15:00 PM   arm 3 up · 1 busy · 1 idle · 1 drained   x86 1 up · 1 busy · 0 idle · 1 down   no evaluation in flight   LINK OK")
	var full := Header.status_line("t", Fleet.new(), World.new(), transmission, {"mq_depth": 4, "main_tip": "abcdef0123", "disk_worst": "x86-3", "disk_pct": 81})
	equal(Header.join(full), "t   fleet: waiting for feed   no evaluation in flight   mq 4 deep · main abcdef0   disk worst x86-3 81%   LINK OK")
	equal(full[5]["tone"], "warn", "a disk past 75% is amber")
	transmission.reconnecting = 7.9
	equal(Header.link_text(transmission), {"text": "RECONNECTING 7s", "tone": "bad"})
	transmission.reconnecting = 0.0
	transmission.connected = false
	equal(Header.link_text(transmission)["text"], "NO SIGNAL")
	transmission.connected = true
	transmission.glitch = 0.9
	equal(Header.link_text(transmission), {"text": "LINK BUSY", "tone": "warn"})


func test_legend_carries_the_dot_ratio() -> void:
	var world := World.new()
	check(Header.legend(world).begins_with(world.dot_label()), "the dot ratio moved into the legend")
	check(Header.legend(world).contains("moon"), "the moons are explained")
