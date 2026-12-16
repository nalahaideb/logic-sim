import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

/**
 * @file SettingsBox.qml
 * @brief Top-left box for the selected part's settings (bits, mux inputs, shifter op, clock edge and speed,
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
    anchors.leftMargin: 10
    anchors.topMargin: 50          // below the centered toolbar
    z: 6
    width: settingsCol.implicitWidth + 20
    height: settingsCol.implicitHeight + 16
    radius: 4
    color: Theme.plastic
    border.color: Theme.metalEdge

    PanelShadow { spread: 6 }
    MoldedPlastic { bevel: 4 }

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
            color: Theme.panelTextStrong
            style: Text.Raised
            styleColor: Theme.metalShine
            font.bold: true
            font.pixelSize: Theme.fontTitle
        }

        // editor: port name of an INPUT / OUTPUT (Enter or leaving the field applies it)
        RowLayout
        {
            visible: sandbox.editorMode && (settingsBox.k === "INPUT" || settingsBox.k === "OUTPUT")
            Text { text: "name"; color: Theme.panelText; Layout.preferredWidth: 50 }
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

        // width of an INPUT / OUTPUT (1-32) or a splitter / merger bus (2-32)
        RowLayout
        {
            visible: settingsBox.k === "INPUT" || settingsBox.k === "OUTPUT" || settingsBox.k === "SPLITTER" || settingsBox.k === "MERGER"
            Text { text: "width"; color: Theme.panelText; Layout.preferredWidth: 50 }
            SpinBox
            {
                id: busSpin
                objectName: "busBitsSpin"
                from: (settingsBox.k === "SPLITTER" || settingsBox.k === "MERGER") ? 2 : 1
                to: 32
                editable: false
                focusPolicy: Qt.NoFocus
                onValueModified: settingsBox.change("bits", value)
            }
            Binding { target: busSpin; property: "value"; value: settingsBox.p.bits || 1 }
            Text { text: "bits"; color: Theme.panelText }
        }

        // value of a bus INPUT, in decimal (a 1-bit INPUT toggles with a double-click)
        RowLayout
        {
            visible: settingsBox.k === "INPUT" && (settingsBox.p.bits || 1) > 1
            Text { text: "value"; color: Theme.panelText; Layout.preferredWidth: 50 }
            TextField
            {
                id: valueField
                objectName: "valueField"
                Layout.preferredWidth: 110
                validator: RegularExpressionValidator { regularExpression: /[0-9]{0,10}/ }
                // pinned when typing starts, like the port name field
                property var target: null
                onTextEdited: target = settingsBox.part
                onEditingFinished:
                {
                    if (target)
                        sandbox.setInputValue(target, Number(text))
                    target = null
                }
            }
            Binding { target: valueField; property: "text"; value: settingsBox.part ? String(settingsBox.part.value) : "" }
            Text
            {
                text: "max " + (Math.pow(2, settingsBox.p.bits || 1) - 1)
                color: Theme.panelTextMuted
                font.pixelSize: Theme.fontSmall
            }
        }

        // bits: adder / shifter / register
        RowLayout
        {
            visible: settingsBox.k === "ADDER" || settingsBox.k === "SHIFTER" || settingsBox.k === "REGISTER"
            Text { text: "bits"; color: Theme.panelText; Layout.preferredWidth: 50 }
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

        // clock: ticks between edges (as long HIGH as LOW)
        RowLayout
        {
            visible: settingsBox.k === "CLOCK"
            Text { text: "every"; color: Theme.panelText; Layout.preferredWidth: 50 }
            SpinBox
            {
                id: halfSpin
                objectName: "halfPeriodSpin"
                from: 1; to: 100
                editable: false
                focusPolicy: Qt.NoFocus
                onValueModified: settingsBox.change("halfPeriod", value)
            }
            Binding { target: halfSpin; property: "value"; value: settingsBox.p.halfPeriod || 10 }
            Text { text: "ticks"; color: Theme.panelText }
        }

        // mux: data inputs and bits per input
        RowLayout
        {
            visible: settingsBox.k === "MUX"
            Text { text: "inputs"; color: Theme.panelText; Layout.preferredWidth: 50 }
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
            Text { text: "bits"; color: Theme.panelText; Layout.preferredWidth: 50 }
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
            Text { text: "op"; color: Theme.panelText; Layout.preferredWidth: 50 }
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
            Text { text: "edge"; color: Theme.panelText; Layout.preferredWidth: 50 }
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
            palette.windowText: Theme.panelText
            onToggled: settingsBox.change("setReset", checked)
        }
        Binding { target: srCheck; property: "checked"; value: settingsBox.p.setReset === true }
    }
}
