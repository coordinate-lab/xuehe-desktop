#!/bin/zsh
# 编译到 build/雪河.app
set -eu
cd "${0:A:h}"
A=build/雪河.app/Contents
mkdir -p $A/MacOS $A/Resources
cp 素材/*.png 素材/河.bin 登录/*.command $A/Resources/
cat > $A/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.coordinate.xuehe</string>
<key>CFBundleName</key><string>雪河</string>
<key>CFBundleExecutable</key><string>xuehe</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
rm -f $A/MacOS/xuehe
swiftc -O -swift-version 5 main.swift Glass.swift Water.swift Camp.swift Quota.swift -o $A/MacOS/xuehe
codesign --force -s - build/雪河.app
