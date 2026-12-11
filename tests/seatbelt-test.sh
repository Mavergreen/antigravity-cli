#!/bin/sh
# platform: host-agnostic
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup

SB="$H/root/usr/local/mavergreen/antigravity-cli/libexec/antigravity-cli/sandbox-exec"

cat > "$H/bin/fake-sandbox-exec" <<'FAKE'
#!/bin/sh
out="$H/captured.out"
: > "$out"
while [ $# -gt 0 ]; do
  case "$1" in
    -p) printf 'PROFILE_BEGIN\n%s\nPROFILE_END\n' "$2" >> "$out"; shift 2 ;;
    *) printf 'ARG:%s\n' "$1" >> "$out"; shift ;;
  esac
done
FAKE
chmod +x "$H/bin/fake-sandbox-exec"

cat > "$H/in.sb" <<'SBPL'
(version 1)
(deny default (with message "EXEBOX ID TEST123"))
(allow dynamic-code-generation)
(allow necp-client-open)
(allow system-necp-client-action)
(allow mach-priv-task-port (target same-sandbox))
(allow process-info* (target same-sandbox))
(allow signal (target same-sandbox))
(deny iokit-get-properties)
(allow iokit-get-properties (iokit-property "BluetoothTransportConnected"))
(deny iokit-open-user-client (with message "EXEBOX ID TEST123"))
(allow iokit-open-user-client (iokit-user-client-class "RootDomainUserClient"))
(allow iokit-open-user-client (iokit-registry-entry-class "IOAccelerator"))
(allow ipc-posix-shm-read* (ipc-posix-name-prefix "apple.cfprefs."))
(allow mach-lookup (local-name-prefix "org.chromium.crashpad."))
(allow mach-lookup (global-name-prefix "org.chromium.crashpad."))
(allow mach-register
       (local-name-prefix "org.chromium.crashpad.")
       (global-name-prefix "org.chromium.crashpad."))
(allow sysctl-read)
(deny sysctl-read (sysctl-name-prefix "kern.procargs"))
(deny sysctl-write (with message "EXEBOX ID TEST123"))
(allow sysctl-write (sysctl-name "kern.tcsm_enable"))
(allow socket-ioctl)
(allow socket-option-get)
(allow socket-option-set)
(allow network-outbound (remote tcp "127.0.0.1:8080"))
(allow network-outbound (remote tcp "[::1]:9090"))
(deny file-read* file-write* file-ioctl process-exec* (with message "EXEBOX ID TEST123") (subpath "/opt"))
(allow file-read-metadata (literal "/opt"))
(deny file-write* file-ioctl (with message "EXEBOX ID TEST123") (subpath "/usr"))
(allow file-read* file-map-executable process-exec* (subpath "/usr"))
(deny file-read* file-write* file-ioctl process-exec* (with message "EXEBOX ID TEST123") (subpath "/Users/test/.ssh"))
SBPL

AGY_REAL_SANDBOX_EXEC="$H/bin/fake-sandbox-exec" "$SB" -f "$H/in.sb" /bin/echo hello world
got="$(cat "$H/captured.out")"

