# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Settings
extends RefCounted
## What the console remembers between runs, in a small config file in the user data directory
## (`user://`): so far only whether the flat view was on when it was last toggled.

const PATH := "user://gradjoeng.cfg"
const SECTION := "view"


## Whether the flat view is remembered on; `default` when nothing was saved yet.
static func load_flat(default: bool, path: String = PATH) -> bool:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return default
	return bool(config.get_value(SECTION, "flat", default))


## Remembers the flat view's state; false when the file could not be written.
static func save_flat(on: bool, path: String = PATH) -> bool:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value(SECTION, "flat", on)
	return config.save(path) == OK


static func forget(path: String = PATH) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
