# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const HOST := "aaaa1111bbbb2222"


func world() -> World:
	var world_ := World.new()
	world_.worker_body(HOST)
	world_.apply(Effects.Names.new({HOST: "evaluator-1", "e1": "hello-eval"}))
	var evaluation := world_._evaluation("e1")
	evaluation.phase = "building"
	evaluation.primary_worker = HOST
	for pair in [["b1", "building"], ["b2", "building"], ["b3", "queued"], ["b4", "completed"], ["b5", "failed"], ["b6", "substituted"]]:
		world_._build(evaluation, pair[0]).state = pair[1]
		evaluation.count(pair[0], pair[1])
	evaluation.uploads["c1"] = true
	evaluation.shards[1] = Bodies.Shard.new("cccc3333dddd4444", evaluation.electron)
	evaluation.ended_shards[1] = true
	world_.time = 20.0
	evaluation.idle = 15.0
	world_._evaluation("e2").phase = "completed"
	return world_


func test_evaluation_facts_count_its_builds_shards_worker_and_uploads() -> void:
	var facts := EvaluationFacts.of(world(), "e1")
	equal([facts["id"], facts["name"], facts["phase"]], ["e1", "hello-eval", "building"])
	equal(facts["counts"], {"building": 2, "queued": 1, "completed": 1, "failed": 1, "substituted": 1})
	equal([facts["total"], facts["dots"]], [6, 6])
	equal([facts["shards"], facts["ended_shards"], facts["uploads"]], [1, 1, 1])
	equal(facts["worker"], "evaluator-1")
	check(facts["busy"] and not facts["finished"], "building: busy, not finished")
	near(facts["idle"], 15.0)
	near(facts["fade"], World.EVAL_BUSY_STALE, 0.01, "a busy evaluation fades late")
	near(facts["age"], 20.0)
	equal(EvaluationFacts.of(world(), "e2")["worker"], "", "no evaluating worker known")
	equal(EvaluationFacts.of(world(), "nope"), {})
	equal(EvaluationFacts.of(null, "e1"), {})


func test_evaluation_card_rows_are_the_done_bar_the_states_shards_worker_uploads_and_quiet() -> void:
	var card := EvaluationFacts.card(EvaluationFacts.of(world(), "e1"), true)
	equal(card["caption"]["name"], "hello-eval")
	equal(card["caption"]["color"], Palette.state("building"))
	equal(card["caption"]["text"], "building · 6 builds")
	equal(card["caption"]["badge"], "SELECTED")
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["done", "active", "queued", "good", "bad", "shards", "worker", "uploads", "quiet"])
	equal(FactCard.rows_of(card), 10)
	near(card["rows"][0]["share"], 0.5, 0.001, "three of six builds are done")
	equal(card["rows"][0]["value"], "3/6")
	equal(card["rows"][0]["color"], Palette.state("failed"), "one failed: the bar goes red")
	equal(card["rows"][1]["items"].size(), 2)
	equal([card["rows"][1]["value"], card["rows"][2]["value"], card["rows"][3]["value"], card["rows"][4]["value"]], ["2", "1", "2", "1"])
	equal(card["rows"][5]["value"], "1 · 1 done")
	equal(card["rows"][5]["items"][0]["shape"], "square")
	equal(card["rows"][6]["text"], "evaluator-1")
	equal(card["rows"][7]["value"], "1")
	near(card["rows"][8]["share"], 15.0 / World.EVAL_BUSY_STALE, 0.0001)
	equal(card["rows"][8]["value"], "15s")
	var bare := EvaluationFacts.card(EvaluationFacts.of(world(), "e2"))
	equal(bare["rows"].map(func(row: Dictionary) -> String: return row["label"]), ["done", "active", "queued", "good", "bad", "quiet"], "no shards, worker or uploads: no rows for them")
	equal(bare["rows"][0]["value"], "0/0")
	equal(bare["caption"]["badge"], "")
	equal([CardRows.age(42.0), CardRows.age(600.0), CardRows.age(3725.0), CardRows.age(-3.0)], ["42s", "10m", "1h02", "0s"])
	equal(EvaluationFacts.card({}), {})


func test_the_panel_draws_the_evaluation_card_in_place_of_the_lines() -> void:
	var panel_ := ControlsPanel.new()
	panel_.desk.set_highlight("evaluation", "e1", "hello-eval")
	panel_.show_card("evaluation", EvaluationFacts.of(world(), "e1"))
	check(panel_.card_shown(), "the evaluation's card shows while it is highlighted")
	panel_.refresh(100.0)
	check(panel_.card.visible and not panel_.highlight_label.visible, "the card stands in for the header lines")
	near(panel_.card.custom_minimum_size.y, 10 * FactCard.ROW + 2.0, 0.01)
	panel_.tab.free()
	panel_.free()
