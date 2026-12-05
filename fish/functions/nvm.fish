function nvm
    set -l new_path (bash -c 'source "$NVM_DIR/nvm.sh" --no-use; nvm "$@" >&2 && echo "$PATH"' nvm $argv)
    and set -gx PATH (string split : $new_path)
end
