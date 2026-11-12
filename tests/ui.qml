//@ pragma OmarchyLoadPatch
import QtQuick
import Quickshell
import "velunori.menu" as M

ShellRoot {
    id: testRoot
    property string failure: ""
    function check(value, message) { if (!value) failure += message + "; "; }
    QtObject {
        id: fakeShell
        property var appLibrary: null
        property var barConfig: ({velunori: {accent: "lavender", motion: true}})
    }
    M.Menu { id: menu; shell: fakeShell }
    Timer {
        // Menu definitions and their guards load asynchronously.
        interval: 1500; running: true
        onTriggered: {
            check(menu.identity() === "velunori.menu", "installer identity");
            check(menu.rowsLoaded, "default menu definitions load");
            menu.open('{"menu":"root"}');
            check(menu.opened && menu.twoPane && menu.mainOnLeft && menu.rowCount > 3, "root opens with the cursor in the left pane");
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
            // The first entry is Apps, which is empty without an application library.
            check(menu.previewTitle !== "", "highlighted entry is named on the right");
            var rootRows = menu.rowCount, firstPreview = menu.previewTitle;
            menu.select(1);
            Qt.callLater(function() {
                check(menu.previewTitle !== firstPreview && menu.sideCount > 0, "preview follows the cursor and lists what is inside");
                var entered = menu.previewTitle;
                menu.activateIndex(menu.selectedIndex);
                check(menu.activeMenu !== "root" && !menu.mainOnLeft && menu.canGoBack, "opening a category moves the cursor to the right pane");
                check(menu.slideOffset > 0 && menu.slideOpacity < 1, "entering slides the panes in from the right");
                Qt.callLater(function() {
                    check(menu.sideCount === rootRows && menu.sideTrailId === menu.activeMenu, "left pane keeps the level above with the open entry marked");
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
