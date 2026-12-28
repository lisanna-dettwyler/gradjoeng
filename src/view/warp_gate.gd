# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name WarpGate
extends Node3D
## A merge queue as a warp gate facing the sun in the band beside the caches' satellites and the
## substituters' stacks (the list's glyph is the gate's rail of cells). Two tapered pylons with lit
## caps and lamps stand on a sill: a rail of SLOTS cells that fill from the head with the queued
## pull requests in their state's colour (merging, ready, checks, queued, stuck), the head cell
## glowing, the empty cells dim, and a name plate beneath for the project. Between the pylons hangs
## the hub ring, with a ring of segments turning one way outside it and a smaller ring turning the
## other way inside it, RUNNING lights chasing around the rim, EMITTERS at the diagonals flickering
## with spokes reaching in, and the portal membrane inside (a shader: a swirl, ripples, a rim and
## a core). Behind the gate, down the line the view's ships wait in, MARKERS lie on the lane, one
## per slot, lit in a chase toward the gate and in the entry's colour where a ship waits. A light
## at the portal and a lamp on each pylon cap light the ships and the gate itself.
##
## The gate has a mode (see activity_of and mode_color): idle (nothing queued: a slow turn, a dim
## shimmer, the queue's colour), queued (the chase runs, the lights come up), merging (the head is
## merging: everything fast and bright), paused (AUTOVON paused: amber, a slow blink), override
## (a flash override running: red, the emitters strobe and the lamps alternate) and direct (a
## direct merge armed: the accent colour, the hub charging). A warp (`pulse`, 1 fading to 0)
## bursts: a shock ring expands from the hub, the portal flares, every light flares; a drop-out
## (`sputter`) makes the emitters and portal flicker and the markers blink red. The whole gate
## lights as the queue changes (`flash`). An empty queue is no less a body: the gate carries the
## queue's own colour at a steady light. Far from the eye (LOD_FAR) the lights and the small
## moving parts switch off, so a sky full of gates costs little.

const SLOTS := 5
const CELL := Vector3(0.3, 0.3, 0.3)
const GAP := 0.14
const RAIL := Color("8a8f98")
const EMPTY := Color("2a2f45")
const SIZE := 3.0
## The pylons (tapered, PYLON_HEIGHT tall from the rail), their caps, the hub ring between them
## (its radius and tube, its centre RING_LIFT over the rail), the segment rings turning around it,
## the running lights on its rim, the emitters at its diagonals with their spokes, the lane
## markers (one per slot, MARKER_DROP under the ship line) and the name plate under the rail.
const PYLON_HEIGHT := 2.4
const PYLON_TOP := 0.06
const PYLON_BOTTOM := 0.11
const CAP_RADIUS := 0.09
const RING_RADIUS := 1.0
const RING_TUBE := 0.05
const RING_LIFT := 1.15
const SEGMENTS := 8
const SEGMENT := Vector3(0.42, 0.11, 0.16)
const SEGMENT_RADIUS := 1.14
const COUNTER_SEGMENTS := 6
const COUNTER := Vector3(0.3, 0.07, 0.1)
const COUNTER_RADIUS := 0.86
const RUNNING := 12
const RUNNING_RADIUS := 0.04
const EMITTERS := 4
const EMITTER_RADIUS := 1.26
const EMITTER := Vector2(0.08, 0.2)
const SPOKE_FROM := 0.92
const SPOKE_TO := 0.3
const MARKERS := SLOTS
const MARKER := Vector3(0.3, 0.025, 0.14)
const MARKER_DROP := 0.35
const PLATE := Vector3(2.4, 0.5, 0.05)
const PLATE_DROP := 0.95
## Where the rail lies, the pylons end, the hub hangs and the plate sits, in the gate's own units
## from its centre (the view hangs the depth over TOP and the name on PLATE_AT; the ships' line
## starts at RING_AT, see QueueBodies.SHIP_LIFT).
const RAIL_AT := -CELL.y / 2.0 - 0.08
const TOP := RAIL_AT + PYLON_HEIGHT
const RING_AT := RAIL_AT + RING_LIFT
const PLATE_AT := -CELL.y / 2.0 - PLATE_DROP
## The lights a gate carries (the portal's and the two lamps), and the eye distance (world units)
## beyond which they and the small moving parts switch off.
const MAX_LIGHTS := 3
const LOD_FAR := 110.0
## The segment rings' turn (radians a second) and the running lights' chase (radians a second) at
## no activity and at full; the shock ring's reach (in hub radii) at the end of a burst.
const SPIN_IDLE := 0.25
const SPIN_FULL := 1.4
const CHASE_IDLE := 1.2
const CHASE_FULL := 5.0
const BURST_REACH := 2.2
const GLOW_REST := 0.15
const GLOW_HEAD := 1.6
const GLOW_FLASH := 1.8
## The gate's light (pylons, rail and plate): steady for an empty queue, a rest for a filled one
## whose cells carry the light; the flash adds to both; a warp's pulse lifts the hub's light and
## swells it.
const PRESENCE_EMPTY := 1.1
const PRESENCE_FILLED := 0.3
const PRESENCE_FLASH := 0.8
const PULSE_LIGHT := 2.5
const PULSE_SWELL := 0.35
## The modes and their colours: paused amber, override red, direct the accent; else the queue's.
const MODES := ["idle", "queued", "merging", "paused", "override", "direct"]
const WARN := Color("ffd27f")
const ALERT := Color("ff465a")
const ACCENT := Color("7fe7ff")
const PORTAL_SHADER := preload("res://src/shaders/warp_portal.gdshader")

