# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const ARM := {"control": "drain", "target": "n1", "confirm": "lab: D drains n1", "runs": "scontrol update nodename=n1 state=drain", "seconds": 10.0}


func panel() -> ControlsPanel:
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var controls := Controls.parse(script.snapshot())
	controls.received = 100.0
	panel_.desk.update(controls)
	panel_.desk.set_highlight("moon", "n1", "n1")
	panel_.desk.client_selected = true
	return panel_


func test_panel_shows_badges_selection_and_a_button_per_control() -> void:
	var panel_ := panel()
	panel_.refresh(100.0)
	equal(panel_.badge_texts(), PackedStringArray(["ARMED 170s"]))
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
	panel_.tab.free()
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
	equal(panel_.fire_button.text, "FIRE")
	equal(panel_.action_buttons["drain"].text, "D  FIRE drain node (8 s)")
	panel_.desk.cancel(103.0)
	panel_.refresh(103.0)
	check(not panel_.confirm_box.visible)
	equal(panel_.notice_label.text, "drain cancelled")
	panel_.tab.free()
	panel_.free()


func test_disarming_dims_the_buttons_in_the_same_refresh() -> void:
	var panel_ := panel()
	panel_.refresh(100.0)
	check(not panel_.action_buttons["drain"].disabled)
	panel_.desk.answer("/control/armed", true, {"armed": false, "armed_for": 0.0}, 100.0)
	panel_.refresh(100.0)
	check(panel_.action_buttons["drain"].disabled and panel_.action_buttons["delete"].disabled, "held back at once")
	equal(panel_.action_buttons["drain"].tooltip_text, "ARMED off")
	check(not panel_.action_buttons["inspect"].disabled)
	equal(panel_.badge_texts(), PackedStringArray(["SAFE"]))
	panel_.desk.answer("/control/armed", true, {"armed": true, "armed_for": 180.0}, 100.0)
	panel_.refresh(100.0)
	check(not panel_.action_buttons["drain"].disabled)
	equal(panel_.badge_texts(), PackedStringArray(["ARMED 180s"]))
	panel_.tab.free()
	panel_.free()


func test_panel_shows_only_the_highlighted_kind() -> void:
	var panel_ := panel()
	panel_.desk.set_highlight("", "")
	panel_.desk.client_selected = false
	panel_.refresh(100.0)
	equal(panel_.button_captions().size(), 0, "nothing highlighted: no controls, whatever the server holds selected")
	equal(panel_.highlight_label.text, ControlDesk.NOTHING_HIGHLIGHTED)
	check(not panel_.facts_label.visible and not panel_._jobs_title.visible and not panel_._selection.visible, "the server's own selection is not shown")
	panel_.desk.set_highlight("moon", "n1", "n1")
	panel_.refresh(100.0)
	equal(panel_.button_captions().size(), 6, "a fleet host: the fleet's six")
	equal(panel_.highlight_label.text, "highlighted: slurm node n1")
	check(panel_._jobs_title.visible, "the highlighted host is the server's node: its jobs")
	panel_.desk.client_selected = true
	panel_.refresh(100.0)
	equal([panel_._selection.visible, panel_._selection.text], [true, "fleet target: node n1 · job 7"])
	panel_.desk.set_highlight("evaluation", "e1", "gobgp.nix", PackedStringArray(["evaluation: gobgp.nix", "state: queued", "3 builds · 1 building"]))
	panel_.refresh(100.0)
	equal(panel_.button_captions(), PackedStringArray(), "no fleet buttons on an evaluation")
	equal(panel_.highlight_label.text, "highlighted: evaluation gobgp.nix")
	equal([panel_.facts_label.visible, panel_.facts_label.text], [true, "evaluation: gobgp.nix\nstate: queued\n3 builds · 1 building"])
	equal([panel_._group_titles[0].text, panel_._group_lines[0].text], ["EVALUATION", ControlDesk.NO_ACTIONS])
	check(not panel_._jobs_title.visible, "the node's jobs belong to the fleet kind")
	panel_.desk.set_highlight("moon", "n2", "n2", PackedStringArray(["slurm node: n2", "state: idle"]))
	panel_.refresh(100.0)
	equal(panel_.button_captions().size(), 6)
	equal(panel_.highlight_label.text, "highlighted: slurm node n2")
	check(not panel_._jobs_title.visible, "the server's node is n1: its jobs are not n2's")
	panel_.tab.free()
	panel_.free()


func test_panel_lists_the_jobs_on_the_selected_node() -> void:
	var panel_ := panel()
	panel_.desk.answer("/control/select", true, {"node": "n2", "job": "7"}, 100.0)
	panel_.desk.set_highlight("moon", "n2", "n2")
	panel_.refresh(100.0)
	equal(panel_.job_buttons.size(), 1)
	equal(panel_.job_buttons[0].text, "▸ 7 running 1:00 job7")
	equal(panel_.job_buttons[0].get_meta("job"), "7")
	panel_.tab.free()
	panel_.free()


