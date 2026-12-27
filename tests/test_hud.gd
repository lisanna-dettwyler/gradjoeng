# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_contact_line_lists_dect_only_when_given() -> void:
	equal(Hud.contact_line("1234"), "Matrix: @derdennisop:matrix.org   Dect: 1234")
	equal(Hud.contact_line(""), "Matrix: @derdennisop:matrix.org")


func test_quiet_text_counts_seconds_minutes_and_hours() -> void:
	equal(Hud.quiet_text(42.9), "42s")
	equal(Hud.quiet_text(185.0), "3m")
	equal(Hud.quiet_text(3600.0 * 2 + 65.0), "2h01m")


func test_fit_line_cuts_a_long_line_with_an_ellipsis_and_leaves_a_short_one() -> void:
	equal(Hud.fit_line("short", 10.0), "short")
	equal(Hud.fit_line("short", 0.0), "short", "no width, no cut")
	equal(Hud.fit_line("a long line of text", 10.0), "a long li…", "cut to the width, the ellipsis counted")
	equal(Hud.fit_line("a long line of text", 8.0), "a long…", "a cut at a space drops the space")
	var wide := func(text: String) -> float: return text.length() * 2.0
	equal(Hud.fit_line("a long line of text", 20.0, wide), "a long li…", "measured, not counted")
	equal(Hud.fit_line("abcdef", 1.0), "…")


func test_bottom_offsets_frame_the_minimum_size_at_the_bottom_edge() -> void:
	equal(Hud.bottom_offsets(Vector2(300.0, 80.0), -14.0, 20.0, false), {"top": -94.0, "bottom": -14.0, "left": 20.0, "right": 320.0}, "a left feed")
	equal(Hud.bottom_offsets(Vector2(120.0, 40.0), -50.0, -14.0, true), {"top": -90.0, "bottom": -50.0, "left": -134.0, "right": -14.0}, "a right feed hangs from its right edge")


func test_fit_rows_keeps_the_newest_rows_that_fit_and_always_one() -> void:
	equal(Hud.fit_rows(PackedFloat32Array([17.0, 17.0, 34.0, 17.0]), 60.0), 2, "17 + 17 fit, the 34 would not")
	equal(Hud.fit_rows(PackedFloat32Array([17.0, 17.0, 34.0, 17.0]), 85.0), 4)
	equal(Hud.fit_rows(PackedFloat32Array([17.0, 17.0, 17.0]), 38.0, 4.0), 2, "the separation counts between rows")
	equal(Hud.fit_rows(PackedFloat32Array([50.0, 17.0]), 10.0), 1, "the newest row always shows")
	equal(Hud.fit_rows(PackedFloat32Array(), 100.0), 0)


## The suite runs no frame, so no label has a layout here: the room and the showing are pinned by
## themselves (the windowed smoke measures the feed with real lines).
func test_the_feed_room_ends_under_the_header_and_the_oldest_rows_hide_first() -> void:
	var hud := Hud.new(false, "")
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	var window: float = hud._window_height()
	var header_bottom: float = hud._header.position.y + hud._header.size.y if hud._header else Hud.HEADER_AT.y
	near(hud.feed_room(), window - Hud.FEED_MARGIN - header_bottom - Hud.FEED_TOP_GAP, 0.01, "no band: the window's bottom margin up to the gap under the header")
	hud._inset = 89.0
	near(hud.feed_room(), window - 89.0 - Hud.FEED_MARGIN - header_bottom - Hud.FEED_TOP_GAP, 0.01, "the band takes its height")
	near(hud.traffic_room(), window - 89.0 - 2.0 * Hud.FEED_MARGIN, 0.01, "the traffic feed may reach the window's top margin")
	var labels: Array[Label] = []
	for index in 14:
		labels.append(Label.new())
	Hud._show_rows(labels, 3)
	equal(labels.filter(func(label: Label) -> bool: return label.visible).size(), 3)
	check(labels[0].visible and labels[2].visible and not labels[3].visible and not labels[13].visible, "the newest three show, the older ones hide")
	Hud._show_rows(labels, labels.size())
	equal(labels.filter(func(label: Label) -> bool: return label.visible).size(), labels.size(), "every line back")
	for label in labels:
		label.free()
	hud.free()


## The feed's rect follows the panels and its own lines alone: a height it grew to while its lines
## wrapped beside an open panel is not kept when the panel closes, so the bottom line stays on the
## bottom edge through any sequence of opens and closes.
func test_the_feed_sits_on_its_bottom_edge_however_the_panels_came_and_went() -> void:
	var hud := Hud.new(false, "")
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	var feed: VBoxContainer = hud._feed
	var traffic: VBoxContainer = hud._traffic
	var first := {}
	for step in [[0.0, 0.0, 1], [300.0, 0.0, 3], [0.0, 0.0, 1], [0.0, 574.0, 4], [300.0, 574.0, 6], [0.0, 0.0, 1], [0.0, 574.0, 2], [0.0, 0.0, 1]]:
		hud._left_inset = step[0]
		hud._right_inset = step[1]
		for label in hud._headlines:
			label.text = "\n".join(PackedStringArray(Array(range(step[2])).map(func(_i: int) -> String: return "a wrapped row")))
		hud.place_feeds()
		var minimum := feed.get_combined_minimum_size()
		near(feed.offset_bottom, -Hud.FEED_MARGIN, 0.01, "the bottom edge sits on the margin (%s)" % [step])
		near(feed.offset_top, feed.offset_bottom - minimum.y, 0.01, "the top edge is its own minimum height above (%s)" % [step])
		near(feed.offset_left, Hud.FEED_MARGIN + step[0], 0.01, "the left edge follows the list (%s)" % [step])
		near(feed.size.y, minimum.y, 0.01, "no height carries over (%s)" % [step])
		near(traffic.offset_right, -Hud.FEED_MARGIN - step[1], 0.01, "the traffic feed hangs from the controls panel's edge (%s)" % [step])
		if first.is_empty():
			first = {"top": feed.offset_top, "bottom": feed.offset_bottom, "left": feed.offset_left}
	equal({"top": feed.offset_top, "bottom": feed.offset_bottom, "left": feed.offset_left}, first, "back to where it started once everything is closed again")
	hud.free()


func test_the_hidden_fleet_band_leaves_a_b_tab_at_the_bottom_centre() -> void:
	var hud := Hud.new(false, "")
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	equal(hud.fleet_tab_shown(), false, "no band, no tab")
	hud._place_fleet_tab()
	equal(hud._fleet_tab.visible, false)
	var panel := FleetPanel.new(5.0)
	panel.visible = false
	hud.attach_fleet(panel)
	equal(hud.fleet_tab_shown(), true, "the hidden band leaves its tab")
	hud._place_fleet_tab()
	equal([hud._fleet_tab.visible, hud._fleet_tab.text], [true, "▸ b fleet"], "the tab names the key")
	var width := hud.get_viewport().get_visible_rect().size.x if hud.get_viewport() else 1152.0
	near(hud._fleet_tab.offset_left, (width - Hud.FLEET_TAB_SIZE.x) / 2.0, 0.01, "centred")
	near(hud._fleet_tab.offset_bottom, -Hud.FEED_MARGIN, 0.01, "on the bottom margin")
	var asked := [0]
	hud.fleet_requested.connect(func() -> void: asked[0] += 1)
	hud._fleet_tab.pressed.emit()
	equal(asked[0], 1, "a click asks for the band")
	panel.visible = true
	hud._place_fleet_tab()
	equal([hud.fleet_tab_shown(), hud._fleet_tab.visible], [false, false], "the band back, the tab gone")
	hud.free()
