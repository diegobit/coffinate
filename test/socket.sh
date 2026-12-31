#!/bin/bash
# Inject EINTR into the command only. Neither the app nor other processes load this library.
set -euo pipefail
cd "$(dirname "$0")"
dir=$(mktemp -d /tmp/cf-socket.XXXXXX)
export COFFINATE_TEST_DIR="$dir" COFFINATE_HOME="$dir/home" COFFINATE_DRY_RUN=1
bin=../build/test/Coffinate.app/Contents/MacOS/coffinate
mkdir -p "$COFFINATE_HOME"
echo '{"t3":false,"opencode":false,"lid":false}' >"$COFFINATE_HOME/settings.json"
trap './drive.sh stop; rm -rf "$dir"' EXIT
./drive.sh start
if "$bin" >"$dir/second.log" 2>&1; then exit 1; fi
grep -q 'already running' "$dir/second.log"
if COFFINATE_LID_TOOL=/usr/bin/false "$bin" lid-remove 2>"$dir/remove.log"; then exit 1; fi
grep -q 'Quit Coffinate' "$dir/remove.log"
echo "ok   instance lock excludes duplicate startup and helper removal"
python3 - "$COFFINATE_HOME/coffinate.sock" <<'PY'
import socket, sys, time
with socket.socket(socket.AF_UNIX) as s:
    s.settimeout(1)
    s.connect(sys.argv[1])
    time.sleep(.25)
    try:
        s.sendall(b'"Status"\n')
        assert not s.recv(4096)
    except (BrokenPipeError, ConnectionResetError):
        pass
PY
"$bin" status --json | jq -e '.running and (.awake == false)'
echo "ok   late client cannot monopolize the server"
clang -dynamiclib -Wall -Werror -x c - -o "$dir/signals.dylib" <<'C'
#include <errno.h>
#include <poll.h>
#include <sys/socket.h>
#include <unistd.h>
static int socket_fd = -1;
static int interrupt_poll(struct pollfd *fds, nfds_t n, int ms) {
    if (socket_fd == -1 && n == 1 && ms > 4000) {
        socket_fd = fds[0].fd;
        write(2, "poll\n", 5);
        errno = EINTR;
        return -1;
    }
    return poll(fds,n,ms);
}
static ssize_t interrupt_read(int fd, void *p, size_t n) {
    if (fd == socket_fd) {
        socket_fd = -2;
        write(2, "read\n", 5);
        errno = EINTR;
        return -1;
    }
    return read(fd,p,n);
}
__attribute__((used, section("__DATA,__interpose"))) static struct { const void *to, *from; } swaps[] = {
    {interrupt_poll, poll}, {interrupt_read, read}
};
C
DYLD_INSERT_LIBRARIES="$dir/signals.dylib" "$bin" status --json 2>"$dir/signals.log" | jq -e .running
grep -q poll "$dir/signals.log"; grep -q read "$dir/signals.log"
echo "ok   interrupted poll and read recover"

# Replace the marker while the third consent request is in flight. The guard
# must not apply that decision to a different generation.
./drive.sh stop
python3 - "$bin" <<'PY'
from pathlib import Path
import os, socket, subprocess, sys, time
home = Path(os.environ["COFFINATE_HOME"])
marker, sock = home/"lid-awake", home/"coffinate.sock"
tool = home/"tool"
tool.write_text('#!/bin/sh\necho "$1" >>"$COFFINATE_HOME/calls"\necho 1\n')
tool.chmod(0o700)
sock.unlink(missing_ok=True)
marker.write_text("hold-100-1")
with socket.socket(socket.AF_UNIX) as server:
    server.settimeout(8)
    server.bind(str(sock))
    server.listen(1)
    guard = subprocess.Popen([sys.argv[1], "lid-guard"], env=dict(os.environ, COFFINATE_LID_TOOL=str(tool)))
    try:
        for i in range(3):
            with server.accept()[0] as peer:
                peer.settimeout(1)
                assert peer.recv(4096)
                if i == 2:
                    marker.write_text("hold-101-2")
                peer.sendall(b'{"ok":true,"keep_lid":false,"status":{"lid":true}}\n')
        time.sleep(.25)
        assert guard.poll() is None
        assert marker.read_text() == "hold-101-2" and not (home/"calls").exists()
    finally:
        guard.terminate()
        guard.wait(timeout=2)
        marker.unlink(missing_ok=True)
        sock.unlink(missing_ok=True)
PY
echo "ok   old guard decision cannot undo a new generation"
