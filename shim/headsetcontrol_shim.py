"""headsetcontrol shim for BatteryHub 1.1.4.

BatteryHub looks for <install dir>\\headsetcontrol.exe and runs
    headsetcontrol.exe -b -o json --timeout 1500
This shim forwards every other invocation verbatim to headsetcontrol.orig.exe
(sitting next to it) and, for the battery+json query, reads the ROSE FIRST ANGEL
battery percent straight from USB HID (38FF:0001, usage_page 0xFF66) and appends
one device object to the JSON.
"""
import json
import os
import subprocess
import sys
import time

VID = 0x38FF
PID = 0x0001
USAGE_PAGE = 0xFF66

PROP_IDS = [0x01, 0x07, 0x08, 0x09, 0x0C, 0x0D, 0x0E, 0x12,
            0x2A, 0x2B, 0x2C, 0x2D, 0x2E, 0x2F, 0x31, 0x32, 0x33,
            0x36, 0x37, 0x38, 0x39, 0x3A, 0x3B, 0x3C, 0x3D, 0x3F,
            0x45, 0x46, 0x49]

BATTERY_TLV_ID = 0x0C
READ_BUDGET_MS = 3000          # stays far below BatteryHub's 30 s process timeout
ORIG_TIMEOUT_S = 20


def dbg(msg):
    if os.environ.get('HSC_SHIM_DEBUG'):
        try:
            sys.stderr.write('[shim] ' + msg + '\n')
            sys.stderr.flush()
        except Exception:
            pass


def build_subscribe(seq):
    body = bytes([len(PROP_IDS) + 1, 0xFA]) + bytes(PROP_IDS)
    cks = sum(body) & 0xFF
    frame = bytes([0xFF, seq]) + body + bytes([cks, 0xAA])
    return frame + bytes(64 - len(frame))


def parse_level(report):
    """report: 64-byte input report, report id at [0] == 0xDD."""
    body = report[2:]
    i = 0
    while i + 1 < len(body):
        size = body[i]
        if size == 0:
            break
        if i + 1 + size > len(body):
            break
        pid = body[i + 1]
        value = body[i + 2:i + 1 + size]
        if pid == BATTERY_TLV_ID and len(value) >= 3:
            pct = value[2]
            if 0 <= pct <= 100:
                return pct
        i += 1 + size
        if i < len(body) and body[i] == 0xAA:
            break
    return None


def read_battery(budget_ms=READ_BUDGET_MS):
    try:
        import hid
    except Exception as e:
        dbg('hid import failed: %r' % (e,))
        return None
    if os.environ.get('HSC_SHIM_NO_DEVICE'):
        dbg('HSC_SHIM_NO_DEVICE set: simulating unplugged device')
        return None
    deadline = time.time() + budget_ms / 1000.0
    try:
        node = None
        for d in hid.enumerate():
            if d['vendor_id'] == VID and d['product_id'] == PID and d.get('usage_page') == USAGE_PAGE:
                node = d
                break
        if node is None:
            dbg('no FIRST ANGEL HID collection')
            return None
        dev = hid.device()
        dev.open_path(node['path'])
        try:
            while time.time() < deadline:
                try:
                    dev.write(build_subscribe(0x01))
                except Exception as e:
                    dbg('write failed: %r' % (e,))
                    return None
                window_end = min(time.time() + 1.0, deadline)
                while time.time() < window_end:
                    rep = dev.read(64, 200)
                    if not rep:
                        continue
                    rep = bytes(rep)
                    if len(rep) >= 63:
                        rep = rep + bytes(64 - len(rep))
                        if rep[0] != 0xDD:
                            continue
                        if rep[62] == 0xAA and ((sum(rep[2:61]) & 0xFF) != rep[61]):
                            dbg('bad checksum, dropping frame')
                            continue
                    else:
                        if rep[0] != 0xDD:
                            continue
                    lvl = parse_level(rep)
                    if lvl is not None:
                        dbg('level=%d' % lvl)
                        return lvl
            return None
        finally:
            try:
                dev.close()
            except Exception:
                pass
    except Exception as e:
        dbg('read failed: %r' % (e,))
        return None


