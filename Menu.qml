// Adapted from the Omarchy menu plugin (4.0.6-1), MIT; see THIRD_PARTY_NOTICES.md.
// Menu data uses Omarchy helpers with Apps kept inside Velunori; Velunori
// owns the two-pane presentation and the navigation built on top of it.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "MenuModel.js" as MenuModel
import "../lib/kit" as V

Item {
  id: root

  // Injected by omarchy-shell when this plugin is summoned.
  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property var shell: null
  property var manifest: null

  // Plugin lifecycle hooks. The host calls open(payloadJson) after
  // `omarchy-shell shell summon omarchy.menu ...` and close() when hidden.
  property string pendingInitialMenu: "root"

  function open(payloadJson) {
    var payload = ({})
    try { payload = JSON.parse(payloadJson || "{}") } catch (e) { payload = ({}) }

    if (payload.fontFamily) root.fontFamily = payload.fontFamily

    if (payload.mode === "select" || payload.mode === "input") {
      root.openDmenu(payload)
    } else {
      root.openRoute(payload.initialMenu || payload.menu || "root")
    }
  }

  function close() {
    root.cancel()
  }

  function scrollByWheel(list, event) {
    // Match Control Center: smooth Wayland wheels may arrive as touchpads.
    var delta = event.pixelDelta.y ? event.pixelDelta.y * 3 : event.angleDelta.y / 120 * 180
    if (!delta) { event.accepted = false; return }
    list.cancelFlick()
    var minimum = list.originY
    var maximum = minimum + Math.max(0, list.contentHeight - list.height)
    list.contentY = Math.max(minimum, Math.min(maximum, list.contentY - delta))
    event.accepted = true
  }

  function refresh() {
    defaultMenuFile.reload()
    userMenuFile.reload()
    return "ok"
  }

  function ping() { return "ok" }
  // Lets installers tell this plugin from the built-in menu behind the shared omarchy.menu route.
  function identity() { return "velunori.menu" }

  // Counts only: expose the host boundary without logging installed app names.
  function appStatus() {
    var rows = [], error = ""
    try { rows = root.appLibrary ? root.appLibrary.sortedEntries("") : [] } catch (e) { error = String(e) }
    var apps = root.item("apps")
    return JSON.stringify({version: "0.1.4", hostLibraryAvailable: !!root.hostAppLibrary, librarySource: root.hostAppLibrary ? "host" : localApps.item ? "local" : "pending", shellAvailable: !!root.shell,
      libraryAvailable: !!root.appLibrary, nativeEntries: (DesktopEntries.applications.values || []).length,
      libraryEntries: rows.length, entriesWithIds: rows.filter(function(row) { return row.entry && row.entry.id }).length,
      menuEntries: root.childRows("apps").length, provider: apps ? apps.provider : "missing",
      providerLoaded: root.providersLoaded["apps"] === true, error: error})
  }


  V.Theme {
    id: theme
    readonly property var settings: root.shell && root.shell.barConfig && root.shell.barConfig.velunori ? root.shell.barConfig.velunori : ({})
    bar: ({velunori: {apiVersion: 1, accentName: settings.accent || "lavender", motion: settings.motion !== false}})
  }

  property string fontFamily: theme.fontFamily
  // Menu glyphs are Nerd Font code points, so icons keep Omarchy's menu font.
  readonly property string iconFontFamily: Style.font.menuFamily
  // JSONC menu definitions. The shell parses both at startup and merges
  // the user file on top of the defaults, so the keybind → IPC → visible
  // path doesn't have to shell out to bash + jq on every open.
  property string defaultMenuPath: omarchyPath + "/default/omarchy/omarchy-menu.jsonc"
  property string userMenuPath: Quickshell.env("HOME") + "/.config/omarchy/extensions/omarchy-menu.jsonc"
  property var defaultMenuItems: []
  property var userMenuItems: []
  property bool opened: false
  property string mode: "menu"
  readonly property bool dmenuActive: mode === "select" || mode === "input"
  property string dmenuPrompt: ""
  property var dmenuOptions: []
  property string selectionFile: ""
  property string doneFile: ""
  property int dmenuWidth: 300
  property int dmenuMaxHeight: 0
  property bool requestActive: false
  property bool rowsLoaded: false
  property string activeMenu: "root"
  property string filterText: ""
  property int selectedIndex: 0
  property bool cursorActive: false
  property int requestSerial: 0
  property int applySerial: 0
  property var items: ({})
  property var itemOrder: []
  property var navStack: []
  property var providersLoaded: ({})
  property var providerQueue: []
  property int providerRevision: 0

  // Shared application engine (entries, hidden filters, icons, launch,
  // removal), owned by the shell and also used by the standalone launcher.
  readonly property var hostAppLibrary: root.shell ? root.shell.appLibrary : null
  readonly property var appLibrary: hostAppLibrary || localApps.item
  Loader {
    id: localApps
    property bool initialized: false
    active: initialized && !root.hostAppLibrary
    Component.onCompleted: Qt.callLater(function() { localApps.initialized = true })
    sourceComponent: AppLibrary { omarchyPath: root.omarchyPath }
  }
  onAppLibraryChanged: Qt.callLater(root.refreshAppRows)
  property bool deleteConfirmOpen: false
  property var deleteTarget: null
  onOpenedChanged: { if (!opened) { deleteConfirmOpen = false; deleteTarget = null } root.scheduleSide() }
  onSelectedIndexChanged: root.scheduleSide()
  onCursorActiveChanged: root.scheduleSide()
  property color background: theme.background
  property color foreground: theme.text
  property color muted: theme.muted
  property color border: theme.border
  property var borderSpec: Border.flat(border, 1)
  property color scrim: Commons.Color.menu.scrim
  property color paneColor: theme.surface
  property color hoverColor: "#37363f"
  property color selectedBackground: theme.accent
  property color selectedText: theme.background
  property var selectedBorderSpec: Border.none()
  readonly property real rowReservedBorderLeft: Border.left(selectedBorderSpec)
  readonly property real rowReservedBorderRight: Border.right(selectedBorderSpec)
  readonly property int cornerRadius: theme.radius
  readonly property int rowRadius: Style.space(10)
  readonly property int searchHeight: Style.space(52)
  readonly property bool footerVisible: cardWidth >= Style.space(280)
  readonly property int footerHeight: footerVisible ? Style.space(44) : 0
  readonly property int listPadding: Style.space(10)
  readonly property int headingHeight: Style.space(26)
  readonly property int leftPaneWidth: Style.space(210)
  // The menu is two panes: at the root the cursor moves on the left and the
  // right previews the highlighted entry; deeper (or while searching) the
  // cursor moves on the right and the left keeps the level above in view.
  // Prompts opened by other commands stay a single list.
  readonly property bool twoPane: !dmenuActive
  readonly property bool mainOnLeft: twoPane && activeMenu === "root" && filterText.trim() === ""
  readonly property bool canGoBack: twoPane && activeMenu !== "root"
  readonly property string activeTitle: {
    var entry = root.item(root.activeMenu)
    return root.activeMenu !== "root" && entry ? (entry.title || entry.label) : "Menu"
  }
  property string previewTitle: ""
  property string previewHint: ""
  property string sideTrailId: ""
  // Motion follows the Velunori Appearance setting. Every value rests at its
  // final state, so the menu is complete even if an animation never runs.
  readonly property bool motion: theme.motion
  property real openProgress: 1
  property real slideOffset: 0
  property real slideOpacity: 1
  property real previewOpacity: 1
  property int nextSlide: 1
  property string lastPreviewId: ""
  readonly property string rightHeading: mainOnLeft ? previewTitle : (filterText.trim() ? "Results" : activeTitle)
  readonly property var keyHints: dmenuActive
    ? (mode === "input" ? [["↵", "confirm"], ["Esc", "cancel"]] : [["↑↓", "move"], ["↵", "select"], ["Esc", "cancel"]])
    : (canGoBack ? [["↑↓", "move"], ["→", "open"], ["↵", "select"], ["←", "back"], ["Esc", "close"]]
                 : [["↑↓", "move"], ["→", "open"], ["↵", "select"], ["Esc", "close"]])
  readonly property int chromeHeight: searchHeight + footerHeight + 2
  readonly property int menuBodyHeight: Math.max(Style.space(160), Math.min(Style.space(398), panel.height - Style.gapsOut * 2 - chromeHeight))
  readonly property int bodyHeight: dmenuActive ? (mode === "input" ? 0 : visibleRowsHeight + listPadding * 2) : menuBodyHeight
  property int baseRowHeight: Style.space(36)
  property int detailRowHeight: Style.space(50)
  // How much of the first hidden row stays visible at the fold — enough to
  // read as a cut-off row rather than a bottom border.
  property int rowPeek: Math.round(baseRowHeight * 0.55)
  property int rowSpacing: Style.space(2)
  property int dividerHeight: Style.space(17)
  property bool searchDivider: false
  property int layoutSerial: 0
  property int cardWidth: Math.min(root.dmenuActive ? Style.space(root.dmenuWidth) : Style.space(640), panel.width - Style.gapsOut * 2)
  property int visibleRowsHeight: root.dmenuActive ? dmenuRowListHeight(layoutSerial, displayModel.count, filterText) : menuBodyHeight - listPadding * 2
  property int cardHeight: Math.min(chromeHeight + bodyHeight, panel.height - Style.gapsOut * 2)

  function finishRequest(selection) {
    if (!root.requestActive || !root.doneFile) {
      root.opened = false
      return
    }

    var activeSelectionFile = root.selectionFile
    var activeDoneFile = root.doneFile
    root.requestActive = false
    root.selectionFile = ""
    root.doneFile = ""

    if (selection === null || selection === undefined) {
      resultProc.command = ["bash", "-c", ": > " + Util.shellQuote(activeDoneFile)]
    } else {
      resultProc.command = ["bash", "-c", "printf '%s\\n' " + Util.shellQuote(selection) + " > " + Util.shellQuote(activeSelectionFile) + "; : > " + Util.shellQuote(activeDoneFile)]
    }
    resultProc.running = true
  }

  function runAction(action) {
    var command = String(action || "")
    if (!command) return

    Util.execDetached(command)
  }

  // Menu rows only surface their detail while a search is narrowing them;
  // dmenu rows carry caller-supplied subtext that must always be visible.
  function rowHeightForDetail(detail) {
    return (root.filterText || root.dmenuActive) && detail ? root.detailRowHeight : root.baseRowHeight
  }

  // Height the card can devote to rows before running off the screen — or
  // past the frozen top edge once a search has pinned the card in place.
  // Uses panel.cardTop rather than effectiveCardTop: the centered top is
  // derived from the card height, which this value feeds.
  function availableRowsHeight() {
    var top = panel.cardTop >= 0 ? panel.cardTop : Style.gapsOut
    var available = panel.height - top - Style.gapsOut - root.chromeHeight - root.listPadding * 2
    // The starting menu sets the ceiling along with the offset: drilling into
    // a longer submenu scrolls behind the fold instead of growing the card.
    if (panel.maxRowsHeight >= 0) available = Math.min(available, panel.maxRowsHeight)
    // A card that swallows the whole screen reads as a page, not a menu.
    return Math.min(available, Math.round(panel.height * 0.7))
  }

  // When every row fits, the list gets its full height. When they don't,
  // the card must end mid-row: a clipped row is what tells the eye there is
  // more below the fold, so never come out even on a row boundary.
  function foldedListHeight(totals, available) {
    var count = totals.length
    if (count === 0) return root.baseRowHeight
    if (totals[count - 1] <= available) return totals[count - 1]

    var peek = root.rowPeek
    var full = 0
    while (full < count && totals[full] <= available) full++
    while (full > 1 && totals[full - 1] + root.rowSpacing + peek > available) full--
    if (full < 1) return Math.max(available, root.baseRowHeight)

    return totals[full - 1] + root.rowSpacing + peek
  }

  function dmenuRowListHeight(_serial, _count, _filter) {
    if (root.mode === "input") return 0
    if (displayModel.count === 0) return root.baseRowHeight

    var available = availableRowsHeight()
    if (root.dmenuMaxHeight > 0) available = Math.min(available, Style.space(root.dmenuMaxHeight))

    var totals = []
    var total = 0
    for (var i = 0; i < displayModel.count; i++) {
      if (i > 0) total += root.rowSpacing
      total += root.rowHeightForDetail(displayModel.get(i).detail)
      totals.push(total)
    }

    return foldedListHeight(totals, available)
  }

  function item(id) {
    return root.items[id] || null
  }

  // ------------------------------------------------------------------
  // JSONC → normalized item array. Mirrors the bash bin's jq pipeline so
  // the on-disk authoring format stays untouched.
  // ------------------------------------------------------------------

  function stripJsonc(raw) {
    return MenuModel.stripJsonc(raw)
  }

  function normalizeAliases(value) {
    return MenuModel.normalizeAliases(value)
  }

  function normalizeItem(id, raw) {
    return MenuModel.normalizeItem(id, raw)
  }

  function parseMenuJsonc(raw) {
    return MenuModel.parseMenuJsonc(raw)
  }

  // Merge defaults + user extension. Later entries override earlier ones
  // on a per-key basis (so the user can tweak label/icon/action without
  // re-declaring the whole row).
  function rebuildItemsFromSources() {
    var mergedMenu = MenuModel.mergeMenuSources(root.defaultMenuItems, root.userMenuItems)
    root.providerRevision += 1
    root.providersLoaded = ({})
    root.providerQueue = []
    // Apps remains inside Velunori even when Omarchy supplies a dock action.
    for (var id in mergedMenu.items) {
      if (mergedMenu.items[id].provider === "apps") {
        mergedMenu.items[id].kind = "menu"
        mergedMenu.items[id].action = ""
      }
    }
    root.items = mergedMenu.items
    root.itemOrder = mergedMenu.itemOrder
    root.rowsLoaded = true
    root.evaluateGuards()
    if (root.opened) {
      root.rebuildDisplay()
      if (!root.dmenuActive) {
        if (root.filterText.trim()) root.loadProvidersForSearch()
        else root.loadProviderForMenu(root.activeMenu)
      }
    }
  }

  // Each known provider is a tiny bash one-liner that enumerates a list and
  // emits one tab-delimited row per item: `label\tvalue\tcurrent`. The shell
  // turns those into menu items children of `menuId`. A `volatile` provider
  // re-runs every time its submenu is entered, so a font installed since the
  // shell started shows up without restarting it.
  readonly property var providers: ({
    "fonts": {
      script: "current=$(omarchy-font-current 2>/dev/null); omarchy-font-list 2>/dev/null | while read -r f; do [[ -z $f ]] && continue; printf '%s\\t%s\\t%s\\n' \"$f\" \"$f\" \"$current\"; done",
      icon: "",
      volatile: true,
      actionFor: function(value) { return "omarchy-font-set " + Util.shellQuote(value) }
    },
    "power-profiles": {
      script: "current=$(powerprofilesctl get 2>/dev/null); omarchy-powerprofiles-list 2>/dev/null | while read -r p; do [[ -z $p ]] && continue; printf '%s\\t%s\\t%s\\n' \"$p\" \"$p\" \"$current\"; done",
      icon: "\udb81\udc0b",
      actionFor: function(value) { return "omarchy-powerprofiles-set autodetect " + Util.shellQuote(value) }
    }
  })

  function slugify(value) {
    return MenuModel.slugify(value)
  }

  // The apps provider is QML-native: rows come from the shared AppLibrary
  // (DesktopEntries) instead of a bash enumeration, so they carry image
  // icons, launch feedback, and uninstall support like the launcher.
  function refreshAppRows() {
    var entry = root.rowsLoaded ? root.item("apps") : null
    if (!entry || entry.provider !== "apps" || !root.appLibrary) return
    root.providersLoaded["apps"] = true
    root.mergeAppRows()
  }

  function mergeAppRows() {
    if (!root.appLibrary) return

    var rows = root.appLibrary.sortedEntries("")
    var appRows = []
    for (var j = 0; j < rows.length; j++) {
      var entry = rows[j].entry
      var appId = String(entry.id || "")
      if (!appId) continue
      var subtext = root.appLibrary.entrySubtext(entry)
      var aliases = subtext ? [subtext] : []
      try {
        if (entry.keywords && typeof entry.keywords.join === "function") aliases = aliases.concat(entry.keywords)
      } catch (e) { }
      appRows.push({
        id: "apps." + appId,
        parent: "apps",
        kind: "app",
        icon: "",
        appIcon: String(entry.icon || ""),
        appId: appId,
        label: root.appLibrary.entryName(entry),
        title: "",
        target: "",
        description: subtext,
        action: "",
        provider: "",
        aliases: aliases,
        when: "",
        checked: "",
        order: 0
      })
    }

    var merged = MenuModel.mergeAppRows(root.items, root.itemOrder, appRows)
    root.items = merged.items
    root.itemOrder = merged.itemOrder
    if (root.opened) root.rebuildDisplay()
  }

  function startProviderForMenu(id) {
    var entry = root.item(id)
    if (!entry || !entry.provider || root.providersLoaded[id]) return
    if (entry.provider === "apps") {
      // The host may inject its application capability after menu creation.
      // Leave this provider pending until that capability is available.
      if (!root.appLibrary) return
      root.providersLoaded[id] = true
      root.mergeAppRows()
      return
    }
    var spec = root.providers[entry.provider]
    if (!spec) return

    root.providersLoaded[id] = true
    providerProc.menuId = id
    providerProc.providerKey = entry.provider
    providerProc.revision = root.providerRevision
    providerProc.collected = ""
    providerProc.command = ["bash", "-lc", spec.script]
    providerProc.running = true
  }

  function mergeProviderRows(rows, menuId, providerKey) {
    var spec = root.providers[providerKey]
    if (!spec) return
    var lines = String(rows || "").split("\n")
    var providerRows = []
    var takenIds = ({})
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i].trim()
      if (!line) continue
      var parts = line.split("\t")
      var label = parts[0] || ""
      var value = parts[1] || parts[0] || ""
      var current = parts[2] || ""
      if (!label) continue
      // Distinct values can slugify alike — Fira Code and Fira-Code both give
      // fira-code — and a repeated id is dropped, which would silently lose a
      // row from the list. Nudge it until it is the row's own.
      var rowId = menuId + "." + root.slugify(value)
      while (takenIds[rowId]) rowId += "-"
      takenIds[rowId] = true

      providerRows.push({
        id: rowId,
        parent: menuId,
        kind: "action",
        icon: (value === current) ? "✓" : (spec.icon || ""),
        label: label,
        title: "",
        target: "",
        description: "",
        action: spec.actionFor(value),
        provider: "",
        aliases: [],
        when: "",
        checked: "",
        order: 0
      })
    }
    var merged = MenuModel.swapProviderRows(root.items, root.itemOrder, menuId, providerRows)
    root.items = merged.items
    root.itemOrder = merged.itemOrder
    if (root.opened) root.rebuildDisplay()
  }

  function startNextProvider() {
    if (providerProc.running) return

    while (root.providerQueue.length > 0) {
      var id = root.providerQueue.shift()
      var entry = root.item(id)
      if (!entry || !entry.provider || root.providersLoaded[id]) continue

      root.startProviderForMenu(id)
      return
    }
  }

  // Entering a submenu is the one moment a volatile list is worth paying for
  // again: it may have been reshaped by the last pick from it. Search doesn't
  // invalidate, or every keystroke would restart the same enumeration.
  function invalidateVolatileProvider(id) {
    var entry = root.item(id)
    var spec = entry && entry.provider ? root.providers[entry.provider] : null
    if (spec && spec.volatile) root.providersLoaded[id] = false
  }

  function loadProviderForMenu(id) {
    var entry = root.item(id)
    if (!entry || !entry.provider || root.providersLoaded[id]) return

    // Native providers don't touch providerProc, so they never need to queue.
    if (entry.provider === "apps") {
      root.startProviderForMenu(id)
      return
    }

    if (providerProc.running) {
      if (root.providerQueue.indexOf(id) < 0) root.providerQueue = root.providerQueue.concat([id])
      return
    }

    root.startProviderForMenu(id)
  }

  function loadProvidersForSearch() {
    var active = root.item(root.activeMenu) ? root.activeMenu : "root"

    for (var i = 0; i < root.itemOrder.length; i++) {
      var entry = root.item(root.itemOrder[i])
      if (!entry || !entry.provider || root.providersLoaded[entry.id]) continue
      if (active !== "root" && entry.id !== active && !root.isDescendantOf(entry.id, active)) continue

      root.loadProviderForMenu(entry.id)
    }
  }

  function depthFor(id) {
    return MenuModel.depthFor(root.items, id)
  }

  function pathFor(id) {
    return MenuModel.pathFor(root.items, id)
  }

  function parentPathFor(id) {
    return MenuModel.parentPathFor(root.items, id)
  }

  function isDescendantOf(id, ancestorId) {
    return MenuModel.isDescendantOf(root.items, id, ancestorId)
  }

  function childCount(id) {
    return MenuModel.childCount(root.items, root.itemOrder, id)
  }

  // Guarded items are hidden when their `when:` evaluates false. Static
  // submenus are also hidden when none of their descendants are visible;
  // provider-backed menus stay visible because their rows load on demand.
  function isVisible(entry) {
    return MenuModel.isVisible(root.items, root.itemOrder, root.whenResults, entry)
  }

  // Label with the ✓ marker baked in when `checked:` evaluated truthy.
  function labelFor(entry) {
    return MenuModel.labelFor(entry, root.checkedResults, root.disabledResults)
  }

  function searchableToken(value) {
    return MenuModel.searchableToken(value)
  }

  function leafIdFor(id) {
    return MenuModel.leafIdFor(id)
  }

  function nameSearchText(entry) {
    return MenuModel.nameSearchText(entry)
  }

  function termInSearchWords(term, text) {
    return MenuModel.termInSearchWords(term, text)
  }

  function descriptionTextMatches(query, text) {
    return MenuModel.descriptionTextMatches(query, text)
  }

  function matchesQuery(entry, query) {
    return MenuModel.matchesQuery(entry, query, root.isVisible(entry))
  }

  function searchScore(entry, query) {
    return MenuModel.searchScore(root.items, entry, query)
  }

  function displayRow(entry, detail, score, section) {
    return MenuModel.displayRow(root.items, root.itemOrder, root.checkedResults, root.disabledResults, entry, detail, score, section)
  }

  function rebuildDmenuDisplay() {
    displayModel.clear()
    root.searchDivider = false

    if (root.mode === "input") {
      layoutSerial += 1
      return
    }

    var query = root.filterText.trim().toLowerCase()
    for (var i = 0; i < root.dmenuOptions.length; i++) {
      // An option is "<label>", "<glyph>\t<label>", or
      // "<glyph>\t<label>\t<subtext>". The glyph never comes back with the
      // selection; the subtext renders under the label, filters alongside it,
      // and returns with the selection as a stable key for same-named rows.
      var parts = String(root.dmenuOptions[i] || "").split("\t")
      var icon = parts.length > 1 ? parts.shift() : ""
      var label = parts.shift() || ""
      var detail = parts.join("\t")
      if (query && label.toLowerCase().indexOf(query) < 0
          && detail.toLowerCase().indexOf(query) < 0) continue
      displayModel.append({
        itemId: "dmenu." + i,
        kind: "dmenu",
        icon: icon,
        iconFont: "",
        appIcon: "",
        appId: "",
        label: label,
        target: "",
        detail: detail,
        path: "",
        childCount: 0,
        action: "",
        provider: "",
        score: i,
        section: ""
      })
    }

    layoutSerial += 1

    if (displayModel.count === 0) selectedIndex = 0
    else if (selectedIndex >= displayModel.count) selectedIndex = displayModel.count - 1
    else if (selectedIndex < 0) selectedIndex = 0

    Qt.callLater(function() {
      if (displayModel.count > 0) root.revealCursor()
    })
  }

  function rebuildDisplay() {
    if (root.dmenuActive) {
      root.rebuildDmenuDisplay()
      return
    }

    displayModel.clear()

    if (!root.rowsLoaded) return

    var active = root.item(root.activeMenu) ? root.activeMenu : "root"
    root.activeMenu = active
    var rows = []
    var query = root.filterText.trim()
    root.searchDivider = false

    if (query) {
      var currentRows = []
      var drilldownRows = []

      for (var i = 0; i < root.itemOrder.length; i++) {
        var entry = root.item(root.itemOrder[i])
        if (!entry || entry.id === "root") continue
        if (!root.isDescendantOf(entry.id, active)) continue
        if (!root.matchesQuery(entry, query)) continue

        var detail = root.parentPathFor(entry.id)
        var row = root.displayRow(entry, detail, root.searchScore(entry, query))
        if (entry.parent === active) currentRows.push(row)
        else drilldownRows.push(row)
      }

      var searchSort = function(a, b) {
        if (a.score !== b.score) return a.score - b.score
        return a.path.localeCompare(b.path)
      }

      currentRows.sort(searchSort)
      drilldownRows.sort(searchSort)
      root.searchDivider = currentRows.length > 0 && drilldownRows.length > 0
      if (root.searchDivider) {
        for (var d = 0; d < drilldownRows.length; d++) drilldownRows[d].section = "drilldown"
      }
      rows = currentRows.concat(drilldownRows)
    } else {
      rows = root.childRows(active)
    }

    for (var k = 0; k < rows.length; k++) displayModel.append(rows[k])
    layoutSerial += 1

    if (displayModel.count === 0) selectedIndex = 0
    else if (selectedIndex >= displayModel.count) selectedIndex = displayModel.count - 1
    else if (selectedIndex < 0) selectedIndex = 0

    Qt.callLater(function() {
      if (displayModel.count > 0) root.revealCursor()
    })
    root.scheduleSide()
  }

  function childRows(id) {
    var rows = []
    for (var j = 0; j < root.itemOrder.length; j++) {
      var child = root.item(root.itemOrder[j])
      if (!child || child.parent !== id) continue
      if (!root.isVisible(child)) continue
      rows.push(root.displayRow(child, child.description, child.order))
    }

    // DesktopEntries can reorder its values when an application starts.
    // Keep the Apps menu alphabetical independently of provider refreshes.
    if (id === "apps") {
      rows.sort(function(a, b) {
        var aLabel = String(a.label || "").toLowerCase()
        var bLabel = String(b.label || "").toLowerCase()
        if (aLabel < bLabel) return -1
        if (aLabel > bLabel) return 1
        var aId = String(a.itemId || "")
        var bId = String(b.itemId || "")
        if (aId < bId) return -1
        if (aId > bId) return 1
        return 0
      })
    }
    return rows
  }

  // Cursor moves, rebuilds and provider results all land here; coalesce them.
  function scheduleSide() { Qt.callLater(root.rebuildSide) }

  function rebuildSide() {
    sideModel.clear()
    root.sideTrailId = ""
    root.previewTitle = ""
    root.previewHint = ""
    if (!root.twoPane || !root.rowsLoaded || !root.opened) return

    var rows = []
    if (root.mainOnLeft) {
      if (!root.cursorActive || root.selectedIndex < 0 || root.selectedIndex >= displayModel.count) return
      var row = displayModel.get(root.selectedIndex)
      var rowId = row.itemId
      var opens = row.kind === "menu" || row.kind === "link"
      var previewId = row.target || row.itemId
      root.previewTitle = row.label
      // Only a different entry replays the fade; guard and provider results
      // refreshing the same preview must not flicker.
      if (rowId !== root.lastPreviewId) root.playPreview()
      root.lastPreviewId = rowId
      if (opens) {
        // May rebuild the lists; that schedules another pass with the result.
        root.loadProviderForMenu(previewId)
        rows = root.childRows(previewId)
        if (rows.length === 0) root.previewHint = "Nothing here yet"
      } else {
        var entry = root.item(rowId)
        root.previewHint = (entry && entry.description) || "Press Enter to run"
      }
    } else {
      root.lastPreviewId = ""
      var active = root.item(root.activeMenu)
      var above = root.activeMenu !== "root" && active && active.parent ? active.parent : "root"
      root.sideTrailId = root.activeMenu === "root" ? "" : root.activeMenu
      rows = root.childRows(above)
    }

    var trailIndex = -1
    for (var i = 0; i < rows.length; i++) {
      if (root.sideTrailId && (rows[i].itemId === root.sideTrailId || rows[i].target === root.sideTrailId)) trailIndex = i
      sideModel.append(rows[i])
    }
    if (trailIndex >= 0) sideList.positionViewAtIndex(trailIndex, ListView.Contain)
    else sideList.positionViewAtBeginning()
  }

  function selectRow(id) {
    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i < displayModel.count; i++) {
        var row = displayModel.get(i)
        if ((pass === 0 ? row.itemId : row.target) !== id) continue
        root.cursorActive = true
        root.selectedIndex = i
        Qt.callLater(function() { root.revealCursor() })
        return i
      }
    }
    return -1
  }

  function activateSideRow(index) {
    if (index < 0 || index >= sideModel.count) return
    var row = sideModel.get(index)
    if (row.disabled) return
    var picked = { itemId: row.itemId, kind: row.kind, target: row.target, action: row.action, appId: row.appId, label: row.label }

    if (root.mainOnLeft) {
      // A previewed row: step into its menu, then act on the row itself.
      if (root.selectedIndex < 0 || root.selectedIndex >= displayModel.count) return
      var owner = displayModel.get(root.selectedIndex)
      root.setActiveMenu(owner.target || owner.itemId, true, true)
      var at = root.selectRow(picked.itemId)
      if (at >= 0) root.activateIndex(at, true)
      return
    }

    if (picked.itemId === root.activeMenu || picked.target === root.activeMenu) {
      if (root.filterText) root.setFilter("")
    } else if (picked.kind === "menu" || picked.kind === "link") {
      // A sibling of the open menu: swap to it without deepening history.
      root.setActiveMenu(picked.target || picked.itemId, false, true)
    } else {
      root.activateRow(picked, true)
    }
  }

  // Contain alone parks the cursor row flush with the viewport edge, hiding
  // the neighbor entirely and losing the fold affordance. Keep the next
  // hidden row peeking past the cursor in the direction of travel.
  function revealCursor() {
    if (displayModel.count === 0) return
    resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)

    var item = resultList.itemAtIndex(root.selectedIndex)
    if (!item) return

    var reach = root.rowPeek + root.rowSpacing
    if (root.selectedIndex < displayModel.count - 1) {
      var maxY = Math.max(resultList.originY, resultList.originY + resultList.contentHeight - resultList.height)
      var overhang = item.y + item.height + reach - (resultList.contentY + resultList.height)
      if (overhang > 0) resultList.contentY = Math.min(resultList.contentY + overhang, maxY)
    }
    if (root.selectedIndex > 0) {
      var underhang = resultList.contentY - (item.y - reach)
      if (underhang > 0) resultList.contentY = Math.max(resultList.contentY - underhang, resultList.originY)
    }
  }

  function select(delta) {
    if (displayModel.count === 0) return

    root.disarmPointer()
    if (!cursorActive) {
      cursorActive = true
      selectedIndex = delta < 0 ? displayModel.count - 1 : 0
    } else {
      selectedIndex = (selectedIndex + delta + displayModel.count) % displayModel.count
    }
    revealCursor()
  }

  function setFilter(nextFilter) {
    panel.freezeCardTop()
    root.filterText = nextFilter
    root.selectedIndex = 0
    root.cursorActive = root.mode !== "input"
    root.disarmPointer()
    if (!root.dmenuActive && root.filterText.trim()) root.loadProvidersForSearch()
    root.rebuildDisplay()
  }

  function setActiveMenu(id, pushHistory, fromPointer) {
    panel.freezeCardTop()
    if (!root.item(id)) id = "root"
    if (id !== root.activeMenu) root.playSlide(root.nextSlide)
    root.nextSlide = 1
    if (pushHistory && id !== root.activeMenu) root.navStack = root.navStack.concat([root.activeMenu])
    root.activeMenu = id
    root.filterText = ""
    root.selectedIndex = 0
    root.cursorActive = true
    if (fromPointer) pointerGate.allowInitialSample()
    else root.disarmPointer()
    root.rebuildDisplay()
    root.invalidateVolatileProvider(id)
    root.loadProviderForMenu(id)
  }

  function goBack() {
    if (root.activeMenu === "root") return false

    // Land on the entry that was just left, so its preview stays in place.
    var left = root.activeMenu
    root.nextSlide = -1
    if (root.navStack.length > 0) {
      var previous = root.navStack[root.navStack.length - 1]
      root.navStack = root.navStack.slice(0, root.navStack.length - 1)
      root.setActiveMenu(previous, false)
      root.selectRow(left)
      return true
    }

    var active = root.item(root.activeMenu)
    root.setActiveMenu((active && active.parent) ? active.parent : "root", false)
    root.selectRow(left)
    return true
  }

  function activateIndex(index, fromPointer) {
    if (root.deleteConfirmOpen) return
    if (root.dmenuActive) {
      if (root.mode === "input") {
        root.applyDmenuSelection(root.filterText)
        return
      }
      if (index < 0 || index >= displayModel.count) return
      var picked = displayModel.get(index)
      root.applyDmenuSelection(picked.detail ? picked.label + "\t" + picked.detail : picked.label)
      return
    }

    if (index < 0 || index >= displayModel.count) return

    root.activateRow(displayModel.get(index), fromPointer)
  }

  function activateRow(row, fromPointer) {
    if (row.disabled) return
    if (row.kind === "menu" || row.kind === "link") {
      root.setActiveMenu(row.target || row.itemId, true, fromPointer)
    } else if (row.kind === "app") {
      var appId = row.appId
      var label = row.label
      applySerial = requestSerial
      opened = false
      filterText = ""
      if (root.appLibrary) root.appLibrary.launch(appId, label)
    } else {
      root.applySelected(row.itemId, row.action)
    }
  }

  function requestDeleteSelected() {
    if (!root.cursorActive || root.selectedIndex < 0 || root.selectedIndex >= displayModel.count) return
    var row = displayModel.get(root.selectedIndex)
    if (!row || row.kind !== "app") return
    root.deleteTarget = { appId: row.appId, label: row.label }
    deleteConfirm.selectedIndex = 1
    root.deleteConfirmOpen = true
  }

  function cancelDelete() {
    root.deleteConfirmOpen = false
    root.deleteTarget = null
    deleteConfirm.selectedIndex = 1
    root.disarmPointer()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function confirmDelete() {
    var target = root.deleteTarget
    root.deleteConfirmOpen = false
    root.deleteTarget = null
    if (!target) return
    root.cancel()
    if (root.appLibrary) root.appLibrary.remove(target.appId, target.label)
  }

  function applyDmenuSelection(value) {
    applySerial = requestSerial
    opened = false
    filterText = ""
    root.finishRequest(value)
  }

  function applySelected(id, action) {
    if (!id) { cancel(); return }

    applySerial = requestSerial
    opened = false
    filterText = ""
    root.runAction(action)
  }

  function cancel() {
    if (root.dmenuActive) root.finishRequest(null)
    opened = false
    filterText = ""
  }

  function openExistingMenu(initialMenu) {
    requestSerial += 1
    mode = "menu"
    requestActive = false
    selectionFile = ""
    doneFile = ""
    activeMenu = root.item(initialMenu) ? initialMenu : "root"
    navStack = []
    filterText = ""
    selectedIndex = 0
    cursorActive = true
    root.disarmPointer()
    root.evaluateGuards()
    opened = true
    root.refreshAppRows()
    rebuildDisplay()
    invalidateVolatileProvider(activeMenu)
    loadProviderForMenu(activeMenu)
    // The shell may start before first-install packages have finished placing
    // their icons. Refresh here even when the desktop entry list did not change.
    if (root.appLibrary) root.appLibrary.refreshIcons()

    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function openDmenu(payload) {
    requestSerial += 1
    mode = payload.mode === "input" ? "input" : "select"
    dmenuPrompt = String(payload.prompt || (mode === "input" ? "Input" : "Select"))
    dmenuOptions = Array.isArray(payload.options) ? payload.options : []
    selectionFile = String(payload.selectionFile || "")
    doneFile = String(payload.doneFile || "")
    requestActive = !!doneFile
    dmenuWidth = Math.max(1, Number(payload.width || 300))
    dmenuMaxHeight = Math.max(0, Number(payload.maxHeight || 0))
    activeMenu = "root"
    navStack = []
    filterText = ""
    selectedIndex = 0
    cursorActive = mode !== "input"
    root.disarmPointer()
    opened = true
    rebuildDisplay()

    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }
  ListModel { id: displayModel }
  ListModel { id: sideModel }

  function playOpen() {
    openAnim.stop()
    root.openProgress = 1
    if (root.motion) openAnim.start()
  }

  // Entering a menu brings the panes in from the right, going back from the left.
  function playSlide(direction) {
    slideAnim.stop()
    root.slideOffset = root.motion ? direction * Style.space(28) : 0
    root.slideOpacity = root.motion ? 0 : 1
    if (root.motion) slideAnim.start()
  }

  function playPreview() {
    previewAnim.stop()
    root.previewOpacity = 1
    if (root.motion) previewAnim.start()
  }

  NumberAnimation { id: openAnim; target: root; property: "openProgress"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
  ParallelAnimation {
    id: slideAnim
    NumberAnimation { target: root; property: "slideOffset"; to: 0; duration: 190; easing.type: Easing.OutCubic }
    NumberAnimation { target: root; property: "slideOpacity"; to: 1; duration: 160; easing.type: Easing.OutCubic }
  }
  NumberAnimation { id: previewAnim; target: root; property: "previewOpacity"; from: 0.3; to: 1; duration: 130; easing.type: Easing.OutCubic }
  readonly property int rowCount: displayModel.count
  readonly property int sideCount: sideModel.count

  // ----------------------------------------------------------- route surface
  //
  // The menu is opened through the standard plugin lifecycle:
  // `omarchy-shell shell summon omarchy.menu '{"menu":"system"}'`.
  // Callers may pass a real id (`system`, `setup.power`) or an alias declared
  // in JSONC (`power`, `reminder-set`). Unknown strings fall through to the
  // id-as-route behavior so misspellings still attempt to open the literal id.
  function resolveRoute(input) {
    return MenuModel.resolveRoute(root.items, root.itemOrder, input)
  }

  function openRoute(initialMenu) {
    var id = root.resolveRoute(initialMenu)
    var entry = root.items[id]
    // If the resolved id is an action (i.e. the user invoked an alias for
    // a leaf, e.g. `omarchy menu summon screenrecord-stop`), run it directly
    // instead of opening an action with no children.
    if (entry && MenuModel.isDisabled(root.disabledResults, entry)) return "disabled"
    if (entry && entry.kind === "action" && entry.action) {
      root.cancel()
      root.runAction(entry.action)
      return "ok"
    }
    // If it's a link (a redirect to another menu), follow the link.
    if (entry && entry.kind === "link" && entry.target) id = entry.target
    root.pendingInitialMenu = id
    root.openExistingMenu(id)
    return "ok"
  }

  function disarmPointer() {
    pointerGate.reset()
  }

  function selectFromPointer(index, item, mouse) {
    if (!pointerGate.moved(item, mouse)) return
    root.cursorActive = true
    root.selectedIndex = index
  }

  Process {
    id: providerProc
    property string menuId: ""
    property string providerKey: ""
    property string collected: ""
    property int revision: 0
    stdout: SplitParser {
      onRead: function(data) { providerProc.collected += data + "\n" }
    }
    onExited: {
      if (providerProc.revision === root.providerRevision) {
        root.mergeProviderRows(providerProc.collected, providerProc.menuId, providerProc.providerKey)
        if (root.filterText.trim()) root.loadProvidersForSearch()
      }
      root.startNextProvider()
    }
  }

  Process {
    id: resultProc
    onExited: {
      if (root.applySerial === root.requestSerial)
        root.opened = false
    }
  }

  PointerMoveGate {
    id: pointerGate
    referenceItem: card
  }

  Connections {
    target: root.appLibrary
    function onAppsChanged() {
      Qt.callLater(root.refreshAppRows)
    }
  }

  // The JSONC sources are watched so live edits to the default file (or the
  // user extension at ~/.config/omarchy/extensions/omarchy-menu.jsonc) take
  // effect without restarting the shell.
  FileView {
    id: defaultMenuFile
    path: root.defaultMenuPath
    watchChanges: true
    printErrors: false
    onLoaded: { root.defaultMenuItems = MenuModel.keepMenuRows(root.defaultMenuItems, text(), true); root.rebuildItemsFromSources() }
    onFileChanged: reload()
  }

  FileView {
    id: userMenuFile
    path: root.userMenuPath
    watchChanges: true
    printErrors: false
    onLoaded: { root.userMenuItems = MenuModel.keepMenuRows(root.userMenuItems, text(), false); root.rebuildItemsFromSources() }
    onLoadFailed: { root.userMenuItems = []; root.rebuildItemsFromSources() }
    onFileChanged: reload()
  }

  // ---------------------------------------------------------------- guards
  //
  // `when:` (visibility) and `checked:` (✓ marker) are bash expressions the
  // shell wasn't allowed to evaluate before the perf rewrite. Now the shell
  // batches them into one bash subprocess per (re)load so the open path
  // never has to wait on them.

  property var whenResults: ({})       // id → true|false (allow visibility)
  property var disabledResults: ({})
  property var checkedResults: ({})    // id → true|false (show ✓)
  property bool guardsPending: false

  function evaluateGuards() {
    // Process ignores a command change while it is running, and `collected`
    // belongs to the run in flight, so a second evaluation cannot overwrite
    // the first: it would throw away the lines already read and never start.
    // The surviving tail then lands as the whole answer, and every id lost
    // with it goes back to showing, since a `when:` only hides on an explicit
    // false. Wait for the run in flight and evaluate once it lands instead.
    if (guardProc.running) {
      root.guardsPending = true
      return
    }
    root.guardsPending = false

    var script = MenuModel.guardScript(root.items)
    if (!script) {
      root.whenResults = ({})
      root.checkedResults = ({})
      root.disabledResults = ({})
      return
    }
    guardProc.collected = ""
    guardProc.command = ["bash", "-lc", script]
    guardProc.running = true
  }

  Process {
    id: guardProc
    property string collected: ""
    stdout: SplitParser {
      onRead: function(data) { guardProc.collected += data + "\n" }
    }
    onExited: function(exitCode, exitStatus) {
      // A batch that was killed rather than finished has only told us about
      // the rows it reached, and a row whose `when:` went unanswered shows.
      // Keep the last complete set rather than let a half-read one through.
      // A signal leaves the exit code at 0, so the status is what tells us.
      if (exitCode !== 0 || exitStatus !== 0) {
        if (root.guardsPending) Qt.callLater(function() { root.evaluateGuards() })
        return
      }

      var nextWhen = ({})
      var nextChecked = ({})
      var nextDisabled = ({})
      var lines = guardProc.collected.split("\n")
      for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim()
        if (!line) continue
        var colon = line.lastIndexOf(":")
        if (colon < 0) continue
        var value = line.substring(colon + 1) === "1"
        var rest = line.substring(0, colon)
        var tagAt = rest.lastIndexOf(":")
        if (tagAt < 0) continue
        var id = rest.substring(0, tagAt)
        var tag = rest.substring(tagAt + 1)
        if (tag === "w") nextWhen[id] = value
        else if (tag === "c") nextChecked[id] = value
        else if (tag === "d") nextDisabled[id] = value
      }
      root.whenResults = nextWhen
      root.checkedResults = nextChecked
      root.disabledResults = nextDisabled
      if (root.opened) root.rebuildDisplay()
      // Run the evaluation that had to stand aside. Deferred by a turn so the
      // process is settled before its command is set again.
      if (root.guardsPending) Qt.callLater(function() { root.evaluateGuards() })
    }
  }
  PanelWindow {
    id: panel
    visible: root.opened && root.rowsLoaded
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "omarchy-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore

    // The card opens centered exactly as always. The first search keystroke
    // or submenu move freezes the top line where it currently sits — from
    // then on the card grows and shrinks downward instead of re-centering
    // on every resize, which made the menu jump around. The rows height is
    // frozen at the same moment, so the starting menu also caps how tall the
    // card may grow from there. Closing unfreezes both.
    property int cardTop: -1
    property int maxRowsHeight: -1
    readonly property int centeredTop: Math.max(Style.gapsOut, Math.round((height - root.cardHeight) / 2))
    readonly property int effectiveCardTop: cardTop >= 0 ? cardTop : centeredTop
    function freezeCardTop() {
      if (visible && cardTop < 0) {
        cardTop = effectiveCardTop
        maxRowsHeight = root.visibleRowsHeight
      }
    }
    onVisibleChanged: {
      if (!visible) { cardTop = -1; maxRowsHeight = -1 }
      else root.playOpen()
    }

    Rectangle {
      anchors.fill: parent
      color: root.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.cancel()
    }

    BorderSurface {
      id: card
      width: root.cardWidth
      height: Math.min(root.cardHeight, panel.height - Style.gapsOut - panel.effectiveCardTop)
      radius: root.cornerRadius
      anchors.horizontalCenter: parent.horizontalCenter
      y: panel.effectiveCardTop
      color: root.background
      borderSpec: root.borderSpec
      opacity: root.openProgress
      scale: 0.97 + 0.03 * root.openProgress

      MouseArea { anchors.fill: parent; onClicked: {} }

      Item {
        id: keyCatcher
        anchors.fill: parent
        z: root.deleteConfirmOpen ? 20 : 0
        focus: true

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          if (root.deleteConfirmOpen) {
            if (deleteConfirm.handleKey(event)) event.accepted = true
            return
          }

          if (event.key === Qt.Key_Delete) {
            root.requestDeleteSelected()
            event.accepted = true
          } else if (event.key === Qt.Key_Escape) {
            if (root.filterText) root.setFilter("")
            else root.cancel()
            event.accepted = true
          } else if (Util.editsFilter(event, root.filterText)) {
            root.setFilter(Util.editedFilter(event, root.filterText))
            event.accepted = true
          } else if ((event.key === Qt.Key_Backspace || event.key === Qt.Key_Left) && !root.filterText) {
            root.goBack()
            event.accepted = true
          } else if (event.key === Qt.Key_Up) {
            root.select(-1)
            event.accepted = true
          } else if (event.key === Qt.Key_Down) {
            root.select(1)
            event.accepted = true
          } else if (event.key === Qt.Key_PageUp) {
            root.select(-6)
            event.accepted = true
          } else if (event.key === Qt.Key_PageDown) {
            root.select(6)
            event.accepted = true
          } else if (event.key === Qt.Key_Right && !root.dmenuActive) {
            // Right only steps into a menu; it never runs an action.
            if (!root.cursorActive) root.cursorActive = displayModel.count > 0
            else if (root.selectedIndex < displayModel.count) {
              var kind = displayModel.get(root.selectedIndex).kind
              if (kind === "menu" || kind === "link") root.activateIndex(root.selectedIndex)
            }
            event.accepted = true
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Right) {
            if (root.dmenuActive) {
              if (root.mode === "input") root.applyDmenuSelection(root.filterText)
              else if (displayModel.count > 0) root.activateIndex(root.cursorActive ? root.selectedIndex : 0)
            } else if (root.cursorActive) root.activateIndex(root.selectedIndex)
            else if (displayModel.count > 0) root.cursorActive = true
            event.accepted = true
          } else if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127 && (event.modifiers === Qt.NoModifier || event.modifiers === Qt.ShiftModifier)) {
            root.setFilter(root.filterText + event.text)
            event.accepted = true
          }
        }

        ConfirmDialog {
          id: deleteConfirm

          anchors.fill: parent
          opened: root.deleteConfirmOpen
          z: 10
          message: "Do you want to uninstall " + ((root.deleteTarget && root.deleteTarget.label) || "") + "?"
          confirmText: "Uninstall"
          background: root.background
          foreground: root.foreground
          scrim: root.scrim
          selectedBackground: root.selectedBackground
          selectedText: root.selectedText
          fontFamily: root.fontFamily
          cornerRadius: root.rowRadius
          onCanceled: root.cancelDelete()
          onConfirmed: root.confirmDelete()
        }
      }

      Column {
        anchors.fill: parent
        anchors.margins: Border.top(root.borderSpec)
        spacing: 0

        Item {
          id: searchBar
          width: parent.width
          height: root.searchHeight

          Text {
            id: searchIcon
            anchors.left: parent.left
            anchors.leftMargin: Style.space(20)
            anchors.verticalCenter: parent.verticalCenter
            text: ""
            color: root.muted
            font.family: root.iconFontFamily
            font.pixelSize: Style.space(14)
          }

          Text {
            id: searchText
            objectName: "menuSearch"
            textFormat: Text.PlainText
            anchors.left: searchIcon.right
            anchors.leftMargin: Style.space(12)
            anchors.right: crumbs.left
            anchors.rightMargin: Style.space(16)
            anchors.verticalCenter: parent.verticalCenter
            text: root.filterText || (root.dmenuActive ? root.dmenuPrompt + "…"
              : (root.canGoBack ? "Search in " + root.activeTitle + "…" : "Search everything…"))
            color: root.filterText ? root.foreground : root.muted
            font.family: root.fontFamily
            font.pixelSize: Style.space(14)
            elide: Text.ElideLeft
          }

          Rectangle {
            visible: root.filterText.length > 0 || root.mode === "input"
            anchors.left: searchText.left
            anchors.leftMargin: root.filterText ? Math.min(searchText.contentWidth, searchText.width) + Style.space(2) : -Style.space(3)
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(1, Style.space(1))
            height: Style.space(16)
            color: theme.accent
          }

          TextMetrics {
            id: crumbsMetrics
            text: "‹  Menu › " + root.pathFor(root.activeMenu)
            font: crumbs.font
          }

          Text {
            id: crumbs
            objectName: "menuBack"
            visible: root.canGoBack
            textFormat: Text.PlainText
            anchors.right: parent.right
            anchors.rightMargin: Style.space(20)
            anchors.verticalCenter: parent.verticalCenter
            // Measured separately: an eliding Text sizing itself from its own
            // implicit width is a binding loop.
            width: visible ? Math.min(crumbsMetrics.advanceWidth + 1, searchBar.width * 0.45) : 0
            text: crumbsMetrics.text
            color: crumbsArea.containsMouse ? root.foreground : root.muted
            font.family: root.fontFamily
            font.pixelSize: Style.space(12)
            elide: Text.ElideMiddle

            MouseArea {
              id: crumbsArea
              anchors.fill: parent
              anchors.margins: -Style.space(8)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.goBack()
            }
          }

          Rectangle {
            visible: root.bodyHeight > 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Math.max(1, Style.spacing.hairline)
            color: root.border
          }
        }

        Item {
          id: body
          width: parent.width
          height: Math.max(0, parent.height - root.searchHeight - root.footerHeight)
          clip: true

          readonly property bool mainOnRight: root.twoPane && !root.mainOnLeft
          readonly property real rightX: root.leftPaneWidth + 1
          readonly property real leftListWidth: root.leftPaneWidth - root.listPadding * 2
          readonly property real rightListWidth: width - rightX - root.listPadding * 2
          readonly property real listBottom: height - root.listPadding

          Rectangle {
            visible: root.twoPane
            x: root.leftPaneWidth
            width: parent.width - x
            height: parent.height
            color: root.paneColor
          }

          Rectangle {
            visible: root.twoPane
            x: root.leftPaneWidth
            width: 1
            height: parent.height
            color: root.border
          }

          Text {
            visible: root.twoPane
            textFormat: Text.PlainText
            x: body.rightX + root.listPadding + Style.space(10)
            y: root.listPadding
            width: body.rightListWidth - Style.space(20)
            height: root.headingHeight
            verticalAlignment: Text.AlignVCenter
            opacity: root.slideOpacity
            transform: Translate { x: root.slideOffset }
            text: root.rightHeading.toUpperCase()
            color: root.muted
            font.family: root.fontFamily
            font.pixelSize: Style.space(11)
            font.letterSpacing: Style.space(2)
            elide: Text.ElideRight
          }

          Text {
            visible: root.mainOnLeft && sideModel.count === 0 && root.previewHint.length > 0
            textFormat: Text.PlainText
            x: body.rightX + root.listPadding + Style.space(10)
            y: root.listPadding + root.headingHeight + Style.space(8)
            width: body.rightListWidth - Style.space(20)
            opacity: root.slideOpacity * root.previewOpacity
            transform: Translate { x: root.slideOffset }
            text: root.previewHint
            color: root.muted
            font.family: root.fontFamily
            font.pixelSize: Style.space(13)
            wrapMode: Text.WordWrap
          }

          // The pane without the cursor: a preview of the highlighted entry
          // at the root, the level above everywhere else.
          ListView {
            id: sideList
            objectName: "menuSideList"
            visible: root.twoPane
            x: root.mainOnLeft ? body.rightX + root.listPadding : root.listPadding
            y: root.listPadding + (root.mainOnLeft ? root.headingHeight : 0)
            width: root.mainOnLeft ? body.rightListWidth : body.leftListWidth
            height: Math.max(0, body.listBottom - y)
            opacity: root.slideOpacity * (root.mainOnLeft ? root.previewOpacity : 1)
            transform: Translate { x: root.slideOffset }
            model: sideModel
            clip: true
            spacing: root.rowSpacing
            boundsBehavior: Flickable.StopAtBounds
            WheelHandler {
              target: null
              acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
              blocking: true
              onWheel: function(event) { root.scrollByWheel(sideList, event) }
            }

            delegate: Rectangle {
              id: sideRow
              required property int index
              required property string itemId
              required property string kind
              required property string icon
              required property string iconFont
              required property string appIcon
              required property string label
              required property string target

              readonly property bool onTrail: root.sideTrailId.length > 0 && (sideRow.itemId === root.sideTrailId || sideRow.target === root.sideTrailId)
              opacity: sideRow.disabled ? 0.45 : 1
              readonly property bool isApp: sideRow.kind === "app"
              readonly property bool hasIcon: sideRow.icon.length > 0 || sideRow.isApp
              readonly property bool opens: sideRow.kind === "menu" || sideRow.kind === "link"

              width: ListView.view.width
              height: root.baseRowHeight
              radius: root.rowRadius
              color: sideRow.onTrail || sideMouse.containsMouse ? root.hoverColor : "transparent"

              Behavior on color {
                enabled: root.motion
                ColorAnimation { duration: 90 }
              }

              Text {
                id: sideIcon
                textFormat: Text.PlainText
                visible: sideRow.hasIcon && !sideRow.isApp
                text: sideRow.icon
                color: sideRow.onTrail ? theme.accent : root.muted
                font.family: sideRow.iconFont.length > 0 ? sideRow.iconFont : root.iconFontFamily
                font.pixelSize: Style.font.iconLarge
                width: Style.space(26)
                horizontalAlignment: Text.AlignHCenter
                anchors.left: parent.left
                anchors.leftMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
              }

              Image {
                visible: sideRow.isApp
                width: Style.font.iconLarge
                height: Style.font.iconLarge
                fillMode: Image.PreserveAspectFit
                sourceSize.width: width * Screen.devicePixelRatio
                sourceSize.height: height * Screen.devicePixelRatio
                source: sideRow.isApp && root.appLibrary ? root.appLibrary.iconSource(sideRow.appIcon) : ""
                asynchronous: true
                anchors.left: parent.left
                anchors.leftMargin: Style.space(8) + (Style.space(26) - width) / 2
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.leftMargin: sideRow.hasIcon ? Style.space(42) : Style.space(12)
                anchors.right: sideChevron.left
                anchors.rightMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter
                text: sideRow.label
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.space(14)
                font.weight: Font.Medium
                elide: Text.ElideRight
              }

              Text {
                id: sideChevron
                anchors.right: parent.right
                anchors.rightMargin: Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
                text: sideRow.opens ? "›" : ""
                color: root.muted
                font.family: root.fontFamily
                font.pixelSize: Style.space(16)
              }

              MouseArea {
                id: sideMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.activateSideRow(sideRow.index)
              }
            }
          }

          Item {
            id: mainArea
            x: body.mainOnRight ? body.rightX + root.listPadding : root.listPadding
            y: root.listPadding + (body.mainOnRight ? root.headingHeight : 0)
            width: !root.twoPane ? body.width - root.listPadding * 2 : (body.mainOnRight ? body.rightListWidth : body.leftListWidth)
            height: Math.max(0, body.listBottom - y)

            opacity: root.slideOpacity
            transform: Translate { x: root.slideOffset }

            readonly property color ground: body.mainOnRight ? root.paneColor : root.background

            ListView {
              id: resultList
              objectName: "menuMainList"
              anchors.fill: parent
              model: displayModel
              clip: true
              spacing: root.rowSpacing
              boundsBehavior: Flickable.StopAtBounds
              WheelHandler {
                target: null
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                blocking: true
                onWheel: function(event) { root.scrollByWheel(resultList, event) }
              }

              section.property: "section"
              section.criteria: ViewSection.FullString
              section.delegate: Item {
                required property string section

                width: ListView.view.width
                height: section === "drilldown" ? root.dividerHeight : 0
                visible: section === "drilldown"

                Rectangle {
                  anchors.left: parent.left
                  anchors.leftMargin: Style.space(4)
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(4)
                  anchors.verticalCenter: parent.verticalCenter
                  height: Style.spacing.hairline
                  color: root.border
                }
              }

              delegate: Rectangle {
                id: row
                required property int index
                required property string itemId
                required property string kind
                required property string icon
                required property string iconFont
                required property string appIcon
                required property string appId
                required property string label
                required property string target
                required property string detail
                required property string path
                required property string action
                required property int childCount

                readonly property bool hasCursor: root.cursorActive && row.index === root.selectedIndex
                opacity: row.disabled ? 0.45 : 1
                readonly property bool isApp: row.kind === "app"
                readonly property bool hasIcon: row.icon.length > 0 || row.isApp
                readonly property bool opens: row.kind === "menu" || row.kind === "link"
                readonly property color ink: row.hasCursor ? root.selectedText : root.foreground
                readonly property color quietInk: row.hasCursor ? Util.alpha(root.selectedText, 0.72) : root.muted

                width: ListView.view.width
                height: root.rowHeightForDetail(row.detail)
                radius: root.rowRadius
                color: row.hasCursor ? root.selectedBackground : "transparent"

                Behavior on color {
                  enabled: root.motion
                  ColorAnimation { duration: 90 }
                }

                Text {
                  id: iconText
                  textFormat: Text.PlainText
                  visible: row.hasIcon && !row.isApp
                  text: row.icon
                  color: row.quietInk
                  font.family: row.iconFont.length > 0 ? row.iconFont : root.iconFontFamily
                  font.pixelSize: Style.font.iconLarge
                  width: Style.space(26)
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                  anchors.left: parent.left
                  anchors.leftMargin: Style.space(8)
                  y: contentColumn.y + labelText.y + (labelText.height - height) / 2
                }

                Image {
                  id: appIconImage
                  visible: row.isApp
                  width: Style.font.iconLarge
                  height: Style.font.iconLarge
                  fillMode: Image.PreserveAspectFit
                  // Decode at physical pixels — a logical-size decode leaves
                  // PNG icons upscaled and blurry on HiDPI displays.
                  sourceSize.width: width * Screen.devicePixelRatio
                  sourceSize.height: height * Screen.devicePixelRatio
                  source: row.isApp && root.appLibrary ? root.appLibrary.iconSource(row.appIcon) : ""
                  asynchronous: true
                  anchors.left: parent.left
                  anchors.leftMargin: Style.space(8) + (Style.space(26) - width) / 2
                  y: contentColumn.y + labelText.y + (labelText.height - height) / 2
                }

                Column {
                  id: contentColumn
                  anchors.left: parent.left
                  anchors.leftMargin: row.hasIcon ? Style.space(42) : Style.space(12)
                  anchors.right: trail.left
                  anchors.rightMargin: Style.space(6)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(2)

                  Text {
                    id: labelText
                    textFormat: Text.PlainText
                    width: parent.width
                    text: row.label
                    color: row.ink
                    font.family: root.fontFamily
                    font.pixelSize: Style.space(14)
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                  }

                  Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    text: row.detail
                    visible: (root.filterText || row.kind === "dmenu") && row.detail.length > 0
                    color: row.quietInk
                    font.family: root.fontFamily
                    font.pixelSize: Style.space(12)
                    elide: Text.ElideRight
                  }
                }

                Text {
                  id: trail
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(10)
                  y: contentColumn.y + labelText.y + (labelText.height - height) / 2
                  width: Style.space(10)
                  horizontalAlignment: Text.AlignRight
                  text: row.opens ? "›" : ""
                  color: row.quietInk
                  font.family: root.fontFamily
                  font.pixelSize: Style.space(16)
                }

                MouseArea {
                  id: mouseArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: root.selectFromPointer(row.index, row, {
                    x: mouseArea.mouseX,
                    y: mouseArea.mouseY
                  })
                  onPositionChanged: function(mouse) {
                    root.selectFromPointer(row.index, row, mouse)
                  }
                  onClicked: {
                    root.cursorActive = true
                    root.selectedIndex = row.index
                    root.activateIndex(row.index, true)
                  }
                }
              }
            }

            // Scroll scrims. The clipped row already marks the fold at rest;
            // these keep both edges honest once the list has been scrolled,
            // when content hides above the card top as well as below. Strength
            // tracks the distance still hidden past each edge rather than
            // animating on a clock, so a programmatic jump — wrapping from the
            // last row back to the first — lands with the fade already applied.
            Rectangle {
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              height: Math.min(Style.space(28), parent.height / 2)
              visible: opacity > 0
              opacity: resultList.contentHeight > resultList.height
                ? Math.max(0, Math.min(1, (resultList.contentY - resultList.originY) / height))
                : 0
              gradient: Gradient {
                GradientStop { position: 0; color: mainArea.ground }
                GradientStop { position: 1; color: Util.alpha(mainArea.ground, 0) }
              }
            }

            Rectangle {
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              height: Math.min(Style.space(28), parent.height / 2)
              visible: opacity > 0
              opacity: resultList.contentHeight > resultList.height
                ? Math.max(0, Math.min(1, (resultList.originY + resultList.contentHeight - resultList.height - resultList.contentY) / height))
                : 0
              gradient: Gradient {
                GradientStop { position: 0; color: Util.alpha(mainArea.ground, 0) }
                GradientStop { position: 1; color: mainArea.ground }
              }
            }

            Text {
              visible: displayModel.count === 0 && root.mode !== "input"
              textFormat: Text.PlainText
              anchors.centerIn: parent
              width: parent.width - Style.space(20)
              text: root.filterText ? "No matches for “" + root.filterText + "”" : "Nothing here yet"
              color: root.muted
              font.family: root.fontFamily
              font.pixelSize: Style.space(13)
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WordWrap
            }
          }
        }

        Item {
          visible: root.footerVisible
          width: parent.width
          height: root.footerHeight

          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: Math.max(1, Style.spacing.hairline)
            color: root.border
          }

          Row {
            objectName: "menuKeyHints"
            anchors.centerIn: parent
            spacing: Style.space(16)

            Repeater {
              model: root.keyHints

              Row {
                id: hint
                required property var modelData
                spacing: Style.space(6)

                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  width: Math.max(Style.space(22), keyLabel.implicitWidth + Style.space(12))
                  height: Style.space(20)
                  radius: Style.space(6)
                  color: root.paneColor
                  border.color: root.border

                  Text {
                    id: keyLabel
                    anchors.centerIn: parent
                    text: hint.modelData[0]
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.space(11)
                  }
                }

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  text: hint.modelData[1]
                  color: root.muted
                  font.family: root.fontFamily
                  font.pixelSize: Style.space(12)
                }
              }
            }
          }
        }
      }
    }
  }
}
