# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FleetPoll
extends Node
## Polls a fleet feed that answers a JSON snapshot and hands out the parsed fleet.

signal fleet_ready(fleet: Fleet)

const TIMEOUT := 20.0

var _url: String
var _timer := Timer.new()
var _running := false
var _failure := ""


func _init(url: String, interval: float) -> void:
	_url = url
	_timer.wait_time = interval


func _ready() -> void:
	add_child(_timer)
	_timer.timeout.connect(poll)
	_timer.start()
	poll()


func poll() -> void:
	if _running:
		return
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT
	request.max_redirects = 0
	add_child(request)
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_running = false
		request.queue_free()
		var failure := "" if result == HTTPRequest.RESULT_SUCCESS and code == HTTPClient.RESPONSE_OK else "result %d, HTTP %d" % [result, code]
		_record_failure(failure)
		if not failure:
			fleet_ready.emit(Fleet.parse(EventDecoder.decode(body.get_string_from_utf8()))))
	_running = true
	var error := request.request(_url)
	if error != OK:
		_running = false
		request.queue_free()
		_record_failure(error_string(error))


func _record_failure(failure: String) -> void:
	if not failure:
		_failure = ""
	elif _failure != failure:
		_failure = failure
		push_warning("Fleet feed request to %s failed: %s" % [_url, failure])
