# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CacheFacts
extends RefCounted
## A binary cache of the instance (a satellite) by the numbers for its card: the builds stored
## here this session and in the feed's window, the substitutions served from here (the sources
## folded into this body), the evaluations uploading here, its activity. Pure: of() gathers,
## card() draws.

const LIT := 0.3


static func of(world: World, fleet: Fleet, id: String) -> Dictionary:
	if world == null or not world.caches.has(id):
		return {}
	var cache: Bodies.Cache = world.caches[id]
	var name := world.cache_label(cache)
	var inbound := 0
	var uploads := 0
	for evaluation in world.evaluations.values():
		if evaluation.uploads.has(id):
			uploads += 1
		for build in evaluation.builds.values():
			if build.stored and build.bound == id:
				inbound += 1
	var window := 0
	if fleet:
		for row in fleet.cached:
			if row.cache.nocasecmp_to(name) == 0:
				window += 1
	var sources: Array[Dictionary] = []
	for entry in world.substituters.folded_into(id):
		sources.append({"display": entry.display, "kind": entry.kind, "count": entry.count, "total": entry.total, "recent": Array(entry.recent)})
	return {"id": id, "name": name, "landed": cache.landed, "inbound": inbound, "window": window,
		"fetched": world.substituters.folded_count(id), "sources": sources, "uploads": uploads, "lit": cache.flash > LIT}


## The card: the caption (the cache's name in the cache colour, what it stored and served), then
## its activity as a dot, a pip per build stored here this session (the ones still flying in
## counted on), a pip per build the feed's window says is stored here, a pip per substitution
## served from here, a pip per evaluation uploading here; the names fetched from here in the
## tooltip.
static func card(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {}
	var landed := int(data.get("landed", 0))
	var inbound := int(data.get("inbound", 0))
	var fetched := int(data.get("fetched", 0))
	var caption := {"name": str(data.get("name", "")), "color": Palette.kind("cache"), "text": "%d stored · %d fetched" % [landed, fetched], "badge": ""}
	var rows: Array[Dictionary] = []
	var lit := bool(data.get("lit", false))
	rows.append(CardRows.dot("state", Palette.STORE if lit else ControlsPanel.DIM, "active" if lit else "quiet"))
	rows.append(CardRows.pips("stored", landed + inbound, Palette.STORE, str(landed) if inbound == 0 else "%d +%d" % [landed, inbound]))
	var window := int(data.get("window", 0))
	rows.append(CardRows.pips("feed", window, Palette.muted(Palette.STORE), str(window)))
	rows.append(CardRows.pips("fetched", fetched, Palette.state("substituted"), str(fetched)))
	var uploads := int(data.get("uploads", 0))
	rows.append(CardRows.pips("uploads", uploads, Palette.kind("evaluation"), str(uploads)))
	var tooltip := PackedStringArray()
	for source in data.get("sources", []):
		var entry := Substituters.Entry.new()
		entry.display = str(source.get("display", ""))
		entry.kind = str(source.get("kind", ""))
		entry.count = int(source.get("count", 0))
		entry.total = int(source.get("total", 0))
		entry.recent = PackedStringArray(source.get("recent", []))
		for line in Substituters.tooltip(entry):
			tooltip.append(str(line["text"]))
	return {"caption": caption, "rows": rows, "tooltip": "\n".join(tooltip)}
