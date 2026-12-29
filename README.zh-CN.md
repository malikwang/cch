# cch

[English](README.md)

`cch` 是一个本地对话历史搜索工具，支持搜索 Claude Code、Codex CLI 和 Kiro CLI 的历史会话。
它会从本机 JSONL 会话文件中生成轻量缓存，通过 `fzf` 提供模糊搜索、会话预览，并可直接恢复选中的会话。

## 功能特性

- 搜索 Claude Code 历史记录，默认来源为 `~/.claude/projects`。
- 搜索 Codex 历史记录，默认来源为 `~/.codex/sessions`。
- 搜索 Kiro CLI 历史记录，默认来源为 `~/.kiro/sessions`。
- 通过 `--source claude`、`--source codex`、`--source kiro` 或 `--source all` 按来源过滤。
- 在 `fzf` 右侧窗口预览命中的会话内容。
- 使用 `Enter` 或 `Ctrl-R` 直接恢复选中的会话。
- 恢复 Kiro / Codex 会话前检测占用，若仍被其他进程打开则自动关闭占用进程并接管，而不是卡在初始化或报错。
- 建索引时排除明确标记的子代理会话，并按首条消息关键词和重复前缀隐藏其余噪音会话。
- 给常用会话设置别名，用 `cch @name` 直接恢复，或在列表里按 Tab 快速调出。
- 支持强制重建缓存或清理缓存后重建。

## 依赖

- Bash
- Python 3
- `fzf`
- `claude` CLI，用于恢复 Claude 会话
- `codex` CLI，用于恢复 Codex 会话
- `kiro-cli` CLI，用于恢复 Kiro 会话

如果缺少 `fzf`，请先安装：

```bash
brew install fzf          # 使用 Homebrew 的 macOS
sudo port install fzf     # 使用 MacPorts 的 macOS
sudo apt install fzf      # Ubuntu/Debian
```

## 安装

无需 clone，直接从 GitHub 最新 Release 安装：

```bash
mkdir -p "$HOME/.local/bin"
curl -fsSL https://github.com/malikwang/cch/releases/latest/download/cch -o "$HOME/.local/bin/cch"
chmod +x "$HOME/.local/bin/cch"
```

也可以使用安装脚本：

```bash
curl -fsSL https://github.com/malikwang/cch/releases/latest/download/install.sh | bash
```

如果想从源码安装，可以克隆仓库，并把可执行脚本链接到 PATH 中：


```bash
git clone git@github.com:malikwang/cch.git "$HOME/src/cch"
mkdir -p "$HOME/bin" "$HOME/.local/bin"
ln -sf "$HOME/src/cch/cch" "$HOME/bin/cch"
ln -sf ~/bin/cch ~/.local/bin/cch
```

## 使用方式

```bash
cch                         # 搜索全部会话
cch bug keyword             # 带初始关键词搜索全部会话
cch -s codex keyword        # 只搜索 Codex 会话
cch -s claude keyword       # 只搜索 Claude 会话
cch -s kiro keyword         # 只搜索 Kiro 会话
cch --rebuild               # 强制重建缓存
cch --clean                 # 清理缓存并重建
cch --cache                 # 输出缓存目录
cch @work                   # 直接恢复别名为 work 的会话
cch --aliases               # 列出已保存的别名
cch --unalias work          # 删除别名 work
cch --no-takeover           # 会话被占用时直接报错，不关闭占用进程（Kiro/Codex）
cch --no-blacklist          # 忽略黑名单，显示全部会话
```

## Kiro / Codex 会话占用

`kiro-cli` 打开会话时会加一把按会话的锁。在第二个终端恢复同一个会话 id，TUI 会
永远停在 `Initializing...`：底层 ACP 其实已经返回了
`Session is active in another process (PID N)`，但 TUI 没有把这个错误渲染出来，
只写进了 `/tmp/kiro-log/kiro-tui.log`。

`cch` 在恢复前会读取会话对应的 `.lock` 文件，判断里面记录的 PID 是否仍然存活。
默认直接接管：先让占用的 `kiro-cli chat` 进程正常退出（忽略 `SIGTERM` 时升级为
`SIGKILL`），清掉残留的锁文件，然后照常恢复。对话历史是持续写入 `.jsonl` 的，
关闭占用进程不会丢历史，但那个终端里还没发送的输入会丢掉。占用者已经退出的
残留锁会被忽略。

加 `--no-takeover`（或设 `CCH_KIRO_TAKEOVER=0`）则不动别的进程，`cch` 会直接
报错，并打印占用进程的 PID、tty、启动时间和几种处理方式。

Codex 是同类问题、机制不同：它每个 thread 只允许一个 writer，在别处还开着的会话
再 `codex resume` 会失败并报 `thread ... already has an active writer (code -32600)`。
Codex 自己在 `~/.codex/thread-writer-locks` 下的锁文件是空的建议性 flock，不记录
PID，所以 `cch` 用 `lsof`（没有则回退 `fuser`）在会话的 rollout `.jsonl` 上找出存活的
writer。默认会先关闭持有的 `codex` 进程再恢复；加 `--no-takeover`（或设
`CCH_CODEX_TAKEOVER=0`）则改为拒绝并打印占用者。当 `lsof`、`fuser` 都不可用时跳过
检测（恢复行为与之前一致）。

