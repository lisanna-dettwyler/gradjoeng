# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Focus
extends RefCounted
## What the camera is locked on: a body picked by a click (the server, an evaluation, a build, a
## worker, a cache, a fleet moon), or the central body (the overview) when nothing is picked. The
## centre eases toward the body and keeps following it while it orbits; a second click on the same
## body or a release eases back to the centre; a body that leaves hands the lock to its parent (a
## build's evaluation) or the central body, easing from where it was. The camera is never on empty
## space. Pure.

## Seconds for the centre to close most of the gap to the body.
const SETTLE := 0.45
## Pixels past a body's screen radius that still count as a click on it.
const REACH := 6.0

var kind := ""
var id := ""
var anchor := Vector3.ZERO
var centre := Vector3.ZERO


## Whether a picked body is followed (false = the central body).
func active() -> bool:
	return kind != ""


func is_on(p_kind: String, p_id: String) -> bool:
	return kind == p_kind and id == p_id


## Focus the body, or release it when it is the one focused already; true while focused after.
func toggle(p_kind: String, p_id: String) -> bool:
	if is_on(p_kind, p_id):
		release()
		return false
	kind = p_kind
	id = p_id
	return true


func release() -> void:
	kind = ""
	id = ""


## Hands the lock to another body (the central one for kind ""); the centre keeps easing from where
## it is, so the camera glides over instead of jumping.
func fall_back(p_kind: String, p_id: String) -> void:
	kind = p_kind
	id = p_id


## The body the lock falls back to when a followed body leaves the world: a build's evaluation,
## else the central body ([kind, id], kind "" for the centre).
static func parent_of(p_kind: String, p_id: String) -> PackedStringArray:
	if p_kind == "build" and "/" in p_id:
		return PackedStringArray(["evaluation", p_id.get_slice("/", 0)])
	if p_kind == "ship" and "#" in p_id:
		return PackedStringArray(["queue", QueueBodies.repo_of(p_id)])
	return PackedStringArray(["", ""])


## Eases the centre toward the body's position now (the central body's origin when nothing is picked).
func update(delta: float, body_at: Vector3) -> void:
	if active():
		anchor = body_at
	var goal := anchor if active() else Vector3.ZERO
	centre = centre.lerp(goal, 1.0 - exp(-delta / SETTLE))


## The spot ({kind, id, center, radius} in screen pixels) under the point: among the bodies within
## reach, a clearly smaller one (a build over the server it orbits) beats a larger whatever the
## distance; bodies alike in size (ships in a line) go to the nearer centre; {} when none.
static func nearest(spots: Array[Dictionary], point: Vector2) -> Dictionary:
	var best := {}
	var best_distance := INF
	for spot in spots:
		var distance := point.distance_to(spot["center"])
		if distance > spot["radius"] + REACH:
			continue
		if best.is_empty() or _wins(spot, distance, best, best_distance):
			best = spot
			best_distance = distance
	return best


## Radii within this ratio of each other count as alike.
const ALIKE := 0.75


static func _wins(spot: Dictionary, distance: float, best: Dictionary, best_distance: float) -> bool:
	if spot["radius"] < best["radius"] * ALIKE:
		return true
	if best["radius"] < spot["radius"] * ALIKE:
		return false
	return distance < best_distance
