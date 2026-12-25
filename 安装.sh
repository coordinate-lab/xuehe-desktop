#!/bin/zsh
# 备份原壁纸设置，换成雪河，装好组件并设为登录启动
set -eu
cd "${0:A:h}"
D=~/Library/Application\ Support/雪河; W=~/Library/Application\ Support/com.apple.wallpaper/Store/Index.plist
L=~/Library/LaunchAgents/com.coordinate.xuehe.plist
[[ -f 雪河壁纸.heic ]] || swift 取壁纸.swift 雪河壁纸.heic
./build.sh
mkdir -p "$D" ~/Applications ~/Library/LaunchAgents
[[ -f "$D/原壁纸设置.plist" ]] || cp -p "$W" "$D/原壁纸设置.plist"
cp 雪河壁纸.heic "$D/"
launchctl bootout gui/$UID/com.coordinate.xuehe 2>/dev/null || true
ditto build/雪河.app ~/Applications/雪河.app
cat > "$L" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>com.coordinate.xuehe</string>
<key>ProgramArguments</key><array><string>$HOME/Applications/雪河.app/Contents/MacOS/xuehe</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
</dict></plist>
P
~/Applications/雪河.app/Contents/MacOS/xuehe --set-wallpaper
launchctl bootstrap gui/$UID "$L"
