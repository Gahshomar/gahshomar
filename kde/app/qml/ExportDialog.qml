// Add to my calendar: pick events, how many years, reminders; the core writes one all-day
// event per year (a calendar app cannot repeat on a Persian date). Saved with Plasma's own
// file dialog.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigami.dialogs as KDialogs
import org.gahshomar.kde

Kirigami.Dialog {
    id: dlg
    objectName: "exportDialog"
    property var info: ({ events: [], years: [], defaultYears: 20 })
    property var picked: []
    title: root.t("xH")
    preferredWidth: Kirigami.Units.gridUnit * 30
    // Kirigami's own header, with a title that wraps on a narrow window instead of being cut.
    header: KDialogs.DialogHeader {
        dialog: dlg
        contentItem: RowLayout {
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Heading { objectName: "xTitle"; text: dlg.title; wrapMode: Text.Wrap; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
            QQC2.ToolButton {
                Layout.alignment: Qt.AlignRight | Qt.AlignTop
                icon.name: hovered ? "window-close" : "window-close-symbolic"
                text: root.t("xClose")
                display: QQC2.AbstractButton.IconOnly
                onClicked: dlg.close()
            }
        }
    }
    padding: Kirigami.Units.largeSpacing

    function openDialog() {
        info = JSON.parse(Backend.export_info())
        picked = info.events.map(e => e.id)
        yearsBox.currentIndex = info.years.findIndex(y => y.y === info.defaultYears)
        reminders.checked = true
        open()
    }
    function arg() { return JSON.stringify({ ids: picked, years: info.years[yearsBox.currentIndex]?.y ?? 20, reminders: reminders.checked }) }
    readonly property string summary: { picked; yearsBox.currentIndex; reminders.checked; return info.events ? Backend.export_summary(arg()) : "" }

    customFooterActions: [
        Kirigami.Action {
            text: root.t("xSave"); icon.name: "document-save"; enabled: dlg.picked.length > 0
            onTriggered: saveDlg.open()
        },
        Kirigami.Action { text: root.t("xClose"); icon.name: "dialog-close"; onTriggered: dlg.close() }
    ]

    FileDialog {
        id: saveDlg
        objectName: "icsFileDialog"
        fileMode: FileDialog.SaveFile
        defaultSuffix: "ics"
        nameFilters: [root.t("icsFilter")]
        onAccepted: { const e = Backend.export_save(selectedFile, dlg.arg()); root.notify(e || root.t("saved")) }
    }

    ColumnLayout {
        LayoutMirroring.enabled: root.v.rtl
        LayoutMirroring.childrenInherit: true
        spacing: Kirigami.Units.largeSpacing
        QQC2.Label { text: root.t("xIntro"); wrapMode: Text.Wrap; Layout.fillWidth: true; color: Kirigami.Theme.disabledTextColor }
        Kirigami.Heading { level: 5; text: root.t("xEv") }
        QQC2.Frame {
            Layout.fillWidth: true
            Kirigami.Theme.colorSet: Kirigami.Theme.View
            Kirigami.Theme.inherit: false
            ColumnLayout {
                width: parent.width
                Repeater {
                    model: dlg.info.events
                    QQC2.CheckBox {
                        required property var modelData
                        objectName: "xEv-" + modelData.id
                        Layout.fillWidth: true
                        checked: dlg.picked.includes(modelData.id)
                        onToggled: dlg.picked = checked ? dlg.picked.concat([modelData.id]) : dlg.picked.filter(i => i !== modelData.id)
                        contentItem: RowLayout {
                            spacing: Kirigami.Units.smallSpacing
                            Item { width: Kirigami.Units.gridUnit * 1.2 } // the box
                            Rectangle { width: 8; height: 8; radius: 4; color: parent.parent.modelData.color }
                            // the name, and how it repeats under it: both wrap rather than being cut
                            ColumnLayout {
                                spacing: 0
                                Layout.fillWidth: true
                                QQC2.Label { objectName: "xEvTitle"; text: parent.parent.parent.modelData.title; font.weight: Font.DemiBold; wrapMode: Text.Wrap; Layout.fillWidth: true }
                                QQC2.Label { objectName: "xEvEvery"; text: parent.parent.parent.modelData.every; color: Kirigami.Theme.disabledTextColor; wrapMode: Text.Wrap; Layout.fillWidth: true }
                            }
                        }
                    }
                }
                QQC2.Label { visible: dlg.info.events.length === 0; text: root.t("xNone"); color: Kirigami.Theme.disabledTextColor }
            }
        }
        RowLayout {
            QQC2.Label { text: root.t("xYears"); Layout.fillWidth: true }
            QQC2.ComboBox { id: yearsBox; objectName: "xYears"; model: dlg.info.years; textRole: "text" }
        }
        QQC2.CheckBox { id: reminders; objectName: "xAl"; text: root.t("xAl") }
        QQC2.Label { objectName: "xSum"; text: dlg.summary; font.weight: Font.DemiBold; wrapMode: Text.Wrap; Layout.fillWidth: true }
        QQC2.Label {
            textFormat: Text.StyledText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            font: Kirigami.Theme.smallFont
            text: [1, 2, 3, 4].map(i => (root.v.lang === "fa" ? "۰۱۲۳۴۵۶۷۸۹"[i] : i) + ". " + root.t("xStep" + i)).join("<br>")
        }
    }
}
