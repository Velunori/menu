//@ pragma OmarchyLoadPatch
import QtQuick
import qs.Commons
import Quickshell
import "velunori.menu" as M

ShellRoot {
    id: testRoot
    property string failure: ""
    function check(value, message) { if (!value) failure += message + "; "; }
    function findMark(item) {
        if (item.objectName === "velunoriBrandMark") return item;
        for (var child of (item.children || [])) { var found = findMark(child); if (found) return found; }
        return null;
    }
    QtObject {
        id: fakeShell
        // Shaped like the application facade Omarchy hands to menu plugins.
        property var appLibrary: null
        property QtObject availableAppLibrary: QtObject {
            signal appsChanged()
            property var launched: []
            property var entries: [{entry: {id: "code.desktop", icon: "code", keywords: ["editor"]}}, {entry: {id: "firefox.desktop", icon: "firefox"}}]
            function sortedEntries(query) { return entries; }
            function entryName(entry) { return entry.id === "code.desktop" ? "Visual Studio Code" : "Firefox"; }
            function entrySubtext(entry) { return entry.id === "code.desktop" ? "Code Editing" : "Web Browser"; }
            function iconSource(icon) { return ""; }
            function refreshIcons() {}
            function launch(id, name) { launched = launched.concat([id]); }
            function remove(id, name) {}
        }
        property var barConfig: ({velunori: {accent: "lavender", motion: true}})
    }
    QtObject {
        id: fakeBar
        property bool vertical: false
        property bool foregroundAnimationEnabled: false
        property int barSize: 40
        property string fontFamily: "sans-serif"
        property color barForeground: "#eeedf3"
        property color urgent: "#c4aff1"
        property var velunori: ({apiVersion:1,accentName:"lavender"})
        property string lastCommand: ""
        function run(command) { lastCommand = command; }
        function hideTooltip(owner) {}
    }
    M.Widget { id: launcher; bar: fakeBar }
    M.Menu { id: menu; shell: fakeShell }
    Timer {
        // Menu definitions and their guards load asynchronously.
        interval: 1500; running: true
        onTriggered: {
            check(launcher.implicitWidth > 0 && launcher.implicitHeight === 40, "menu launcher occupies a visible bar slot");
            var mark = findMark(launcher);
            check(mark && mark.status === Image.Ready && mark.width === Style.bar.iconSize, "launcher renders the vector Velunori mark");
            fakeBar.velunori = {apiVersion:1,accentName:"mint"};
            check(mark && mark.ink.toString() === "#a0ddbf", "launcher follows the Velunori accent");
            launcher.activate(Qt.LeftButton);
            check(fakeBar.lastCommand.indexOf("toggle omarchy.menu") >= 0, "left click opens the replacement menu through the existing route");
            launcher.activate(Qt.RightButton);
            check(fakeBar.lastCommand === "xdg-terminal-exec", "right click retains terminal shortcut");
            check(menu.identity() === "velunori.menu", "installer identity");
            check(menu.rowsLoaded, "default menu definitions load");
            check(menu.items.apps.kind === "menu" && menu.items.apps.action === "", "Apps stays internal despite upstream dock action");
            menu.openRoute("apps");
            check(menu.opened && menu.activeMenu === "apps", "direct Apps route opens the internal list");
            menu.disabledResults = {fixture: true};
            check(menu.displayRow({id:"fixture", kind:"action", label:"Installed", disabled:"true", action:"do-not-run", parent:"root", aliases:[]}, "", 0, "").disabled, "disabled state reaches displayed rows");
            menu.disabledResults = ({});
            menu.open('{"menu":"root"}');
            check(menu.opened && menu.twoPane && menu.mainOnLeft && menu.rowCount > 3, "root opens with the cursor in the left pane");
            menu.loadProviderForMenu("apps");
            check(!menu.hostAppLibrary && !!menu.appLibrary, "a host without the capability gets a local application library");
            fakeShell.appLibrary = fakeShell.availableAppLibrary;
            if (Quickshell.env("VELUNORI_PREVIEW_PATH")) preview.start();
            else steps.start();
        }
    }
    // VELUNORI_PREVIEW_PATH=<file.png> [VELUNORI_PREVIEW_STATE=root|submenu|search|prompt]
    // renders one state to an image instead of running the checks.
    Timer {
        id: preview
        interval: 400
        onTriggered: {
            var state = Quickshell.env("VELUNORI_PREVIEW_STATE") || "root";
            menu.select(3);
            if (state === "submenu" || state === "search") menu.activateIndex(menu.selectedIndex);
            if (state === "search") menu.setFilter("the");
            if (state === "prompt") menu.open(JSON.stringify({mode: "select", prompt: "Pick a profile", options: ["Balanced", "Performance", "Power saver"]}));
            grab.start();
        }
    }
    Timer {
        id: grab
        interval: 400
        onTriggered: {
            for (var i = 0; i < menu.resources.length; i++) {
                var candidate = menu.resources[i];
                if (!candidate || !candidate.contentItem) continue;
                // The window's own content item cannot be grabbed; take the card.
                var card = null, items = candidate.contentItem.children;
                for (var j = 0; j < items.length; j++) if (items[j].borderSpec !== undefined) card = items[j];
                if (!card) break;
                card.grabToImage(function(result) {
                    console.log(result.saveToFile(Quickshell.env("VELUNORI_PREVIEW_PATH")) ? "MENU_PREVIEW_SAVED" : "MENU_PREVIEW_FAILED");
                    Qt.quit();
                });
                return;
            }
            console.log("MENU_PREVIEW_FAILED no window"); Qt.quit();
        }
    }
    Timer {
        id: settle
        interval: 500
        onTriggered: {
            check(menu.slideOffset === 0 && menu.slideOpacity === 1 && menu.openProgress === 1 && menu.previewOpacity === 1, "animations come to rest at the final state");
            menu.cancel();
            console.log(failure === "" ? "MENU_TEST_PASSED" : "MENU_TEST_FAILED " + failure);
            Qt.quit();
        }
    }
    Timer {
        id: steps
        interval: 200
        onTriggered: {
            check(menu.previewTitle === "Apps" && menu.sideCount === 2, "Apps previews the installed applications");
            menu.setFilter("Visual Studio");
            check(menu.rowCount === 1, "an application is found by name from the top level");
            menu.activateIndex(0);
            check(fakeShell.appLibrary.launched.length === 1 && fakeShell.appLibrary.launched[0] === "code.desktop" && !menu.opened, "Enter launches the found application");
            // Reopening must recover even if an app-change signal was missed.
            var originalEntries = fakeShell.availableAppLibrary.entries;
            fakeShell.availableAppLibrary.entries = originalEntries.concat([{entry: {id: "new.desktop", icon: "new"}}]);
            menu.open('{"menu":"root"}');
            check(menu.childRows("apps").length === 3, "reopening refreshes the app list without a signal");
            fakeShell.availableAppLibrary.entries = originalEntries;
            fakeShell.availableAppLibrary.appsChanged();
            var rootRows = menu.rowCount, firstPreview = menu.previewTitle;
            menu.select(1);
            Qt.callLater(function() {
                check(menu.childRows("apps").length === 2, "application-change signals refresh additions and removals");
                check(menu.previewTitle !== firstPreview && menu.sideCount > 0, "preview follows the cursor and lists what is inside");
                var entered = menu.previewTitle;
                menu.activateIndex(menu.selectedIndex);
                check(menu.activeMenu !== "root" && !menu.mainOnLeft && menu.canGoBack, "opening a category moves the cursor to the right pane");
                check(menu.slideOffset > 0 && menu.slideOpacity < 1, "entering slides the panes in from the right");
                Qt.callLater(function() {
                    check(menu.sideCount === menu.childRows("root").length && menu.sideTrailId === menu.activeMenu, "left pane keeps the level above with the open entry marked");
                    menu.goBack();
                    check(menu.slideOffset < 0, "going back slides the panes in from the left");
                    check(menu.activeMenu === "root" && menu.selectedIndex === 1, "back returns to the entry that was left");
                    menu.setFilter("the");
                    check(!menu.mainOnLeft && menu.rightHeading === "Results", "search results use the right pane");
                    menu.setFilter("");
                    menu.open(JSON.stringify({mode: "select", prompt: "Pick", options: ["One", "Two"]}));
                    check(!menu.twoPane && menu.rowCount === 2 && !menu.canGoBack, "prompts stay a single list");
                    Qt.callLater(function() {
                        check(menu.sideCount === 0, "prompts have no side pane");
                        settle.start();
                    });
                });
            });
        }
    }
}
