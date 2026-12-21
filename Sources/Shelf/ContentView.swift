import SwiftUI
import AppKit

extension Notification.Name {
    static let shelfOpenSettings = Notification.Name("ShelfOpenSettings")
}

struct ContentView: View {
    @EnvironmentObject var store: ShelfStore
    @Environment(\.openWindow) private var openWindow
    @ObservedObject private var settings = ShelfSettings.shared

    @State private var selection: Set<UUID> = []
    @State private var tagFilter: ShelfTag?
    @State private var showAddLink = false
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    private var currentModule: ShelfModule? { store.module(with: store.selectedModuleID) }
    private var itemCount: Int {
        guard let id = store.selectedModuleID else { return 0 }
        return store.itemCounts()[id] ?? 0
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView()
                .frame(minWidth: 186)
                .navigationSplitViewColumnWidth(min: 186, ideal: ShelfMetrics.sidebarWidth, max: 320)
        } detail: {
            HSplitView {
                FileAreaView(selection: $selection, tagFilter: $tagFilter)
                    .frame(minWidth: 400, idealWidth: 580)

                if settings.showInspector {
                    InspectorView(settings: settings, selection: $selection)
                        .frame(minWidth: ShelfMetrics.inspectorMinWidth,
                               idealWidth: 300,
                               maxWidth: ShelfMetrics.inspectorMaxWidth)
                        .transition(.asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.18), value: settings.showInspector)
        }
        .sheet(isPresented: $showAddLink) {
            AddLinkSheet(moduleID: store.selectedModuleID)
                .environmentObject(store)
        }
        .searchable(text: $store.searchText,
                    placement: .toolbar,
                    prompt: "搜索当前模块的文件或备注")
        .frame(minWidth: 860, minHeight: 520)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                HStack(spacing: 8) {
                    if let m = currentModule {
                        moduleBadge(m)
                    } else {
                        Text("Shelf")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            ToolbarItem(placement: .automatic) {
                Button {
                    showAddLink = true
                } label: {
                    Image(systemName: "link.badge.plus")
                        .font(.system(size: 13))
                }
                .disabled(store.selectedModuleID == nil)
                .help("添加链接到当前模块")
            }

            ToolbarItem(placement: .automatic) {
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { settings.showInspector.toggle() }
                } label: {
                    Image(systemName: settings.showInspector ? "sidebar.right" : "rectangle.split.3x1")
                        .font(.system(size: 13))
                }
                .help(settings.showInspector ? "隐藏右侧面板" : "显示右侧面板")
            }

            ToolbarItem(placement: .automatic) {
                Button {
                    openWindow(id: "settings")
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13))
                }
                .keyboardShortcut(",", modifiers: .command)
                .help("偏好设置")
            }
        }
        .background(WindowAccessor { window in
            configure(window)
        })
        .onAppear {
            AppState.shared.openMainWindow = { openWindow(id: "main") }
        }
        .onChange(of: store.selectedModuleID) {
            selection = []
            tagFilter = nil
            store.searchText = ""
        }
        .onReceive(NotificationCenter.default.publisher(for: .shelfSelectModule)) { note in
            if let id = note.object as? UUID { store.selectedModuleID = id }
        }
        .onReceive(NotificationCenter.default.publisher(for: .shelfOpenSettings)) { _ in
            openWindow(id: "settings")
        }
    }

    private func configure(_ window: NSWindow) {
        AppState.shared.mainWindow = window
        guard !window.identifierRaw.contains("configured") else { return }
        window.identifierRaw += "configured"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 860, height: 520)
        window.backgroundColor = NSColor.windowBackgroundColor
    }

    /// 自绘的模块徽章：模块图标 + 名字 + 计数
    /// 颜色用模块的 border/background（用户可自定义），不再被系统 toolbar 自动套 chrome
    @ViewBuilder
    private func moduleBadge(_ m: ShelfModule) -> some View {
        HStack(spacing: 7) {
            Image(systemName: m.symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(m.accent.gradient,
                            in: RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                .shadow(color: m.accent.opacity(0.35), radius: 2, y: 1)

            Text(m.name)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)

            Text("\(itemCount)")
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.spring(response: 0.3, dampingFraction: 0.85), value: itemCount)
                .foregroundStyle(m.accent)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(
                    Capsule().fill(m.borderColor.opacity(0.35))
                )
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule().fill(m.backgroundColor)
        )
        .overlay(
            Capsule().strokeBorder(m.borderColor.opacity(0.6), lineWidth: 0.75)
        )
        .shadow(color: m.borderColor.opacity(0.18), radius: 4, y: 1)
    }
}

private extension NSWindow {
    var identifierRaw: String {
        get { (identifier?.rawValue) ?? "" }
        set { identifier = NSUserInterfaceItemIdentifier(newValue) }
    }
}


// MARK: - 添加链接

private struct AddLinkSheet: View {
    @EnvironmentObject var store: ShelfStore
    @Environment(\.dismiss) private var dismiss

    let moduleID: UUID?

    @State private var urlString = ""
    @State private var name = ""
    @State private var clipboardFilled = false
    @FocusState private var urlFocused: Bool

    private var normalizedURL: URL? {
        var t = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if !t.lowercased().hasPrefix("http://") && !t.lowercased().hasPrefix("https://") {
            t = "https://" + t
        }
        return URL(string: t)
    }

    private var isValid: Bool { normalizedURL != nil }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "link.badge.plus")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(Color.accentColor.gradient,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .shadow(color: .accentColor.opacity(0.35), radius: 8, y: 3)

                VStack(alignment: .leading, spacing: 3) {
                    Text("添加链接")
                        .font(.system(size: 16, weight: .semibold))
                    if let m = store.module(with: moduleID) {
                        Text("将添加到「\(m.name)」")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            .padding(16)

            ShelfDivider()

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("链接地址")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    TextField("粘贴链接，或输入 github.com/…（自动补 https://）", text: $urlString)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13))
                        .focused($urlFocused)
                    if !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                       normalizedURL == nil {
                        Text("链接格式不正确，检查一下再试")
                            .font(.system(size: 11))
                            .foregroundStyle(.red)
                            .transition(.opacity)
                    } else if let url = normalizedURL {
                        Text(url.absoluteString)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.15), value: normalizedURL?.absoluteString)

                VStack(alignment: .leading, spacing: 6) {
                    Text("名称")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    TextField("留空则自动命名", text: $name)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13))
                }

                if clipboardFilled {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9))
                        Text("已从剪贴板自动填入")
                            .font(.system(size: 11))
                    }
                    .foregroundStyle(.purple)
                }
            }
            .padding(16)

            Spacer()

            ShelfDivider()

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("添加") {
                    guard let moduleID else { return }
                    _ = store.addLink(urlString, to: moduleID, name: name)
                    dismiss()
                }
                .buttonStyle(AccentButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(!isValid || moduleID == nil)
            }
            .padding(16)
        }
        .frame(width: 420, height: 330)
        .onAppear {
            fillFromClipboard()
            // 打开即可输入/粘贴，少一次点击
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { urlFocused = true }
        }
    }

    /// 剪贴板里有链接时自动填入
    private func fillFromClipboard() {
        guard urlString.isEmpty,
              let text = NSPasteboard.general.string(forType: .string) else { return }
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.lowercased().hasPrefix("http://") && !t.lowercased().hasPrefix("https://") {
            t = "https://" + t
        }
        guard let url = URL(string: t),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else { return }
        urlString = url.absoluteString
        clipboardFilled = true
    }
}
