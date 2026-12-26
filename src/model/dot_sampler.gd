# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name DotSampler
extends RefCounted
## Chooses which builds of an evaluation get a dot, so a huge evaluation doesn't flood the screen:
## one dot per `ratio` builds, picked by a stable hash of the build id, so the same builds get the
## dots on every run. In auto mode the ratio steps up with the number of builds the evaluation has
## shown so far; every ratio divides the next, so thinning only removes dots and never adds any.

const AUTO := 0
const TIERS := [[1000, 1], [50000, 100]]
const AUTO_MAX := 1000

var ratio := AUTO


## "auto" or a whole number above 0; -1 for anything else.
static func parse(value: String) -> int:
	if value == "auto":
		return AUTO
	return value.to_int() if value.is_valid_int() and value.to_int() > 0 else -1


static func auto_ratio(seen: int) -> int:
	for tier in TIERS:
		if seen <= tier[0]:
			return tier[1]
	return AUTO_MAX


static func admits(build_id: String, ratio_now: int) -> bool:
	return ratio_now <= 1 or build_id.hash() % ratio_now == 0


static func describe(ratio_now: int) -> String:
	return "1 dot = %d build%s" % [ratio_now, "" if ratio_now == 1 else "s"]


func ratio_for(seen: int) -> int:
	return auto_ratio(seen) if ratio == AUTO else ratio
