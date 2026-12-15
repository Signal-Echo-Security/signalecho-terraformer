#!/usr/bin/env bash
set -euo pipefail

image="docker.io/library/postgres@sha256:69bacad2d537e24ac7f3e54cf875c3f0c2e8a985a40db3f63d27ab777748cd67"
scratch="$(mktemp -d)"
source_db=""
source_paused=false
standby_db=""
rebuilt_db=""

cleanup() {
  if "$source_paused"; then
    docker unpause "$source_db" >/dev/null 2>&1 || true
  fi
  for db in "$source_db" "$standby_db" "$rebuilt_db"; do
    if [[ -n "$db" ]]; then
      docker stop "$db" >/dev/null 2>&1 || true
    fi
  done
  rm -f -- "$scratch/identity" "$scratch/recipient" "$scratch/synthetic.dump.age" "$scratch/checksum"
  rmdir -- "$scratch"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

start_database() {
  # Containers are host-isolated, have no published ports and use only synthetic data.
  docker run --detach --rm --pull=never --network none \
    --label io.signalecho.exercise=postgres-restore \
    -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_DB=synthetic "$image"
}

wait_for_database() {
  for ((attempt = 0; attempt < 30; attempt++)); do
    if docker exec "$1" pg_isready -q -h 127.0.0.1 -U postgres -d synthetic; then
      return 0
    fi
    sleep 1
  done
  docker logs "$1" >&2
  return 1
}

run_sql() {
  docker exec -i "$1" psql -X -qAt -v ON_ERROR_STOP=1 -U postgres -d synthetic
}

restore_database() {
  (cd "$scratch" && shasum -c checksum >/dev/null)
  age --decrypt -i "$scratch/identity" "$scratch/synthetic.dump.age" |
    docker exec -i "$1" pg_restore --exit-on-error --single-transaction \
      --no-owner --no-acl -U postgres -d synthetic
}

verify_restored_database() {
  local verified
  verified="$(run_sql "$1" <<'SQL'
INSERT INTO synthetic_reports (submission_key, status, pattern)
VALUES ('before-backup', 'confirmed', 'fake-delivery')
ON CONFLICT (submission_key) DO NOTHING;

SELECT (SELECT count(*) FROM synthetic_reports) = 1
  AND EXISTS (
    SELECT 1 FROM synthetic_reports
    WHERE submission_key = 'before-backup' AND status = 'confirmed'
  )
  AND EXISTS (
    SELECT 1 FROM synthetic_public_warnings
    WHERE pattern = 'fake-delivery' AND confirmed_reports = 1
  );
SQL
)"
  if [[ "$verified" != t ]]; then
    printf '%s\n' 'Restored fixture or idempotency check failed.' >&2
    return 1
  fi
}

source_db="$(start_database)"
wait_for_database "$source_db"
run_sql "$source_db" <<'SQL'
CREATE TABLE synthetic_reports (
  submission_key text PRIMARY KEY,
  status text NOT NULL,
  pattern text NOT NULL
);
CREATE VIEW synthetic_public_warnings AS
SELECT pattern, count(*) AS confirmed_reports
FROM synthetic_reports
WHERE status = 'confirmed'
GROUP BY pattern;
INSERT INTO synthetic_reports (submission_key, status, pattern)
VALUES ('before-backup', 'confirmed', 'fake-delivery');
SQL

age-keygen -o "$scratch/identity"
age-keygen -y "$scratch/identity" >"$scratch/recipient"
docker exec "$source_db" pg_dump --format=custom --no-owner --no-acl -U postgres -d synthetic |
  age -R "$scratch/recipient" -o "$scratch/synthetic.dump.age"
(cd "$scratch" && shasum -a 256 synthetic.dump.age >checksum)

run_sql "$source_db" <<'SQL'
INSERT INTO synthetic_reports (submission_key, status, pattern)
VALUES ('after-backup', 'confirmed', 'fake-bank-notice');
SQL

docker pause "$source_db" >/dev/null
source_paused=true
standby_db="$(start_database)"
wait_for_database "$standby_db"
restore_database "$standby_db"
verify_restored_database "$standby_db"
printf '%s\n' 'Temporary outage: standby restored the baseline, deduplicated the retry and excluded the post-backup row.'

docker unpause "$source_db" >/dev/null
source_paused=false
docker stop "$source_db" "$standby_db" >/dev/null
for ((attempt = 0; attempt < 10; attempt++)); do
  source_remaining="$(docker ps -aq --filter "id=$source_db")"
  if [[ -z "$source_remaining" ]]; then
    break
  fi
  sleep 1
done
if [[ -n "$source_remaining" ]]; then
  printf '%s\n' 'The source container was not removed.' >&2
  exit 1
fi

rebuilt_db="$(start_database)"
wait_for_database "$rebuilt_db"
restore_database "$rebuilt_db"
verify_restored_database "$rebuilt_db"
printf '%s\n' 'Total resource loss: a fresh PostgreSQL instance restored the same fixture from the encrypted dump.'
