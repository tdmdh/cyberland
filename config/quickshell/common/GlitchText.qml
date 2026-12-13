// Cascading Multi-Pass Alphanumeric Decrypt Cipher with Analog Chromatic Tearing.
// 3-Stage Cybernetic Decryption: Entropy Stream -> Matrix Katakana -> Progressive Lock-In.
import QtQuick
import "."

Item {
    id: glText

    property string text: ""
    property string jp: ""
    property color color: Theme.accent
    property color jpColor: Theme.line
    property int pixelSize: Theme.szLead
    property real letterSpacing: Theme.trkWide
    property int weight: Font.Medium
    property string fontFamily: Theme.fontDisplay
    // As on Text. They apply once the item is given a width; unset, it is as
    // wide as its text and none of them matter.
    property int    wrapMode: Text.NoWrap
    property int    elide: Text.ElideNone
    property int    maximumLineCount: 1000
    property real   lineHeight: 1
    // A number: it decodes through digits only, so the face never falls
    // back to another font mid-scramble (Modern Cyber's hero numerals).
    property bool   digits: false
    // Off, a change just shows. For text that changes every frame (a count-up):
    // each change restarts the scramble, so it would never land.
    property bool   decode: true
    property int    capitalization: Font.MixedCase   // as on Text (Modern Cyber's lowercase labels)

    implicitWidth: mainText.implicitWidth + (jpText.visible ? jpText.implicitWidth + row.spacing : 0)
    implicitHeight: row.implicitHeight

    readonly property string glyphsEntropy: "01010110010x7F!#$<>[]|/\\+_="
    readonly property string glyphsMatrix:  "0123456789ABCDEFｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉ⬡☵◇"
    property string displayText: text
    property int scrambleSteps: 0
    property real jitterY: 0

    function trigger() {
        if (!glText.text || glText.text.length === 0) {
            displayText = "";
            return;
        }
        // Motion off: the label just is, no decrypt.
        if (!Theme.motion || !glText.decode) {
            scrambleTimer.stop();
            scrambleSteps = 0;
            displayText = text;
            return;
        }
        scrambleSteps = 7;
        jitterY = (Math.random() - 0.5) * 1.5;
        scrambleTimer.restart();
    }

    onTextChanged: trigger()
    Component.onCompleted: trigger()

    Timer {
        id: scrambleTimer
        interval: 26
        repeat: true
        onTriggered: {
            if (glText.scrambleSteps <= 0) {
                glText.displayText = glText.text;
                glText.jitterY = 0;
                stop();
                return;
            }
            glText.scrambleSteps--;
            glText.jitterY = (Math.random() - 0.5) * 1.5;

            const t = glText.text;
            const len = t.length;
            const step = glText.scrambleSteps;
            const lockedCount = step > 2 ? 0 : Math.floor((3 - step) / 3 * len);

            let scrambled = "";
            for (let i = 0; i < len; i++) {
                const ch = t[i];
                if (ch === " " || ch === "/" || ch === "[" || ch === "]" || ch === ":" || ch === "-" || ch === "·" || ch === "•") {
                    scrambled += ch;
                } else if (i < lockedCount) {
                    scrambled += ch;
                } else if (i === lockedCount && !glText.digits) {
                    scrambled += Math.random() < 0.4 ? "_" : glText.glyphsMatrix[Math.floor(Math.random() * glText.glyphsMatrix.length)];
                } else {
                    const pool = glText.digits ? "0123456789" : step > 4 ? glText.glyphsEntropy : glText.glyphsMatrix;
                    scrambled += pool[Math.floor(Math.random() * pool.length)];
                }
            }
            glText.displayText = scrambled;
        }
    }

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: 9

        Item {
            id: face
            anchors.verticalCenter: parent.verticalCenter
            readonly property bool sized: glText.width > 0 && (glText.wrapMode !== Text.NoWrap || glText.elide !== Text.ElideNone)
            width: face.sized ? Math.max(0, glText.width - (jpText.visible ? jpText.implicitWidth + row.spacing : 0)) : mainText.implicitWidth
            height: mainText.height

            // Chromatic aberration: Neon Cyan split (left) + vertical scan jitter
            Text {
                visible: glText.scrambleSteps > 0
                x: -1.5
                y: glText.jitterY
                width: face.width
                wrapMode: glText.wrapMode
                elide: glText.elide
                maximumLineCount: glText.maximumLineCount
                lineHeight: glText.lineHeight
                text: glText.displayText
                color: Theme.accent
                opacity: 0.75
                font.family: glText.fontFamily
                font.pixelSize: glText.pixelSize
                font.letterSpacing: glText.letterSpacing
                font.weight: glText.weight
                font.capitalization: glText.capitalization
            }

            // Chromatic aberration: Neon Magenta split (right) + inverted vertical jitter
            Text {
                visible: glText.scrambleSteps > 0
                x: 1.5
                y: -glText.jitterY
                width: face.width
                wrapMode: glText.wrapMode
                elide: glText.elide
                maximumLineCount: glText.maximumLineCount
                lineHeight: glText.lineHeight
                text: glText.displayText
                color: Theme.accent2
                opacity: 0.75
                font.family: glText.fontFamily
                font.pixelSize: glText.pixelSize
                font.letterSpacing: glText.letterSpacing
                font.weight: glText.weight
                font.capitalization: glText.capitalization
            }

            // Primary decrypted text
            Text {
                id: mainText
                width: face.width
                wrapMode: glText.wrapMode
                elide: glText.elide
                maximumLineCount: glText.maximumLineCount
                lineHeight: glText.lineHeight
                text: glText.displayText
                color: glText.color
                font.family: glText.fontFamily
                font.pixelSize: glText.pixelSize
                font.letterSpacing: glText.letterSpacing
                font.weight: glText.weight
                font.capitalization: glText.capitalization
            }
        }

        Text {
            id: jpText
            anchors.verticalCenter: parent.verticalCenter
            visible: glText.jp !== "" && Theme.showJP
            text: glText.jp
            color: glText.jpColor
            font.family: Theme.fontJP
            font.pixelSize: Math.max(10, glText.pixelSize - 5)
        }
    }
}
