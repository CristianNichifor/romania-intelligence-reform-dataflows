#!/usr/bin/env bash
set -euo pipefail

out=${1:?output directory required}
[[ $GITHUB_REPOSITORY == CristianNichifor/romania-intelligence-reform-dataflows ]]
[[ $GITHUB_REF == refs/heads/dev ]]
[[ $GITHUB_SHA =~ ^[0-9a-f]{40}$ && $GITHUB_SHA == "$(git rev-parse HEAD)" ]]
[[ $GITHUB_RUN_ID =~ ^[1-9][0-9]*$ && $GITHUB_RUN_ATTEMPT =~ ^[1-9][0-9]*$ ]]
[[ -s dist/index.html && ! -L dist ]]
[[ -s dist/_headers ]]
payload=$(mktemp -d)
trap 'rm -rf -- "$payload"' EXIT
mkdir "$payload/functions"
# Preserve the hub subpath and put Pages directives at the public root.
project=romania-intelligence-reform-dataflows
mkdir "$payload/dist"
cp -R dist "$payload/dist/$project"
mv "$payload/dist/$project/_headers" "$payload/dist/_headers"
printf '/ /%s/ 302\n' "$project" > "$payload/dist/_redirects"
cp functions/_middleware.js "$payload/functions/"
index=dist/$project/index.html
unexpected=$(find "$payload" ! -type f ! -type d -print -quit)
[[ -z $unexpected ]]

mkdir -- "$out"
tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner \
  -C "$payload" -czf "$out/candidate.tar.gz" .
digest=$(sha256sum < "$out/candidate.tar.gz")
jq -n --arg hash "${digest%% *}" '{
  schema: 1, repository: env.GITHUB_REPOSITORY, source_ref: env.GITHUB_REF,
  commit: env.GITHUB_SHA, artifact_sha256: $hash, gate: "staging",
  run_id: env.GITHUB_RUN_ID, run_attempt: env.GITHUB_RUN_ATTEMPT
}' > "$out/candidate.json"

# Exercise the exact archive, including files outside the public directory.
tar -xOzf "$out/candidate.tar.gz" "./$index" | cmp - dist/index.html
tar -xOzf "$out/candidate.tar.gz" ./dist/_headers | cmp - dist/_headers
tar -xOzf "$out/candidate.tar.gz" ./functions/_middleware.js | cmp - functions/_middleware.js
