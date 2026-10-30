#!/bin/bash
# Prints the Claude subscription's usage windows (utilization % and reset time) as compact JSON,
# read from Anthropic's OAuth usage endpoint with the same token Claude Code / the app uses.
# Never prints the token. Exit 1 with a one-line reason when it cannot read.
set -u
token=""
if [ -f "$HOME/.claude/limits-token" ]; then token=$(tr -d "[:space:]" < "$HOME/.claude/limits-token"); fi
[ -z "$token" ] && token="${CLAUDE_CODE_OAUTH_TOKEN:-}"
if [ -z "$token" ] && json=$(security find-generic-password -s "Claude Code-credentials" -w 2>/dev/null); then
  token=$(printf '%s' "$json" | python3 -I -c 'import json,sys; print(json.load(sys.stdin).get("claudeAiOauth",{}).get("accessToken",""))' 2>/dev/null)
fi
if [ -z "$token" ] && [ -f "$HOME/.claude/.credentials.json" ]; then
  token=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get("claudeAiOauth",{}).get("accessToken",""))' "$HOME/.claude/.credentials.json" 2>/dev/null)
fi
[ -z "$token" ] && { echo "no Claude token found (~/.claude/limits-token, CLAUDE_CODE_OAUTH_TOKEN, keychain, ~/.claude/.credentials.json); see _pipeline/limits.md section 6"; exit 1; }
body=$(curl -sS --max-time 15 "https://api.anthropic.com/api/oauth/usage" \
  -H "Authorization: Bearer $token" -H "anthropic-beta: oauth-2025-04-20" -H "Accept: application/json") || { echo "usage request failed"; exit 1; }
printf '%s' "$body" | python3 -I -c '
import json,sys,datetime
d=json.load(sys.stdin)
if not isinstance(d,dict) or "error" in d: print("usage error:", json.dumps(d)[:200]); sys.exit(1)
out={}
src=d.get("rate_limits") if isinstance(d.get("rate_limits"),dict) else d
for k,v in src.items():
    if isinstance(v,dict) and ("utilization" in v or "resets_at" in v):
        r=v.get("resets_at")
        local=None
        if isinstance(r,str):
            try: local=datetime.datetime.fromisoformat(r.replace("Z","+00:00")).astimezone().strftime("%Y-%m-%d %H:%M %Z")
            except Exception: local=r
        out[k]={"utilization":v.get("utilization"),"resets_at_local":local}
print(json.dumps(out))'
