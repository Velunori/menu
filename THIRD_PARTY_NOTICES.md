# Omarchy

`Menu.qml`, `Widget.qml` and `MenuModel.js` are adapted from the installed Omarchy 4.0.6-1
menu plugin (`shell/plugins/menu`). Menu definitions, search, providers, guards,
keyboard handling and the select/input prompt protocol originate there;
`MenuModel.js` is an unmodified copy of the installed Omarchy 4.5.0-3 model.

`AppLibrary.qml` and `AppSearch.js` are unmodified copies of Omarchy 4.5.0-3
`shell/services` files. They provide compatibility when the host does not expose
its application library to third-party menu plugins.

Copyright (c) David Heinemeier Hansson. MIT license included in `LICENSE`.
Upstream: https://github.com/basecamp/omarchy.

Velunori owns the card, header and row presentation.
Installed `qs.Commons` and `qs.Ui` modules remain owned by Omarchy.