## 黑名单

自动化运行（子代理审查提示词、一次性 JSON 指令等）会留下一堆你几乎不会去恢复的
会话。`cch` 建索引时会先排除带明确子代理标记的会话，再在展示时用手工关键词和
重复前缀过滤其余噪音会话。

Claude 通过 `subagents/` 路径或 `isSidechain` 元数据识别子代理；Codex 子 thread
通过 `parent_thread_id` 识别；Kiro 子会话通过 `parent_session_id` 识别。Kiro 的
`session_created_reason` 没有用于判断，因为普通会话也会写成 `subagent`。

关键词来自两处，会合并使用：

- 黑名单文件，每行一个关键词。以 `#` 开头的行为注释，空行会被忽略。默认路径为
  `~/.config/cch/blacklist`（可用 `CCH_BLACKLIST_FILE` 覆盖）。
- `CCH_BLACKLIST` 环境变量，按换行分隔。

匹配为大小写不敏感的子串匹配，匹配对象仅为会话的**首条消息**（启动该会话的那条
prompt），因此只在对话正文里出现的关键词不会误伤想保留的会话。`~/.config/cch/blacklist`
示例：

```
# 隐藏子代理审查会话
Review Agent
Post-Analysis Review Agent
```

过滤发生在展示阶段，因此修改黑名单后无需重建缓存，下次运行即生效。重复前缀过滤
同样只看归一化后的首条消息：默认任意 64 字符前缀在剩余会话中出现至少 3 次即隐藏。
直接运行的 skill / slash 命令提示词不受这一动态规则影响，但明确子代理和手工关键词
过滤仍优先生效。设置 `CCH_DYNAMIC_PREFIX_LENGTH=0` 可关闭，也可通过下方对应变量调整
长度和阈值。加 `--no-blacklist` 可在单次运行中同时绕过关键词和重复前缀过滤。

## 别名

给常回去的会话打个标签，下次直接跳回去。

- 在列表里对某个会话按 `Ctrl-A`，输入一个名字即可设为别名。
- 用 `cch @name` 直接恢复该别名会话（不进列表）。
- 对某个会话按 `Ctrl-X` 可取消它的别名。
- 有别名的会话会置顶，并标记为 `★ @name`。按 `Tab` 在"全部"和"仅别名"之间切换。
- `cch --aliases` 列出所有别名；`cch --unalias NAME` 删除某个别名。

别名保存在 `~/.config/cch/aliases`（可用 `CCH_ALIAS_FILE` 覆盖），格式为
`名字<TAB>来源<TAB>session_id`，纯文本可手动编辑。若别名指向的会话已不在缓存里，
跳转时会给出提示。

## 快捷键

- `Enter` / `Ctrl-R`：直接恢复选中的会话。
- `Ctrl-A`：给选中的会话设置别名（提示输入名字）。
- `Ctrl-X`：取消选中会话的别名。
- `Tab`：切换"仅别名"视图。

## 环境变量

- `CLAUDE_DIR`：Claude 历史目录，默认 `~/.claude/projects`。
- `CODEX_DIR`：Codex 历史目录，默认 `~/.codex/sessions`。
- `KIRO_DIR`：Kiro 历史目录，默认 `~/.kiro/sessions`。
- `CCH_KIRO_BIN`：用于恢复的 Kiro CLI 可执行文件，默认 `kiro-cli`。
- `CCH_CACHE_DIR`：缓存目录，默认 `~/.cache/cch`。
- `CCH_SOURCE`：默认搜索来源，可选 `all`、`claude`、`codex` 或 `kiro`。
- `CCH_KIRO_TAKEOVER`：设为 `0` 时不关闭占用进程、直接报错，等价于 `--no-takeover`。
- `CCH_CODEX_TAKEOVER`：设为 `0` 时不关闭占用的 Codex 进程、直接报错，等价于 `--no-takeover`。
- `CCH_BLACKLIST`：换行分隔的关键词；首条消息命中任一关键词的会话会被隐藏。
- `CCH_BLACKLIST_FILE`：黑名单文件路径，默认 `~/.config/cch/blacklist`。
- `CCH_DYNAMIC_PREFIX_LENGTH`：自动重复前缀过滤使用的归一化首条消息前缀长度，默认 `64`；设为 `0` 关闭。
- `CCH_DYNAMIC_PREFIX_THRESHOLD`：同一前缀达到多少会话时自动隐藏，默认 `3`。
- `CCH_ALIAS_FILE`：别名文件路径，默认 `~/.config/cch/aliases`。

## 缓存说明

`cch` 默认把生成的索引文件存放在 `~/.cache/cch` 下。这些文件都可以从本地对话历史重新生成，不需要提交到仓库。
