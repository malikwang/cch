# cch

[中文文档](README.zh-CN.md)

`cch` is a local conversation history search tool for Claude Code, Codex CLI, and Kiro CLI.
It builds a lightweight cache from local JSONL session files, lets you fuzzy-search with `fzf`, previews matching conversations, and resumes the selected one directly.

## Features

- Search Claude Code history from `~/.claude/projects`.
- Search Codex history from `~/.codex/sessions`.
- Search Kiro CLI history from `~/.kiro/sessions`.
- Filter by source with `--source claude`, `--source codex`, `--source kiro`, or `--source all`.
- Preview selected conversations in `fzf`.
- Resume directly with `Enter` or `Ctrl-R`.
- Detect Kiro and Codex sessions that are still open in another process and close the holder so the resume works instead of hanging.
- Exclude explicitly marked subagent sessions and hide noisy remaining sessions with first-message keyword and repeated-prefix filters.
- Alias a few sessions and jump straight to them with `cch @name`, or surface them with Tab.
- Rebuild or clean the cache when needed.

## Requirements

- Bash
- Python 3
- `fzf`
- `claude` CLI for Claude session resume
- `codex` CLI for Codex session resume
- `kiro-cli` CLI for Kiro session resume

Install `fzf` first if it is missing:

```bash
brew install fzf          # macOS with Homebrew
sudo port install fzf     # macOS with MacPorts
sudo apt install fzf      # Ubuntu/Debian
```

## Install

Install from the latest GitHub release without cloning:

```bash
mkdir -p "$HOME/.local/bin"
curl -fsSL https://github.com/malikwang/cch/releases/latest/download/cch -o "$HOME/.local/bin/cch"
chmod +x "$HOME/.local/bin/cch"
```

Or use the installer script:

```bash
curl -fsSL https://github.com/malikwang/cch/releases/latest/download/install.sh | bash
```

To install from source instead, clone the repository and link the executable into your PATH:


```bash
git clone git@github.com:malikwang/cch.git "$HOME/src/cch"
mkdir -p "$HOME/bin" "$HOME/.local/bin"
ln -sf "$HOME/src/cch/cch" "$HOME/bin/cch"
ln -sf ~/bin/cch ~/.local/bin/cch
```

## Usage

```bash
cch                         # search all conversations
cch bug keyword             # search all conversations with an initial query
cch -s codex keyword        # search Codex conversations only
cch -s claude keyword       # search Claude conversations only
cch -s kiro keyword         # search Kiro conversations only
cch --rebuild               # force rebuild cache
cch --clean                 # remove cache and rebuild
cch --cache                 # print cache directory
cch @work                   # resume the session aliased "work" directly
cch --aliases               # list saved aliases
cch --unalias work          # remove the "work" alias
cch --no-takeover           # refuse instead of closing a locked Kiro/Codex session
cch --no-blacklist          # show all sessions, ignoring blacklist keywords
```

## Locked Kiro and Codex sessions

`kiro-cli` takes a per-session lock while a session is open. Resuming the same
session id from a second terminal makes the TUI sit at `Initializing...`
forever: the underlying ACP layer does reject the load with
`Session is active in another process (PID N)`, but the TUI never renders that
error — it only lands in `/tmp/kiro-log/kiro-tui.log`.

Before resuming, `cch` reads the session's `.lock` file and checks whether the
recorded PID is still alive. By default it takes the session over: it asks the
holding `kiro-cli chat` process to quit (escalating to `SIGKILL` if it ignores
`SIGTERM`), removes the leftover lock, and then resumes normally. Conversation
history is flushed to the `.jsonl` store continuously, so closing the holder
does not lose anything — but any unsent input in that terminal is discarded.
Stale locks whose owner is already gone are ignored.

Pass `--no-takeover` (or set `CCH_KIRO_TAKEOVER=0`) to leave the other process
alone. `cch` then refuses, printing the holder's PID, tty and start time along
with the ways out.

Codex has the same problem with a different mechanism: it allows only one
writer per thread, so resuming a session that is still open elsewhere fails with
`thread ... already has an active writer (code -32600)`. Codex's own lock files
under `~/.codex/thread-writer-locks` are empty advisory flocks that record no
PID, so `cch` finds the live writer with `lsof` (falling back to `fuser`) on the
session's rollout `.jsonl`. By default it closes the holding `codex` process
before resuming; pass `--no-takeover` (or set `CCH_CODEX_TAKEOVER=0`) to refuse
and print the holder instead. Detection is skipped when neither `lsof` nor
`fuser` is available (the resume then behaves as before).

