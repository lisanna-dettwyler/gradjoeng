# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Topology
extends RefCounted
## How the fleet hangs together, as the fleet feed serves it: which Gradient worker dispatches into
## each Slurm partition (`topology.dispatchers`), which worker is an exec host
## (`topology.exec_hosts`), each named by a reference (a worker id, the first 8+ characters of one,
## a worker's name, or a regular expression on the name), and the autoscale gates' numbers per
## partition and per host (`autoscale.slurm`, `autoscale.exec`: `known`, `stale`, `age_s`, `error`,
## `entries`). References resolve against the workers the view knows. Pure, no nodes.

## The numbers a partition's gate reports, in the order the facts show them.
const SLURM_NUMBERS := ["target", "replicas", "busy", "usable", "pending_jobs", "pending_cpus", "need", "min", "max", "hold_target", "hold_until", "paused"]
## The numbers an exec host's gate reports, in the order the facts show them.
const EXEC_NUMBERS := ["state", "work", "open_attempts", "idle_since", "want", "hold_until", "queued", "running", "evals_in_flight", "unsatisfiable"]
## Shorter words for the facts.
const WORDS := {"pending_jobs": "pending jobs", "pending_cpus": "pending cpus", "hold_target": "hold target", "hold_until": "hold until", "open_attempts": "open attempts", "idle_since": "idle since", "evals_in_flight": "evals in flight"}
## The entry of a gate's own heartbeat, not a partition or host.
const GATE_ENTRY := "gate"
const NO_STATE := "no gate state yet"
const ROLE_DISPATCHER := "dispatcher"
const ROLE_EXEC_HOST := "exec_host"

## Partition -> worker reference; host -> worker reference.
var dispatchers := {}
var exec_hosts := {}
## Gate kind ("slurm", "exec") -> {known, stale, age_s, error, entries}.
var autoscale := {}
## The scaling objects behind each partition (the feed's `scaling`): known, error, polled_at and
## the entries by partition (driver, replicas, ready, nodes, busy, target, min, max, paused,
## instance_type, instance_options, history, nodegroup, capacity_type, last_scale).
var scaling := {}
var _patterns := {}


static func parse(snapshot: Variant) -> Topology:
	var topology := Topology.new()
	if not snapshot is Dictionary:
		return topology
	var shape: Variant = snapshot.get("topology")
	if shape is Dictionary:
		topology.dispatchers = _refs(shape.get("dispatchers"))
		topology.exec_hosts = _refs(shape.get("exec_hosts"))
	var gates: Variant = snapshot.get("autoscale")
	if gates is Dictionary:
		for kind in gates:
			var gate: Variant = gates[kind]
			if not gate is Dictionary:
				continue
			var entries := {}
			var raw: Variant = gate.get("entries")
			if raw is Dictionary:
				for which in raw:
					if raw[which] is Dictionary:
						entries[str(which)] = raw[which]
			topology.autoscale[str(kind)] = {"known": bool(gate.get("known", false)), "stale": bool(gate.get("stale", false)),
				"age_s": float(gate.get("age_s")) if gate.get("age_s") is float or gate.get("age_s") is int else -1.0,
				"error": str(gate.get("error", "")), "entries": entries}
	var scaling: Variant = snapshot.get("scaling")
	if scaling is Dictionary:
		var entries := {}
		var raw: Variant = scaling.get("entries")
		if raw is Dictionary:
			for which in raw:
				if raw[which] is Dictionary:
					entries[str(which)] = raw[which]
		topology.scaling = {"known": bool(scaling.get("known", false)), "error": str(scaling.get("error", "")), "polled_at": str(scaling.get("polled_at", "")), "entries": entries}
	return topology


## The scaling objects behind a partition ({} when the feed has none).
func scaling_of(which: String) -> Dictionary:
	var entries: Dictionary = scaling.get("entries", {})
	return entries.get(which, {})


## Whether the feed named any topology at all.
func known() -> bool:
	return not dispatchers.is_empty() or not exec_hosts.is_empty()


