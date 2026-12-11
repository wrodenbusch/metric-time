# bash completion for emt (Earth Metric Time)
_emt() {
    local cur prev words cword
    cur=${COMP_WORDS[COMP_CWORD]}
    prev=${COMP_WORDS[COMP_CWORD-1]}
    local commands="cal watch explain next at timer cron filter is diff add"
    local forms="stamp date time clock short mjd restricted url iso unix unix-ns fields json spoken words-day words-quarter words-season words-year words-week words-display words-moon"
    local cmd=${COMP_WORDS[1]}

    case $prev in
        -f|--form) COMPREPLY=($(compgen -W "$forms" -- "$cur")); return ;;
        -p|--precision) COMPREPLY=($(compgen -W "0 3 5 9" -- "$cur")); return ;;
        -d|--date|-s|--set) COMPREPLY=($(compgen -W "now $(emt 2>/dev/null) $(emt -f time 2>/dev/null)" -- "$cur")); return ;;
        -u|--unit) COMPREPLY=($(compgen -W "d md ud" -- "$cur")); return ;;
        -o|--output) COMPREPLY=($(compgen -d -- "$cur")); return ;;
        --color) COMPREPLY=($(compgen -W "auto always never" -- "$cur")); return ;;
    esac

    if [ "$COMP_CWORD" -eq 1 ] && [[ $cur != -* ]]; then
        COMPREPLY=($(compgen -W "$commands" -- "$cur"))
        return
    fi
    case $cmd in
        cal) COMPREPLY=($(compgen -W "-1 --one-column -g --gregorian --color= --help" -- "$cur")) ;;
        watch) COMPREPLY=($(compgen -W "-p --precision -c --count --help" -- "$cur")) ;;
        explain) COMPREPLY=($(compgen -W "-l --local --help now" -- "$cur")) ;;
        next) COMPREPLY=($(compgen -W "-d --date -n --count --help every first second third fourth fifth last Monday Tuesday Wednesday Thursday Friday Saturday Sunday of the quarter" -- "$cur")) ;;
        at) if [[ $cur == -* ]]; then
                COMPREPLY=($(compgen -W "--wait --systemd --atd --print --grace --local --help" -- "$cur"))
            else
                COMPREPLY=($(compgen -c -- "$cur"))
            fi ;;
        timer) if [[ $cur == -* ]]; then
                   COMPREPLY=($(compgen -W "--name --output --oncalendar --years --help" -- "$cur"))
               else
                   COMPREPLY=($(compgen -W "every day week on at of week-year quarter" -- "$cur"))
               fi ;;
        cron) COMPREPLY=($(compgen -W "every day week on at of week-year quarter --help" -- "$cur")) ;;
        filter) COMPREPLY=($(compgen -W "-p --precision --assume-utc --assume-local --help" -- "$cur")) ;;
        is) COMPREPLY=($(compgen -W "-d iso-week= iso-weekday= quarter-number= week-of-quarter= moon= day-of-moon= day= weekday= week= quarter= week-year= leap-week long-year --help" -- "$cur"))
            [[ ${COMPREPLY[0]-} == *= ]] && compopt -o nospace 2>/dev/null ;;
        add) COMPREPLY=($(compgen -W "-p --precision -f --form --help now" -- "$cur")) ;;
        diff) COMPREPLY=($(compgen -W "-u --unit -p --precision --help now" -- "$cur")) ;;
        *) COMPREPLY=($(compgen -W "-d --date -p --precision -f --form -I --iso --say --words -l --local -s --set -n --dry-run -h --help -V --version" -- "$cur")) ;;
    esac
}
complete -F _emt emt
