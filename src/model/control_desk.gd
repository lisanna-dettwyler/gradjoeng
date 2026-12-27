# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ControlDesk
extends RefCounted
## The operator's desk behind the controls panel: the latest server state, the one pending arm (the
## dashboard's first press, with the server's own confirm text and the exact command the second
## press runs), the notice line and what every press means. A press on an action's key arms it; the
## same key again while the window is open fires it; another key arms that one instead; `A` toggles
## ARMED. Every step that changes something is a request for the control server, `{path, body}`,
## which the caller sends (ControlPoll.post) and answers through answer(). Pure, no nodes.

const PATH_ARM := "/control/arm"
const PATH_FIRE := "/control/fire"
const PATH_ARMED := "/control/armed"
const PATH_SELECT := "/control/select"
## Seconds a notice stays on the panel.
const NOTICE_SECONDS := 20.0
## The server's own words for a control held back by the toggle.
const HINT_ARMED_OFF := "ARMED off"

var controls := Controls.new()
var pending: Controls.Pending = null
## The reason line typed for a fire that carries one.
var reason := ""
## The latest notice (a refusal, a lapse, a sent fire), when it was set and whether it is an error.
var notice := ""
var notice_at := -INF
var notice_error := false
## The path of the request still unanswered, so a button cannot be pressed twice.
var awaiting := ""


func update(snapshot: Controls) -> void:
	controls = snapshot
	if pending and controls.action_of(pending.id) == null:
		pending = null


## The pending arm, or null once its window closed.
func open_pending(now: float) -> Controls.Pending:
	return pending if pending and pending.open(now) else null


## Whether a key means something on the desk: the ARMED toggle or an action's key.
func handles(key: String) -> bool:
	var wanted := key.to_upper()
	return wanted == Controls.KEY_ARMED or controls.by_key(wanted) != null


## A key press: `A` toggles ARMED; an action's key fires it while its arm is open, else arms it.
func press(key: String, now: float) -> Dictionary:
	var wanted := key.to_upper()
	if wanted == Controls.KEY_ARMED:
		return toggle_armed()
	var action := controls.by_key(wanted)
	if action == null:
		return {}
	return activate(action.id, now)


## The action's button: fires it while its arm is open, else arms it.
func activate(id: String, now: float) -> Dictionary:
	var action := controls.action_of(id)
	if action == null:
		return {}
	if pending and pending.id == id:
		return fire(now)
	if not action.enabled:
		_notify("%s: %s" % [action.label, action.hint if action.hint else "not available now"], true, now)
		return {}
	if awaiting:
		return {}
	pending = null
	awaiting = PATH_ARM
	return {"path": PATH_ARM, "body": {"control": action.id}}


## The second press: the fire, with the reason line when the action carries one.
func fire(now: float) -> Dictionary:
	if pending == null:
		_notify("nothing is armed", true, now)
		return {}
	if not pending.open(now):
		var lapsed := pending
		pending = null
		_notify("%s: the %d s window lapsed, press %s again" % [lapsed.id, int(lapsed.seconds), lapsed.key], true, now)
		return {}
	if awaiting:
		return {}
	var body := {"control": pending.id}
	if pending.reason and reason.strip_edges():
		body["reason"] = reason.strip_edges()
	awaiting = PATH_FIRE
	return {"path": PATH_FIRE, "body": body}


func cancel(now: float) -> void:
	if pending:
		_notify("%s cancelled" % pending.id, false, now)
	pending = null


func toggle_armed() -> Dictionary:
	if awaiting:
		return {}
	awaiting = PATH_ARMED
	return {"path": PATH_ARMED, "body": {"on": not controls.armed}}


func select_node(name: String) -> Dictionary:
	return {"path": PATH_SELECT, "body": {"node": name}}


func select_job(id: String) -> Dictionary:
	return {"path": PATH_SELECT, "body": {"job": id}}


