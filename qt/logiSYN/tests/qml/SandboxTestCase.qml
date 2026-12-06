import QtQuick
import QtTest
import logic_sim

/**
 * @file SandboxTestCase.qml
 * @brief Base for the Sandbox tests: every test function gets a fresh Sandbox window (@c sb), laid out
 *        and ready. The C++ side is not connected here: tst_integration covers that.
 */
TestCase {
    id: tc
    property var sb: null

    Component {
        id: sandboxComponent
        Sandbox { width: 1000; height: 720 }
    }

    /**
     * @brief A new Sandbox window, laid out and ready; destroyed after the test.
     * @param props Initial properties, e.g. <tt>{ editorMode: true, editName: "" }</tt> for an editor.
     */
    function makeSandbox(props) {
        var w = createTemporaryObject(sandboxComponent, null, props || {})
        verify(w !== null, "Sandbox created")
        tryVerify(function() { return w.viewportItem.width > 100 }, 5000, "Sandbox laid out")
        // nested layouts (palette grid, toolbar row) size their children on the next frames
        tryVerify(function() { var t = findChild(w.contentItem, "tile_AND"); return t !== null && t.width > 0 }, 5000,
                  "palette laid out")
        return w
    }

    function init() {
        sb = makeSandbox()
    }
}
