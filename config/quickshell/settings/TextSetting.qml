// A text setting: a Field bound to a Prefs key, committed on Enter or when
// focus leaves. Cleared, the key is removed and the default shows again.
// `status` is a short word beside the field (FOUND, NOT INSTALLED), and
// `bad` paints it as wrong.
import QtQuick
import "./common"

Row {
    id: ts

    required property string key
    required property string fallback
    property string status: ""
    property bool bad: false
    property int fieldWidth: 300

    readonly property string value: Prefs.get(ts.key, ts.fallback)

    spacing: Theme.pad

    Text {
        anchors.verticalCenter: parent.verticalCenter
        width: 96
        horizontalAlignment: Text.AlignRight
        text: ts.status
        color: ts.bad ? Theme.alert : Theme.dim
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szMicro
        font.letterSpacing: Theme.trkLabel
        font.capitalization: Theme.labelCase
    }

    Field {
        id: field
        width: ts.fieldWidth
        text: ts.value
        placeholder: ts.fallback
        onEditingFinished: {
            const v = field.text.trim();
            if (v === ts.value) return;
            Prefs.set(ts.key, v === "" || v === ts.fallback ? undefined : v);
            field.text = Prefs.get(ts.key, ts.fallback);
        }
    }
}
