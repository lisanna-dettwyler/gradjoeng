# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name LogTail
extends Node
## Follows one log through the bridge that serves the fleet feed (`GET /log/<kind>/<uuid>?since=N`
## on the same base): a build's log or an exec job's, the text past the cursor every INTERVAL
## seconds while the log grows, until the bridge says it is done. The console's own bearer goes
## along (the bridge reads with it, or with its own account without one). One request in flight
## at a time; `state` is pure and apply() is where a document lands, so both are testable.

signal updated(state: Dictionary)

const INTERVAL := 1.0
const REQUEST_TIMEOUT := 20.0
const UUID := "^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"
## The kinds of body with a log to tail (the bridge's path names them the same).
const KINDS := ["build", "exec"]
## What stands in for the part of a log the bridge no longer holds.
const GAP := "\n…\n"

## The bridge's base URL ("" without a fleet feed: nothing is followed).
var base := ""
var token := ""
var kind := ""
var id := ""
var state := fresh()
var _timer := Timer.new()
var _request: HTTPRequest = null


func _init() -> void:
	_timer.wait_time = INTERVAL
	_timer.timeout.connect(poll)
	add_child(_timer)


static func fresh() -> Dictionary:
	return {"cursor": 0, "text": "", "done": false, "error": "", "truncated": false, "polls": 0}


## The bridge's base from the fleet feed's URL: a trailing `/` or `/fleet` is dropped.
static func bridge_base(fleet_url: String) -> String:
	var base_ := fleet_url.rstrip("/")
	if base_.ends_with(Cli.FLEET_PATH):
		base_ = base_.left(base_.length() - Cli.FLEET_PATH.length())
	return base_


## The Gradient uuid in a body's id (a build's is `evaluation/build`, an exec job's `exec:<uuid>`),
## lower case; "" when the id is not one (a replay's made-up ids have no log to fetch).
static func uuid_of(body_id: String) -> String:
	var last := body_id.get_slice("/", body_id.get_slice_count("/") - 1)
	last = last.get_slice(":", last.get_slice_count(":") - 1).to_lower()
	return last if RegEx.create_from_string(UUID).search(last) else ""


## A tail's error in the operator's words: a 404 or 403 means the account the bridge reads with
## cannot see the build (it is not gone), anything else as the bridge said it.
static func error_text(error: String) -> String:
	if error.begins_with("HTTP 404") or error.begins_with("HTTP 403"):
		return "log not visible to the reading account (%s)" % error.substr(0, 8)
	return error


static func path_of(kind_: String, id_: String, cursor: int) -> String:
	return "/log/%s/%s?since=%d" % [kind_, id_, cursor]


## A document of the bridge lands on the state: its text goes on at the cursor; a gap the bridge
## dropped is marked; a tail that starts over (its text from before the cursor) replaces the text.
static func apply(state_: Dictionary, document: Dictionary) -> Dictionary:
	var next := state_.duplicate()
	var from := int(document.get("from", 0))
	var text := str(document.get("text", ""))
	var cursor := int(state_["cursor"])
	if from == cursor:
		next["text"] = str(state_["text"]) + text
	elif from > cursor:
		next["text"] = str(state_["text"]) + GAP + text
		next["truncated"] = true
	else:
		next["text"] = text
		next["truncated"] = bool(document.get("truncated", false))
	next["cursor"] = int(document.get("cursor", from + text.length()))
	next["done"] = bool(document.get("done", false))
	next["error"] = str(document.get("error", ""))
	next["polls"] = int(state_["polls"]) + 1
	return next


func following() -> bool:
	return id != ""


func follows(kind_: String, id_: String) -> bool:
	return kind == kind_ and id == id_


## Starts following a log (nothing without a bridge base): the state starts over and the first
## poll goes out at once.
func follow(kind_: String, id_: String) -> void:
	stop()
	if base == "" or id_ == "":
		return
	kind = kind_
	id = id_
	state = fresh()
	if is_inside_tree():
		_timer.start()
	poll()


func stop() -> void:
	kind = ""
	id = ""
	_timer.stop()
	if _request:
		_request.queue_free()
		_request = null


func poll() -> void:
	if id == "" or _request != null:
		return
	var request := HTTPRequest.new()
	request.timeout = REQUEST_TIMEOUT
	request.max_redirects = 0
	add_child(request)
	_request = request
	var asked_kind := kind
	var asked_id := id
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
		_done(request, asked_kind, asked_id, result, code, bytes))
	var error := request.request(base + path_of(kind, id, int(state["cursor"])), Endpoints.bearer(token))
	if error != OK:
		_done(request, asked_kind, asked_id, HTTPRequest.RESULT_CANT_CONNECT, 0, PackedByteArray())


func _done(request: HTTPRequest, asked_kind: String, asked_id: String, result: int, code: int, bytes: PackedByteArray) -> void:
	if request == _request:
		_request = null
	request.queue_free()
	if not follows(asked_kind, asked_id):
		return
	var decoded: Variant = EventDecoder.decode(bytes.get_string_from_utf8())
	var document: Dictionary = decoded if decoded is Dictionary else {}
	if result == HTTPRequest.RESULT_SUCCESS and code == HTTPClient.RESPONSE_OK:
		state = apply(state, document)
	else:
		state["error"] = str(document.get("error", "no answer (result %d, HTTP %d)" % [result, code]))
		state["polls"] = int(state["polls"]) + 1
		if code == HTTPClient.RESPONSE_BAD_REQUEST or code == HTTPClient.RESPONSE_NOT_FOUND:
			state["done"] = true
	if state["done"]:
		_timer.stop()
	updated.emit(state)
