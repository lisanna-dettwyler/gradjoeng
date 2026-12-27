# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_toggle_follows_a_body_and_a_second_click_releases_it() -> void:
	var focus := Focus.new()
	check(not focus.active())
	check(focus.toggle("evaluation", "e1"), "the first click follows")
	check(focus.is_on("evaluation", "e1"))
	check(focus.toggle("worker", "w1"), "another body switches the focus")
	equal(focus.kind, "worker")
	check(not focus.toggle("worker", "w1"), "the same body again releases")
	check(not focus.active())
	focus.toggle("sun", "")
	focus.release()
	equal([focus.kind, focus.id], ["", ""])


func test_centre_eases_to_the_body_and_keeps_following_it() -> void:
	var focus := Focus.new()
	focus.toggle("build", "e1/b1")
	focus.update(0.1, Vector3(10, 0, 0))
	check(focus.centre.x > 0.0 and focus.centre.x < 10.0, "part of the way after a short step")
	for i in 60:
		focus.update(0.1, Vector3(10, 0, 0))
	near(focus.centre.x, 10.0, 0.01)
	for i in 60:
		focus.update(0.1, Vector3(0, 0, 12))
	near(focus.centre.z, 12.0, 0.01, "the centre follows the body as it orbits")
	focus.release()
	for i in 60:
		focus.update(0.1, Vector3(99, 99, 99))
	near(focus.centre.length(), 0.0, 0.01, "released, the centre returns to the overview and ignores the body")


func test_nearest_picks_the_body_under_the_pointer_and_prefers_the_smaller_one() -> void:
	var spots: Array[Dictionary] = [
		{"kind": "sun", "id": "", "center": Vector2(100, 100), "radius": 40.0},
		{"kind": "build", "id": "e1/b1", "center": Vector2(110, 100), "radius": 4.0},
		{"kind": "worker", "id": "w1", "center": Vector2(300, 100), "radius": 12.0},
	]
	equal(Focus.nearest(spots, Vector2(111, 101))["kind"], "build", "a build over the sun wins")
	equal(Focus.nearest(spots, Vector2(80, 100))["kind"], "sun")
	equal(Focus.nearest(spots, Vector2(300, 100 + 12 + Focus.REACH - 1))["kind"], "worker", "within reach of the edge")
	equal(Focus.nearest(spots, Vector2(300, 100 + 12 + Focus.REACH + 1)), {}, "past the reach")
	equal(Focus.nearest([], Vector2.ZERO), {})


func test_wheel_notches_stay_in_range_and_zoom_about_the_cursor_point() -> void:
	near(CameraRig.notch(82.0, true), 82.0 / CameraRig.ZOOM, 1e-6)
	near(CameraRig.notch(82.0, false), 82.0 * CameraRig.ZOOM, 1e-6)
	equal(CameraRig.notch(CameraRig.DISTANCE_RANGE.x, true), CameraRig.DISTANCE_RANGE.x, "no closer than the floor")
	equal(CameraRig.notch(CameraRig.DISTANCE_RANGE.y, false), CameraRig.DISTANCE_RANGE.y, "no farther than the ceiling")
	var look := Vector3(0, 0, 0)
	var under_cursor := Vector3(20, 0, 10)
	var moved := CameraRig.zoom_about(look, under_cursor, 0.5)
	equal(moved, Vector3(10, 0, 5), "halving the distance moves the look point halfway to the cursor point")
	equal(CameraRig.zoom_about(moved, under_cursor, 2.0), look, "zooming back out undoes it")
	equal(CameraRig.zoom_about(look, under_cursor, 1.0), look, "no zoom, no move")


func test_labels_stay_screen_sized_through_a_zoom() -> void:
	near(LabelPool.scale_for(CameraRig.DISTANCE, CameraRig.DISTANCE), 1.0, 1e-6, "unchanged at the resting distance")
	near(LabelPool.scale_for(CameraRig.DISTANCE / 4.0, CameraRig.DISTANCE), 0.25, 1e-6, "four times closer, a quarter the world size")
	equal(LabelPool.scale_for(0.0, CameraRig.DISTANCE), LabelPool.SCALE_RANGE.x, "never vanishes")
	equal(LabelPool.scale_for(1e9, CameraRig.DISTANCE), LabelPool.SCALE_RANGE.y, "never explodes")
