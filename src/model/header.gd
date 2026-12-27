# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Header
extends RefCounted
## The two header lines of the console, as segments [{text, tone}]: the title with its badges, and
## one status line with what an operator needs at a glance. Pure text, no nodes.

const TITLE := "pebble-dash 2"
const SEPARATOR := "   "
const BUSY_STATES := ["allocated", "mixed"]
const FAILED_STATES := ["failed", "dependency_failed", "timeout"]
const TONES := {"title": Color("c8beff"), "dim": Color("8c96be"), "text": Color("e6e6f5"), "good": Color("5ff2a0"), "warn": Color("ffa03c"), "bad": Color("ff5d5d"), "accent": Color("7fe7ff")}


static func segment(text: String, tone: String = "text") -> Dictionary:
	return {"text": text, "tone": tone}


## Title line: the console, the instance, then the badges (mode, ARMED, HOLD, ALERT) the control server reports.
static func title_line(instance: String, control: Dictionary) -> Array[Dictionary]:
	var line: Array[Dictionary] = [segment(TITLE, "title")]
	if instance:
		line.append(segment(" · " + instance, "dim"))
	var mode := str(control.get("mode", ""))
	if mode:
		line.append(segment(SEPARATOR + mode.to_upper(), "good" if mode == "dry-run" else "warn"))
	var armed := float(control.get("armed_for", 0.0))
	if armed > 0.0:
		line.append(segment(SEPARATOR + "ARMED %ds" % int(armed), "bad"))
	if control.get("hold", false):
		line.append(segment(SEPARATOR + "HOLD", "bad"))
	var alerts := int(control.get("alerts", 0))
	if alerts > 0:
		line.append(segment(SEPARATOR + "ALERT ×%d" % alerts, "bad"))
	return line


## Per-pool counts of a fleet: {pool: {up, busy, idle, drained, down}} in the band's pool order.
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


static func pool_text(pool: String, counts: Dictionary) -> String:
	var text := "%s %d up · %d busy · %d idle" % [pool if pool else "?", counts["up"], counts["busy"], counts["idle"]]
	if counts["drained"] > 0:
		text += " · %d drained" % counts["drained"]
	if counts["down"] > 0:
		text += " · %d down" % counts["down"]
	return text


## Evaluations still running and the build counts of the newest one.
static func evaluation_text(world: World) -> Array[Dictionary]:
	var active := world.evaluations.values().filter(func(evaluation: Bodies.Evaluation) -> bool: return not evaluation.finished)
	if active.is_empty():
		return [segment("no evaluation in flight", "dim")]
	active.sort_custom(func(a: Bodies.Evaluation, b: Bodies.Evaluation) -> bool: return a.born > b.born)
	var newest: Bodies.Evaluation = active[0]
	var counts: Dictionary = newest.state_counts
	var failed := 0
	for state in FAILED_STATES:
		failed += int(counts.get(state, 0))
	var line: Array[Dictionary] = [segment("evals %d in flight" % active.size())]
	var builds := "builds %d building · %d queued" % [int(counts.get("building", 0)), int(counts.get("queued", 0)) + int(counts.get("created", 0)) + int(counts.get("waiting", 0))]
	line.append(segment(SEPARATOR + builds, "text"))
	if failed > 0:
		line.append(segment(" · %d failed" % failed, "bad"))
	return line


static func link_text(transmission: Transmission) -> Dictionary:
	if not transmission.connected:
		return segment("NO SIGNAL", "bad")
	if transmission.reconnecting > 0.0:
		return segment("RECONNECTING %ds" % int(transmission.reconnecting), "bad")
	if transmission.link_degraded:
		return segment("LINK BUSY", "warn")
	return segment("LINK OK", "good")


## Status line: the clock, the pools, the evaluations, then what the control server adds (merge
## queue, worst disk) and the link.
static func status_line(clock: String, fleet: Fleet, world: World, transmission: Transmission, control: Dictionary) -> Array[Dictionary]:
	var line: Array[Dictionary] = [segment(clock, "dim")]
	var pools := pool_counts(fleet) if fleet else {}
	if pools.is_empty():
		line.append(segment(SEPARATOR + "fleet: waiting for feed", "dim"))
	for pool in pools:
		line.append(segment(SEPARATOR + pool_text(pool, pools[pool]), "text"))
	line.append(segment(SEPARATOR, "dim"))
	line.append_array(evaluation_text(world))
	var depth := int(control.get("mq_depth", -1))
	if depth >= 0:
		var tip := str(control.get("main_tip", ""))
		line.append(segment(SEPARATOR + "mq %d deep" % depth + (" · main %s" % tip.left(7) if tip else ""), "text"))
	var worst := str(control.get("disk_worst", ""))
	if worst:
		var pct := int(control.get("disk_pct", 0))
		line.append(segment(SEPARATOR + "disk worst %s %d%%" % [worst, pct], "warn" if pct >= 75 else "text"))
	var link := link_text(transmission)
	link["text"] = SEPARATOR + link["text"]
	line.append(link)
	return line


## The legend behind the status line: what a dot and a moon mean.
static func legend(world: World) -> String:
	return "%s · moon = fleet host (size cpus, lit building, phase allocated share, dark drained, cracked down, mote = running job)" % world.dot_label()


static func join(line: Array[Dictionary]) -> String:
	var text := ""
	for part in line:
		text += part["text"]
	return text
