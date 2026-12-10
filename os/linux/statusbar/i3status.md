# Earth Metric Time with i3status

UNTESTED against a running i3bar; the wrapper is tested on recorded i3status output in both
of its output formats.

i3status has no custom modules, so wrap it. In `~/.config/i3/config`:

    bar {
        status_command i3status | emt-bar i3status 3
    }

The stamp is refreshed whenever i3status prints a line (its `interval`, 5 s by default),
which is more than often enough for millidays (86.4 s).
