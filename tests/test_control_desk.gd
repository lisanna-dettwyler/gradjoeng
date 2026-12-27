# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const ARM := {"control": "drain", "target": "n1", "confirm": "lab: D drains n1 (dry-run)", "runs": "scontrol update nodename=n1 state=drain", "seconds": 10.0, "mode": "dry-run"}


func desk(now: float = 100.0) -> ControlDesk:
	var desk_ := ControlDesk.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var controls := Controls.parse(script.snapshot())
	controls.received = now
	desk_.update(controls)
	return desk_


func test_a_key_arms_and_the_same_key_fires_within_the_window() -> void:
	var desk_ := desk()
	equal(desk_.press("d", 100.0), {"path": "/control/arm", "body": {"control": "drain"}}, "lower case works")
	equal(desk_.awaiting, "/control/arm")
	equal(desk_.press("U", 100.5), {}, "nothing else goes out while an answer is awaited")
	desk_.answer("/control/arm", true, ARM, 101.0)
	equal(desk_.awaiting, "")
	check(desk_.pending != null and desk_.open_pending(105.0) != null)
	equal([desk_.pending.id, desk_.pending.key, desk_.pending.confirm, desk_.pending.runs, desk_.pending.reason], ["drain", "D", ARM["confirm"], ARM["runs"], true], "the key and the reason flag come from the control")
	equal(ControlDesk.countdown_text(desk_.pending, 103.0), "FIRE within 8 s: D again, or the button")
	desk_.reason = " disk full "
	equal(desk_.press("D", 105.0), {"path": "/control/fire", "body": {"control": "drain", "reason": "disk full"}})
	desk_.answer("/control/fire", true, {"control": "drain", "target": "n1", "started": true, "mode": "dry-run"}, 105.5)
	equal(desk_.pending, null)
	equal(desk_.notice_text(106.0), "FIRE drain n1 sent (dry-run)")
	check(not desk_.notice_error)
	equal(desk_.notice_text(106.0 + ControlDesk.NOTICE_SECONDS), "", "the notice fades")


func test_the_window_lapses_and_another_key_rearms() -> void:
	var desk_ := desk()
	desk_.press("D", 100.0)
	desk_.answer("/control/arm", true, ARM, 100.0)
	equal(desk_.press("D", 111.0), {}, "after the window: no fire")
	equal(desk_.pending, null)
	check(desk_.notice_error and desk_.notice_text(111.0).contains("lapsed"), desk_.notice_text(111.0))
	desk_.press("D", 112.0)
	desk_.answer("/control/arm", true, ARM, 112.0)
	equal(desk_.press("U", 113.0), {"path": "/control/arm", "body": {"control": "resume"}}, "another key arms that control")
	equal(desk_.pending, null, "and drops the pending one")
	desk_.answer("/control/arm", true, {"control": "resume", "target": "n1", "confirm": "lab: U resumes n1", "runs": "scontrol update nodename=n1 state=resume", "seconds": 10.0, "mode": "dry-run"}, 113.0)
	equal([desk_.pending.id, desk_.pending.key, desk_.pending.reason], ["resume", "U", false])
	desk_.tick(130.0)
	equal(desk_.pending, null, "a tick closes a lapsed window")
	check(desk_.notice_text(130.0).contains("press U again"))


func test_disabled_controls_and_unknown_keys_send_nothing() -> void:
	var desk_ := desk()
	equal(desk_.press("K", 100.0), {}, "cancel job needs a job")
	equal(desk_.notice_text(100.0), "cancel job: select a job")
	check(desk_.notice_error)
	equal(desk_.press("Z", 100.0), {})
	check(desk_.handles("k") and desk_.handles("a") and not desk_.handles("z"))
	equal(desk_.activate("nope", 100.0), {})
	equal(desk_.fire(100.0), {}, "nothing armed")
	equal(desk_.notice_text(100.0), "nothing is armed")


func test_the_armed_toggle_lands_in_the_state_at_once() -> void:
	var desk_ := desk()
	equal(desk_.press("a", 100.0), {"path": "/control/armed", "body": {"on": false}}, "it was on")
	desk_.answer("/control/armed", true, {"armed": false, "armed_for": 0.0, "mode": "dry-run"}, 100.0)
	check(not desk_.controls.armed)
	equal(desk_.notice_text(100.0), "ARMED off")
	equal(desk_.press("A", 101.0), {"path": "/control/armed", "body": {"on": true}})
	desk_.answer("/control/armed", true, {"armed": true, "armed_for": 180.0, "mode": "dry-run"}, 101.0)
	equal([desk_.controls.armed, desk_.controls.armed_for, desk_.controls.received], [true, 180.0, 101.0])
	equal(desk_.notice_text(101.0), "ARMED on for 180 s (DRY-RUN)")
	equal(desk_.controls.header(161.0)["armed_for"], 120.0, "the header counts from the answer")


