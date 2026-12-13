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
    // centered at the top: clear of the vertical scrollbar on the right
    anchors.top: parent.top
    anchors.topMargin: 10
    anchors.horizontalCenter: parent.horizontalCenter
    spacing: 8
    z: 5

    // simulation time / status of the last update
    Text
    {
        anchors.verticalCenter: parent.verticalCenter
        objectName: "statusText"
        // not while building (the live preview): only for a submitted simulation
        visible: sandbox.simStatus !== "" && sandbox.simStatus !== "preview"
        text: (sandbox.simTime !== "" ? "t = " + sandbox.simTime + "  " : "") + sandbox.simStatus
        color: sandbox.simStatus === "oscillation" ? Theme.boardError : Theme.boardText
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
        delegate: KeyButton
        {
            objectName: "tool_" + modelData
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            text: modelData
            dimmed: modelData === "Done" && sandbox.editorHint !== ""   // not a valid circuit yet
            onClicked:
            {
                if (modelData === "Done")
                    sandbox.finishEditor(sandbox.circuitName)
                else
                    sandbox.requestCancel()
            }
        }
    }

    Repeater
    {
        model: sandbox.editorMode ? ["undo"] : ["instant", "step", "next", "custom circuit", "undo"]

        delegate: KeyButton
        {
            objectName: "tool_" + modelData
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            visible: modelData !== "next" || sandbox.evalMode === "step"
            text: modelData
            // the active mode stays down, like a latching key
            latched: (modelData === "instant" || modelData === "step") && sandbox.evalMode === modelData
            dimmed: modelData === "undo" && sandbox.undoDepth === 0
            onClicked: sandbox.toolbarClick(modelData)
        }
    }
}
