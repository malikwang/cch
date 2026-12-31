#!/usr/bin/env bash
set -euo pipefail

script=${1:-./cch}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export CLAUDE_DIR="$tmp/claude" CODEX_DIR="$tmp/codex" KIRO_DIR="$tmp/kiro"
export CCH_CACHE_DIR="$tmp/cache" XDG_CONFIG_HOME="$tmp/config"
mkdir -p "$CLAUDE_DIR" "$KIRO_DIR" "$tmp/bin"
printf '#!/bin/sh\ncat >/dev/null\n' > "$tmp/bin/fzf"
chmod +x "$tmp/bin/fzf"
export PATH="$tmp/bin:$PATH"

index="$CCH_CACHE_DIR/index.lines"
claude="$CLAUDE_DIR/a.jsonl"
meta="$KIRO_DIR/b.json"
echo '{"type":"user","message":{"content":"alpha"}}' > "$claude"
echo '{"kind":"Prompt","data":{"content":"beta"}}' > "$KIRO_DIR/b.jsonl"
echo '{}' > "$meta"
"$script" --rebuild
grep -q alpha "$index"
grep -q beta "$index"

# Migrate a four-column cache, then exercise an ordinary incremental run.
cut -f1-4 "$CCH_CACHE_DIR/map.tsv.mtime" > "$tmp/old"
mv "$tmp/old" "$CCH_CACHE_DIR/map.tsv.mtime"
touch -t 200001010000 "$meta" "$index"
"$script" 2>"$tmp/log"
grep -q 'reused: 2' "$tmp/log"
touch -t 200001010000 "$index"
"$script" 2>"$tmp/log"
grep -q 'reused: 2' "$tmp/log"

# Metadata alone can hide a session or restore it.
sleep 0.05
echo '{"parent_session_id":"parent"}' > "$meta"
"$script"
if grep -q beta "$index"; then exit 1; fi
sleep 0.05
rm "$meta"
"$script"
grep -q beta "$index"

# An edit within one second must invalidate the cached classification.
python3 - "$claude" "$index" <<'PY'
import os, sys
path, index = sys.argv[1:]
stamp = os.stat(path).st_mtime_ns
with open(path, 'a') as f:
    f.write('{"isSidechain":true}\n')
os.utime(path, ns=(stamp, stamp + 500_000_000))
os.utime(index, ns=(stamp, stamp))
PY
"$script"
if grep -q alpha "$index"; then exit 1; fi
grep -q beta "$index"
