# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_the_bridge_base_and_the_uuid_come_from_the_feed_url_and_the_body_id() -> void:
	equal(LogTail.bridge_base("http://127.0.0.1:3301/fleet"), "http://127.0.0.1:3301")
	equal(LogTail.bridge_base("http://127.0.0.1:3301/fleet/"), "http://127.0.0.1:3301")
	equal(LogTail.bridge_base("http://bridge:1/feed"), "http://bridge:1/feed", "a feed not under /fleet: the same base")
	equal(LogTail.uuid_of("01a2b5b7-0000-7000-8000-000000000001/01A2B5C5-AA60-756A-93E0-E50D07FA27A5"), "01a2b5c5-aa60-756a-93e0-e50d07fa27a5", "a build's id is evaluation/build; the uuid is lower case")
	equal(LogTail.uuid_of("01a2b5c5-aa60-756a-93e0-e50d07fa27a6"), "01a2b5c5-aa60-756a-93e0-e50d07fa27a6", "an exec job's id is bare")
	equal(LogTail.uuid_of("eval/build-7"), "", "a replay's made-up ids have no log")
	equal(LogTail.uuid_of(""), "")
	equal(LogTail.path_of("build", "u", 40), "/log/build/u?since=40")
	equal(LogTail.error_text("HTTP 404: Build not found"), "log not visible to the reading account (HTTP 404)", "a 404 is the account's sight, not a lost build")
	equal(LogTail.error_text("HTTP 403"), "log not visible to the reading account (HTTP 403)")
	equal(LogTail.error_text("HTTP 500: boom"), "HTTP 500: boom")
	equal(LogTail.error_text(""), "")


func test_documents_land_at_the_cursor_and_a_dropped_start_or_a_restart_is_told() -> void:
	var state := LogTail.fresh()
	state = LogTail.apply(state, {"from": 0, "cursor": 4, "text": "ab\nc", "done": false, "error": "", "truncated": false})
	equal([state["text"], state["cursor"], state["done"], state["polls"]], ["ab\nc", 4, false, 1])
	state = LogTail.apply(state, {"from": 4, "cursor": 6, "text": "d\n", "done": true})
	equal([state["text"], state["cursor"], state["done"], state["truncated"]], ["ab\ncd\n", 6, true, false], "the text goes on at the cursor")
	state = LogTail.apply(state, {"from": 9, "cursor": 12, "text": "xyz", "truncated": true})
	equal([state["text"], state["truncated"]], ["ab\ncd\n" + LogTail.GAP + "xyz", true], "a gap the bridge dropped is marked")
	state = LogTail.apply(state, {"from": 0, "cursor": 2, "text": "ne", "error": "HTTP 404: Build not found"})
	equal([state["text"], state["cursor"], state["error"], state["polls"]], ["ne", 2, "HTTP 404: Build not found", 4], "a tail that starts over replaces the text")
	var tail := LogTail.new()
	check(not tail.following())
	tail.follow("build", "01a2b5c5-aa60-756a-93e0-e50d07fa27a6")
	check(not tail.following(), "no bridge base: nothing to follow")
	tail.base = "http://127.0.0.1:1"
	tail.follow("build", "")
	check(not tail.following(), "no id: nothing to follow")
	tail.free()
