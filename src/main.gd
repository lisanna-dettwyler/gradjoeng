# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Node3D

const TITLE := Header.TITLE
const MAX_STEP := 0.1
## Seconds of failing polls after which the event stream is dropped and reconnected.
const STREAM_RESET_AFTER := 30.0

var world := World.new()
var transmission := Transmission.new()
var paused := false
var file_source: FileSource
var rig: CameraRig
var view: WorldView
var hud: Hud
var metrics: MetricsPoll
var directory: NameDirectory
var fleet_poll: FleetPoll
var stream: WebSource
var _stream_reset := false
var fleet_panel: FleetPanel
var fleet_moons: FleetMoons
var moon_overlay: MoonOverlay
var fleet := Fleet.new()
var fleet_health := FleetHealth.new()
var _parents_tick := 0
var selected_host := ""
var control_poll: ControlPoll
var controls := Controls.new()
var control_state := {}
var controls_panel: ControlsPanel
var celestial_list: CelestialList
var events_poll: EventsPoll
var operator_events := OperatorEvents.new()
var effects := BodyEffects.new()
var effects_overlay: EffectsOverlay
## The flat view: on by `--flat` or as remembered in the settings, toggled with `f`; its labels
## are laid out in columns every FLAT_EVERY frames (the columns keep their places in
## flat_memory), the builds among them only while few enough to read.
var flat := false
var flat_overlay := FlatOverlay.new()
var flat_memory := {}
var settings_path := Settings.PATH
var _flat_tick := 0
const FLAT_EVERY := 2
const FLAT_BUILD_LIMIT := 150
## The first answer of the event stream (the backlog) only seeds the headlines with its newest
## PRIME_LINES; the lines after it play their effects.
var _events_primed := false
const PRIME_LINES := 3
var focus := Focus.new()
## The open panels in the order they opened: Esc closes the last.
var panels := PanelStack.new()
var _press_at := Vector2.INF
## Pixels a press may travel and still count as a click rather than a drag.
const CLICK_SLACK := 4.0
## The view's bodies are hit-tested for the hover every this many frames (the overlay's moons and
## beacons every frame), and the builds only while there are at most this many.
const HOVER_EVERY := 4
const HOVER_BUILD_LIMIT := 600
const FACTS_EVERY := 30
## Frames between two resolutions of the fleet's dispatchers against the workers (names arrive late).
const PARENTS_EVERY := 30
var _hover := {}
var _hover_tick := 0
var _highlight_key := ""
## Whether the highlight is a picked body (under the pointer, the list's row, followed) rather than
## the server the camera rests on when nothing is picked: only a picked body wears the marker.
var _highlight_picked := false
var hide_private_names := false


func _ready() -> void:
	var options := Cli.parse(OS.get_cmdline_user_args())
	if options.error:
		_fail("%s\n%s" % [options.error, Cli.USAGE])
		return
	world.sampler.ratio = options.dot_ratio
	get_window().title = TITLE
	get_window().size = options.size
	if options.fullscreen:
		get_window().mode = Window.MODE_FULLSCREEN
	rig = CameraRig.new()
	view = WorldView.new()
	hud = Hud.new(options.banner, options.dect)
	for child in [rig, view, hud]:
		add_child(child)
	moon_overlay = MoonOverlay.new()
	moon_overlay.host_selected.connect(_on_host_selected)
	hud.attach_overlay(moon_overlay)
	controls_panel = ControlsPanel.new()
	controls_panel.visible = false
	controls_panel.configured = options.control_url != ""
	controls_panel.requested.connect(_on_control_request)
	controls_panel.toggled.connect(_on_controls_toggled)
	controls_panel.escaped.connect(_escape)
	hud.attach_controls(controls_panel)
	moon_overlay.shields.append(controls_panel)
	moon_overlay.shields.append(controls_panel.tab)
	celestial_list = CelestialList.new()
	celestial_list.visible = false
	celestial_list.selected.connect(_on_celestial_selected)
	celestial_list.closed.connect(_on_list_closed)
	celestial_list.escaped.connect(_escape)
	hud.attach_list(celestial_list)
	moon_overlay.shields.append(celestial_list)
	effects_overlay = EffectsOverlay.new()
	hud.attach_overlay(effects_overlay)
	flat_overlay.visible = false
	hud.attach_overlay(flat_overlay)
	_set_flat(options.flat or Settings.load_flat(false, settings_path), false)
	if options.events_url:
		_open_events(options)
	if options.fleet_url:
		_open_fleet(options)
	if options.control_url:
		_open_control(options)
	if options.file:
		_open_file(options)
	else:
		_open_url(options)


