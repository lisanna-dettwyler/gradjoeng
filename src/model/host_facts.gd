# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name HostFacts
extends RefCounted
## What the controls panel draws for a slurm node (HostCard): the host's state, cpus, jobs and disk,
## its partition's hosts by state (the host's own place among them), the worker that dispatches into
## the partition, and the partition gate's numbers. Numbers, not lines: the card draws them.


## {} when the fleet does not know the host.
static func of(world: World, fleet: Fleet, moons: FleetMoons, name: String) -> Dictionary:
	if fleet == null:
		return {}
	var host: Fleet.Host = null
	for candidate in fleet.hosts:
		if candidate.name == name:
			host = candidate
			break
	if host == null:
		return {}
	var moon: FleetMoons.Moon = moons.moons.get(name) if moons else null
	var partition: String = host.partition if host.partition else (moon.pool if moon else FleetMoons.pool_label(host.arch))
	var pool: Array[String] = []
	var own := -1
	for candidate in fleet.hosts:
		var its: String = candidate.partition if candidate.partition else (FleetMoons.pool_label(candidate.arch))
		if its != partition:
			continue
		if candidate.name == name:
			own = pool.size()
		pool.append(candidate.state)
	var dispatcher := ""
	if world and fleet.topology.known():
		var parent: String = fleet.topology.parents(world).get(partition, "")
		if parent and world.workers.has(parent):
			dispatcher = world.worker_label(world.workers[parent])
	var gate := fleet.topology.numbers("slurm", partition)
	var gate_status := fleet.topology.status("slurm") if fleet.topology.autoscale.has("slurm") else ""
	return {"name": name, "state": host.state, "partition": partition, "dispatcher": dispatcher,
		"cpus_alloc": host.cpus_alloc, "cpus_total": host.cpus_total, "jobs": host.job_ids.size(),
		"disk_pct": host.disk_pct, "pool": pool, "own": own, "gate": gate.duplicate(), "gate_status": gate_status,
		"activity": host.activity, "building": Array(host.building)}
