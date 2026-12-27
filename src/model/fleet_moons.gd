# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FleetMoons
extends RefCounted
## The hosts of the Slurm fleet as moons: one ring per pool between the evaluation orbits and the
## worker ring, a moon per host sized by its CPUs, lit while it builds and dim while it idles, its
## phase the share of its allocated CPUs (or the disk the feed reports), dark when drained and
## cracked when down, a mote circling it per running job. Pure simulation, no nodes.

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
	var position := Vector3.ZERO
	var host: Fleet.Host
	var born := 0.0


var moons := {}
var pools: Array[String] = []
var selected := ""
var time := 0.0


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


func update(dt: float) -> void:
	time += dt
	for name in moons.keys():
		var moon: Moon = moons[name]
		moon.angle += wrapf(moon.target - moon.angle, -PI, PI) * minf(dt / SETTLE, 1.0)
		moon.lit = lerpf(moon.lit, moon.target_lit, minf(dt / LIGHT_EASE, 1.0))
		moon.flash *= pow(0.1, dt)
		moon.alpha = clampf(moon.alpha + (-dt if moon.gone else dt) / FADE, 0.0, 1.0)
		if moon.gone and moon.alpha <= 0.0:
			moons.erase(name)
			if selected == name:
				selected = ""
			continue
		moon.position = place(moon.ring, moon.angle, time)


## Position of a moon on its ring: the inner ring spins fastest, every ring tilts a little more.
static func place(ring: int, angle: float, at: float) -> Vector3:
	var radius := ring_radius(ring)
	var spin := angle + at * RING_SPIN / (1.0 + 0.5 * ring)
	var tilt := RING_TILT * (ring + 1)
	return Vector3(cos(spin) * radius, sin(spin) * radius * sin(tilt), sin(spin) * radius * cos(tilt))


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
