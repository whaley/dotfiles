#!/usr/bin/env bash
#
# Open kitty windows from AeroSpace.
#
#   (no argument)  Open a new kitty OS window on the current workspace.
#   weechat        Bring the kitty window running weechat to the current workspace and focus it,
#                  or open one if there isn't one yet.
#
# This talks to kitty over its remote control socket, so kitty needs allow_remote_control
# socket-only and listen_on unix:/tmp/kitty-socket in its config (kitty appends -<pid> to the
# socket path).  When kitty isn't running it's launched through LaunchServices instead, so macOS
# still keeps a single kitty instance, and the window it opens on its own is used.
#
# The weechat window is found by its kitty window title ("weechat").
#
# Usage: kitty_open.sh [weechat]

set -euo pipefail

usage="Usage: $(basename "$0") [weechat]"
what=${1:-}

weechat_title=weechat
weechat_match="title:^${weechat_title}\$"

kitty_pid=$(pgrep -ax kitty | head -1 || true)

kitty() {
    kitten @ --to "unix:/tmp/kitty-socket-$kitty_pid" "$@"
}

# Captured up front, since opening or focusing a kitty window can switch workspaces.
current_workspace=$(aerospace list-workspaces --focused)

# Move the window with the given AeroSpace window id to the workspace we started on and focus it.
bring_here() {
    aerospace move-node-to-workspace --focus-follows-window --window-id "$1" "$current_workspace"
}

# Open a new kitty OS window on the current workspace and focus it.  Arguments are passed on to
# kitty's launch command, e.g. --title and the program to run.
open_window() {
    local known_ids new_id=""
    # kitty often hands focus back to its previous key window right after creating the new one,
    # so find the new window and focus it explicitly.  The trailing "none" keeps grep from
    # excluding everything when kitty has no windows open.
    known_ids=$(aerospace list-windows --monitor all --pid "$kitty_pid" --format '%{window-id}'; echo none)
    kitty launch --type os-window "$@" > /dev/null
    for _ in {1..50}; do
        new_id=$(aerospace list-windows --monitor all --pid "$kitty_pid" --format '%{window-id}' | grep -vxF "$known_ids" | head -1 || true)
        [ -n "$new_id" ] && break
        sleep 0.1
    done
    # kitty may open the window on its previous key window's workspace, so pull it back to the
    # workspace we started on before focusing it
    [ -n "$new_id" ] && bring_here "$new_id"
}

case "$what" in
    "")
        if [ -n "$kitty_pid" ]; then
            open_window
        else
            open -a kitty
        fi
        ;;
    weechat)
        if [ -z "$kitty_pid" ]; then
            # Launched untitled and just this window is titled over remote control, since --title
            # would apply to every window this kitty instance ever opens.
            open -a kitty --args weechat
            for _ in {1..50}; do
                kitty_pid=$(pgrep -ax kitty | head -1 || true)
                [ -n "$kitty_pid" ] && kitty set-window-title "$weechat_title" 2>/dev/null && exit 0
                sleep 0.1
            done
            echo "Timed out waiting for kitty to start" >&2
            exit 1
        fi
        # kitty's platform_window_id for an OS window is the same id AeroSpace uses.  ls fails when
        # nothing matches, in which case open a new weechat window.
        weechat_id=$(kitty ls --match "$weechat_match" 2>/dev/null | jq -r '.[0].platform_window_id // empty' || true)
        if [ -n "$weechat_id" ]; then
            # A minimized window isn't on any workspace, so AeroSpace can't move it until kitty
            # has restored it
            if ! bring_here "$weechat_id" 2>/dev/null; then
                kitty focus-window --match "$weechat_match"
                for _ in {1..20}; do
                    bring_here "$weechat_id" 2>/dev/null && break
                    sleep 0.1
                done
            fi
            # also selects weechat's tab, should it share the OS window with others
            kitty focus-window --match "$weechat_match"
        else
            open_window --title "$weechat_title" weechat
        fi
        ;;
    *)
        echo "$usage" >&2
        exit 1
        ;;
esac
