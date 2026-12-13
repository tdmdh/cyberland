// Compilation & Build Sentinel for the Dynamic Cyber Island.
// Watches build_sentinel.json for status updates from hypr/bin/build-sentinel.
//
// Zero-cost resting state:
// - Stepped indicator driven by a Timer strictly gated on `running: sentinel.isBuilding`.
// - In idle, success, or failed states, the Timer is stopped (0 CPU, 0 wakes).
// - No ungated animations or Animation.Infinite.
import QtQuick
import Quickshell
import Quickshell.Io
import "./common"

Row {
    id: sentinel

    spacing: 5
    anchors.verticalCenter: parent.verticalCenter

    property string buildState: "idle"
    property string tool: ""
    property string target: ""
    property string duration: ""
    property int exitCode: 0

    readonly property bool isBuilding: buildState === "building"
    readonly property bool isSuccess: buildState === "success"
    readonly property bool isFailed: buildState === "failed"
    readonly property bool active: isBuilding || isSuccess || isFailed

    visible: active
    opacity: active ? 1.0 : 0.0
    width: active ? implicitWidth : 0

    readonly property color tint: isFailed ? Theme.alert : Theme.accent

    // 3-step block indicator for active builds:
    // Stepped on a 150ms Timer strictly gated on `isBuilding`.
    property int step: 0
    onIsBuildingChanged: if (!isBuilding) step = 0

    Timer {
        id: stepTimer
        interval: 150
        repeat: true
        running: sentinel.isBuilding
        onTriggered: sentinel.step = (sentinel.step + 1) % 3
    }

    FileView {
        id: buildFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/build_sentinel.json"
        watchChanges: true
        atomicWrites: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const textContent = text();
                if (!textContent || !textContent.trim()) {
                    sentinel.resetState();
                    return;
                }
                const data = JSON.parse(textContent);
                sentinel.buildState = data.state || "idle";
                sentinel.tool = data.tool || "";
                sentinel.target = data.target || "";
                sentinel.duration = data.duration || "";
                sentinel.exitCode = (data.code !== undefined) ? data.code : 0;
            } catch (e) {
                sentinel.resetState();
            }
        }
        onLoadFailed: sentinel.resetState()
    }

    function resetState() {
        buildState = "idle";
        tool = "";
        target = "";
        duration = "";
        exitCode = 0;
        step = 0;
    }

    Component.onCompleted: {
        Quickshell.execDetached(["sh", "-c",
            'p="$1"; mkdir -p "$(dirname "$p")"; [ -f "$p" ] || printf "{\\"state\\": \\"idle\\"}\\n" > "$p"',
            "sh", buildFile.path]);
    }

    // Divider line matching the other sentinels
    Rectangle {
        width: 1
        height: 12
        radius: 0
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.edge
    }

    // Stepped indicator: 3-step block when building
    Row {
        visible: sentinel.isBuilding
        spacing: 2
        anchors.verticalCenter: parent.verticalCenter

        Repeater {
            model: 3
            Rectangle {
                required property int index
                width: 3
                height: 7
                radius: 0
                color: Theme.accent
                opacity: sentinel.step === index ? 1.0 : 0.25
            }
        }
    }

    // Static pip: subtle check / square when success
    Rectangle {
        visible: sentinel.isSuccess
        width: 5
        height: 5
        radius: 0
        color: Theme.accent
        anchors.verticalCenter: parent.verticalCenter
    }

    // Static pip: alert square when failed
    Rectangle {
        visible: sentinel.isFailed
        width: 5
        height: 5
        radius: 0
        color: Theme.alert
        anchors.verticalCenter: parent.verticalCenter
    }

    // Status text:
    // building: tool name (e.g. "CARGO", "BUILD")
    // success: "OK <duration>" (or "OK")
    // failed: "ERR <duration>" (or "ERR")
    Text {
        text: sentinel.isBuilding
              ? (sentinel.tool ? sentinel.tool : "BUILD")
              : (sentinel.isSuccess
                  ? (sentinel.duration ? "OK " + sentinel.duration : "OK")
                  : (sentinel.duration ? "ERR " + sentinel.duration : "ERR"))
        font.family: Theme.fontMono
        font.pixelSize: Theme.szMicro
        font.weight: Font.Bold
        color: sentinel.tint
        anchors.verticalCenter: parent.verticalCenter
    }
}
