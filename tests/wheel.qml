//@ pragma OmarchyLoadPatch
import QtQuick
import Quickshell
import Velunori.TestInput
import "velunori.menu" as M
ShellRoot {
    id: root
    property string failure: ""
    function check(value, message) { if (!value) failure += message + "; "; }
    function findItem(parent, name) {
        if (parent.objectName === name) return parent;
        for (var child of (parent.children || [])) { var found = findItem(child, name); if (found) return found; }
        return null;
    }
    function probe(name) {
        var list = null;
        for (var resource of menu.resources) {
            if (resource && resource.contentItem) { list = findItem(resource.contentItem, name); if (list) break; }
        }
        check(!!list && list.visible && list.contentHeight > list.height + 180, name + " overflows");
        if (!list) return;
        list.contentY = list.originY;
        check(wheel.send(list, 0, -120, false), name + " mouse wheel delivered");
        check(Math.abs(list.contentY - list.originY - 180) < 1, name + " wheel notch moves 180px");
        list.contentY = list.originY;
        check(wheel.send(list, -20, 0, true), name + " pixel touchpad delivered");
        check(Math.abs(list.contentY - list.originY - 60) < 1, name + " smooth pixels move 60px");
        list.contentY = list.originY;
        check(wheel.send(list, 0, -120, true), name + " touchpad-classified wheel delivered");
        check(Math.abs(list.contentY - list.originY - 180) < 1, name + " touchpad angle moves 180px");
        var end = list.originY + list.contentHeight - list.height;
        list.contentY = end;
        wheel.send(list, 0, -120, false);
        check(Math.abs(list.contentY - end) < 1, name + " clamps at bottom");
        list.contentY = list.originY;
        wheel.send(list, 0, 120, false);
        check(Math.abs(list.contentY - list.originY) < 1, name + " clamps at top");
    }
    QtObject {
        id: host
        property QtObject appLibrary: QtObject {
            signal appsChanged()
            function sortedEntries(query) {
                var entries = [];
                for (var i = 0; i < 80; i++) entries.push({entry: {id: "fixture-" + i, name: "Application " + String(i).padStart(2, "0"), icon: ""}});
                return entries;
            }
            function entryName(entry) { return entry.name; }
            function entrySubtext(entry) { return "Test application"; }
            function iconSource(icon) { return ""; }
            function refreshIcons() {}
        }
        property var barConfig: ({velunori: {accent: "lavender", motion: false}})
    }
    WheelInput { id: wheel }
    M.Menu { id: menu; shell: host }
    Timer { interval: 1500; running: true; onTriggered: { menu.open('{"menu":"root"}'); sideProbe.start(); } }
    Timer {
        id: sideProbe; interval: 150
        onTriggered: {
            probe("menuSideList");
            menu.open('{"menu":"apps"}');
            mainProbe.start();
        }
    }
    Timer {
        id: mainProbe; interval: 150
        onTriggered: {
            probe("menuMainList");
            console.log(failure ? "MENU_WHEEL_TEST_FAILED: " + failure : "MENU_WHEEL_TEST_PASSED");
            Qt.quit();
        }
    }
}
