# FIRST ANGEL 电量接口 · BatteryHub 适配

**ROSE FIRST ANGEL**（ROSESELSA 头戴耳机，USB `38FF:0001`）没有走标准的 GATT Battery Service，
官方 Roselink 客户端用一条 **USB HID 私有属性通道**读电量。本项目还原了这条通道，并把它做成
`headsetcontrol.exe` 的替代品（shim），让 [BatteryHub] 直接在界面里显示耳机电量。

![BatteryHub Dashboard](docs/img/batteryhub_dashboard.png)

> `FIRST ANGEL (Headset) · HeadsetControl · Connected · 48%`

## 你需要什么

- Windows 10 / 11 x64
- BatteryHub 1.1.4（安装后目录里有 `BatteryHub.exe` 和 `headsetcontrol.exe`）
- ROSE FIRST ANGEL 耳机（USB 连接）

## 安装

### 方式一：改版安装包（推荐）

从 **Releases** 下载 `BatteryHub-Setup-1.1.4-first-angel.exe` 双击安装即可。
它是一份 NSIS 安装包，内容 = BatteryHub 1.1.4 原版程序 + shim + 原版 HeadsetControl，
安装路径 / 启动项 / 卸载项与原版一致（装好后 Dashboard 直接出现 FIRST ANGEL 电量）。
支持静默安装：`BatteryHub-Setup-1.1.4-first-angel.exe /S /D=<目标目录>`。

### 方式二：只替换后端 exe（给已装好 BatteryHub 的人）

从 **Releases** 下载 `first-angel-shim-1.0.0.zip`，解压后执行：

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

`install.ps1` 做三件事：

1. 把原来的 `headsetcontrol.exe` 改名备份成 `headsetcontrol.orig.exe`
2. 把 shim 复制成 `headsetcontrol.exe`
3. 打印两个文件的 SHA256

之后重启 BatteryHub（托盘右键退出再启动），等过一个 50 秒轮询周期，Dashboard 里就会出现
`FIRST ANGEL (Headset) · HeadsetControl · Connected · NN%`。

手动安装等价于：

```powershell
cd "$env:LOCALAPPDATA\Programs\BatteryHub"
ren headsetcontrol.exe headsetcontrol.orig.exe
copy <解压目录>\headsetcontrol.exe .
```

> `headsetcontrol.orig.exe` 必须留在同目录——shim 会把除电量查询以外的所有调用原样转交给它，
> 所以其他 32 款 HID 耳机的功能不受影响。

## 卸载 / 回滚

