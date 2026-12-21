import Foundation

// MARK: - 模块文件清单（HTML 表格）

/// 给「整个模块」生成一份 HTML 文件清单：每一行是一个文件，含完整地址（可点击打开）。
/// 生成到 ~/Library/Application Support/Shelf/Lists/<模块名>.html，返回该文件地址。
@MainActor
extension ShelfStore {

    func manifestURL(for module: ShelfModule) -> URL? {
        let fm = FileManager.default
        guard let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("Shelf/Lists", isDirectory: true)
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch { return nil }

        let safe = module.name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let file = dir.appendingPathComponent((safe.isEmpty ? "未命名" : safe) + ".html")

        let list = items
            .filter { $0.moduleID == module.id }
            .sorted { $0.fileName.localizedCaseInsensitiveCompare($1.fileName) == .orderedAscending }

        let html = manifestHTML(module: module, list: list)
        do {
            try html.write(to: file, atomically: true, encoding: .utf8)
        } catch { return nil }
        return file
    }

    private func manifestHTML(module: ShelfModule, list: [ShelfItem]) -> String {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;")
             .replacingOccurrences(of: "<", with: "&lt;")
             .replacingOccurrences(of: ">", with: "&gt;")
             .replacingOccurrences(of: "\"", with: "&quot;")
        }

        let accent = module.accentHex
        var rows = ""
        for item in list {
            let name = esc(item.fileName)
            let note = esc(item.note.isEmpty ? "—" : item.note)
            let tag = item.tag == .none ? "—" : esc(item.tag.label)
            let added = esc(item.dateAdded.formatted(date: .abbreviated, time: .shortened))

            let addrCell: String
            if item.isWebLink {
                let u = esc(item.urlString ?? "")
                addrCell = "<a href=\"\(u)\" target=\"_blank\">\(u)</a>"
            } else if let url = item.resolvedURL() {
                let u = esc(url.absoluteString)
                addrCell = "<a href=\"\(u)\">\(esc(url.path))</a>"
            } else {
                addrCell = "<span class=\"missing\">原文件已丢失</span>"
            }

            rows += """
            <tr>
              <td class="name">\(name)</td>
              <td class="path">\(addrCell)</td>
              <td class="note">\(note)</td>
              <td class="tag">\(tag)</td>
              <td class="date">\(added)</td>
            </tr>

            """
        }

        if list.isEmpty {
            rows = "<tr><td colspan=\"5\" class=\"empty\">这个模块里还没有文件</td></tr>"
        }

        let generated = Date().formatted(date: .abbreviated, time: .shortened)

        return """
        <!DOCTYPE html>
        <html lang="zh-CN">
        <head>
        <meta charset="UTF-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <title>\(esc(module.name)) · 文件清单</title>
        <style>
          :root { color-scheme: light dark; --accent: \(accent); }
          * { margin: 0; padding: 0; box-sizing: border-box; }
          body {
            font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", sans-serif;
            background: #f5f5f7; color: #1d1d1f; -webkit-font-smoothing: antialiased;
          }
          .wrap { max-width: 1080px; margin: 0 auto; padding: 48px 24px 64px; }
          h1 { font-size: 32px; font-weight: 600; letter-spacing: -.02em; margin-bottom: 6px; }
          .sub { color: #6e6e73; font-size: 14px; margin-bottom: 24px; }
          .sub b { color: var(--accent); font-weight: 600; }
          table {
            width: 100%; border-collapse: collapse; background: #fff;
            border-radius: 18px; overflow: hidden;
            box-shadow: 0 1px 2px rgba(0,0,0,.04), 0 8px 24px rgba(0,0,0,.04);
          }
          th {
            font-size: 12px; font-weight: 600; color: #6e6e73; text-align: left;
            padding: 12px 16px; border-bottom: 1px solid rgba(0,0,0,.08);
            white-space: nowrap;
          }
          td {
            padding: 12px 16px; border-bottom: 1px solid rgba(0,0,0,.06);
            font-size: 13px; vertical-align: top;
          }
          tr:last-child td { border-bottom: 0; }
          td.name { font-weight: 500; min-width: 140px; }
          td.path {
            font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
            font-size: 12px; word-break: break-all; user-select: all; min-width: 320px;
          }
          td.note { color: #6e6e73; max-width: 220px; }
          td.tag, td.date { color: #6e6e73; white-space: nowrap; }
          a { color: #0066cc; text-decoration: none; }
          a:hover { text-decoration: underline; }
          .missing { color: #ff3b30; font-weight: 500; }
          .empty { text-align: center; color: #6e6e73; padding: 36px; }
          @media (prefers-color-scheme: dark) {
            body { background: #000; color: #f5f5f7; }
            .sub, th, td.note, td.tag, td.date { color: #98989d; }
            table { background: #1c1c1e; box-shadow: none; }
            th, td { border-color: rgba(255,255,255,.1); }
            a { color: #2997ff; }
          }
        </style>
        </head>
        <body>
        <div class="wrap">
          <h1>\(esc(module.name)) · 文件清单</h1>
          <p class="sub">共 <b>\(list.count)</b> 项 · 生成于 \(generated) · 地址可点击打开</p>
          <table>
            <thead>
              <tr><th>名称</th><th>地址</th><th>备注</th><th>标签</th><th>加入时间</th></tr>
            </thead>
            <tbody>
        \(rows)
            </tbody>
          </table>
        </div>
        </body>
        </html>
        """
    }
}
