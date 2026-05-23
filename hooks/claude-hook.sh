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
TTY=$(tty 2>/dev/null | sed 's/.*\///' || echo "unknown")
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
        STATUS="waiting"
        ;;
    "notification"|"Notification")
        STATUS="working"
        ;;
    *)
        STATUS="working"
        ;;
esac

# Write session file
jq -n \
    --argjson pid "$PID" \
    --arg tty "$TTY" \
    --arg status "$STATUS" \
    --arg tool "$TOOL" \
    --arg detail "$DETAIL" \
    --arg updatedAt "$TIMESTAMP" \
    '{
        pid: $pid,
        tty: $tty,
        status: $status,
        tool: ($tool // null),
        detail: ($detail // null),
        updatedAt: $updatedAt
    }' > "$SESSION_DIR/${PID}.json"

# Cleanup on exit events
if [ "$EVENT" = "cleanup" ] || [ "$EVENT" = "exit" ]; then
    rm -f "$SESSION_DIR/${PID}.json"
fi
