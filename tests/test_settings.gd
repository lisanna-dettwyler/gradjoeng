# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const PATH := "user://test-settings.cfg"


func test_the_flat_view_is_remembered_across_runs() -> void:
	Settings.forget(PATH)
	equal(Settings.load_flat(false, PATH), false, "nothing saved: the default")
	equal(Settings.load_flat(true, PATH), true, "nothing saved: the default")
	check(Settings.save_flat(true, PATH), "saved")
	equal(Settings.load_flat(false, PATH), true, "remembered on")
	check(Settings.save_flat(false, PATH), "saved again")
	equal(Settings.load_flat(true, PATH), false, "remembered off")
	Settings.forget(PATH)
	equal(Settings.load_flat(true, PATH), true, "forgotten")
