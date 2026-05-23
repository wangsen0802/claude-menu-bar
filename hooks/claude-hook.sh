#!/bin/bash
# hooks/claude-hook.sh
#
# Claude Code Menu Bar integration hook script
# Configure in Claude Code settings.json hooks section
#
# Usage:
#   Event type via $CLAUDE_EVENT environment variable
#   Data via stdin JSON

set -euo pipefail

# Get event type from env var or script name
EVENT="${CLAUDE_EVENT:-$(basename "$0" .sh)}"
SESSION_DIR="$HOME/.claude-menu-bar/sessions"
mkdir -p "$SESSION_DIR"

# Read stdin
INPUT=$(cat || true)

# Get PID (hook is child of Claude Code, PPID is Claude Code PID)
PID="${PPID:-$$}"

# Get TTY correctly using ps (tty command doesn't work in hook context)
TTY=$(ps -o tty= -p "$PID" 2>/dev/null | tr -d ' \n')
if [ -z "$TTY" ] || [ "$TTY" = "??" ]; then
    TTY="unknown"
fi

TIMESTAMP=$(date -u +%Y-%m-%dT%H:%M:%SZ)

# Extract tool info from stdin JSON
TOOL=$(echo "$INPUT" | jq -r '.tool_name // empty' 2>/dev/null || echo "")
DETAIL=""

if [ -n "$TOOL" ]; then
    DETAIL=$(echo "$INPUT" | jq -r '
        .tool_input.command //
        .tool_input.file_path //
        .tool_input.content //
        empty
    ' 2>/dev/null || echo "")
fi

# Set status based on event type
case "$EVENT" in
    "pre-tool-use"|"PreToolUse")
        STATUS="waiting"
        ;;
    "post-tool-use"|"PostToolUse")
        STATUS="working"
        ;;
    "stop"|"Stop")
        STATUS="idle"
        ;;
    "notification"|"Notification")
        STATUS="working"
        ;;
    *)
        STATUS="working"
        ;;
esac

# Get working directory
CWD=$(pwd 2>/dev/null || echo "")

# Write session file — empty strings become null
jq -n \
    --argjson pid "$PID" \
    --arg tty "$TTY" \
    --arg status "$STATUS" \
    --arg tool "$TOOL" \
    --arg detail "$DETAIL" \
    --arg cwd "$CWD" \
    --arg updatedAt "$TIMESTAMP" \
    '{
        pid: $pid,
        tty: $tty,
        status: $status,
        tool: ($tool | if . == "" then null else . end),
        detail: ($detail | if . == "" then null else . end),
        cwd: ($cwd | if . == "" then null else . end),
        updatedAt: $updatedAt
    }' > "$SESSION_DIR/${PID}.json"

# Cleanup on exit events
if [ "$EVENT" = "cleanup" ] || [ "$EVENT" = "exit" ]; then
    rm -f "$SESSION_DIR/${PID}.json"
fi
