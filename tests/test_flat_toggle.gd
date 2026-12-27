# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const PATH := "user://test-flat-toggle.cfg"


func test_toggling_the_flat_view_keeps_the_camera_and_the_selection_and_is_remembered() -> void:
	Settings.forget(PATH)
	var main: Node3D = load("res://src/main.gd").new()
	main.settings_path = PATH
	main.rig = CameraRig.new()
	main.view = WorldView.new()
	main.rig.distance = 33.0
	main.rig.goal_distance = 31.0
	main.focus.toggle("worker", "w1")
	equal(main.flat, false)
	main._set_flat(true)
	equal(main.flat, true)
	equal(main.view.flat, true, "the view went flat")
	equal(main.flat_overlay.visible, true, "the labels overlay shows")
	equal([main.focus.kind, main.focus.id], ["worker", "w1"], "the selection is untouched")
	equal([main.rig.distance, main.rig.goal_distance], [33.0, 31.0], "the camera is untouched")
	equal(Settings.load_flat(false, PATH), true, "remembered")
	main._set_flat(false)
	equal([main.flat, main.view.flat, main.flat_overlay.visible], [false, false, false])
	equal([main.focus.kind, main.focus.id], ["worker", "w1"], "the selection is still untouched")
	equal(Settings.load_flat(true, PATH), false, "remembered off")
	main._set_flat(true, false)
	equal(Settings.load_flat(true, PATH), false, "the start-up call does not write the settings")
	Settings.forget(PATH)
	main.view.free()
	main.rig.free()
	main.flat_overlay.free()
	main.free()
