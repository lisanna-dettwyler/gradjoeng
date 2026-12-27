# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Cli
extends RefCounted

const USAGE := "usage: gradjoeng (--file FILE | --url URL) [--token-file FILE | --token TOKEN] [--hide-private-names] [--poll SECONDS] [--speed SPEED] [--size WIDTHxHEIGHT] [--banner DECT] [--fullscreen] [--fleet-url URL] [--fleet-poll SECONDS] [--control-url URL] [--control-poll SECONDS] [--events-url URL] [--flat|--tree]"
## The feeds a bridge serves beside the Gradient API, under the one `--url`, unless given on their own.
const FLEET_PATH := "/fleet"
const CONTROL_PATH := "/control"
const EVENTS_PATH := "/events"
const LOCAL_HOSTS := ["localhost", "127.0.0.1", "[::1]"]

var file := ""
var url := ""
var token := ""
var token_file := ""
var hide_private_names := false
var speed := 1.0
var poll := 5.0
var size := Vector2i(1280, 800)
var fullscreen := false
var banner := false
var dect := ""
var fleet_url := ""
var fleet_poll := 5.0
var control_url := ""
var control_poll := 5.0
var events_url := ""
var flat := false
var error := ""
## Options of earlier versions that are accepted and do nothing (each named once at start).
var ignored: Array[String] = []
## The options gone since, kept as no-ops so a saved command still launches.
const RETIRED := {"--dot-ratio": "every build gets its dot now"}


static func parse(arguments: PackedStringArray) -> Cli:
	var options := Cli.new()
	var index := 0
	while index < arguments.size() and not options.error:
		var flag := arguments[index]
		index += 1
		if flag == "--fullscreen":
			options.fullscreen = true
		elif flag == "--flat" or flag == "--tree":
			options.flat = true
		elif flag == "--hide-private-names":
			options.hide_private_names = true
		elif RETIRED.has(flag.get_slice("=", 0)):
			options.ignored.append(flag.get_slice("=", 0))
			if not flag.contains("=") and index < arguments.size() and not arguments[index].begins_with("--"):
				index += 1
		elif index >= arguments.size() or arguments[index].begins_with("--"):
			options.error = "%s needs a value" % flag.get_slice("=", 0)
		else:
			options._assign(flag, arguments[index])
			index += 1
	if not options.error:
		options.error = options._validate()
	if not options.error:
		options._derive_feeds()
	if not options.error and options.token_file:
		options.error = options._read_token()
	return options


## One port serves everything: with `--url` alone, the fleet feed, the control server and the event
## feed are that server's `/fleet`, `/control` and `/events` (a flag given on its own wins).
func _derive_feeds() -> void:
	if url.is_empty():
		return
	var base := url.rstrip("/")
	if fleet_url.is_empty():
		fleet_url = base + FLEET_PATH
	if control_url.is_empty():
		control_url = base + CONTROL_PATH
	if events_url.is_empty():
		events_url = base + EVENTS_PATH


static func resolve_file_path(path: String) -> String:
	return path if path.is_absolute_path() else OS.get_environment("PWD").path_join(path)


func is_token_sent_unencrypted() -> bool:
	var host := url.trim_prefix("http://").get_slice("/", 0)
	if not host.ends_with("]"):
		host = host.left(host.rfind(":")) if ":" in host else host
	return token != "" and url.begins_with("http://") and host not in LOCAL_HOSTS


func _assign(flag: String, value: String) -> void:
	match flag:
		"--file":
			file = value
		"--url":
			url = value
		"--token":
			token = value
		"--token-file":
			token_file = value
		"--speed":
			speed = _read_positive_number(flag, value)
		"--poll":
			poll = _read_positive_number(flag, value)
		"--banner":
			banner = true
			dect = value
		"--fleet-url":
			fleet_url = value
		"--fleet-poll":
			fleet_poll = _read_positive_number(flag, value)
		"--control-url":
			control_url = value
		"--control-poll":
			control_poll = _read_positive_number(flag, value)
		"--events-url":
			events_url = value
		"--size":
			size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			if "%dx%d" % [size.x, size.y] != value or size.x < 1 or size.y < 1:
				error = "--size needs WIDTHxHEIGHT, for example 1280x800"
		_:
			error = "unknown option %s" % flag.get_slice("=", 0)


func _read_positive_number(flag: String, value: String) -> float:
	var number := value.to_float()
	if not value.is_valid_float() or not is_finite(number) or number <= 0.0:
		error = "%s needs a number above 0" % flag
	return number


func _validate() -> String:
	if file.is_empty() == url.is_empty():
		return "exactly one of --file or --url is required"
	if token and token_file:
		return "--token and --token-file are exclusive"
	if (token or token_file or hide_private_names) and not url:
		return "--token, --token-file and --hide-private-names require --url"
	if url and not RegEx.create_from_string("^https?://[^/?#@]+(/[^?#@]*)?$").search(url):
		return "--url needs http:// or https:// and a host, without user, query and fragment"
	if fleet_url and not RegEx.create_from_string("^https?://[^/?#@]+(/[^#@]*)?$").search(fleet_url):
		return "--fleet-url needs http:// or https:// and a host, without user and fragment"
	if control_url and not RegEx.create_from_string("^https?://[^/?#@]+(/[^?#@]*)?$").search(control_url):
		return "--control-url needs http:// or https:// and a host, without user, query and fragment"
	if events_url and not RegEx.create_from_string("^https?://[^/?#@]+(/[^?#@]*)?$").search(events_url):
		return "--events-url needs http:// or https:// and a host, without user, query and fragment"
	return ""


func _read_token() -> String:
	token = FileAccess.get_file_as_string(resolve_file_path(token_file)).strip_edges()
	if token.is_empty():
		return "Cannot read --token-file %s or the file is empty" % token_file
	return "Multiple lines in --token-file %s" % token_file if "\n" in token else ""
