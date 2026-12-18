#!/usr/bin/env bash
# Warm worker: runs on the macOS arm64 runner, polls the branch for .worker/queue/<id>.sh,
# runs each once, pushes .worker/results/<id>.log + <id>.done (exit code) back.
set -u
MAX_SECS=${MAX_SECS:-19800}     # 5.5h (job limit is 6h)
IDLE_SECS=${IDLE_SECS:-3000}    # exit after 50 min with no tasks
POLL=${POLL:-3}
start=$(date +%s); last=$start
git config user.name "warm-worker"; git config user.email "warm-worker@users.noreply.github.com"
branch=$(git rev-parse --abbrev-ref HEAD)
push_results() {
  for i in 1 2 3 4 5; do
    sync_branch; git push -q origin "HEAD:$branch" && return 0
    sleep 1
  done; return 1
}
sync_branch() {  # recover from a wedged rebase (race with client pushes)
  git pull --rebase -q origin "$branch" 2>/dev/null && return 0
  git rebase --abort 2>/dev/null; git merge --abort 2>/dev/null
  git fetch -q origin "$branch" && git merge --no-edit -q FETCH_HEAD 2>/dev/null || { git reset -q --hard "origin/$branch" 2>/dev/null; }
}
echo "worker up on $branch ($(uname -m)), polling every ${POLL}s"
while :; do
  now=$(date +%s)
  [ $((now-start)) -gt "$MAX_SECS" ] && { echo "max time reached"; break; }
  [ $((now-last)) -gt "$IDLE_SECS" ] && { echo "idle timeout"; break; }
  sync_branch
  ran=0
  for q in .worker/queue/*.sh; do
    [ -e "$q" ] || continue
    id=$(basename "$q" .sh)
    [ -e ".worker/results/$id.done" ] && continue
    echo "running $id"; ran=1; last=$(date +%s)
    mkdir -p ".worker/results/$id.files"
    ( export OUT="$PWD/.worker/results/$id.files"; perl -e 'alarm 3000; exec @ARGV' bash "$q" ) > ".worker/results/$id.log.full" 2>&1
    rc=$?
    tail -c 400000 ".worker/results/$id.log.full" > ".worker/results/$id.log"; rm -f ".worker/results/$id.log.full"
    echo "$rc" > ".worker/results/$id.done"
    git add .worker/results && git commit -qm "Worker result $id" && push_results
  done
  [ $ran = 0 ] && sleep "$POLL"
done