var _cells: Array[StandardMaterial3D] = []
var _gate: StandardMaterial3D
var _plate: StandardMaterial3D
var _ring: StandardMaterial3D
var _segments: StandardMaterial3D
var _counter: StandardMaterial3D
var _spokes: StandardMaterial3D
var _burst: StandardMaterial3D
var _cap_l: StandardMaterial3D
var _cap_r: StandardMaterial3D
var _running: Array[StandardMaterial3D] = []
var _emitters: Array[StandardMaterial3D] = []
var _markers: Array[StandardMaterial3D] = []
var _portal: ShaderMaterial
var _hub: MeshInstance3D
var _segments_node: Node3D
var _counter_node: Node3D
var _burst_node: MeshInstance3D
var _portal_light: OmniLight3D
var _lamp_l: SpotLight3D
var _lamp_r: SpotLight3D
## The lights, and the parts that switch off far from the eye.
var _lights: Array[Light3D] = []
var _detail: Array[Node3D] = []


func _init() -> void:
	_gate = _metal(RAIL, 0.8, 0.5)
	_gate.emission_enabled = true
	var length := SLOTS * (CELL.x + GAP) + GAP
	var rail := BoxMesh.new()
	rail.size = Vector3(length, 0.06, 0.12)
	_part("Rail", rail, _gate, Vector3(0, RAIL_AT, 0))
	var pylon_x := length / 2.0 + 0.25
	for side in [-1.0, 1.0]:
		var tag := "L" if side < 0.0 else "R"
		var pylon := CylinderMesh.new()
		pylon.top_radius = PYLON_TOP
		pylon.bottom_radius = PYLON_BOTTOM
		pylon.height = PYLON_HEIGHT
		pylon.radial_segments = 10
		_part("Pylon" + tag, pylon, _gate, Vector3(side * pylon_x, RAIL_AT + PYLON_HEIGHT / 2.0, 0))
		var strut := BoxMesh.new()
		strut.size = Vector3(pylon_x - RING_RADIUS - RING_TUBE + 0.04, 0.05, 0.05)
		_part("Strut" + tag, strut, _gate, Vector3(side * (pylon_x + RING_RADIUS + RING_TUBE) / 2.0, RING_AT, 0))
		var brace := BoxMesh.new()
		brace.size = Vector3(0.04, RING_LIFT - RING_RADIUS * 0.5, 0.04)
		_part("Brace" + tag, brace, _gate, Vector3(side * (RING_RADIUS + RING_TUBE + 0.05), RAIL_AT + brace.size.y / 2.0, 0))
		var cap := SphereMesh.new()
		cap.radius = CAP_RADIUS
		cap.height = CAP_RADIUS * 2.0
		var cap_material := _metal(RAIL, 0.3, 0.4)
		cap_material.emission_enabled = true
		if side < 0.0:
			_cap_l = cap_material
		else:
			_cap_r = cap_material
		_part("Cap" + tag, cap, cap_material, Vector3(side * pylon_x, TOP + CAP_RADIUS * 0.6, 0))
		var lamp := SpotLight3D.new()
		lamp.name = "Lamp" + tag
		lamp.position = Vector3(side * pylon_x, TOP, 0.15)
		lamp.spot_range = 4.5
		lamp.spot_angle = 40.0
		lamp.light_energy = 0.0
		lamp.look_at_from_position(lamp.position, Vector3(0, RING_AT, 0.3), Vector3.UP)
		add_child(lamp)
		_lights.append(lamp)
		if side < 0.0:
			_lamp_l = lamp
		else:
			_lamp_r = lamp
	_plate = _metal(EMPTY, 0.2, 0.6)
	_plate.emission_enabled = true
	var plate := BoxMesh.new()
	plate.size = PLATE
	_part("Plate", plate, _plate, Vector3(0, PLATE_AT, 0))
	var hub := TorusMesh.new()
	hub.inner_radius = RING_RADIUS - RING_TUBE
	hub.outer_radius = RING_RADIUS + RING_TUBE
	_ring = _metal(RAIL, 0.9, 0.35)
	_ring.emission_enabled = true
	_hub = _part("Hub", hub, _ring, Vector3(0, RING_AT, 0))
	_hub.rotation.x = PI / 2.0
	_segments = _metal(RAIL, 0.85, 0.4)
	_segments.emission_enabled = true
	_segments_node = _ring_of("Segments", SEGMENTS, SEGMENT, SEGMENT_RADIUS, _segments, 0.1)
	_counter = _metal(RAIL.darkened(0.2), 0.85, 0.4)
	_counter.emission_enabled = true
	_counter_node = _ring_of("Counter", COUNTER_SEGMENTS, COUNTER, COUNTER_RADIUS, _counter, -0.1)
	var running := Node3D.new()
	running.name = "Running"
	running.position = Vector3(0, RING_AT, 0)
	add_child(running)
	_detail.append(running)
	for index in RUNNING:
		var angle := float(index) / RUNNING * TAU
		var bulb := SphereMesh.new()
		bulb.radius = RUNNING_RADIUS
		bulb.height = RUNNING_RADIUS * 2.0
		bulb.radial_segments = 8
		bulb.rings = 4
		var material := _metal(RAIL, 0.2, 0.5)
		material.emission_enabled = true
		_running.append(material)
		var node := MeshInstance3D.new()
		node.name = "Bulb%d" % index
		node.mesh = bulb
		node.material_override = material
		node.position = Vector3(cos(angle), sin(angle), 0) * (RING_RADIUS + RING_TUBE + RUNNING_RADIUS)
		running.add_child(node)
	_spokes = _metal(RAIL, 0.1, 0.6)
	_spokes.emission_enabled = true
	_spokes.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for index in EMITTERS:
		var angle := PI / 4.0 + float(index) / EMITTERS * TAU
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = EMITTER.x
		cone.height = EMITTER.y
		cone.radial_segments = 8
		var material := _metal(RAIL, 0.5, 0.4)
		material.emission_enabled = true
		_emitters.append(material)
		var node := _part("Emitter%d" % index, cone, material, Vector3(cos(angle), sin(angle), 0) * EMITTER_RADIUS + Vector3(0, RING_AT, 0))
		node.rotation.z = angle + PI / 2.0
		_detail.append(node)
		var spoke := BoxMesh.new()
		spoke.size = Vector3(0.02, SPOKE_FROM - SPOKE_TO, 0.02)
		var spoke_node := _part("Spoke%d" % index, spoke, _spokes, Vector3(cos(angle), sin(angle), 0) * (SPOKE_FROM + SPOKE_TO) / 2.0 + Vector3(0, RING_AT, 0))
		spoke_node.rotation.z = angle + PI / 2.0
		_detail.append(spoke_node)
	var portal := QuadMesh.new()
	portal.size = Vector2.ONE * 2.0 * (RING_RADIUS - RING_TUBE)
	_portal = ShaderMaterial.new()
	_portal.shader = PORTAL_SHADER
	_part("Portal", portal, _portal, Vector3(0, RING_AT, 0))
	var burst := TorusMesh.new()
	burst.inner_radius = RING_RADIUS - 0.03
	burst.outer_radius = RING_RADIUS + 0.03
	_burst = _metal(RAIL, 0.0, 0.5)
	_burst.emission_enabled = true
	_burst.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_burst_node = _part("Burst", burst, _burst, Vector3(0, RING_AT, 0.02))
	_burst_node.rotation.x = PI / 2.0
	_burst_node.visible = false
	for index in MARKERS:
		var marker := BoxMesh.new()
		marker.size = MARKER
		var material := _metal(EMPTY, 0.3, 0.6)
		material.emission_enabled = true
		_markers.append(material)
		var node := _part("Marker%d" % index, marker, material, marker_at(index))
		node.rotation.y = QueueBodies.LINE_SWING
		_detail.append(node)
	_portal_light = OmniLight3D.new()
	_portal_light.name = "PortalLight"
	_portal_light.position = Vector3(0, RING_AT, 0.35)
	_portal_light.omni_range = 5.0
	_portal_light.light_energy = 0.0
	add_child(_portal_light)
	_lights.append(_portal_light)
	for index in SLOTS:
		var cell := BoxMesh.new()
		cell.size = CELL
		var material := _metal(EMPTY, 0.4, 0.5)
		material.emission_enabled = true
		_cells.append(material)
		_part("Cell%d" % index, cell, material, Vector3((index - (SLOTS - 1) / 2.0) * (CELL.x + GAP), 0, 0))