h_assert_contains "$got" "(deny default)" "strips (with message ...) from deny default"
h_assert_not_contains "$got" "with message" "strips all (with message ...) clauses"
h_assert_not_contains "$got" "dynamic-code-generation" "drops dynamic-code-generation"
h_assert_not_contains "$got" "necp-client-open" "drops necp-client-open"
h_assert_not_contains "$got" "system-necp-client-action" "drops system-necp-client-action"
h_assert_not_contains "$got" "mach-priv-task-port" "drops mach-priv-task-port (target same-sandbox)"
h_assert_contains "$got" "(allow process-info-listpids)" "splits process-info* listpids"
h_assert_contains "$got" "(allow process-info-pidinfo " "splits concrete process-info ops"
h_assert_not_contains "$got" "process-info*" "removes process-info* wildcard"
h_assert_not_contains "$got" "iokit-get-properties" "drops iokit-get-properties"
h_assert_contains "$got" "(deny iokit-open)" "renames iokit-open-user-client to iokit-open"
h_assert_contains "$got" '(iokit-user-client-class "IOAccelerator")' "renames iokit-registry-entry-class"
h_assert_contains "$got" '(ipc-posix-name-regex #"^apple\.cfprefs\.")' "translates ipc-posix-name-prefix to regex"
h_assert_contains "$got" '(local-name-regex #"^org\.chromium\.crashpad\.")' "translates local-name-prefix to regex"
h_assert_contains "$got" '(global-name-regex #"^org\.chromium\.crashpad\.")' "translates global-name-prefix to regex"
h_assert_contains "$got" "(allow sysctl-read)" "preserves bare sysctl-read"
h_assert_contains "$got" "(deny sysctl-write)" "preserves bare sysctl-write"
h_assert_not_contains "$got" "sysctl-name" "drops sysctl-name filters"
h_assert_not_contains "$got" "socket-ioctl" "drops socket-ioctl"
h_assert_not_contains "$got" "socket-option-get" "drops socket-option-get"
h_assert_not_contains "$got" "socket-option-set" "drops socket-option-set"
h_assert_contains "$got" '(allow network-outbound (remote tcp "localhost:8080"))' "rewrites 127.0.0.1 to localhost"
h_assert_contains "$got" '(allow network-outbound (remote tcp "localhost:9090"))' "rewrites [::1] to localhost"
h_assert_contains "$got" '(deny file-write* file-ioctl (subpath "/opt"))' "keeps /opt non-writable"
h_assert_contains "$got" '(allow file-read* process-exec (subpath "/opt"))' "permits read+exec under /opt"
h_assert_not_contains "$got" "file-map-executable" "strips file-map-executable"
h_assert_not_contains "$got" "process-exec*" "renames process-exec* to process-exec"
h_assert_contains "$got" "ARG:/bin/echo" "forwards command"
h_assert_contains "$got" "ARG:hello" "forwards command arguments"

AGY_REAL_SANDBOX_EXEC="$H/bin/fake-sandbox-exec" "$SB" -p '(version 1)
(deny default (with message "X"))' /bin/true
got_p="$(cat "$H/captured.out")"
h_assert_contains "$got_p" "(deny default)" "translates inline -p profile"

# platform: Darwin -- verify the translated profile parses and enforces denials under real /usr/bin/sandbox-exec
if [ "$(uname -s)" = Darwin ] && [ -x /usr/bin/sandbox-exec ]; then
  cat > "$H/live.sb" <<SBPL
(version 1)
(deny default (with message "EXEBOX ID LIVE"))
(allow process-fork)
(allow process-exec)
(allow sysctl-read)
(deny sysctl-read (sysctl-name-prefix "kern.procargs"))
(allow process-info* (target same-sandbox))
(allow mach-priv-task-port (target same-sandbox))
(allow iokit-open-user-client (iokit-registry-entry-class "RootDomainUserClient"))
(allow ipc-posix-shm-read* (ipc-posix-name-prefix "apple.cfprefs."))
(allow network-outbound (remote tcp "127.0.0.1:8080"))
(allow file-read* file-map-executable process-exec* (subpath "/"))
(deny file-read* file-write* file-ioctl process-exec* (with message "EXEBOX ID LIVE") (subpath "$H/secret"))
SBPL
  mkdir -p "$H/secret"
  printf 'topsecret\n' > "$H/secret/key"
  live_out="$("$SB" -f "$H/live.sb" /bin/sh -c "echo live-ok; cat '$H/secret/key' 2>&1 || true")"
  h_assert_contains "$live_out" "live-ok" "real sandbox-exec executes translated profile"
  h_assert_contains "$live_out" "Operation not permitted" "real sandbox-exec enforces denied paths"
fi

h_done
