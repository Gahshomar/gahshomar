// Settings: Plasma's own configuration window (Kirigami Addons ConfigurationView) with two
// pages: General (language, first day of the week, month names, occasions, tour) and Your
// Events (backups). The settings are shared with the GTK app.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.gahshomar.kde
import org.kde.kirigamiaddons.settings as KirigamiSettings

KirigamiSettings.ConfigurationView {
    id: view
    window: root
    title: root.t("settings")
    function openDialog(page) { open(page || "general") }

    modules: [
        KirigamiSettings.ConfigurationModule {
            moduleId: "general"
            text: root.t("general")
            icon.name: "configure"
            page: () => view.generalPage
        },
        KirigamiSettings.ConfigurationModule {
            moduleId: "events"
            text: root.t("bk")
            icon.name: "view-calendar"
            page: () => view.eventsPage
        }
    ]

    readonly property Component generalPage: Component {
        Kirigami.ScrollablePage {
            objectName: "settingsGeneral"
            title: root.t("general")
            LayoutMirroring.enabled: root.v.rtl
            LayoutMirroring.childrenInherit: true
            Kirigami.FormLayout {
                QQC2.ComboBox {
                    objectName: "prefLang"
                    Kirigami.FormData.label: root.t("lang")
                    model: [{ k: "fa", t: "فارسی" }, { k: "en", t: "English" }]
                    textRole: "t"
                    valueRole: "k"
                    currentIndex: root.v.prefs.lang === "fa" ? 0 : 1
                    onActivated: root.act("setPref", { key: "lang", value: currentValue })
                }
                QQC2.ComboBox {
                    objectName: "prefWeek"
                    Kirigami.FormData.label: root.t("week")
                    model: root.v.weekChoices
                    textRole: "text"
                    valueRole: "key"
                    currentIndex: root.v.weekChoices.findIndex(w => w.key === root.v.prefs.weekStart)
                    onActivated: root.act("setPref", { key: "weekStart", value: currentValue })
                }
                QQC2.RadioButton {
                    objectName: "prefNamesIr"
                    Kirigami.FormData.label: root.t("names")
                    text: root.t("nIr")
                    checked: root.v.prefs.monthNames === "iranian"
                    onToggled: if (checked) root.act("setPref", { key: "monthNames", value: "iranian" })
                }
                QQC2.RadioButton {
                    objectName: "prefNamesAf"
                    text: root.t("nAf")
                    checked: root.v.prefs.monthNames === "afghan"
                    onToggled: if (checked) root.act("setPref", { key: "monthNames", value: "afghan" })
                }
                QQC2.CheckBox {
                    objectName: "prefOccasions"
                    Kirigami.FormData.label: root.t("show")
                    text: root.t("occasions")
                    checked: root.v.prefs.occasions
                    onToggled: root.act("setPref", { key: "occasions", value: checked })
                }
                Kirigami.Separator { Kirigami.FormData.isSection: true }
                QQC2.Button {
                    objectName: "prefTour"
                    Kirigami.FormData.label: root.t("help")
                    text: root.t("tourAgain")
                    icon.name: "help-hint"
                    onClicked: { view.configViewItem?.close?.(); tour.begin() }
                }
            }
        }
    }

    readonly property Component eventsPage: Component {
        Kirigami.ScrollablePage {
            objectName: "settingsEvents"
            title: root.t("bk")
            LayoutMirroring.enabled: root.v.rtl
            LayoutMirroring.childrenInherit: true
            Kirigami.FormLayout {
                RowLayout {
                    Kirigami.FormData.label: root.t("bkL")
                    QQC2.Button { objectName: "bkSave"; text: root.t("bkSave"); icon.name: "document-save"; onClicked: saveDlg.open() }
                    QQC2.Button { objectName: "bkLoad"; text: root.t("bkLoad"); icon.name: "document-revert"; onClicked: openDlg.open() }
                }
                QQC2.Label {
                    text: root.t("bkNote")
                    wrapMode: Text.Wrap
                    font: Kirigami.Theme.smallFont
                    color: Kirigami.Theme.disabledTextColor
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 20
                }
            }
            FileDialog {
                id: saveDlg
                fileMode: FileDialog.SaveFile
                defaultSuffix: "json"
                nameFilters: [root.t("jsonFilter")]
                onAccepted: root.notify(Backend.backup_save(selectedFile) || root.t("saved"))
            }
            FileDialog {
                id: openDlg
                fileMode: FileDialog.OpenFile
                nameFilters: [root.t("jsonFilter")]
                onAccepted: root.notify(JSON.parse(Backend.backup_restore(selectedFile)).msg)
            }
        }
    }
}