func _process(delta: float) -> void:
	if not paused:
		world.update(minf(delta, MAX_STEP))
	transmission.update(delta)
	focus.update(delta, _focused_position())
	rig.anchor = focus.centre
	rig.follow(world.shake, delta)
	if fleet_moons:
		_parents_tick += 1
		if _parents_tick % PARENTS_EVERY == 0:
			fleet_moons.set_parents(fleet.topology.parents(world))
		fleet_moons.update(minf(delta, MAX_STEP), _worker_anchors())
	view.draw(world, rig.global_position, fleet_moons if moon_overlay.visible else null)
	if flat:
		_flat_tick += 1
		if _flat_tick % FLAT_EVERY == 0:
			flat_overlay.show_labels(FlatLabels.place(_flat_items(), get_viewport().get_visible_rect(), flat_memory, hud.occupied()), "%s:%s" % [focus.kind, focus.id])
	moon_overlay.track(fleet_moons, fleet, rig, world.substituters)
	view.transmit(transmission)
	_watch_link()
	if control_poll:
		control_state = controls.header(ApiSource.now())
	_update_highlight()
	effects.tick(ApiSource.now())
	effects_overlay.show_effects(effects, _locate, ApiSource.now())
	effects_overlay.show_selection(_selection_spot(), ApiSource.now())
	if control_poll and controls_panel.desk.wants_poll(ApiSource.now()):
		control_poll.poll()
	if controls_panel.visible:
		controls_panel.refresh(ApiSource.now(), control_poll.failing_for() if control_poll else 0.0)
	if celestial_list.visible:
		celestial_list.refresh(world, fleet_moons)
	hud.draw(world, transmission, rig, fleet if fleet_poll else null, control_state)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_at = event.position
		elif _press_at.distance_to(event.position) <= CLICK_SLACK:
			_click(event.position)
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		_escape()
		get_viewport().set_input_as_handled()
		return
	if _list_key(event.keycode) or _control_key(event.keycode):
		get_viewport().set_input_as_handled()
		return
	match event.keycode:
		KEY_SPACE:
			_set_paused(not paused)
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
			if file_source:
				file_source.clock.shift_speed(1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			if file_source:
				file_source.clock.shift_speed(-1)
		KEY_F:
			_set_flat(not flat)
		KEY_B:
			if fleet_panel:
				_cycle_fleet_panel()
		KEY_M:
			if fleet_moons:
				moon_overlay.visible = not moon_overlay.visible
		KEY_F11:
			var fullscreen := get_window().mode == Window.MODE_FULLSCREEN
			get_window().mode = Window.MODE_WINDOWED if fullscreen else Window.MODE_FULLSCREEN
		KEY_Q:
			get_tree().quit()


## Esc closes what is open, topmost first: a pending arm's confirm box, then the panel opened last
## (the list, the controls panel, the fleet panel). With nothing open it does nothing; it never
## quits (`q` does).
func _escape() -> void:
	if controls_panel.visible and controls_panel.desk.pending:
		controls_panel.desk.cancel(ApiSource.now())
		return
	match panels.top(_panel_showing):
		"list":
			celestial_list.close()
		"controls":
			controls_panel.toggle()
		"fleet":
			_show_fleet_panel(false)


func _panel_showing(name: String) -> bool:
	match name:
		"list":
			return celestial_list.visible
		"controls":
			return controls_panel.visible
		"fleet":
			return fleet_panel != null and fleet_panel.visible
	return false


func _open_events(options: Cli) -> void:
	events_poll = EventsPoll.new(options.events_url, 1.0)
	events_poll.events_ready.connect(_on_events)
	add_child(events_poll)


## An answer of the event stream: the new lines join the headline feed (the first answer, the
## backlog, only its newest few) and, after the first answer, each plays its class's effect on
## every body it names that the view has.
func _on_events(answer: Dictionary) -> void:
	var fresh := operator_events.ingest(answer)
	if not _events_primed:
		_events_primed = true
		for event in fresh.slice(maxi(fresh.size() - PRIME_LINES, 0)):
			world.note(event.row(), event.cls, event.indent(), event.refs)
		return
	var now := ApiSource.now()
	for event in fresh:
		world.note(event.row(), event.cls, event.indent(), event.refs)
		for ref in event.refs:
			var body := OperatorEvents.resolve(ref, world, fleet_moons)
			if not body.is_empty():
				effects.play(event.cls, body["kind"], body["id"], now, event.seq)


## Where a body is on screen for the effects: its centre and projected radius, {} when it is gone
## or behind the camera.
func _locate(kind: String, id: String) -> Dictionary:
	var at: Variant = _position_of(kind, id)
	if at == null or rig.is_position_behind(at):
		return {}
	var radius := 1.0
	match kind:
		"sun":
			radius = World.SUN_RADIUS
		"worker":
			radius = WorldView.WORKER_RADIUS
		"cache":
			radius = WorldView.CACHE_RADIUS
		"evaluation":
			radius = WorldView.EVALUATION_RADIUS
		"build":
			radius = WorldView.BUILD_RADIUS
		"moon":
			radius = fleet_moons.moons[id].size if fleet_moons and fleet_moons.moons.has(id) else WorldView.MOON_RADIUS
		"beacon":
			radius = WorldView.SUBSTITUTER_RADIUS
	var center := rig.unproject_position(at)
	var edge := rig.unproject_position(at + rig.global_basis.x * radius)
	return {"center": center, "radius": center.distance_to(edge)}


## The flat view on or off: the view drops its flash and the overlay carries the labels; the
## camera and the selection stay as they are. The state is remembered unless told not to (the
## start-up call).
func _set_flat(on: bool, remember: bool = true) -> void:
	flat = on
	if view:
		view.set_flat(on)
	flat_overlay.visible = on
	if not on:
		flat_memory.clear()
		var none: Array[Dictionary] = []
		flat_overlay.show_labels(none, "")
	if hud:
		hud.flat = on
		hud.flash("f: flat view %s" % ("on" if on else "off"))
	if remember:
		Settings.save_flat(on, settings_path)


## Every body on screen with its technical label and its family (the column it is listed in),
## for the flat view's overlay: the server and the workers, the cache band, the evaluations,
## each worker's fleet nodes and guests (a pool's nodes without a dispatcher together), the dots.
func _flat_items() -> Array:
	var items := []
	_flat_item(items, "sun", "", World.server_position(), World.SUN_RADIUS, FlatLabels.text("sun", {"evaluations": world.evaluations.size(), "workers": world.workers.size()}), Palette.KINDS["sun"], "headline")
	var jobs := {}
	for evaluation in world.evaluations.values():
		jobs[evaluation.electron.host] = jobs.get(evaluation.electron.host, 0) + 1
		for build in evaluation.builds.values():
			jobs[build.electron.host] = jobs.get(build.electron.host, 0) + 1
	var guests := {}
	for vm in world.vms.values():
		if vm.lit:
			guests[vm.worker_id] = guests.get(vm.worker_id, 0) + 1
	for worker in world.workers.values():
		var role := fleet.topology.role_of(worker.id, world)
		var state := "offline" if not worker.connected else ("unstable" if worker.unstable else "connected")
		var fields := {"name": world.worker_label(worker), "role": role["role"], "which": role["which"], "state": state, "jobs": jobs.get(World.worker_host(worker.id), 0), "cpu": worker.cpu, "guests": guests.get(worker.id, 0)}
		_flat_item(items, "worker", worker.id, worker.position, WorldView.WORKER_RADIUS, FlatLabels.text("worker", fields), Palette.kind("worker") if worker.connected else Palette.TONES["bad"], "headline")
	for cache in world.caches.values():
		_flat_item(items, "cache", cache.id, cache.position, WorldView.CACHE_RADIUS, FlatLabels.text("cache", {"name": world.cache_label(cache), "fetched": world.substituters.folded_count(cache.id)}), Palette.CACHE, "band")
	for beacon in world.substituters.ordered():
		_flat_item(items, "beacon", beacon.id, beacon.position, WorldView.SUBSTITUTER_RADIUS, FlatLabels.text("beacon", {"host": beacon.display, "fetched": beacon.count}), beacon.color, "band")
	var with_builds := world.build_count() <= FLAT_BUILD_LIMIT
	for evaluation in world.evaluations.values():
		var fields := {"label": Celestials.evaluation_name(world, evaluation), "phase": evaluation.phase, "builds": evaluation.build_states.size(), "counts": evaluation.state_counts}
		_flat_item(items, "evaluation", evaluation.id, evaluation.position, WorldView.EVALUATION_RADIUS, FlatLabels.text("evaluation", fields), Palette.state(evaluation.phase), "evaluations")
		if not with_builds:
			continue
		for build in evaluation.visible_builds():
			_flat_item(items, "build", "%s/%s" % [evaluation.id, build.id], build.position, WorldView.BUILD_RADIUS, FlatLabels.text("build", {"id": build.id, "state": build.state}), Palette.state(build.state), "dots")
	if fleet_moons and moon_overlay.visible:
		for moon in fleet_moons.moons.values():
			if moon.gone or moon.alpha <= 0.0:
				continue
			var partition: String = moon.host.partition if moon.host and moon.host.partition else moon.pool
			var family := "worker:%s" % moon.parent if moon.parent else "pool:%s" % moon.pool
			_flat_item(items, "moon", moon.name, moon.position, moon.size, FlatLabels.text("moon", {"name": moon.name, "state": moon.state, "jobs": moon.jobs, "partition": partition}), fleet_moons.color_of(moon), family)
	for vm in world.vms.values():
		if not vm.lit:
			continue
		var host: String = world.worker_label(world.workers[vm.worker_id]) if world.workers.has(vm.worker_id) else ""
		_flat_item(items, "vm", vm.id, vm.position, WorldView.MOON_RADIUS, FlatLabels.text("vm", {"name": world.names.get(vm.job_id, vm.id.left(8)), "host": host}), vm.color, "worker:%s" % vm.worker_id)
	return items


func _flat_item(items: Array, kind: String, id: String, at: Vector3, radius: float, text: String, color: Color, family: String) -> void:
	if rig.is_position_behind(at):
		return
	var center := rig.unproject_position(at)
	var edge := rig.unproject_position(at + rig.global_basis.x * radius)
	var short := text.get_slice("\n", 0)
	items.append({"kind": kind, "id": id, "family": family, "anchor": center, "radius": maxf(center.distance_to(edge), 2.0), "size": flat_overlay.measure(text), "text": text, "short": short, "short_size": flat_overlay.measure(short), "color": Palette.muted(color).lightened(0.25)})


## `b` cycles the band: the strip, the strip with the host tiles, hidden.
func _cycle_fleet_panel() -> void:
	if not fleet_panel.visible:
		fleet_panel.details = false
		_show_fleet_panel(true)
	elif not fleet_panel.details:
		fleet_panel.details = true
	else:
		_show_fleet_panel(false)


func _show_fleet_panel(on: bool) -> void:
	fleet_panel.visible = on
	if on:
		panels.opened("fleet")
	else:
		panels.closed("fleet")


func _on_controls_toggled(open: bool) -> void:
	if open:
		panels.opened("controls")
	else:
		panels.closed("controls")
	hud.flash("c: controls panel %s" % ("open (c again closes it)" if open else "closed"))


func _on_list_closed() -> void:
	panels.closed("list")
	hud.flash("l: list closed")


func _set_paused(value: bool) -> void:
	paused = value
	if file_source:
		file_source.set_process(not paused)
	elif not paused:
		_reload_worker_and_evaluation_state()


func _open_file(options: Cli) -> void:
	var path := Cli.resolve_file_path(options.file)
	if not FileAccess.file_exists(path):
		_fail("cannot read %s" % path)
		return
	file_source = FileSource.new(path, options.speed)
	file_source.event_received.connect(_on_event)
	add_child(file_source)


func _open_url(options: Cli) -> void:
	if options.is_token_sent_unencrypted():
		push_warning("Don't send the API token unencrypted over http://. Use https:// for this host.")
	var permission_check := GradientTokenPermissionCheck.new(options.url, options.token)
	permission_check.gradient_token_refused.connect(_fail)
	add_child(permission_check)
	hide_private_names = options.hide_private_names
	metrics = MetricsPoll.new(options.url, options.token, options.poll)
	directory = NameDirectory.new(options.url, options.token, hide_private_names, world)
	for source: ApiSource in [metrics, directory]:
		_listen_effect_source(source)
	transmission.connected = false
	stream = WebSource.new(options.url, options.token)
	stream.connection_changed.connect(_on_connection_changed)
	stream.event_received.connect(_on_event)
	add_child(stream)


func _open_fleet(options: Cli) -> void:
	fleet_panel = FleetPanel.new(options.fleet_poll)
	hud.attach_fleet(fleet_panel)
	fleet_panel.host_selected.connect(_on_host_selected)
	moon_overlay.band = fleet_panel
	fleet_moons = FleetMoons.new()
	fleet_poll = FleetPoll.new(options.fleet_url, options.fleet_poll)
	fleet_poll.fleet_ready.connect(fleet_panel.show_fleet)
	fleet_poll.fleet_ready.connect(_on_fleet)
	add_child(fleet_poll)


func _on_fleet(snapshot: Fleet) -> void:
	fleet = snapshot
	for line in fleet_health.observe(snapshot, Time.get_unix_time_from_system()):
		world.note(line["text"], line["tone"])
	fleet_moons.dim = fleet_health.dim()
	fleet_moons.set_parents(fleet.topology.parents(world))
	fleet_moons.observe(snapshot, Time.get_unix_time_from_system())
	world.observe_substitutions(snapshot.substitutions, snapshot.substitution_sources)
	world.observe_cached(snapshot.cached)


## The control server: its state feeds the header's ops row and the controls panel (which exists
## without it, and says so), a selected moon becomes its node.
func _open_control(options: Cli) -> void:
	control_poll = ControlPoll.new(options.control_url, options.control_poll)
	control_poll.state_ready.connect(_on_controls)
	control_poll.answered.connect(_on_control_answer)
	add_child(control_poll)


func _on_controls(snapshot: Controls) -> void:
	controls = snapshot
	controls_panel.desk.update(snapshot)
	_control_news()


func _on_control_request(path: String, body: Dictionary) -> void:
	if control_poll:
		control_poll.post(path, body)
	else:
		controls_panel.desk.answer(path, false, {"error": "no control server: start with --control-url"}, ApiSource.now())


## An answer lands on the desk (which may hand back the arm that waited for a select: it goes
## out at once) and the panel redraws at once (the ARMED toggle must not wait for the next poll).
func _on_control_answer(path: String, ok: bool, answer: Dictionary) -> void:
	controls_panel.send(controls_panel.desk.answer(path, ok, answer, ApiSource.now()))
	_control_news()
	if controls_panel.visible:
		controls_panel.refresh(ApiSource.now(), control_poll.failing_for() if control_poll else 0.0)


## What the desk has for the feed: a fire sent, its outcome, a refusal.
func _control_news() -> void:
	for line in controls_panel.desk.take_news():
		world.note(line["text"], line["tone"])


## What the controls follow: the body under the pointer (a moon or beacon from the overlay every
## frame, a body of the view every few), else the body the camera follows, else the server the
## camera rests on. Its facts are looked up when it changes and refreshed now and then.
func _update_highlight() -> void:
	_hover_tick += 1
	var hover: Dictionary = moon_overlay.hover if moon_overlay.visible else {}
	if hover.is_empty():
		if _hover_tick % HOVER_EVERY == 0:
			var mouse := get_viewport().get_mouse_position()
			var spot := {} if moon_overlay.shielded(mouse) else Focus.nearest(_spots(world.build_count() <= HOVER_BUILD_LIMIT), mouse)
			_hover = {"kind": spot["kind"], "id": spot["id"]} if not spot.is_empty() else {}
		hover = _hover
	var row := celestial_list.current() if celestial_list.visible else null
	var list_row := {"kind": row.kind, "id": row.id} if row else {}
	var highlighted := ControlDesk.highlighted(hover, list_row, focus.kind, focus.id, focus.active())
	_highlight_picked = not hover.is_empty() or not list_row.is_empty() or focus.active()
	var kind: String = highlighted["kind"]
	var id: String = highlighted["id"]
	var key := "%s:%s" % [kind, id]
	if key == _highlight_key and _hover_tick % FACTS_EVERY != 0:
		return
	_highlight_key = key
	var entry := Celestials.describe(world, fleet_moons, kind, id) if kind else null
	var role: String = fleet.topology.role_of(id, world)["role"] if kind == "worker" else ""
	controls_panel.desk.set_highlight(kind, id, entry.name if entry else id, Celestials.facts(world, entry, fleet, fleet_moons), role, entry.label if entry else "")


## The highlighted body on screen for the selection marker ({center, radius}); {} when nothing is
## picked, the body is off screen, or neither the controls panel nor the list is open (the marker
## shows what those two are about; the bare view stays clean).
func _selection_spot() -> Dictionary:
	if not (controls_panel.visible or celestial_list.visible):
		return {}
	if not _highlight_picked or _highlight_key.is_empty():
		return {}
	var kind := _highlight_key.get_slice(":", 0)
	var id := _highlight_key.substr(kind.length() + 1)
	return _locate(kind, id)


## Where every worker is now, for the moons that orbit one.
func _worker_anchors() -> Dictionary:
	var anchors := {}
	for worker in world.workers.values():
		anchors[worker.id] = worker.position
	return anchors


## The list's keys: `l` opens or closes it; while it shows, its navigation keys (and Esc)
## go to it. True when the key was taken.
func _list_key(keycode: int) -> bool:
	if keycode == KEY_L:
		celestial_list.toggle()
		if celestial_list.visible:
			panels.opened("list")
			hud.flash("l: list open (type to filter, enter selects, esc closes)")
		return true
	if not celestial_list.visible:
		return false
	return celestial_list.key(keycode)


## A row chosen in the list: the camera locks on that body and it is the highlighted one (a moon
## also becomes the control server's node).
func _on_celestial_selected(kind: String, id: String, name: String) -> void:
	if kind == "moon":
		if not focus.is_on("moon", id):
			_on_host_selected(id)
	else:
		if focus.kind == "moon" and fleet_moons:
			selected_host = fleet_moons.select("")
		focus.fall_back(kind, id)
	hud.flash("following %s %s" % [kind, name])


## The controls panel's keys: `c` shows or hides it; while it shows, the desk's keys (`a`, the
## controls' own) and the page keys (PageUp/PageDown, Home/End scroll it) go to it. True when
## the key was taken.
func _control_key(keycode: int) -> bool:
	var key := Controls.key_name(keycode)
	if key == Controls.KEY_PANEL:
		controls_panel.toggle()
		return true
	if not controls_panel.visible:
		return false
	if controls_panel.scroll_key(keycode):
		return true
	return controls_panel.key_press(key, ApiSource.now())


## A click on a moon (or on the host's tile in the fleet band) selects its host and follows it (and
## names it to the control server); a second click on the same one clears both.
func _on_host_selected(name: String) -> void:
	var on := focus.toggle("moon", name)
	selected_host = fleet_moons.select(name if on else "")
	if on and control_poll:
		controls_panel.send(controls_panel.desk.select_node(name))


func _release_focus() -> void:
	if focus.kind == "moon" and fleet_moons:
		selected_host = fleet_moons.select("")
	focus.release()


## A click on the view: the body under the pointer (the server, a worker, a cache, an evaluation or
## one of its builds) becomes the focus; the same body again releases it. Moons are the overlay's.
func _click(point: Vector2) -> void:
	var spot := Focus.nearest(_spots(), point)
	if spot.is_empty():
		return
	if focus.kind == "moon" and fleet_moons:
		selected_host = fleet_moons.select("")
	focus.toggle(spot["kind"], spot["id"])


func _spots(with_builds: bool = true) -> Array[Dictionary]:
	var spots: Array[Dictionary] = []
	_spot(spots, "sun", "", Vector3.ZERO, World.SUN_RADIUS)
	for worker in world.workers.values():
		_spot(spots, "worker", worker.id, worker.position, WorldView.WORKER_RADIUS)
	for cache in world.caches.values():
		_spot(spots, "cache", cache.id, cache.position, WorldView.CACHE_RADIUS)
	for beacon in world.substituters.ordered():
		_spot(spots, "beacon", beacon.id, beacon.position, WorldView.SUBSTITUTER_RADIUS)
	for evaluation in world.evaluations.values():
		_spot(spots, "evaluation", evaluation.id, evaluation.position, WorldView.EVALUATION_RADIUS)
		if not with_builds:
			continue
		for build in evaluation.builds.values():
			_spot(spots, "build", "%s/%s" % [evaluation.id, build.id], build.position, WorldView.BUILD_RADIUS)
	return spots


func _spot(spots: Array[Dictionary], kind: String, id: String, at: Vector3, radius: float) -> void:
	if rig.is_position_behind(at):
		return
	var center := rig.unproject_position(at)
	var edge := rig.unproject_position(at + rig.global_basis.x * radius)
	spots.append({"kind": kind, "id": id, "center": center, "radius": maxf(center.distance_to(edge), 3.0)})


## Where the followed body is now; a body that left the world hands the lock to its parent or the
## central body (never empty space), and this frame keeps the last place it was seen.
func _focused_position() -> Vector3:
	if focus.kind == "":
		return Vector3.ZERO
	var at: Variant = _position_of(focus.kind, focus.id)
	if at != null:
		return at
	_fall_back()
	return focus.anchor


## Where a body is in the world now; null when it is not there.
func _position_of(kind: String, id: String) -> Variant:
	match kind:
		"sun":
			return Vector3.ZERO
		"worker":
			if world.workers.has(id):
				return world.workers[id].position
		"cache":
			if world.caches.has(id):
				return world.caches[id].position
		"evaluation":
			if world.evaluations.has(id):
				return world.evaluations[id].position
		"build":
			var parts := id.split("/", true, 1)
			if parts.size() == 2 and world.evaluations.has(parts[0]) and world.evaluations[parts[0]].builds.has(parts[1]):
				return world.evaluations[parts[0]].builds[parts[1]].position
		"moon":
			if fleet_moons and fleet_moons.moons.has(id):
				return fleet_moons.moons[id].position
		"beacon":
			if world.substituters.entries.has(id):
				return world.substituters.entries[id].position
	return null


## The followed body is gone: follow its parent (a build's evaluation) when that is still here,
## else the central body, easing over from where the body was.
func _fall_back() -> void:
	if focus.kind == "moon" and fleet_moons:
		selected_host = fleet_moons.select("")
	var parent := Focus.parent_of(focus.kind, focus.id)
	if parent[0] == "evaluation" and not world.evaluations.has(parent[1]):
		parent = Focus.parent_of("", "")
	focus.fall_back(parent[0], parent[1])


## The telemetry readout shows how long the API polls have failed; a long outage drops the event
## stream so it reconnects as soon as the link is back, and the fleet band shows its own outage.
func _watch_link() -> void:
	if metrics:
		transmission.reconnecting = metrics.failing_for()
		if transmission.reconnecting >= STREAM_RESET_AFTER and not _stream_reset:
			_stream_reset = true
			stream.reset()
		elif transmission.reconnecting == 0.0:
			_stream_reset = false
	if fleet_panel and fleet_poll:
		fleet_panel.show_outage(fleet_poll.failing_for())


func _fail(message: String) -> void:
	printerr(message)
	set_process(false)
	get_tree().quit(2)


func _listen_effect_source(source: ApiSource) -> void:
	source.effects_ready.connect(_on_effects)
	add_child(source)


func _on_connection_changed(connected: bool) -> void:
	transmission.connected = connected
	if connected:
		_reload_worker_and_evaluation_state()


func _reload_worker_and_evaluation_state() -> void:
	metrics.poll()
	directory.request_active_evaluations()


func _on_event(event: Dictionary) -> void:
	if paused:
		return
	if hide_private_names:
		event = EventParser.copy_without_name_fields(event)
	_on_effects(EventParser.parse(event))
	if directory:
		directory.observe(event)
		if event.get("event") == "stream.lagged":
			_reload_worker_and_evaluation_state()


func _on_effects(effects: Array) -> void:
	if paused:
		return
	for effect in effects:
		world.apply(effect)
		if effect is Effects.WorkerMessage:
			transmission.receive(effect.size)
