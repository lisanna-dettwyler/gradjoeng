# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

## Polls the fleet feed: a JSON snapshot of hosts and jobs, see README.
class_name FleetPoll
extends Node

signal fleet_ready(fleet: Fleet)

const KEY := "fleet"

var _url: String
var _timer := Timer.new()
var _watch := Timer.new()
var _guard := PollGuard.new()
var _failure := ""


func _init(url: String, interval: float) -> void:
	_url = url
	_timer.wait_time = interval
	_watch.wait_time = ApiSource.WATCH_INTERVAL
	_watch.autostart = true
	_watch.timeout.connect(_reap)
	add_child(_watch)


func _ready() -> void:
	add_child(_timer)
	_timer.timeout.connect(poll)
	_timer.start()
	poll()


## Seconds the feed has failed to answer, 0 while it answers.
func failing_for() -> float:
	return _guard.failing_for(ApiSource.now())


func poll() -> void:
	var now := ApiSource.now()
	if _guard.running(KEY) or _guard.held(KEY, now):
		return
	var request := HTTPRequest.new()
	request.timeout = PollGuard.LONGEST_REQUEST
	request.max_redirects = 0
	add_child(request)
	_guard.begin(KEY, request, now)
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_done(request, "" if result == HTTPRequest.RESULT_SUCCESS and code == HTTPClient.RESPONSE_OK else "result %d, HTTP %d" % [result, code], body))
	var error := request.request(_url)
	if error != OK:
		_done(request, error_string(error), PackedByteArray())


func _done(request: HTTPRequest, failure: String, body: PackedByteArray) -> void:
	if not _guard.owns(KEY, request):
		return
	_guard.finish(KEY, failure.is_empty(), ApiSource.now())
	request.queue_free()
	_record_failure(failure)
	if not failure:
		fleet_ready.emit(Fleet.parse(EventDecoder.decode(body.get_string_from_utf8())))


func _reap() -> void:
	for dropped in _guard.reap(ApiSource.now()):
		dropped[1].queue_free()
		_record_failure(dropped[2])


func _record_failure(failure: String) -> void:
	if not failure:
		_failure = ""
	elif _failure != failure:
		_failure = failure
		push_warning("Fleet feed request to %s failed: %s" % [_url, failure])
