# desktop-delta

[![macOS checks](https://github.com/wunianze666-netizen/desktop-delta/actions/workflows/macos.yml/badge.svg?branch=main)](https://github.com/wunianze666-netizen/desktop-delta/actions/workflows/macos.yml)

[English](README.md) · 简体中文 · [MIT](LICENSE)

按 A、B 顺序启动两个本地 macOS 应用版本，比较应用包表观大小与进程树常驻内存（RSS），逐行输出 JSON 采样和摘要。

![OpenCode 启动早期实测，Rune 应用包大 1.93%，进程树 RSS 中位数低 33.13%](demo/preview.png)

在仓库根目录运行 `open demo/index.html`，点击右上角「中文」，拖动滑块或用方向键逐次核对采样。[离线演示](demo/index.html)只读取内嵌记录，无需启动应用。

## 比较本地版本

macOS 本地 A/B 原型，使用系统自带的 `osascript`（JXA）、AppKit、`du` 和 `ps`。只运行可信、可随时退出的测试副本。先保存工作并退出同一应用的其他版本，建议使用独立测试账户。

```sh
./desktop-delta '/path/Old Build.app' '/path/New Build.app' 10 1 5 > run.jsonl
tail -1 run.jsonl
```

三个可选参数依次为每版采样次数（默认 10，1–10000）、样本间等待秒数（默认 1，须大于 0）、启动后预热秒数（默认 5，可为 0）。秒数支持小数，上限 3600。先 A 后 B，直接运行 `Contents/MacOS` 下的 `CFBundleExecutable`，启动方式可能与 Finder 不同。没有自动操作界面、隔离应用数据或清空缓存，应用可能联网或更改偏好。比较时保持相同场景，交换顺序多跑几轮以观察缓存影响。

标准输出每行一个 JSON 对象。`launch` 记录路径、包标识、根 PID 和参数。`sample` 包含启动以来的实际秒数、当前树的 PID 列表与 RSS 合计。两轮成功才输出 `summary`，包含 A、B、`delta`（B − A）、`percent`（差值除以 A 再乘 100，基线为零时为 null）。出错时检查退出码及标准错误，已输出的行可用于定位中断处。

- `package_kib` 使用 `du -Ask` 的表观大小，以 KiB 计。APFS 克隆、压缩、稀疏文件等会使实际占用不同，下载包大小也需另测。
- 每次用同一份 `ps` 快照按 PPID 递归求和。`median_rss_kib` 为各次合计的中位数，`peak_rss_kib` 为观测最大值。RSS 会重复计算共享页，无法反映完整的压缩、换出或 GPU 内存，与活动监视器的内存占用口径不同。已脱离进程树的服务、短命进程和采样间峰值可能漏计。实际间隔含采样开销。
- 两版在开始前及各自启动前检查已注册的同 bundle ID 应用和进程路径，命中就退出。检查可能受权限、路径别名、命令行内容及并发启动影响。对本轮启动且标识匹配的 GUI 根进程优先请求正常退出，必要时通过 `NSTask` 请求终止，等待最多 5 秒，不按名称或采样 PID 批量杀进程。根进程提前退出会使本轮失败。独立 helper 或中断时的应用可能残留，复测前请对照日志检查。分享日志前请检查本地路径和 PID。应用自行转交给已有实例的行为无法完全防止。

## 可控验证

运行 `bash test.sh`，使用 macOS 自带 Perl 构造临时 `.app`，无需真实桌面应用。A/B 各启动一个子进程分配 4/32 MiB，B 多一个 1 MiB 文件。断言每版三条双进程记录、RSS 增量超过 16 MiB、包增量 1024 KiB、样本进程已退出、已有 B 保持存活且拒绝启动 A，以及根进程提前退出时无摘要。

一次本机结果为 A/B 包 3/1027 KiB，中位及观测峰值 RSS 均为 9168/37920 KiB，差 28752 KiB。样本只覆盖进程和统计逻辑，未验证实际 GUI 工作负载。

## 复现 OpenCode 实测

[原始 JSONL](measurements/opencode/run.jsonl) · [官方来源、校验值与复现步骤](measurements/opencode/README.md) · [启动脚本](measurements/opencode/run.sh)

在 macOS 26.5.1 上按顺序挂载两个官方 arm64 构建后，从仓库根目录运行以下命令。脚本验证签名和 Gatekeeper，分别创建临时用户目录，并在标准错误中打印其位置。目录保留供检查，移除前请核对是否有残留后台服务。

```sh
bash measurements/opencode/run.sh '/path/v1.17.0/OpenCode.app' '/path/v2.6.4/OpenCode.app' > opencode.jsonl
```

本次预热 3 秒，间隔等待 0.5 秒，各采样 5 次，覆盖启动后约 3.0–5.4 秒。Electron 1.17.0 和 Rune 2.6.4 的进程树 RSS 中位数分别为 994144 和 664816 KiB。Rune 日志出现插件同步失败及后台下载，RSS 仍在上升。较长预热试跑曾提前退出。两个版本还存在功能差异，单次启动早期数据无法推断稳定运行内存，也无法将差异单独归因于框架。

[macOS CI](.github/workflows/macos.yml) 使用受控样本，无需下载 OpenCode。开发时用 `node demo/check.mjs` 核对本地链接、原始统计值和演示数据。更新样本后运行 `node demo/check.mjs --refresh`，并检查版本标签、文案和预览图。CLI 和演示本身都无需 Node。
