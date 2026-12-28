# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_the_fit_distance_holds_a_sphere_in_the_tighter_of_height_and_width() -> void:
	var half := tan(deg_to_rad(38.0) / 2.0)
	near(CameraRig.fit_distance(10.0, 38.0, 1.6), 10.0 * CameraRig.FIT_MARGIN / (half * 1.6), 1e-4, "a wide window at the resting pitch: the disc is flat, the width decides")
	var thick := 1.0 + CameraRig.FIT_THICKNESS
	near(CameraRig.fit_distance(10.0, 38.0, 1.6, 0.0, PI / 2.0), 10.0 * thick * CameraRig.FIT_MARGIN / half, 1e-4, "seen from above the disc is round: the height decides")
	near(CameraRig.fit_distance(10.0, 38.0, 1.6, 0.25, PI / 2.0), 10.0 * thick * CameraRig.FIT_MARGIN / (half * 0.75), 1e-4, "a band over the bottom quarter leaves three quarters (the centre lifted over it)")
	near(CameraRig.fit_distance(10.0, 38.0, 1.6, 0.25), CameraRig.fit_distance(10.0, 38.0, 1.6), 1e-4, "at the resting pitch the flat disc's width decides, band or not")
	near(CameraRig.fit_distance(0.0, 38.0, 1.6), CameraRig.DISTANCE_RANGE.x, 1e-6, "never closer than the range")
	near(CameraRig.fit_distance(1e6, 38.0, 1.6), CameraRig.DISTANCE_RANGE.y, 1e-6, "never farther than the range")
	var rig := CameraRig.new()
	near(rig.fit_to(5.0), CameraRig.DISTANCE, 1e-6, "a small system keeps the resting framing")
	var far := rig.fit_to(60.0)
	check(far > CameraRig.DISTANCE, "a wide system slides the camera out: %.1f" % far)
	near(rig.goal_distance, far, 1e-6, "as the goal the follow eases to")
	rig.zoom_to(CameraRig.notch(rig.goal_distance, true))
	check(rig.goal_distance < far, "a wheel notch afterwards still moves it")
	rig.free()


func test_moon_counts_fall_into_doubling_bands() -> void:
	equal([0, 1, 16, 17, 32, 33, 64, 65, 128, 129, 256].map(FleetMoons.count_band), [0, 0, 0, 5, 5, 6, 6, 7, 7, 8, 8])
