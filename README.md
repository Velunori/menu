# Velunori Menu

> The Omarchy command menu as a wide two-pane panel.

![Menu with Style highlighted and its contents previewed](docs/preview.png)

## Features

- Two panes instead of a tall column. At the top level the cursor moves through the categories on the left while the right pane previews what the highlighted one contains.
- One level in, or while searching, the cursor moves on the right and the left pane keeps the level above in view, with the open entry marked.
- Keyboard as in Omarchy: arrows, Enter, Backspace or Left to go back, typing to search, Delete to uninstall an app. Right only steps into a menu and never runs an action. Going back lands on the entry you left.
- Every row in both panes is clickable, and the path at the top right goes back. A footer lists the keys for the current state.
- The prompts other Omarchy commands open through the menu (pick an option, type a value) stay a compact single list in the same style.
- Open, slide, preview and cursor animations that follow the Motion setting in Velunori Appearance.
- The same menu content: `omarchy-menu.jsonc`, your extensions, providers, aliases and `omarchy menu …` routes all keep working, and so does the launcher in the bar.

## Requirements

[Velunori core](https://github.com/velunori/core) 0.4.1 or later, installed next to this plugin. The Velunori bar does not have to be active; without it the menu uses the Lavender accent. Developed against **Omarchy 4.0.6-1**.

## Install

```bash
bash ~/dev/Velunori/menu/scripts/install-local.sh
```

The installer backs up `shell.json`, links this checkout, enables the plugin in place of `omarchy.menu` and restarts the shell. A failure restores the backup.

Restore the built-in menu:

```bash
bash ~/dev/Velunori/menu/scripts/restore-local.sh
```

## Development

```bash
bash scripts/check.sh
VELUNORI_TEST_LAYOUT=symlink bash scripts/check.sh
```

The check lints the QML, verifies the manifest, confirms `MenuModel.js` still matches the installed Omarchy copy, and runs a navigation test against Omarchy's real menu definitions. Layer-shell windows cannot be created offscreen, so the test swaps the menu's window for a plain one.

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
| [core](https://github.com/velunori/core) | The Island and Orbit bars, the appearance settings and the shared design kit |
| [clock](https://github.com/velunori/clock) | Clock in the bar with a month calendar |
| [control-center](https://github.com/velunori/control-center) | Sound, displays, network, capture and reminders in one panel |
| [notifications](https://github.com/velunori/notifications) | Notification cards and a session history |
| **menu** (this repository) | The Omarchy command menu as a two-pane panel |
| [update](https://github.com/velunori/update) | A window for `omarchy update` with release notes and live progress |
| [weather](https://github.com/velunori/weather) | Weather in the bar with a forecast panel |

## License

MIT, see [LICENSE](LICENSE). `Menu.qml` and `MenuModel.js` are adapted from Omarchy's MIT-licensed menu plugin; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
