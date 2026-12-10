# Earth Metric Time for zsh.  Source this file from ~/.zshrc:
#
#     source /usr/local/share/emt/shell/emt.zsh
#     emt_prompt_install           # RPROMPT shows the stamp, refreshed at every prompt
#
# or use the pieces yourself:   PROMPT='%F{8}$(emt_stamp)%f %n@%m:%~%# '   (needs
# setopt PROMPT_SUBST).  emt_stamp is pure zsh arithmetic; no process is started.

zmodload zsh/datetime 2>/dev/null

# emt_stamp [PRECISION 0..6] [UNIX_SECONDS [MICROSECONDS]]  -> prints; also sets $REPLY
emt_stamp() {
    emulate -L zsh
    local -i p=${1:-3} s us
    if (( $# >= 2 )); then
        s=$2; us=${3:-0}
    else
        local now=$EPOCHREALTIME
        s=${now%.*}; us=$(( 10#${${now#*.}[1,6]} ))
    fi
    local -i day=$(( s / 86400 )) sod=$(( s % 86400 ))
    local -i wd=$(( (day + 3) % 7 ))
    local -i z=$(( day - wd + 3 + 719468 ))
    local -i era=$(( z / 146097 ))
    local -i doe=$(( z - era * 146097 ))
    local -i yoe=$(( (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365 ))
    local -i doy=$(( doe - (365 * yoe + yoe / 4 - yoe / 100) ))
    local -i mp=$(( (5 * doy + 2) / 153 ))
    local -i wy=$(( yoe + era * 400 + (mp >= 10 ? 1 : 0) ))
    local -i y=$(( wy - 1 ))
    local -i e2=$(( y / 400 ))
    local -i yoe2=$(( y - e2 * 400 ))
    local -i jan4=$(( e2 * 146097 + yoe2 * 365 + yoe2 / 4 - yoe2 / 100 + 309 - 719468 ))
    local -i start=$(( jan4 - (jan4 + 3) % 7 ))
    local -i d=$(( day - start ))
    local -i usod=$(( sod * 1000000 + us )) scale=1 i
    for (( i = 0; i < p; i++ )); do scale=$(( scale * 10 )); done
    local -i frac=$(( usod * scale / 86400000000 ))
    if (( p > 0 )); then
        REPLY=$(printf '%04d@%03d.%0*d' $wy $d $p $frac)
    else
        REPLY=$(printf '%04d@%03d' $wy $d)
    fi
    print -rn -- $REPLY
}

emt_short() { emt_stamp ${1:-3} >/dev/null; REPLY="@${REPLY#*@}"; print -rn -- $REPLY }
emt_time()  { emt_stamp 3 >/dev/null; REPLY="${REPLY#*.}emt"; print -rn -- $REPLY }

__emt_precmd() { emt_stamp 3 >/dev/null; psvar[9]=$REPLY }

emt_prompt_install() {
    autoload -Uz add-zsh-hook
    add-zsh-hook precmd __emt_precmd
    __emt_saved_rprompt=$RPROMPT
    RPROMPT='%F{8}%9v%f'
}
emt_prompt_uninstall() {
    add-zsh-hook -d precmd __emt_precmd
    RPROMPT=$__emt_saved_rprompt
    unset __emt_saved_rprompt
}

els() { command ls -l --time-style=+%FT%T%z "$@" | emt filter -p 3 }

emtrun() {
    local lib
    for lib in ${EMT_PRELOAD_LIB:-} /usr/local/lib/libemt_preload.so /usr/lib/libemt_preload.so; do
        [[ -e $lib ]] && { EMT_PRELOAD=1 LD_PRELOAD=$lib "$@"; return }
    done
    print -u2 "emtrun: libemt_preload.so not found (set EMT_PRELOAD_LIB)"
    return 127
}
