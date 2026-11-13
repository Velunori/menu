//@ pragma OmarchyLoadPatch
import QtQuick
import Quickshell
import "velunori.menu" as M
import "host" as Host

ShellRoot {
    id: tests
    Host.AppLibrary { id: library }
    Host.PluginAppLibraryApi {
        id: appApi
        ownerPluginId: "velunori.menu"
        _sortedEntries: function(query) { return library.sortedEntries(query); }
        _entryName: function(entry) { return library.entryName(entry); }
        _entrySubtext: function(entry) { return library.entrySubtext(entry); }
        _iconSource: function(icon) { return library.iconSource(icon); }
        _refreshIcons: function() {}
    }
    Host.PluginShellApi { id: hostApi; pluginId: "velunori.menu"; appLibrary: appApi }
    M.Menu { id: menu; shell: hostApi }
    Host.PluginShellApi { id: legacyHost; pluginId: "velunori.menu.legacy" }
    M.Menu { id: legacyMenu; shell: legacyHost }
    Timer {
        interval: 1500; running: true
        onTriggered: {
            menu.open('{"menu":"root"}');
            legacyMenu.open('{"menu":"root"}');
            settle.start();
        }
    }
    Timer {
        id: settle; interval: 150
        onTriggered: {
            var nativeCount = library.sortedEntries("").length;
            var facadeCount = appApi.sortedEntries("").length;
            var rows = menu.childRows("apps");
            var hidden = rows.some(function(row) { return row.label === "Hidden Fixture"; });
            var found = rows.some(function(row) { return row.label === "Velunori Fixture App"; });
            console.log("NATIVE_APPS", nativeCount, "FACADE_APPS", facadeCount, "MENU_APPS", rows.length);
            var fallbackRows = legacyMenu.childRows("apps");
            var fallbackFound = fallbackRows.some(function(row) { return row.label === "Velunori Fixture App"; });
            var fallbackHidden = fallbackRows.some(function(row) { return row.label === "Hidden Fixture"; });
            console.log("FALLBACK_APPS", fallbackRows.length, "HOST_LIBRARY", !!legacyMenu.hostAppLibrary);
            console.log(fallbackFound && !fallbackHidden && !legacyMenu.hostAppLibrary && fallbackRows.length === rows.length ? "MENU_FALLBACK_APPS_PASSED" : "MENU_FALLBACK_APPS_FAILED");
            console.log(nativeCount > 0 && facadeCount === nativeCount && found && !hidden ? "MENU_NATIVE_APPS_PASSED" : "MENU_NATIVE_APPS_FAILED");
            Qt.quit();
        }
    }
}
