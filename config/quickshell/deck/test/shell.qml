// Checks for Modern Cyber's Rail and Btn's hold-to-fire.
//   QT_QPA_PLATFORM=offscreen qs -p ~/.config/quickshell/deck/test/shell.qml
// Prints "rail: ok" and "hold: ok", or a FAIL line per broken expectation.
import QtQuick
import Quickshell
import "./common"

ShellRoot {
    Item {
        id: root
        property int bad: 0
        function ok(c, what) { if (!c) { root.bad++; console.log("FAIL:", what); } }

        Rail { id: rail; pitch: 29; span: 26 }

        // A dummy: nothing runs when it fires, it only counts.
        Btn { id: btn; holdMs: 120; property int fired: 0; onHeld: fired++; onClicked: fired += 100 }
        readonly property var press: btn.children[btn.children.length - 1]   // its MouseArea

        Component.onCompleted: {
            const trail = rail.children[0], head = rail.children[1];
            root.ok(rail.prev === -1, "starts marking nothing");
            rail.index = 2;
            root.ok(head.y === 58 && trail.opacity === 0, "first mark lands at once, no trail");
            rail.index = 0;
            root.ok(trail.y === 0 && trail.height === 2 * 29 + 26 && !trail.down, "a move up trails from the old row");
            root.ok(trail.opacity > 0, "the trail is lit");
            rail.index = -1;
            rail.index = 3;
            root.ok(head.y === 87, "after none, the next mark lands at once");
            console.log(root.bad ? "rail: " + root.bad + " failed" : "rail: ok");

            root.bad = 0;
            btn.hold();                                  // let go halfway...
            early.start();
        }
        Timer {
            id: early; interval: 50
            onTriggered: {
                btn.letGo();
                root.ok(btn.charge > 0 && btn.charge < 1, "a short hold is part-charged");
                root.press.clicked({ x: 1, y: 1 });       // the release's click must not fire it
                full.start();
            }
        }
        Timer {
            id: full; interval: 300
            onTriggered: {
                root.ok(btn.fired === 0, "letting go early (or a click) fires nothing");
                root.ok(btn.charge === 0, "letting go drains it");
                btn.hold();                              // ...then hold it through
                done.start();
            }
        }
        Timer {
            id: done; interval: 400
            onTriggered: {
                root.ok(btn.fired === 1, "a full hold fires once (fired " + btn.fired + ")");
                console.log(root.bad ? "hold: " + root.bad + " failed" : "hold: ok");
                Qt.quit();
            }
        }
    }
}
