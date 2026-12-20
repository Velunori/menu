# Velunori Menu

> The Omarchy command menu as a wide two-pane panel.

![Menu with Style highlighted and its contents previewed](docs/preview.png)

## Features

- Bar icons and icon-only slots follow Omarchy’s active `Style.bar` sizes, including theme/font changes.

- On Omarchy 4.5, Apps opens inside Velunori rather than the dock launcher. Disabled menu entries stay visible but cannot be activated.

- A Velunori vector launcher icon that follows the accent, keeping the built-in menu’s position. Left-click opens the menu; right-click opens a terminal.
- Two panes instead of a tall column. At the top level the cursor moves through the categories on the left while the right pane previews what the highlighted one contains.
- One level in, or while searching, the cursor moves on the right and the left pane keeps the level above in view, with the open entry marked.
- Keyboard as in Omarchy: arrows, Enter, Backspace or Left to go back, typing to search, Delete to uninstall an app. Right only steps into a menu and never runs an action. Going back lands on the entry you left.
- Mouse-wheel and touchpad scrolling in both panes use the same acceleration as Control Center.
- Every row in both panes is clickable, and the path at the top right goes back. A footer lists the keys for the current state.
- The prompts other Omarchy commands open through the menu (pick an option, type a value) stay a compact single list in the same style.
- Open, slide, preview and cursor animations that follow the Motion setting in Velunori Appearance.
- Hosts without the shared application API use a local copy of Omarchy’s application library, preserving desktop-entry filtering, icons and launch behavior.
- Applications refresh when the shell supplies its app library, when the installed list changes and whenever the menu reopens. Apps and global search use the same list.
- The same menu content: `omarchy-menu.jsonc`, your extensions, providers, aliases and `omarchy menu …` routes all keep working, and so does the launcher in the bar.

## Requirements

[Velunori Library](https://github.com/Velunori/lib) API 1 (version 1.x), installed in the real sibling `lib/` directory. Works with the stock Omarchy bar; Floating Bars is optional. Developed against **Omarchy 4.0.6-1**.

## Install

Install the shared library first, then run from this repository directory:

```bash
bash scripts/install-local.sh
```

The installer backs up `shell.json`, links this checkout, migrates the existing menu slot and enables the plugin in place of `omarchy.menu` and restarts the shell. A failure restores the backup.

Restore the built-in menu:

```bash
bash ~/dev/Velunori/menu/scripts/restore-local.sh
```

## Development

```bash
bash scripts/check.sh
VELUNORI_TEST_LAYOUT=symlink bash scripts/check.sh
```

The check lints the QML, verifies the manifest, confirms `MenuModel.js` still matches the installed Omarchy copy, runs a navigation test against Omarchy's real menu definitions, and checks actual DesktopEntries through Omarchy's application facade using temporary desktop files (including a hidden entry). Native Qt mouse and touchpad events verify scrolling speed and bounds in both panes. Layer-shell windows cannot be created offscreen, so the test swaps the menu's window for a plain one.

Render one state to an image without touching the running shell:

```bash
VELUNORI_PREVIEW_PATH=/tmp/menu.png VELUNORI_PREVIEW_STATE=root bash scripts/check.sh
```

States: `root`, `submenu`, `search`, `prompt`.

## Limits

Placement on screen, keyboard focus and pointer behaviour are only visible in the desktop session. Closing has no animation: the window would have to hold exclusive keyboard focus a moment longer.

## Velunori plugins

Velunori is a set of independent plugins for the [Omarchy](https://omarchy.org) shell. Install only the ones you want; each lives in its own repository and can be removed without touching the others.

| Plugin | What it is |
| --- | --- |
| [bar](https://github.com/Velunori/bar) | The Island and Orbit bars, the appearance settings and the shared design kit |
| [clock](https://github.com/velunori/clock) | Clock in the bar with a month calendar |
| [control-center](https://github.com/velunori/control-center) | Sound, displays, network, capture and reminders in one panel |
| [notifications](https://github.com/velunori/notifications) | Notification cards and a session history |
| **menu** (this repository) | The Omarchy command menu as a two-pane panel |
| [update](https://github.com/velunori/update) | A window for `omarchy update` with release notes and live progress |
| [weather](https://github.com/velunori/weather) | Weather in the bar with a forecast panel |
| [lockscreen](https://github.com/velunori/lockscreen) | Serene lock screen using Omarchy's session lock and authentication |
| [plugins](https://github.com/Velunori/plugins) | Manage suite modules, installed plugins and the Omarchy Marketplace |

## License

MIT, see [LICENSE](LICENSE). `Menu.qml` and `MenuModel.js` are adapted from Omarchy's MIT-licensed menu plugin; `AppLibrary.qml` and `AppSearch.js` come from its application service; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
