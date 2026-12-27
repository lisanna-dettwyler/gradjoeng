# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Header
extends RefCounted
## The console's header box: the title, then short rows of what an operator needs at a glance, each
## a label and value segments [{text, tone}], laid out as one compact panel. Pure text, no nodes.

const TITLE := "Greydient"
const SEPARATOR := "   "
const BUSY_STATES := ["allocated", "mixed"]
const FAILED_STATES := ["failed", "dependency_failed", "timeout"]
const TONES := {"title": Color("c8beff"), "dim": Color("8c96be"), "text": Color("e6e6f5"), "good": Color("5ff2a0"), "warn": Color("ffa03c"), "bad": Color("ff5d5d"), "accent": Color("7fe7ff")}


static func segment(text: String, tone: String = "text") -> Dictionary:
	return {"text": text, "tone": tone}


static func row(label: String, segments: Array[Dictionary]) -> Dictionary:
	return {"label": label, "segments": segments}


## The title row: the title alone.
static func title_line() -> Array[Dictionary]:
	return [segment(TITLE, "title")]


## The ops row's segments: what the control server reports (ARMED Ns, HOLD, ALERT ×N); empty
## while none of them is on.
static func ops_segments(control: Dictionary) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	var armed := float(control.get("armed_for", 0.0))
	if armed > 0.0:
		parts.append(segment(" · ARMED %ds" % int(armed) if parts else "ARMED %ds" % int(armed), "bad"))
	if control.get("hold", false):
		parts.append(segment(" · HOLD" if parts else "HOLD", "bad"))
	var alerts := int(control.get("alerts", 0))
	if alerts > 0:
		parts.append(segment(" · ALERT ×%d" % alerts if parts else "ALERT ×%d" % alerts, "bad"))
	return parts


## Per-pool counts of a fleet: {pool: {up, busy, idle, drained, down}} in the band's pool order.
## The fleet row with no pool to count: the feed has not answered yet, or it answered with no node
## at all (the pools scaled to 0 when the gate's numbers say every target is 0).
static func empty_fleet_text(fleet: Fleet) -> String:
	if fleet == null or (fleet.received == 0.0 and fleet.polled_at == ""):
		return "waiting for feed"
	return "no nodes in the fleet" + (" (pools scaled to 0)" if scaled_to_zero(fleet) else "")


## Whether the Slurm gate's numbers are known and name no partition with a target above 0.
static func scaled_to_zero(fleet: Fleet) -> bool:
	var gate: Dictionary = fleet.topology.autoscale.get("slurm", {})
	var entries: Dictionary = gate.get("entries", {})
	if not gate.get("known", false) or entries.is_empty():
		return false
	for which in entries:
		var target: Variant = entries[which].get("target")
		if target != null and int(target) > 0:
			return false
	return true


static func pool_counts(fleet: Fleet) -> Dictionary:
	var pools := {}
	for group in fleet.groups():
		var pool := FleetMoons.pool_label(group["arch"])
		var counts: Dictionary = pools.get(pool, {"up": 0, "busy": 0, "idle": 0, "drained": 0, "down": 0})
		for host in group["hosts"]:
			if host.state == "down":
				counts["down"] += 1
				continue
			counts["up"] += 1
			if host.state in BUSY_STATES:
				counts["busy"] += 1
			elif host.state == "idle":
				counts["idle"] += 1
			elif host.state == "drain":
				counts["drained"] += 1
		pools[pool] = counts
	return pools


static func count_text(counts: Dictionary) -> String:
	var text := "%d up · %d busy · %d idle" % [counts["up"], counts["busy"], counts["idle"]]
	if counts["drained"] > 0:
		text += " · %d drained" % counts["drained"]
	if counts["down"] > 0:
		text += " · %d down" % counts["down"]
	return text


static func pool_text(pool: String, counts: Dictionary) -> String:
	return "%s %s" % [pool if pool else "?", count_text(counts)]


