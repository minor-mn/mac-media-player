#!/bin/sh
# MacMediaPlayer を消す。
#   curl -fsSL https://raw.githubusercontent.com/minor-mn/mac-media-player/main/scripts/uninstall.sh | sh
set -eu
app=/Applications/MacMediaPlayer.app

rm -rf "$app"
echo "アンインストールしました。"
