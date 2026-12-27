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
func step(world: World, seconds: float, dt: float = 1.0) -> void:
	var left := seconds
	while left > 0.0:
		var slice := minf(dt, left)
		world.update(slice)
		left -= slice
		if world.evaluations.has("e1"):
			world.evaluations["e1"].idle = 0.0


func build(world: World) -> Bodies.Build:
	return world.evaluations["e1"].builds.get("b1")


func cached(id: String) -> Fleet.Cached:
	var row := Fleet.Cached.new()
	row.build = id
	row.derivation = "d"
	row.at = "2026-01-01T00:00:00Z"
	row.cache = "main"
	return row


func test_a_dot_stays_active_or_finished_until_its_output_is_stored_then_vanishes() -> void:
	var world := world_with_evaluation()
	world.apply(Effects.BuildChanged.new("b1", "e1", "building", "db1"))
	step(world, 7200.0, 10.0)
	equal([build(world).alpha, build(world).stored], [1.0, false], "an active build keeps its dot")
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed", "db1"))
	step(world, 7200.0, 10.0)
	equal([build(world).alpha, build(world).stored], [1.0, false], "a finished build whose output is not stored yet keeps its dot, hours on")
	world.observe_cached([cached("db1")])
	step(world, 0.6, 0.1)
	check(build(world).stored and build(world).alpha < 1.0 and build(world).alpha > 0.0, "the dot fades once the feed says the output is stored")
	step(world, 1.0, 0.1)
	equal(build(world), null, "about a second later the dot is gone")
	equal(world.build_count(), 0)
	equal(world.evaluations["e1"].state_counts, {"completed": 1}, "the counts stay exact without the dot")
	equal(world.evaluations["e1"].build_states["b1"], "completed")


func test_a_stored_dot_flies_into_the_cache_that_holds_it_and_vanishes_there() -> void:
	var world := world_with_evaluation()
	world.apply(Effects.CachesListed.new({"c1": "main"}))
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed", "db1"))
	step(world, 3.0, 0.1)
	check(build(world) != null and build(world).absorbed and not build(world).stored, "fallen in, waiting for the feed")
	world.observe_cached([cached("db1")])
	step(world, 0.3, 0.1)
	var dot := build(world)
	check(dot != null and dot.stored and dot.bound == "c1" and dot.alpha == 1.0, "the dot is bound for the cache, whole on its way")
	equal(dot.electron.host, "cache:c1")
	step(world, 1.0, 0.1)
	equal(build(world), null, "it vanished into the cache")
	check(world.caches["c1"].flash > 0.3, "which lit up")
	check(world.fx.any(func(effect: Variant) -> bool: return effect is Spark), "with sparks")
	equal(world.evaluations["e1"].state_counts, {"completed": 1}, "the counts stay exact")
	var elsewhere := world_with_evaluation()
	elsewhere.apply(Effects.CachesListed.new({"c1": "main"}))
	elsewhere.apply(Effects.BuildChanged.new("b2", "e1", "completed", "db2"))
	step(elsewhere, 3.0, 0.1)
	var row := cached("db2")
	row.cache = "other"
	elsewhere.observe_cached([row])
	step(elsewhere, 0.3, 0.1)
	var other: Bodies.Build = elsewhere.evaluations["e1"].builds.get("b2")
	check(other != null and other.stored and other.bound == "" and other.alpha < 1.0, "a cache the view does not have: the dot fades where it is")


func test_a_substituted_build_vanishes_on_its_own_and_a_retry_brings_the_dot_back() -> void:
	var world := world_with_evaluation()
	world.apply(Effects.BuildChanged.new("b1", "e1", "substituted", "db1"))
	check(not build(world).stored, "the dot arrives and falls in first")
	step(world, 1.6, 0.1)
	check(build(world) != null and build(world).absorbed and build(world).stored, "substituted counts as stored once it has fallen in")
	step(world, 1.4, 0.1)
	equal(build(world), null)
	world.apply(Effects.BuildChanged.new("b1", "e1", "building", "db1"))
	check(build(world) != null and build(world).alpha == 1.0 and not build(world).stored, "a build active again gets its dot back")
	world.observe_cached([cached("db1")])
	step(world, 5.0, 0.5)
	check(build(world) != null and build(world).alpha == 1.0, "a feed row does not take an active build's dot")
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed", "db1"))
	step(world, 3.0, 0.1)
	equal(build(world), null, "once finished and fallen in, the remembered row takes it")


func test_the_feed_rows_match_the_build_id_too_are_bounded_and_parse() -> void:
	var world := world_with_evaluation()
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed"))
	world.observe_cached([cached("b1")])
	step(world, 3.0, 0.1)
	equal(build(world), null, "a build without a derivation build id matches on its own id")
	var many: Array = []
	for index in World.CACHED_REMEMBERED + 10:
		many.append(cached("x%d" % index))
	world.observe_cached(many)
	equal(world.cached_ids.size(), World.CACHED_REMEMBERED)
	check(not world.cached_ids.has("x0") and world.cached_ids.has("x%d" % (World.CACHED_REMEMBERED + 9)), "the oldest are forgotten first")
	check(Cli.parse(["--file", "x", "--dot-fade", "120"]).error != "", "--dot-fade is no more")
	var fleet := Fleet.parse({"cached": [{"build": "db1", "derivation": "d1", "at": "t", "cache": "main"}, {"build": ""}, "junk"]})
	equal(fleet.cached.size(), 1)
	equal([fleet.cached[0].build, fleet.cached[0].derivation, fleet.cached[0].at, fleet.cached[0].cache], ["db1", "d1", "t", "main"])
	equal(Fleet.parse({}).cached.size(), 0)
