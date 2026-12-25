#!/bin/zsh
# 给桌面的额度栏单独登录反重力官方命令行。登录存在自己的文件夹里，不动反重力应用
D=~/Library/Application\ Support/雪河/agy
mkdir -p "$D"; chmod 700 "$D"
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH" AGY_CLI_FORCE_FILE_TOKEN_STORAGE=1
A=$(command -v agy); cd "$D"
print "下面会打开反重力的命令行：选 Google 登录，用反重力应用里的那个账号。\n登录完看到输入框，输入 /quit 回车就行。\n"
HOME="$D" "$A"
HOME="$D" "$A" usage --json > /dev/null 2>&1 && touch "$D/ok" && print "\n接好了，桌面额度栏半分钟内会更新。这个窗口可以关了。" || print "\n还没登录上，再双击一次这个文件重来。"
