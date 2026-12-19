# desktop-delta

[![macOS checks](https://github.com/wunianze666-netizen/desktop-delta/actions/workflows/macos.yml/badge.svg?branch=main)](https://github.com/wunianze666-netizen/desktop-delta/actions/workflows/macos.yml)

English · [简体中文](README.zh-CN.md) · [MIT](LICENSE)

Compare the apparent size and process tree resident memory (RSS) of two local macOS `.app` builds. The command runs A and then B, streaming JSON Lines with elapsed times, PIDs and a final comparison. It uses macOS tools and frameworks only.

![OpenCode on arm64 macOS, with five samples per build. Rune had a 1.93% larger bundle and 33.13% lower median tree RSS in this early window.](demo/preview.png)

**Explore the recorded run** with `open demo/index.html` from the repository root. The [standalone demo](demo/index.html) works offline. Drag the slider or use the arrow keys to inspect both builds at each sample. No app is launched by the demo.

## Compare your own builds

Use trusted, disposable test copies. Save your work and quit existing instances first. The CLI launches the bundle executable directly and requests termination after sampling. Applications may use your normal profile, change preferences or access the network. For isolation, use a test account or an app-specific launch environment.

```sh
./desktop-delta '/path/Old Build.app' '/path/New Build.app' 10 1 5 > run.jsonl
tail -1 run.jsonl
```

The three optional arguments are positional. Seconds may be fractional.

| Argument | Default | Meaning |
|---|---:|---|
| `samples` | 10 | Number per build, integer from 1 to 10000 |
| `interval_s` | 1 | Wait between snapshots, greater than 0 and at most 3600 s |
| `warmup_s` | 5 | Wait after each launch, 0 to 3600 s |

- `launch` records bundle metadata, the root PID and sampling parameters. `sample` includes actual `elapsed_s`, `tree.pids` and summed `tree.rss_kib`. Snapshot overhead adds to the requested interval.
- `summary` contains A, B, `delta` (B − A) and `percent` (100 × delta / A, or `null` for a zero baseline). Check the exit status. Errors go to stderr and a partial capture may lack a summary. Review local paths and PIDs before sharing logs.
- Before either launch, the CLI checks for matching running apps by bundle ID and process path. These checks can race with other launches. It requests GUI quit for its own matching root or uses `NSTask` termination, then waits up to five seconds. Detached helpers and interrupted runs may leave processes behind. Check their ownership before another run.

## Reproduce the OpenCode example

[Recorded JSONL](measurements/opencode/run.jsonl) · [Versions, downloads, SHA-256 and commands](measurements/opencode/README.md) · [Launch script](measurements/opencode/run.sh)

The example used two verified official arm64 DMGs on macOS 26.5.1. From the repository root, pass the mounted bundles in the order shown. The script checks code signatures and Gatekeeper, creates separate temporary profiles, and prints their location to stderr. It leaves them available for inspection. Check for detached services before removing them.

```sh
bash measurements/opencode/run.sh '/path/v1.17.0/OpenCode.app' '/path/v2.6.4/OpenCode.app' > opencode.jsonl
```

This single run sampled at about 3.0–5.4 seconds after launch (3 s warmup, five samples, 0.5 s waits). Electron 1.17.0 had a median of 994144 KiB and Rune 2.6.4 had 664816 KiB. Rune logged plugin sync failures and a background browser download. Its memory was still rising. Longer trials saw early exits. The two versions also differ in functionality. This window cannot establish steady-state savings or isolate the effect of the framework.

`package_kib` measures apparent size via `du -Ask`. Disk allocation, downloads and later profile data differ. Each `ps` snapshot follows parent PIDs and sums RSS. Shared pages may count more than once. Detached services, compressed memory, GPU use and peaks between samples may be missed. `median_rss_kib` and `peak_rss_kib` describe the sampled totals. Repeat with matched workloads and reverse the run order to assess caching effects.

## Checks

`bash test.sh` exercises controlled temporary bundles, child memory, existing-process protection and early exits. `node demo/check.mjs` verifies local Markdown links and recomputes the demo statistics. Node is only needed for development. After replacing the fixture, run `node demo/check.mjs --refresh` and review the labels, text and preview against the new capture. The [macOS workflow](.github/workflows/macos.yml) runs checks without downloading OpenCode.
