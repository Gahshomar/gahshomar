use cxx_qt_build::{CxxQtBuilder, QmlModule};

const QML: &[&str] = &[
    "qml/Main.qml",
    "qml/TopBar.qml",
    "qml/MonthHead.qml",
    "qml/MonthGrid.qml",
    "qml/MonthPopup.qml",
    "qml/DayColumn.qml",
    "qml/PinsTable.qml",
    "qml/EventDialog.qml",
    "qml/ExportDialog.qml",
    "qml/SettingsDialog.qml",
    "qml/Tour.qml",
    "qml/TourFrame.qml",
    "qml/Driver.qml",
];

fn main() {
    for f in QML {
        println!("cargo:rerun-if-changed={f}");
    }
    println!("cargo:rerun-if-changed=src/start.cpp");
    println!("cargo:rerun-if-changed=src/runner.cpp");
    CxxQtBuilder::new_qml_module(QmlModule::new("org.gahshomar.kde").qml_files(QML.iter().copied()))
        .qt_module("Gui")
        .qt_module("DBus")
        .qt_module("Widgets")
        .qt_module("Quick")
        .qt_module("QuickControls2")
        .files(["src/bridge.rs"])
        .cpp_file("src/start.cpp")
        .cpp_file("src/runner.cpp")
        .build();
}
