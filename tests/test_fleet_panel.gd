# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_height_grows_per_row() -> void:
	near(FleetPanel.height_for(0), FleetPanel.MARGIN.y * 2.0 + FleetPanel.HEADER)
	near(FleetPanel.height_for(2) - FleetPanel.height_for(1), FleetPanel.ROW_HEIGHT)


func test_tile_width_fills_then_clamps() -> void:
	near(FleetPanel.tile_width(1000.0, 4), FleetPanel.TILE.x)
	near(FleetPanel.tile_width(400.0, 10), (400.0 + FleetPanel.GAP) / 10 - FleetPanel.GAP)
	near(FleetPanel.tile_width(100.0, 50), FleetPanel.TILE_MIN_WIDTH)
	near(FleetPanel.tile_width(100.0, 0), FleetPanel.TILE.x)


func test_fit_text_keeps_short_and_trims_long() -> void:
	var font := Hud.monospace()
	equal(FleetPanel.fit_text("ab", font, 10, 1000.0), "ab")
	if font.get_string_size("abc", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x > 0.0:
		var trimmed := FleetPanel.fit_text("a-very-long-host-name-indeed", font, 10, 40.0)
		check(trimmed.ends_with("…") and trimmed.length() < 28, "trimmed: %s" % trimmed)


func test_panel_tracks_the_latest_fleet() -> void:
	var panel := FleetPanel.new(5.0)
	check(panel.stale(), "no feed yet is stale")
	equal(panel.age_text(), "waiting for feed")
	panel.show_fleet(Fleet.parse({"nodes": [{"name": "n1", "arch": "x86_64", "state": "idle"}]}))
	check(not panel.stale(), "fresh feed is not stale")
	equal(panel.fleet().hosts.size(), 1)
	near(panel.height(), FleetPanel.height_for(1))
	panel.free()
