# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Node3D

const TITLE := "pebble-dash 2"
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
var selected_host := ""
var control_state := {}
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
	if options.fleet_url:
		_open_fleet(options)
	if options.file:
		_open_file(options)
	else:
		_open_url(options)


func _process(delta: float) -> void:
	if not paused:
		world.update(minf(delta, MAX_STEP))
	transmission.update(delta)
	rig.follow(world.shake, delta)
	if fleet_moons:
		fleet_moons.update(minf(delta, MAX_STEP))
	view.draw(world, rig.global_position, fleet_moons if moon_overlay and moon_overlay.visible else null)
	if moon_overlay:
		moon_overlay.track(fleet_moons, fleet, rig)
	view.transmit(transmission)
	_watch_link()
	hud.draw(world, transmission, rig, fleet if fleet_poll else null, control_state)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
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
			if fleet_panel:
				fleet_panel.visible = not fleet_panel.visible
		KEY_M:
			if moon_overlay:
				moon_overlay.visible = not moon_overlay.visible
		KEY_F11:
			var fullscreen := get_window().mode == Window.MODE_FULLSCREEN
			get_window().mode = Window.MODE_WINDOWED if fullscreen else Window.MODE_FULLSCREEN
		KEY_Q, KEY_ESCAPE:
			get_tree().quit()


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
	fleet_moons = FleetMoons.new()
	moon_overlay = MoonOverlay.new()
	moon_overlay.host_selected.connect(_on_host_selected)
	hud.attach_overlay(moon_overlay)
	fleet_poll = FleetPoll.new(options.fleet_url, options.fleet_poll)
	fleet_poll.fleet_ready.connect(fleet_panel.show_fleet)
	fleet_poll.fleet_ready.connect(_on_fleet)
	add_child(fleet_poll)


func _on_fleet(snapshot: Fleet) -> void:
	fleet = snapshot
	fleet_moons.observe(snapshot, Time.get_unix_time_from_system())


## A click on a moon selects its host; a second click on the same moon clears the selection.
func _on_host_selected(name: String) -> void:
	selected_host = fleet_moons.select("" if selected_host == name else name)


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
