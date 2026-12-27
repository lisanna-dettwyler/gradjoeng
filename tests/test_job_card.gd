# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func row() -> Dictionary:
	return {"id": "7", "name": "Nix Build - jbh3nsn4jivx9cb22x3w3w2d603k34p5-hello-2.12.1.drv", "state": "running", "elapsed": "1:02:03", "node": "n2", "partition": "x86", "user": "u"}


func fleet_job() -> Fleet.Job:
	var job := Fleet.Job.new()
	job.id = "7"
	job.building = PackedStringArray(["zlib-1.3", "onnxruntime-1.24.4"])
	job.building_more = 2
	job.building_kind = "live"
	job.log_bytes = 2048
	return job


func test_job_facts_join_the_servers_row_with_the_fleets_word() -> void:
	var facts := JobFacts.of(row(), fleet_job())
	equal([facts["id"], facts["short"], facts["state"], facts["elapsed"]], ["7", "hello-2.12.1", "running", "1:02:03"])
	equal([facts["building"], facts["building_more"], facts["log_bytes"]], [["zlib-1.3", "onnxruntime-1.24.4"], 2, 2048])
	var bare := JobFacts.of(row())
	equal([bare["building"], bare["log_bytes"], bare["partition"]], [[], 0, "x86"])
	equal(JobFacts.row_text(facts), "Nix Build - jbh3nsn4jivx9cb22x3w3w2d603k34p5-hello-2.12.1.drv\nbuilding zlib-1.3 · onnxruntime-1.24.4 +2", "the whole name, then what it builds")
	equal(JobFacts.row_text(bare), row()["name"], "nothing known: the name alone")
	var recent := fleet_job()
	recent.building_kind = "recent"
	recent.building_more = 0
	check(JobFacts.row_text(JobFacts.of(row(), recent)).ends_with("built last zlib-1.3 · onnxruntime-1.24.4"))


func test_the_job_card_rows_and_the_build_it_leads_to() -> void:
	var card := JobFacts.card(JobFacts.of(row(), fleet_job()), true)
	equal(card["caption"]["name"], "hello-2.12.1")
	equal(card["caption"]["text"], "job 7 · running · 1:02:03")
	equal(card["caption"]["badge"], "SELECTED")
	equal(card["caption"]["color"], Palette.fleet("allocated"))
	var labels: Array = card["rows"].map(func(row_: Dictionary) -> String: return row_["label"])
	equal(labels, ["state", "where", "user", "builds", "log"])
	equal(FactCard.rows_of(card), 6)
	equal(card["rows"][1]["text"], "n2 · x86")
	equal(card["rows"][3]["items"], ["zlib-1.3", "onnxruntime-1.2…", "+2"], "names clipped as badges; the row under the button carries them whole")
	check(str(card["rows"][4]["text"]).ends_with("KiB"), "the log size in units")
	equal(card["tooltip"], row()["name"])
	equal(JobFacts.card({}), {})
	var world_ := World.new()
	world_.apply(Effects.Names.new({"b1": "onnxruntime-1.24.4"}))
	var evaluation := world_._evaluation("e1")
	world_._build(evaluation, "b1")
	world_._build(evaluation, "b2")
	equal(JobFacts.build_of(world_, JobFacts.of(row(), fleet_job())), "e1/b1", "the live building name that the view knows")
	equal(JobFacts.build_of(world_, JobFacts.of(row())), "", "no building names: no build")
	var recent := fleet_job()
	recent.building_kind = "recent"
	equal(JobFacts.build_of(world_, JobFacts.of(row(), recent)), "", "names built last are not followed")
	equal(JobFacts.build_of(null, {}), "")


func test_the_panel_wraps_job_names_and_shows_the_selected_jobs_card() -> void:
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var controls := Controls.parse(script.snapshot())
	controls.received = 100.0
	panel_.desk.update(controls)
	panel_.desk.set_highlight("moon", "n2", "n2")
	panel_.set_fleet_jobs([fleet_job()])
	panel_.refresh(100.0)
	equal(panel_.job_buttons[0].text, "▸ 7 running 1:00", "the button line: marker, id, state, elapsed")
	equal(panel_.job_names[0].text, "job7\nbuilding zlib-1.3 · onnxruntime-1.24.4 +2", "the whole name wraps under it with what it builds")
	equal(panel_.job_names[0].autowrap_mode, TextServer.AUTOWRAP_WORD_SMART)
	check(panel_.job_names[0].visible and panel_.job_buttons[0].tooltip_text.contains("job7"))
	check(panel_.job_card.visible, "the server holds job 7: its card shows under the list")
	equal(panel_.job_card.card["caption"]["badge"], "SELECTED")
	equal(panel_.job_card.card["caption"]["text"], "job 7 · running · 1:00")
	var picked := []
	panel_.job_picked.connect(func(job: Dictionary) -> void: picked.append(job["id"]))
	panel_.job_buttons[0].pressed.emit()
	equal(picked, ["7"], "a click hands the job to the owner")
	panel_.desk.answer("/control/select", true, {"node": "n2", "job": "", "kind": "node", "id": "n2", "name": "n2", "role": ""}, 100.0)
	panel_.refresh(100.0)
	check(not panel_.job_card.visible, "no job held: no card")
	panel_.tab.free()
	panel_.free()
