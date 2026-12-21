import SwiftUI
import AppKit

extension Notification.Name {
    static let shelfFocusNote = Notification.Name("ShelfFocusNoteEditor")
}

// MARK: - 右侧面板（文件详情）

struct InspectorView: View {
    @ObservedObject var settings: ShelfSettings
    @Binding var selection: Set<UUID>

    var body: some View {
        DetailPanel(selection: $selection)
            .background(settings.appBackground)
    }
}
