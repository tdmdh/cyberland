import QtQuick
import QtQuick.Controls
import QtQuick.Pdf
import QtQuick.Effects
import "./common"

Item {
    id: book

    required property PdfDocument document
    property int currentPage: 0
    property bool coverAlone: true
    property real zoomScale: 1.0
    property bool darkMode: true
    property real pageRotation: 0

    readonly property real rotationModulus: Math.abs(book.pageRotation % 180)
    readonly property bool rot90: rotationModulus > 45 && rotationModulus < 135

    signal pageChanged(int page)

    // Current page pair
    readonly property var spread: {
        const p = book.currentPage;
        if (!book.document || book.document.pageCount <= 0) return { left: -1, right: -1 };
        if (book.coverAlone) {
            if (p <= 0) return { left: -1, right: 0 };
            const l = (p % 2 === 1) ? p : (p - 1);
            return { left: l, right: l + 1 };
        } else {
            const l = Math.floor(p / 2) * 2;
            return { left: l, right: l + 1 };
        }
    }

    readonly property bool hasLeft: spread.left >= 0 && spread.left < (document ? document.pageCount : 0)
    readonly property bool hasRight: spread.right >= 0 && spread.right < (document ? document.pageCount : 0)
    readonly property bool isCover: spread.left === -1 && spread.right === 0

    // Measure point dimensions for scaling (respecting rotation)
    readonly property real ptWidthLeft: hasLeft ? (rot90 ? document.pagePointSize(spread.left).height : document.pagePointSize(spread.left).width) : 612
    readonly property real ptHeightLeft: hasLeft ? (rot90 ? document.pagePointSize(spread.left).width : document.pagePointSize(spread.left).height) : 792
    readonly property real ptWidthRight: hasRight ? (rot90 ? document.pagePointSize(spread.right).height : document.pagePointSize(spread.right).width) : 612
    readonly property real ptHeightRight: hasRight ? (rot90 ? document.pagePointSize(spread.right).width : document.pagePointSize(spread.right).height) : 792

    readonly property real availW: Math.max(200, book.width - 64)
    readonly property real availH: Math.max(200, book.height - 84)

    readonly property real baseScale: {
        if (!document || document.status !== PdfDocument.Ready || document.pageCount <= 0) return 1.0;
        if (hasLeft && hasRight) {
            const totalW = ptWidthLeft + ptWidthRight + 16;
            const maxH = Math.max(ptHeightLeft, ptHeightRight);
            return Math.min(availW / totalW, availH / maxH);
        } else {
            const w = hasRight ? ptWidthRight : ptWidthLeft;
            const h = hasRight ? ptHeightRight : ptHeightLeft;
            return Math.min(availW / w, availH / h);
        }
    }

    readonly property real renderScale: Math.max(0.2, Math.min(4.0, baseScale * book.zoomScale))

    function goToPage(p) {
        if (!book.document || book.document.pageCount <= 0) return;
        const target = Math.max(0, Math.min(book.document.pageCount - 1, p));
        if (book.currentPage !== target) {
            book.currentPage = target;
            book.pageChanged(target);
        }
    }

    function nextSpread() {
        if (!document || document.pageCount <= 0) return;
        if (book.coverAlone && spread.left === -1) {
            goToPage(1);
        } else {
            const nextP = spread.right + 1;
            if (nextP < document.pageCount) goToPage(nextP);
        }
    }

    function prevSpread() {
        if (!document || document.pageCount <= 0) return;
        if (book.coverAlone && spread.left <= 1) {
            goToPage(0);
        } else {
            const prevP = spread.left - 2;
            goToPage(Math.max(0, prevP));
        }
    }

    function scrollDown(amount) {
        if (flick.contentHeight > flick.height && flick.contentY + flick.height + 10 < flick.contentHeight) {
            flick.contentY = Math.min(flick.contentHeight - flick.height, flick.contentY + (amount || 100));
        } else {
            nextSpread();
            flick.contentY = 0;
        }
    }

    function scrollUp(amount) {
        if (flick.contentHeight > flick.height && flick.contentY > 10) {
            flick.contentY = Math.max(0, flick.contentY - (amount || 100));
        } else {
            prevSpread();
            flick.contentY = Math.max(0, flick.contentHeight - flick.height);
        }
    }

    // Interactive Flickable Container
    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: Math.max(width, spreadContainer.width + 48)
        contentHeight: Math.max(height, spreadContainer.height + 48)
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        // Wheel navigation for flipping spreads
        WheelHandler {
            id: wheelHandler
            property int accumDelta: 0
            onWheel: event => {
                accumDelta += event.angleDelta.y;
                if (accumDelta >= 120) {
                    book.prevSpread();
                    accumDelta = 0;
                } else if (accumDelta <= -120) {
                    book.nextSpread();
                    accumDelta = 0;
                }
            }
        }

        Item {
            id: spreadContainer
            anchors.centerIn: parent
            width: bookRow.width
            height: bookRow.height + 32

            // Left Page Navigation Trigger Area
            MouseArea {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom; leftMargin: -40 }
                width: 40
                cursorShape: Qt.PointingHandCursor
                onClicked: book.prevSpread()
                Rectangle {
                    radius: Theme.modern ? Theme.ctlRadius : 0
                    anchors.centerIn: parent
                    width: 28; height: 48
                    color: Theme.modern ? Theme.raised : Theme.cardDark
                    border.width: Theme.modern ? 0 : 1; border.color: Theme.line2
                    opacity: parent.containsMouse ? 1.0 : 0.25
                    Text {
                        anchors.centerIn: parent
                        text: "◂"
                        color: Theme.accent
                        font.pixelSize: Theme.szValue
                    }
                }
            }

            // Right Page Navigation Trigger Area
            MouseArea {
                anchors { right: parent.right; top: parent.top; bottom: parent.bottom; rightMargin: -40 }
                width: 40
                cursorShape: Qt.PointingHandCursor
                onClicked: book.nextSpread()
                Rectangle {
                    radius: Theme.modern ? Theme.ctlRadius : 0
                    anchors.centerIn: parent
                    width: 28; height: 48
                    color: Theme.modern ? Theme.raised : Theme.cardDark
                    border.width: Theme.modern ? 0 : 1; border.color: Theme.line2
                    opacity: parent.containsMouse ? 1.0 : 0.25
                    Text {
                        anchors.centerIn: parent
                        text: "▸"
                        color: Theme.accent
                        font.pixelSize: Theme.szValue
                    }
                }
            }

            // Book Spread Row (Left Page • Spine • Right Page)
            Row {
                id: bookRow
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8

                // LEFT PAGE PLATE
                Item {
                    id: leftPlate
                    width: book.rot90 ? leftView.height : leftView.width
                    height: book.rot90 ? leftView.width : leftView.height
                    visible: book.hasLeft

                    Rectangle {
                        radius: Theme.modern ? 4 : 0
                        anchors.fill: parent
                        color: Theme.cardDark
                        border.width: Theme.modern ? 0 : (1)
                        border.color: Theme.line2
                    }

                    PdfPageView {
                        id: leftView
                        anchors.centerIn: parent
                        rotation: book.pageRotation
                        document: book.document
                        renderScale: book.renderScale

                        layer.enabled: book.darkMode
                        layer.effect: MultiEffect {
                            brightness: -0.15
                            contrast: 0.25
                            colorization: 0.1
                            colorizationColor: Theme.accent
                        }
                    }

                    // Left Page Number Tag
                    Badge {
                        anchors { left: parent.left; top: parent.bottom; topMargin: 6 }
                        text: "PAGE " + (book.spread.left + 1)
                        tint: Theme.dim
                    }
                }

                // BOOK SPINE & BINDING GROOVE
                Rectangle {
                    radius: Theme.modern ? 2 : 0
                    id: spine
                    width: 4
                    height: Math.max(book.hasLeft ? leftPlate.height : 0, book.hasRight ? rightPlate.height : 0)
                    color: Theme.cardDark
                    border.width: Theme.modern ? 0 : (1)
                    border.color: Theme.line2
                    visible: book.hasLeft && book.hasRight
                    anchors.verticalCenter: parent.verticalCenter

                    // Vertical Laser Stitch Line
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 1
                        height: parent.height - 8
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.accentEdge
                        opacity: 0.7
                    }
                }

                // RIGHT PAGE PLATE (OR COVER)
                Item {
                    id: rightPlate
                    width: book.rot90 ? rightView.height : rightView.width
                    height: book.rot90 ? rightView.width : rightView.height
                    visible: book.hasRight

                    Rectangle {
                        radius: Theme.modern ? 4 : 0
                        anchors.fill: parent
                        color: Theme.cardDark
                        border.width: Theme.modern ? 0 : (1)
                        border.color: Theme.line2
                    }

                    PdfPageView {
                        id: rightView
                        anchors.centerIn: parent
                        rotation: book.pageRotation
                        document: book.document
                        renderScale: book.renderScale

                        layer.enabled: book.darkMode
                        layer.effect: MultiEffect {
                            brightness: -0.15
                            contrast: 0.25
                            colorization: 0.1
                            colorizationColor: Theme.accent
                        }
                    }

                    // Right Page Number Tag
                    Badge {
                        anchors { right: parent.right; top: parent.bottom; topMargin: 6 }
                        text: book.isCover ? "COVER" : "PAGE " + (book.spread.right + 1)
                        tint: book.isCover ? Theme.accent : Theme.dim
                    }
                }
            }
        }
    }

    // Update views whenever spread changes
    function syncPageViews() {
        if (!document || document.status !== PdfDocument.Ready) return;
        if (hasLeft) leftView.goToPage(spread.left);
        if (hasRight) rightView.goToPage(spread.right);
    }

    onSpreadChanged: Qt.callLater(syncPageViews)
    Component.onCompleted: Qt.callLater(syncPageViews)
    Connections {
        target: book.document
        function onStatusChanged() {
            if (book.document.status === PdfDocument.Ready) Qt.callLater(book.syncPageViews);
        }
    }
}
