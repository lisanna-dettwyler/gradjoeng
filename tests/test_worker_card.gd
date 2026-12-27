# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const DISPATCHER := "0123456789abcdef"
const EXEC := "fedcba9876543210"
const PLAIN := "aaaa1111bbbb2222"


func fleet() -> Fleet:
	return Fleet.parse({"nodes": [
		{"name": "x86-0", "arch": "x86_64", "partition": "x86", "state": "mixed", "cpus_alloc": 2, "cpus_total": 16, "jobs": ["15"]},
		{"name": "x86-1", "arch": "x86_64", "partition": "x86", "state": "idle"},
		{"name": "arm-0", "arch": "aarch64", "partition": "arm", "state": "drain"}],
		"topology": {"dispatchers": {"x86": {"worker": "^dispatcher-x"}}, "exec_hosts": {"host-a": {"worker": "fedcba98"}}},
		"autoscale": {
			"slurm": {"known": true, "stale": false, "entries": {"x86": {"target": 4, "replicas": 3, "busy": 1, "pending_jobs": 2, "pending_cpus": 8, "min": 1, "max": 6, "hold_until": 0, "paused": true}}},
			"exec": {"known": true, "stale": false, "entries": {"host-a": {"state": "running", "want": 1, "open_attempts": 2, "queued": 1, "running": 3, "evals_in_flight": 1, "hold_until": 0, "unsatisfiable": ""}}}}})


func world() -> World:
	var world_ := World.new()
	world_.names[DISPATCHER] = "dispatcher-x-0"
	world_.names[EXEC] = "exec-a"
	for id in [DISPATCHER, EXEC, PLAIN]:
		world_.worker_body(id)
	world_.workers[DISPATCHER].cpu = 42.0
	world_.workers[DISPATCHER].network = 120.0
	world_.workers[EXEC].cpu = 95.0
	world_.workers[PLAIN].connected = false
	world_.workers[PLAIN].offline_seconds = 12.0
	return world_


func test_worker_facts_are_numbers_for_the_card() -> void:
	var facts := WorkerFacts.of(world(), fleet(), DISPATCHER)
	equal([facts["name"], facts["state"], facts["role"], facts["which"], facts["cpu"], facts["network"]], ["dispatcher-x-0", "connected", "dispatcher", "x86", 42.0, 120.0])
	equal([facts["pool"], facts["gate_kind"], int(facts["gate"]["target"]), facts["builds"], facts["guests"]], [["mixed", "idle"], "slurm", 4, [], 0])
	var exec := WorkerFacts.of(world(), fleet(), EXEC)
	equal([exec["state"], exec["role"], exec["which"], exec["gate_kind"], exec["gate"]["state"]], ["unstable", "exec_host", "host-a", "exec", "running"])
	var plain := WorkerFacts.of(world(), fleet(), PLAIN)
	equal([plain["state"], plain["role"], plain["gate_kind"], plain["offline_seconds"]], ["offline", "", "", 12.0])
	equal(WorkerFacts.of(world(), fleet(), "nope"), {}, "an unknown worker has no card")
	equal(WorkerFacts.of(null, fleet(), DISPATCHER), {}, "no world, no card")


func test_the_worker_card_draws_its_place_in_the_fleet() -> void:
	var card := WorkerFacts.card(WorkerFacts.of(world(), fleet(), DISPATCHER), true)
	equal([card["caption"]["name"], card["caption"]["text"], card["caption"]["badge"]], ["dispatcher-x-0", "connected · dispatches to x86", "SELECTED"])
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["link", "cpu", "net", "builds", "exec", "pool", "slots", "queue", ""], "the link, the bars, the pips, the partition and its gate, the PAUSED badge")
	equal(card["rows"][8]["items"], ["PAUSED"])
	equal(card["rows"][6]["tick"], 4)
	equal(FactCard.rows_of(card), 10)
	var exec := WorkerFacts.card(WorkerFacts.of(world(), fleet(), EXEC))
	equal(exec["caption"]["text"], "unstable · exec host host-a")
	equal(exec["caption"]["color"], Header.TONES["warn"])
	var exec_labels: Array = exec["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(exec_labels, ["link", "cpu", "builds", "exec", "host", "work", "evals", "tries"], "no network sample: no net bar; the exec gate's rows")
	equal([exec["rows"][0]["text"], exec["rows"][4]["text"], exec["rows"][5]["value"], exec["rows"][5]["items"].size()], ["unstable · cpu 95%", "running · wants 1", "3 run · 1 queued", 4])
	var plain := WorkerFacts.card(WorkerFacts.of(world(), fleet(), PLAIN))
	equal(plain["rows"].map(func(row: Dictionary) -> String: return row["label"]), ["link", "builds", "exec"], "offline: no bars, no gate")
	equal([plain["rows"][0]["text"], plain["caption"]["color"]], ["offline 12 s", Header.TONES["bad"]])
	equal(WorkerFacts.card({}), {})


func test_the_panel_draws_the_worker_card_in_place_of_the_lines() -> void:
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var controls := Controls.parse(script.snapshot())
	controls.received = 100.0
	panel_.desk.update(controls)
	panel_.desk.set_highlight("worker", DISPATCHER, "dispatcher-x-0", PackedStringArray(["worker dispatcher-x-0", "state: connected"]), "dispatcher")
	panel_.refresh(100.0)
	check(not panel_.card.visible and panel_.facts_label.visible, "no numbers yet: the lines")
	var before := panel_.button_captions().size()
	check(before > 0, "the worker's groups have buttons")
	panel_.show_card("worker", WorkerFacts.of(world(), fleet(), DISPATCHER))
	panel_.refresh(100.0)
	check(panel_.card.visible and not panel_.facts_label.visible and not panel_.highlight_label.visible, "the card in place of the lines")
	check(not panel_._group_lines[0].visible, "the groups' text lines give way")
	equal(panel_.button_captions().size(), before, "the buttons stay")
	equal(panel_.card.card["caption"]["badge"], "", "the server holds no worker")
	panel_.desk.answer("/control/select", true, {"node": "", "job": "", "kind": "worker", "id": DISPATCHER, "name": "dispatcher-x-0", "role": "dispatcher"}, 100.0)
	panel_.refresh(100.0)
	equal(panel_.card.card["caption"]["badge"], "SELECTED")
	panel_.desk.set_highlight("moon", "n1", "n1")
	panel_.refresh(100.0)
	check(not panel_.card.visible and panel_.highlight_label.visible, "a node without numbers: the lines")
	panel_.tab.free()
	panel_.free()