## A ring of `count` box segments tangent to a circle of `radius` around the hub, `depth` in front
## of (or behind) it; the node turns as a whole.
func _ring_of(ring_name: String, count: int, segment: Vector3, radius: float, material: StandardMaterial3D, depth: float) -> Node3D:
	var node := Node3D.new()
	node.name = ring_name
	node.position = Vector3(0, RING_AT, depth)
	add_child(node)
	_detail.append(node)
	for index in count:
		var angle := float(index) / count * TAU
		var box := BoxMesh.new()
		box.size = segment
		var part := MeshInstance3D.new()
		part.name = "%s%d" % [ring_name, index]
		part.mesh = box
		part.material_override = material
		part.position = Vector3(cos(angle), sin(angle), 0) * radius
		part.rotation.z = angle + PI / 2.0
		node.add_child(part)
	return node


## Where the index-th lane marker lies, in the gate's own units: under the index-th ship slot of
## the line (QueueBodies.ship_slot, from the hub down the swung line), MARKER_DROP beneath it.
static func marker_at(index: int) -> Vector3:
	var line := Vector3(sin(QueueBodies.LINE_SWING), 0.0, cos(QueueBodies.LINE_SWING))
	return Vector3(0, RING_AT - MARKER_DROP, 0) + line * (QueueBodies.SHIP_FIRST + index * QueueBodies.SHIP_GAP) / SIZE


