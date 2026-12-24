// New or edit a yearly event: title, the date it repeats on every year (a Persian date for new
// events; one restored from a backup may be Gregorian), an optional start year for ages and
// counts, the reminder written into the export, and a note. The preview under the form shows
// the next dates, worked out by the core.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.gahshomar.kde

Kirigami.Dialog {
    id: dlg
    objectName: "eventDialog"
    property var ed: ({ months: [], dayNums: [], alarms: [], isNew: true })
    property var check: ({})
    property string err: ""
    property string errField: ""

    title: ed.isNew ? root.t("edNew") : root.t("edEdit")
    preferredWidth: Kirigami.Units.gridUnit * 30
    padding: Kirigami.Units.largeSpacing

    function openFor(id) {
        ed = JSON.parse(Backend.editor(id))
        titleField.text = ed.title
        monthBox.currentIndex = ed.m - 1
        dayBox.currentIndex = ed.d - 1
        yearField.text = ed.y
        alarmBox.currentIndex = ed.alarms.findIndex(a => a.a === ed.alarm)
        noteField.text = ed.note
        err = ""; errField = ""
        refresh()
        open()
        titleField.forceActiveFocus()
    }
    function draft() {
        return { id: ed.id, title: titleField.text, cal: ed.cal, m: monthBox.currentIndex + 1, d: dayBox.currentIndex + 1,
                 y: yearField.text, note: noteField.text,
                 // a reminder that is not one of the choices (from a backup) stays as it is
                 alarm: alarmBox.currentIndex >= 0 ? ed.alarms[alarmBox.currentIndex].a : ed.alarm }
    }
    function refresh() { if (ed.months.length) check = JSON.parse(Backend.editor_check(JSON.stringify(draft()))) }
    function save() {
        const r = root.act("saveEvent", draft())
        if (r.ok) { close(); root.notify(r.msg) }
        else { err = r.msg; errField = r.field; (r.field === "year" ? yearField : titleField).forceActiveFocus() }
    }

    customFooterActions: [
        Kirigami.Action { text: root.t("del"); icon.name: "edit-delete"; visible: !dlg.ed.isNew; onTriggered: { const r = root.act("deleteEvent", dlg.ed.id); dlg.close(); root.notify(r.msg) } }
    ]
    standardButtons: Kirigami.Dialog.Save | Kirigami.Dialog.Cancel
    onAccepted: {}
    Component.onCompleted: {
        const s = standardButton(Kirigami.Dialog.Save)
        if (s) { s.text = Qt.binding(() => root.t("saveB")); s.objectName = "edSave"; s.clicked.disconnect(dlg.accept); s.clicked.connect(dlg.save) }
        const c = standardButton(Kirigami.Dialog.Cancel)
        if (c) c.text = Qt.binding(() => root.t("cancel"))
    }

    ColumnLayout {
        LayoutMirroring.enabled: root.v.rtl
        LayoutMirroring.childrenInherit: true
        spacing: Kirigami.Units.largeSpacing
        Kirigami.FormLayout {
            Layout.fillWidth: true
            QQC2.TextField {
                id: titleField
                horizontalAlignment: Text.AlignLeft // mirrored in Persian, the placeholder too
                objectName: "edTitle"
                Kirigami.FormData.label: root.t("title")
                placeholderText: root.t("titleP")
                Layout.fillWidth: true
                onTextChanged: { if (dlg.errField === "title") dlg.err = ""; dlg.refresh() }
                onAccepted: dlg.save()
            }
            RowLayout {
                Kirigami.FormData.label: root.t("dateL")
                Kirigami.FormData.buddyFor: dayBox
                QQC2.ComboBox {
                    id: dayBox
                    objectName: "edDay"
                    model: dlg.ed.dayNums.slice(0, dlg.ed.months[monthBox.currentIndex]?.days ?? 31)
                    Accessible.name: root.t("year") === "سال" ? "روز" : "Day"
                    onActivated: dlg.refresh()
                }
                // The month opens a 3×4 grid, like the month button in the main window.
                QQC2.Button {
                    id: monthBox
                    objectName: "edMonth"
                    property int currentIndex: 0
                    text: dlg.ed.months[currentIndex]?.name ?? ""
                    icon.name: "arrow-down"
                    down: edMonths.opened || pressed
                    Layout.fillWidth: true
                    Accessible.name: root.t("month") + " " + text
                    onClicked: edMonths.opened ? edMonths.close() : edMonths.open()
                    MonthPopup {
                        id: edMonths
                        objectName: "edMonthPopup"
                        Component.onCompleted: root.register("edMonths", edMonths)
                        prefix: "edMonth-"
                        names: dlg.ed.months.map(m => m.name)
                        current: monthBox.currentIndex + 1
                        x: root.v.rtl ? monthBox.width - width : 0
                        y: monthBox.height + Kirigami.Units.smallSpacing
                        onPicked: m => {
                            monthBox.currentIndex = m - 1
                            const days = dlg.ed.months[m - 1].days
                            if (dayBox.currentIndex >= days) dayBox.currentIndex = days - 1
                            dlg.refresh()
                        }
                    }
                }
                QQC2.TextField {
                    id: yearField
                    horizontalAlignment: Text.AlignLeft // mirrored in Persian, the placeholder too
                    objectName: "edYear"
                    placeholderText: root.t("yearP")
                    Accessible.name: root.t("yearP")
                    maximumLength: 4
                    inputMethodHints: Qt.ImhDigitsOnly
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 4
                    onTextChanged: { if (dlg.errField === "year") dlg.err = ""; dlg.refresh() }
                }
            }
            QQC2.Label {
                text: root.t("yearH")
                font: Kirigami.Theme.smallFont
                color: Kirigami.Theme.disabledTextColor
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            QQC2.ComboBox {
                id: alarmBox
                objectName: "edAlarm"
                Kirigami.FormData.label: root.t("remind")
                model: dlg.ed.alarms
                textRole: "text"
                Layout.fillWidth: true
                onActivated: dlg.refresh()
            }
            QQC2.TextArea {
                id: noteField
                horizontalAlignment: Text.AlignLeft // mirrored in Persian, the placeholder too
                objectName: "edNote"
                Kirigami.FormData.label: root.t("noteL")
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 3.5
                wrapMode: TextEdit.Wrap
            }
        }
        Kirigami.InlineMessage {
            objectName: "edError"
            Layout.fillWidth: true
            type: Kirigami.MessageType.Error
            visible: dlg.err !== "" || dlg.check.badYear === true
            text: dlg.err !== "" ? dlg.err : (dlg.check.problem ?? "")
        }
        ColumnLayout {
            objectName: "edPreview"
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            visible: (dlg.check.next ?? "") !== ""
            QQC2.Label { text: dlg.check.next ?? ""; font.weight: Font.DemiBold; wrapMode: Text.Wrap; Layout.fillWidth: true }
            QQC2.Label { visible: text !== ""; text: dlg.check.then ?? ""; font: Kirigami.Theme.smallFont; color: Kirigami.Theme.disabledTextColor; wrapMode: Text.Wrap; Layout.fillWidth: true }
            QQC2.Label { visible: text !== ""; text: dlg.check.clamp ?? ""; font: Kirigami.Theme.smallFont; color: Kirigami.Theme.disabledTextColor; wrapMode: Text.Wrap; Layout.fillWidth: true }
        }
    }
}
