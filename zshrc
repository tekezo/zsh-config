#
# Language
#

# LANG must use a UTF-8 locale; otherwise, commands such as ls may display
# non-ASCII filenames, including Japanese filenames, as question marks.
export LANG="en_US.UTF-8"

# Do not set LC_ALL here. LC_ALL would override LC_COLLATE and all other
# LC_* variables. Leaving it unset allows the remaining locale categories
# to fall back to LANG.
# export LC_ALL="en_US.UTF-8"

# Use bytewise collation so that commands such as sort and uniq distinguish
# strings with different byte sequences correctly. Some UTF-8 locales may
# otherwise treat distinct Japanese strings as equivalent for collation.
export LC_COLLATE="C"

# Override LC_CTYPE because it may be set to `UTF-8`.
export LC_CTYPE="en_US.UTF-8"

#
# zsh configuration
#

autoload -Uz add-zsh-hook compinit

# Shell and history behavior.
setopt ALWAYS_TO_END
setopt COMPLETE_IN_WORD
setopt HIST_FCNTL_LOCK
setopt HIST_FIND_NO_DUPS
setopt HIST_IGNORE_ALL_DUPS
setopt HIST_IGNORE_DUPS
setopt HIST_IGNORE_SPACE
setopt HIST_REDUCE_BLANKS
setopt HIST_SAVE_NO_DUPS
setopt HIST_VERIFY
setopt APPEND_HISTORY
setopt INTERACTIVE_COMMENTS
unsetopt FLOW_CONTROL
unsetopt INC_APPEND_HISTORY

HISTFILE="${ZDOTDIR:-$HOME}/.zsh_history"
HISTSIZE=10000
SAVEHIST=10000

