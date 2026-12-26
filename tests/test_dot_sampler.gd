# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func ids(count: int) -> Array:
	var result := []
	for index in count:
		result.append("01a0e%03d-%04d-7abc-8def-%012d" % [index % 1000, index, index])
	return result


func admitted(list: Array, ratio: int) -> Array:
	return list.filter(func(id: String) -> bool: return DotSampler.admits(id, ratio))


func queue_builds(world: World, list: Array) -> void:
	for id in list:
		world.apply(Effects.BuildChanged.new(id, "e1", "queued"))


func test_parse_takes_auto_or_whole_numbers() -> void:
	equal(["auto", "1", "100", "1000", "0", "-5", "1.5", "x", ""].map(DotSampler.parse), [0, 1, 100, 1000, -1, -1, -1, -1, -1])


func test_auto_ratio_steps_with_the_builds_seen() -> void:
	equal([0, 999, 1000, 1001, 50000, 50001, 200000].map(DotSampler.auto_ratio), [1, 1, 1, 100, 100, 1000, 1000])
	equal([DotSampler.describe(1), DotSampler.describe(100)], ["1 dot = 1 build", "1 dot = 100 builds"])


func test_sampling_is_sparse_deterministic_and_nested() -> void:
	var all := ids(10000)
	equal(admitted(all, 1).size(), 10000)
	var hundredth := admitted(all, 100)
	check(hundredth.size() >= 60 and hundredth.size() <= 140, "about 1 in 100, got %d" % hundredth.size())
	equal(admitted(all, 100), hundredth)
	var thousandth := admitted(all, 1000)
	check(thousandth.size() >= 3 and thousandth.size() <= 20, "about 1 in 1000, got %d" % thousandth.size())
	for id in thousandth:
		check(id in hundredth, "1:1000 dots are 1:100 dots too")


func test_world_keeps_counts_exact_while_drawing_sampled_dots() -> void:
	var world := World.new()
	world.sampler.ratio = 100
	world.apply(Effects.EvaluationChanged.new("e1", "queued", "big"))
	var all := ids(500)
	queue_builds(world, all)
	var evaluation: Bodies.Evaluation = world.evaluations["e1"]
	equal([evaluation.build_states.size(), evaluation.state_counts], [500, {"queued": 500}])
	equal(evaluation.builds.size(), admitted(all, 100).size())
	check(evaluation.builds.size() < 20, "few dots, got %d" % evaluation.builds.size())
	var dot: String = evaluation.builds.keys()[0]
	world.apply(Effects.BuildChanged.new(dot, "e1", "completed"))
	equal(evaluation.builds[dot].state, "completed")
	equal(evaluation.state_counts, {"queued": 499, "completed": 1})
	world.apply(Effects.BuildChanged.new(all[0] if all[0] != dot else all[1], "e1", "failed"))
	equal(evaluation.state_counts, {"queued": 498, "completed": 1, "failed": 1})
	equal(evaluation.status_line(), "queued · 500 builds · 1 dot = 100")
	equal(world.dot_label(), "1 dot = 100 builds")


func test_auto_mode_thins_dots_as_an_evaluation_grows() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "queued", "big"))
	var all := ids(1001)
	queue_builds(world, all.slice(0, 1000))
	var evaluation: Bodies.Evaluation = world.evaluations["e1"]
	equal([evaluation.dot_ratio, evaluation.builds.size(), evaluation.status_line()], [1, 1000, "queued"])
	queue_builds(world, all.slice(1000))
	equal([evaluation.dot_ratio, evaluation.builds.size()], [100, admitted(all, 100).size()])
	for id in evaluation.builds:
		check(DotSampler.admits(id, 100), "survivors are sampled")
	equal(world.dot_label(), "1 dot = 100 builds (auto)")
	equal(evaluation.status_line(), "queued · 1001 builds · 1 dot = 100")
	world.apply(Effects.EvaluationChanged.new("e1", "completed"))
	world.update(World.EVAL_LINGER + World.EVAL_FADE + 1.0)
	check(not world.build_owner.has(all[3]), "retired evaluation forgets every build")
