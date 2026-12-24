import GahshomarKit
import SwiftUI

/// The picture beside an event in the iPhone's search: its own Persian day and month.
struct SearchPicture: View {
    let day: String, month: String

    var body: some View {
        VStack(spacing: 0) {
            Text(month).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.accentColor)
                .lineLimit(1).minimumScaleFactor(0.5)
            Text(day).font(.system(size: 30)).foregroundStyle(.black)
        }
        .padding(.horizontal, 3)
        .frame(width: 60, height: 60)
        .background(.white)
        .environment(\.colorScheme, .light)
    }

    @MainActor
    static func png(_ iso: String, _ f: Fmt) -> Data? {
        guard let p = try? ymdOf(iso: iso, calendar: .persian) else { return nil }
        let drawn = ImageRenderer(content: SearchPicture(day: f.num(Int(p.day)), month: f.monthName(.persian, Int(p.month))))
        drawn.scale = 3
        return drawn.uiImage?.pngData()
    }
}