# Store backslash-continued commands as one history line. Remove both the
# backslash and newline to preserve the command's original meaning. Ignore
# entries that still contain newlines, which are typically pasted commands.
# Trim trailing whitespace from stored entries as well.
function _history_filter_entry() {
  local original=${1%$'\n'}
  local entry=${original//$'\\\n'/}
  local -a words
  local command
  while [[ $entry == *[[:space:]] ]]; do
    entry=${entry%?}
  done

  # Ignore genuinely multiline entries, which are typically pasted commands.
  # Backslash-continued commands no longer contain newlines at this point.
  [[ $entry == *$'\n'* ]] && return 1

  # zsh runs command_not_found_handler in a subshell, so it cannot remove the
  # parent shell's history entry afterwards. Check the command before saving
  # instead. Skip leading parameter assignments such as FOO=bar.
  words=(${(z)entry})
  for command in $words; do
    [[ $command =~ '^[A-Za-z_][A-Za-z0-9_]*=' ]] || break
  done
  [[ $command == cd ]] && return 1
  if [[ -n $command ]] && ! whence -w -- "$command" >/dev/null 2>&1; then
    return 1
  fi

  [[ $entry != "$original" ]] || return 0

  # Keep HIST_IGNORE_SPACE behavior when adding the normalized entry manually.
  if [[ -n $entry && ! ( -o HIST_IGNORE_SPACE && $entry == ' '* ) ]]; then
    print -sr -- "$entry"
  fi
  # Do not save the original entry after adding its normalized form.
  return 1
}
add-zsh-hook zshaddhistory _history_filter_entry

# Completion
compinit
zstyle ':completion:*' completer _complete _correct
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{[:lower:]}={[:upper:]}' 'r:|[._-]=* r:|=*' 'l:|=* r:|=*'
zstyle ':completion:*:descriptions' format ' %F{yellow}-- %d --%f'

# The stock _ssh_hosts returns as soon as a host from known_hosts matches,
# which hides matching aliases from ~/.ssh/config. Add candidates from both
# sources to the same completion result instead.
function _ssh_hosts() {
  local -a config_hosts
  local config
  local ret=1
  integer ind

  if [[ $IPREFIX == *@ ]]; then
    _combination -s '[:@]' my-accounts users-hosts \
      "users=${IPREFIX/@}" hosts "$@" && ret=0
  else
    _combination -s '[:@]' my-accounts users-hosts \
      ${opt_args[-l]:+"users=${opt_args[-l]:q}"} hosts "$@" && ret=0
  fi

  if (( ind = ${words[(I)-F]} )); then
    config=${~words[ind+1]} 2>/dev/null
  else
    config="$HOME/.ssh/config"
  fi

  if [[ -r $config ]]; then
    local key line host
    local -a lines=("${(@f)$(<"$config")}")
    local -a match_args
    local idx=1

    while (( idx <= $#lines )); do
      IFS=$'=\t ' read -r key line <<<"${lines[idx]}"
      if [[ $key == ((#i)match) ]]; then
        match_args=(${(z)line})
        while (( $#match_args >= 2 )); do
          if [[ ${match_args[1]} == (#i)(canonical|final|(|original)host) ]]; then
            key=Host
            line="${match_args[2]//,/ }"
            break
          fi
          shift 2 match_args
        done
      fi

      case $key in
        ((#i)include)
          lines[idx]=("${(@f)$(cd "${config:h}"; cat ${(z)~line})}") 2>/dev/null
          ;;
        ((#i)host(|name))
          for host in ${(z)line}; do
            [[ $host == *[*?]* ]] || config_hosts+=("$host")
          done
          ;&
        (*)
          (( ++idx ))
          ;;
      esac
    done

    if (( $#config_hosts )); then
      _wanted hosts expl 'remote host name' \
        compadd -M 'm:{a-zA-Z}={A-Za-z} r:|.=* r:|=*' "$@" $config_hosts && ret=0
    fi
  fi

  return ret
}

# Emacs editing and prefix-aware history search without an external plugin.
bindkey -e
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search
bindkey '^P' up-line-or-beginning-search
bindkey '^N' down-line-or-beginning-search
bindkey '^U' backward-kill-line

typeset -g _reload_zshrc_buffer
typeset -gi _reload_zshrc_cursor _reload_zshrc_restore _reload_zshrc_clear_screen

function _clear_screen_after_zshrc_reload() {
  (( _reload_zshrc_clear_screen )) || return
  _reload_zshrc_clear_screen=0
  echoti clear
}
add-zsh-hook precmd _clear_screen_after_zshrc_reload

function _restore_line_after_zshrc_reload() {
  (( _reload_zshrc_restore )) || return
  BUFFER=$_reload_zshrc_buffer
  CURSOR=$_reload_zshrc_cursor
  _reload_zshrc_restore=0
}
zle -N zle-line-init _restore_line_after_zshrc_reload

function my-widget-reload-zshrc() {
  local saved_buffer=$BUFFER
  local saved_cursor=$CURSOR
  # Publish commands entered in this shell before importing commands written
  # by other shells. -I limits the append to entries not written previously.
  fc -AI "$HISTFILE"
  source "$HOME/.zshrc"
  hash -r
  if [[ -n $TMUX ]] && (( $#TMUX_PROFILE_DIRECTORIES )); then
    tmux-profile --quiet-skips
  fi
  # Import history appended by other zsh processes, skipping entries that
  # are already present in this shell's history list.
  fc -RI "$HISTFILE"
  # Start a fresh ZLE session so its history cursor sees entries imported by
  # fc -RI. Restore the current edit buffer in zle-line-init.
  _reload_zshrc_buffer=$saved_buffer
  _reload_zshrc_cursor=$saved_cursor
  _reload_zshrc_restore=1
  # Clear in precmd, after this ZLE session has ended but before the next prompt.
  # Clearing from inside the widget makes ZLE restore the old prompt first.
  _reload_zshrc_clear_screen=1
  BUFFER=
  zle accept-line
}
zle -N my-widget-reload-zshrc
bindkey '^L' my-widget-reload-zshrc

#
# Other configurations
#

function path-append() {
  local directory
  for directory in "$@"; do
    [[ -d "$directory" && ":$PATH:" != *":$directory:"* ]] &&
      PATH="${PATH:+$PATH:}$directory"
  done
}

function path-prepend() {
  local directory
  for directory in "$@"; do
    [[ -d "$directory" && ":$PATH:" != *":$directory:"* ]] &&
      PATH="$directory${PATH:+:$PATH}"
  done
}

if [[ $(uname) == Linux ]]; then
  alias ls='ls -F --color=auto'
else
  alias ls='ls -FG'
fi

export WORDCHARS=''
export EDITOR=vi VISUAL=vi
export LESS='-i -M -R -X -z-4'
export BC_ENV_ARGS=-l

path-prepend "$HOME/opt/bin"
path-prepend "$HOME/.local/bin"
path-append /usr/sbin /sbin
export GOPATH="$HOME/opt/go"
path-prepend "$GOPATH/bin" "$HOME/opt/node/bin"
export GEM_HOME="$HOME/opt/ruby/gems"
path-prepend "$GEM_HOME/bin"
export COMPOSER_HOME="$HOME/opt/php/composer"
path-prepend "$HOME/opt/php/bin" "$COMPOSER_HOME/vendor/bin"
export PYTHONUSERBASE="$HOME/opt/python"
path-prepend "$PYTHONUSERBASE/bin"
export PATH

function my-widget-set-window-title() {
  print -Pn '\e]2;%20>...>${ZSH_PROMPT_HOSTNAME:-%M} %25<...<%d\a'
}
add-zsh-hook chpwd my-widget-set-window-title
add-zsh-hook precmd my-widget-set-window-title

# Save each directory so Control+O can undo Control+Q, including repeated moves.
function my-widget-cdup() { pushd .. >/dev/null; zle reset-prompt }
zle -N my-widget-cdup
bindkey '^Q' my-widget-cdup

function my-widget-popd() { popd >/dev/null; zle reset-prompt }
zle -N my-widget-popd
bindkey '^O' my-widget-popd

function my-widget-peco-select-history() {
  if (( ! $+commands[peco] )); then
    zle history-incremental-search-backward
    return
  fi

  local reverse_command=tac
  (( $+commands[tac] )) || reverse_command='tail -r'
  BUFFER=$(fc -l -n 1 | eval "$reverse_command" | peco --query "$LBUFFER")
  CURSOR=$#BUFFER
  zle -R -c
}
zle -N my-widget-peco-select-history
bindkey '^R' my-widget-peco-select-history

typeset -ga TMUX_PROFILE_DIRECTORIES=()

function tmux-profile() {
  local quiet_skips=0
  if [[ ${1:-} == --quiet-skips ]]; then
    quiet_skips=1
    shift
  fi

  local session=${1:-0}
  local -a directories=("${TMUX_PROFILE_DIRECTORIES[@]}")
  local directory index pane_id pane_command window_index
  local -A window_exists
  local result=0

  if (( $#directories == 0 )); then
    print -u2 -r -- 'tmux-profile: TMUX_PROFILE_DIRECTORIES is empty'
    return 1
  fi

  for directory in $directories; do
    if [[ ! -d $directory ]]; then
      print -u2 -r -- "tmux-profile: directory does not exist: $directory"
      return 1
    fi
  done

  if ! tmux has-session -t "$session" 2>/dev/null; then
    tmux new-session -d -s "$session" -c "$directories[1]" || return
  fi

  for window_index in ${(f)"$(tmux list-windows -t "$session" -F '#{window_index}')"}; do
    window_exists[$window_index]=1
    tmux set-window-option -u -t "$session:$window_index" \
      @tmux_profile_directory 2>/dev/null || true
  done

  for (( index = 1; index <= $#directories; ++index )); do
    directory=$directories[$index]

    if [[ -z ${window_exists[$index]:-} ]]; then
      tmux new-window -d -t "$session:$index" -c "$directory" || return
      window_exists[$index]=1
      tmux set-window-option -t "$session:$index" \
        @tmux_profile_directory "$directory" || return
      continue
    fi

    tmux set-window-option -t "$session:$index" \
      @tmux_profile_directory "$directory" || return
    pane_id=$(tmux display-message -p -t "$session:$index" '#{pane_id}') || return

    if [[ $pane_id == ${TMUX_PANE:-} ]]; then
      builtin cd -- "$directory" || return
      continue
    fi

    pane_command=$(tmux display-message -p -t "$pane_id" '#{pane_current_command}') || return
    case $pane_command in
      zsh|-zsh|bash|-bash)
        tmux send-keys -t "$pane_id" C-u "cd -- ${(q)directory}" Enter || return
        ;;
      *)
        if (( ! quiet_skips )); then
          print -u2 -r -- \
            "tmux-profile: skipped window $index ($pane_command is running)"
        fi
        result=1
        ;;
    esac
  done

  return $result
}

function tmux-auto() {
  local session=0

  if ! tmux has-session -t "$session" 2>/dev/null; then
    if (( $#TMUX_PROFILE_DIRECTORIES )); then
      tmux-profile "$session" || return
    else
      tmux new-session -d -s "$session" || return
    fi
  fi

  tmux attach-session -t "$session"
}

function update-zsh-config() {
  local config_dir="$HOME/.local/share/zsh-config"

  command git -C "$config_dir" pull --ff-only || return
  exec zsh
}

#
# Create ~/.config/zsh
#

() {
  local private_zsh_dir="$HOME/.config/zsh"
  mkdir -p "$private_zsh_dir"

  [[ -e "$private_zsh_dir/private.zshenv.zsh" ]] || : > "$private_zsh_dir/private.zshenv.zsh"

  if [[ ! -e "$private_zsh_dir/private.zshrc.zsh" ]]; then
    print -r -- '# blue
# ZSH_PROMPT_COLOR='"'"'%F{black}%K{blue}'"'"'

# red
# ZSH_PROMPT_COLOR="%F{white}%K{red}"

# hostname
# ZSH_PROMPT_HOSTNAME="example.com"
' > "$private_zsh_dir/private.zshrc.zsh"
  fi
}

#
# Load settings which should not be committed to the repository.
#

source "$HOME/.config/zsh/private.zshrc.zsh"

#
# Set prompt
#

source "$HOME/.local/share/zsh-config/prompt.zsh"
