#!/usr/bin/python
"""One-click COSMIC StatusNotifier toggle for the local I2P router service."""
import subprocess
import threading

import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
import gi
gi.require_version("Gtk", "3.0")
from gi.repository import GLib, Gtk

APP_ID = "linux-i2p-control"
BUS_NAME = "org.example.LinuxI2PControl"
ITEM_PATH = "/StatusNotifierItem"
ICON_DIR = "/usr/local/share/i2p-control/icons"
WATCHER_NAME = "org.kde.StatusNotifierWatcher"
WATCHER_PATH = "/StatusNotifierWatcher"
WATCHER_IFACE = "org.kde.StatusNotifierWatcher"
SNI_IFACE = "org.kde.StatusNotifierItem"

DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
owned_name = dbus.service.BusName(BUS_NAME, bus=bus, do_not_queue=True)
busy = False
last_state = None


def run(args, timeout=45):
    return subprocess.run(args, text=True, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, timeout=timeout)


def is_active():
    return run(["systemctl", "is-active", "--quiet", "i2pd.service"]).returncode == 0


class I2PStatusNotifierItem(dbus.service.Object):
    def __init__(self):
        super().__init__(owned_name, ITEM_PATH)
        self.active = False
        self.icon_name = "i2p-router-off"
        self.title = "I2P off"
        self.description = "I2P router off — click to start"

    def properties(self):
        pixmaps = dbus.Array([], signature="(iiay)")
        tooltip = dbus.Struct((dbus.String(self.icon_name), pixmaps,
                               dbus.String(self.title), dbus.String(self.description)),
                              signature="sa(iiay)ss")
        return {
            "Category": ("s", dbus.String("SystemServices")),
            "Id": ("s", dbus.String(APP_ID)),
            "Title": ("s", dbus.String(self.title)),
            "Status": ("s", dbus.String("Active")),
            "WindowId": ("u", dbus.UInt32(0)),
            "IconName": ("s", dbus.String(self.icon_name)),
            "IconPixmap": ("a(iiay)", pixmaps),
            "OverlayIconName": ("s", dbus.String("")),
            "OverlayIconPixmap": ("a(iiay)", pixmaps),
            "AttentionIconName": ("s", dbus.String("")),
            "AttentionIconPixmap": ("a(iiay)", pixmaps),
            "AttentionMovieName": ("s", dbus.String("")),
            "ToolTip": ("(sa(iiay)ss)", tooltip),
            "ItemIsMenu": ("b", dbus.Boolean(False)),
            "Menu": ("o", dbus.ObjectPath("/")),
            "IconThemePath": ("s", dbus.String(ICON_DIR)),
        }

    def variant(self, signature, value):
        if signature == "s":
            return dbus.String(value, variant_level=1)
        if signature == "u":
            return dbus.UInt32(value, variant_level=1)
        if signature == "b":
            return dbus.Boolean(value, variant_level=1)
        if signature == "o":
            return dbus.ObjectPath(value, variant_level=1)
        if signature == "a(iiay)":
            return dbus.Array(value, signature="(iiay)", variant_level=1)
        return dbus.Struct(value, signature="sa(iiay)ss", variant_level=1)

    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="ss", out_signature="v")
    def Get(self, interface_name, property_name):
        if interface_name != SNI_IFACE or property_name not in self.properties():
            raise dbus.exceptions.DBusException("Unknown property")
        signature, value = self.properties()[property_name]
        return self.variant(signature, value)

    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="s", out_signature="a{sv}")
    def GetAll(self, interface_name):
        if interface_name != SNI_IFACE:
            return dbus.Dictionary({}, signature="sv")
        return dbus.Dictionary({key: self.variant(sig, val)
                               for key, (sig, val) in self.properties().items()},
                              signature="sv")

    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="ssv", out_signature="")
    def Set(self, _interface_name, _property_name, _value):
        raise dbus.exceptions.DBusException("StatusNotifierItem properties are read-only")

    @dbus.service.signal("org.freedesktop.DBus.Properties", signature="sa{sv}as")
    def PropertiesChanged(self, _interface_name, _changed_properties, _invalidated_properties):
        pass

    @dbus.service.signal(SNI_IFACE, signature="")
    def NewIcon(self):
        pass

    @dbus.service.signal(SNI_IFACE, signature="")
    def NewTitle(self):
        pass

    @dbus.service.signal(SNI_IFACE, signature="")
    def NewToolTip(self):
        pass

    @dbus.service.method(SNI_IFACE, in_signature="ii", out_signature="")
    def Activate(self, _x, _y):
        if not busy:
            toggle(not is_active())

    @dbus.service.method(SNI_IFACE, in_signature="ii", out_signature="")
    def SecondaryActivate(self, _x, _y):
        pass

    @dbus.service.method(SNI_IFACE, in_signature="is", out_signature="")
    def Scroll(self, _delta, _orientation):
        pass

    @dbus.service.method(SNI_IFACE, in_signature="u", out_signature="")
    def XAyatanaSecondaryActivate(self, _timestamp):
        pass

    def update(self):
        self.active = is_active()
        if self.active:
            self.icon_name = "i2p-router-on"
            self.title = "I2P router on"
            self.description = "I2P router running — click to stop"
        else:
            self.icon_name = "i2p-router-off"
            self.title = "I2P router off"
            self.description = "I2P router stopped — click to start"


def refresh():
    global last_state
    item.update()
    state = (item.active, item.icon_name, item.title, item.description)
    if state != last_state:
        changed = {
            "Title": dbus.String(item.title, variant_level=1),
            "IconName": dbus.String(item.icon_name, variant_level=1),
            "ToolTip": dbus.Struct((dbus.String(item.icon_name),
                                    dbus.Array([], signature="(iiay)"),
                                    dbus.String(item.title),
                                    dbus.String(item.description)),
                                   signature="sa(iiay)ss", variant_level=1),
        }
        item.PropertiesChanged(SNI_IFACE, dbus.Dictionary(changed, signature="sv"),
                               dbus.Array([], signature="s"))
        item.NewIcon()
        item.NewTitle()
        item.NewToolTip()
        last_state = state
    return True


def finish_action(error_text=""):
    global busy
    busy = False
    refresh()
    if error_text:
        print("I2P panel action failed:", error_text, flush=True)
    return False


def toggle(enable):
    global busy
    if busy:
        return
    busy = True

    def worker():
        try:
            verb = "start" if enable else "stop"
            result = run(["systemctl", verb, "i2pd.service"], timeout=90)
            GLib.idle_add(finish_action, "" if result.returncode == 0 else result.stderr.strip())
        except Exception as exc:
            GLib.idle_add(finish_action, str(exc))
    threading.Thread(target=worker, daemon=True).start()


item = I2PStatusNotifierItem()


def register_with_watcher():
    try:
        watcher = dbus.Interface(bus.get_object(WATCHER_NAME, WATCHER_PATH), WATCHER_IFACE)
        watcher.RegisterStatusNotifierItem(bus.get_unique_name() + ITEM_PATH)
    except dbus.DBusException as exc:
        print("Waiting for COSMIC StatusNotifier watcher:", exc, flush=True)
        GLib.timeout_add_seconds(2, register_with_watcher)
        return False
    refresh()
    GLib.timeout_add_seconds(3, refresh)
    return False


GLib.idle_add(register_with_watcher)
Gtk.main()
