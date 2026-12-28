<h1 align="center">Gradjöng</h1>

<p align="center"><b>Gradient CI, live in 3D.</b> Every evaluation, build and cache push as a body in orbit.</p>

<p align="center">
  <a href="https://github.com/wavelens/gradient">⚙️ Gradient</a>
  •
  <a href="https://wavelens.github.io/gradient">📖 Documentation</a>
  •
  <a href="https://matrix.to/#/#gradient-ci:matrix.org">💬 Matrix Chat</a>
</p>

https://github.com/user-attachments/assets/bd733d97-fd8b-4439-b880-04387ba1e073

A Godot view of a [Gradient](https://github.com/wavelens/gradient) instance: the server as a sun, workers on a ring around the server, evaluations and builds orbiting as cel-shaded bodies, binary caches above and proto traffic as comets. An evaluation that is building wears a breathing ring of circling sparks instead of a word; a build substituted from a cache of the instance streaks in from that cache, one substituted from elsewhere streaks in from its source's own body in the same band, a stack of platters (not a satellite) in its own colour that lights as the streak leaves (the API reports the transition, not the substitution in flight nor its source: the fleet feed names the source, see below). There is no fixed list of sources: a source gets its stack, the next colour of a palette and a two-letter glyph the first time a substitution from it is seen, keeps them for the session, and the legend behind the header lists every source seen with its count; hovering a stack lists what came from it. A build the feed has not named within 45 s (the bridge sweeps its database every 15 s and the feed is polled every 5 s) streaks in from the `unknown source` stack; a row that names it later moves the streak to its source, and the `unknown source` stack leaves once it has no streak left, or none for two minutes while the feed counts no unknown substitution of its own. A source that is a binary cache the view draws (the feed ties it to one by id, or its name is the cache's) gets no stack of its own: the cache body is the one body, streaks leave from it and light it, its facts carry the source's counts and the names that came from it, and events naming the source play on it; a source seen before its cache body or its name is folded in when they come.

## Usage

```sh
# Replay a recorded event log at 4x speed
nix run . -- --file events/1.log --speed 4

# Live view of a Gradient instance
nix run . -- --url https://gradient.example.com --token-file token.txt --poll 5

# Live view through a local bridge that also serves the fleet band, the controls and the event feed on one port
nix run . -- --url http://127.0.0.1:3301 --token-file token.txt

# Godot editor binary instead of the release build
nix run .#gradjoeng -- --file events/1.log
```

## Options

| Flag | Default | Description |
|---|---|---|
| `--file FILE` | | Event log to replay; exclusive with `--url` |
| `--url URL` | | Gradient instance to stream events from; through a bridge that serves the fleet feed, the control server and the event feed beside the Gradient API, this one URL is enough: they default to `<url>/fleet`, `<url>/control` and `<url>/events` |
| `--token-file FILE` | | File containing the API token, exclusive with `--token`; see [API Key](#api-key) |
| `--token TOKEN` | | API token, for `--url` only. Prefer `--token-file`, since other users on the computer can see it in the process list. |
| `--hide-private-names` | off | Show only the names of public projects and caches when `--url` is present. |
| `--poll SECONDS` | `5` | Interval for worker load and network polling |
| `--speed SPEED` | `1` | Replay speed of `--file` |
| `--size WxH` | `1280x800` | Window size |
| `--fullscreen` | off | Start in fullscreen |
| `--banner DECT` | hidden | "See your Nix Flake building" banner with Matrix and Dect number after idle time; `""` omits the Dect |
| `--fleet-url URL` | off | JSON feed of a Slurm fleet, shown as a band under the Gradient view; see [Slurm fleet view](#slurm-fleet-view) |
| `--fleet-poll SECONDS` | `5` | Interval for the fleet feed |
| `--control-url URL` | off | A control server for the fleet, whose ARMED state the header shows; see [Control server](#control-server) |
| `--events-url URL` | off | The operator's event stream, merged into the headline feed and played as effects on the bodies it names; see [Event stream](#event-stream) |
| `--control-poll SECONDS` | `5` | Interval for the control server's state |
| `--flat` (or `--tree`) | remembered | Start in the tree view; see [Tree view](#tree-view) |

## Live Data

With `--url`, Gradjöng reads:

- `api/v1/metrics/events`: event stream
- `api/v1/board/workers`: connected workers, their names and worker color by CPU load (green-blue-red, unstable at 90%+)
- `api/v1/board/network`: average worker throughput (`UTIL`)
- `api/v1/board/jobs/dispatched` and `api/v1/board/jobs/pending`: names of evaluations and exec jobs, the evaluation of a build job or an upload and the evaluations that are still active
- `api/v1/caches`: caches of the key owner, idle ones included

## API Key

Set up live view with an API key. Create the key as a Gradient superuser in `Settings -> API Keys`. Set `readSuperuser` on the key and leave out any project or cache pin. Without this permission, Gradjöng can't read the event stream. All Gradjöng requests are read requests, so the key doesn't need `writeSuperuser`. To see the name of a cache, the key needs `viewCache` and the key owner needs membership in that cache. Gradjöng shows other caches by ID. API keys get a single check at startup. Rejected keys make Gradjöng exit and print the missing permissions.

Gradjöng can display cache and protocol traffic only for the connected instance when several server instances run.

## Dots per build

Every build of an evaluation is a dot orbiting it.

A dot is fully visible while its build is active (queued, building, retrying) and stays once the build has finished, until its output is stored: when the fleet feed reports the build's output in a binary cache of the instance (its `cached` rows, the Gradient database's own record of a signed cached path of the derivation's outputs, polled with the fleet state), the dot, once it has fallen into its evaluation, flies into the binary cache that holds it (the row names the cache; the cache lights up and sparks as it lands) and leaves the scene and the list, while the evaluation's counts stay exact; a substituted build's dot, or one stored in a cache the view does not show, fades out where it is instead. A finished dot whose output is not stored stays until its state changes; a build that becomes active again (a retry) gets its dot back at full strength.

## Header

The header is a compact box in the top-left corner titled `Greydient`, with one short row per fact an operator needs at a glance, label and value in two aligned columns: `ops` (`ARMED Ns`, `HOLD`, `ALERT ×N`, shown while a control server reports one of them), the fleet per pool (one tile per host in its state's colour, then `arm  3 up · 2 busy · 1 drained`), `evals` in flight, the newest evaluation's `builds` (building, queued, failed), `mq` depth and `disk` worst node when a control server reports them, the `link` state and the clock. Hovering the box shows the legend (what a moon shows).

## Slurm fleet view

With `--fleet-url`, Gradjöng adds a band along the bottom for the build fleet behind the workers, for example a Slurm cluster. The band is a one-line strip by default: the title, a badge per host state present (a square in the state's colour and the count), the running jobs as a puck with the count and the pending ones as a hollow dot with theirs, the jobs started and finished per minute as `+N −N` with a sparkline of the running count, then a `details` toggle and the feed's heartbeat dot; hovering the strip says the counts in words. The host tiles show under the strip only with the details open: `b` cycles the band through strip, details and hidden, and a click on `details` opens or closes the tiles. Every host is a tile, hosts sit in one row per architecture, the tile color is the host state (idle, allocated, mixed, drain, down), the bar at its foot is the share of allocated CPUs, and every running job on the host is a puck. Hovering a puck shows the job, its host and its elapsed time and, when the feed knows, the derivations the job builds right now (`building now:`) or started last (`last started:`), capped with `+N more`, or `no build running` with the size of the job's log; when nothing builds, the feed's `activity` line says what the job does instead (`copying in: …`, `substituting: …`, `fetching: …`, `waiting for its output`). Every hover is a bounded panel: a list shows one item per row (at most 12, then `+N more`), a long row wraps, and a tooltip never runs past 20 rows. Hovering a tile shows the host, its state and its CPUs and, when the feed knows, its activity and what the host builds now (`building now:`) or built last (`built last:`), so short-lived jobs still leave a trace. Running jobs pulse, a tile glows for a few seconds after its load changed, and drained or down hosts are dimmed. The strip meters jobs started and finished per minute from consecutive polls, and its heartbeat dot blinks on every answer of the feed, with the feed's age in words only while something is wrong; after three missed polls the dot goes grey and the age reads `stale`, and while the feed fails to answer it reads `reconnecting Ns` in red. When the feed itself says its snapshot is old (a bridge keeps its last good poll in service while the controller is slow to answer, and says so with `stale`, `stale_s`, `stale_since` and `last_error`), the status reads `fleet stale Ns` in a calm tone, the header gets a `feed` row with the same words, the tiles and the moons dim to the last known state instead of vanishing, and the feed carries one line when the fleet feed goes stale and one when it is live again, never a line per poll; `feed error` in red is kept for a feed that answers with nothing to show. `f` hides and shows the band. The band works with `--file` replays too.

The same hosts also orbit the server as moons, one ring per pool (`arch`) between the evaluation orbits and the worker ring: a moon's size follows its CPU count, it glows while a job runs or a build is live on it and dims when idle, its lit fraction is its allocated CPU share (or `disk_pct`, 0-100, when a node carries it), a drained host is a dark moon and a down host a cracked one, and a mote circles the moon per running job. Each moon is a shaded world that turns: the hosts of every other pool ring are rocky moons with bowl craters whose rims catch the light, the pools between them icy moons with long ridged cracks, every host with its own surface, the pool's colour in the soil and glowing on the lit limb. Hovering a moon or a mote shows the tile's or the puck's tooltip; a click selects the host (a second click clears it). `m` hides and shows the moons.

When the feed names the fleet's topology, a host leaves its pool ring and orbits the Gradient worker that dispatches into its partition instead (the workers keep orbiting the server), moving over in a few seconds; a partition whose dispatcher the view has no body for keeps the pool ring. A worker's orbit is wide and widens with every moon on it, but never takes more than 42% of the distance to the nearest other worker, so a twelve-node ring stays clear of its neighbours. The camera, the highlight, the list and the facts follow the moon wherever it is: a node's facts name its partition and dispatcher and the partition's autoscale numbers, a dispatching worker's facts its partition with the node count and the same numbers, an exec host's its gate's. The snapshot carries the topology as references to workers (a worker id, the first 8+ characters of one, a worker's name, or a regular expression on the name, case aside) and the gates' numbers per partition and per host:

```json
{
  "topology": {"dispatchers": {"batch": {"worker": "^builder-"}}, "exec_hosts": {"host-1": {"worker": "0123456789abcdef"}}},
  "autoscale": {"slurm": {"known": true, "stale": false, "age_s": 12, "error": "", "entries": {"batch": {"target": 3, "replicas": 3, "busy": 1, "usable": 3, "pending_jobs": 0, "pending_cpus": 0, "need": 1, "min": 0, "max": 12, "hold_target": null, "hold_until": 0, "paused": false, "last_decision": "batch steady"}}},
                "exec": {"known": false, "stale": false, "age_s": -1, "error": "no state file yet", "entries": {}}}
}
```

A reference that matches two workers names none. `known` false, `stale` true or a non-empty `error` is shown with the numbers (or in their place) as `gate: …`; an entry named `gate` is the gate's own heartbeat and is skipped.

The feed is a plain `GET` that answers a JSON snapshot, without authentication, so keep it on localhost or behind a tunnel. A bridge can produce it from `sinfo -N` and `squeue` on the controller:

```json
{
  "polled_at": "2026-01-01T12:00:00Z",
  "label": "lab",
  "error": "",
  "stale": false, "stale_s": 0, "stale_since": "", "last_error": "",
  "cached": [{"build": "db-42", "derivation": "d-7", "at": "2026-01-01T11:59:00Z", "cache": "main"}],
  "nodes": [{"name": "node-1", "arch": "x86_64", "partition": "batch", "state": "mixed", "cpus_alloc": 8, "cpus_total": 16, "jobs": ["42"]}],
  "jobs": [{"id": "42", "name": "Nix Build - <hash>-hello-1.0.drv", "partition": "batch", "node": "node-1", "state": "running", "elapsed_s": 125, "user": "ci",
            "building": ["hello-1.0", "zlib-1.3"], "building_more": 0, "building_kind": "live", "log_bytes": 20480}]
}
```

A feed that answers with no node at all makes the header's fleet row and the band say `no nodes in the fleet` (with `pools scaled to 0` when the gate's numbers put every partition's target at 0); `waiting for feed` is only for a feed that has not answered yet. `state` may carry Slurm spellings such as `draining` or `idle*`; `arch` groups the rows; `jobs` on a node or `node` on a job links the pucks; `label` names the fleet in the header; a non-empty `error` is shown in red. `building` lists what a job builds, `building_kind` says whether those build now (`live`) or started last (`recent`), `building_more` counts names left out and `log_bytes` is the size of the job's log; a job without `building` only shows its name. A node may carry `building`, `building_kind` and `building_more` the same way for what the host builds or built last. `activity` (free text) and `activity_kind` (`copying`, `substituting`, `fetching`, `waiting`, `error`) on a job or a node describe what happens while nothing builds. `merge_queues`, when the bridge serves them, list the GitHub merge queue of every GitHub-connected project, one row each: `project`, `project_display`, `repo` (`owner/name`), `repository`, `branch`, `label`, `tasks` (the tasks that point at the repository), `known` (read at least once), `total`, `polled_at`, `age_s`, `error`, and `entries` in queue order, each with the pull request (`number`, `title`, `url`, `author`, `branch`, `draft`), the entry (`state`: `QUEUED`, `AWAITING_CHECKS`, `MERGEABLE`, `LOCKED`, `UNMERGEABLE`, and its `word`; `enqueued_at`, `age_s`, `eta_s` (-1 unknown), `jump`, `solo`, `stack` as `2/5`, `head`), its `checks` (`state`, `failed` names, `pending`, `passed`, `total`) and the `task`, `task_id` and `evaluation` the pull request ties to (a task whose name carries the PR number, and its last evaluation); the console joins each entry to the evaluation it stands for by that id, else by the task. Unknown fields are ignored.

## List

`l` opens the list of every selectable body at the left edge: the server, the Gradient workers, the fleet's slurm nodes, the evaluations, the merge queues the fleet feed serves (one per GitHub-connected project: its depth as the state, the head entry as the detail), the caches and the substituter beacons, one row each in an aligned grid with the kind's glyph in the body's colour (a sun, a ring with a body on it, a crescent, a body with its orbit, a stack, a beacon, a dot), its kind, name, state and a one-line detail (jobs, cpu, build counts, the last substitution). Builds join the list only while a filter narrows them, at most 200 at a time, so thousands of dots never flood it. Typing filters (every word must appear in the row; `kind:moon` keeps one kind), `↑`/`↓` move the cursor (`j`/`k` once `Tab` has left the box, `/` returns to it), `Enter` or a click on a row locks the camera on that body and makes it the highlighted one (a moon also becomes the control server's node), `Esc` closes. While the controls panel or the list is open, and always in the tree view, the picked body (the one under the pointer, the list's row, or the one the camera follows) wears an animated marker: a ring of four turning ticks with a breathing inner ring and glow; the server the camera rests on when nothing is picked wears none, and the bare view (no panel open) shows no marker.

## Control server

With `--control-url`, Gradjöng polls a control server, a separate local service that holds the operator actions for the fleet (drain or resume a host, delete its pod, cancel a job, hold the cluster) behind an ARMED toggle. The header's `ops` row shows what it reports: `ARMED Ns` while the toggle is on, `HOLD` while the cluster is held. There is no dry-run mode: every control runs for real, so point the server at a cluster that may take it. A click on a fleet moon, or on the host's tile in the fleet band, names that host to the server as the selected node (`POST /control/select {"node": ...}`). A control of a dispatching worker or an exec host names that worker first (`POST /control/select {"kind": "worker", "id": ..., "name": ...}`), and the server answers which role it took it as. The server is reached over plain HTTP without authentication, so keep it on localhost or behind a tunnel.

`c` opens the controls panel at the right edge: the ARMED badge (`SAFE` while the toggle is off), a header that names what is highlighted (the body under the pointer, else the followed one; with nothing highlighted it says what can be) with that body's read-only facts (every body gets a drawn card instead of fact lines. The exec job's: the program's name in its state's colour, its state, the worker it runs on, its evaluation, its guest lit while it runs. A binary cache's: its name with what it stored and served, its activity as a dot, a pip per build stored here this session (the ones still flying in counted on), a pip per build the feed's window says is stored here, a pip per substitution served from here, a pip per evaluation uploading here, the names fetched from here in the tooltip. An evaluation's: its name in its phase's colour with the phase and the build count, the finished share as a bar (red once a build failed), a pip per active, queued, good and bad build, a square per shard with how many ended, the evaluating worker as a dot, a pip per cache uploaded to, and how long it has been quiet as a bar filling towards its fade. An evaluation that stands for a queued pull request (the feed's `merge_queues` name its task or its evaluation) also gets a `queue` pip in the entry's state colour (a square for a stacked entry) with the pull request, its place and its state, and the queue's card under its own with that entry outlined. A merge queue's (a body of its own, listed under `l`): the project in the head entry's colour with the depth and the branch (SELECTED while the server holds it, NO READ before the feed read it), the lane: a tile per entry in queue order in its state's colour (merging blue, ready green, checks amber, queued, stuck red; a stacked entry marked), a bar per entry at the head (full while merging, the checks that ended or the time queued against the estimate while checks run, a sliver queued, none stuck; the state's word and the estimate as the value), the head's failing checks as red squares and its running ones as amber dots, and the feed's read as a dot (fresh, stale, or the error); every tile, bar and pip opens a hover box with the entry's facts (the pull request, its place and flags, how long queued and the estimate, its checks by name, who and from which branch, the evaluation or task it stands for), and the tooltip lists every entry. A build's: its name in its state's colour with the state, the state as a dot, its evaluation as a pip in that evaluation's phase colour, the worker it runs on as a dot in the worker's link colour with the time on it (or that it sits in its evaluation), and its output as a dot: stored in which cache, streaking in from a substituter, or not stored yet; once the healer has judged it, a heal pip in the decision's colour with the verdict (`infra · retried`, `not infra`, `denied`, ...) and the signature as the tooltip, as an exec job's card gets. A substituter's (a source with a stack of its own in the cache band): its name in its own colour with what kind of source it is, this session's streaks against the feed's count as a bar, a pip per streak, the names fetched last as badges, when the last streak came as a dot, the whole recent list in the tooltip. The server's: its name and counts, the link as a dot, a pip per worker in its link state's colour, a pip per evaluation in its phase's colour, the builds as a bar of the building share with the counts, a pip per cache. The HEAL group on the server is drawn as a card too, in place of its lines: HEAL in the mode's colour (green live, amber observe, red off or with the breaker open) with the rule and deny-list counts and the mode as the badge, the hour's retry budget as a bar (amber past half, red when spent), the breaker as a dot with its count or its end, a pip per recent decision in its action's colour (green retried, red a failed retry, accent would retry, amber skipped, dim not infra, purple denied; a square for one the operator fired) with the hour's counts, the last pass as a dot (fresh, stale or in error, with how many retries it still watches), a RUNNING badge while a smart retry runs, and the decisions' words in the tooltip. The node's: its caption, a cpu bar, a pip per job, the disk bar, its partition's hosts as tiles with it outlined, the gate's slots with the target tick and min mark, the pending queue, HOLD / PAUSED badges when set, and the newest inspect as a dot with the server's lines in the tooltip. The worker's: its caption with what it dispatches to or the exec host it is, the link as a dot, cpu and network bars, a pip per build in its state's colour, a square per exec guest, and its gate's rows: a dispatcher's partition hosts and slurm gate, an exec host's state, work, evaluations in flight, open attempts and HOLD / UNSATISFIABLE badges. The groups' text lines and the jobs title give way to a card), then only the controls of that kind of body: a fleet host shows the fleet's group (its live lines and a plain button per control with its key first; a host under the pointer is selected on the server before its control arms), a worker shows the groups for its role in the fleet (a dispatching worker the scaling group: the partition's target, replicas, busy and usable nodes, pending jobs and CPUs, min, max, hold and paused flag, with target +1/-1 under a hold, set min, set max, pause and resume the gate, release the hold; an exec host its host group: the host's state, work, open attempts and idle time, with start, stop, hold and release) and the groups for every worker, an evaluation shows the EVALUATION group (`I` summary of the failed builds, `R` retry as a new evaluation, `K` abort), a build the BUILD group (`R` re-queue, `K` abort, `S` smart retry: the healer reads the log, classifies the failure and re-queues it only for an infrastructure failure; its log streams into the output pane by itself, so there is no log read), an exec job (a lit guest moon: the program `gradient run` launched on an exec worker, hoverable and listed like any body) the EXEC JOB group (`I` show, `V` the whole log, `K` cancel, `S` smart retry the same way), its log tailed into the output pane like a build's every Gradient worker the WORKER group (`I` metrics, `V` check connection) and the server the SERVER group (`I` status, `V` the registered workers, `S` storage, `T` the admin tasks at once; behind ARMED `P` pauses dispatch (instance drain on), `R` resumes it, `Z` runs a garbage collection, `X` restarts the server pod) and the HEAL group, the smart-retry healer that watches failed builds and exec jobs and re-queues the ones a known infrastructure signature explains (`H` its status, `L` its rules and deny-list, `D` its recent decisions; behind ARMED `O` pauses it into observe mode, where it only says what it would retry, and `G` resumes it live), each run by the Gradient CLI on the control server's host with its own saved login, the reads at once and the changes behind ARMED; a kind the server has no controls for yet says `no actions yet`, the jobs on the highlighted node (a drawn tile each: the state's glyph in its colour, the job's id, state and elapsed time, an elapsed bar against the longest job in sight (at least an hour), a pip when the fleet feed names a build the view knows, and the whole name wrapped with what the job builds or does; a tile lights under the pointer and the server's selected one is outlined; every drawn glyph on a card (a bar, a pip, a tile, a badge, a dot, the caption) and every job tile gets a hover box after a third of a second: a few short lines with the facts behind it (the host behind a pool tile, the job behind a pip, the build behind a build pip, the slot's owner and the gate's numbers, the queue's jobs, the names fetched from a source), drawn beside the panel so it never covers the controls, following the glyph while the pointer stays; the tile under the keyboard cursor shows its box the same way; a clipboard glyph on every card copies the body's id (the build's, the evaluation's, the exec job's, the worker's, a host's or cache's name, the slurm job's id with its whole name), two on the output pane copy its whole text or the page in view (the tail of a followed log), one in the confirm box copies the command the control runs, and a click on a hover box copies its lines; the glyph flashes green with a check mark once copied, and `y` copies the shown card's id; a click, or Up/Down and Enter, selects the job on the server and follows that build, so its card, controls and log stream show; the selected job gets a card under the tiles: state, place, user, what it builds, its activity, its log's size) and the server's trouble; the key hints sit under the title. Nothing runs on one press. A control's key (or its button) arms it: the server answers with its own confirm text and the exact command the second press runs, and the panel shows both in a confirm box with a countdown. The same key again, the FIRE button, or Enter in the reason line fires it within the window; `Esc`, CANCEL or another control's key drops it. `a` toggles ARMED; a control that changes something stays disabled (with the reason as its tooltip) while ARMED is off or nothing fitting is selected. The server's refusals and the fire's acknowledgement appear as a notice line. The fired control's outcome sits right under its button: `running… N s` while the server works (the state is polled every second meanwhile), then the server's `RESULT` line for it (red when it failed); a refusal, or a key pressed on a control the server holds back, puts the server's words there at once. Each of these also joins the feed. The panel is as tall as its content, at most the window's height above the fleet band; taller content scrolls (the mouse wheel, PageUp/PageDown, Home/End), the confirm box of an arm and the outcome of a fire scroll into view by themselves, every line wraps at the panel's width, a button clips its caption (the whole text in its tooltip) and an outcome shows at most three lines: the whole answer lands in the output pane under the controls (`GET /control/result?control=<id>&target=<target>`, the server's full text of that answer), a scrolled box with a caption row (a state tile, the name, the line count) that `[` and `]` page. The same pane follows a highlighted build's log while the panel shows: the bridge that serves the fleet feed tails it (`GET /log/build/<uuid>?since=N` on the feed's base, answering `{kind, id, from, cursor, text, truncated, done, error, lines}`; the console's bearer goes along) and the pane shows it as it grows, live, then done or failed; a fired control's answer takes the pane until the highlight moves. `i` on a fleet host inspects its worker pod, and the facts under the panel's header then carry the server's lines under `inspected <time>:` (the pod's phase and readiness, restarts, age, node, image, nix-daemon probe and newest event).

`GET /control/state` answers JSON like:

```json
{
  "armed": true, "armed_for": 170.0, "cluster": "lab",
  "hold": false, "hold_mismatch": false, "busy": null, "action": "", "result": "",
  "selected": {"kind": "node", "id": "node-1", "name": "node-1", "role": "", "node": "node-1", "job": ""},
  "nodes": [{"name": "node-1", "state": "idle", "reason": "none", "partition": "batch"}],
  "jobs": [{"id": "42", "partition": "batch", "state": "RUNNING", "elapsed": "1:00", "node": "node-1", "name": "job", "user": "ci"}],
  "groups": [{"id": "fleet", "title": "FLEET", "lines": ["1 nodes: 1 idle", "1 running · 0 pending"],
              "controls": [{"id": "drain", "key": "D", "label": "drain node", "needs": "node", "two_press": false, "mutates": true,
                            "reason": true, "elevated": false, "enabled": true, "hint": "", "armed_left": 0.0}]}],
  "results": [{"seq": 1, "at": "11:00PM", "text": "ARMED on for 180 s"}], "log_seq": 1,
  "inspections": {"node-1": {"node": "node-1", "at": "10:58PM", "ok": true, "summary": "✓ node-1: Running · 0 restarts · 3h 2m · has nix-daemon",
                             "lines": ["pod w-node-1: Running · ready · 0 restarts · 3h 2m", "has nix-daemon"]}},
  "poll_error": ""
}
```

`selected` is the one body the server holds (a node, a job, a worker, an evaluation or a build): every select replaces it, so nothing is ever selected alongside anything else; the console selects the highlighted body itself before an action that needs it, and a card's SELECTED badge or a job row's marker shows what the server holds. `armed_for` counts the toggle's seconds down; `groups` carry the controls with the key each one answers to, what it `needs` selected (`node`, `job` or nothing), whether the server arms it on a first press and runs it on a second (`two_press`), whether it changes anything (`mutates`, needs ARMED), whether its fire carries a `reason` (with `prompt`, the text line asks for that instead: a number of nodes, minutes of hold), and whether it may run now (`enabled`, else `hint` says why not); a group's `kind` (`moon` when absent, `worker`, `evaluation`, `build`) says which body's controls they are and a worker group's `role` (`dispatcher`, `exec_host`) which workers; `needs` may also be `partition` or `exec_host` for those; `selected` may carry the worker the server holds (`kind`, `id`, `name`, `role`); `results` are the newest log lines, each with its `seq` (`log_seq` is the newest); `inspections` hold the newest inspect of each host (`at`, `ok`, `summary`, `lines`); `heal`, when the server runs a smart-retry healer, carries its numbers: `enabled`, `mode` (`live` or `observe`), `present` (whether its state exists), `budget` (`used`, `per_hour`, `left`), `breaker` (`open`, `until` as unix seconds, `consecutive`, `threshold`), `counts` for the hour (`retried`, `skipped`, `noted`, `denied`), `pass_age` (seconds since its last pass), `pass_error`, `watch` (retries it still watches), `rules`, `deny`, `busy` (the smart retry running now), `decisions` (the newest, oldest first: `kind`, `id`, `name`, `verdict`, `sig`, `action`, `why`, `at`, `by`) and `verdicts` by `<kind>:<id>` (`verdict`, `action`, `sig`, `at`; a build by its derivation build id, an exec job by its id). Unknown fields are ignored.

## Link outages

Every poll of the API and of the fleet feed is watched: a request that receives nothing for 12 seconds is dropped, a failed path waits 1 second before its next try and doubles the wait up to 30 seconds, a path that answered slowly is polled less often, and the first success resets all of it. While the polls fail, the telemetry readout in the top right reads `RECONNECTING Ns` with a red dot, and after 30 seconds of that the event stream is dropped and reconnected so it comes back as soon as the link does. The animation never waits on the network.

When no headline has arrived yet, or the newest one is a minute old, the bottom line of the headline feed says `no headlines yet` or `quiet for 3m`, so a quiet instance never looks like a missing feed. The feed shows as many of its newest lines as fit between the header box and the fleet band (or the window's bottom): when the lines wrap beside an open list the oldest are hidden first, and the newest line always shows; the traffic feed at the right fits the window the same way.

## Controls

## Event stream

With `--events-url` (or `--url` through a bridge that serves it), Gradjöng follows the operator's event stream: a feed of `{seq, ts, tag, text, class, refs}` lines, polled with `?since=<last seq>&wait=<seconds>` (the server may hold the poll until a newer line exists). `class` is one of `drain`, `resume`, `scale-in`, `scale-out`, `retry`, `reload`, `fail`, `ok`, `info`; `refs` names the bodies the line is about (`{kind, id}`: a `moon` by name, an `evaluation`, `build`, `worker` or `cache` by id or the start of one, a `beacon` by its name, the `sun`, or `any` for an id of unknown kind). Each line joins the headline feed at the bottom left as it comes, in its class's colour, with its clock (the timestamp's time of day) and bare tag in tight fixed columns before the text, among the server's own headlines (newest at the bottom). Every headline is led by a glyph for its class or tone: `✓` ok, `✗` fail, `▼` drain, `▲` resume, `−` scale-in, `+` scale-out, `↻` retry, `↺` reload, `·` info (the server's own headlines get `✓`, `✗` or `·`). A headline takes one line, cut with an ellipsis where it would pass the feed's width; the line under the pointer shows its whole text, wrapped at word boundaries, never inside a word, with the wrapped part hanging under the text column so the columns stay aligned (the server's headlines wrap the same way under their name column). Every line that names a body the view has plays that class's effect on the body (`BodyEffects.TABLE`, one row per class): a drain dims and shrinks it, a resume or scale-out blooms with a ring, a scale-in fades with ripples, a retry sends a flare around it, a failure flashes red and shakes, an ok pulses green, a reload is a comet pass, anything else a soft ping. The body keeps its hover and selection under the effect. The first answer (the backlog) only seeds the feed with its newest lines; lines after it play.

| Key | Action |
|---|---|
| `space` | Pause; afterwards a live view skips to the current state |
| `+` / `-` | Replay speed |
| `f` | The tree view on or off, with a glide between the two; see [Tree view](#tree-view) |
| `g` | In the tree view: show the headline and traffic feeds over the tree, or fold them away again (the `▸ g log` tab at the bottom left does the same) |
| `b` | Cycle the Slurm fleet band (with `--fleet-url`): the one-line strip, the strip with the host tiles (details), hidden; the strip's toggle (`▸ b details`, then `▾ b hide`) names the key and does the same on a click, and while the band is hidden a `▸ b fleet` tab at the bottom centre brings it back; a click on a host tile selects that host like a click on its moon |
| `m` | Show or hide the fleet moons (with `--fleet-url`) |
| `c` | Show or hide the controls panel (with `--control-url`) |
| `l` | Show or hide the list: every selectable body with a filter box; `↑`/`↓` (`j`/`k` outside the box) move, `Enter` locks the camera on the row, `Tab` leaves the box, `Esc` closes |
| `a` | Toggle ARMED (controls panel open) |
| `d` `u` `i` `x` `k` `h` … | The controls' own keys (controls panel open): arm on the first press, fire on the second within the window |
| `F11` | Fullscreen |
| `Esc` | Close what is open, topmost first: a pending arm's confirm box, then the panel opened last (the list, the controls panel, the fleet panel); with nothing open it does nothing, and it never quits |
| Drag / wheel | Orbit the camera around the body it is locked on / zoom toward it; the camera is always centred on a body (the server when none is followed) and never pans into empty space |
| Click | Follow the body under the pointer (the server, a worker, a cache, an evaluation, a build, a fleet moon); the same body again returns to the server. A followed body that leaves hands the camera to its parent (a build's evaluation) or the server, with a short glide |
| `q` | Quit |

## Tree view

`f` (or `--flat` / `--tree`) turns the solar system into a tree for technical use. The flash goes at once (no glow, comets, trails, sparks, stars or lens; plain two-tone discs in muted colours, each kind keeping its hue) and every body glides, over about a second, from its orbit into its row of one indented tree in screen space: the server at the root; under it the workers by name, each with the fleet hosts it dispatches to and its lit guests; the hosts without a dispatcher; the binary caches; the substituters; the evaluations newest first, each with its builds while they fit. Beside each body one line in the monospace face (10 px): the name in the body's colour and the facts after it in grey (a worker its role, state, cpu and jobs; a host its state, jobs and pool; a cache and a substituter what was fetched from them; an evaluation its phase and build counts; a build its state), cut with an ellipsis at the column's edge; an elbow line joins a parent to its children. The rows keep a 15 px pitch in one column; when they outgrow the room under the header (above the fleet band, between the list and the controls panel) the pitch shrinks to 11 px, then up to three columns open, and the rows past the last column are counted in a `+N more` tail; the builds are listed for the newest evaluations while they fit, and a body without a row fades out. A row that moves glides to its new place; the orbit rings, links and shards fade with the transition, and `f` again glides everything back. The headline and traffic feeds fold away as the tree opens (they slide down past the window's edge and fade in half a second), a `▸ g log` tab at the bottom left in their place: `g` or the tab unfolds them over the tree as a log to read (each feed on a dark box, every line at full strength with no fading by age and no glow, the tree's rows reflowing above the boxes) and folds them again, and they return with the solar system. The camera rests on the server while the tree shows (a click still picks a body, and the camera follows it when the system returns), the selection is untouched by the toggle, and the state is remembered in `user://gradjoeng.cfg` across runs; `--flat` starts in the tree regardless.

## Typeface

Every text element (the header, the feeds, the fleet band, the list, the controls panel, the labels in the view) is set in [Iosevka](https://github.com/be5invis/Iosevka), a narrow monospace, at compact sizes with tight spacing, so the feeds and lists show more rows and the columns stay aligned. The Nix package fetches its regular and bold faces from the upstream release (`nix/packages/iosevka-fonts.nix`; SIL Open Font License 1.1, the license installed beside the fonts) and points the binary at them with `GRADJOENG_FONT_DIR`. Outside Nix, set that variable to a directory holding `Iosevka-Regular.ttf` and `Iosevka-Bold.ttf`, or install Iosevka on the system; without either the console draws in the system monospace, laid out the same way. The headline feed keeps 14 rows and wraps long lines to its width measured in the loaded face, with the wrapped part hanging under the text column; the event stream's rows use the tight column form (`12-27 1:05AM  watch    text`).

## Development

```sh
nix develop
godot --path . -- --file events/2.log
tests/run.sh        # headless Godot tests
nix flake check
```

| Directory | Content |
|---|---|
| `src/model` | Simulation, no nodes, fully tested |
| `src/ingest` | Event sources |
| `src/view` | Per-frame 3D rendering |
| `src/shaders` | Shaders |

## Contributing

Contributions are welcome: see the [Contributing Guidelines](CONTRIBUTING.md).

## License

[MIT](./LICENSE), with license notices following the [REUSE guidelines](https://reuse.software/). Developed by [Wavelens GmbH](https://wavelens.io).
