# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name JobFacts
extends RefCounted
## A slurm job on a node (a row of the control server's job list) for its row and its card: the
## job's short name, the fleet feed's word on what it builds now or does otherwise, and the build of
## the view it builds, when the names meet. Pure: of() joins, row_text() and card() draw.

## Names a row or a card shows before counting the rest.
const NAMES := 3


static func of(row: Dictionary, job: Fleet.Job = null) -> Dictionary:
	var name := str(row.get("name", ""))
	var data := {"id": str(row.get("id", "")), "name": name, "short": Fleet.short_name(name), "state": str(row.get("state", "")),
		"elapsed": str(row.get("elapsed", "")), "node": str(row.get("node", "")), "partition": str(row.get("partition", "")),
		"user": str(row.get("user", "")), "building": [], "building_more": 0, "building_kind": "", "activity": "", "log_bytes": 0}
	if job:
		data["building"] = Array(job.building)
		data["building_more"] = job.building_more
		data["building_kind"] = job.building_kind
		data["activity"] = job.activity
		data["log_bytes"] = job.log_bytes
		if data["partition"] == "":
			data["partition"] = job.partition
	return data


## The names shown and the count of the rest.
static func _named(data: Dictionary) -> Array:
	var building: Array = data.get("building", [])
	var shown: Array = building.slice(0, NAMES)
	return [shown, building.size() - shown.size() + int(data.get("building_more", 0))]


## The row's lines under the button: the whole name, then what the job builds now (or built last)
## or does, when the feed knows.
static func row_text(data: Dictionary) -> String:
	var lines := PackedStringArray([str(data.get("name", ""))])
	var named := _named(data)
	if not named[0].is_empty():
		var word := "built last" if data.get("building_kind", "") == "recent" else "building"
		lines.append("%s %s%s" % [word, " · ".join(named[0]), " +%d" % named[1] if named[1] > 0 else ""])
	elif data.get("activity", ""):
		lines.append(str(data["activity"]))
	return "\n".join(lines)


## The build of the view the job builds now: the first live building name that names a build the
## view knows, as its tree key "<evaluation>/<build>"; "" when none does.
static func build_of(world: World, data: Dictionary) -> String:
	if world == null or data.get("building_kind", "") == "recent":
		return ""
	for name in data.get("building", []):
		var wanted := str(name).trim_suffix(".drv")
		for evaluation in world.evaluations.values():
			for build in evaluation.builds.values():
				var label := str(world.names.get(build.id, ""))
				if label and label.trim_suffix(".drv") == wanted:
					return "%s/%s" % [evaluation.id, build.id]
	return ""


static func state_color(state: String) -> Color:
	match state:
		"running":
			return Palette.fleet("allocated")
		"pending":
			return Palette.state("queued")
		"completing":
			return Palette.state("completed")
	return ControlsPanel.DIM


## The card: the caption (the short name in the state's colour; the id, state and elapsed time;
## SELECTED while the server holds it), then the state as a dot, where it runs as a dot, the user,
## what it builds as badges with the count of the rest, its activity as a dot, its log's size; the
## whole name in the tooltip.
static func card(data: Dictionary, selected: bool = false) -> Dictionary:
	if data.is_empty():
		return {}
	var state := str(data.get("state", ""))
	var color := state_color(state)
	var caption := {"name": str(data.get("short", "")), "color": color, "text": "job %s · %s · %s" % [data.get("id", ""), state, data.get("elapsed", "")], "badge": "SELECTED" if selected else ""}
	var rows: Array[Dictionary] = []
	rows.append(CardRows.dot("state", color, state))
	var where := str(data.get("node", "")) if data.get("node", "") else "no node yet"
	if data.get("partition", ""):
		where += " · %s" % data["partition"]
	rows.append(CardRows.dot("where", Palette.kind("moon"), where))
	if data.get("user", ""):
		rows.append(CardRows.dot("user", ControlsPanel.DIM, str(data["user"])))
	var named := _named(data)
	if not named[0].is_empty():
		var names: Array[String] = []
		for name in named[0]:
			names.append(BeaconFacts.clip(str(name)))
		if named[1] > 0:
			names.append("+%d" % named[1])
		rows.append(CardRows.badges("built" if data.get("building_kind", "") == "recent" else "builds", names, Palette.state("building")))
	if data.get("activity", ""):
		rows.append(CardRows.dot("doing", Palette.state("fetching"), str(data["activity"])))
	var log_bytes := int(data.get("log_bytes", 0))
	if log_bytes > 0:
		rows.append(CardRows.dot("log", ControlsPanel.DIM, String.humanize_size(log_bytes)))
	return {"caption": caption, "rows": rows, "tooltip": str(data.get("name", ""))}
