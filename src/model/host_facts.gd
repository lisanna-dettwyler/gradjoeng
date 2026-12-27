# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name HostFacts
extends RefCounted
## What the controls panel draws for a slurm node (a FactCard): the host's state, cpus, jobs and
## disk, its partition's hosts by state (the host's own place among them), the worker that
## dispatches into the partition, and the partition gate's numbers. Numbers first (`of`), then the
## card (`card`): the caption and its rows.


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
	return {"id": name, "name": name, "state": host.state, "partition": partition, "dispatcher": dispatcher,
		"cpus_alloc": host.cpus_alloc, "cpus_total": host.cpus_total, "jobs": host.job_ids.size(),
		"disk_pct": host.disk_pct, "pool": pool, "own": own, "gate": gate.duplicate(), "gate_status": gate_status,
		"activity": host.activity, "building": Array(host.building)}


## The card: a caption (the name in the state's colour, the state, the partition, the dispatcher,
## SELECTED while the server holds the node), then the cpu bar, a pip per job, the disk bar when
## known, the partition's hosts as tiles with this one outlined, the gate's rows, the gate's
## trouble, and the newest inspect as a dot (its lines in the tooltip).
static func card(data: Dictionary, inspection: Dictionary = {}, selected: bool = false) -> Dictionary:
	if data.is_empty():
		return {}
	var state := str(data.get("state", "other"))
	var text := "%s · %s" % [state, str(data.get("partition", ""))]
	if data.get("dispatcher", ""):
		text += " · via %s" % data["dispatcher"]
	var caption := {"name": str(data.get("name", "")), "color": Palette.fleet(state), "text": text, "badge": "SELECTED" if selected else ""}
	var rows: Array[Dictionary] = []
	var total := int(data.get("cpus_total", 0))
	var used := int(data.get("cpus_alloc", 0))
	rows.append(CardRows.bar("cpu", float(used) / maxi(total, 1), Palette.cpu(100.0 * used / maxi(total, 1)), "%d/%d" % [used, total]))
	var jobs := int(data.get("jobs", 0))
	rows.append(CardRows.pips("jobs", jobs, Palette.fleet("allocated"), str(jobs)))
	var disk := int(data.get("disk_pct", -1))
	if disk >= 0:
		rows.append(CardRows.bar("disk", disk / 100.0, Header.TONES["warn"] if disk >= 75 else Palette.fleet("idle"), "%d%%" % disk))
	rows.append(pool_row(data.get("pool", []), int(data.get("own", -1))))
	rows.append_array(CardRows.slurm_gate(data.get("gate", {})))
	var trouble := str(data.get("gate_status", ""))
	if trouble:
		rows.append(CardRows.dot("gate", Header.TONES["warn"], trouble))
	var tooltip := ""
	if not inspection.is_empty():
		var ok: bool = inspection.get("ok", false)
		var lines: Array = Array(inspection.get("lines", []))
		var summary := str(inspection.get("summary", "")) if inspection.get("summary", "") else (str(lines[0]) if lines.size() > 0 else "")
		var at := str(inspection.get("at", ""))
		rows.append(CardRows.dot("pod", Header.TONES["good"] if ok else Header.TONES["bad"], "%s · %s" % [at, summary] if summary else at))
		tooltip = "\n".join(PackedStringArray(lines))
	return {"caption": caption, "rows": rows, "tooltip": tooltip}


## A partition's hosts as tiles in their states' colours, the `own`-th outlined.
static func pool_row(pool: Array, own: int) -> Dictionary:
	var cells: Array[Dictionary] = []
	for index in pool.size():
		cells.append(CardRows.tile(Palette.fleet(str(pool[index])), true, index == own))
	return CardRows.tiles("pool", cells, "%d hosts" % pool.size())