func test_disarming_gates_the_controls_at_once_and_arming_frees_them() -> void:
	var desk_ := desk()
	desk_.press("D", 100.0)
	desk_.answer("/control/arm", true, ARM, 100.0)
	check(desk_.pending != null and desk_.controls.action_of("drain").enabled)
	desk_.press("A", 101.0)
	desk_.answer("/control/armed", true, {"armed": false, "armed_for": 0.0, "mode": "dry-run"}, 101.0)
	equal([desk_.controls.action_of("drain").enabled, desk_.controls.action_of("drain").hint], [false, "ARMED off"], "a mutating control is held back the moment the toggle is off")
	equal([desk_.controls.action_of("delete").enabled, desk_.controls.action_of("delete").armed_left], [false, 0.0])
	check(desk_.controls.action_of("inspect").enabled, "a read-only control stays free")
	equal(desk_.pending, null, "the pending arm of a mutating control is dropped")
	equal(desk_.badges(101.0)[1]["text"], "SAFE")
	desk_.press("A", 102.0)
	desk_.answer("/control/armed", true, {"armed": true, "armed_for": 180.0, "mode": "dry-run"}, 102.0)
	equal([desk_.controls.action_of("drain").enabled, desk_.controls.action_of("drain").hint], [true, ""], "free again at once")
	equal([desk_.controls.action_of("cancel").enabled, desk_.controls.action_of("cancel").hint], [false, "select a job"], "another guard keeps its own words")
	equal(desk_.badges(102.0)[1]["text"], "ARMED 180s")
	desk_.tick(102.0 + 180.0)
	check(not desk_.controls.armed and not desk_.controls.action_of("drain").enabled, "the toggle running out gates them too")


func test_refusals_become_the_notice_and_drop_the_arm() -> void:
	var desk_ := desk()
	desk_.press("X", 100.0)
	desk_.answer("/control/arm", false, {"error": "ARMED is off: switch it on first"}, 100.0)
	equal([desk_.pending, desk_.awaiting, desk_.notice_text(100.0), desk_.notice_error], [null, "", "ARMED is off: switch it on first", true])
	desk_.press("D", 101.0)
	desk_.answer("/control/arm", true, ARM, 101.0)
	desk_.press("D", 102.0)
	desk_.answer("/control/fire", false, {}, 102.0)
	equal([desk_.pending, desk_.notice_text(102.0)], [null, "refused"])


func test_cancel_select_and_badges() -> void:
	var desk_ := desk()
	desk_.press("D", 100.0)
	desk_.answer("/control/arm", true, ARM, 100.0)
	desk_.cancel(101.0)
	equal([desk_.pending, desk_.notice_text(101.0), desk_.notice_error], [null, "drain cancelled", false])
	equal(desk_.select_job("8"), {"path": "/control/select", "body": {"job": "8"}})
	equal(desk_.select_node("n2"), {"path": "/control/select", "body": {"node": "n2"}})
	desk_.answer("/control/select", true, {"node": "n2", "job": "8"}, 101.0)
	equal(desk_.controls.selection_text(), "node n2 · job 8")
	equal(desk_.badges(100.0), [{"text": "DRY-RUN", "tone": "dry"}, {"text": "ARMED 170s", "tone": "armed"}])
	desk_.controls.armed = false
	desk_.controls.hold = true
	desk_.controls.busy = "drain n1"
	desk_.controls.mode = "real"
	equal(desk_.badges(100.0).map(func(badge: Dictionary) -> String: return badge["text"]), ["REAL", "SAFE", "HOLD", "busy: drain n1"])
	equal(desk_.badges(100.0)[0]["tone"], "real")
	equal(ControlDesk.new().badges(0.0), [{"text": "control: unreachable", "tone": "error"}])
	equal(ControlDesk.new().status_text(0.0), "waiting for the control server's first answer")
	equal(ControlDesk.new().status_text(0.0, false), "no --control-url given: nothing to arm from here")
	equal(desk_.status_text(0.0), "")
	equal(desk_.status_text(7.2), "control server unreachable for 7 s")
	desk_.controls.poll_error = "no pod"
	equal(desk_.status_text(0.0), "poll: no pod")


func test_a_new_state_without_the_pending_control_drops_it() -> void:
	var desk_ := desk()
	desk_.press("D", 100.0)
	desk_.answer("/control/arm", true, ARM, 100.0)
	desk_.update(Controls.parse({"mode": "dry-run", "groups": []}))
	equal(desk_.pending, null)
