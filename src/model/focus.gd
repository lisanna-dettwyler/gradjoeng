# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Focus
extends RefCounted
## What the camera follows: a body picked by a click (the server, an evaluation, a build, a worker,
## a cache, a fleet moon), or nothing (the overview). The centre eases toward the body and keeps
## following it while it orbits; a second click on the same body or a release eases back. Pure.

## Seconds for the centre to close most of the gap to the body.
const SETTLE := 0.45
## Pixels past a body's screen radius that still count as a click on it.
const REACH := 6.0

var kind := ""
var id := ""
var anchor := Vector3.ZERO
var centre := Vector3.ZERO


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


## Eases the centre toward the body's position now (the overview's origin when nothing is focused).
func update(delta: float, body_at: Vector3) -> void:
	if active():
		anchor = body_at
	var goal := anchor if active() else Vector3.ZERO
	centre = centre.lerp(goal, 1.0 - exp(-delta / SETTLE))


## The spot ({kind, id, center, radius} in screen pixels) under the point: among the bodies within
## reach, the smallest one (a build over the server it orbits), then the nearest; {} when none.
static func nearest(spots: Array[Dictionary], point: Vector2) -> Dictionary:
	var best := {}
	var best_distance := INF
	for spot in spots:
		var distance := point.distance_to(spot["center"])
		if distance > spot["radius"] + REACH:
			continue
		if best.is_empty() or spot["radius"] < best["radius"] or (spot["radius"] == best["radius"] and distance < best_distance):
			best = spot
			best_distance = distance
	return best
