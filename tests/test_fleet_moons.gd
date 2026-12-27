# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func fleet(nodes: Array, jobs: Array = []) -> Fleet:
	return Fleet.parse({"nodes": nodes, "jobs": jobs})


func node(name: String, arch: String, state: String = "idle", cpus_alloc: int = 0, cpus_total: int = 16) -> Dictionary:
	return {"name": name, "arch": arch, "state": state, "cpus_alloc": cpus_alloc, "cpus_total": cpus_total}


func step(moons: FleetMoons, seconds: float, dt: float = 0.05) -> void:
	for i in ceili(seconds / dt):
		moons.update(dt)


func test_one_moon_per_host_on_its_pool_ring() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet([node("x86-0", "x86_64"), node("arm-1", "aarch64"), node("arm-0", "aarch64")]), 0.0)
	equal(moons.moons.keys().size(), 3)
	equal(moons.pools, ["arm", "x86"], "named pools in alphabetical order")
	equal([moons.moons["arm-0"].ring, moons.moons["arm-1"].ring, moons.moons["x86-0"].ring], [0, 0, 1])
	near(absf(moons.moons["arm-1"].target - moons.moons["arm-0"].target), PI, 1e-4, "two moons share a ring half a turn apart")
	equal(moons.ordered().map(func(moon: FleetMoons.Moon) -> String: return moon.name), ["arm-0", "arm-1", "x86-0"])


func test_pool_rings_keep_their_order_once_seen() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet([node("x86-0", "x86_64")]), 0.0)
	moons.observe(fleet([node("x86-0", "x86_64"), node("arm-0", "aarch64"), node("n1", "")]), 1.0)
	equal(moons.pools, ["x86", "arm", ""], "the first pool keeps the inner ring; the unknown pool goes last")
	equal(FleetMoons.pool_label("aarch64"), "arm")
	equal(FleetMoons.pool_label("x86_64"), "x86")
	equal(FleetMoons.pool_label("riscv"), "riscv")


func test_moons_glow_while_building_and_dim_when_idle() -> void:
	var moons := FleetMoons.new()
	var snapshot := fleet([node("arm-0", "aarch64", "allocated", 4), node("arm-1", "aarch64")], [{"id": "1", "state": "running", "node": "arm-0"}])
	moons.observe(snapshot, 0.0)
	equal(moons.moons["arm-0"].target_lit, 1.0, "a running job lights the moon")
	equal(moons.moons["arm-0"].jobs, 1)
	equal(moons.moons["arm-1"].target_lit, FleetMoons.IDLE_LIT, "an idle host is dim")
	equal(moons.lit_count(), 1)
	step(moons, 20.0)
	near(moons.moons["arm-0"].lit, 1.0, 1e-3)
	near(moons.moons["arm-1"].lit, FleetMoons.IDLE_LIT, 1e-3)
	var building := fleet([{"name": "arm-1", "arch": "aarch64", "state": "allocated", "building": ["zlib-1.3"], "building_kind": "live"}])
	moons.observe(building, 1.0)
	equal(moons.moons["arm-1"].target_lit, 1.0, "a live build lights the moon without a job in the feed")


func test_drained_moons_go_dark_and_down_moons_crack() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet([node("x86-0", "x86_64", "draining"), node("x86-1", "x86_64", "down*"), node("x86-2", "x86_64", "idle")]), 0.0)
	equal([moons.moons["x86-0"].dark, moons.moons["x86-0"].cracked], [true, false])
	equal([moons.moons["x86-1"].dark, moons.moons["x86-1"].cracked], [false, true])
	equal([moons.moons["x86-2"].dark, moons.moons["x86-2"].cracked], [false, false])


func test_phase_is_the_allocated_share_unless_the_feed_reports_disk() -> void:
	var host := Fleet.Host.new()
	host.cpus_alloc = 4
	host.cpus_total = 16
	near(FleetMoons.phase_of(host), 0.25)
	host.disk_pct = 71
	near(FleetMoons.phase_of(host), 0.71, 1e-4, "the disk wins")
	host.cpus_total = 0
	host.disk_pct = -1
	near(FleetMoons.phase_of(host), 0.0)
	var parsed := Fleet.parse({"nodes": [{"name": "a", "disk_pct": 55}, {"name": "b"}, {"name": "c", "disk_pct": 140}]})
	equal([parsed.hosts[0].disk_pct, parsed.hosts[1].disk_pct, parsed.hosts[2].disk_pct], [55, -1, 100])


func test_moon_size_grows_with_cpus_within_bounds() -> void:
	near(FleetMoons.size_for(0), FleetMoons.SIZE_MIN)
	check(FleetMoons.size_for(16) > FleetMoons.size_for(4), "more cpus, bigger moon")
	near(FleetMoons.size_for(100000), FleetMoons.SIZE_MAX)


