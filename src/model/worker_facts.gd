# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name WorkerFacts
extends RefCounted
## What the controls panel draws for a Gradient worker (a FactCard): its link, cpu and network,
## the builds and exec guests on it, and its place in the fleet: the partition it dispatches into
## (its hosts, its gate's numbers) or the exec host it is (that gate's numbers). Numbers first
## (`of`), then the card (`card`).


## {} when the world does not know the worker.
static func of(world: World, fleet: Fleet, id: String) -> Dictionary:
	if world == null or not world.workers.has(id):
		return {}
	var worker: Bodies.Worker = world.workers[id]
	var role: Dictionary = fleet.topology.role_of(id, world) if fleet else {"role": "", "which": ""}
	var host := World.worker_host(id)
	var builds: Array[String] = []
	var build_tips: Array = []
	for evaluation in world.evaluations.values():
		for build in evaluation.builds.values():
			if build.electron.host == host and build.visible:
				builds.append(build.state)
				build_tips.append(PackedStringArray([str(world.names.get(build.id, "build %s" % build.id.left(8))), build.state, Celestials.evaluation_name(world, evaluation)]))
	var guests := 0
	var lit := 0
	var lit_tips: Array = []
	var warm_tips: Array = []
	for vm in world.vms.values():
		if vm.worker_id == id and not vm.fading:
			guests += 1
			lit += 1 if vm.lit else 0
			var program := ExecFacts.program_name(str(world.names.get(vm.job_id, ""))) if vm.job_id and world.names.has(vm.job_id) else ("exec job %s" % vm.job_id.trim_prefix("exec:").left(8) if vm.job_id else "no job")
			var tip := PackedStringArray(["guest %s" % vm.id.left(12), program, "live" if vm.lit else "warm"])
			if vm.lit:
				lit_tips.append(tip)
			else:
				warm_tips.append(tip)
	var pool: Array[String] = []
	var pool_tips: Array = []
	var busy_names := PackedStringArray()
	var idle_names := PackedStringArray()
	var gate := {}
	var gate_kind := ""
	match role["role"]:
		Topology.ROLE_DISPATCHER:
			gate_kind = "slurm"
			for candidate in fleet.hosts:
				var its: String = candidate.partition if candidate.partition else FleetMoons.pool_label(candidate.arch)
				if its == role["which"]:
					pool.append(candidate.state)
					pool_tips.append(HostFacts.host_tip(candidate))
					if candidate.state in ["allocated", "mixed"]:
						busy_names.append(candidate.name)
					else:
						idle_names.append(candidate.name)
		Topology.ROLE_EXEC_HOST:
			gate_kind = "exec"
	if gate_kind:
		gate = fleet.topology.numbers(gate_kind, role["which"]).duplicate()
	var gate_status := fleet.topology.status(gate_kind) if gate_kind and fleet.topology.autoscale.has(gate_kind) else ""
	var state := "offline" if not worker.connected else ("unstable" if worker.unstable else "connected")
	return {"id": id, "name": world.worker_label(worker), "state": state, "role": str(role["role"]), "which": str(role["which"]),
		"cpu": worker.cpu, "network": worker.network, "offline_seconds": worker.offline_seconds,
		"builds": builds, "guests": guests, "guests_lit": lit, "pool": pool, "gate": gate, "gate_kind": gate_kind, "gate_status": gate_status,
		"build_tips": build_tips, "guest_tips": lit_tips + warm_tips, "pool_tips": pool_tips, "slot_names": busy_names + idle_names}


static func state_color(state: String) -> Color:
	match state:
		"offline":
			return Header.TONES["bad"]
		"unstable":
			return Header.TONES["warn"]
	return Palette.kind("worker")


