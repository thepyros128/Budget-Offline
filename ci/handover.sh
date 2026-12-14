#!/usr/bin/env bash
# Passes built files from a build job to the publish job through a git branch
# (instead of GitHub artifacts, whose storage quota is small on a free account).
#   handover.sh push <branch> <folder>   (build job)
#   handover.sh pull <branch> <folder>   (publish job; refuses files of another commit)
set -euo pipefail
mode=$1; branch=$2; dir=$3
if [ "$mode" = push ]; then
  tmp=$(mktemp -d)
  cp -r "$dir"/. "$tmp/"
  echo "$GITHUB_SHA" > "$tmp/SOURCE_COMMIT"
  cd "$tmp"
  git init -q -b "$branch"
  git config user.name ci; git config user.email ci@users.noreply.github.com
  git add -A
  git commit -q -m "files of run ${GITHUB_RUN_NUMBER} (${GITHUB_SHA::7})"
  git push -f -q "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" "HEAD:refs/heads/$branch"
else
  git fetch -q --depth 1 origin "+refs/heads/$branch:refs/remotes/origin/$branch"
  src=$(git show "origin/$branch:SOURCE_COMMIT")
  [ "$src" = "$GITHUB_SHA" ] || { echo "files of $branch come from $src, not from $GITHUB_SHA"; exit 1; }
  mkdir -p "$dir"
  for f in $(git ls-tree --name-only "origin/$branch"); do
    [ "$f" = SOURCE_COMMIT ] && continue
    git show "origin/$branch:$f" > "$dir/$f"
  done
fi
