// Adapted from Omarchy's menu BarWidget.qml, MIT; see THIRD_PARTY_NOTICES.md.
import QtQuick
import qs.Commons
import qs.Ui
import "../lib/kit" as V

BarWidget {
    id: root
    moduleName: "velunori.menu"
    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight
    V.Theme { id: tokens; bar: root.bar }
    function activate(mouseButton) {
        if (!bar) return;
        if (mouseButton === Qt.RightButton) bar.run("xdg-terminal-exec");
        else bar.run("omarchy-shell shell toggle omarchy.menu '{\"menu\":\"root\"}'");
    }
    WidgetButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        labelVisible: false
        hasVisualContent: true
        fixedWidth: Style.bar.iconSlot
        horizontalMargin: 7.5
        tooltipText: "Velunori menu"
        Accessible.role: Accessible.Button
        Accessible.name: "Open Velunori menu"
        onPressed: function(mouseButton) { root.activate(mouseButton); }
        V.BrandMark { anchors.centerIn: parent; width: Style.bar.iconSize; height: width; ink: tokens.accent }
    }
}
