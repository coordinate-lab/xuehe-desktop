# 雪河

同时开着好几场 AI 会话，谁在做、谁做完了、谁在等你回话？雪河把它们放进一条河里，常驻在 Mac 桌面上。

**Xuehe** is a native macOS desktop widget (Swift + Metal) that shows your Claude Code and Antigravity sessions as snow-capped stones along a river: which one is running, which one is done, and which one is waiting for your answer. Session data comes from local files; only the optional quota check goes online, through the official CLIs. The UI is in Chinese.

![演示](演示/演示.webp)

演示里的会话和待办都是编的，为了讲清楚加了镜头推拉、窗口收成石头的转场和字幕；卡片、动效是组件自己的。

## 桌面上有什么

| | |
|---|---|
| ![等你答](演示/等你答.jpg) | **船灯亮红，有一场在等你答。** 玻璃上就是那句问话，点开看停在哪，“去回答”跳回那场会话。 |
| ![正在做](演示/正在做.jpg) | **溪里的石头，是最近 10 场会话。** Claude 和反重力混排，越往下游越久没碰。荡着水圈的还在做；做完了，卡片自己换字。 |
| ![额度](演示/额度.jpg) | **三个小雪堆，是订阅额度。** Claude、GPT、反重力各一堆，用掉就化，翻新后重新堆满。按住能拖走。 |
| ![待办](演示/待办.jpg) | **右下角是营地。** 柴堆是待办，篝火是番茄钟，帐篷是备忘。 |
| ![天黑](演示/天黑.jpg) | **天色跟着钟点走。** 傍晚偏暖，入夜压成月下的蓝。 |

平时画面上没有字，指上去或点开才有。没有会话在等你时，点小船可以写一句话，在 Claude 里打开一份新会话草稿。

## 安装

需要 macOS 14 以上和 Xcode 命令行工具（`xcode-select --install`）。

1. 打开“系统设置 → 墙纸”，在“自然景观”里点“俯瞰优胜美地”（Yosemite from Above），等它下载完，大约 1 GB，再换回你原来的墙纸。雪河的河道是照着这段航拍的其中一帧量的，安装时会从你电脑里的这份视频取出那一帧。
2. 运行：

```bash
git clone https://github.com/coordinate-lab/xuehe-desktop.git
cd xuehe-desktop
./安装.sh
```

脚本会备份现在的墙纸设置，换上雪河的壁纸，把程序装到 `~/Applications/雪河.app`，并设成登录时启动。右键桌面上的船或石头有菜单，可以关掉水流、天色，或者退出。

撤掉它：`./还原.sh`。墙纸设置恢复成安装前的样子，程序移进废纸篓，待办和备忘留在原处。

取完壁纸，那段 1 GB 的航拍就可以在系统设置里删掉了。

### 接上额度

雪堆是淡影，说明这一家还没接。

- **Claude**：先装好官方命令行 `claude`，点开雪堆里的“去登录”。组件每十分钟运行一次 `claude -p "/usage"`。没登录时，用 Claude 应用自己留下的旧记录。
- **反重力**：先装好官方命令行 `agy`，同样点“去登录”。组件运行 `agy usage --json`。
- **GPT**：读本机模型路由 magpie 存下的 `~/.config/magpie/quotas.json`，没用 magpie 就一直是淡影。

两家的登录各放在单独的文件夹 `~/Library/Application Support/雪河/claude` 和 `…/agy`，不动你平时用的那份配置。

### 文件夹图标

<img src="素材/文件夹.png" width="120" alt="雪河文件夹图标">

给桌面上任意一个文件夹换上，最后一项不写就恢复原样：

```bash
~/Applications/雪河.app/Contents/MacOS/xuehe --folder-icon ~/Desktop/某个文件夹 素材/文件夹.png
```

## 数据从哪来

每 15 秒读一次本机文件，不用模型。会联网的只有上面两条查额度的官方命令。

| 内容 | 位置 |
|---|---|
| Claude 会话 | `~/Library/Application Support/Claude/claude-code-sessions/`，加 `~/.claude/projects/` 里对应日志的末尾 |
| 反重力会话 | `~/.gemini/antigravity/conversation_summaries.db`，加 `brain/` 里的正文 |
| 待办、备忘 | `~/Library/Application Support/雪河/待办.md`、`备忘.md` |

待办是普通的 Markdown（`- [ ] 事情`），你手改，或者让 agent 改，桌面 15 秒内跟上。

## 现在的限制

- Claude 会话指 Claude 桌面应用里的 Claude Code，只在终端里开的不会出现。
- 会话数据是两家应用的内部格式，应用大改版后可能要跟着改。
- 反重力没有打开某一场会话的链接，按钮只能把应用叫到前面；它也没有“等你答”的字段，组件看最后几句有没有问句，客气的反问也会亮灯。
- 只在主屏幕、只在雪河的壁纸上出现。换成别的壁纸，它自己收起来。
- 只在一台 Mac（3024×1964 屏幕）上长期用过。那台机器插电实测：组件占单核 5–6%，生着火 6–8%，系统合成窗口另多占约 12%，内存约 290 MB；被窗口盖住时组件不占 CPU。省电模式和“减弱动态效果”打开时，水自动停住。

## 改它

| 文件 | 管什么 |
|---|---|
| `main.swift` | 读会话、画石头和船、摆放和点击 |
| `Glass.swift` | 玻璃：折射、水滴、淌开和收回 |
| `Water.swift` | 流水、碎冰、天色 |
| `Camp.swift` | 待办、番茄钟、备忘 |
| `Quota.swift` | 额度和雪堆 |
| `素材/*.py` | Blender 渲染脚本，和把大图缩成桌面用图的脚本 |

`./build.sh` 只编译到 `build/雪河.app`，不安装。

- 看数据：`xuehe --dump`
- 出静帧：`xuehe --still 雪河壁纸.heic 输出.png boat+`。`quiet` 是平时，`boat` 是有会话在等，数字是第几颗石头，带 `+` 表示点开。
- 看某个钟点的天色：`xuehe --at 21.5`

**换壁纸**：石头的位置是 `main.swift` 里的 `bends`，按 1512×982 量出来的；水面数据 `河.bin` 和 `水.png` 由 `素材/river.py` 从壁纸量出，河的中心线是手描的。三处要一起换。

## 许可

代码和 `素材/` 里的图用 [MIT](LICENSE)。壁纸画面出自 Apple 的航拍，版权归 Apple，仓库里不带原图。