func test_a_host_gone_from_the_feed_fades_out() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet([node("x86-0", "x86_64"), node("x86-1", "x86_64")]), 0.0)
	step(moons, FleetMoons.FADE + 0.5)
	near(moons.moons["x86-0"].alpha, 1.0)
	moons.select("x86-1")
	moons.observe(fleet([node("x86-0", "x86_64")]), 1.0)
	check(moons.moons["x86-1"].gone, "marked gone")
	equal(moons.selected, "x86-1", "the selection holds while the moon fades")
	step(moons, FleetMoons.FADE + 0.5)
	check(not moons.moons.has("x86-1"), "faded moon removed")
	equal(moons.selected, "", "the selection clears with the moon")
	moons.observe(fleet([node("x86-0", "x86_64"), node("x86-1", "x86_64")]), 2.0)
	check(moons.moons.has("x86-1") and not moons.moons["x86-1"].gone, "a returning host gets its moon back")


func test_moons_settle_onto_their_rings() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet([node("arm-0", "aarch64"), node("x86-0", "x86_64")]), 0.0)
	step(moons, 10.0)
	var inner: FleetMoons.Moon = moons.moons["arm-0"]
	var outer: FleetMoons.Moon = moons.moons["x86-0"]
	near(inner.position.length(), FleetMoons.ring_radius(0), 1e-3, "the inner ring")
	near(outer.position.length(), FleetMoons.ring_radius(1), 1e-3, "the outer ring")
	check(absf(outer.position.y) > absf(inner.position.y) or absf(outer.position.y) < 1e-6 and absf(inner.position.y) < 1e-6, "the outer ring tilts more")
	check(FleetMoons.ring_radius(0) > World.SUN_RADIUS + 13.0 and FleetMoons.ring_radius(3) < World.WORKER_RING, "rings sit between the evaluation orbits and the worker ring")
	near(FleetMoons.place(0, 0.0, 0.0).x, FleetMoons.ring_radius(0))


func test_motes_circle_a_moon_per_running_job() -> void:
	var moon := FleetMoons.Moon.new()
	moon.size = 1.0
	moon.position = Vector3(5, 0, 0)
	equal(FleetMoons.motes(moon, 0.0).size(), 0)
	moon.jobs = 3
	var motes := FleetMoons.motes(moon, 0.0)
	equal(motes.size(), 3)
	for mote in motes:
		near(Vector2(mote.x - 5.0, mote.z).length(), 1.7, 1e-3, "a mote rides at 1.7 radii")
	moon.jobs = 50
	equal(FleetMoons.motes(moon, 0.0).size(), FleetMoons.MAX_MOTES)


func test_pool_colours_are_stable_and_distinct() -> void:
	equal(FleetMoons.pool_color("arm", 0), FleetMoons.POOL_COLORS["arm"])
	check(FleetMoons.pool_color("arm", 0) != FleetMoons.pool_color("x86", 1), "the two pools differ")
	equal(FleetMoons.pool_color("", 2), FleetMoons.UNKNOWN_COLOR)
	equal(FleetMoons.pool_color("riscv", 1), FleetMoons.SPARE_COLORS[1])
	var moons := FleetMoons.new()
	moons.observe(fleet([node("arm-0", "aarch64")]), 0.0)
	equal(moons.color_of(moons.moons["arm-0"]), FleetMoons.POOL_COLORS["arm"])


func test_select_by_name() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet([node("arm-0", "aarch64")]), 0.0)
	equal(moons.select("arm-0"), "arm-0")
	equal(moons.select("nope"), "", "an unknown name clears the selection")


func test_the_nearest_mote_wins_over_its_moon() -> void:
	var spots: Array[Dictionary] = [
		{"center": Vector2(100, 100), "radius": 20.0, "moon": null, "job": null},
		{"center": Vector2(108, 100), "radius": 7.0, "moon": null, "job": "j1"},
		{"center": Vector2(300, 300), "radius": 7.0, "moon": null, "job": "j2"},
	]
	equal(MoonOverlay.nearest_spot(spots, Vector2(106, 100))["job"], "j1")
	equal(MoonOverlay.nearest_spot(spots, Vector2(90, 100))["job"], null, "the moon where no mote reaches")
	equal(MoonOverlay.nearest_spot(spots, Vector2(500, 500)), {})


func step_with(moons: FleetMoons, seconds: float, anchors: Dictionary, dt: float = 0.05) -> void:
	for i in ceili(seconds / dt):
		moons.update(dt, anchors)


