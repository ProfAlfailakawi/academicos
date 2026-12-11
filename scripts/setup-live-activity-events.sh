#!/usr/bin/env bash
# One-time setup of the deadline Live Activity's wake-ups: `bash scripts/setup-live-activity-events.sh`, after the merged
# server is deployed. Safe to run again: it creates only what is missing and makes no new Cloud Run revision when the
# values are already there.
#
# Cost: Cloud Tasks' first million operations a month are free. No Eventarc (the Firestore database lives in another
# project, academicos-3991f, so its writes cannot trigger anything here: the server books the wake-ups itself when a
# project is saved), no Scheduler job and no always-on CPU.
#   - one queue, one wake-up per person per event (a deadline entering the 7-hour window, the deadline itself, and a
#     15-minute check while a card is up), each signed with a Google OIDC token by one dedicated service account.
#   - the server accepts a wake-up only from that account, with an audience on this service's own hosts.
set -euo pipefail
PROJECT=tebyan-clean-2026-5f13b
REGION=europe-west2
SERVICE=academicos-app
QUEUE=academicos-live-wake
SA_NAME=academicos-live-trigger
SA="$SA_NAME@$PROJECT.iam.gserviceaccount.com"

# Read-only look first: the account must be the project owner's, and the service must be the one that serves.
ACTIVE="$(gcloud config get-value account 2>/dev/null)"
echo "Active gcloud account: $ACTIVE (it is not changed by this script)"
CURRENT="$(gcloud run services describe "$SERVICE" --project="$PROJECT" --region="$REGION" --format=json)"
RUNTIME_SA="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["spec"]["template"]["spec"].get("serviceAccountName",""))' <<<"$CURRENT")"
[ -n "$RUNTIME_SA" ] || { echo "The service has no runtime service account; stopping." >&2; exit 1; }
# The container that serves is the one that listens on a port (a sidecar does not). With a single, unnamed container no
# --container flag is needed.
SERVING="$(python3 -c '
import json, sys
cs = json.load(sys.stdin)["spec"]["template"]["spec"]["containers"]
serving = [c for c in cs if c.get("ports")] or cs
print(serving[0].get("name", "") if len(cs) > 1 else "")
' <<<"$CURRENT")"

gcloud services enable cloudtasks.googleapis.com --project="$PROJECT"

gcloud iam service-accounts describe "$SA" --project="$PROJECT" >/dev/null 2>&1 || {
  gcloud iam service-accounts create "$SA_NAME" --project="$PROJECT" --display-name="AcademicOS Live Activity wake-ups"
  sleep 20 # a new account takes a moment to be known to IAM
}
# It may call this one service, and nothing else.
gcloud run services add-iam-policy-binding "$SERVICE" --project="$PROJECT" --region="$REGION" \
  --member="serviceAccount:$SA" --role=roles/run.invoker >/dev/null

gcloud tasks queues describe "$QUEUE" --project="$PROJECT" --location="$REGION" >/dev/null 2>&1 ||
  gcloud tasks queues create "$QUEUE" --project="$PROJECT" --location="$REGION" --max-attempts=3 \
    --max-concurrent-dispatches=1 --max-dispatches-per-second=1

# The server books the tasks: it may add to this queue only, and sign a task as the trigger account.
gcloud tasks queues add-iam-policy-binding "$QUEUE" --project="$PROJECT" --location="$REGION" \
  --member="serviceAccount:$RUNTIME_SA" --role=roles/cloudtasks.enqueuer >/dev/null
gcloud iam service-accounts add-iam-policy-binding "$SA" --project="$PROJECT" \
  --member="serviceAccount:$RUNTIME_SA" --role=roles/iam.serviceAccountUser >/dev/null

# The wake-up goes straight to the service's run.app address (a POST is never redirected), and the token's audience is
# that URL, so the audience hosts are the service's own addresses.
WAKE_URL="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["status"]["url"])' <<<"$CURRENT")/api/academic-live/wake"
HOSTS="$(python3 -c '
import json, sys
from urllib.parse import urlparse
d = json.load(sys.stdin)
urls = [d["status"]["url"]] + json.loads(d["metadata"].get("annotations", {}).get("run.googleapis.com/urls", "[]"))
print("|".join(sorted({urlparse(u).netloc for u in urls})))
' <<<"$CURRENT")"
WANTED=("LIVE_WAKE_QUEUE=projects/$PROJECT/locations/$REGION/queues/$QUEUE" "LIVE_WAKE_URL=$WAKE_URL" "LIVE_TRIGGER_SA=$SA" "LIVE_EVENTS_HOSTS=$HOSTS")
if ! python3 -c '
import json, sys
want = dict(a.split("=", 1) for a in sys.argv[2:])
cs = json.load(sys.stdin)["spec"]["template"]["spec"]["containers"]
serving = [c for c in cs if (c.get("name") == sys.argv[1] if sys.argv[1] else True)][0]
env = {e["name"]: e.get("value") for e in serving.get("env", [])}
sys.exit(0 if all(env.get(k) == v for k, v in want.items()) else 1)
' "$SERVING" "${WANTED[@]}" <<<"$CURRENT"; then
  CONTAINER_FLAG=()
  [ -n "$SERVING" ] && CONTAINER_FLAG=(--container="$SERVING")
  gcloud run services update "$SERVICE" --project="$PROJECT" --region="$REGION" ${CONTAINER_FLAG[@]+"${CONTAINER_FLAG[@]}"} \
    --update-env-vars="^;^$(IFS=';'; echo "${WANTED[*]}")"
fi
echo "Done. Undo with: gcloud tasks queues delete $QUEUE --location=$REGION; gcloud iam service-accounts delete $SA; remove the four LIVE_* variables from the service."