## The card: a caption (the name in the link's colour, the state, what it dispatches to or the exec
## host it is, SELECTED while the server holds it), then the link as a dot, the cpu and network
## bars while connected, a pip per build in its state's colour, a square per exec guest (lit ones
## bright), and the gate's rows: a dispatcher's partition hosts as tiles with the slurm gate's
## slots and queue; an exec host's state, its work, its evaluations in flight, its open attempts,
## HOLD / UNSATISFIABLE badges when set; the gate's trouble as a dot.
static func card(data: Dictionary, selected: bool = false) -> Dictionary:
	if data.is_empty():
		return {}
	var state := str(data.get("state", "connected"))
	var text := state
	match str(data.get("role", "")):
		Topology.ROLE_DISPATCHER:
			text += " · dispatches to %s" % data.get("which", "")
		Topology.ROLE_EXEC_HOST:
			text += " · exec host %s" % data.get("which", "")
	var caption := {"name": str(data.get("name", "")), "color": state_color(state), "text": text, "badge": "SELECTED" if selected else ""}
	var rows: Array[Dictionary] = []
	var link_text := state
	if state == "offline":
		link_text = "offline %d s" % int(data.get("offline_seconds", 0.0))
	elif state == "unstable":
		link_text = "unstable · cpu %d%%" % int(float(data.get("cpu", 0.0)))
	rows.append(CardRows.dot("link", state_color(state), link_text))
	var cpu: Variant = data.get("cpu")
	if (cpu is float or cpu is int) and state != "offline":
		rows.append(CardRows.bar("cpu", float(cpu) / 100.0, Palette.cpu(float(cpu)), "%d%%" % int(float(cpu)), PackedStringArray(["cpu %d%% busy" % int(float(cpu))])))
	var network: Variant = data.get("network")
	if (network is float or network is int) and state != "offline":
		rows.append(CardRows.bar("net", float(network) / 1000.0, Palette.kind("worker"), "%.0f Mb/s" % float(network), PackedStringArray(["network %.0f Mb/s" % float(network)])))
	var builds: Array = data.get("builds", [])
	var build_tips: Array = data.get("build_tips", [])
	var pips: Array[Dictionary] = []
	for index in builds.size():
		pips.append({"shape": "dot", "color": Palette.state(str(builds[index])), "tip": PackedStringArray(build_tips[index]) if index < build_tips.size() else PackedStringArray()})
	rows.append(CardRows.pips_of("builds", pips, str(builds.size())))
	var guests := int(data.get("guests", 0))
	var lit := int(data.get("guests_lit", 0))
	var guest_tips: Array = data.get("guest_tips", [])
	var squares: Array[Dictionary] = []
	for index in guests:
		squares.append({"shape": "square", "color": DetectionOverlay.ACCENT if index < lit else Palette.state("queued"), "tip": PackedStringArray(guest_tips[index]) if index < guest_tips.size() else PackedStringArray()})
	rows.append(CardRows.pips_of("exec", squares, "%d" % guests if lit == 0 else "%d · %d live" % [guests, lit]))
	var gate: Dictionary = data.get("gate", {})
	match str(data.get("gate_kind", "")):
		"slurm":
			rows.append(HostFacts.pool_row(data.get("pool", []), -1, data.get("pool_tips", [])))
			rows.append_array(CardRows.slurm_gate(gate, PackedStringArray(data.get("slot_names", []))))
		"exec":
			rows.append_array(exec_gate(gate))
	var trouble := str(data.get("gate_status", ""))
	if trouble:
		rows.append(CardRows.dot("gate", Header.TONES["warn"], trouble))
	return {"caption": caption, "rows": rows, "tooltip": ""}


## An exec-host gate's rows: the host's state with what the gate wants, its running and queued
## work as pips, the evaluations in flight, the open attempts, and the flags.
static func exec_gate(gate: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if gate.is_empty():
		return rows
	var host_state := str(gate.get("state", "")) if gate.get("state", "") else "unknown"
	var tone: Color = Header.TONES["good"] if host_state in ["running", "up", "on"] else (Header.TONES["dim"] if host_state in ["stopped", "off", "down"] else Header.TONES["warn"])
	var want: Variant = gate.get("want")
	rows.append(CardRows.dot("host", tone, host_state + (" · wants %s" % Topology.value_text("want", want) if want != null else "")))
	var running := CardRows.number(gate, "running")
	var queued := CardRows.number(gate, "queued")
	var work: Array[Dictionary] = []
	for index in running:
		work.append({"shape": "square", "color": Palette.fleet("allocated"), "tip": PackedStringArray(["running %d of %d" % [index + 1, running], "an exec job on this host"])})
	for index in queued:
		work.append({"shape": "square", "color": Palette.state("queued"), "tip": PackedStringArray(["queued %d of %d" % [index + 1, queued], "waits for a guest here"])})
	rows.append(CardRows.pips_of("work", work, "%d run · %d queued" % [running, queued]))
	var evals := CardRows.number(gate, "evals_in_flight")
	if evals > 0:
		rows.append(CardRows.pips("evals", evals, Palette.kind("evaluation"), str(evals)))
	var attempts := CardRows.number(gate, "open_attempts")
	if attempts > 0:
		rows.append(CardRows.pips("tries", attempts, Header.TONES["warn"], str(attempts)))
	var flags := CardRows.flags_of(gate)
	var unsatisfiable: Variant = gate.get("unsatisfiable")
	if unsatisfiable and not (unsatisfiable is bool and not unsatisfiable):
		flags.append("UNSATISFIABLE")
	if flags.size() > 0:
		rows.append(CardRows.badges("", flags, Header.TONES["warn"]))
	return rows