func test_a_moon_orbits_the_worker_that_dispatches_into_its_partition() -> void:
	var moons := FleetMoons.new()
	moons.observe(Fleet.parse({"nodes": [
		{"name": "a-0", "arch": "x86_64", "partition": "pool-a", "state": "idle", "cpus_total": 4},
		{"name": "a-1", "arch": "x86_64", "partition": "pool-a", "state": "idle", "cpus_total": 4},
		{"name": "b-0", "arch": "aarch64", "partition": "pool-b", "state": "idle", "cpus_total": 4}]}), 0.0)
	moons.set_parents({"pool-a": "w1"})
	var anchor := Vector3(40.0, 0.0, 0.0)
	step_with(moons, FleetMoons.REPARENT + 2.0, {"w1": anchor})
	var a0: FleetMoons.Moon = moons.moons["a-0"]
	var a1: FleetMoons.Moon = moons.moons["a-1"]
	var b0: FleetMoons.Moon = moons.moons["b-0"]
	equal([a0.parent, a1.parent, b0.parent], ["w1", "w1", ""], "the partition's moons orbit its dispatcher, the other pool stays")
	equal([a0.blend, a1.blend, b0.blend], [1.0, 1.0, 0.0])
	equal([a0.slot, a1.slot, a0.siblings], [0, 1, 2])
	near(a0.position.distance_to(anchor), FleetMoons.local_radius(2), 0.05, "on the worker's orbit")
	near(a1.position.distance_to(anchor), FleetMoons.local_radius(2), 0.05)
	near((a0.position - anchor).angle_to(a1.position - anchor), PI, 0.05, "two moons share the orbit half a turn apart")
	near(b0.position.length(), FleetMoons.ring_radius(b0.ring), 0.05, "the pool ring at the centre")
	var rings := moons.rings()
	equal(rings.size(), 3, "a ring per pool and one around the worker")
	equal([rings[0]["alpha"], rings[1]["alpha"]], [1.0, 0.0], "the pool ring the moons left has faded")
	equal([rings[2]["centre"], rings[2]["radius"], rings[2]["alpha"]], [anchor, FleetMoons.local_radius(2), 1.0])
	moons.set_parents({"pool-a": "missing"})
	step_with(moons, FleetMoons.REPARENT + 2.0, {"w1": anchor})
	equal([a0.parent, a0.blend], ["", 0.0], "a dispatcher the view has no body for: back to the pool ring")
	near(a0.position.length(), FleetMoons.ring_radius(a0.ring), 0.05)
	equal(moons.rings().size(), 2)
	moons.set_parents({"x86": "w1"})
	moons.update(0.05, {"w1": anchor})
	equal(a0.parent, "w1", "a pool's dispatcher stands in when the partition has none")
	moons.update(0.05, {})
	equal(a0.parent, "", "no anchor, no orbit")


func test_a_workers_orbit_is_wide_grows_with_its_moons_and_keeps_clear_of_the_next_worker() -> void:
	near(FleetMoons.local_radius(1), FleetMoons.LOCAL_BASE + FleetMoons.LOCAL_GAP, 1e-6, "one moon: the base plus a gap")
	near(FleetMoons.local_radius(12), FleetMoons.LOCAL_BASE + 12.0 * FleetMoons.LOCAL_GAP, 1e-6, "twelve moons: wider")
	check(FleetMoons.local_radius(12) >= 14.0, "a twelve-node orbit is clearly larger than the old 5-unit one")
	near(FleetMoons.local_radius(12, 20.0), 20.0 * FleetMoons.LOCAL_ROOM, 1e-6, "a neighbour 20 away caps the orbit at its share of the gap")
	check(FleetMoons.local_radius(12, 20.0) < FleetMoons.local_radius(12), "the cap bites")
	equal(FleetMoons.nearest_other({"w-a": Vector3(40, 0, 0), "w-b": Vector3(40, 0, 20), "w-c": Vector3(-40, 0, 0)}, "w-a"), 20.0)
	equal(FleetMoons.nearest_other({"w-a": Vector3(40, 0, 0)}, "w-a"), INF, "alone: no cap")
	var nodes := []
	for index in 12:
		nodes.append({"name": "a-%d" % index, "arch": "aarch64", "partition": "arm", "state": "idle", "cpus_total": 4})
	var moons := FleetMoons.new()
	moons.observe(Fleet.parse({"nodes": nodes}), 0.0)
	moons.set_parents({"arm": "w-a"})
	var anchors := {"w-a": Vector3(40, 0, 0), "w-b": Vector3(40, 0, 20)}
	step_with(moons, FleetMoons.REPARENT + 2.0, anchors)
	var expected := FleetMoons.local_radius(12, 20.0)
	for index in 12:
		var moon: FleetMoons.Moon = moons.moons["a-%d" % index]
		equal([moon.parent, moon.siblings], ["w-a", 12])
		near(moon.room, 20.0, 1e-6)
		near(moon.position.distance_to(anchors["w-a"]), expected, 0.05, "a-%d on the capped orbit" % index)
		check(moon.position.distance_to(anchors["w-b"]) > expected, "a-%d stays clear of the next worker" % index)
	var family := moons.rings().filter(func(ring: Dictionary) -> bool: return ring["centre"] == anchors["w-a"])
	equal(family.size(), 1)
	near(family[0]["radius"], expected, 1e-6, "the drawn ring matches")


func test_moons_dim_to_the_feeds_dim_while_it_is_stale_and_come_back() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet([node("a", "x86_64")]), 0.0)
	step(moons, 4.0)
	near(moons.moons["a"].alpha, 1.0, 0.01)
	moons.dim = FleetHealth.DIM
	step(moons, 4.0)
	near(moons.moons["a"].alpha, FleetHealth.DIM, 0.01, "the moon settles at the dim")
	moons.dim = 1.0
	step(moons, 4.0)
	near(moons.moons["a"].alpha, 1.0, 0.01, "and comes back")
