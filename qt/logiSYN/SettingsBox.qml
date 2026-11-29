import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

/**
 * @file SettingsBox.qml
 * @brief Top-left box for the selected part's settings (bits, mux inputs, shifter op, clock edge,
 *        SET/RESET pins) and, in the editor, an INPUT / OUTPUT port name.
 */

Rectangle
{
    id: settingsBox
    /// The Sandbox window this belongs to (all state and functions live there).
    required property var sandbox

    objectName: "settingsBox"
    readonly property var part: sandbox.settingsPart
    readonly property string k: part ? part.kind : ""
    readonly property var p: part ? part.spec.params : ({})
    readonly property bool isFF: k === "DFF" || k === "TFF" || k === "JKFF" || k === "SRFF"

    /// Changes one setting of the selected part (sandbox.changeParam: one undo step).
    function change(key, v)
    {
        sandbox.changeParam(part, key, v)
    }

    visible: part !== null
    anchors.left: parent.left
    anchors.top: parent.top
    anchors.margins: 10
    z: 6
    width: settingsCol.implicitWidth + 20
    height: settingsCol.implicitHeight + 16
    radius: 4
    color: "#2b2f38"
    border.color: "#3a404c"

    ColumnLayout
    {
        id: settingsCol
        x: 10
        y: 8
        spacing: 6

        Text
        {
            text: !settingsBox.part ? ""
                  : settingsBox.part.isTerminal ? (settingsBox.k === "INPUT" ? "Input port" : "Output port")
                  : settingsBox.part.spec.title + " settings"
            color: "white"
            font.bold: true
            font.pixelSize: 13
        }

        // editor: port name of an INPUT / OUTPUT (Enter or leaving the field applies it)
        RowLayout
        {
            visible: settingsBox.k === "INPUT" || settingsBox.k === "OUTPUT"
            Text { text: "name"; color: "#c9d1d9"; Layout.preferredWidth: 50 }
            TextField
            {
                id: portField
                objectName: "portField"
                Layout.preferredWidth: 110
                maximumLength: 16
                // the port being renamed is pinned when typing starts: clicking another
                // part ends the edit AFTER the selection already moved on
                property var target: null
                onTextEdited: target = settingsBox.part
                onEditingFinished:
                {
                    if (target)
                        sandbox.renamePort(target, text)
                    target = null
                }
            }
            Binding { target: portField; property: "text"; value: settingsBox.part ? settingsBox.part.label : "" }
        }

        // bits: adder / shifter / register
        RowLayout
        {
            visible: settingsBox.k === "ADDER" || settingsBox.k === "SHIFTER" || settingsBox.k === "REGISTER"
            Text { text: "bits"; color: "#c9d1d9"; Layout.preferredWidth: 50 }
            SpinBox
            {
                id: sizeSpin
                objectName: "sizeSpin"
                from: settingsBox.k === "SHIFTER" ? 2 : 1
                to: 8
                editable: false      // keeps Backspace / Delete for deleting the part
                focusPolicy: Qt.NoFocus
                onValueModified: settingsBox.change("size", value)
            }
            Binding { target: sizeSpin; property: "value"; value: settingsBox.p.size || 1 }
        }

        // mux: data inputs and bits per input
        RowLayout
        {
            visible: settingsBox.k === "MUX"
            Text { text: "inputs"; color: "#c9d1d9"; Layout.preferredWidth: 50 }
            SpinBox
            {
                id: widthSpin
                objectName: "widthSpin"
                from: 2; to: 8
                editable: false
                focusPolicy: Qt.NoFocus
                onValueModified: settingsBox.change("width", value)
            }
            Binding { target: widthSpin; property: "value"; value: settingsBox.p.width || 2 }
        }
        RowLayout
        {
            visible: settingsBox.k === "MUX"
            Text { text: "bits"; color: "#c9d1d9"; Layout.preferredWidth: 50 }
            SpinBox
            {
                id: bitsSpin
                objectName: "bitsSpin"
                from: 1; to: 2
                editable: false
                focusPolicy: Qt.NoFocus
                onValueModified: settingsBox.change("bits", value)
            }
            Binding { target: bitsSpin; property: "value"; value: settingsBox.p.bits || 1 }
        }

        // shifter operation
        RowLayout
        {
            visible: settingsBox.k === "SHIFTER"
            Text { text: "op"; color: "#c9d1d9"; Layout.preferredWidth: 50 }
            ComboBox
            {
                id: opCombo
                objectName: "opCombo"
                model: sandbox.shiftOps
                focusPolicy: Qt.NoFocus
                onActivated: (i) => settingsBox.change("op", sandbox.shiftOps[i])
            }
            Binding { target: opCombo; property: "currentIndex"; value: Math.max(0, sandbox.shiftOps.indexOf(settingsBox.p.op)) }
        }

        // clock edge: register / flip-flops
        RowLayout
        {
            visible: settingsBox.k === "REGISTER" || settingsBox.isFF
            Text { text: "edge"; color: "#c9d1d9"; Layout.preferredWidth: 50 }
            ComboBox
            {
                id: edgeCombo
                objectName: "edgeCombo"
                model: ["rising", "falling"]
                focusPolicy: Qt.NoFocus
                onActivated: (i) => settingsBox.change("falling", i === 1)
            }
            Binding { target: edgeCombo; property: "currentIndex"; value: settingsBox.p.falling === true ? 1 : 0 }
        }

        // async SET / RESET pins: flip-flops
        CheckBox
        {
            id: srCheck
            objectName: "setResetCheck"
            visible: settingsBox.isFF
            text: "SET / RESET pins"
            focusPolicy: Qt.NoFocus
            palette.windowText: "#c9d1d9"
            onToggled: settingsBox.change("setReset", checked)
        }
        Binding { target: srCheck; property: "checked"; value: settingsBox.p.setReset === true }
    }
}
