# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CameraRig
extends Camera3D
## Looks at the server from above the worker ring; drifts slowly, drag to orbit, wheel to zoom
## smoothly around the point under the cursor, or around the focused body while one is followed.

const DISTANCE := 82.0
const PITCH := 0.2
const SWAY := 0.22
const SWAY_PERIOD := 150.0
const DRAG := 0.005
const ZOOM := 1.18
## Zoom per pixel of a trackpad pan: 120 px of two-finger scroll is about one wheel notch.
const PAN_ZOOM := 0.0014
const ZOOM_SETTLE := 0.18
const DISTANCE_RANGE := Vector2(6.0, 400.0)
const PITCH_RANGE := Vector2(-0.2, 1.45)
const PAN_RANGE := 160.0
const SHAKE := 0.3
const FIT_WIDTH := 150.0

var yaw := 0.0
var pitch := PITCH
var distance := DISTANCE
var goal_distance := DISTANCE
## What the camera looks at: the focus's centre plus the free pan the wheel accumulates.
var anchor := Vector3.ZERO
var anchored := false
var pan := Vector3.ZERO
var _time := 0.0


func _init() -> void:
	fov = 38.0
	near = 0.05
	far = 3000.0


func fit() -> float:
	if not is_inside_tree():
		return 1.0
	var size := get_viewport().get_visible_rect().size
	return maxf(1.0, FIT_WIDTH / (size.aspect() * DISTANCE))


func look_point() -> Vector3:
	return anchor + pan


func follow(shake: float, delta: float) -> void:
	_time += delta
	distance = lerpf(distance, goal_distance, 1.0 - exp(-delta / ZOOM_SETTLE))
	if anchored:
		pan = pan.lerp(Vector3.ZERO, 1.0 - exp(-delta / Focus.SETTLE))
	var heading := yaw + sin(_time * TAU / SWAY_PERIOD) * SWAY
	var direction := Vector3(sin(heading) * cos(pitch), sin(pitch), cos(heading) * cos(pitch))
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake * SHAKE
	var look := look_point()
	position = look + direction * distance * fit() + jitter
	look_at(look + jitter, Vector3.UP)


## The goal distance after `notches` wheel notches (negative = farther), inside the range.
static func notch(goal: float, closer: bool, notches: float = 1.0) -> float:
	return clampf(goal / pow(ZOOM, notches) if closer else goal * pow(ZOOM, notches), DISTANCE_RANGE.x, DISTANCE_RANGE.y)


## The goal distance after a trackpad pan of `delta` pixels (two-finger scroll: up zooms in, like
## the wheel) or a pinch by `factor` (greater than 1 = fingers apart = closer).
static func pan_zoom(goal: float, delta: Vector2) -> float:
	return clampf(goal * exp(delta.y * PAN_ZOOM), DISTANCE_RANGE.x, DISTANCE_RANGE.y)


static func magnify_zoom(goal: float, factor: float) -> float:
	return clampf(goal / maxf(factor, 1e-3), DISTANCE_RANGE.x, DISTANCE_RANGE.y)


## Where the look point moves so `point` stays under the cursor while the distance scales by `k`.
static func zoom_about(look: Vector3, point: Vector3, k: float) -> Vector3:
	return point + (look - point) * k


## The point under the cursor on the orbital plane through the look point; the look point itself
## when the cursor looks away from the plane (or before the rig has a viewport).
func plane_point(mouse: Vector2) -> Vector3:
	var look := look_point()
	if not is_inside_tree():
		return look
	var origin := project_ray_origin(mouse)
	var normal := project_ray_normal(mouse)
	if absf(normal.y) < 1e-4:
		return look
	var t := (look.y - origin.y) / normal.y
	if t <= 0.0:
		return look
	return origin + normal * t


## Sets the goal distance, keeping the point under the cursor in place while free (the followed body
## stays the centre while one is followed).
func zoom_to(goal: float, mouse: Vector2) -> void:
	var was := goal_distance
	goal_distance = goal
	if anchored or goal == was:
		return
	var look := zoom_about(look_point(), plane_point(mouse), goal / was)
	pan = (look - anchor).limit_length(PAN_RANGE)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		yaw -= event.relative.x * DRAG
		pitch = clampf(pitch + event.relative.y * DRAG, PITCH_RANGE.x, PITCH_RANGE.y)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_to(notch(goal_distance, true, maxf(event.factor, 0.05)), event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_to(notch(goal_distance, false, maxf(event.factor, 0.05)), event.position)
	elif event is InputEventPanGesture:
		zoom_to(pan_zoom(goal_distance, event.delta), event.position)
	elif event is InputEventMagnifyGesture:
		zoom_to(magnify_zoom(goal_distance, event.factor), event.position)
