#!/usr/bin/env python3
"""A fake MPRIS player, so the island's media card can be checked with nothing real playing.

    magick -size 300x300 plasma:fractal art.png     (once, next to this file)
    ./fakeplayer.py 60 &                            (plays for 60s, then exits)
    qs -c frame ipc call expand toggle              (hover cannot be scripted; this pins it open)

Every method call it receives is logged to fakeplayer.log next to this file."""
import os, sys, time
import gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib

HERE = os.path.dirname(os.path.abspath(__file__))
LOG = open(os.path.join(HERE, "fakeplayer.log"), "a", buffering=1)
V = GLib.Variant
state = {"playing": True, "t0": time.time(), "base": 41.0}

ROOT = Gio.DBusNodeInfo.new_for_xml("""<node><interface name="org.mpris.MediaPlayer2">
 <method name="Raise"/><method name="Quit"/>
 <property name="CanQuit" type="b" access="read"/><property name="CanRaise" type="b" access="read"/>
 <property name="HasTrackList" type="b" access="read"/><property name="Identity" type="s" access="read"/>
 <property name="SupportedUriSchemes" type="as" access="read"/><property name="SupportedMimeTypes" type="as" access="read"/>
</interface></node>""")
PLAYER = Gio.DBusNodeInfo.new_for_xml("""<node><interface name="org.mpris.MediaPlayer2.Player">
 <method name="Next"/><method name="Previous"/><method name="Pause"/><method name="PlayPause"/><method name="Stop"/><method name="Play"/>
 <method name="Seek"><arg direction="in" name="Offset" type="x"/></method>
 <method name="SetPosition"><arg direction="in" name="TrackId" type="o"/><arg direction="in" name="Position" type="x"/></method>
 <signal name="Seeked"><arg name="Position" type="x"/></signal>
 <property name="PlaybackStatus" type="s" access="read"/><property name="LoopStatus" type="s" access="readwrite"/>
 <property name="Rate" type="d" access="readwrite"/><property name="Shuffle" type="b" access="readwrite"/>
 <property name="Metadata" type="a{sv}" access="read"/><property name="Volume" type="d" access="readwrite"/>
 <property name="Position" type="x" access="read"/><property name="MinimumRate" type="d" access="read"/><property name="MaximumRate" type="d" access="read"/>
 <property name="CanGoNext" type="b" access="read"/><property name="CanGoPrevious" type="b" access="read"/><property name="CanPlay" type="b" access="read"/>
 <property name="CanPause" type="b" access="read"/><property name="CanSeek" type="b" access="read"/><property name="CanControl" type="b" access="read"/>
</interface></node>""")

def position():
    return state["base"] + (time.time() - state["t0"] if state["playing"] else 0)

def get(conn, sender, path, iface, prop):
    if iface == "org.mpris.MediaPlayer2":
        return {"CanQuit": V("b", False), "CanRaise": V("b", False), "HasTrackList": V("b", False),
                "Identity": V("s", "QS Test Player"), "SupportedUriSchemes": V("as", []),
                "SupportedMimeTypes": V("as", [])}[prop]
    return {
        "PlaybackStatus": V("s", "Playing" if state["playing"] else "Paused"),
        "LoopStatus": V("s", "None"), "Rate": V("d", 1.0), "Shuffle": V("b", False), "Volume": V("d", 0.8),
        "Position": V("x", int(position() * 1e6)), "MinimumRate": V("d", 1.0), "MaximumRate": V("d", 1.0),
        "CanGoNext": V("b", True), "CanGoPrevious": V("b", True), "CanPlay": V("b", True),
        "CanPause": V("b", True), "CanSeek": V("b", True), "CanControl": V("b", True),
        "Metadata": V("a{sv}", {
            "mpris:trackid": V("o", "/org/qstest/track/1"),
            "mpris:length": V("x", 215 * 10**6),
            "mpris:artUrl": V("s", "file://" + os.path.join(HERE, "art.png")),
            "xesam:title": V("s", "Neon Skyline (Extended Mix)"),
            "xesam:artist": V("as", ["Night Circuit"]),
            "xesam:album": V("s", "Afterglow"),
        }),
    }[prop]

def call(conn, sender, path, iface, method, params, inv):
    LOG.write(f"{time.strftime('%T')} {method}\n")
    if method == "PlayPause":
        state["base"] = position(); state["t0"] = time.time(); state["playing"] = not state["playing"]
    inv.return_value(None)

def on_bus(conn, name):
    conn.register_object("/org/mpris/MediaPlayer2", ROOT.interfaces[0], call, get, None)
    conn.register_object("/org/mpris/MediaPlayer2", PLAYER.interfaces[0], call, get, None)
    LOG.write(f"{time.strftime('%T')} up as {name}\n")

Gio.bus_own_name(Gio.BusType.SESSION, "org.mpris.MediaPlayer2.qstest", Gio.BusNameOwnerFlags.NONE, on_bus, None, None)
GLib.timeout_add_seconds(int(sys.argv[1]) if len(sys.argv) > 1 else 60, lambda: sys.exit(0))
GLib.MainLoop().run()
