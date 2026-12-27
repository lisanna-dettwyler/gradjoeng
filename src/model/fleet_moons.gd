# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FleetMoons
extends RefCounted
## The hosts of the Slurm fleet as moons: one ring per pool between the evaluation orbits and the
## worker ring, a moon per host sized by its CPUs, lit while it builds and dim while it idles, its
## phase the share of its allocated CPUs (or the disk the feed reports), dark when drained and
## cracked when down, a mote circling it per running job. A host whose partition has a dispatching
## worker (the feed's topology) leaves its pool ring and orbits that worker instead, moving over
## in REPARENT seconds; without one it keeps the pool ring. Pure simulation, no nodes.

const RING_BASE := 24.0
const RING_GAP := 3.2
const RING_TILT := 0.16
const RING_SPIN := 0.03
const SETTLE := 2.5
const LIGHT_EASE := 1.8
const IDLE_LIT := 0.22
const FADE := 3.0
const SIZE_MIN := 0.45
const SIZE_MAX := 1.15
const MAX_MOTES := 8
const MOTE_RATE := 1.4
const POOL_COLORS := {"arm": Color("c8a2ff"), "x86": Color("7fe7ff")}
const SPARE_COLORS := [Color("ffd27f"), Color("7fffb5"), Color("ff9ad5"), Color("b5b5ff")]
const UNKNOWN_COLOR := Color("9aa0b4")
## The orbit around a dispatching worker: its radius (growing with the moons on it), spin, tilt,
## and the seconds a moon takes to move between its pool ring and it.
## A worker's orbit: wide at the base, wider per moon on it, and never more than LOCAL_ROOM of the
## distance to the nearest other worker, so a twelve-node ring stays clear of its neighbours.
const LOCAL_BASE := 9.0
const LOCAL_GAP := 0.45
const LOCAL_ROOM := 0.42
const LOCAL_SPIN := 0.22
const LOCAL_TILT := 0.42
const REPARENT := 4.0


class Moon:
	var name := ""
	var pool := ""
	var ring := 0
	var angle := 0.0
	var target := 0.0
	var size := SIZE_MIN
	var state := "other"
	var lit := 0.0
	var target_lit := IDLE_LIT
	var phase := 0.0
	var dark := false
	var cracked := false
	var flash := 0.0
	var alpha := 0.0
	var gone := false
	var jobs := 0
	var _orbit := Vector3.ZERO
	## Where the moon is: on its ring or its worker's orbit, or gliding to its row of the tree view.
	var position: Vector3:
		get:
			return TreeLayout.at("moon", name, _orbit)
		set(value):
			_orbit = value
	var host: Fleet.Host
	var born := 0.0
	## The worker the moon orbits ("" on the pool ring), its place among that worker's moons, and
	## how far over it has moved (0 = the pool ring, 1 = the worker's orbit); the worker's last position.
	var parent := ""
	var slot := 0
	var siblings := 1
	var blend := 0.0
	var anchor := Vector3.ZERO
	## The distance from the moon's worker to the nearest other worker (INF when there is none).
	var room := INF


var moons := {}
## Partition (or pool) -> the id of the worker that dispatches into it; worker id -> its position.
var parents := {}
var anchors := {}
var pools: Array[String] = []
var selected := ""
var time := 0.0
## The alpha the moons settle at: 1 while the feed is live, less while its snapshot is stale.
var dim := 1.0


## Short pool label of an architecture: aarch64 -> arm, x86_64 -> x86, anything else as given.
static func pool_label(arch: String) -> String:
	if arch.begins_with("aarch64") or arch.begins_with("arm"):
		return "arm"
	if arch.begins_with("x86") or arch.begins_with("amd64"):
		return "x86"
	return arch


static func pool_color(pool: String, index: int) -> Color:
	if POOL_COLORS.has(pool):
		return POOL_COLORS[pool]
	if pool.is_empty():
		return UNKNOWN_COLOR
	return SPARE_COLORS[maxi(index, 0) % SPARE_COLORS.size()]


static func size_for(cpus_total: int) -> float:
	return clampf(0.3 + 0.17 * sqrt(float(maxi(cpus_total, 0))), SIZE_MIN, SIZE_MAX)


static func ring_radius(ring: int) -> float:
	return RING_BASE + RING_GAP * ring


