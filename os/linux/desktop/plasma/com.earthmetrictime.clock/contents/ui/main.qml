// Earth Metric Time - KDE Plasma 6 applet.
//
// Written against the documented Plasma 6 applet API (PlasmoidItem). qmllint-clean of errors and
// loaded in plasmoidviewer (Plasma 6.6) on CI; never placed on a real panel. See ../../../../STATUS.md.
//
// On a panel it shows the stamp (or the short stamp, or the time alone); clicking it
// opens a small popup with the fields.  Put it next to the Digital Clock, or remove the
// Digital Clock to live on this one.

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "../code/emt.js" as Emt

PlasmoidItem {
    id: root

    readonly property int precision: Math.max(3, Math.min(5, Plasmoid.configuration.precision))
    readonly property string form: Plasmoid.configuration.form
    property double nowMs: Date.now()

    function reading(ms) {
        if (form === "short")
            return Emt.emtFormatShort(ms, precision)
        if (form === "time")
            return Emt.emtFormatTime(ms, precision)
        return Emt.emtFormatStamp(ms, precision)
    }

    readonly property string text: reading(nowMs)
    readonly property var details: Emt.emtDescribe(nowMs)

    preferredRepresentation: compactRepresentation
    toolTipMainText: Emt.emtFormatStamp(nowMs, 5)
    toolTipSubText: details.slice(1).join("\n")

    // Redraw exactly when the last shown digit changes.
    Timer {
        id: tick
        running: true
        repeat: false
        interval: 1
        onTriggered: {
            root.nowMs = Date.now()
            interval = Emt.emtMsUntilNextTick(root.nowMs, root.precision) + 5
            restart()
        }
    }
    onPrecisionChanged: tick.restart()

    compactRepresentation: MouseArea {
        Layout.minimumWidth: label.implicitWidth + Kirigami.Units.smallSpacing * 2
        Layout.preferredWidth: Layout.minimumWidth
        onClicked: root.expanded = !root.expanded

        PlasmaComponents.Label {
            id: label
            anchors.centerIn: parent
            text: root.text
            font.features: { "tnum": 1 }
            textFormat: Text.PlainText
        }
    }

    fullRepresentation: ColumnLayout {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 16
        Layout.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Heading {
            level: 1
            text: Emt.emtFormatStamp(root.nowMs, 5)
            textFormat: Text.PlainText
        }
        Repeater {
            model: root.details.slice(1)
            PlasmaComponents.Label {
                required property string modelData
                text: modelData
                textFormat: Text.PlainText
            }
        }
        PlasmaComponents.Label {
            Layout.topMargin: Kirigami.Units.smallSpacing
            opacity: 0.7
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            text: "The year number is the week-year: it is not always the Gregorian year."
        }
    }
}
