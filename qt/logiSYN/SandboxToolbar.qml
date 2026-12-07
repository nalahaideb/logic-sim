import QtQuick
import QtQuick.Controls

/**
 * @file SandboxToolbar.qml
 * @brief Top-right toolbar: simulation status, evaluation mode, next, custom circuit, undo;
 *        in the editor: circuit name, Done, Cancel, undo.
 */

Row
{
    /// The Sandbox window this belongs to (all state and functions live there).
    required property var sandbox

    id: toolbar
    objectName: "toolbar"
    // centred at the top: clear of the vertical scrollbar on the right
    anchors.top: parent.top
    anchors.topMargin: 10
    anchors.horizontalCenter: parent.horizontalCenter
    spacing: 8
    z: 5

    /// True while the help panel is open.
    readonly property bool helpOpen: helpPanel.opened

    /// Opens / closes the help panel ("?" button, F1).
    function toggleHelp()
    {
        if (helpPanel.opened)
            helpPanel.close()
        else
            helpPanel.open()
    }

    // simulation time / status of the last update
    Text
    {
        anchors.verticalCenter: parent.verticalCenter
        visible: sandbox.simStatus !== ""
        text: (sandbox.simTime !== "" ? "t = " + sandbox.simTime + "  " : "") + sandbox.simStatus
        color: sandbox.simStatus === "oscillation" ? Theme.textError : Theme.text
    }

    // help: every gesture and shortcut (HelpPanel.qml). The panel is parented to this button,
    // so clicking "?" while it is open toggles it rather than closing and reopening it.
    Rectangle
    {
        id: helpButton
        objectName: "helpButton"
        anchors.verticalCenter: parent.verticalCenter
        width: 26
        height: 26
        radius: 13
        color: helpPanel.opened ? Theme.accent : (helpMouse.containsMouse ? Theme.controlHover : Theme.control)
        Text { anchors.centerIn: parent; text: "?"; color: Theme.textStrong; font.bold: true; font.pixelSize: Theme.fontMark }
        MouseArea
        {
            id: helpMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: toolbar.toggleHelp()
        }

        HelpPanel
        {
            id: helpPanel
            sandbox: toolbar.sandbox
        }
    }

    // editor mode: circuit name, Done, Cancel (name is fixed when editing a saved circuit)
    TextField
    {
        id: nameField
        objectName: "nameField"
        visible: sandbox.editorMode
        width: 170
        height: 30
        placeholderText: "circuit name"
        text: sandbox.editName
        readOnly: sandbox.editName !== ""
        maximumLength: 32
        onTextChanged: sandbox.circuitName = text
        onAccepted: sandbox.finishEditor(text)
    }
    Repeater
    {
        model: sandbox.editorMode ? ["Done", "Cancel"] : []
        delegate: Rectangle
        {
            objectName: "tool_" + modelData
            readonly property bool ok: modelData !== "Done" || sandbox.editorHint === ""
            width: 70
            height: 30
            radius: 4
            color: modelData === "Done" ? (ok ? Theme.ok : Theme.control) : Theme.control
            opacity: ok ? 1.0 : 0.5
            Text { anchors.centerIn: parent; text: modelData; color: Theme.textStrong }
            MouseArea
            {
                anchors.fill: parent
                onClicked:
                {
                    if (modelData === "Done")
                        sandbox.finishEditor(sandbox.circuitName)
                    else
                        sandbox.requestCancel()
                }
            }
        }
    }

    Repeater
    {
        model: sandbox.editorMode ? ["undo"] : ["instant", "step", "next", "custom circuit", "undo"]

        delegate: Rectangle
        {
            objectName: "tool_" + modelData
            readonly property bool isMode: modelData === "instant" || modelData === "step"

            visible: modelData !== "next" || sandbox.evalMode === "step"
            width: modelData === "custom circuit" ? 110 : 70
            height: 30
            radius: 4
            color: (isMode && sandbox.evalMode === modelData) ? Theme.accent : Theme.control
            opacity: (modelData === "undo" && sandbox.undoDepth === 0) ? 0.4 : 1.0

            Text { anchors.centerIn: parent; text: modelData; color: Theme.textStrong }

            MouseArea
            {
                anchors.fill: parent
                onClicked: sandbox.toolbarClick(modelData)
            }
        }
    }
}
