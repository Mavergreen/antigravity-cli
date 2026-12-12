#!/bin/sh
# platform: host-agnostic
# spec: Purser Provider Protocol v1 (Mavergreen/purser DESIGN.md)
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup

PROV="$H/root/usr/local/mavergreen/antigravity-cli/share/purser/providers/agy"
chmod 755 "$PROV"
h_assert_eq "$([ -x "$PROV" ] && echo yes || echo no)" "yes" "provider script is executable"

cat > "$H/bin/fake-agy" <<'AGY'
#!/bin/sh
printf '%s\n' "$@" > "$H/agy.argv"
[ ! -f "$H/agy.out" ] || cat "$H/agy.out"
[ ! -f "$H/agy.err" ] || cat "$H/agy.err" >&2
exit "$(cat "$H/agy.rc" 2>/dev/null || echo 0)"
AGY
chmod +x "$H/bin/fake-agy"

PURSER_AGY_BIN="$H/bin/fake-agy"
export PURSER_AGY_BIN

run_prov() { "$PROV" > "$H/out" 2> "$H/err" && rc=0 || rc=$?; }
jq_get() { /usr/bin/perl -MJSON::PP -e 'my $d = JSON::PP->new->utf8->decode(do { local $/; <STDIN> }); my $v = eval $ARGV[0]; print defined($v) ? $v : "UNDEF"' "$1" < "$H/out"; }

# spec: Mavergreen/purser DESIGN.md -- live agy usage --json shape with two model groups and weekly/5h buckets
cat > "$H/agy.out" <<'JSON'
{"conversation_id":"","status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":0.383156,"reset_time":"2026-12-18T11:30:23Z"},{"id":"gemini-5h","name":"Five Hour Limit Remaining","window":"5h","remaining_fraction":0.500387,"reset_time":"2026-12-12T02:30:23Z"}]},{"name":"Claude and GPT models","buckets":[{"id":"3p-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":1},{"id":"3p-5h","name":"Five Hour Limit Remaining","window":"5h","remaining_fraction":0.22}]}]}}}
JSON
printf '0' > "$H/agy.rc"
run_prov
h_assert_eq 0 "$rc" "valid agy usage exits 0"
h_assert_eq "usage|--json|" "$(tr '\n' '|' < "$H/agy.argv")" "invokes agy usage --json"
h_assert_eq "ok" "$(jq_get '$d->{status}')" "ok status"
h_assert_eq "Antigravity" "$(jq_get '$d->{name}')" "provider display name"
h_assert_eq "22" "$(jq_get 'int($d->{remaining_percent} + 0.5)')" "tightest remaining across all groups/windows"
h_assert_eq "4" "$(jq_get 'scalar(@{$d->{windows}})')" "all four buckets listed"
h_assert_eq "Gemini Weekly" "$(jq_get '$d->{windows}[0]{label}')" "first bucket label"
h_assert_eq "62" "$(jq_get 'int($d->{windows}[0]{used_percent} + 0.5)')" "first bucket used percent"
h_assert_eq "2026-12-18T11:30:23Z" "$(jq_get '$d->{windows}[0]{resets_at}')" "first bucket reset time"
h_assert_eq "Gemini 5-hour" "$(jq_get '$d->{windows}[1]{label}')" "second bucket label"
h_assert_eq "Claude and GPT Weekly" "$(jq_get '$d->{windows}[2]{label}')" "third bucket label"
h_assert_eq "UNDEF" "$(jq_get '$d->{windows}[2]{resets_at}')" "absent reset_time omitted"
h_assert_eq "Claude and GPT 5-hour" "$(jq_get '$d->{windows}[3]{label}')" "fourth bucket label"

# spec: Mavergreen/purser DESIGN.md -- unauthenticated error from agy maps cleanly to sign-in guidance
printf '{"status":"ERROR","message":"User is not signed in"}' > "$H/agy.out"
printf '1' > "$H/agy.rc"
run_prov
h_assert_eq 0 "$rc" "error returns structured json with exit 0"
h_assert_eq "error" "$(jq_get '$d->{status}')" "auth error status"
h_assert_eq 'Not signed in: run "agy" to sign in' "$(jq_get '$d->{message}')" "auth error message"

# spec: Mavergreen/purser DESIGN.md -- API key mode error from agy maps cleanly
printf '{"status":"ERROR","error":"Usage is unavailable with an API key"}' > "$H/agy.out"
printf '1' > "$H/agy.rc"
run_prov
h_assert_eq "error" "$(jq_get '$d->{status}')" "api key error status"
h_assert_eq "Antigravity is using an API key; usage limits apply only to Google sign-in" "$(jq_get '$d->{message}')" "api key error message"

# spec: Mavergreen/purser DESIGN.md -- non-JSON failure with network error on stderr maps to offline
: > "$H/agy.out"
printf 'failed to connect: network unreachable\n' > "$H/agy.err"
printf '1' > "$H/agy.rc"
run_prov
h_assert_eq "error" "$(jq_get '$d->{status}')" "offline error status"
h_assert_eq "Couldn't reach Google (offline?)" "$(jq_get '$d->{message}')" "offline error message"

h_done
