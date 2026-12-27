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


func test_bottom_offsets_frame_the_minimum_size_at_the_bottom_edge() -> void:
	equal(Hud.bottom_offsets(Vector2(300.0, 80.0), -14.0, 20.0, false), {"top": -94.0, "bottom": -14.0, "left": 20.0, "right": 320.0}, "a left feed")
	equal(Hud.bottom_offsets(Vector2(120.0, 40.0), -50.0, -14.0, true), {"top": -90.0, "bottom": -50.0, "left": -134.0, "right": -14.0}, "a right feed hangs from its right edge")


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
