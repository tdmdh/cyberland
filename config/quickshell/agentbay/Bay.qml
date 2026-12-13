// The lens: one session in full -- state, context, the approval it is
// waiting on (if any), its recent tool calls and the files it touched.
import QtQuick
import "./common"

Item {
    id: bay

    property var  session

    readonly property var  s: bay.session
    readonly property int  queuePos: win.approvals.findIndex(a => a.sess === bay.s.sess)
    readonly property var  approval: bay.queuePos >= 0 ? win.approvals[bay.queuePos] : null
    readonly property bool live: bay.s.state === "RUN" || bay.s.state === "THINKING"
    readonly property var  files: Object.keys(bay.s.files || {})
        .map(f => ({ path: f, n: bay.s.files[f] }))
        .sort((a, b) => b.n - a.n).slice(0, bay.height < 520 ? 3 : 8)   // short lens: history first

    Item {
        anchors.fill: parent

        Column {
            id: head
            width: parent.width
            spacing: Theme.pad

            // project, cli and session
            Column {
                spacing: 2
                GlitchText {
                    width: head.width
                    elide: Text.ElideRight
                    text: ((s) => Theme.modern ? s : s.toUpperCase())((bay.s.proj || "~"))
                    color: Theme.text
                    fontFamily: Theme.fontDisplay
                    pixelSize: Theme.szLead
                    letterSpacing: Theme.trkWide
                    weight: Font.DemiBold
                }
                Readout {
                    label: ({ claude: "CLAUDE CODE", agy: "ANTIGRAVITY" })[bay.s.cli] || bay.s.cli.toUpperCase()
                    value: bay.s.sess
                    anchors.verticalCenter: undefined
                }
            }

            // state, and how long it has been in it
            Row {
                spacing: Theme.gap + 4
                Pip {
                    running: bay.live
                    size: 6
                    color: bay.s.state === "WAITING" ? Theme.warn : bay.live ? Theme.accent : Theme.dim
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: bay.s.state
                    color: bay.s.state === "WAITING" ? Theme.warn : Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szBody
                    font.letterSpacing: Theme.trkTight
                    font.weight: Font.Bold
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "FOR " + win.dur(win.now - bay.s.since)
                    color: Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
            }

            Row {
                spacing: Theme.gutter
                Cluster {
                    label: "CONTEXT"; jp: "文脈"
                    value: win.tok(bay.s.ctx)
                    // ponytail: 200K is Claude's window; other CLIs report no ctx at all.
                    pct: bay.s.ctx > 0 ? Math.min(100, Math.round(bay.s.ctx / 2000)) : -1
                    segs: 12
                    autoColor: true
                    alwaysOn: true
                }
                Cluster { label: "CALLS"; jp: "呼出"; value: "" + bay.s.calls; alwaysOn: true }
                Cluster {
                    label: "ERRORS"; jp: "異常"
                    value: "" + bay.s.errs
                    valueColor: bay.s.errs > 0 ? Theme.alert : Theme.text
                    alwaysOn: true
                }
            }

            // what it is doing right now
            Column {
                visible: bay.s.state === "RUN"
                width: head.width
                spacing: 2
                Tag { label: "NOW"; jp: "実行" }
                Text {
                    width: head.width
                    elide: Text.ElideMiddle
                    text: bay.s.tool + "  " + bay.s.arg
                    color: Theme.accent
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szBody
                }
            }

            // the last thing you asked, and its last answer
            Repeater {
                model: [{ label: "ASKED", jp: "依頼", text: bay.s.prompt || "", lines: 2, color: Theme.dim },
                        { label: "SAID", jp: "応答", text: bay.s.reply || "", lines: 6, color: Theme.text }]
                delegate: Column {
                    required property var modelData
                    visible: modelData.text !== ""
                    width: head.width
                    spacing: 2
                    Tag { label: modelData.label; jp: modelData.jp }
                    Text {
                        width: head.width
                        wrapMode: Text.Wrap
                        maximumLineCount: modelData.lines
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: modelData.text
                        color: modelData.color
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.szBody
                    }
                }
            }

            // ---- the approval it is waiting on --------------------------
            Column {
                visible: bay.approval !== null
                width: head.width
                spacing: Theme.gap + 2

                HazardTape { width: head.width; height: 3; stripeWidth: 3; gap: 3; pulsing: false }
                Tag { label: "APPROVAL"; jp: "承認" }
                Text {
                    width: head.width
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    text: bay.approval ? bay.approval.tool + "  " + bay.approval.arg : ""
                    color: Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szBody
                }
                Rectangle {
                    visible: bay.approval !== null && bay.approval.detail !== ""
                    width: head.width
                    height: Math.min(detailText.implicitHeight + 2 * Theme.pad, 180)
                    radius: Theme.ctlRadius
                    color: Theme.modern ? "transparent" : Theme.cardDark
                    border.width: Theme.modern ? 0 : 1
                    border.color: Theme.edge
                    clip: true
                    Flickable {
                        anchors.fill: parent
                        anchors.margins: Theme.pad
                        contentHeight: detailText.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        Text {
                            id: detailText
                            width: parent.width
                            wrapMode: Text.WrapAnywhere
                            textFormat: Text.PlainText
                            text: bay.approval ? bay.approval.detail : ""
                            color: Theme.dim
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szMicro
                        }
                    }
                }
                Row {
                    visible: bay.queuePos === 0
                    spacing: Theme.pad
                    Btn { text: "ALLOW"; jp: "許可"; width: 120; onClicked: win.answer("allow") }
                    Btn { text: "DENY"; jp: "拒否"; width: 120; tint: Theme.alert; onClicked: win.answer("deny") }
                }
                Text {
                    visible: bay.queuePos > 0
                    text: "QUEUED #" + (bay.queuePos + 1) + "  —  THE ISLAND ANSWERS OLDEST FIRST"
                    color: Theme.faint
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }
            }

            Section { width: head.width; label: "HISTORY"; jp: "履歴" }
        }

        // ---- tool calls, newest first ---------------------------------
        ListView {
            id: history
            anchors {
                top: head.bottom; topMargin: Theme.pad
                bottom: filesBox.top; bottomMargin: Theme.gutter
            }
            width: parent.width
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: (bay.s.events || []).slice().reverse()
            delegate: Row {
                required property var modelData
                width: history.width
                height: 18
                spacing: Theme.gap + 2
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 4; height: 4
                    color: modelData.err ? Theme.alert : Theme.accentDim
                }
                Text {
                    width: 78
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: modelData.tool
                    color: modelData.err ? Theme.alert : Theme.accent
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                    font.weight: Font.Bold
                }
                Text {
                    width: history.width - 78 - 56 - 4 - 3 * (Theme.gap + 2)
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideMiddle
                    text: modelData.arg
                    color: Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
                Text {
                    width: 56
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    text: modelData.ms < 0 ? "" : win.dur(modelData.ms)   // agy: unknown
                    color: Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
            }
            Text {
                visible: history.count === 0
                text: "NO TOOL CALLS YET"
                color: Theme.faint
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
            }
        }

        // ---- files it touched, most first -----------------------------
        Column {
            id: filesBox
            anchors.bottom: parent.bottom
            width: parent.width
            spacing: Theme.gap
            Section { width: parent.width; label: "FILES"; jp: "書類" }
            Repeater {
                model: bay.files
                Row {
                    required property var modelData
                    width: filesBox.width
                    spacing: Theme.gap + 2
                    Text {
                        width: filesBox.width - 30 - Theme.gap - 2
                        elide: Text.ElideLeft
                        text: modelData.path
                        color: Theme.text
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.szMicro
                    }
                    Text {
                        width: 30
                        horizontalAlignment: Text.AlignRight
                        text: "×" + modelData.n
                        color: Theme.dim
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.szMicro
                    }
                }
            }
            Text {
                visible: bay.files.length === 0
                text: "NONE"
                color: Theme.faint
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
            }
        }
    }
}
