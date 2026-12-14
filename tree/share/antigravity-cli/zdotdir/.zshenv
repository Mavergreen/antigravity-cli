# platform: macOS-only -- agy runs commands as `zsh -c`; .agy-run hands this startup file to the person's own
__agy_user_set=${AGY_ZDOTDIR_SAVED:-0} __agy_user=${AGY_ZDOTDIR_WAS-}
__agy_file=.zshenv
source "$ZDOTDIR/.agy-run"
