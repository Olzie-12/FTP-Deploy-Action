#!/usr/bin/env bash
set -uo pipefail

LOCAL="${DEPLOY_LOCAL%/}"
REMOTE="${DEPLOY_REMOTE%/}"
TOTAL=$(find "$LOCAL" -type f 2> /dev/null | wc -l)
if [ "$TOTAL" -eq 0 ]; then
  echo "::error::There is nothing to upload in $LOCAL"
  exit 1
fi
if [ -z "$REMOTE" ]; then
  echo "::error::server-dir cannot be empty"
  exit 1
fi

SETTINGS="set cmd:fail-exit yes; set sftp:auto-confirm yes; set net:timeout 20; set net:max-retries 4; set net:reconnect-interval-base 3; set net:reconnect-interval-multiplier 1; set mirror:parallel-transfer-count 2;"
DELETE=""
[ "$DEPLOY_CLEAN" = "true" ] && DELETE="--delete"

run() {
  timeout "$1" lftp --norc --env-password -u "$DEPLOY_USERNAME" -p "$DEPLOY_PORT" -e "$SETTINGS $2; bye" "sftp://$DEPLOY_SERVER"
}

START=$SECONDS
for ATTEMPT in 1 2 3; do
  echo "Uploading $TOTAL files to $REMOTE (attempt $ATTEMPT)"
  if run 600 "mkdir -p -f \"$REMOTE\"; mirror --reverse --no-perms --verbose=1 --transfer-all $DELETE \"$LOCAL\" \"$REMOTE\""; then
    if PENDING=$(run 120 "mirror --reverse --no-perms --ignore-time --dry-run $DELETE \"$LOCAL\" \"$REMOTE\""); then
      PENDING=$(echo "$PENDING" | awk -v root="$REMOTE" '!(/^mkdir -p / && substr($0, length($0) - length(root) + 1) == root)')
      if [ -z "$PENDING" ]; then
        echo "Uploaded and checked $TOTAL files in $((SECONDS - START))s"
        exit 0
      fi
      echo "Some files did not arrive:"
      echo "$PENDING" | sed -E 's#sftp://[^/]*##g' | head -20
    fi
  fi
  sleep 5
done
echo "::error::The upload to $REMOTE did not finish, please run this again"
exit 1
