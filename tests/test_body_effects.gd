# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_every_class_has_an_effect_and_a_play_runs_its_course() -> void:
	for cls in OperatorEvents.CLASSES:
		check(BodyEffects.TABLE.has(cls), "a row for %s" % cls)
		var style: Dictionary = BodyEffects.TABLE[cls]
		check(style["seconds"] > 0.0 and style["effect"] != "" and style["color"] is Color, cls)
	var effects := BodyEffects.new()
	var played := effects.play("drain", "moon", "arm-0", 100.0, 7)
	equal([played.effect, played.cls, played.seconds, played.seq], ["dim_shrink", "drain", 4.0, 7])
	near(played.progress(102.0), 0.5)
	equal(effects.on("moon", "arm-0"), played)
	check(effects.line_playing(7) and not effects.line_playing(8))
	effects.play("ok", "moon", "arm-0", 101.0, 8)
	equal([effects.playing.size(), effects.on("moon", "arm-0").effect], [1, "pulse"], "a new effect on the same body replaces the old")
	effects.play("nonsense", "sun", "", 101.0)
	equal(effects.on("sun", "").effect, "ping", "an unknown class pings")
	effects.tick(102.9)
	equal(effects.playing.size(), 2)
	effects.tick(104.0)
	equal([effects.playing.size(), effects.on("moon", "arm-0") != null], [0, false], "both ran out")
	for index in BodyEffects.MAX_PLAYING + 5:
		effects.play("info", "build", "e1/b%d" % index, 110.0)
	equal(effects.playing.size(), BodyEffects.MAX_PLAYING, "the oldest give way")


## An event that names a body plays its class's effect on that body of the view.
func test_an_event_with_a_ref_plays_on_that_body() -> void:
	var script: GDScript = load("res://tests/test_celestials.gd")
	var world: World = script.world_with_bodies()
	var moons: FleetMoons = script.moons_with_hosts()
	var events := OperatorEvents.new()
	var effects := BodyEffects.new()
	var events_script: GDScript = load("res://tests/test_operator_events.gd")
	var fresh := events.ingest(events_script.answer([
		events_script.row(1, "drained arm-0 for the night", "drain", [{"kind": "moon", "id": "arm-0"}]),
		events_script.row(2, "evaluation e1 failed, build b1 retried", "fail", [{"kind": "evaluation", "id": "e1"}, {"kind": "build", "id": "b1"}, {"kind": "moon", "id": "arm-9"}]),
	], 2))
	for event in fresh:
		for ref in event.refs:
			var body := OperatorEvents.resolve(ref, world, moons)
			if not body.is_empty():
				effects.play(event.cls, body["kind"], body["id"], 100.0, event.seq)
	equal(effects.on("moon", "arm-0").effect, "dim_shrink", "the drain dims the moon")
	equal(effects.on("evaluation", "e1").effect, "flash_shake", "the failure shakes the evaluation")
	equal(effects.on("build", "e1/b1").effect, "flash_shake", "and its build")
	equal(effects.on("moon", "arm-9"), null, "a host the fleet does not have plays nothing")
	equal(effects.playing.size(), 3)
	check(effects.line_playing(1) and effects.line_playing(2))


func test_the_overlay_draws_only_what_it_can_place() -> void:
	var overlay := EffectsOverlay.new()
	var effects := BodyEffects.new()
	effects.play("ok", "moon", "arm-0", 100.0)
	effects.play("fail", "evaluation", "gone", 100.0)
	var locate := func(kind: String, id: String) -> Dictionary:
		return {"center": Vector2(10, 20), "radius": 3.0} if kind == "moon" and id == "arm-0" else {}
	overlay.show_effects(effects, locate, 101.0)
	equal(overlay.shapes.size(), 1, "a body that is not on screen draws nothing")
	equal([overlay.shapes[0]["effect"], overlay.shapes[0]["center"], overlay.shapes[0]["radius"]], ["pulse", Vector2(10, 20), 6.0])
	near(overlay.shapes[0]["progress"], 0.4)
	equal(EventsPoll.url_for("http://127.0.0.1:3301/events", 12, 8.0), "http://127.0.0.1:3301/events?since=12&wait=8")
	equal(EventsPoll.url_for("http://h/events?x=1", 0, 8.0), "http://h/events?x=1&since=0&wait=8")
	overlay.free()
