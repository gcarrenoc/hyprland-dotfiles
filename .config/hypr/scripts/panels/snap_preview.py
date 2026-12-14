"""The frosted rectangle that shows where a dragged window will snap (like Magnet on macOS).

Hyprland decides the zone (~/.config/hypr/snap.lua) and sends actions to bar-panels:
  snap-preview (monitor name, x, y, width, height)   in logical px from the screen's top-left corner
  snap-hide
One layer window per screen, made on first use. It never takes a click: its input region is empty.
"""
import cairo

from base import Gdk, Gtk, Layer

CSS = """
window.snapzone { background: none; }
window.snapzone > box { border-radius: 19px; }
"""


class Zone(Gtk.Window):
    def __init__(self, app, monitor):
        super().__init__(application=app, title="snap-preview", decorated=False)
        self.mon = monitor                                   # which screen it was made for
        self.add_css_class("snapzone")
        Layer.init_for_window(self)
        Layer.set_namespace(self, "snap-preview")
        Layer.set_layer(self, Layer.Layer.TOP)
        Layer.set_monitor(self, monitor)
        Layer.set_anchor(self, Layer.Edge.TOP, True)
        Layer.set_anchor(self, Layer.Edge.LEFT, True)
        Layer.set_exclusive_zone(self, -1)                   # positions count from the screen's corner
        Layer.set_keyboard_mode(self, Layer.KeyboardMode.NONE)
        self.inner = Gtk.Box(css_classes=["snapbox"])
        self.set_child(self.inner)
        self.connect("realize", lambda *_: self.click_through())
        self.connect("map", lambda *_: self.click_through())

    def click_through(self):
        surface = self.get_surface()
        if surface:
            surface.set_input_region(cairo.Region())

    def show_at(self, x, y, w, h):
        self.set_visible(False)                              # a shown layer window doesn't shrink
        Layer.set_margin(self, Layer.Edge.LEFT, max(0, x))
        Layer.set_margin(self, Layer.Edge.TOP, max(0, y))
        self.inner.set_size_request(max(1, w), max(1, h))
        self.set_default_size(max(1, w), max(1, h))
        self.set_visible(True)


class SnapPreview:
    def __init__(self, app):
        self.app, self.zones = app, {}
        css = Gtk.CssProvider()
        css.load_from_string(CSS)
        Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), css,
                                                  Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1)

    def monitor(self, name):
        mons = Gdk.Display.get_default().get_monitors()
        for i in range(mons.get_n_items()):
            m = mons.get_item(i)
            if m.get_connector() == name:
                return m
        return None

    def show(self, name, x, y, w, h):
        zone = self.zones.get(name)
        mon = self.monitor(name)
        if mon is None:
            return
        if zone is None or zone.mon is not mon:
            if zone:
                zone.destroy()
            zone = self.zones[name] = Zone(self.app, mon)
        for other, z in self.zones.items():
            if other != name:
                z.set_visible(False)
        zone.show_at(x, y, w, h)

    def hide(self):
        for z in self.zones.values():
            z.set_visible(False)
