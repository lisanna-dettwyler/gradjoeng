# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const ARM := {"control": "drain", "target": "n1", "confirm": "lab: D drains n1 (dry-run)", "runs": "scontrol update nodename=n1 state=drain", "seconds": 10.0, "mode": "dry-run"}


func panel() -> ControlsPanel:
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var controls := Controls.parse(script.snapshot())
	controls.received = 100.0
	panel_.desk.update(controls)
	return panel_


func test_panel_shows_badges_selection_and_a_button_per_control() -> void:
	var panel_ := panel()
	panel_.refresh(100.0)
	equal(panel_.badge_texts(), PackedStringArray(["DRY-RUN", "ARMED 170s"]))
	equal(panel_.button_captions(), PackedStringArray(["D  drain node", "U  resume node", "I  inspect pod", "X  delete pod", "K  cancel job", "H  cluster hold"]))
	check(panel_.action_buttons["cancel"].disabled, "a control the server disables")
	equal(panel_.action_buttons["cancel"].tooltip_text, "select a job", "with the reason as its tooltip")
	check(not panel_.action_buttons["drain"].disabled)
	check(not panel_.confirm_box.visible, "no confirm box without an arm")
	equal(panel_.job_buttons.size(), 0, "n1 runs no job")
	equal(panel_._results[1].text, "11:01PM  ARM delete n1: lab: X again (10s) deletes pod w-n1")
	check(not panel_.status_label.visible)
	panel_.refresh(100.0, 9.0)
	equal([panel_.status_label.visible, panel_.status_label.text], [true, "control server unreachable for 9 s"])
	panel_.free()


func test_panel_shows_the_confirm_box_while_an_arm_is_pending() -> void:
	var panel_ := panel()
	var sent: Array = []
	panel_.requested.connect(func(path: String, body: Dictionary) -> void: sent.append([path, body]))
	check(panel_.key_press("D", 100.0), "a control's key is taken")
	equal(sent, [["/control/arm", {"control": "drain"}]])
	check(not panel_.key_press("Z", 100.0), "an unknown key is not")
	panel_.desk.answer("/control/arm", true, ARM, 100.0)
	panel_.refresh(102.0)
	check(panel_.confirm_box.visible)
	equal(panel_.confirm_label.text, ARM["confirm"])
	equal(panel_.runs_label.text, "runs: " + ARM["runs"])
	equal(panel_.countdown_label.text, "FIRE within 8 s: D again, or the button")
	check(panel_.reason_edit.visible, "the drain takes a reason")
	equal(panel_.fire_button.text, "FIRE (DRY-RUN)")
	equal(panel_.action_buttons["drain"].text, "D  FIRE drain node (8 s)")
	panel_.desk.cancel(103.0)
	panel_.refresh(103.0)
	check(not panel_.confirm_box.visible)
	equal(panel_.notice_label.text, "drain cancelled")
	panel_.free()


func test_panel_lists_the_jobs_on_the_selected_node() -> void:
	var panel_ := panel()
	panel_.desk.answer("/control/select", true, {"node": "n2", "job": "7"}, 100.0)
	panel_.refresh(100.0)
	equal(panel_.job_buttons.size(), 1)
	equal(panel_.job_buttons[0].text, "▸ 7 running 1:00 job7")
	equal(panel_.job_buttons[0].get_meta("job"), "7")
	panel_.free()


func test_inset_and_width() -> void:
	var panel_ := ControlsPanel.new()
	panel_.set_inset(120.0)
	equal(panel_.offset_bottom, -120.0 - ControlsPanel.MARGIN)
	equal(panel_.offset_left, -ControlsPanel.WIDTH - ControlsPanel.MARGIN)
	panel_.refresh(0.0)
	equal(panel_.badge_texts(), PackedStringArray(["NO SERVER"]))
	panel_.free()
