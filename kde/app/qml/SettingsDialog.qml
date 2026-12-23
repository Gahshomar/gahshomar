// Settings: Plasma's own configuration window (Kirigami Addons ConfigurationView) with three
// pages: General (language, first day of the week, month names, occasions, tour), Your
// Events (backups) and About. The settings are shared with the GTK app.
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
        },
        KirigamiSettings.ConfigurationModule {
            moduleId: "about"
            text: root.t("about")
            icon.name: "help-about"
            page: () => view.aboutPage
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

    readonly property Component aboutPage: Component {
        Kirigami.ScrollablePage {
            objectName: "settingsAbout"
            title: root.t("about")
            LayoutMirroring.enabled: root.v.rtl
            LayoutMirroring.childrenInherit: true
            ColumnLayout {
                spacing: Kirigami.Units.largeSpacing
                component Line: QQC2.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    textFormat: Text.StyledText
                    onLinkActivated: (link) => Qt.openUrlExternally(link)
                    HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
                }
                Kirigami.Icon {
                    source: "org.gahshomar.Gahshomar"
                    fallback: "view-calendar"
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: Kirigami.Units.gridUnit
                    implicitWidth: Kirigami.Units.iconSizes.enormous
                    implicitHeight: implicitWidth
                }
                Kirigami.Heading { text: root.t("app"); wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; Layout.fillWidth: true }
                Line { text: root.v.version; color: Kirigami.Theme.disabledTextColor }
                Line { text: root.t("aboutB") }
                Line { text: "<a href=\"https://gahshomar.org\">gahshomar.org</a>" }
                Line { text: root.t("aboutCode") }
                Line {
                    objectName: "iconCredit"
                    text: root.t("aboutIcon").replace("{0}", "<a href=\"https://snwh.org/moka\">Moka Icons</a>")
                                             .replace("{1}", "<a href=\"https://creativecommons.org/licenses/by-sa/4.0/\">CC BY-SA 4.0</a>")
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
