# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func feed(count: int) -> PebbleEvents:
	var script: GDScript = load("res://tests/test_pebble_events.gd")
	var rows := []
	for index in count:
		rows.append(script.row(index + 1, "line %d" % (index + 1), "retry" if index % 2 else "info", [{"kind": "moon", "id": "arm-0"}]))
	var events := PebbleEvents.new()
	events.ingest(script.answer(rows, count))
	return events


func test_rows_show_the_newest_last_and_light_while_their_effect_plays() -> void:
	var panel := EventsPanel.new()
	var events := feed(30)
	var effects := BodyEffects.new()
	effects.play("retry", "moon", "arm-0", 100.0, 30)
	panel.visible = true
	panel.refresh(events, effects)
	var texts := panel.row_texts()
	equal(texts.size(), EventsPanel.ROWS)
	check(texts[0].ends_with("line 20") and texts[-1].ends_with("line 30"), "the newest last: %s" % texts[-1])
	equal(panel.lit_rows(), PackedStringArray(["12-27 1:05AM [watch] line 30"]), "the line whose effect plays is lit")
	equal(panel.status_label.text, EventsPanel.HINT)
	effects.tick(200.0)
	panel.refresh(events, effects)
	equal(panel.lit_rows(), PackedStringArray(), "and goes out with it")
	check(panel.key(KEY_UP, 30) and panel.scroll == 1)
	panel.refresh(events, effects)
	check(panel.row_texts()[-1].ends_with("line 29"))
	equal(panel.status_label.text, "1 lines back · end returns to the live tail")
	check(panel.key(KEY_PAGEUP, 30) and panel.scroll == 12)
	check(panel.key(KEY_HOME, 30) and panel.scroll == 19, "the oldest window")
	panel.refresh(events, effects)
	check(panel.row_texts()[0].ends_with("line 1"))
	check(panel.key(KEY_END, 30) and panel.scroll == 0)
	check(panel.key(KEY_DOWN, 30) and panel.scroll == 0, "never past the live tail")
	check(not panel.key(KEY_Z, 30), "other keys pass")
	panel.refresh(events, effects, 7.0)
	equal(panel.status_label.text, "event feed unreachable for 7 s")
	panel.refresh(events, effects, 0.0, false)
	equal(panel.status_label.text, "no event feed: start with --url (or --events-url)")
	panel.ticker.free()
	panel.free()


func test_the_ticker_carries_the_latest_line_while_the_panel_is_closed() -> void:
	var panel := EventsPanel.new()
	panel.visible = false
	var events := PebbleEvents.new()
	var effects := BodyEffects.new()
	panel.refresh(events, effects)
	check(not panel.ticker.visible, "nothing yet")
	events = feed(3)
	panel.refresh(events, effects)
	equal([panel.ticker.visible, panel.ticker.text], [true, "12-27 1:05AM [watch] line 3"])
	var opened := []
	panel.toggled.connect(func(open: bool) -> void: opened.append(open))
	panel.toggle()
	panel.refresh(events, effects)
	equal([panel.visible, opened, panel.ticker.visible], [true, [true], false], "open: the panel, not the ticker")
	equal(panel.row_texts().size(), 3)
	panel.toggle()
	equal([panel.visible, opened], [false, [true, false]])
	equal(EventsPanel.window(5, 0), [0, 5])
	equal(EventsPanel.window(30, 0), [19, 30])
	equal(EventsPanel.window(30, 25), [0, 5])
	panel.ticker.free()
	panel.free()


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