func test_inset_and_width() -> void:
	var panel_ := ControlsPanel.new()
	panel_.set_inset(120.0)
	equal(panel_.offset_bottom, -120.0 - ControlsPanel.MARGIN)
	equal(panel_.offset_left, -ControlsPanel.WIDTH - ControlsPanel.MARGIN)
	panel_.tab.free()
	panel_.free()


func test_tab_names_the_keys_and_opens_the_panel() -> void:
	var panel_ := ControlsPanel.new()
	var opened: Array = []
	panel_.toggled.connect(func(open: bool) -> void: opened.append(open))
	panel_.visible = false
	check(panel_.tab != null and panel_.tab.get_parent() == null, "the tab is a sibling, not a child, so it shows while the panel hides")
	equal(panel_.tab.text, ControlsPanel.TAB_CLOSED)
	equal(panel_.tab.offset_right, -ControlsPanel.MARGIN, "closed: at the window's right edge")
	equal(panel_.tab.offset_top, ControlsPanel.MARGIN)
	panel_.tab.pressed.emit()
	check(panel_.visible, "a click on the tab opens the panel")
	equal(opened, [true])
	equal(panel_.tab.text, ControlsPanel.TAB_OPEN)
	equal(panel_.tab.offset_right, panel_.offset_left - 2.0, "open: the tab is the panel's left edge")
	equal(panel_.tab.offset_left, panel_.tab.offset_right - ControlsPanel.TAB_SIZE.x)
	panel_.toggle()
	check(not panel_.visible and opened == [true, false])
	equal(panel_.tab.text, ControlsPanel.TAB_CLOSED)
	panel_.tab.free()
	panel_.free()


func test_panel_opens_without_a_server_and_says_so() -> void:
	var panel_ := ControlsPanel.new()
	panel_.configured = false
	panel_.refresh(0.0)
	equal(panel_.badge_texts(), PackedStringArray(["control: unreachable"]), "no --control-url: the header says so")
	equal([panel_.status_label.visible, panel_.status_label.text], [true, "no --control-url given: nothing to arm from here"])
	equal(panel_.button_captions(), PackedStringArray(), "nothing to press")
	check(not panel_.key_press("D", 0.0), "the controls' keys mean nothing yet")
	check(panel_.key_press("A", 0.0), "the ARMED key is still taken")
	panel_.desk.answer("/control/armed", false, {"error": "no control server: start with --control-url"}, 0.0)
	panel_.refresh(0.0)
	equal(panel_.notice_label.text, "no control server: start with --control-url")
	panel_.configured = true
	panel_.refresh(0.0, 7.0)
	equal(panel_.badge_texts(), PackedStringArray(["control: unreachable"]), "a refused connection: the header says so")
	equal(panel_.status_label.text, "control server unreachable for 7 s")
	panel_.refresh(0.0, 0.0)
	equal(panel_.status_label.text, "waiting for the control server's first answer")
	panel_.tab.free()
	panel_.free()


func test_the_outcome_line_sits_under_the_fired_control() -> void:
	var panel_ := panel()
	panel_.desk.press("i", 100.0)
	panel_.desk.answer("/control/arm", true, {"control": "inspect", "target": "n1", "confirm": "lab: I inspects n1", "runs": "kubectl get pod w-n1", "seconds": 10.0}, 100.5)
	panel_.desk.press("I", 101.0)
	panel_.desk.answer("/control/fire", true, {"control": "inspect", "target": "n1", "started": true}, 101.5)
	panel_.refresh(103.5)
	equal(panel_.outcome_labels["inspect"].text, "↳ running… 2 s")
	check(panel_.outcome_labels["inspect"].visible and not panel_.outcome_labels["drain"].visible, "under the fired control only")
	var script: GDScript = load("res://tests/test_controls.gd")
	var snapshot: Dictionary = script.snapshot()
	snapshot["log_seq"] = 8
	snapshot["results"] = [{"seq": 7, "at": "11:02PM", "text": "FIRE inspect n1: kubectl get pod w-n1"}, {"seq": 8, "at": "11:02PM", "text": "RESULT inspect n1: ✓ n1: Running · 0 restarts · 3h 2m · has nix-daemon"}]
	panel_.desk.update(Controls.parse(snapshot))
	panel_.refresh(104.0)
	equal(panel_.outcome_labels["inspect"].text, "↳ ✓ n1: Running · 0 restarts · 3h 2m · has nix-daemon")
	panel_.desk.press("k", 105.0)
	panel_.refresh(105.0)
	equal(panel_.outcome_labels["cancel"].text, "↳ select a job", "a held-back control says why under itself")
	check(not panel_.outcome_labels["inspect"].visible, "one outcome line at a time")
