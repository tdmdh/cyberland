pragma Singleton
import QtQuick
// Stand-in for the real Theme (which needs Quickshell): only what MediaCard and
// AgentLanes read.
QtObject {
    readonly property color accent2: "#39A1C6"
    readonly property color card: "#181814"
    readonly property color cardPressed: "#16485A"
    readonly property color edge: "#22ffffff"
    readonly property color accentEdge: "#7780DAFA"
    readonly property color accent: "#80DAFA"
    readonly property color text: "#E9EAEC"
    readonly property color dim: "#6C747F"
    readonly property color warn: "#E0A040"
    readonly property color alert: "#E05050"
    readonly property color line2: "#23231D"
    readonly property string fontMono: "monospace"
    readonly property string fontDisplay: "sans-serif"
    readonly property int szMicro: 10
    readonly property int szBody: 12
    readonly property int szValue: 15
    readonly property real trkTight: 0.5
}
