// Who is listening or watching, read off PipeWire node properties, for
// Capture.qml. Plain functions and no QML, so frame/selftest.sh can run this
// file under node.

// An app reading a microphone. A capture stream that reads a sink's monitor
// ("what you hear", which is how cava and screen recorders listen) is flagged
// stream.capture.sink by PipeWire, and that is not the mic.
// ponytail: an app that names a monitor source explicitly, without that flag,
// reads as a mic. Follow the links if that ever gives a false alarm.
function isMic(p) {
    return !!p && p["media.class"] === "Stream/Input/Audio"
        && p["stream.capture.sink"] !== "true";
}

// A screen being shared. xdg-desktop-portal-hyprland publishes each cast as a
// Video/Source node named xdph-streaming-*, for exactly as long as the cast
// lasts (both strings are in its binary). A webcam is also a Video/Source, so
// the name is what tells them apart.
function isCast(p) {
    return !!p && p["media.class"] === "Video/Source"
        && String(p["node.name"] || "").startsWith("xdph-streaming");
}
