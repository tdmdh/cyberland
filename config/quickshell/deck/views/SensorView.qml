import QtQuick
import Quickshell
import Quickshell.Io
import "./common"

Item {
    id: view
    anchors.fill: parent

    readonly property string panelTitle: "SENSORS"
    readonly property string panelJp: "計装"
    readonly property string panelHint: "R  REFRESH TELEMETRY  •  F  FREE GPU  •  ESC  CLOSE"
    readonly property int panelWidth: Theme.panelM
    readonly property int panelHeight: -1          // fit content; see deck targetH
    implicitHeight: contentCol.implicitHeight
    readonly property string placement: "center"

    signal closeRequested()

    property var telemetryData: ({})
    property bool busy: false

    function onActivated(): void {
        view.probe();
    }

    Component.onCompleted: {
        view.probe();
    }

    function handleKey(event): void {
        if (event.key === Qt.Key_Escape) {
            view.closeRequested();
            event.accepted = true;
        } else if (event.key === Qt.Key_R) {
            view.probe();
            event.accepted = true;
        } else if (event.key === Qt.Key_F) {
            view.freeGpu();
            event.accepted = true;
        }
    }

    // ---- probe process ---------------------------------------------------
    Process {
        id: probeProc
        command: [Quickshell.env("HOME") + "/.config/hypr/bin/sensorprobe"]
        stdout: StdioCollector {
            onStreamFinished: {
                view.busy = false;
                try {
                    view.telemetryData = JSON.parse(text);
                } catch (e) {
                    console.warn("SENSORVIEW JSON parse error:", e);
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "") console.warn("SENSORVIEW stderr:", text);
            }
        }
    }

    function probe(): void {
        if (!probeProc.running) {
            view.busy = true;
            probeProc.running = true;
        }
    }

    // Active polling timer while visible
    Timer {
        interval: 1500
        running: view.visible
        repeat: true
        onTriggered: view.probe()
    }

    // ---- local models ------------------------------------------------------
    // sensorprobe's `models`: undefined before the first probe, null when
    // Ollama is not answering, else what it has loaded.
    readonly property var models: view.telemetryData.models
    readonly property var gpuApps: view.telemetryData.gpu_apps || []
    property bool freeing: false

    // `ollama stop` is Ollama's own unload. Cortex loads what it needs again
    // on its next request -- the light model, if a game now holds the memory.
    function unload(name: string): void {
        Quickshell.execDetached(["ollama", "stop", name]);
        view.freeing = true;
        settle.restart();
    }
    function freeGpu(): void {
        for (const m of (view.models || [])) view.unload(m.name);
    }
    Timer { id: settle; interval: 1200; onTriggered: { view.freeing = false; view.probe(); } }

    function unloadsIn(iso: string): string {
        // Ollama writes nanoseconds; Date.parse takes milliseconds at most.
        const t = Date.parse(String(iso).replace(/(\.\d{3})\d+/, "$1"));
        if (isNaN(t)) return "";
        const min = Math.max(0, Math.round((t - Date.now()) / 60000));
        return min < 1 ? "UNLOADS NOW" : "UNLOADS IN " + min + "M";
    }

    function tempColor(t: int): color {
        if (t >= 80) return Theme.alert;
        if (t >= 65) return Theme.warn;
        return Theme.accent;
    }

    function coreFreq(idx: int): string {
        if (!view.telemetryData.cores || idx >= view.telemetryData.cores.length) return "--";
        const mhz = view.telemetryData.cores[idx].freq_mhz || 0;
        return (mhz / 1000).toFixed(2) + " GHz";
    }

    // ---- Header Component ------------------------------------------------
    property Component headerComponent: Component {
        Row {
            spacing: 8
            DynamicPill {
                label: "CPU"
                jp: "核心"
                value: (view.telemetryData.cpu_pkg_temp ? view.telemetryData.cpu_pkg_temp : "--") + "°"
                subValue: "PKG THERMAL"
                tint: view.tempColor(view.telemetryData.cpu_pkg_temp || 0)
                anchors.verticalCenter: parent.verticalCenter
            }
            DynamicPill {
                label: "GPU"
                jp: "画像"
                value: (view.telemetryData.gpu ? view.telemetryData.gpu.temp : "--") + "°"
                subValue: view.telemetryData.gpu ? Math.round(view.telemetryData.gpu.power) + "W" : "GPU CORE"
                tint: view.tempColor(view.telemetryData.gpu ? view.telemetryData.gpu.temp : 0)
                anchors.verticalCenter: parent.verticalCenter
            }
            DynamicPill {
                label: "VRAM"
                jp: "画像記憶"
                value: view.telemetryData.gpu ? Math.round(view.telemetryData.gpu.mem_used * 100 / view.telemetryData.gpu.mem_total) + "%" : "--"
                subValue: view.telemetryData.gpu ? (view.telemetryData.gpu.mem_used / 1024).toFixed(1) + "G USED" : "VRAM"
                tint: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
            }
            Btn {
                text: view.busy ? "PROBING" : "REFRESH"
                jp: "更新"
                active: view.busy
                tint: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
                onClicked: view.probe()
            }
        }
    }

    // ---- Body ------------------------------------------------------------
    Flickable {
        id: scroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: contentCol
            width: scroll.width
            spacing: 16

            // ================= SECTION 1: GPU AVIONICS =================
            Row {
                spacing: 8
                Text {
                    text: "// GPU AVIONICS //"
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szBody
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                    font.weight: Font.Bold
                }
                Text {
                    // No reading says why: a fake 0% would read as an idle GPU.
                    text: ((n) => Theme.modern ? n : n.toUpperCase())(view.telemetryData.gpu ? view.telemetryData.gpu.name : view.telemetryData.gpu_error || "NVIDIA GPU")
                    color: !view.telemetryData.gpu && view.telemetryData.gpu_error ? Theme.warn : Theme.accent2
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szBody
                    font.letterSpacing: Theme.trkLabel
                    font.weight: Font.Bold
                }
            }

            Rectangle {
                width: parent.width
                height: 104
                radius: Theme.ctlRadius
                // Modern Cyber: nothing passive is filled or ruled; space groups it.
                color: Theme.modern ? "transparent" : Theme.card
                border.width: Theme.modern ? 0 : 1
                border.color: Theme.edge
                clip: true

                // Top specular catch
                Rectangle {
                    anchors { top: parent.top; left: parent.left; right: parent.right }
                    height: 1
                    visible: !Theme.modern
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.5; color: Theme.accentEdge }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 36

                    // Core load
                    Column {
                        spacing: 4
                        Tag { label: "CORE LOAD"; jp: "演算負荷" }
                        Row {
                            spacing: 10
                            Meter {
                                pct: view.telemetryData.gpu ? view.telemetryData.gpu.util : 0
                                segs: 16
                                segWidth: 6
                                segHeight: 12
                                barColor: Theme.accent
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: view.telemetryData.gpu ? view.telemetryData.gpu.util + "%" : "--"
                                color: Theme.text
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szValue
                                font.weight: Font.DemiBold
                            }
                        }
                    }

                    // VRAM
                    Column {
                        spacing: 4
                        Tag { label: "VRAM ALLOC"; jp: "記憶割当" }
                        Row {
                            spacing: 10
                            Meter {
                                pct: view.telemetryData.gpu ? Math.round(view.telemetryData.gpu.mem_used * 100 / view.telemetryData.gpu.mem_total) : 0
                                segs: 16
                                segWidth: 6
                                segHeight: 12
                                barColor: Theme.accent2
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: view.telemetryData.gpu ? (view.telemetryData.gpu.mem_used / 1024).toFixed(1) + " / " + (view.telemetryData.gpu.mem_total / 1024).toFixed(0) + " GB" : "--"
                                color: Theme.text
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szValue
                            }
                        }
                    }

                    // Clocks & Cooling
                    Column {
                        spacing: 6
                        Row {
                            spacing: 16
                            Cluster {
                                label: "CORE CLK"; jp: "周波数"
                                alwaysOn: true
                                value: view.telemetryData.gpu ? view.telemetryData.gpu.clock_core + " MHz" : "--"
                                valueColor: Theme.text
                            }
                            Cluster {
                                label: "MEM CLK"; jp: "記憶速度"
                                alwaysOn: true
                                value: view.telemetryData.gpu ? view.telemetryData.gpu.clock_mem + " MHz" : "--"
                                valueColor: Theme.dim
                            }
                            Cluster {
                                label: "FAN SPEED"; jp: "送風"
                                alwaysOn: true
                                value: view.telemetryData.gpu ? view.telemetryData.gpu.fan + "%" : "--"
                                valueColor: (view.telemetryData.gpu && view.telemetryData.gpu.fan > 60) ? Theme.warn : Theme.text
                            }
                        }
                    }
                }
            }

            // ================= SECTION 1B: LOCAL MODELS =================
            // What Ollama holds on the GPU, and the way to give it back: a
            // game wants the memory a model keeps for minutes after each answer.
            Item {
                width: parent.width
                height: 28
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Text {
                        text: "// LOCAL MODELS //"
                        color: Theme.dim
                        font.family: Theme.fontDisplay
                        font.pixelSize: Theme.szBody
                        font.letterSpacing: Theme.trkLabel
                        font.capitalization: Theme.labelCase
                        font.weight: Font.Bold
                    }
                    Text {
                        text: view.models === null ? "OLLAMA NOT RUNNING"
                            : ((view.telemetryData.models_vram || 0) / 1024).toFixed(1) + " GB VRAM"
                        color: view.models === null ? Theme.dim : Theme.accent2
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.szBody
                        font.letterSpacing: Theme.trkLabel
                        font.capitalization: Theme.labelCase
                    }
                }
                Btn {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.freeing ? "FREEING" : "FREE GPU"
                    jp: "解放"
                    active: view.freeing
                    enabled: !!view.models && view.models.length > 0
                    onClicked: view.freeGpu()
                }
            }

            Rectangle {
                width: parent.width
                height: modelsCol.implicitHeight + 28
                radius: Theme.ctlRadius
                // Modern Cyber: nothing passive is filled or ruled; space groups it.
                color: Theme.modern ? "transparent" : Theme.card
                border.width: Theme.modern ? 0 : 1
                border.color: Theme.edge

                Column {
                    id: modelsCol
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                    spacing: 10

                    Repeater {
                        model: view.models || []
                        Item {
                            required property var modelData
                            width: modelsCol.width
                            height: 28
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 18
                                Text {
                                    width: 170
                                    elide: Text.ElideRight
                                    text: modelData.name
                                    color: Theme.text
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.szValue
                                    font.weight: Font.Bold
                                }
                                Readout { label: "SIZE"; value: modelData.params + " " + modelData.quant }
                                Readout { label: "CTX"; value: Math.round(modelData.ctx / 1024) + "K" }
                                // Partly on the CPU is the slow case: worth seeing.
                                Readout {
                                    label: "ON GPU"
                                    value: modelData.gpu_pct + "%"
                                    valueColor: modelData.gpu_pct < 100 ? Theme.warn : Theme.text
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: view.unloadsIn(modelData.expires)
                                    color: Theme.dim
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.szMicro
                                }
                            }
                            Btn {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: "UNLOAD"
                                onClicked: view.unload(modelData.name)
                            }
                        }
                    }

                    Text {
                        visible: !!view.models && view.models.length === 0
                        text: "NOTHING LOADED  —  THE GPU IS FREE"
                        color: Theme.dim
                        font.family: Theme.fontDisplay
                        font.pixelSize: Theme.szMicro
                        font.letterSpacing: Theme.trkLabel
                        font.capitalization: Theme.labelCase
                    }
                    Text {
                        visible: view.models === null
                        text: "OLLAMA IS NOT ANSWERING ON 127.0.0.1:11434"
                        color: Theme.dim
                        font.family: Theme.fontDisplay
                        font.pixelSize: Theme.szMicro
                        font.letterSpacing: Theme.trkLabel
                        font.capitalization: Theme.labelCase
                    }

                    // Everything holding video memory, models and games alike.
                    Row {
                        visible: view.gpuApps.length > 0
                        spacing: 16
                        Tag { label: "HOLDING VRAM"; jp: "占有"; anchors.verticalCenter: parent.verticalCenter }
                        Repeater {
                            model: view.gpuApps
                            Readout {
                                required property var modelData
                                label: modelData.name.toUpperCase()
                                value: (modelData.mem / 1024).toFixed(1) + "G"
                            }
                        }
                    }
                }
            }

            // ================= SECTION 2: CPU CORE MATRIX =================
            Row {
                spacing: 8
                Text {
                    text: "// CPU CORE THERMAL MATRIX //"
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szBody
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                    font.weight: Font.Bold
                }
                Text {
                    text: "PACKAGE: " + (view.telemetryData.cpu_pkg_temp ? view.telemetryData.cpu_pkg_temp + "°C" : "--")
                    color: view.tempColor(view.telemetryData.cpu_pkg_temp || 0)
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szBody
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }
            }

            // Core Grid
            Grid {
                id: coreGrid
                width: parent.width
                // Fewest rows of at most 7, then spread evenly: 14 cores -> 7x2,
                // not 5+5+4.
                readonly property int n: (view.telemetryData.core_temps || []).length
                columns: n > 0 ? Math.ceil(n / Math.ceil(n / 7)) : 1
                spacing: 8

                Repeater {
                    model: view.telemetryData.core_temps || []

                    Rectangle {
                        required property var modelData
                        required property int index

                        width: (coreGrid.width - (coreGrid.columns - 1) * 8) / coreGrid.columns
                        height: 48
                        radius: Theme.ctlRadius
                        // Modern Cyber: nothing passive is filled or ruled; space groups it.
                        color: Theme.modern ? "transparent" : Theme.card
                        border.width: Theme.modern ? 0 : 1
                        border.color: Theme.edge

                        // Top specular catch
                        Rectangle {
                            anchors { top: parent.top; left: parent.left; right: parent.right }
                            anchors.leftMargin: 1; anchors.rightMargin: 1
                            height: 1
                            color: Theme.accentWash
                            visible: !Theme.modern
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: 10

                            Column {
                                spacing: 1
                                Text {
                                    text: modelData.label.toUpperCase()
                                    color: Theme.dim
                                    font.family: Theme.fontDisplay
                                    font.pixelSize: Theme.szMicro
                                    font.letterSpacing: Theme.trkLabel
                                    font.capitalization: Theme.labelCase
                                }
                                Text {
                                    text: view.coreFreq(index)
                                    color: Theme.dim
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.szMicro
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.temp + "°C"
                                color: view.tempColor(modelData.temp)
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szValue
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }

            // ================= SECTION 3: STORAGE, RAM & BUS =================
            Row {
                spacing: 8
                Text {
                    text: "// STORAGE, RAM & BUS THERMALS //"
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szBody
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                    font.weight: Font.Bold
                }
            }

            Row {
                width: parent.width
                spacing: 12

                // NVMe Drives
                Rectangle {
                    width: (parent.width - 24) / 3
                    height: 72
                    radius: Theme.ctlRadius
                    // Modern Cyber: nothing passive is filled or ruled; space groups it.
                    color: Theme.modern ? "transparent" : Theme.card
                    border.width: Theme.modern ? 0 : 1
                    border.color: Theme.edge

                    Rectangle {
                        anchors { top: parent.top; left: parent.left; right: parent.right }
                        anchors.leftMargin: 1; anchors.rightMargin: 1
                        height: 1
                        color: Theme.accentWash
                        visible: !Theme.modern
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 4
                        Tag { label: "NVME STORAGE"; jp: "高速記録" }
                        Row {
                            spacing: 14
                            Repeater {
                                model: view.telemetryData.nvme_temps || []
                                Row {
                                    required property var modelData
                                    required property int index
                                    spacing: 4
                                    Text {
                                        text: "NVME" + index + ":"
                                        color: Theme.dim
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.szBody
                                    }
                                    Text {
                                        text: modelData + "°C"
                                        color: view.tempColor(modelData)
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.szBody
                                        font.weight: Font.Medium
                                    }
                                }
                            }
                        }
                    }
                }

                // DDR5 SPD Sensors
                Rectangle {
                    width: (parent.width - 24) / 3
                    height: 72
                    radius: Theme.ctlRadius
                    // Modern Cyber: nothing passive is filled or ruled; space groups it.
                    color: Theme.modern ? "transparent" : Theme.card
                    border.width: Theme.modern ? 0 : 1
                    border.color: Theme.edge

                    Rectangle {
                        anchors { top: parent.top; left: parent.left; right: parent.right }
                        anchors.leftMargin: 1; anchors.rightMargin: 1
                        height: 1
                        color: Theme.accentWash
                        visible: !Theme.modern
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 4
                        Tag { label: "DDR5 MEMORY SPD"; jp: "記憶素子" }
                        Row {
                            spacing: 14
                            Repeater {
                                model: view.telemetryData.spd_temps || []
                                Row {
                                    required property var modelData
                                    required property int index
                                    spacing: 4
                                    Text {
                                        text: "DIMM" + index + ":"
                                        color: Theme.dim
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.szBody
                                    }
                                    Text {
                                        text: modelData + "°C"
                                        color: view.tempColor(modelData)
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.szBody
                                        font.weight: Font.Medium
                                    }
                                }
                            }
                        }
                    }
                }

                // System RAM & Swap Bar
                Rectangle {
                    width: (parent.width - 24) / 3
                    height: 72
                    radius: Theme.ctlRadius
                    // Modern Cyber: nothing passive is filled or ruled; space groups it.
                    color: Theme.modern ? "transparent" : Theme.card
                    border.width: Theme.modern ? 0 : 1
                    border.color: Theme.edge

                    Rectangle {
                        anchors { top: parent.top; left: parent.left; right: parent.right }
                        anchors.leftMargin: 1; anchors.rightMargin: 1
                        height: 1
                        color: Theme.accentWash
                        visible: !Theme.modern
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 4
                        Tag { label: "RAM & SWAP ALLOC"; jp: "主記憶" }
                        Row {
                            spacing: 10
                            Meter {
                                pct: view.telemetryData.memory ? view.telemetryData.memory.pct : 0
                                segs: 10
                                segWidth: 5
                                segHeight: 10
                                barColor: Theme.level(pct)
                            }
                            Text {
                                text: view.telemetryData.memory ? (view.telemetryData.memory.used_mb / 1024).toFixed(1) + " / " + (view.telemetryData.memory.total_mb / 1024).toFixed(0) + " GB" : "--"
                                color: Theme.text
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szBody
                                font.weight: Font.Medium
                            }
                        }
                    }
                }
            }
        }
    }
}