## The evaluations still running and the build counts of the newest one, as rows.
static func evaluation_rows(world: World) -> Array[Dictionary]:
	var active := world.evaluations.values().filter(func(evaluation: Bodies.Evaluation) -> bool: return not evaluation.finished)
	if active.is_empty():
		return [row("evals", [segment("none in flight", "dim")])]
	active.sort_custom(func(a: Bodies.Evaluation, b: Bodies.Evaluation) -> bool: return a.born > b.born)
	var newest: Bodies.Evaluation = active[0]
	var counts: Dictionary = newest.state_counts
	var failed := 0
	for state in FAILED_STATES:
		failed += int(counts.get(state, 0))
	var builds: Array[Dictionary] = [segment("%d building · %d queued" % [int(counts.get("building", 0)), int(counts.get("queued", 0)) + int(counts.get("created", 0)) + int(counts.get("waiting", 0))])]
	if failed > 0:
		builds.append(segment(" · %d failed" % failed, "bad"))
	return [row("evals", [segment("%d in flight" % active.size())]), row("builds", builds)]


static func link_text(transmission: Transmission) -> Dictionary:
	if not transmission.connected:
		return segment("NO SIGNAL", "bad")
	if transmission.reconnecting > 0.0:
		return segment("RECONNECTING %ds" % int(transmission.reconnecting), "bad")
	if transmission.link_degraded:
		return segment("LINK BUSY", "warn")
	return segment("LINK OK", "good")


## The box's rows under the title: the ops row (while ARMED, a hold or an alert is on), the fleet per
## pool, the evaluations, what the control server adds (merge queue, worst disk), the link, the clock.
static func rows(clock: String, fleet: Fleet, world: World, transmission: Transmission, control: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var ops := ops_segments(control)
	if not ops.is_empty():
		result.append(row("ops", ops))
	var pools := pool_counts(fleet) if fleet else {}
	if pools.is_empty():
		result.append(row("fleet", [segment(empty_fleet_text(fleet), "dim")]))
	for pool in pools:
		result.append(row(pool if pool else "?", [segment(count_text(pools[pool]))]))
	if fleet and fleet.stale:
		result.append(row("feed", [segment(FleetHealth.marker(fleet), "warn")]))
	result.append_array(evaluation_rows(world))
	var depth := int(control.get("mq_depth", -1))
	if depth >= 0:
		var tip := str(control.get("main_tip", ""))
		result.append(row("mq", [segment("%d deep" % depth + (" · main %s" % tip.left(7) if tip else ""))]))
	var worst := str(control.get("disk_worst", ""))
	if worst:
		var pct := int(control.get("disk_pct", 0))
		result.append(row("disk", [segment("worst %s %d%%" % [worst, pct], "warn" if pct >= 75 else "text")]))
	result.append(row("link", [link_text(transmission)]))
	result.append(row("clock", [segment(clock, "dim")]))
	return result


## The keys the legend names.
const KEYS_HINT := "keys: c controls · l list · f tree · g log (tree) · b fleet · m moons · space pause · esc closes · q quit"
## What the legend says first while the tree view is on.
const FLAT_LEGEND := "tree view: every body in its row, f returns"


## The legend behind the box: what a dot and a moon mean, the substituters seen so far, the keys;
## in the tree view it says so first.
static func legend(world: World, flat: bool = false) -> String:
	var text := "%s · moon = fleet host (size cpus, lit building, phase allocated share, dark drained, cracked down, mote = running job)" % world.dot_label()
	if flat:
		text = FLAT_LEGEND + " · " + text
	var sources := world.substituters.legend_text()
	return (text + " · " + sources if sources else text) + " · " + KEYS_HINT


static func join(line: Array[Dictionary]) -> String:
	var text := ""
	for part in line:
		text += part["text"]
	return text


## The rows as one line of text (`label value   label value …`), for logs and tests.
static func status_line(rows_: Array[Dictionary]) -> String:
	var parts: Array[String] = []
	for entry in rows_:
		parts.append("%s %s" % [entry["label"], join(entry["segments"])])
	return SEPARATOR.join(parts)
