# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


## A world with every build drawn and one evaluation, awake for as long as the test runs.
func world_with_evaluation() -> World:
	var world := World.new()
	world.sampler.ratio = 1
	world.apply(Effects.EvaluationChanged.new("e1", "building", "repo"))
	return world


## Runs the world for `seconds` while the evaluation stays awake (its own retirement is not under test).
func step(world: World, seconds: float, dt: float = 10.0) -> void:
	var left := seconds
	while left > 0.0:
		var slice := minf(dt, left)
		world.update(slice)
		left -= slice
		if world.evaluations.has("e1"):
			world.evaluations["e1"].idle = 0.0


func build(world: World) -> Bodies.Build:
	return world.evaluations["e1"].builds.get("b1")


func test_a_dot_stays_while_the_build_is_active_then_fades_over_the_hour_and_leaves() -> void:
	var world := world_with_evaluation()
	world.apply(Effects.BuildChanged.new("b1", "e1", "building"))
	step(world, 7200.0)
	equal([build(world).alpha, build(world).settled], [1.0, false], "an active build never fades")
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed"))
	near(build(world).settled_at, world.time)
	equal(build(world).alpha, 1.0)
	step(world, 1800.0)
	near(build(world).alpha, 0.5, 0.01, "half the hour gone, half the dot")
	step(world, 900.0)
	near(build(world).alpha, 0.25, 0.01)
	step(world, 900.0)
	equal(build(world), null, "an hour after it settled the dot is gone")
	equal(world.build_count(), 0)
	equal(world.evaluations["e1"].state_counts, {"completed": 1}, "the counts stay exact without the dot")
	equal(world.evaluations["e1"].build_states["b1"], "completed")


func test_a_build_active_again_comes_back_at_full_strength() -> void:
	var world := world_with_evaluation()
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed"))
	step(world, 1800.0)
	near(build(world).alpha, 0.5, 0.01)
	world.apply(Effects.BuildChanged.new("b1", "e1", "retrying"))
	equal([build(world).alpha, build(world).settled], [1.0, false], "a retry mid-fade revives the dot")
	step(world, 7200.0)
	equal(build(world).alpha, 1.0, "and it stays while active")
	world.apply(Effects.BuildChanged.new("b1", "e1", "failed"))
	step(world, 3700.0)
	equal(build(world), null, "faded out again")
	world.apply(Effects.BuildChanged.new("b1", "e1", "building"))
	check(build(world) != null and build(world).alpha == 1.0, "a faded-out build that restarts gets a fresh dot")
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed"))
	step(world, 10.0)
	world.apply(Effects.BuildChanged.new("b1", "e1", "substituted"))
	near(build(world).settled_at, world.time, 0.01, "another settled state restarts the fade from its own change")


func test_the_fade_time_is_a_setting_and_the_servers_time_counts_in_live_mode() -> void:
	var world := world_with_evaluation()
	world.dot_fade = 100.0
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed"))
	step(world, 50.0, 5.0)
	near(build(world).alpha, 0.5, 0.01, "half the configured fade")
	step(world, 50.0, 5.0)
	equal(build(world), null)
	var live := world_with_evaluation()
	live.wall_clock = func() -> float: return 100000.0
	live.apply(Effects.BuildChanged.new("b1", "e1", "completed", "", 100000.0 - 1800.0))
	near(build(live).settled_at, live.time - 1800.0, 0.01, "settled when the server says, half an hour ago")
	step(live, 1.0, 1.0)
	near(build(live).alpha, 0.5, 0.01)
	var replay := world_with_evaluation()
	replay.apply(Effects.BuildChanged.new("b1", "e1", "completed", "", 100000.0 - 1800.0))
	near(build(replay).settled_at, replay.time, 0.01, "without a wall clock (replay) the console's own clock counts")
	var parsed: Array = EventParser.parse({"event": "build.completed", "at": "2026-09-26T23:23:38.840922117Z", "content": {"build_id": "b9", "evaluation_id": "e1", "status": 3}})
	near(parsed[0].at, Timestamps.parse("2026-09-26T23:23:38.840922117Z"), 0.001, "the parser carries the server's time")
	equal(EventParser.parse({"event": "build.completed", "content": {"build_id": "b9", "evaluation_id": "e1", "status": 3}})[0].at, 0.0)
	var options := Cli.parse(["--file", "x", "--dot-fade", "120"])
	equal([options.dot_fade, options.error], [120.0, ""])
	equal(Cli.parse(["--file", "x"]).dot_fade, World.DOT_FADE_DEFAULT)
	check(Cli.parse(["--file", "x", "--dot-fade", "0"]).error != "", "--dot-fade 0")
	check(Cli.parse(["--file", "x", "--dot-fade", "soon"]).error != "", "--dot-fade soon")