## How bright a cell glows: the head carries its own light and the flash, the rest a share of the
## flash, an empty cell nothing but the rest.
static func lit(index: int, filled: bool, flash: float) -> float:
	if not filled:
		return GLOW_REST * 0.5
	return GLOW_REST + (GLOW_HEAD if index == 0 else 0.0) + GLOW_FLASH * flash / float(index + 1)


## How bright the gate and the plate glow: an empty queue's steady light, a filled queue's rest
## (its cells carry the light), plus the flash.
static func presence(filled: int, flash: float) -> float:
	return (PRESENCE_EMPTY if filled == 0 else PRESENCE_FILLED) + PRESENCE_FLASH * flash


## How hard the gate works, 0 to 1: idle at rest, queued half, merging full; paused barely,
## override full, direct charging.
static func activity_of(mode: String, queued: int) -> float:
	match mode:
		"merging", "override":
			return 1.0
		"queued":
			return 0.55
		"direct":
			return 0.8
		"paused":
			return 0.08
	return 0.15 if queued == 0 else 0.55


## The colour the gate's lights take in a mode: paused amber, override red, direct the accent,
## else `color`, the queue's own (the head's state colour when something is queued).
static func mode_color(mode: String, color: Color) -> Color:
	match mode:
		"paused":
			return WARN
		"override":
			return ALERT
		"direct":
			return ACCENT
	return color