## Whether a reference names the worker: its id, the first 8+ characters of its id, its name (case
## does not matter), or a regular expression the name matches (case does not matter).
func matches(ref: String, worker_id: String, name: String) -> bool:
	if ref.is_empty():
		return false
	if worker_id and (worker_id == ref or (ref.length() >= 8 and worker_id.begins_with(ref))):
		return true
	if name and name.to_lower() == ref.to_lower():
		return true
	if name.is_empty():
		return false
	if not _patterns.has(ref):
		var pattern := RegEx.new()
		_patterns[ref] = pattern if pattern.compile("(?i)" + ref) == OK else null
	var compiled: RegEx = _patterns[ref]
	return compiled != null and compiled.search(name) != null


## The id of the one worker of the view a reference names ("" when none or several).
func resolve(ref: String, world: World) -> String:
	var found := ""
	for worker in world.workers.values():
		if matches(ref, worker.id, world.worker_label(worker)):
			if found:
				return ""
			found = worker.id
	return found


## Partition -> the id of the worker that dispatches into it, for the partitions whose dispatcher
## the view has.
func parents(world: World) -> Dictionary:
	var result := {}
	for partition in dispatchers:
		var id := resolve(dispatchers[partition], world)
		if id:
			result[partition] = id
	return result


## What a worker is in the fleet: {role: dispatcher|exec_host|"", which: the partition or host}.
func role_of(worker_id: String, world: World) -> Dictionary:
	var name := world.worker_label(world.workers[worker_id]) if world.workers.has(worker_id) else ""
	for partition in dispatchers:
		if matches(dispatchers[partition], worker_id, name):
			return {"role": ROLE_DISPATCHER, "which": str(partition)}
	for host in exec_hosts:
		if matches(exec_hosts[host], worker_id, name):
			return {"role": ROLE_EXEC_HOST, "which": str(host)}
	return {"role": "", "which": ""}


## The gate's numbers for one partition or host ({} when the feed has none).
func numbers(kind: String, which: String) -> Dictionary:
	var gate: Dictionary = autoscale.get(kind, {})
	var entries: Dictionary = gate.get("entries", {})
	return entries.get(which, {}) if which != GATE_ENTRY else {}


## Why a gate's numbers are not to be trusted: "" when known and fresh, else the feed's error, that
## no state has come, or how stale it is.
func status(kind: String) -> String:
	if not autoscale.has(kind):
		return NO_STATE
	var gate: Dictionary = autoscale[kind]
	if gate["error"]:
		return str(gate["error"])
	if not gate["known"]:
		return NO_STATE
	if gate["stale"]:
		return "stale: %s old" % Fleet.elapsed_text(float(gate["age_s"])) if float(gate["age_s"]) >= 0.0 else "stale"
	return ""


## The numbers as facts lines, `name: value`, the known ones in their order, then the gate's last
## decision.
static func lines(kind: String, entry: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for name in (SLURM_NUMBERS if kind == "slurm" else EXEC_NUMBERS):
		if entry.has(name) and entry[name] != null:
			result.append("%s: %s" % [WORDS.get(name, name), value_text(name, entry[name])])
	var decision: Variant = entry.get("last_decision", entry.get("decision"))
	if decision is String and decision:
		result.append("last: %s" % decision)
	return result


## A gate value as the facts show it: a time as a clock, a flag as yes/no, a number whole.
static func value_text(name: String, value: Variant) -> String:
	if value is bool:
		return "yes" if value else "no"
	if name.ends_with("_until") or name.ends_with("_since"):
		var stamp := float(value) if value is float or value is int else 0.0
		return clock(stamp) if stamp > 0.0 else "-"
	if value is float:
		return str(int(value)) if value == floorf(value) else "%.1f" % value
	return str(value)


## A unix time as the local clock, `2:30PM`.
static func clock(stamp: float) -> String:
	var local := int(stamp) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var parts := Time.get_time_dict_from_unix_time(local)
	var hour := int(parts["hour"])
	return "%d:%02d%s" % [(hour + 11) % 12 + 1, int(parts["minute"]), "PM" if hour >= 12 else "AM"]


static func _refs(raw: Variant) -> Dictionary:
	var result := {}
	if raw is Dictionary:
		for which in raw:
			var entry: Variant = raw[which]
			var ref := str(entry.get("worker", "")) if entry is Dictionary else str(entry)
			if ref:
				result[str(which)] = ref
	return result
