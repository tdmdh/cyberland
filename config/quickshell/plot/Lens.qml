// The lens: the picked curve, large; a slider for each parameter; the last
// exact results (typeset, a click plots one); then the figure's contents.
// With an empty figure, a few things to type -- each one runs when clicked.
import QtQuick
import "./common"

Item {
    id: lens

    readonly property var p: win.picked
    readonly property var examples: [
        "sin(x)*exp(-x/5) from 0 to 20",
        "x = cos(3t), y = sin(2t)",
        "z = sin(x)*cos(y) over -3..3",
        "A*sin(kx - w*t) from 0 to 10",
        "integrate x^2 e^-x from 0 to oo",
        "x' = y, y' = -sin(x) - b*y over -7..7",
        "= h c / 500 nm to eV",
        "ask the normal distribution with sigma 1 and 2"
    ]
    function fmt(v) { return Math.abs(v - Math.PI * Math.round(v / Math.PI)) < 1e-9 && v !== 0
                      ? (Math.round(v / Math.PI) === 1 ? "π" : Math.round(v / Math.PI) + "π") : "" + +v.toPrecision(6); }

    // One column that scrolls: parameters and work grow with the figure, and
    // a short (stacked) lens must not lay them over each other.
    Flickable {
        id: scroll
        anchors.fill: parent
        contentHeight: body.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: body
            width: scroll.width
            spacing: Theme.pad
            Column {
                id: head
                width: parent.width
                spacing: Theme.pad

                Tag {
                    label: lens.p ? ({ surface: "SURFACE", parametric: "PARAMETRIC CURVE", field: "VECTOR FIELD", ode: "DIFFERENTIAL EQUATION" }[lens.p.kind] || "CURVE")
                                  + "  " + (win.items.findIndex(x => x.i === win.sel) + 1)
                                  : "FIGURE"
                    jp: lens.p ? "曲線" : "図"
                    size: Theme.szBody
                }
                GlitchText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    pixelSize: Theme.szLead
                    letterSpacing: Theme.trkTight
                    fontFamily: Theme.fontMono
                    color: Theme.text
                    text: lens.p ? (lens.p.kind === "parametric" ? "x = " + lens.p.expr + "\ny = " + lens.p.expr2
                                  : lens.p.kind === "field" ? "F = (" + lens.p.expr + ",\n     " + lens.p.expr2 + ")"
                                  : lens.p.kind === "ode" ? (lens.p.expr === "1" ? "y' = " + lens.p.expr2 : "x' = " + lens.p.expr + "\ny' = " + lens.p.expr2)
                                  : (lens.p.kind === "surface" ? "z = " : "y = ") + lens.p.expr)
                         : win.opts.title ? win.opts.title : win.items.length ? win.items.length + (win.items.length === 1 ? " ITEM" : " ITEMS") : "EMPTY"
                }
                Flow {
                    width: parent.width
                    visible: !!lens.p
                    spacing: Theme.gutter
                    Readout {
                        anchors.verticalCenter: undefined
                        label: lens.p && lens.p.kind === "parametric" ? "T" : "X"
                        value: lens.p ? lens.fmt(lens.p.from) + " … " + lens.fmt(lens.p.to) : ""
                    }
                    Readout {
                        anchors.verticalCenter: undefined
                        visible: !!lens.p && lens.p.yfrom !== undefined
                        label: "Y"
                        value: lens.p && lens.p.yfrom !== undefined ? lens.fmt(lens.p.yfrom) + " … " + lens.fmt(lens.p.yto) : ""
                    }
                    Readout {
                        anchors.verticalCenter: undefined
                        label: "LABEL"
                        value: lens.p && lens.p.label ? lens.p.label : "—"
                    }
                }
                Text {
                    width: parent.width
                    visible: !!lens.p
                    wrapMode: Text.Wrap
                    text: (lens.p && lens.p.kind === "ode" ? (lens.p.starts || []).length + " TRAJECTORIES  ·  CLICK THE PAPER OR START X Y  ·  CLEAR STARTS  ·  " : "")
                          + "EDIT (F2, DOUBLE-CLICK)  ·  FROM <V>  ·  TO <V>  ·  LABEL <TEXT>  ·  DROP"
                    color: Theme.faint
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }
                Item { width: 1; height: Theme.pad }

                // ---- parameters ----------------------------------------------------------
                Section { width: parent.width; label: "PARAMETERS"; jp: "媒介変数"; visible: win.paramNames.length > 0 }
                Repeater {
                    model: win.paramNames
                    Item {
                        id: pr
                        required property string modelData
                        readonly property var range: win.paramRange(modelData)
                        width: head.width
                        height: 26
                        Text {
                            id: pname
                            width: 56
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: pr.modelData
                            color: win.playing === pr.modelData ? Theme.accent : Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szBody
                            font.weight: Font.Bold
                        }
                        Slider {
                            id: sl
                            anchors { left: pname.right; verticalCenter: parent.verticalCenter }
                            segs: 20
                            from: pr.range[0]
                            to: pr.range[1]
                            stepSize: (pr.range[1] - pr.range[0]) / 200
                            decimals: 2
                            value: win.paramValue(pr.modelData)
                            onMoved: v => { if (win.playing === pr.modelData) win.playing = ""; win.slide(pr.modelData, v); }
                            onPressedChanged: if (!pressed) win.keepLive()
                            Keys.onReleased: e => { if (e.key === Qt.Key_Left || e.key === Qt.Key_Right) win.keepLive(); }
                        }
                        Text {      // the range, and play/stop
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            text: (win.playing === pr.modelData ? "■ " : "▸ ") + lens.fmt(pr.range[0]) + "…" + lens.fmt(pr.range[1])
                            color: pm.containsMouse ? Theme.accent : Theme.dim
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szMicro
                            MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: win.exec(win.playing === pr.modelData ? "stop" : "play " + pr.modelData) }
                        }
                    }
                }
                Text {
                    width: parent.width
                    visible: win.paramNames.length > 0
                    wrapMode: Text.Wrap
                    text: "K = 2PI  ·  K 0..10 (ITS RANGE)  ·  PLAY K  ·  STOP"
                    color: Theme.faint
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }

                // ---- exact results ----------------------------------------------------------
                Section { width: parent.width; label: "WORK"; jp: "計算"; visible: win.work.length > 0 }
                Repeater {
                    model: win.work.slice(0, 3)
                    Item {
                        id: wk
                        required property var modelData
                        required property int index
                        width: head.width
                        height: wcol.height + Theme.gap
                        Rectangle { anchors.fill: parent; color: wm.containsMouse && wk.modelData.plot ? Theme.cardHover : "transparent" }
                        Column {
                            id: wcol
                            x: Theme.gap
                            width: parent.width - 2 * Theme.gap
                            spacing: 2
                            Text {
                                width: parent.width
                                visible: !wk.modelData.png
                                wrapMode: Text.Wrap
                                text: wk.modelData.text
                                color: wk.index === 0 ? Theme.text : Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szValue
                            }
                            Image {
                                visible: !!wk.modelData.png
                                width: Math.min(implicitWidth, parent.width)
                                height: implicitWidth > parent.width ? implicitHeight * parent.width / implicitWidth : implicitHeight
                                fillMode: Image.PreserveAspectFit
                                cache: false
                                smooth: true
                                opacity: wk.index === 0 ? 1 : 0.6
                                source: wk.modelData.png ? "file://" + wk.modelData.png : ""
                            }
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: (wk.modelData.value !== undefined && Math.abs(wk.modelData.value) > 0 && !Number.isInteger(wk.modelData.value)
                                       ? "≈ " + +wk.modelData.value.toPrecision(8) + "    " : "")
                                      + (wk.modelData.plot ? "CLICK TO PLOT" : "")
                                visible: text !== ""
                                color: Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                            }
                        }
                        MouseArea {
                            id: wm
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !!wk.modelData.plot
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.exec(wk.modelData.plot)
                        }
                    }
                }

                Section { width: parent.width; label: "CONTENTS"; jp: "内容"; visible: win.items.length > 0 }
            }

            // ---- what the figure holds -----------------------------------------------------
            Column {
                width: parent.width
                visible: win.items.length > 0
                spacing: 1
                Repeater {
                model: win.items
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool on: modelData.i === win.sel
                    width: parent.width
                    height: 34
                    Rectangle { anchors.fill: parent; color: row.on ? Theme.cardActive : rm.containsMouse ? Theme.cardHover : "transparent" }
                    Rectangle { visible: row.on; width: 2; height: parent.height; color: Theme.accent }
                    Text {
                        id: num
                        x: Theme.pad
                        anchors.verticalCenter: parent.verticalCenter
                        text: "" + (row.index + 1)
                        color: row.on ? Theme.accent : Theme.dim
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.szBody
                        font.weight: Font.Bold
                    }
                    Rectangle {      // its ink on the paper
                        id: swatch
                        anchors { left: num.right; leftMargin: Theme.pad; verticalCenter: parent.verticalCenter }
                        width: 18
                        height: row.modelData.s.kind === "surface" ? 10 : 2
                        color: win.ink(row.modelData.i)
                    }
                    Text {
                        anchors { left: swatch.right; leftMargin: Theme.pad; right: parent.right; rightMargin: Theme.pad; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight
                        text: row.modelData.s.label ? row.modelData.s.label + "   " + row.modelData.s.formula : row.modelData.s.formula
                        color: row.on ? Theme.text : Theme.dim
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.szBody
                    }
                    MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: win.sel = row.on ? -1 : row.modelData.i
                                onDoubleClicked: win.exec("edit " + (row.index + 1)) }
                }
                }
            }

            // An empty figure: things to try.
            Column {
                width: parent.width
                visible: win.items.length === 0
                spacing: Theme.gap
                Section { width: parent.width; label: "TRY"; jp: "例" }
                Repeater {
                    model: lens.examples
                    Item {
                        id: ex
                        required property string modelData
                        width: parent.width
                        height: 30
                        Rectangle { anchors.fill: parent; color: em.containsMouse ? Theme.cardHover : "transparent" }
                        Text {
                            x: Theme.pad
                            anchors.verticalCenter: parent.verticalCenter
                            text: "▸ " + ex.modelData
                            color: em.containsMouse ? Theme.accent : Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szBody
                        }
                        MouseArea { id: em; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.exec(ex.modelData) }
                    }
                }
            }

            // ---- the axes ---------------------------------------------------------------
            Column {
                id: axes
                width: parent.width
                spacing: Theme.pad
                Section { width: parent.width; label: "AXES"; jp: "軸" }
                Flow {
                    width: parent.width
                    spacing: Theme.gutter
                    Readout { anchors.verticalCenter: undefined; label: "X"; value: (win.opts.xlabel || "x") + (win.opts.logx ? "  LOG" : "") }
                    Readout { anchors.verticalCenter: undefined; label: "Y"; value: (win.opts.ylabel || "y") + (win.opts.logy ? "  LOG" : "") }
                    Readout { anchors.verticalCenter: undefined; label: "TITLE"; value: win.opts.title || "—" }
                    Readout { anchors.verticalCenter: undefined; visible: win.has3d; label: "VIEW"; value: Math.round(win.xrot) + "° TILT  " + Math.round(win.yrot) + "° TURN" }
                }
                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: "LOG X|Y  ·  LIN X|Y  ·  TITLE / XLABEL / YLABEL <TEXT>  ·  EXPORT [FILE.PDF|SVG|PNG|EPS]"
                          + (win.has3d ? "  ·  DRAG THE SURFACE TO TURN IT, DOUBLE-CLICK TO RESET  ·  VIEW <TILT> <TURN>" : "")
                    color: Theme.faint
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }
            }
        }
    }
}