## The lights' blink in a mode: a slow square wave while paused, a fast one in an override, else
## steady (1).
static func blink_of(mode: String, time: float) -> float:
	match mode:
		"paused":
			return 0.35 + 0.65 * floorf(fmod(time, 1.6) / 0.8)
		"override":
			return 0.4 + 0.6 * floorf(fmod(time, 0.3) / 0.15)
	return 1.0


static func spin_of(activity: float) -> float:
	return SPIN_IDLE + (SPIN_FULL - SPIN_IDLE) * activity


static func chase_of(activity: float) -> float:
	return CHASE_IDLE + (CHASE_FULL - CHASE_IDLE) * activity


## The index of the running light the chase is on at `time` (the brightest).
static func chase_index(activity: float, time: float) -> int:
	return wrapi(roundi(time * chase_of(activity) / TAU * RUNNING), 0, RUNNING)


## The gate at `at`, upright, facing the sun (its own +Z is the level way out, the ships' line's
## root, see QueueBodies.outward_of), its cells in the entries' colours from the head (the rest
## empty), lit by the flash; the gate in `color`, the queue's own, in `mode`; the moving parts at
## `time`, bursting with `pulse` (a warp), sputtering with `sputter` (a drop-out); `distance` from
## the eye switches the lights and the small moving parts off beyond LOD_FAR.
func place(at: Vector3, flash: float, colors: Array, size: float, color: Color, time: float = 0.0, pulse: float = 0.0, sputter: float = 0.0, mode: String = "idle", distance: float = 0.0) -> void:
	transform = Transform3D(Basis.looking_at(-QueueBodies.outward_of(at), Vector3.UP).scaled(Vector3.ONE * size), at)
	var far := distance > LOD_FAR
	var activity := activity_of(mode, colors.size())
	var lit_color := mode_color(mode, color)
	var blink := blink_of(mode, time)
	for index in _cells.size():
		var material := _cells[index]
		var filled := index < colors.size()
		var cell_color: Color = colors[index] if filled else EMPTY
		material.albedo_color = Color(cell_color, 1.0)
		material.emission = Color(cell_color if filled else color, 1.0)
		material.emission_energy_multiplier = lit(index, filled, flash)
	var light := presence(colors.size(), flash)
	_gate.albedo_color = Color(RAIL if not colors.is_empty() else color.darkened(0.3), 1.0)
	_gate.emission = Color(color, 1.0)
	_gate.emission_energy_multiplier = light
	_plate.albedo_color = Color(color.darkened(0.6), 1.0)
	_plate.emission = Color(color, 1.0)
	_plate.emission_energy_multiplier = light * 0.25
	var charge := 0.5 + 0.5 * sin(time * 4.4) if mode == "direct" else 0.0
	_ring.albedo_color = Color(RAIL if not colors.is_empty() else color.darkened(0.3), 1.0)
	_ring.emission = Color(lit_color, 1.0)
	_ring.emission_energy_multiplier = (light + pulse * PULSE_LIGHT + charge * 0.8) * blink
	_hub.scale = Vector3.ONE * (1.0 + PULSE_SWELL * pulse)
	_portal.set_shader_parameter("tint", lit_color)
	_portal.set_shader_parameter("time", time)
	_portal.set_shader_parameter("activity", activity)
	_portal.set_shader_parameter("pulse", pulse)
	_portal.set_shader_parameter("sputter", sputter)
	for cap in [_cap_l, _cap_r]:
		cap.emission = Color(lit_color, 1.0)
	_cap_l.emission_energy_multiplier = (0.6 + activity + pulse) * (blink if mode != "override" else 0.4 + 0.6 * floorf(fmod(time, 0.3) / 0.15))
	_cap_r.emission_energy_multiplier = (0.6 + activity + pulse) * (blink if mode != "override" else 1.0 - 0.6 * floorf(fmod(time, 0.3) / 0.15))
	for light_ in _lights:
		light_.visible = not far
	for node in _detail:
		node.visible = not far
	_burst_node.visible = pulse > 0.001 and not far
	if far:
		return
	_portal_light.light_color = lit_color
	_portal_light.light_energy = (0.4 + 1.4 * activity + 3.0 * pulse) * blink
	_lamp_l.light_color = lit_color
	_lamp_r.light_color = lit_color
	var strobe := floorf(fmod(time, 0.3) / 0.15)
	_lamp_l.light_energy = (0.3 + 0.7 * activity + pulse) * (blink if mode != "override" else 0.3 + 0.7 * strobe)
	_lamp_r.light_energy = (0.3 + 0.7 * activity + pulse) * (blink if mode != "override" else 1.0 - 0.7 * strobe)
	if _burst_node.visible:
		_burst_node.scale = Vector3.ONE * (1.0 + BURST_REACH * (1.0 - pulse))
		_burst.albedo_color = Color(lit_color, 0.8 * pulse)
		_burst.emission = Color(lit_color, 1.0)
		_burst.emission_energy_multiplier = 3.0 * pulse
	var spin := spin_of(activity)
	_segments_node.rotation.z = fmod(time * spin, TAU)
	_counter_node.rotation.z = -fmod(time * spin * 0.7, TAU)
	_segments.emission = Color(lit_color, 1.0)
	_segments.emission_energy_multiplier = (0.3 + 0.5 * activity + pulse) * blink
	_counter.emission = Color(lit_color, 1.0)
	_counter.emission_energy_multiplier = (0.2 + 0.4 * activity + pulse) * blink
	var chase := time * chase_of(activity)
	for index in RUNNING:
		var phase := float(index) / RUNNING * TAU
		var on := pow(maxf(0.0, cos(phase - chase)), 6.0)
		var material := _running[index]
		material.emission = Color(lit_color, 1.0)
		material.emission_energy_multiplier = (0.2 + 2.5 * on * (0.4 + activity) + 2.0 * pulse) * blink
	for index in EMITTERS:
		var flicker := 0.75 + 0.25 * sin(time * 11.0 + index * 1.7) * sin(time * 6.3 + index)
		if sputter > 0.0:
			flicker *= 1.0 - sputter * (0.5 + 0.5 * floorf(fmod(time * 23.0 + index * 0.37, 1.0) * 2.0))
		if mode == "override":
			flicker *= 0.3 + 1.7 * strobe
		var material := _emitters[index]
		material.emission = Color(lit_color, 1.0)
		material.emission_energy_multiplier = (0.4 + 1.2 * activity + 2.0 * pulse) * flicker * blink
	_spokes.albedo_color = Color(lit_color, 0.25 + 0.35 * activity)
	_spokes.emission = Color(lit_color, 1.0)
	_spokes.emission_energy_multiplier = (0.5 + activity + 2.0 * pulse) * blink
	var red_blink := sputter > 0.0 and fmod(time * 8.0, 1.0) < 0.5
	for index in MARKERS:
		var occupied := index < colors.size()
		var wave := 0.5 + 0.5 * sin(time * (2.0 + 3.0 * activity) + index * 1.1)
		var material := _markers[index]
		var marker_color: Color = ALERT if red_blink else (colors[index] if occupied else lit_color)
		material.albedo_color = Color(marker_color.darkened(0.5), 1.0)
		material.emission = Color(marker_color, 1.0)
		material.emission_energy_multiplier = (0.15 + (0.8 if occupied else 0.15) * wave + pulse) * blink


func _part(part_name: String, mesh: Mesh, material: Material, offset: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = part_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = offset
	add_child(instance)
	return instance


func _metal(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material
