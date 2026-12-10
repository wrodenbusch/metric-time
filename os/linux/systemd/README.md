# systemd timers on Earth Metric Time

systemd does not know Earth Metric Time, and does not need to: EMT is a fixed function of
UTC, so an EMT schedule is an `OnCalendar=` expression in UTC and never shifts with time
zones or daylight saving. `emt timer` writes the units; the four files here are its
unmodified output, kept as examples (and regenerated and compared by the test suite).

    emt timer -N emt-noon-chime every day at 500emt -- /usr/bin/logger -t emt "500emt: half of the day has passed"
    emt timer -N emt-new-year day 0 of every week-year -- /usr/bin/logger -t emt "day 0: a new week-year begins"

Install for your own user (no root):

    mkdir -p ~/.config/systemd/user
    emt timer -N backup -o ~/.config/systemd/user every day at 125emt -- /usr/bin/my-backup
    systemctl --user daemon-reload
    systemctl --user enable --now backup.timer
    systemctl --user list-timers backup.timer

Check any schedule before trusting it (works without privileges):

    systemd-analyze calendar --iterations=5 "$(emt timer --oncalendar every day at 125emt)"

Undo: `systemctl --user disable --now backup.timer` and delete the two files.

One-off jobs: `emt at 750emt -- command` (uses `systemd-run --user --on-calendar`).
