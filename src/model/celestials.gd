# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Celestials
extends RefCounted
## Every selectable body as a list: the server, the Gradient workers, the fleet moons, the
## evaluations, the caches, the substituter beacons and, behind a filter so thousands of dots do
## not flood it, the builds. One row per body: kind, name, state, a one-line detail. A query of
## words narrows the list (every word must appear in the row; `kind:moon` keeps one kind), and a
## cursor walks it. Pure, no nodes.

## Kinds in the order the list shows them.
const KINDS := ["sun", "worker", "moon", "evaluation", "cache", "beacon", "build"]
## Builds listed at most, and only while a query narrows them.
const BUILD_CAP := 200
## The states an evaluation's detail names first.
const STATE_ORDER := ["building", "queued", "created", "substituted", "completed", "failed", "dependency_failed", "aborted", "timeout", "skipped"]


class Entry:
	var kind := ""
	var id := ""
	var name := ""
	var state := ""
	var detail := ""

	func row() -> PackedStringArray:
		return PackedStringArray([kind, name, state, detail])

	func haystack() -> String:
		return ("%s %s %s %s" % [kind, name, state, detail]).to_lower()


## The listing: the rows that match the query in kind order, and how many builds the cap hid.
class Listing:
	var rows: Array[Entry] = []
	var hidden_builds := 0
	var builds_total := 0


var query := ""
var cursor := 0


## Every body now, unfiltered, builds included (the caller filters; see list()).
static func entries(world: World, moons: FleetMoons, with_builds: bool) -> Array[Entry]:
	var result: Array[Entry] = []
	result.append(_entry("sun", "", Header.TITLE, "server", "%d workers · %d evaluations · %d caches" % [world.workers.size(), world.evaluations.size(), world.caches.size()]))
	for worker in world.workers.values():
		var state := "offline" if not worker.connected else ("unstable" if worker.unstable else "connected")
		result.append(_entry("worker", worker.id, world.worker_label(worker), state, worker_detail(worker)))
	if moons:
		for moon in moons.ordered():
			var host: Fleet.Host = moon.host
			var detail := "%d/%d cpus · %d jobs" % [host.cpus_alloc, host.cpus_total, host.job_ids.size()] if host else ""
			if host and host.activity:
				detail += " · " + host.activity
			result.append(_entry("moon", moon.name, moon.name, moon.state, detail))
	for evaluation in world.evaluations.values():
		result.append(_entry("evaluation", evaluation.id, evaluation_name(world, evaluation), evaluation.phase, evaluation_detail(evaluation)))
	for cache in world.caches.values():
		result.append(_entry("cache", cache.id, world.cache_label(cache), "cache", "binary cache of the instance"))
	for beacon in world.substituters.ordered():
		var detail := "×%d" % maxi(beacon.count, beacon.total)
		if not beacon.recent.is_empty():
			detail += " · last " + beacon.recent[0]
		result.append(_entry("beacon", beacon.id, beacon.display, Substituters.kind_text(beacon.kind), detail))
	if with_builds:
		for evaluation in world.evaluations.values():
			var owner := evaluation_name(world, evaluation)
			for build in evaluation.builds.values():
				result.append(_entry("build", "%s/%s" % [evaluation.id, build.id], world.names.get(build.id, "build %s" % build.id.substr(0, 8)), build.state, "in " + owner))
	result.sort_custom(func(a: Entry, b: Entry) -> bool:
		var ka := KINDS.find(a.kind)
		var kb := KINDS.find(b.kind)
		return ka < kb if ka != kb else a.name.naturalnocasecmp_to(b.name) < 0)
	return result


## The rows for the query: builds join only while a query narrows them, at most BUILD_CAP.
static func list(world: World, moons: FleetMoons, query_: String) -> Listing:
	var listing := Listing.new()
	var words := words_of(query_)
	var with_builds := not words.is_empty()
	for entry in entries(world, moons, with_builds):
		if not matches(entry, words):
			continue
		if entry.kind == "build":
			listing.builds_total += 1
			if listing.builds_total > BUILD_CAP:
				listing.hidden_builds += 1
				continue
		listing.rows.append(entry)
	return listing


static func words_of(query_: String) -> PackedStringArray:
	return query_.to_lower().split(" ", false)


## Every word must appear in the row's text; `kind:x` keeps the kinds that start with x.
static func matches(entry: Entry, words: PackedStringArray) -> bool:
	var text := entry.haystack()
	for word in words:
		if word.begins_with("kind:"):
			if not entry.kind.begins_with(word.substr(5)):
				return false
		elif not text.contains(word):
			return false
	return true


## The cursor moved by `delta` rows, wrapping, over `count` rows.
func move(delta: int, count: int) -> int:
	cursor = posmod(cursor + delta, count) if count > 0 else 0
	return cursor


func clamp_cursor(count: int) -> int:
	cursor = clampi(cursor, 0, maxi(count - 1, 0))
	return cursor


static func worker_detail(worker: Bodies.Worker) -> String:
	var parts := PackedStringArray()
	if worker.cpu != null:
		parts.append("cpu %d%%" % roundi(float(worker.cpu)))
	if worker.network != null:
		parts.append("net %s" % str(worker.network))
	if worker.offline_seconds > 0.0:
		parts.append("offline %ds" % int(worker.offline_seconds))
	return " · ".join(parts)


static func evaluation_name(world: World, evaluation: Bodies.Evaluation) -> String:
	if evaluation.label:
		return evaluation.label
	return world.names.get(evaluation.id, "evaluation %s" % evaluation.id.substr(0, 8))


## `12 builds · 3 building · 2 queued`: the counts in STATE_ORDER, the first three states that have any.
static func evaluation_detail(evaluation: Bodies.Evaluation) -> String:
	var parts := PackedStringArray(["%d builds" % evaluation.builds.size()])
	var named := 0
	for state in STATE_ORDER:
		var count := int(evaluation.state_counts.get(state, 0))
		if count > 0 and named < 3:
			parts.append("%d %s" % [count, state])
			named += 1
	return " · ".join(parts)


static func _entry(kind: String, id: String, name: String, state: String, detail: String) -> Entry:
	var entry := Entry.new()
	entry.kind = kind
	entry.id = id
	entry.name = name
	entry.state = state
	entry.detail = detail
	return entry
