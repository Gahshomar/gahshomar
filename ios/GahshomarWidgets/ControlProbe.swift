#if DEBUG
import GahshomarKit
import SwiftUI
import WidgetKit

// To be removed: in Control Center our control had an empty icon (iOS 18.5 simulator, 24 December
// 2026), although the same symbol shows inside the app. These controls, only in test builds, draw the
// icon in different ways side by side, so that one run of testControlCenter shows which ones appear.

@available(iOS 18.0, *)
struct ProbeControls: WidgetBundle {
    var body: some Widget {
        SystemProbe()
        MediumProbe()
        MediumPlainProbe()
        WeightsProbe()
        LayersProbe()
        IconProbe()
    }
}

@available(iOS 18.0, *)
private func probe(_ name: String, @ViewBuilder _ label: @escaping () -> some View) -> some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: "org.gahshomar.probe." + name) {
        ControlWidgetButton(action: OpenGahshomarIntent()) { label() }
    }
    .displayName(LocalizedStringResource(stringLiteral: name))
}

/// Apple's own symbol.
@available(iOS 18.0, *)
struct SystemProbe: ControlWidget {
    var body: some ControlWidgetConfiguration { probe("A system") { Label("3 Farvardin", systemImage: "3.square") } }
}

/// One weight in the medium scale, as in the build with the empty icon.
@available(iOS 18.0, *)
struct MediumProbe: ControlWidget {
    var body: some ControlWidgetConfiguration { probe("B medium") { Label("3 Farvardin", image: "probe-medium") } }
}

/// The same, marked as one colour.
@available(iOS 18.0, *)
struct MediumPlainProbe: ControlWidget {
    var body: some ControlWidgetConfiguration { probe("C plain") { Label("3 Farvardin", image: "probe-medium-plain") } }
}

/// Three weights, not marked.
@available(iOS 18.0, *)
struct WeightsProbe: ControlWidget {
    var body: some ControlWidgetConfiguration { probe("D weights") { Label("3 Farvardin", image: "probe-weights") } }
}

/// Three weights, marked as layers of one colour.
@available(iOS 18.0, *)
struct LayersProbe: ControlWidget {
    var body: some ControlWidgetConfiguration { probe("E layers") { Label("3 Farvardin", image: "probe-layers") } }
}

/// The control's own kind of symbol, without a value provider and with no title.
@available(iOS 18.0, *)
struct IconProbe: ControlWidget {
    var body: some ControlWidgetConfiguration {
        probe("F icon") { Image("date-en-iranian-01-03").accessibilityLabel("3 Farvardin") }
    }
}
#endif
