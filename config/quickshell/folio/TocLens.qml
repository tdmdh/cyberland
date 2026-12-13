import QtQuick
import QtQuick.Controls
import QtQuick.Pdf
import "./common"

Item {
    id: lens

    property PdfDocument doc: null
    property PdfSearchModel searchModel: null
    property string activeTab: "toc"    // "toc" | "search" | "info"
    property string filePath: ""
    property int currentPage: 0

    signal jumpToPage(int page)

    PdfBookmarkModel {
        id: bookmarks
        document: lens.doc
    }

    Column {
        anchors.fill: parent
        anchors.margins: Theme.gutter
        spacing: Theme.pad

        // Tabs Header: TOC, SEARCH, INFO
        Row {
            width: parent.width
            spacing: Theme.gap + 2

            Btn {
                implicitHeight: 26
                text: "OUTLINE"
                jp: "目次"
                active: lens.activeTab === "toc"
                onClicked: lens.activeTab = "toc"
            }

            Btn {
                implicitHeight: 26
                text: "SEARCH"
                jp: "検索"
                active: lens.activeTab === "search"
                onClicked: lens.activeTab = "search"
            }

            Btn {
                implicitHeight: 26
                text: "SPECS"
                jp: "諸元"
                active: lens.activeTab === "info"
                onClicked: lens.activeTab = "info"
            }
        }

        Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.line2 }

        // TAB 1: OUTLINE / TABLE OF CONTENTS
        Item {
            width: parent.width
            height: parent.height - 50
            visible: lens.activeTab === "toc"

            ListView {
                id: bookmarkList
                anchors.fill: parent
                model: bookmarks
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                spacing: 2

                delegate: Rectangle {
                    radius: Theme.modern ? Theme.ctlRadius : 0
                    id: bmDelegate
                    width: bookmarkList.width
                    height: 32
                    color: Theme.modern ? (mouseBm.containsMouse ? Theme.raisedHi : Theme.raised) : mouseBm.containsMouse ? Theme.cardHover : Theme.cardDark
                    border.width: Theme.modern ? 0 : (1)
                    border.color: mouseBm.containsMouse ? Theme.accentEdge : Theme.edge

                    MouseArea {
                        id: mouseBm
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (model.page !== undefined && model.page >= 0) {
                                lens.jumpToPage(model.page);
                            }
                        }
                    }

                    Item {
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Theme.pad }
                        height: parent.height

                        Text {
                            anchors {
                                left: parent.left
                                right: pageNumText.left
                                rightMargin: Theme.pad
                                verticalCenter: parent.verticalCenter
                            }
                            text: (model.title || "Section")
                            color: mouseBm.containsMouse ? Theme.accent : Theme.text
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szBody
                            elide: Text.ElideRight
                        }

                        Text {
                            id: pageNumText
                            anchors {
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                            }
                            text: "p." + ((model.page !== undefined ? model.page : 0) + 1)
                            color: Theme.dim
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szMicro
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: bookmarkList.count === 0
                    text: "NO EMBEDDED OUTLINE IN DOCUMENT"
                    color: Theme.faint
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
            }
        }

        // TAB 2: SEARCH RESULTS
        Item {
            width: parent.width
            height: parent.height - 50
            visible: lens.activeTab === "search"

            ListView {
                id: searchList
                anchors.fill: parent
                model: lens.searchModel
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                spacing: Theme.gap

                delegate: Rectangle {
                    radius: Theme.modern ? Theme.ctlRadius : 0
                    width: searchList.width
                    height: 48
                    color: Theme.modern ? (mouseSrch.containsMouse ? Theme.raisedHi : Theme.raised) : mouseSrch.containsMouse ? Theme.cardHover : Theme.cardDark
                    border.width: Theme.modern ? 0 : (1)
                    border.color: mouseSrch.containsMouse ? Theme.accentEdge : Theme.edge

                    MouseArea {
                        id: mouseSrch
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (model.page !== undefined) lens.jumpToPage(model.page);
                        }
                    }

                    Column {
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Theme.pad }
                        spacing: 2

                        Row {
                            spacing: Theme.pad
                            Badge {
                                text: "PAGE " + ((model.page !== undefined ? model.page : 0) + 1)
                                tint: Theme.accent
                            }
                        }

                        Text {
                            width: parent.width
                            text: model.contextBefore ? "…" + model.contextBefore + " <b>" + model.string + "</b> " + model.contextAfter + "…" : (model.string || "Match")
                            textFormat: Text.RichText
                            color: Theme.text
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szMicro
                            elide: Text.ElideRight
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: searchList.count === 0
                    text: lens.searchModel && lens.searchModel.searchString !== "" ? "NO MATCHES FOUND" : "TYPE `find <term>` IN CONDUIT"
                    color: Theme.faint
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
            }
        }

        // TAB 3: DOCUMENT SPECS
        Item {
            width: parent.width
            height: parent.height - 50
            visible: lens.activeTab === "info"

            Flickable {
                anchors.fill: parent
                contentHeight: specCol.implicitHeight + 20
                clip: true

                Column {
                    id: specCol
                    width: parent.width
                    spacing: Theme.gutter

                    Column {
                        width: parent.width
                        spacing: Theme.gap + 2

                        Text {
                            text: "METADATA & ATTRIBUTES"
                            color: Theme.dim
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szMicro
                            font.letterSpacing: Theme.trkLabel
                            font.capitalization: Theme.labelCase
                        }

                        Grid {
                            columns: 2
                            rowSpacing: 6
                            columnSpacing: Theme.gutter

                            Text { text: "TITLE"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                            Text { text: lens.doc && lens.doc.title ? lens.doc.title : "—"; color: Theme.text; font.family: Theme.fontMono; font.pixelSize: Theme.szMicro; width: 260; elide: Text.ElideRight }

                            Text { text: "AUTHOR"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                            Text { text: lens.doc && lens.doc.author ? lens.doc.author : "—"; color: Theme.text; font.family: Theme.fontMono; font.pixelSize: Theme.szMicro; width: 260; elide: Text.ElideRight }

                            Text { text: "PAGES"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                            Text { text: lens.doc ? "" + lens.doc.pageCount : "0"; color: Theme.text; font.family: Theme.fontMono; font.pixelSize: Theme.szMicro }

                            Text { text: "CREATOR"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                            Text { text: lens.doc && lens.doc.creator ? lens.doc.creator : "—"; color: Theme.text; font.family: Theme.fontMono; font.pixelSize: Theme.szMicro; width: 260; elide: Text.ElideRight }

                            Text { text: "PRODUCER"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                            Text { text: lens.doc && lens.doc.producer ? lens.doc.producer : "—"; color: Theme.text; font.family: Theme.fontMono; font.pixelSize: Theme.szMicro; width: 260; elide: Text.ElideRight }

                            Text { text: "FILE PATH"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                            Text { text: lens.filePath ? lens.filePath : "—"; color: Theme.text; font.family: Theme.fontMono; font.pixelSize: Theme.szMicro; width: 260; elide: Text.ElideMiddle }
                        }
                    }
                }
            }
        }
    }
}
