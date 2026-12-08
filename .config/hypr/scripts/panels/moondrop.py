"""Moondrop Dawn Pro (USB DAC/amp): read and change gain, digital filter, light and hardware volume.

The DAC takes small vendor commands on its USB control endpoint (worked out by mdrop, MIT,
github.com/frahz/mdrop): write [C0 A5 cmd value] with request A0, then read 7 bytes with request A1;
both with wValue 0, wIndex 0x09A0, type vendor, recipient "other". Talks to libusb directly (ctypes),
so nothing extra to install. Your account may use it (no root): /etc/udev/rules.d/70-moondrop-dawn.rules.

The Dawn Pro forgets its settings when unplugged: what you choose is kept in SAVED and sent back
by restore() (scripts/dawn watch does that on plug-in). Volume isn't restored, so it never jumps loud.
"""
import ctypes, json, os, time
from pathlib import Path

VID, PID = 0x2FC6, 0xF06A
NAME = "Moondrop Dawn Pro"
SAVED = Path.home() / ".local/state/dawn-pro.json"

FILTERS = ["Fast roll-off, low latency", "Fast roll-off, phase-compensated",
           "Slow roll-off, low latency", "Slow roll-off, phase-compensated", "Non-oversampling"]
GAINS = ["Low", "High"]
LEDS = ["On", "Off until unplugged", "Off"]
VOL_MIN = 0x70                                  # payload: 0x00 = loudest, 0x70 = quietest

_OUT, _IN = 0x43, 0xC3                          # vendor · recipient other · host→device / device→host
_WRITE, _READ, _INDEX, _TIMEOUT = 0xA0, 0xA1, 0x09A0, 500
_GET_ALL, _GET_VOLUME = 0xA3, 0xA2
_SET = {"filter": 0x01, "gain": 0x02, "volume": 0x04, "led": 0x06}


class DawnError(Exception):
    pass


_lib = None


def _libusb():
    global _lib
    if _lib is None:
        lib = ctypes.CDLL("libusb-1.0.so.0")
        lib.libusb_init.argtypes = [ctypes.POINTER(ctypes.c_void_p)]
        lib.libusb_exit.argtypes = [ctypes.c_void_p]
        lib.libusb_open_device_with_vid_pid.restype = ctypes.c_void_p
        lib.libusb_open_device_with_vid_pid.argtypes = [ctypes.c_void_p, ctypes.c_uint16, ctypes.c_uint16]
        lib.libusb_close.argtypes = [ctypes.c_void_p]
        lib.libusb_control_transfer.argtypes = [ctypes.c_void_p, ctypes.c_uint8, ctypes.c_uint8, ctypes.c_uint16,
                                                ctypes.c_uint16, ctypes.c_char_p, ctypes.c_uint16, ctypes.c_uint]
        lib.libusb_error_name.restype = ctypes.c_char_p
        _lib = lib
    return _lib


def present():
    """Is a Dawn Pro plugged in? (sysfs only: cheap, no USB traffic)"""
    for d in Path("/sys/bus/usb/devices").iterdir():
        try:
            if (d / "idVendor").read_text().strip() == f"{VID:04x}" and (d / "idProduct").read_text().strip() == f"{PID:04x}":
                return True
        except OSError:
            continue
    return False


class _Device:
    def __enter__(self):
        lib = _libusb()
        self.ctx = ctypes.c_void_p()
        if lib.libusb_init(ctypes.byref(self.ctx)) != 0:
            raise DawnError("libusb couldn't start")
        self.handle = lib.libusb_open_device_with_vid_pid(self.ctx, VID, PID)
        if not self.handle:
            lib.libusb_exit(self.ctx)
            raise DawnError(f"{NAME} not found (or no permission)" if present() else f"{NAME} not connected")
        return self

    def __exit__(self, *_):
        _libusb().libusb_close(self.handle)
        _libusb().libusb_exit(self.ctx)

    def _transfer(self, kind, request, data, length):
        buf = ctypes.create_string_buffer(bytes(data), length) if kind == _OUT else ctypes.create_string_buffer(length)
        n = _libusb().libusb_control_transfer(self.handle, kind, request, 0, _INDEX, buf, length, _TIMEOUT)
        if n < 0:
            raise DawnError(f"USB {'write' if kind == _OUT else 'read'} failed: {_libusb().libusb_error_name(n).decode()}")
        return buf.raw[:n]

    def write(self, cmd, value=None):
        data = [0xC0, 0xA5, cmd] + ([value] if value is not None else [])
        self._transfer(_OUT, _WRITE, data, len(data))
        if value is not None:
            time.sleep(0.02)

    def ask(self, cmd):
        """The answer takes the DAC a moment: read too soon and it hands back our own command
        (starting C0); a real answer starts A0 A5 <cmd>. Tested on firmware 9cae: ready after ≤20 ms."""
        self.write(cmd)
        for _ in range(10):
            time.sleep(0.02)
            reply = self._transfer(_IN, _READ, b"", 7)
            if len(reply) >= 7 and reply[0] == 0xA0 and reply[1] == 0xA5 and reply[2] == cmd:
                return reply
        raise DawnError("the DAC didn't answer")


def status():
    """{"gain": 0|1, "filter": 0-4, "led": 0-2, "volume": 0-100}"""
    with _Device() as dev:
        every, vol = dev.ask(_GET_ALL), dev.ask(_GET_VOLUME)
    return {"filter": every[3], "gain": every[4], "led": every[5],
            "volume": round((VOL_MIN - min(vol[4], VOL_MIN)) * 100 / VOL_MIN)}


def _check(what, value):
    limits = {"filter": len(FILTERS), "gain": len(GAINS), "led": len(LEDS), "volume": 101}
    if what not in limits:
        raise DawnError(f"unknown setting {what!r}")
    if not (isinstance(value, int) and 0 <= value < limits[what]):
        raise DawnError(f"{what} must be 0–{limits[what] - 1}")


def _payload(what, value):
    if what == "volume":
        return VOL_MIN - -(-value * VOL_MIN // 100)           # 100 % → 0x00, 0 % → 0x70 (as mdrop rounds)
    return value


def change(what, value, save=True):
    """Send one setting to the DAC; gain, filter and a lasting light choice are remembered for restore()."""
    _check(what, value)
    with _Device() as dev:
        dev.write(_SET[what], _payload(what, value))
    if save and what != "volume" and not (what == "led" and value == 1):    # "off until unplugged" isn't kept
        saved = load()
        saved[what] = value
        SAVED.parent.mkdir(parents=True, exist_ok=True)
        tmp = SAVED.with_suffix(".tmp")
        tmp.write_text(json.dumps(saved) + "\n")
        os.replace(tmp, SAVED)


def load():
    try:
        saved = json.loads(SAVED.read_text())
        return {k: v for k, v in saved.items() if k in ("gain", "filter", "led") and isinstance(v, int)}
    except (OSError, ValueError, AttributeError):
        return {}


def restore():
    """Send the remembered gain, filter and light. Returns what was sent."""
    saved = load()
    if saved:
        with _Device() as dev:
            for what in ("filter", "gain", "led"):              # one connection for all three
                if what in saved:
                    _check(what, saved[what])
                    dev.write(_SET[what], saved[what])
    return saved
