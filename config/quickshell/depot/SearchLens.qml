// The `?term` lens: the repositories and the AUR together. The field lights
// what you already have that matches; this is what you could install. An
// AUR package is a script anyone can upload, so installing one goes through
// reading its PKGBUILD.
import QtQuick
import "./common"

Item {
    id: page

    DepotQuery { id: q; args: ["search", win.term] }
    Component.onCompleted: q.run()
    Connections {
        target: win
        function onTermChanged() { page.review = ""; q.result = null; q.run(); }
        function onJobDone(ok) { q.run(); }
    }
    // A new term while the last search is still out: ask again once it lands.
    property string asked: ""
    Connections {
        target: q
        function onBusyChanged() {
            if (q.busy) page.asked = win.term;
            else if (page.asked !== win.term) Qt.callLater(q.run);
        }
    }

    property string review: ""               // the AUR package whose PKGBUILD is open
    DepotQuery { id: build; args: ["pkgbuild", page.review] }
    onReviewChanged: if (page.review) build.run()

    readonly property var rows: q.result
        ? q.result.repo.map(x => Object.assign({ src: "REPOSITORIES  " + q.result.repo.length }, x))
            .concat(q.result.aur.map(x => Object.assign({ src: "AUR  " + q.result.aur.length }, x)))
        : []

    Tag { id: head; label: "SEARCH · " + win.term.toUpperCase(); jp: "検索"; size: Theme.szBody; visible: page.review === "" }

    ListView {
        id: lv
        anchors { top: head.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right; bottom: parent.bottom }
        visible: page.review === ""
        clip: true
        spacing: 1
        boundsBehavior: Flickable.StopAtBounds
        model: page.rows
        // A section head over the first row of each source.
        delegate: Column {
            id: row
            required property var modelData
            required property int index
            width: lv.width
            spacing: Theme.gap
            Section {
                visible: row.index === 0 || page.rows[row.index - 1].src !== row.modelData.src
                width: row.width
                label: row.modelData.src
                jp: row.modelData.repo ? "公式" : "利用者"
            }
            Row2 {
                width: row.width
                name: row.modelData.name
                meta: row.modelData.version + (row.modelData.repo ? "   " + row.modelData.repo.toUpperCase()
                      : "   ▲" + row.modelData.votes + (row.modelData.outofdate ? "   OUT OF DATE" : ""))
                sub: row.modelData.desc
                onClicked: if (row.modelData.installed) win.pick(row.modelData.name)
                Text {
                    visible: row.modelData.installed
                    anchors.verticalCenter: parent.verticalCenter
                    text: "INSTALLED"
                    color: Theme.accent
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }
                Btn {
                    visible: !row.modelData.installed
                    text: row.modelData.repo ? "INSTALL" : "REVIEW…"
                    enabled: !win.jobRunning
                    onClicked: row.modelData.repo ? win.run("Install " + row.modelData.name, ["install", row.modelData.name])
                                                  : page.review = row.modelData.name
                }
            }
        }
        Text {
            anchors.centerIn: parent
            visible: lv.count === 0
            text: q.busy ? "SEARCHING" : q.error || "NOTHING FOUND"
            color: Theme.dim
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szBody
            font.letterSpacing: Theme.trkWide
            font.capitalization: Theme.labelCase
        }
    }

    // ---- reading a PKGBUILD before building it -------------------------------
    Item {
        anchors.fill: parent
        visible: page.review !== ""
        Tag { id: reviewHead; label: "PKGBUILD · " + page.review; jp: "建造"; size: Theme.szBody }
        Row {
            id: reviewBtns
            anchors { top: reviewHead.bottom; topMargin: Theme.pad }
            spacing: Theme.gap
            Btn {
                text: "INSTALL FROM AUR"
                tint: Theme.warn
                active: true
                enabled: !win.jobRunning && !!build.result && !build.busy
                onClicked: { win.run("Install " + page.review + " (AUR)", ["install", "--aur", page.review]); page.review = ""; }
            }
            Btn { text: "BACK"; onClicked: page.review = "" }
        }
        Text {
            id: warnText
            anchors { top: reviewBtns.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right }
            wrapMode: Text.Wrap
            text: "ANYONE CAN UPLOAD TO THE AUR. THIS SCRIPT RUNS ON YOUR MACHINE: CHECK WHERE IT DOWNLOADS FROM AND WHAT IT RUNS."
            color: Theme.warn
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
        }
        Rectangle {
            anchors { top: warnText.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right; bottom: parent.bottom }
            radius: Theme.ctlRadius
            color: Theme.modern ? "transparent" : Theme.socket
            border.width: Theme.modern ? 0 : 1
            border.color: Theme.edge
            Flickable {
                anchors.fill: parent
                anchors.margins: Theme.pad
                contentHeight: pk.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                TextEdit {
                    id: pk
                    width: parent.width
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.WrapAnywhere
                    text: build.busy ? "LOADING…" : build.result ? build.result.pkgbuild : build.error
                    color: Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
            }
        }
    }
}
