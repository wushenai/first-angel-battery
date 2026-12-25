"""ROSE FIRST ANGEL (USB 38FF:0001) battery readout over HID, standalone.

Protocol (recovered 2026-12-25):
  Collection used : HID interface 3, usage_page 0xFF66 / usage 0x01 (Col03)
  Output report id: 0xFF  (63-byte payload)
  Input  report id: 0xDD  (63-byte payload)
  Frame layout    : [AA] ... ignored, main frame:
      DD <seq> <item>... <sum8> AA 00...
      item  = <size u8><id u8><value: size-1 bytes>
      sum8  = sum(bytes[2 : checksum_index]) & 0xFF
  Subscribe cmd   : FF <seq> 1E FA <29 property ids> <sum8> AA   (zeros to 64)
  Battery         : TLV id 0x0C value = 00 00 <percent>   (decimal percent, 1:1)
"""
import sys, time
import hid

VID, PID = 0x38FF, 0x0001
USAGE_PAGE = 0xFF66

PROP_IDS = [0x01, 0x07, 0x08, 0x09, 0x0C, 0x0D, 0x0E, 0x12,
            0x2A, 0x2B, 0x2C, 0x2D, 0x2E, 0x2F, 0x31, 0x32, 0x33,
            0x36, 0x37, 0x38, 0x39, 0x3A, 0x3B, 0x3C, 0x3D, 0x3F,
            0x45, 0x46, 0x49]


def find_device():
    for d in hid.enumerate():
        if d['vendor_id'] == VID and d['product_id'] == PID and d['usage_page'] == USAGE_PAGE:
            return d
    return None


def build_subscribe(seq, ids):
    body = bytes([len(ids) + 1, 0xFA]) + bytes(ids)   # size = 1(id) + len(ids)
    cks = sum(body) & 0xFF
    frame = bytes([0xFF, seq]) + body + bytes([cks, 0xAA])
    return frame + bytes(64 - len(frame))


def parse_tlv(report):
    """report: 64-byte input report, report id at [0] == 0xDD"""
    if len(report) < 3 or report[0] != 0xDD:
        return {}
    body = report[2:]
    out = {}
    i = 0
    while i < len(body):
        size = body[i]
        if size == 0:
            break
        if i + size >= len(body) + 1:
            break
        pid = body[i + 1]
        val = body[i + 2:i + 1 + size]
        out[pid] = val
        i += 1 + size
        if i < len(body) and body[i] == 0xAA:
            break
    return out


def main():
    d = find_device()
    if not d:
        print('device 38FF:0001 usage_page 0xFF66 not found')
        sys.exit(1)
    print('path:', d['path'].decode('ascii', 'replace'))
    dev = hid.device()
    dev.open_path(d['path'])
    try:
        # report id 0xFF goes first in the buffer for hidapi write on numbered-report device
        r1 = dev.write(build_subscribe(0x00, PROP_IDS))
        print('subscribe seq0 write ->', r1)
        time.sleep(0.12)
        r2 = dev.write(build_subscribe(0x01, PROP_IDS))
        print('subscribe seq1 write ->', r2)
        dev.set_nonblocking(0)
        t0 = time.time()
        props = {}
        while time.time() - t0 < 6.0:
            rep = dev.read(64, 1500)
            if not rep:
                continue
            rep = bytes(rep)
            print('%s IN %d: %s' % (time.strftime('%H:%M:%S'), len(rep), rep.hex(' ')))
            props.update(parse_tlv(rep))
        if 0x0C in props:
            v = props[0x0C]
            print('TLV id 0x0C value =', v.hex(' '))
            if len(v) >= 3:
                print('BATTERY_PERCENT =', v[2], '%')
        else:
            print('no id 0x0C in the frames read; props ids:', sorted(props))
    finally:
        dev.close()


if __name__ == '__main__':
    main()