## The server's answer to a request: an arm opens the pending window with the server's words, a fire
## closes it, the ARMED toggle lands in the state at once, a refusal becomes the notice.
func answer(path: String, ok: bool, answer_: Dictionary, now: float) -> void:
	if path == awaiting:
		awaiting = ""
	if not ok:
		if path == PATH_ARM or path == PATH_FIRE:
			pending = null
		_notify(str(answer_.get("error", "refused")), true, now)
		return
	match path:
		PATH_ARM:
			var action := controls.action_of(str(answer_.get("control", "")))
			pending = Controls.pending_from(answer_, now, action.key if action else "")
			pending.reason = action.reason if action else false
			reason = ""
			_notify("", false, now)
		PATH_FIRE:
			var fired := pending
			pending = null
			var what := "%s %s" % [str(answer_.get("control", fired.id if fired else "")), str(answer_.get("target", ""))]
			_notify("FIRE %s sent (%s)" % [what.strip_edges(), str(answer_.get("mode", controls.mode))], false, now)
		PATH_ARMED:
			controls.armed = Controls._flag(answer_.get("armed", false))
			controls.armed_for = Controls._number(answer_.get("armed_for"))
			controls.received = now
			_gate_armed()
			_notify("ARMED on for %d s (%s)" % [int(controls.armed_for), controls.mode_text()] if controls.armed else "ARMED off", false, now)
		PATH_SELECT:
			controls.selected_node = str(answer_.get("node", controls.selected_node))
			controls.selected_job = str(answer_.get("job", controls.selected_job))


## Once a frame: a window that closed unnoticed says so; a toggle that ran out gates the controls.
func tick(now: float) -> void:
	if pending and not pending.open(now):
		var lapsed := pending
		pending = null
		_notify("%s: the %d s window lapsed, press %s again" % [lapsed.id, int(lapsed.seconds), lapsed.key], true, now)
	if controls.armed and controls.armed_left(now) <= 0.0:
		controls.armed = false
		_gate_armed()


## The toggle's effect on the controls, applied here and now rather than on the next poll: off,
## every control that changes something is held back (the server's words) and a pending arm of one
## is dropped; on, the ones held back only by the toggle are free again (the server's other guards
## return with its next state).
func _gate_armed() -> void:
	for action in controls.actions():
		if not action.mutates:
			continue
		if not controls.armed:
			if action.enabled:
				action.enabled = false
				action.hint = HINT_ARMED_OFF
			action.armed_left = 0.0
		elif action.hint == HINT_ARMED_OFF:
			action.enabled = true
			action.hint = ""
	if not controls.armed and pending:
		var dropped := controls.action_of(pending.id)
		if dropped == null or dropped.mutates:
			pending = null


func notice_text(now: float) -> String:
	return notice if notice and now - notice_at < NOTICE_SECONDS else ""


## The badges above the controls: the mode, ARMED with its countdown (SAFE when off), HOLD, busy;
## `control: unreachable` until a server has answered.
func badges(now: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not controls.known():
		return [{"text": "control: unreachable", "tone": "error"}]
	result.append({"text": controls.mode_text(), "tone": "real" if controls.mode == "real" else "dry"})
	var left := controls.armed_left(now)
	result.append({"text": "ARMED %ds" % ceili(left), "tone": "armed"} if left > 0.0 else {"text": "SAFE", "tone": "dim"})
	if controls.hold:
		result.append({"text": "HOLD", "tone": "warn"})
	if controls.busy:
		result.append({"text": "busy: %s" % controls.busy, "tone": "warn"})
	return result


## The status line: no server configured, the poll's trouble, else nothing.
func status_text(failing_for: float, configured: bool = true) -> String:
	if not configured:
		return "no --control-url given: nothing to arm from here"
	if failing_for > 0.0:
		return "control server unreachable for %d s" % int(failing_for)
	if controls.poll_error:
		return "poll: %s" % controls.poll_error
	if not controls.known():
		return "waiting for the control server's first answer"
	return ""


## The countdown on the confirm box.
static func countdown_text(pending_: Controls.Pending, now: float) -> String:
	return "FIRE within %.0f s: %s again, or the button" % [ceilf(pending_.left(now)), pending_.key]


func _notify(text: String, error: bool, now: float) -> void:
	notice = text
	notice_error = error
	notice_at = now if text else -INF