## Blacklist

Automated runs (sub-agent review prompts, one-off JSON instructions, etc.) leave
behind sessions you rarely want to resume. `cch` removes sessions carrying an
explicit subagent marker while it builds the index, then hides noisy remaining
sessions with manual keyword and repeated-prefix filters at display time.

Claude subagents are detected from their `subagents/` path or `isSidechain`
metadata. Codex child threads are detected from `parent_thread_id`; Kiro child
sessions are detected from `parent_session_id`. Kiro's `session_created_reason`
is deliberately not used because Kiro writes `subagent` for ordinary sessions
too.

Keywords come from two places, merged together:

- The blacklist file, one keyword per line. Lines starting with `#` are comments
  and blank lines are ignored. Default path is `~/.config/cch/blacklist`
  (override with `CCH_BLACKLIST_FILE`).
- The `CCH_BLACKLIST` environment variable, newline-separated.

Matching is a case-insensitive substring test against the session's first
message (the prompt that started it), so a keyword that merely appears later in
the conversation body will not hide an otherwise wanted session. Example
`~/.config/cch/blacklist`:

```
# hide sub-agent review sessions
Review Agent
Post-Analysis Review Agent
```

Filtering happens at display time, so editing the blacklist takes effect on the
next run without rebuilding the cache. The repeated-prefix filter also examines
the normalized first message: by default, any 64-character prefix occurring in
at least three remaining sessions is hidden. Direct skill/slash-command prompts
are exempt from this dynamic rule, while explicit subagent and manual keyword
filters still apply first. Set `CCH_DYNAMIC_PREFIX_LENGTH=0` to disable it, or
tune the length and threshold with the corresponding variables below. Pass
`--no-blacklist` to bypass both keyword and repeated-prefix filters for one run.

## Aliases

Tag the sessions you return to often and jump straight back to them.

- In the picker, press `Ctrl-A` on a session and type a name to alias it.
- Resume an aliased session directly with `cch @name` (no picker).
- Press `Ctrl-X` on a session to remove its alias.
- Aliased sessions are pinned to the top of the list and marked `★ @name`.
  Press `Tab` to toggle between the full list and an aliases-only view.
- `cch --aliases` lists saved aliases; `cch --unalias NAME` removes one.

Aliases are stored in `~/.config/cch/aliases` (override with `CCH_ALIAS_FILE`)
as `name<TAB>source<TAB>session_id`. The file is plain text, so you can edit it
by hand. An alias that points at a session no longer in the cache is reported
when you try to jump to it.

## Key Bindings

- `Enter` / `Ctrl-R`: directly resume the selected conversation.
- `Ctrl-A`: alias the selected session (prompts for a name).
- `Ctrl-X`: remove the selected session's alias.
- `Tab`: toggle the aliases-only view.

## Environment Variables

- `CLAUDE_DIR`: Claude history directory, default `~/.claude/projects`.
- `CODEX_DIR`: Codex history directory, default `~/.codex/sessions`.
- `KIRO_DIR`: Kiro history directory, default `~/.kiro/sessions`.
- `CCH_KIRO_BIN`: Kiro CLI binary used for resume, default `kiro-cli`.
- `CCH_CACHE_DIR`: cache directory, default `~/.cache/cch`.
- `CCH_SOURCE`: default source filter, one of `all`, `claude`, `codex`, or `kiro`.
- `CCH_KIRO_TAKEOVER`: set to `0` to refuse instead of closing a locked Kiro session, same as `--no-takeover`.
- `CCH_CODEX_TAKEOVER`: set to `0` to refuse instead of closing a locked Codex session, same as `--no-takeover`.
- `CCH_BLACKLIST`: newline-separated keywords; any session whose first message contains one is hidden.
- `CCH_BLACKLIST_FILE`: blacklist file path, default `~/.config/cch/blacklist`.
- `CCH_DYNAMIC_PREFIX_LENGTH`: normalized first-message prefix length for automatic repeated-prefix filtering, default `64`; set to `0` to disable it.
- `CCH_DYNAMIC_PREFIX_THRESHOLD`: number of sessions sharing that prefix before automatic filtering, default `3`.
- `CCH_ALIAS_FILE`: alias file path, default `~/.config/cch/aliases`.

## Cache

`cch` stores generated index files under `~/.cache/cch` by default. These files are derived from local conversation histories and are not required in the repository.
