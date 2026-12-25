# FIRST ANGEL 电量协议（USB HID）

2026-12-25 实测还原。设备：**ROSE FIRST ANGEL**（ROSESELSA 头戴耳机）。

## 1. 传输层

| 项 | 值 |
| --- | --- |
| 设备 | USB 复合设备 `USB\VID_38FF&PID_0001\...`，product `ROSE FIRST ANGEL` |
| 接口 | `MI_00` = MEDIA（音频），`MI_03` = HIDClass（3 个 collection） |
| 用的 collection | `MI_03&Col03` |
| usage_page / usage | `0xFF66` / `0x01` |
| 传输 | HID，64 字节报文（含 report id 字节） |

> 这台耳机**不是** BLE 设备：本机 `BleakScanner` 报 `No Bluetooth adapter found`，HID 枚举里能直接看到它。
> 官方 Roselink 客户端也是走 `rose_usb_hid_plugin.dll`（`HidD_SetOutputReport` / `HidD_GetInputReport` / `GetFeature`）。

同一接口下另外两个 collection 与电量无关：

| collection | usage_page | report id | 说明 |
| --- | --- | --- | --- |
| `Col01` | 0x000C | `0x01` | 媒体键（IN 2 B） |
| `Col02` | 0xFFAB | `0xAB` | 另一路厂商通道（IN 63 B / OUT 63 B），未参与电量 |

## 2. 查询帧（主机 → 设备）

report id **`0xFF`**，64 字节：

| offset | 字节数 | 含义 | 取值 |
| --- | --- | --- | --- |
| 0 | 1 | report id | `0xFF` |
| 1 | 1 | seq | **必须 `0x01`**（`0x00` 单发无响应） |
| 2 | 1 | size | `0x1E`（= 1 个命令 id + 29 个属性 id） |
| 3 | 1 | 命令 id | `0xFA` = 订阅全部属性 |
| 4..32 | 29 | 属性 id 列表 | 见下 |
| 33 | 1 | sum8 | `sum(bytes[2:33]) & 0xFF`（seq=0x01 → `0xEA`） |
| 34 | 1 | 结束符 | `0xAA` |
| 35..63 | 29 | 填充 | `0x00` |

属性 id（29 个，顺序固定）：

```
01 07 08 09 0C 0D 0E 12 2A 2B 2C 2D 2E 2F 31 32 33 36 37 38 39 3A 3B 3C 3D 3F 45 46 49
```

只有 **整条 29 属性订阅帧 + seq=0x01** 才能拿到回应；只订阅 `0x0C` 或 seq=0x00 都收不到任何帧。

## 3. 回应帧（设备 → 主机）

report id **`0xDD`**，64 字节：

```
DD <seq> <TLV 列表> … <sum8> AA <0x00 填充>
```

- TLV 列表从 offset **2** 开始，`item = <size u8><id u8><value: size-1 字节>`，步进 `1 + size`
- `[61] = sum(bytes[2:61]) & 0xFF`
- `[62] = 0xAA`
- `[63] = 0x00`（填充）

### 电量

| 项 | 值 |
| --- | --- |
| TLV id | **`0x0C`** |
| size | `0x04`（size 字节 + id 字节 + **3 字节 value**） |
| value | `00 00 <percent>` |
| 百分比位置 | `value[2]`，帧内**绝对偏移 `[37]`** |
| 取值范围 | 0–100，十进制，**1:1 无缩放、无掩码** |

在 frame offset 33..37 上看就是固定 5 字节：

```
[33]=0x04  [34]=0x0C  [35]=0x00  [36]=0x00  [37]=percent
```

### 实测样本（电量 48%）

```
dd 27 15 01 01 03 02 00 03 00 04 00 05 00 11 02 12 00 13 00 14 00 15 00
02 07 00 02 08 01 02 09 04 04 0c 00 00 30 04 0d 05 01 02 02 0e 01 02 12 00
02 2a a0 02 2b 00 02 2c 03 02 2d 03 86 aa 00 00
                     ^^ [37]=0x30 = 48
```

其他 id：`0x01`（size 0x15，属性能力表）、`0x07=00`、`0x08=01`、`0x09=04`、`0x0D=05 01 02`、
`0x0E=01`、`0x12=00`、`0x2A=a0`、`0x2B=00`、`0x2C=03`、`0x2D=03`；第二帧还有 `0x2E`…`0x3F`。

### 校验和是强制的

| 实验 | 结果 |
| --- | --- |
| 把 `[37]` 从 `0x30` 改成 `0x20` 并重算 sum8 | Roselink 界面 **48% → 32%** |
| 只改 `[37]`、不重算 sum8 | Roselink 界面显示 **“—”**（整帧被校验和丢弃） |
| 改 `value[0]` `00→01`（保留 percent 0x30、重算 sum8） | 界面与基线**像素级一致** → 无充电位 |
| 双耳 / 发射器独立电量 | 帧里只有 `id=0x0C` 一个电量项 → 不存在 |

## 4. 读取流程（最小实现）

```python
import hid, time

VID, PID, USAGE_PAGE = 0x38FF, 0x0001, 0xFF66
PROP_IDS = [0x01,0x07,0x08,0x09,0x0C,0x0D,0x0E,0x12,0x2A,0x2B,0x2C,0x2D,0x2E,0x2F,
            0x31,0x32,0x33,0x36,0x37,0x38,0x39,0x3A,0x3B,0x3C,0x3D,0x3F,0x45,0x46,0x49]

def build_subscribe(seq):
    body = bytes([len(PROP_IDS)+1, 0xFA]) + bytes(PROP_IDS)
    frame = bytes([0xFF, seq]) + body + bytes([sum(body) & 0xFF, 0xAA])
    return frame + bytes(64 - len(frame))

d = next(x for x in hid.enumerate()
         if x['vendor_id']==VID and x['product_id']==PID and x['usage_page']==USAGE_PAGE)
dev = hid.device(); dev.open_path(d['path'])
dev.write(build_subscribe(0x01))            # seq 必须是 0x01
while True:
    rep = bytes(dev.read(64, 1500))
    if not rep or rep[0] != 0xDD: continue
    if rep[62] == 0xAA and (sum(rep[2:61]) & 0xFF) != rep[61]: continue   # 坏帧丢弃
    # TLV 遍历，id==0x0C 时 value[2] 就是百分比
    break
```

完整可运行版本：`probe/first_angel_battery.py`。

## 5. 背景：为什么不是 BLE

静态分析（`roselink.exe` 的 Dart AOT `data/app.so`）里确实能找到一组 BLE 私有 UUID
`0000AE00/AE01/AE02-0000-1000-8000-00805F9B34FB` + CCCD `0x2902`，以及连接状态机里的
`FIRST_ANGEL` 设备枚举。但那是 Roselink **移动端 / BLE 版本**的代码路径；Windows 桌面上这台耳机
是 USB 接入、走 HID，`app.so` 里 `0x180F`/`0x2A19`（标准 BAS）零命中，所以标准 GATT 电量也读不到。

在本机实测：`bleak` 抛 `BleakBluetoothNotAvailableError: No Bluetooth adapter found`，
`Get-PnpDevice -Class Bluetooth` 为空。要在这台机器上读电量，只能走 HID。
