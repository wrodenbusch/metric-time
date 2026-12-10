# Earth Metric Time for fish.  Copy to ~/.config/fish/conf.d/emt.fish
#
# fish arithmetic is floating point, and Earth Metric Time is never computed in
# floating point, so these helpers call the emt tool (about a millisecond per prompt).
#
#     function fish_right_prompt; emt_prompt; end

function emt_prompt --description 'The stamp of now, dimmed, for a prompt'
    set_color brblack
    emt -p 3 2>/dev/null
    set_color normal
end

function emt_short --description 'The short stamp (@346.534): displays only'
    emt -f short 2>/dev/null
end

function els --description 'ls -l with file times as stamps'
    command ls -l --time-style=+%FT%T%z $argv | emt filter -p 3
end

function emtrun --description 'Run one command with libc time formatting rewritten to EMT'
    for lib in $EMT_PRELOAD_LIB /usr/local/lib/libemt_preload.so /usr/lib/libemt_preload.so
        if test -e "$lib"
            env EMT_PRELOAD=1 LD_PRELOAD=$lib $argv
            return
        end
    end
    echo "emtrun: libemt_preload.so not found (set EMT_PRELOAD_LIB)" >&2
    return 127
end
