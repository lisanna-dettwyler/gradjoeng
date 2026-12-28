# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name QueueBodies
extends RefCounted
## The merge queues as bodies of the world: one per GitHub-connected project's queue in the fleet
## feed (`merge_queues`, Fleet.Queue), always in the world whether or not a queued pull request's
## evaluation is in sight, so the queue can be hovered, clicked and followed like any other body,
## with its card and the AUTOVON controls on the panel. The bodies sit on an outer arc of the far
## half of the cache band, QUEUE_STEP beyond the binary caches' slots, spread evenly in label
## order; a body flashes when its queue's head or depth changes. Pure: the view draws the lanes.

## World units beyond the caches' arc.
const QUEUE_STEP := 9.0
## Seconds a flash takes to fade.
const FLASH_FADE := 2.5


class Body:
	var id: String
	var label: String
	var _orbit := Vector3.ZERO
	var position: Vector3:
		get:
			return TreeLayout.at("queue", id, _orbit)
		set(value):
			_orbit = value
	var flash := 1.0
	var head := 0
	var count := 0
	var born: float

	func _init(p_id: String, p_label: String, time: float) -> void:
		id = p_id
		label = p_label
		born = time


var bodies := {}
var order: Array[String] = []


## The slot of the index-th of `count` queues: the caches' far-band slot pushed out by QUEUE_STEP.
static func slot(index: int, count: int) -> Vector3:
	var base := Bodies.band_slot(index, maxi(count, 1), true)
	return base + (base - Bodies.CACHE_BAND_CENTER).normalized() * QUEUE_STEP


## The feed's queues: a body per queue (made on first sight, flashing), kept in label order; one
## whose queue left the feed leaves the world. A head or depth change flashes the body.
func place(queues: Array, time: float) -> void:
	var seen := {}
	for queue in queues:
		var id: String = queue.repo
		if id == "":
			continue
		var label: String = queue.label if queue.label else id
		var body: Body = bodies.get(id)
		if body == null:
			body = Body.new(id, label, time)
			bodies[id] = body
		var head := int(queue.entries[0].get("number", 0)) if not queue.entries.is_empty() else 0
		if head != body.head or queue.entries.size() != body.count:
			body.flash = 1.0
		body.head = head
		body.count = queue.entries.size()
		body.label = label
		seen[id] = true
	for id in bodies.keys():
		if not seen.has(id):
			bodies.erase(id)
	var ids: Array[String] = []
	for id in bodies:
		ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool: return bodies[a].label.naturalnocasecmp_to(bodies[b].label) < 0)
	order = ids
	for index in order.size():
		bodies[order[index]].position = slot(index, order.size())


func tick(delta: float) -> void:
	for body in bodies.values():
		body.flash = maxf(0.0, body.flash - delta / FLASH_FADE)


func ordered() -> Array:
	var result := []
	for id in order:
		result.append(bodies[id])
	return result


func has(id: String) -> bool:
	return bodies.has(id)


func position_of(id: String) -> Vector3:
	return bodies[id].position
