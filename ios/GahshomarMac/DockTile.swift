import AppKit
import GahshomarKit
import SwiftUI

/// While the app runs, its Dock icon is a calendar page with today's Persian month and day, like
/// Calendar's own. (macOS keeps the icon of an app that is not running as it is in the bundle.)
enum DockTile {
    @MainActor
    static func update(_ model: AppModel) {
        let f = model.fmt
        let p = (try? ymdOf(iso: model.today, calendar: .persian)) ?? Ymd(year: 1405, month: 1, day: 1)
        let tile = NSApp.dockTile
        let view = NSHostingView(rootView: DockTileView(month: f.monthName(.persian, Int(p.month)), day: f.num(Int(p.day)),
                                                       fa: model.prefs.lang == .fa))
        view.frame = NSRect(origin: .zero, size: tile.size)
        tile.contentView = view
        tile.display()
    }
}

struct DockTileView: View {
    let month: String
    let day: String
    let fa: Bool

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let body = s * 0.805 // Apple's icon grid: the shape is 824 of 1024
            ZStack {
                RoundedRectangle(cornerRadius: body * 0.225, style: .continuous)
                    .fill(Color(nsColor: .windowBackgroundColor))
                    .shadow(color: .black.opacity(0.3), radius: s * 0.015, y: s * 0.01)
                VStack(spacing: 0) {
                    Text(fa ? month : month.uppercased())
                        .font(.system(size: body * 0.17, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(day)
                        .font(.system(size: body * 0.5, weight: .regular))
                        .foregroundStyle(Color(nsColor: .labelColor))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .padding(body * 0.08)
            }
            .frame(width: body, height: body)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
