# 实测记录

环境：Windows 10.0.26300 x64，BatteryHub 1.1.4，HeadsetControl 4.3.0，ROSE FIRST ANGEL（USB `38FF:0001`）。

## 1. CLI

```
> headsetcontrol.exe -b -o json --timeout 1500
exit=0  ms=1148
{"name":"HeadsetControl","version":"4.3.0","api_version":"1.9","hidapi_version":"0.15.0",
 "device_count":1,
 "devices":[{"device":"FIRST ANGEL","id_vendor":"38FF","id_product":"0001",
             "battery":{"status":"BATTERY_AVAILABLE","level":48},
             "capabilities":[],"equalizer_presets_count":0}]}
```

| 用例 | 输出 | 结论 |
| --- | --- | --- |
| `-b -o json --timeout 1500`（Roselink 运行中） | `level 48`，exit 0 | PASS |
| 同上，先杀 Roselink | 同上（不依赖官方客户端） | PASS |
| 同上，3 次计时 | 1010 / 1079 / 1016 ms | PASS（< 5 s，BatteryHub 上限 30 s） |
| `--version` | `HeadsetControl 4.3.0` exit 0 | PASS |
| `-b`（文本模式） | `No supported device found` exit 1（原版行为原样透传） | PASS |
| `-d 38FF:0001 -l` | 原版自己的 `Error: missing required argument` exit 1（`-d` 一路未被拦截） | PASS |
| `HSC_SHIM_NO_DEVICE=1`（模拟拔出） | 原版 JSON 原样：`device_count:0, devices:[]`，exit 0 | PASS |

## 2. BatteryHub 端到端

重启 BatteryHub，等一个 50 秒轮询周期后：

| 探针 | 结果 |
| --- | --- |
| `status.json` | `{"key":"hsc:38FF:0001","name":"FIRST ANGEL","via":"HeadsetControl","percent":48,"live":true,"connected":true}` |
| `BatteryHub.exe --list` | `FIRST ANGEL  [HeadsetControl]  48%   (hsc:38FF:0001)` |
| `BatteryHub.exe --json` | 含 `{"key":"hsc:38FF:0001","name":"FIRST ANGEL","via":"HeadsetControl","kind":"headset","percent":48,…}` |
| 任务栏部件文本（UIA） | `FIRST ANGEL: 48%, Last reading: just now` |
| Dashboard 截屏 | `FIRST ANGEL (Headset) · HeadsetControl · Connected · 48%` |
| 历史页截屏 | 标题 `电量历史 - FIRST ANGEL`，最新 / 最低 / 最高 48% |

![Dashboard](img/batteryhub_dashboard.png)
![History](img/batteryhub_first_angel_final.png)

## 3. HID 帧校验

```
dd 27 15 01 … 04 0c 00 00 30 … 86 aa
[61]=0x86 == sum(bytes[2:61]) & 0xFF
[62]=0xAA
level = value[2] = 0x30 = 48（帧内绝对偏移 [37]）
```

## 4. 一个实现细节：`id_vendor` 必须是十六进制字符串

BatteryHub 用 `wcstoul(value, NULL, 16)`（RVA `0x14001f510`，调用点 `0x140106b30` / `0x140106b39`）
把 `id_vendor`/`id_product` 转成设备键 `hsc:<hex>:<hex>`。给 JSON **数字**时转换看不到宽字符串，
设备键会变成 `hsc:0000:0000`；给**十六进制字符串** `"38FF"` / `"0001"` 才是 `hsc:38FF:0001`。

## 5. BatteryHub 侧契约（静态确认）

| 项 | 值 |
| --- | --- |
| 找 headsetcontrol | `<模块目录>\headsetcontrol.exe`（`GetFileAttributesW` 命中即用）→ `SearchPathW`。函数 `0x140104fb0` |
| 命令行模板 | `"<安装目录>\headsetcontrol.exe" -b -o json --timeout 1500`，`WB_HSC_TEST_DEVICE` 非空时加 ` --test-device`。函数 `0x1401043d0` |
| 执行器 | `CreatePipe` + `CreateProcessW` + `PeekNamedPipe` 抓 stdout，函数 `0x1400f0270` |
| 单次超时 | 30000 ms（`0x1401067c1` = `0x7530`） |
| 轮询节流 | 50000 ms（`0x14007a59c` = `0xc350`），首次同步、之后后台单飞 |
| JSON 解析 | 从 stdout 第一个 `{` 起，读 `devices[]` → `device` / `id_vendor` / `id_product` / `battery.status` / `battery.level` / `capabilities` / `equalizer_presets*`。函数 `0x140106740` |
| status 枚举 | 只认 `BATTERY_CHARGING` / `BATTERY_AVAILABLE` |

## 6. 原始帧日志

`probe/probe_angel.log`：逐帧 hex 与校验和比对。