## Lit fraction of a host: the disk the feed reports when it does, else its allocated CPUs.
static func phase_of(host: Fleet.Host) -> float:
	if host.disk_pct >= 0:
		return clampf(host.disk_pct / 100.0, 0.0, 1.0)
	if host.cpus_total <= 0:
		return 0.0
	return clampf(float(host.cpus_alloc) / host.cpus_total, 0.0, 1.0)


## Takes a fleet snapshot: new hosts get a moon, known ones their state, missing ones fade out.
func observe(fleet: Fleet, now: float) -> void:
	var seen := {}
	var by_pool := {}
	for host in fleet.hosts:
		var pool := pool_label(host.arch)
		if not by_pool.has(pool):
			by_pool[pool] = []
		by_pool[pool].append(host)
		seen[host.name] = true
	var ordered: Array[String] = []
	for pool in pools:
		if by_pool.has(pool):
			ordered.append(pool)
	var fresh: Array[String] = []
	for pool in by_pool.keys():
		if pool not in ordered:
			fresh.append(pool)
	fresh.sort_custom(func(a: String, b: String) -> bool: return b.is_empty() if a.is_empty() != b.is_empty() else a < b)
	ordered.append_array(fresh)
	pools = ordered
	for ring in pools.size():
		var hosts: Array = by_pool[pools[ring]]
		hosts.sort_custom(func(a: Fleet.Host, b: Fleet.Host) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
		for index in hosts.size():
			var host: Fleet.Host = hosts[index]
			var moon: Moon = moons.get(host.name)
			var target := index * TAU / hosts.size() + ring * 0.7
			if moon == null:
				moon = Moon.new()
				moon.name = host.name
				moon.born = now
				moon.angle = target
				moon.flash = 1.0
				moons[host.name] = moon
			moon.host = host
			moon.pool = pools[ring]
			moon.ring = ring
			moon.target = target
			moon.size = size_for(host.cpus_total)
			moon.state = host.state
			moon.jobs = fleet.jobs_on(host).size()
			var building := host.building_kind == "live" and not host.building.is_empty()
			moon.target_lit = 1.0 if building or moon.jobs > 0 else IDLE_LIT
			if moon.gone:
				moon.gone = false
				moon.flash = 1.0
			moon.phase = phase_of(host)
			moon.dark = host.state == "drain"
			moon.cracked = host.state == "down"
	for name in moons:
		if not seen.has(name):
			moons[name].gone = true
	if selected and not moons.has(selected):
		selected = ""


func set_parents(by_partition: Dictionary) -> void:
	parents = by_partition


## The worker a moon orbits: its host's partition's dispatcher, else its pool's; "" without one
## among the anchored workers.
func parent_of(moon: Moon) -> String:
	var partition: String = moon.host.partition if moon.host else ""
	var id: String = str(parents.get(partition, "")) if partition else ""
	if id.is_empty():
		id = str(parents.get(moon.pool, ""))
	return id if anchors.has(id) else ""


## A frame: the moons settle on their rings or move over to their workers (`p_anchors`: worker id
## -> position), the lights ease, the gone ones fade.
func update(dt: float, p_anchors: Dictionary = {}) -> void:
	time += dt
	anchors = p_anchors
	var families := {}
	for moon in ordered():
		moon.parent = parent_of(moon)
		if moon.parent:
			if not families.has(moon.parent):
				families[moon.parent] = []
			families[moon.parent].append(moon)
	for parent in families:
		var family: Array = families[parent]
		for index in family.size():
			family[index].slot = index
			family[index].siblings = family.size()
	for name in moons.keys():
		var moon: Moon = moons[name]
		moon.angle += wrapf(moon.target - moon.angle, -PI, PI) * minf(dt / SETTLE, 1.0)
		moon.lit = lerpf(moon.lit, moon.target_lit, minf(dt / LIGHT_EASE, 1.0))
		moon.flash *= pow(0.1, dt)
		moon.alpha = move_toward(moon.alpha, 0.0 if moon.gone else dim, dt / FADE)
		if moon.gone and moon.alpha <= 0.0:
			moons.erase(name)
			if selected == name:
				selected = ""
			continue
		if moon.parent:
			moon.anchor = anchors[moon.parent]
			moon.room = nearest_other(anchors, moon.parent)
		moon.blend = move_toward(moon.blend, 1.0 if moon.parent else 0.0, dt / REPARENT)
		var on_ring := place(moon.ring, moon.angle, time)
		if moon.blend <= 0.0:
			moon.position = on_ring
		else:
			moon.position = on_ring.lerp(place_local(moon.anchor, moon.slot, moon.siblings, time, moon.room), smoothstep(0.0, 1.0, moon.blend))


## How far the worker `parent` is from the nearest other worker in `anchors` (INF when alone).
static func nearest_other(anchors: Dictionary, parent: String) -> float:
	var nearest := INF
	var at: Vector3 = anchors[parent]
	for other in anchors:
		if other != parent:
			nearest = minf(nearest, at.distance_to(anchors[other]))
	return nearest


## Position of a moon on its ring: the inner ring spins fastest, every ring tilts a little more.
static func place(ring: int, angle: float, at: float) -> Vector3:
	var radius := ring_radius(ring)
	var spin := angle + at * RING_SPIN / (1.0 + 0.5 * ring)
	var tilt := RING_TILT * (ring + 1)
	return Vector3(cos(spin) * radius, sin(spin) * radius * sin(tilt), sin(spin) * radius * cos(tilt))


## Position of a moon on its worker's orbit: `count` moons share it evenly, spinning together,
## the orbit kept inside the worker's `room`.
static func place_local(centre: Vector3, slot: int, count: int, at: float, room: float = INF) -> Vector3:
	var radius := local_radius(count, room)
	var a := slot * TAU / maxi(count, 1) + at * LOCAL_SPIN
	return centre + Vector3(cos(a) * radius, sin(a) * radius * sin(LOCAL_TILT), sin(a) * radius * cos(LOCAL_TILT))


## The radius of a worker's orbit with `count` moons: LOCAL_BASE plus LOCAL_GAP per moon, capped at
## LOCAL_ROOM of the distance to the nearest other worker.
static func local_radius(count: int, room: float = INF) -> float:
	return minf(LOCAL_BASE + LOCAL_GAP * count, room * LOCAL_ROOM)


## The rings to draw: one per pool at the centre (fading as its moons leave for their workers) and
## one per worker with moons (growing in as they arrive): [{centre, radius, tilt, color, alpha}].
func rings() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var families := {}
	for ring in pools.size():
		var pool: String = pools[ring]
		var count := 0
		var away := 0.0
		for moon in moons.values():
			if moon.pool != pool or moon.gone:
				continue
			count += 1
			away += moon.blend
			if moon.parent:
				if not families.has(moon.parent):
					families[moon.parent] = {"centre": moon.anchor, "radius": local_radius(moon.siblings, moon.room), "tilt": LOCAL_TILT, "color": pool_color(pool, ring), "alpha": 0.0, "count": 0}
				families[moon.parent]["alpha"] += moon.blend
				families[moon.parent]["count"] += 1
		var alpha := 1.0 - away / count if count > 0 else 1.0
		result.append({"centre": Vector3.ZERO, "radius": ring_radius(ring), "tilt": RING_TILT * (ring + 1), "color": pool_color(pool, ring), "alpha": alpha})
	for parent in families:
		var family: Dictionary = families[parent]
		family["alpha"] = family["alpha"] / maxi(family["count"], 1)
		family.erase("count")
		result.append(family)
	return result


## Positions of the motes circling a moon, one per running job (MAX_MOTES at most).
static func motes(moon: Moon, at: float) -> PackedVector3Array:
	var result := PackedVector3Array()
	var count := mini(moon.jobs, MAX_MOTES)
	for index in count:
		var a := at * MOTE_RATE + index * TAU / count + moon.angle
		var r := moon.size * 1.7
		result.append(moon.position + Vector3(cos(a) * r, sin(a * 1.3) * r * 0.35, sin(a) * r))
	return result


func color_of(moon: Moon) -> Color:
	return pool_color(moon.pool, pools.find(moon.pool))


## Selects a host by name for the controls; an unknown name clears the selection. Returns the selection.
func select(name: String) -> String:
	selected = name if moons.has(name) else ""
	return selected


func ordered() -> Array:
	var result := moons.values()
	result.sort_custom(func(a: Moon, b: Moon) -> bool: return a.ring < b.ring if a.ring != b.ring else a.name.naturalnocasecmp_to(b.name) < 0)
	return result


func lit_count() -> int:
	return moons.values().filter(func(moon: Moon) -> bool: return moon.target_lit >= 1.0 and not moon.gone).size()
