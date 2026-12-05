#!/bin/sh
# MacMediaPlayer をインストールする。
#   curl -fsSL https://raw.githubusercontent.com/minor-mn/mac-media-player/main/scripts/install.sh | sh
# 横に MacMediaPlayer.app がなければ（curl から動かしたとき）、最新の Release の zip を取ってきて、その中の install.sh を動かす。
# 横に MacMediaPlayer.app があれば（zip の中）、アプリを置いて、ダウンロードの隔離を外す。
set -eu
here=$(dirname "$0")

if [ ! -d "$here/MacMediaPlayer.app" ]; then
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT
  echo "ダウンロードしています…"
  curl -fsSL -o "$work/mac-media-player.zip" https://github.com/minor-mn/mac-media-player/releases/latest/download/mac-media-player.zip
  ditto -x -k "$work/mac-media-player.zip" "$work"
  sh "$work/mac-media-player/install.sh"
  exit
fi

cd "$here"
app=/Applications/MacMediaPlayer.app

rm -rf "$app"
cp -R MacMediaPlayer.app "$app"
xattr -dr com.apple.quarantine "$app"
echo "インストールしました。「アプリケーション」フォルダーの MacMediaPlayer から起動できます。"
