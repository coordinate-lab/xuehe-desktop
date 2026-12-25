#!/bin/zsh
# 给桌面的额度栏单独登录 Claude 官方命令行。登录存在自己的配置夹里，不动平时用的 Claude Code
D=~/Library/Application\ Support/雪河/claude
mkdir -p "$D"; chmod 700 "$D"
for v in ${(k)parameters[(I)ANTHROPIC_*]}; do unset $v; done
export CLAUDE_CONFIG_DIR="$D" PATH="/opt/homebrew/bin:$HOME/.local/bin:/usr/local/bin:$PATH"
cd "$D"
print "浏览器会打开 Claude 的登录页，选平时用的那个账号，点同意。\n"
claude auth login --claudeai && touch "$D/ok" && print "\n接好了，桌面额度栏半分钟内会更新。这个窗口可以关了。"
