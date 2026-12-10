#!/usr/bin/env python3
"""Start a real tmux client on a pseudo-terminal with statusbar/tmux.conf and wait for an
Earth Metric Time stamp to be drawn in its status line.  (tmux only runs #(...) jobs for
an attached client, so a detached server cannot test this.)

Usage: tmux_status.py TMUX_CONF  ->  prints the stamp found; exit 1 if none within 10 s."""
import fcntl, os, pty, re, select, struct, sys, termios, time

conf = sys.argv[1]
sock = f"emt-status-test-{os.getpid()}"
pid, fd = pty.fork()
if pid == 0:
    os.environ["TERM"] = "xterm"
    os.execvp("tmux", ["tmux", "-L", sock, "-f", conf, "new-session", "-x", "160", "-y", "12", "sleep 30"])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 12, 160, 0, 0))
seen = b""
found = None
deadline = time.time() + 10
while time.time() < deadline and not found:
    r, _, _ = select.select([fd], [], [], 0.5)
    if r:
        try:
            seen += os.read(fd, 65536)
        except OSError:
            break
    m = re.search(rb"\d{4}@\d{3}\.\d{3}", seen)
    if m:
        found = m.group().decode()
os.system(f"tmux -L {sock} kill-server 2>/dev/null")
try:
    os.close(fd)
    os.waitpid(pid, 0)
except OSError:
    pass
if not found:
    sys.exit(1)
print(found)
