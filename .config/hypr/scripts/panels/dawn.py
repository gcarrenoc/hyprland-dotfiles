"""Dawn Pro panel (under the bar's sliders icon, shown only while the Moondrop Dawn Pro is plugged in).

  Gain       Low / High
  Volume     the DAC's own volume (the system volume is separate and comes first)
  Light      the DAC's LED on / off
  Filter     the five digital filters of its CS43131 chips

Gain, filter and light are remembered and sent back on every plug-in (scripts/dawn watch);
volume isn't, so it never comes back loud. USB commands: moondrop.py, run off the GTK thread.
Reads the DAC only while open.
"""
import threading, time
from base import DropPanel, GLib, Gtk, box, button, fa, text
import moondrop as m


class Worker(threading.Thread):
    """USB commands one at a time; while the slider is dragged only its newest value is sent."""
    def __init__(self, failed):
        super().__init__(daemon=True)
        self.todo, self.cond, self.failed = {}, threading.Condition(), failed
        self.start()

    def send(self, key, fn):
        with self.cond:
            self.todo.pop(key, None)
            self.todo[key] = fn
            self.cond.notify()

    def run(self):
        while True:
            with self.cond:
                while not self.todo:
                    self.cond.wait()
                fn = self.todo.pop(next(iter(self.todo)))
            try:
                fn()
            except (m.DawnError, OSError) as e:
                GLib.idle_add(self.failed, str(e))


class DawnPanel(DropPanel):
    def __init__(self, app):
        super().__init__(app, "dawn")
        self.work = Worker(self.show_error)
        self.timer, self.reading, self.own = 0, False, False
        self.touched = {"gain": 0.0, "volume": 0.0, "led": 0.0, "filter": 0.0}

        card = self.section("MOONDROP DAWN PRO")
        line = box(False, 6)
        line.append(fa("gauge")); line.append(text("Gain", "title"))
        self.gains = []
        for i, name in enumerate(m.GAINS):
            b = button(Gtk.Label(label=name), f"{name} gain", lambda i=i: self.set_gain(i), "row")
            self.gains.append(b); line.append(b)
        card.append(line)

        line = box(False, 6)
        line.append(fa("vol2"))
        self.volume = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 1)
        self.volume.set_draw_value(False); self.volume.set_hexpand(True)
        self.volume.set_tooltip_text("The DAC's own volume (the system volume is separate)")
        self.volume.connect("change-value", lambda _s, _t, v: self.set_volume(v) and False)
        self.vol_num = Gtk.Label(width_chars=5, xalign=1, css_classes=["value"])
        line.append(self.volume); line.append(self.vol_num)
        card.append(line)

        line = box(False, 8)
        line.append(fa("bulb")); line.append(text("Light", "title"))
        self.led = Gtk.Switch(valign=Gtk.Align.CENTER, tooltip_text="The DAC's light on / off")
        self.led.connect("state-set", self.set_led)
        line.append(self.led)
        card.append(line)

        card = self.section("DIGITAL FILTER")
        self.filters = []
        for i, name in enumerate(m.FILTERS):
            row = box(False, 6)
            tick = fa("check")
            row.append(tick); row.append(text(name))
            b = button(row, name, lambda i=i: self.set_filter(i), "row")
            b.tick = tick
            self.filters.append(b); card.append(b)

        self.note = text("Gain, filter and light come back each time you plug it in.", "note")
        self.note.set_wrap(True)
        self.panel.append(self.note)
        self.error = text("", "error")
        self.error.set_wrap(True)
        self.error.set_visible(False)
        self.panel.append(self.error)
        self.controls = [*self.gains, self.volume, self.led, *self.filters]

    # ── reading ────────────────────────────────────────────────────────────────
    def open(self):
        self.error.set_visible(False)
        self.touched = dict.fromkeys(self.touched, 0.0)
        self.refresh()
        self.present()
        self.timer = GLib.timeout_add(1000, lambda: self.refresh() or True)

    def dismiss(self):
        super().dismiss()
        if self.timer:
            GLib.source_remove(self.timer)
            self.timer = 0

    def refresh(self):
        if self.reading:
            return
        self.reading = True
        def read():
            try:
                s, err = m.status(), None
            except (m.DawnError, OSError) as e:
                s, err = None, str(e)
            GLib.idle_add(self.fill, s, err)
        threading.Thread(target=read, daemon=True).start()

    def fresh(self, what, seconds=1.5):                    # just changed here: don't fight the hand
        return time.monotonic() - self.touched[what] < seconds

    def fill(self, s, err):
        self.reading = False
        for w in self.controls:
            w.set_sensitive(s is not None)
        if s is None:
            self.show_error(err if m.present() else f"{m.NAME} isn't plugged in.")
            return False
        self.error.set_visible(False)
        if not self.fresh("gain"):
            self.mark_gain(s["gain"])
        if not self.fresh("volume", 0.8):
            self.volume.set_value(s["volume"])
            self.vol_num.set_label(f"{s['volume']}%")
        if not self.fresh("led"):
            self.own = True
            self.led.set_active(s["led"] == 0)
            self.led.set_tooltip_text("The DAC's light on / off" + ("  ·  now off until unplugged" if s["led"] == 1 else ""))
            self.own = False
        if not self.fresh("filter"):
            self.mark_filter(s["filter"])
        return False

    def show_error(self, msg):
        self.error.set_label(msg)
        self.error.set_visible(True)
        return False

    def mark_gain(self, value):
        for i, b in enumerate(self.gains):
            (b.add_css_class if i == value else b.remove_css_class)("on")

    def mark_filter(self, value):
        for i, b in enumerate(self.filters):
            (b.add_css_class if i == value else b.remove_css_class)("on")
            b.tick.set_opacity(1 if i == value else 0)

    # ── changing ───────────────────────────────────────────────────────────────
    def set_gain(self, value):
        self.touched["gain"] = time.monotonic()
        self.mark_gain(value)
        self.work.send("gain", lambda: m.change("gain", value))

    def set_volume(self, value):
        v = max(0, min(100, round(value)))
        self.touched["volume"] = time.monotonic()
        self.vol_num.set_label(f"{v}%")
        self.work.send("volume", lambda: m.change("volume", v))

    def set_led(self, _switch, on):
        if not self.own:
            self.touched["led"] = time.monotonic()
            self.work.send("led", lambda: m.change("led", 0 if on else 2))
        return False

    def set_filter(self, value):
        self.touched["filter"] = time.monotonic()
        self.mark_filter(value)
        self.work.send("filter", lambda: m.change("filter", value))
