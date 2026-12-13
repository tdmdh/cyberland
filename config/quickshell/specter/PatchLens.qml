import QtQuick
import QtQuick.Controls
import "./common"

Item {
    id: lens

    property var node: null
    property var allNodes: []
    property var links: []
    property var defaults: ({})

    signal setVolume(int id, real val)
    signal toggleMute(int id)
    signal setDefault(int id)
    signal createLink(string outPort, string inPort)
    signal destroyLink(string outPort, string inPort)
    signal killProcess(int pid)

    readonly property var nodeLinks: {
        if (!lens.node) return [];
        const nid = lens.node.id;
        return lens.links.filter(l => l.out_node === nid || l.in_node === nid);
    }

    Flickable {
        anchors.fill: parent
        contentHeight: contentCol.implicitHeight + 40
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: contentCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.gutter }
            spacing: Theme.gutter

            // Title & Class Tag
            Column {
                width: parent.width
                spacing: Theme.gap

                Row {
                    spacing: Theme.gap + 2
                    Badge {
                        text: lens.node ? (lens.node.media_class || "AUDIO").toUpperCase() : "IDLE"
                        tint: Theme.accent
                    }
                    Badge {
                        visible: lens.node && lens.node.is_default
                        text: "SYSTEM DEFAULT"
                        tint: Theme.accent
                    }
                    Badge {
                        visible: lens.node && lens.node.muted
                        text: "MUTED"
                        tint: Theme.alert
                    }
                }

                Text {
                    width: parent.width
                    text: lens.node ? (lens.node.nick || lens.node.desc || lens.node.name) : "SELECT A NODE"
                    color: Theme.text
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szLead
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                }

                Text {
                    width: parent.width
                    text: lens.node ? lens.node.name : ""
                    color: Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                    wrapMode: Text.Wrap
                }
            }

            Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.line2 }

            // Primary Controls: Volume & Actions
            Column {
                width: parent.width
                spacing: Theme.pad
                visible: lens.node !== null

                Text {
                    text: "GAIN & OUTPUT CONTROL"
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }

                Row {
                    width: parent.width
                    spacing: Theme.pad

                    Slider {
                        id: volSlider
                        from: 0.0
                        to: 1.5
                        stepSize: 0.02
                        decimals: 2
                        value: lens.node ? lens.node.volume : 1.0
                        segs: 20
                        onMoved: v => {
                            if (lens.node) lens.setVolume(lens.node.id, v);
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: lens.node ? Math.round(lens.node.volume * 100) + "%" : "100%"
                        color: Theme.accent
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.szValue
                    }
                }

                Row {
                    spacing: Theme.pad

                    Btn {
                        text: lens.node && lens.node.muted ? "UNMUTE" : "MUTE"
                        active: lens.node && lens.node.muted
                        tint: Theme.alert
                        onClicked: if (lens.node) lens.toggleMute(lens.node.id)
                    }

                    Btn {
                        visible: lens.node && (lens.node.media_class === "Audio/Sink" || lens.node.media_class === "Audio/Source") && !lens.node.is_default
                        text: "SET AS DEFAULT"
                        tint: Theme.accent
                        onClicked: if (lens.node) lens.setDefault(lens.node.id)
                    }

                    Btn {
                        visible: lens.node && lens.node.pid
                        text: "TERMINATE APP"
                        tint: Theme.alert
                        onClicked: if (lens.node && lens.node.pid) lens.killProcess(lens.node.pid)
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.line2; visible: !Theme.modern && (lens.node !== null) }

            // Technical Specs
            Column {
                width: parent.width
                spacing: Theme.gap + 2
                visible: lens.node !== null

                Text {
                    text: "NODE SPECIFICATIONS"
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }

                Grid {
                    columns: 2
                    rowSpacing: 4
                    columnSpacing: Theme.gutter

                    Text { text: "NODE ID"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                    Text { text: lens.node ? "" + lens.node.id : "—"; color: Theme.text; font.family: Theme.fontMono; font.pixelSize: Theme.szMicro }

                    Text { text: "SAMPLE RATE"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                    Text { text: lens.node ? lens.node.rate + " Hz" : "—"; color: Theme.text; font.family: Theme.fontMono; font.pixelSize: Theme.szMicro }

                    Text { text: "CHANNELS"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                    Text { text: lens.node ? lens.node.channels + " ch" : "—"; color: Theme.text; font.family: Theme.fontMono; font.pixelSize: Theme.szMicro }

                    Text { text: "PROCESS BINARY"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                    Text { text: lens.node && lens.node.binary ? lens.node.binary : "—"; color: Theme.text; font.family: Theme.fontMono; font.pixelSize: Theme.szMicro; elide: Text.ElideMiddle }
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.line2; visible: !Theme.modern && (lens.node !== null) }

            // Active Links
            Column {
                width: parent.width
                spacing: Theme.pad
                visible: lens.node !== null

                Text {
                    text: "ACTIVE PATCH LINKS (" + lens.nodeLinks.length + ")"
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }

                Repeater {
                    model: lens.nodeLinks
                    Rectangle {
                        width: parent.width
                        height: 38
                        radius: Theme.ctlRadius
                        color: Theme.modern ? Theme.raised : Theme.cardDark
                        border.width: Theme.modern ? 0 : 1
                        border.color: Theme.line2

                        Row {
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Theme.pad }
                            spacing: Theme.pad

                            Text {
                                text: modelData.out_port_name + "  ▸  " + modelData.in_port_name
                                color: Theme.text
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                                elide: Text.ElideRight
                                width: parent.width - 90
                            }

                            Btn {
                                implicitHeight: 22
                                implicitWidth: 70
                                text: "UNLINK"
                                tint: Theme.alert
                                onClicked: lens.destroyLink(modelData.out_port_name, modelData.in_port_name)
                            }
                        }
                    }
                }

                Text {
                    visible: lens.nodeLinks.length === 0
                    text: "NO DIRECT LINKS ACTIVE"
                    color: Theme.faint
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.line2; visible: !Theme.modern && (lens.node !== null) }

            // Available Targets for Patching
            Column {
                width: parent.width
                spacing: Theme.pad
                visible: lens.node !== null && lens.node.ports && lens.node.ports.some(p => p.direction === "out")

                Text {
                    text: "PATCH TO OUTPUT DESTINATION"
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }

                Repeater {
                    model: lens.node ? lens.allNodes.filter(n => n.id !== lens.node.id && n.ports && n.ports.some(p => p.direction === "in")) : []
                    Rectangle {
                        width: parent.width
                        height: 38
                        radius: Theme.ctlRadius
                        color: Theme.modern ? Theme.raised : Theme.cardDark
                        border.width: Theme.modern ? 0 : 1
                        border.color: Theme.line2

                        Row {
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Theme.pad }
                            spacing: Theme.pad

                            Text {
                                text: (modelData.nick || modelData.name)
                                color: Theme.text
                                font.family: Theme.fontDisplay
                                font.pixelSize: Theme.szBody
                                elide: Text.ElideRight
                                width: parent.width - 80
                            }

                            Btn {
                                implicitHeight: 22
                                implicitWidth: 60
                                text: "LINK"
                                tint: Theme.accent
                                onClicked: {
                                    const outP = lens.node.ports.find(p => p.direction === "out");
                                    const inP = modelData.ports.find(p => p.direction === "in");
                                    if (outP && inP) {
                                        lens.createLink(outP.name, inP.name);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
