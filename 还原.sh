#!/bin/zsh
# 停掉组件，恢复原来的壁纸，程序移进废纸篓
D=~/Library/Application\ Support/雪河; L=~/Library/LaunchAgents/com.coordinate.xuehe.plist
launchctl bootout gui/$UID/com.coordinate.xuehe 2>/dev/null
[[ -f "$D/原壁纸设置.plist" ]] && cp "$D/原壁纸设置.plist" ~/Library/Application\ Support/com.apple.wallpaper/Store/Index.plist && killall WallpaperAgent
# 待办.md 和 备忘.md 是你写的东西，留在原处
for f in "$L" ~/Applications/雪河.app "$D/原壁纸设置.plist" "$D/雪河壁纸.heic" "$D/claude" "$D/agy"; do [[ -e "$f" ]] && mv "$f" ~/.Trash/"$(date +%H%M%S)_${f:t}"; done
