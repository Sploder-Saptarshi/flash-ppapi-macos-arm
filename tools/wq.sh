#!/usr/bin/env bash
# Submit a script to the warm macOS worker and wait for the result.
# Usage: tools/wq.sh 'shell commands'   |   tools/wq.sh -f script.sh   (env WAIT=secs, default 600)
set -eu
cd "$(git rev-parse --show-toplevel)"
branch=$(git rev-parse --abbrev-ref HEAD)
id=$(date +%Y%m%d-%H%M%S)-$RANDOM
mkdir -p .worker/queue
if [ "${1:-}" = "-f" ]; then cp "$2" ".worker/queue/$id.sh"; else printf '%s\n' "$1" > ".worker/queue/$id.sh"; fi
git add .worker/queue && git commit -qm "Queue task $id" && { git pull --rebase -q origin "$branch"; git push -q origin "HEAD:$branch"; }
deadline=$(( $(date +%s) + ${WAIT:-600} ))
while [ ! -e ".worker/results/$id.done" ]; do
  [ "$(date +%s)" -gt "$deadline" ] && { echo "TIMEOUT waiting for $id (worker not running? touch .worker/start and push)"; exit 124; }
  sleep 3; git pull --rebase -q origin "$branch" 2>/dev/null || true
done
cat ".worker/results/$id.log"; rc=$(cat ".worker/results/$id.done"); echo "[exit=$rc id=$id files=.worker/results/$id.files]"; exit "$rc"
