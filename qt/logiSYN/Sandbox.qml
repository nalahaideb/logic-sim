import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: root
    width: 420
    height: 260
    title: qsTr("sandbox")

    signal submitted(string text)

    ColumnLayout
    {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        Label
        {
            text: qsTr("Hello from QML!")
            font.pixelSize: 20
        }

        TextField
        {
            id: input
            Layout.fillWidth: true
            placeholderText: qsTr("Type something...")
        }

        Button
        {
            text: qsTr("Send to C++")
            onClicked: root.submitted(input.text)
        }

        Item { Layout.fillHeight: true }
    }
}
