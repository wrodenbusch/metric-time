# Earth Metric Time for bash.  Source this file from ~/.bashrc:
#
#     source /usr/local/share/emt/shell/emt.bash
#     PS1='\[\e[2m\]$(emt_stamp)\[\e[0m\] \u@\h:\w\$ '        # 2026@346.534 user@host:~$
#
# or, without touching your PS1, show it on the right-hand side / in the title:
#
#     emt_prompt_install            # prefixes PS1 with the short stamp, e.g. "@346.534 "
#
# emt_stamp is pure bash arithmetic.  With bash >= 5.0 (EPOCHREALTIME) no process is
# started, so it costs nothing per prompt; older bash calls date(1) once for the seconds.  Everything else uses the emt tool.

# emt_stamp [PRECISION 0..6] [UNIX_SECONDS [MICROSECONDS]]
# Prints the stamp of now, or of the given Unix time (>= 0).  Result also in $REPLY.
emt_stamp() {
    local p=${1:-3} s us
    if [ $# -ge 2 ]; then
        s=$2 us=${3:-0}
    else
        local now=${EPOCHREALTIME:-}
        if [ -n "$now" ]; then
            s=${now%[.,]*} us=${now#*[.,]}
            us=$((10#${us:-0}))
        else
            # bash < 5 (macOS ships 3.2): whole seconds from date(1); %N is not portable
            s=$(date +%s) us=0
        fi
    fi
    local day=$((s / 86400)) sod=$((s % 86400))
    local wd=$(((day + 3) % 7))
    # Gregorian year of this week's Thursday (days_from_civil / civil_year of the reference)
    local z=$((day - wd + 3 + 719468))
    local era=$((z / 146097))
    local doe=$((z - era * 146097))
    local yoe=$(((doe - doe / 1460 + doe / 36524 - doe / 146096) / 365))
    local doy=$((doe - (365 * yoe + yoe / 4 - yoe / 100)))
    local mp=$(((5 * doy + 2) / 153))
    local wy=$((yoe + era * 400 + (mp >= 10 ? 1 : 0)))
    # Unix day of 4 January of that year, then back to its Monday
    local y=$((wy - 1))
    local e2=$((y / 400))
    local yoe2=$((y - e2 * 400))
    local jan4=$((e2 * 146097 + yoe2 * 365 + yoe2 / 4 - yoe2 / 100 + 309 - 719468))
    local start=$((jan4 - (jan4 + 3) % 7))
    local d=$((day - start))
    # fraction of the day: microseconds of day * 10^p / 86 400 000 000, truncated
    local usod=$((sod * 1000000 + us)) scale=1 i
    for ((i = 0; i < p; i++)); do scale=$((scale * 10)); done
    local frac=$((usod * scale / 86400000000))
    if [ "$p" -gt 0 ]; then
        printf -v REPLY '%04d@%03d.%0*d' "$wy" "$d" "$p" "$frac"
    else
        printf -v REPLY '%04d@%03d' "$wy" "$d"
    fi
    printf '%s' "$REPLY"
}

# The short stamp (@346.534) and the time alone (534emt): for prompts and titles only.
emt_short() { emt_stamp "${1:-3}" >/dev/null; REPLY=${REPLY#*@}; REPLY="@$REPLY"; printf '%s' "$REPLY"; }
emt_time()  { emt_stamp 3 >/dev/null; REPLY="${REPLY#*.}emt"; printf '%s' "$REPLY"; }

# Prefix the prompt with the short stamp.  Undo with emt_prompt_uninstall.
emt_prompt_install() {
    case $PS1 in *emt_short*) return ;; esac
    __emt_saved_ps1=$PS1
    PS1='\[\e[2m\]$(emt_short)\[\e[0m\] '$PS1
}
emt_prompt_uninstall() { [ -n "${__emt_saved_ps1+x}" ] && PS1=$__emt_saved_ps1 && unset __emt_saved_ps1; }

# ls -l with file times as stamps (GNU ls formats time itself, so go through the filter)
els() { command ls -l --time-style=+%FT%T%z "$@" | emt filter -p 3; }

# Run one command with libc's time formatting rewritten to EMT (see preload/README.md)
emtrun() {
    local lib
    for lib in "${EMT_PRELOAD_LIB:-}" /usr/local/lib/libemt_preload.so /usr/lib/libemt_preload.so; do
        [ -n "$lib" ] && [ -e "$lib" ] && { EMT_PRELOAD=1 LD_PRELOAD=$lib "$@"; return; }
    done
    echo "emtrun: libemt_preload.so not found (set EMT_PRELOAD_LIB)" >&2
    return 127
}
