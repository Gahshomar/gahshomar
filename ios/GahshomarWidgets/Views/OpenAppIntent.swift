import AppIntents

/// Opens Gahshomar (the Control Center control's action). Built into the app and the widgets, as
/// iOS needs for an intent that opens the app.
struct OpenGahshomarIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Gahshomar"
    static let openAppWhenRun = true
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult { .result() }
}