```powershell
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

或手动：

```powershell
cd "$env:LOCALAPPDATA\Programs\BatteryHub"
copy /Y headsetcontrol.orig.exe headsetcontrol.exe
del headsetcontrol.orig.exe
```

重启 BatteryHub 即可。

## 协议速览

同一条 USB 复合设备（`VID_38FF&PID_0001`）的 HID collection **Col03**，`usage_page 0xFF66`。

| 方向 | report id | 长度 | 说明 |
| --- | --- | --- | --- |
| 主机 → 设备 | `0xFF` | 64 B | 订阅 / 查询命令，命令 id `0xFA`，带 29 个属性 id |
| 设备 → 主机 | `0xDD` | 64 B | TLV 属性回应，`item = <size u8><id u8><value: size-1>` |

查询帧（64 字节）：

```
[0]=0xFF  [1]=seq(0x01)  [2]=0x1E  [3]=0xFA  [4..32]=29 个属性 id  [33]=sum8  [34]=0xAA  余位 0
```

属性 id：`01 07 08 09 0C 0D 0E 12 2A 2B 2C 2D 2E 2F 31 32 33 36 37 38 39 3A 3B 3C 3D 3F 45 46 49`
（`sum8 = sum(bytes[2:33]) & 0xFF`，seq=0x01 时是 `0xEA`）。

回应帧：`DD <seq> <TLV…> <sum8> AA`，`[61] = sum(bytes[2:61]) & 0xFF`，`[62] = 0xAA`。

**电量 = TLV `id=0x0C`，`value = 00 00 <percent>`，即帧内绝对偏移 `[37]`**；0–100 十进制，
**1:1 无缩放**。协议没有充电位，也没有双耳 / 发射器第二电量。

完整字节级说明：**[docs/PROTOCOL.md](docs/PROTOCOL.md)**。

## 实测（见 docs/VERIFICATION.md）

| 用例 | 结果 |
| --- | --- |
| `headsetcontrol.exe -b -o json --timeout 1500` | `device_count:1`，FIRST ANGEL `level:48`，exit 0，约 1.0–1.15 s |
| 关掉 Roselink 后重测 | 输出一致（不依赖官方客户端） |
| 拔掉设备 / 读失败 | 原版 JSON 原样输出，exit 0 |
| `--version` / `-b`（文本）/ `-d … -s …` | 原版行为原样透传 |
| BatteryHub 界面 | `FIRST ANGEL (Headset) · HeadsetControl · Connected · 48%` |

## 为什么要 shim 而不是改 BatteryHub

BatteryHub 1.1.4 是原生 C++（MinGW，无符号无 PDB），它自己的 BLE 通道硬编码了标准
Battery Service `0x180F` / Battery Level `0x2A19`，接不了私有协议；而它找电池后端的逻辑是：

```
GetModuleFileNameW → <模块目录>\headsetcontrol.exe（GetFileAttributesW 命中即用）→ SearchPathW
```

轮询命令只有一条模板：`"<安装目录>\headsetcontrol.exe" -b -o json --timeout 1500`（每 50 秒一次，单次超时 30 秒）。
所以**换掉同目录的 `headsetcontrol.exe` 就是最小改动点**，不需要改 `BatteryHub.exe`、注册表或配置。

## 构建

```powershell
cd shim
powershell -ExecutionPolicy Bypass -File build.ps1
```

等价于：

```powershell
python -m PyInstaller --noconfirm --clean --onefile --console --name headsetcontrol `
  --distpath .\dist --workpath .\build --specpath . --hidden-import hid headsetcontrol_shim.py
```

依赖：Python 3.12、PyInstaller 6.22.3、`hidapi` 0.16.0（`pip install hidapi`）。

## 调试开关

| 环境变量 | 作用 |
| --- | --- |
| `HSC_SHIM_DEBUG=1` | stderr 输出诊断 |
| `HSC_SHIM_NO_DEVICE=1` | 跳过 HID，模拟设备不在 |
| `HSC_SHIM_ORIG=<path>` | 指定另一份原版 exe |

## 仓库结构

| 路径 | 用途 |
| --- | --- |
| `shim/headsetcontrol_shim.py` | shim 源码（纯标准库 + `hidapi`） |
| `shim/build.ps1` | PyInstaller 构建 |
| `shim/install.ps1` / `uninstall.ps1` | 安装 / 卸载 |
| `shim/verify.ps1` | CLI 验证套件 |
| `probe/first_angel_battery.py` | 独立电量读取脚本（不依赖 BatteryHub） |
| `docs/PROTOCOL.md` | 字节级协议说明 |
| `docs/VERIFICATION.md` | 实测记录 |
| `installer/first-angel.nsi` | 改版安装包脚本（NSIS） |
| `installer/build-installer.ps1` | 打包改版安装包 |
| `docs/img/` | 截图证据 |

## Credits / License

- 本项目代码：MIT（见 `LICENSE`）
- 原版 `headsetcontrol.exe` 来自 [HeadsetControl] 4.3.0（GPL-3.0），本仓库不包含它
- [BatteryHub] 与本项目无关，本仓库不包含它

[BatteryHub]: https://github.com/
[HeadsetControl]: https://github.com/Sapd/HeadsetControl
