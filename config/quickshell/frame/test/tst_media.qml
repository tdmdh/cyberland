import QtQuick
import QtTest

Item {
    id: root
    width: 420; height: 120
    property int baseClicks: 0

    // The island's own click zone, underneath the card.
    MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: root.baseClicks++ }

    QtObject {
        id: fake
        property bool isPlaying: true
        property bool canGoNext: true
        property bool canGoPrevious: true
        property bool canTogglePlaying: true
        property string trackTitle: "Title"
        property string trackArtist: "Artist"
        property string trackArtUrl: ""
        property bool lengthSupported: true
        property real length: 200
        property bool positionSupported: true
        property real position: 10
        property var calls: []
        function next() { calls.push("next") }
        function previous() { calls.push("prev") }
        function togglePlaying() { calls.push("toggle") }
    }

    MediaCard { id: card; z: 2; x: 23; y: 10; width: 374; player: fake; active: true }

    TestCase {
        name: "media"; when: windowShown

        // Controls are three 30px buttons, 4px apart, right-aligned in a 38px header.
        readonly property real cx: card.x + 374 - 98
        readonly property real cy: card.y + 19

        function test_controls_call_the_player() {
            fake.calls = []
            mouseClick(root, cx + 15, cy)
            mouseClick(root, cx + 34 + 15, cy)
            mouseClick(root, cx + 68 + 15, cy)
            compare(fake.calls.join(","), "prev,toggle,next")
            compare(root.baseClicks, 0, "a click on a control fell through to the island's own click")
        }
        function test_other_clicks_reach_the_island() {
            root.baseClicks = 0
            mouseClick(root, card.x + 100, cy)
            compare(root.baseClicks, 1, "clicks elsewhere on the card must still reach the island")
        }
        function test_unusable_control_is_inert() {
            fake.calls = []
            fake.canGoNext = false
            mouseClick(root, cx + 68 + 15, cy)
            compare(fake.calls.length, 0)
            fake.canGoNext = true
        }
        function test_no_player_does_not_throw() {
            card.player = null
            wait(50)
            mouseClick(root, cx + 15, cy)
            card.player = fake
        }
    }
}
