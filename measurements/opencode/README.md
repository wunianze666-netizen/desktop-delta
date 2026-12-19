# OpenCode 桌面版首次启动早期 RSS 采样

本机为 Apple Silicon，macOS 26.5.1 (25F80)，使用 `desktop-delta` 基于 `f05bc58` 的测量逻辑和本次 GUI 退出修正。两款安装包均取自 `anomalyco/opencode` 的非预发布版本，文件名均为 `opencode-desktop-mac-arm64.dmg`。

| 版本 | 实现依据 | DMG 字节 | 官方资产 SHA-256 |
|---|---|---:|---|
| [A v1.17.0](https://github.com/anomalyco/opencode/releases/tag/v1.17.0) | [Electron](https://github.com/anomalyco/opencode/blob/v1.17.0/packages/desktop/package.json) | 142772942 | `3507d91237e60619bd25d1c9a719144141668b4849ea487b645e5f53d7aa3a5f` |
| [B v2.6.4](https://github.com/anomalyco/opencode/releases/tag/v2.6.4) | [Rune](https://github.com/anomalyco/opencode/blob/v2.6.4/packages/desktop/apps/desktop/src/main.rs) | 184144996 | `c78ddc0d21a18069bd50035165b42deb6e7e720f1671c1f8b90b49dce80d8caf` |

## 复现

在仓库根目录执行。先确认没有已运行的 OpenCode 实例。以下命令使用独立临时挂载点，校验失败时应停止。

```bash
set -eu
d=$(mktemp -d)
for v in v1.17.0 v2.6.4; do
  curl -fL "https://github.com/anomalyco/opencode/releases/download/$v/opencode-desktop-mac-arm64.dmg" -o "$d/$v.dmg"
  digest=$(curl -fsSL "https://api.github.com/repos/anomalyco/opencode/releases/tags/$v" | /usr/bin/perl -MJSON::PP -0777 -ne 'for (@{decode_json($_)->{assets}}){print substr($_->{digest},7) if $_->{name} eq "opencode-desktop-mac-arm64.dmg"}')
  echo "$digest  $d/$v.dmg" | shasum -a 256 -c -
  mkdir "$d/$v"
  hdiutil attach -readonly -nobrowse -mountpoint "$d/$v" "$d/$v.dmg"
done
bash measurements/opencode/run.sh "$d/v1.17.0/"*.app "$d/v2.6.4/"*.app > "$d/run.jsonl"
hdiutil detach "$d/v1.17.0"
hdiutil detach "$d/v2.6.4"
```

## 一次完整运行

两个主程序均为 `arm64` Mach-O，Info.plist 短版本分别为 1.17.0 和 2.6.4。两份 DMG 的 SHA-256 匹配，各自的 `codesign --verify --deep --strict` 成功，`spctl` 均返回 `accepted`、`Notarized Developer ID`。直接启动只读挂载中的主程序。实验脚本在临时副本中替换启动环境，A 和 B 各自使用空的 HOME、CFFIXED_USER_HOME、XDG 目录、临时目录和工作目录，A 另传 `--user-data-dir`。未登录、未打开项目，未关闭应用自身沙盒。临时目录隔离不等同于单独的系统账户，系统服务和网络仍可用。

先 A 后 B，预热 3 秒，各采 5 次，间隔等待 0.5 秒，含采样开销实际约 0.6 秒。原始 [run.jsonl](run.jsonl) 含时间、PID、样本及摘要。以下均为 KiB，包大小按 `du -Ask` 计算。

| 指标 | A Electron | B Rune | B − A | 变化 |
|---|---:|---:|---:|---:|
| .app 表观大小 | 374166 | 381398 | +7232 | +1.93% |
| RSS 中位数 | 994144 | 664816 | −329328 | −33.13% |
| RSS 观测峰值 | 1002992 | 779520 | −223472 | −22.28% |

A 在 3.001–5.401 秒记录 5 个进程，B 在 3.003–5.420 秒记录 2 个，含本地后台服务。A 日志显示服务已就绪。B 有两次插件同步连接被拒，并记录了后台下载浏览器引擎。B 的 RSS 从 645920 升至 774800 KiB，尚未稳定。包大小不含后续下载或解压到用户目录的内容。RSS 汇总会重复统计共享页、漏掉脱离进程树的服务和采样间峰值。不同版本还包含其他功能变化，不能把差异全部归因于框架，也不能推断持续使用的内存。

## 试跑与退出

额外外层沙盒与 Electron GPU 进程冲突，已舍弃该轮。原先直接终止任务导致 Electron 渲染器退出而根进程仍存活，现对本次创建、PID 和 bundle ID 均匹配的 GUI 实例优先请求正常退出，保留原 5 秒上限，`bash test.sh` 回归通过。较长预热试跑曾遇根进程提前退出，未确定原因，因此仅记录上述短窗口完整一轮，操作系统缓存可能已预热。

GUI 退出后 Rune 后台服务可能继续运行。此次核对日志记录的 PID、样本 PID 和独立临时目录内的可执行路径后，仅结束了本实验的残留进程。脚本不自动清理独立服务，复现时请先核对脚本打印的目录、日志及进程归属。请勿按程序名批量结束进程。
