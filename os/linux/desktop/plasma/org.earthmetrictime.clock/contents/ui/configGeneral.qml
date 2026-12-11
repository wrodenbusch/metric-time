// Settings page of the Earth Metric Time applet (Plasma 6).  Passes qmllint; never opened. See ../../../../STATUS.md
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_precision: precisionSpin.value
    property string cfg_form

    Kirigami.FormLayout {
        QQC2.ComboBox {
            id: formCombo
            Kirigami.FormData.label: "Show:"
            textRole: "text"
            valueRole: "value"
            model: [
                { text: "Stamp: 2026@346.534", value: "stamp" },
                { text: "Short stamp: @346.534", value: "short" },
                { text: "Time alone: 534emt", value: "time" }
            ]
            Component.onCompleted: currentIndex = Math.max(0, indexOfValue(cfg_form))
            onActivated: cfg_form = currentValue
        }
        QQC2.SpinBox {
            id: precisionSpin
            Kirigami.FormData.label: "Fraction digits:"
            from: 3
            to: 5
        }
        QQC2.Label {
            text: "3 changes every 86.4 s; 5 is where a seconds hand would be."
            opacity: 0.7
        }
    }
}