def orig_path():
    env = os.environ.get('HSC_SHIM_ORIG')
    if env and os.path.isfile(env):
        return env
    base = os.path.dirname(os.path.abspath(sys.executable if getattr(sys, 'frozen', False) else __file__))
    return os.path.join(base, 'headsetcontrol.orig.exe')


def wants_battery_json(argv):
    if '-d' in argv:
        return False
    has_b = any(a in ('-b', '--battery') for a in argv)
    has_json = False
    for i, a in enumerate(argv):
        if a in ('-o', '--output') and i + 1 < len(argv) and argv[i + 1].lower() == 'json':
            has_json = True
        elif a.lower() in ('-ojson', '--output=json'):
            has_json = True
    return has_b and has_json


def passthrough(orig, argv):
    try:
        proc = subprocess.run([orig] + argv)
        return proc.returncode
    except FileNotFoundError:
        sys.stderr.write('headsetcontrol.orig.exe not found next to the shim\n')
        return 127


def extract_json(raw):
    if not raw:
        return None
    text = raw.decode('utf-8', 'replace')
    start = text.find('{')
    if start < 0:
        return None
    try:
        obj = json.loads(text[start:])
    except Exception:
        try:
            obj, _ = json.JSONDecoder().raw_decode(text[start:])
        except Exception as e:
            dbg('json parse failed: %r' % (e,))
            return None
    return obj if isinstance(obj, dict) else None


def id_matches(item):
    def as_int(v):
        try:
            return int(str(v), 16) if isinstance(v, str) else int(v)
        except Exception:
            return None
    return as_int(item.get('id_vendor')) == VID and as_int(item.get('id_product')) == PID


def skeleton():
    return {
        'name': 'HeadsetControl',
        'version': '4.3.0',
        'api_version': '1.9',
        'hidapi_version': '0.15.0',
        'device_count': 0,
        'devices': [],
    }


def battery_json(orig, argv):
    try:
        proc = subprocess.run([orig] + argv, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                              timeout=ORIG_TIMEOUT_S)
        out, err, rc = proc.stdout, proc.stderr, proc.returncode
    except FileNotFoundError:
        dbg('orig exe missing')
        out, err, rc = b'', b'', 127
    except subprocess.TimeoutExpired:
        dbg('orig timed out')
        out, err, rc = b'', b'', 0

    level = read_battery()
    if level is None:
        if out and extract_json(out) is not None:
            sys.stdout.buffer.write(out)
            if err:
                sys.stderr.buffer.write(err)
            return 0
        obj = extract_json(out) or skeleton()
        sys.stdout.buffer.write((json.dumps(obj, ensure_ascii=False) + '\n').encode('utf-8'))
        return 0

    obj = extract_json(out)
    if obj is None:
        obj = skeleton()
    devices = obj.get('devices')
    if not isinstance(devices, list):
        devices = []
    # BatteryHub builds the device key as  "hsc:" + base16(id_vendor) + ":" + base16(id_product)
    # by calling wcstoul(<json string value>, NULL, 16); it expects hex TEXT, so emit the
    # ids as upper-case hex strings exactly like the app's own "hsc:1b1c:0a6b" style.
    entry = {
        'device': 'FIRST ANGEL',
        'id_vendor': '%04X' % VID,
        'id_product': '%04X' % PID,
        'battery': {'status': 'BATTERY_AVAILABLE', 'level': level},
        'capabilities': [],
        'equalizer_presets_count': 0,
    }
    replaced = False
    for idx, item in enumerate(devices):
        if isinstance(item, dict) and (
                str(item.get('device', '')).upper() == 'FIRST ANGEL'
                or id_matches(item)):
            merged = dict(item)
            merged.update(entry)
            devices[idx] = merged
            replaced = True
            break
    if not replaced:
        devices.append(entry)
    obj['devices'] = devices
    obj['device_count'] = len(devices)
    line = json.dumps(obj, ensure_ascii=False)
    sys.stdout.buffer.write((line + '\n').encode('utf-8'))
    if err:
        sys.stderr.buffer.write(err)
    return 0


def main():
    argv = sys.argv[1:]
    orig = orig_path()
    if wants_battery_json(argv):
        return battery_json(orig, argv)
    return passthrough(orig, argv)


if __name__ == '__main__':
    sys.exit(main())
