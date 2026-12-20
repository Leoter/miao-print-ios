import Foundation
import UIKit
import WebKit

struct MarkdownTemplate: Identifiable {
    let id = UUID()
    let title: String
    let icon: String
    let content: String

    static let presets: [MarkdownTemplate] = [
        MarkdownTemplate(
            title: "待办清单",
            icon: "checklist",
            content: """
            # 今日待办

            - [ ] 整理桌面与快递单
            - [ ] 回复重要消息
            - [x] 连接 MiaoPrint 免登录打印
            - [ ] 晚上记得带钥匙

            ---
            > 专注当下，一次完成一件事。
            """
        ),
        MarkdownTemplate(
            title: "购物清单",
            icon: "cart",
            content: """
            # 超市采购单

            | 商品 | 数量 | 备注 |
            | --- | :---: | --- |
            | 鲜牛奶 | 2 盒 | 无糖 |
            | 鸡蛋 | 1 盒 | 12 枚装 |
            | 西红柿 | 4 个 | 挑硬一点 |
            | 热敏纸卷 | 3 卷 | 57×30mm |

            - [ ] 带环保购物袋
            """
        ),
        MarkdownTemplate(
            title: "会议便签",
            icon: "doc.text",
            content: """
            ## 项目进度速记

            **主题**：本周迭代收尾
            **要点**：
            1. 确认蓝牙协议稳定连接
            2. 补齐 `Markdown` 与表格渲染
            3. 周五前完成真机实测

            ```
            状态: 正常推进
            优先级: P0
            ```
            """
        ),
        MarkdownTemplate(
            title: "排版测试",
            icon: "textformat",
            content: """
            # MiaoPrint 排版自检

            ## 二级标题 · 300 DPI
            常规正文：**加粗文本**、*斜体*、~~删除线~~ 与 `行内代码`。

            - [x] 待办已勾选样式
            - [ ] 待办未勾选样式

            | 项 | 参数 |
            | --- | --- |
            | 分辨率 | 576 px (300dpi) |
            | 模式 | 纯离线 BLE 直连 |

            > 热敏纸高对比黑白排版，边缘锐利清晰。
            """
        )
    ]
}

struct MarkdownStyleOptions: Equatable {
    var fontSize: Double = 28
    var lineHeight: Double = 1.45
    var horizontalPadding: Double = 22
    var showHeaderTimestamp: Bool = false
    var showReceiptBorder: Bool = false
}

/// Offline pure-Swift GFM Markdown -> Thermal-optimized HTML converter.
enum MarkdownHTMLConverter {
    static func buildDocument(markdown: String, widthPx: Int, style: MarkdownStyleOptions) -> String {
        let bodyHTML = parseBlocks(markdown)
        let headerHTML: String
        if style.showHeaderTimestamp {
            let df = DateFormatter()
            df.dateFormat = "yyyy-MM-dd HH:mm"
            headerHTML = "<div class=\"meta-bar\"><span>MiaoPrint</span><span>\(df.string(from: Date()))</span></div>"
        } else {
            headerHTML = ""
        }

        let borderCSS = style.showReceiptBorder
            ? "border: 3px solid #000; border-radius: 10px; margin: 12px; padding: \(Int(style.horizontalPadding))px;"
            : "padding: 18px \(Int(style.horizontalPadding))px 22px \(Int(style.horizontalPadding))px;"

        let scaleFactor = Double(widthPx) / 576.0
        let fs = max(14, Int(round(style.fontSize * scaleFactor)))
        let codeFs = max(12, Int(round(Double(fs) * 0.86)))

        return """
        <!doctype html>
        <html lang="zh-CN">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=\(widthPx), initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
        <style>
          * { box-sizing: border-box; -webkit-font-smoothing: none; }
          html, body {
            margin: 0;
            padding: 0;
            width: \(widthPx)px;
            background: #ffffff;
            color: #000000;
            font-family: "PingFang SC", -apple-system, "Hiragino Sans GB", "Helvetica Neue", sans-serif;
            font-size: \(fs)px;
            line-height: \(String(format: "%.2f", style.lineHeight));
            word-wrap: break-word;
            overflow-wrap: break-word;
          }
          .paper {
            width: 100%;
            \(borderCSS)
          }
          .meta-bar {
            display: flex;
            justify-content: space-between;
            font-size: \(max(12, Int(Double(fs) * 0.72)))px;
            font-weight: 600;
            border-bottom: 2px dashed #000;
            padding-bottom: 8px;
            margin-bottom: 14px;
          }
          h1, h2, h3, h4, h5, h6 {
            margin: 0.55em 0 0.35em 0;
            font-weight: 800;
            line-height: 1.25;
            color: #000;
          }
          h1 { font-size: 1.5em; border-bottom: 3px solid #000; padding-bottom: 6px; }
          h2 { font-size: 1.28em; border-bottom: 2px solid #000; padding-bottom: 4px; }
          h3 { font-size: 1.12em; }
          h1:first-child, h2:first-child, h3:first-child, p:first-child { margin-top: 0; }
          p { margin: 0.45em 0; }
          ul, ol { margin: 0.4em 0; padding-left: 1.35em; }
          li { margin: 0.22em 0; }
          ul.task-list { list-style: none; padding-left: 0.1em; }
          li.task-item { display: flex; align-items: flex-start; gap: 0.4em; }
          .checkbox {
            display: inline-flex;
            align-items: center;
            justify-content: center;
            width: 1.02em;
            height: 1.02em;
            margin-top: 0.18em;
            border: 2.5px solid #000;
            border-radius: 4px;
            font-size: 0.85em;
            font-weight: 900;
            flex-shrink: 0;
          }
          .checkbox.checked {
            background: #000;
            color: #fff;
          }
          .task-done { text-decoration: line-through; }
          blockquote {
            margin: 0.55em 0;
            padding: 0.25em 0 0.25em 0.75em;
            border-left: 6px solid #000;
            font-weight: 600;
          }
          code {
            font-family: "Menlo", "SF Mono", monospace;
            font-size: \(codeFs)px;
            border: 1.5px solid #000;
            border-radius: 4px;
            padding: 0 4px;
          }
          pre {
            margin: 0.55em 0;
            padding: 10px 12px;
            border: 2px solid #000;
            border-radius: 6px;
            white-space: pre-wrap;
            word-break: break-all;
            font-family: "Menlo", "SF Mono", monospace;
            font-size: \(codeFs)px;
            line-height: 1.35;
          }
          pre code { border: none; padding: 0; }
          hr {
            border: none;
            border-top: 2.5px dashed #000;
            margin: 0.75em 0;
          }
          table {
            width: 100%;
            border-collapse: collapse;
            margin: 0.6em 0;
            font-size: \(max(13, Int(Double(fs) * 0.88)))px;
          }
          th, td {
            border: 2px solid #000;
            padding: 6px 8px;
            text-align: left;
          }
          th {
            background: #000;
            color: #fff;
            font-weight: 700;
          }
          strong { font-weight: 800; }
          del { text-decoration: line-through; }
        </style>
        </head>
        <body>
          <div class="paper">
            \(headerHTML)
            \(bodyHTML)
          </div>
        </body>
        </html>
        """
    }

    private static func parseBlocks(_ source: String) -> String {
        let lines = source
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")

        var html: [String] = []
        var i = 0

        while i < lines.count {
            let raw = lines[i]
            let trimmed = raw.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                i += 1
                continue
            }

            // Fenced code block ```
            if trimmed.hasPrefix("```") {
                var codeLines: [String] = []
                i += 1
                while i < lines.count && !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(escapeHTML(lines[i]))
                    i += 1
                }
                if i < lines.count { i += 1 }
                html.append("<pre><code>\(codeLines.joined(separator: "\n"))</code></pre>")
                continue
            }

            // Horizontal rule
            if isHorizontalRule(trimmed) {
                html.append("<hr>")
                i += 1
                continue
            }

            // Headings # ... ######
            if let heading = parseHeading(trimmed) {
                html.append("<h\(heading.level)>\(parseInline(heading.text))</h\(heading.level)>")
                i += 1
                continue
            }

            // Table
            if i + 1 < lines.count && trimmed.contains("|") && isTableSeparator(lines[i + 1]) {
                let headerCells = splitTableRow(trimmed)
                let alignments = parseTableAlignments(lines[i + 1])
                var tableHTML = "<table><thead><tr>"
                for (idx, cell) in headerCells.enumerated() {
                    let align = idx < alignments.count ? alignments[idx] : "left"
                    tableHTML += "<th style=\"text-align:\(align)\">\(parseInline(cell))</th>"
                }
                tableHTML += "</tr></thead><tbody>"
                i += 2
                while i < lines.count {
                    let rowTrim = lines[i].trimmingCharacters(in: .whitespaces)
                    if rowTrim.isEmpty || !rowTrim.contains("|") { break }
                    let cells = splitTableRow(rowTrim)
                    tableHTML += "<tr>"
                    for (idx, cell) in cells.enumerated() {
                        let align = idx < alignments.count ? alignments[idx] : "left"
                        tableHTML += "<td style=\"text-align:\(align)\">\(parseInline(cell))</td>"
                    }
                    tableHTML += "</tr>"
                    i += 1
                }
                tableHTML += "</tbody></table>"
                html.append(tableHTML)
                continue
            }

            // Blockquote
            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    guard t.hasPrefix(">") else { break }
                    var content = String(t.dropFirst())
                    if content.hasPrefix(" ") { content.removeFirst() }
                    quoteLines.append(parseInline(content))
                    i += 1
                }
                html.append("<blockquote>\(quoteLines.joined(separator: "<br>"))</blockquote>")
                continue
            }

            // Task list or unordered list
            if isUnorderedListItem(trimmed) {
                var items: [(isTask: Bool, checked: Bool, text: String)] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    guard isUnorderedListItem(t) else { break }
                    let body = String(t.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                    if body.hasPrefix("[ ] ") || body == "[ ]" {
                        let rest = body.count > 4 ? String(body.dropFirst(4)) : ""
                        items.append((true, false, rest))
                    } else if body.hasPrefix("[x] ") || body.hasPrefix("[X] ") || body == "[x]" || body == "[X]" {
                        let rest = body.count > 4 ? String(body.dropFirst(4)) : ""
                        items.append((true, true, rest))
                    } else {
                        items.append((false, false, body))
                    }
                    i += 1
                }
                let hasTasks = items.contains(where: { $0.isTask })
                if hasTasks {
                    var listHTML = "<ul class=\"task-list\">"
                    for item in items {
                        if item.isTask {
                            let mark = item.checked ? "✓" : ""
                            let cls = item.checked ? "checkbox checked" : "checkbox"
                            let txtCls = item.checked ? " class=\"task-done\"" : ""
                            listHTML += "<li class=\"task-item\"><span class=\"\(cls)\">\(mark)</span><span\(txtCls)>\(parseInline(item.text))</span></li>"
                        } else {
                            listHTML += "<li>\(parseInline(item.text))</li>"
                        }
                    }
                    listHTML += "</ul>"
                    html.append(listHTML)
                } else {
                    let inner = items.map { "<li>\(parseInline($0.text))</li>" }.joined()
                    html.append("<ul>\(inner)</ul>")
                }
                continue
            }

            // Ordered list
            if let firstOrd = parseOrderedListItem(trimmed) {
                var items = [firstOrd]
                i += 1
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    guard let nextOrd = parseOrderedListItem(t) else { break }
                    items.append(nextOrd)
                    i += 1
                }
                let inner = items.map { "<li>\(parseInline($0))</li>" }.joined()
                html.append("<ol>\(inner)</ol>")
                continue
            }

            // Paragraph
            var paraLines: [String] = []
            while i < lines.count {
                let t = lines[i].trimmingCharacters(in: .whitespaces)
                if t.isEmpty || t.hasPrefix("```") || t.hasPrefix(">") || isHorizontalRule(t) ||
                    parseHeading(t) != nil || isUnorderedListItem(t) || parseOrderedListItem(t) != nil {
                    break
                }
                if i + 1 < lines.count && t.contains("|") && isTableSeparator(lines[i + 1]) {
                    break
                }
                paraLines.append(parseInline(lines[i]))
                i += 1
            }
            if !paraLines.isEmpty {
                html.append("<p>\(paraLines.joined(separator: "<br>"))</p>")
            }
        }

        return html.joined(separator: "\n")
    }

    private static func parseHeading(_ line: String) -> (level: Int, text: String)? {
        var count = 0
        for ch in line {
            if ch == "#" { count += 1 } else { break }
        }
        guard (1...6).contains(count) else { return nil }
        let rest = line.dropFirst(count)
        guard rest.first == " " else { return nil }
        return (count, rest.trimmingCharacters(in: .whitespaces))
    }

    private static func isHorizontalRule(_ line: String) -> Bool {
        let stripped = line.replacingOccurrences(of: " ", with: "")
        guard stripped.count >= 3 else { return false }
        return stripped.allSatisfy({ $0 == "-" }) || stripped.allSatisfy({ $0 == "*" }) || stripped.allSatisfy({ $0 == "_" })
    }

    private static func isUnorderedListItem(_ line: String) -> Bool {
        line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("+ ")
    }

    private static func parseOrderedListItem(_ line: String) -> String? {
        guard let dotIdx = line.firstIndex(of: ".") else { return nil }
        let prefix = line[..<dotIdx]
        guard !prefix.isEmpty, prefix.allSatisfy(\.isNumber) else { return nil }
        let afterDot = line.index(after: dotIdx)
        guard afterDot < line.endIndex, line[afterDot] == " " else { return nil }
        return String(line[line.index(after: afterDot)...]).trimmingCharacters(in: .whitespaces)
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("-") && trimmed.contains("|") else { return false }
        let cells = splitTableRow(trimmed)
        guard !cells.isEmpty else { return false }
        return cells.allSatisfy { cell in
            let s = cell.trimmingCharacters(in: .whitespaces)
            guard !s.isEmpty else { return false }
            let core = s.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
            return core.count >= 1 && core.allSatisfy({ $0 == "-" })
        }
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("|") { s.removeFirst() }
        if s.hasSuffix("|") { s.removeLast() }
        return s.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func parseTableAlignments(_ line: String) -> [String] {
        splitTableRow(line).map { cell in
            let left = cell.hasPrefix(":")
            let right = cell.hasSuffix(":")
            if left && right { return "center" }
            if right { return "right" }
            return "left"
        }
    }

    private static func parseInline(_ text: String) -> String {
        var s = escapeHTML(text)
        // Inline code `code`
        s = replaceRegex(s, pattern: "`([^`]+)`", template: "<code>$1</code>")
        // Bold + Italic ***text***
        s = replaceRegex(s, pattern: "\\*\\*\\*([^*]+)\\*\\*\\*", template: "<strong><em>$1</em></strong>")
        // Bold **text** or __text__
        s = replaceRegex(s, pattern: "\\*\\*([^*]+)\\*\\*", template: "<strong>$1</strong>")
        s = replaceRegex(s, pattern: "__([^_]+)__", template: "<strong>$1</strong>")
        // Strikethrough ~~text~~
        s = replaceRegex(s, pattern: "~~([^~]+)~~", template: "<del>$1</del>")
        // Italic *text*
        s = replaceRegex(s, pattern: "(?<!\\*)\\*([^*]+)\\*(?!\\*)", template: "<em>$1</em>")
        // Links [label](url) -> render label cleanly for paper
        s = replaceRegex(s, pattern: "\\[([^\\]]+)\\]\\(([^\\)]+)\\)", template: "<u>$1</u>")
        return s
    }

    private static func replaceRegex(_ text: String, pattern: String, template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
    }

    private static func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

/// Offscreen WKWebView snapshotter that renders Markdown HTML into a crisp full-length thermal UIImage.
@MainActor
final class MarkdownSnapshotRenderer: NSObject, WKNavigationDelegate {
    private var webView: WKWebView?
    private var loadContinuation: CheckedContinuation<Void, Error>?

    func render(markdown: String, widthPx: Int, style: MarkdownStyleOptions) async throws -> UIImage {
        let html = MarkdownHTMLConverter.buildDocument(markdown: markdown, widthPx: widthPx, style: style)
        let config = WKWebViewConfiguration()
        let wv = WKWebView(frame: CGRect(x: -CGFloat(widthPx + 200), y: 0, width: CGFloat(widthPx), height: 600), configuration: config)
        wv.navigationDelegate = self
        wv.isOpaque = true
        wv.backgroundColor = .white
        wv.scrollView.backgroundColor = .white
        wv.scrollView.showsVerticalScrollIndicator = false
        wv.scrollView.showsHorizontalScrollIndicator = false
        wv.isUserInteractionEnabled = false

        // Attach offscreen to the active key window so WebKit commits layout and rasterization reliably.
        if let window = Self.activeWindow() {
            window.addSubview(wv)
        }
        self.webView = wv

        defer {
            wv.removeFromSuperview()
            self.webView = nil
        }

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            self.loadContinuation = cont
            wv.loadHTMLString(html, baseURL: nil)
        }

        // Wait briefly so system fonts and tables settle
        try? await Task.sleep(nanoseconds: 90_000_000)

        let measuredHeight = (try? await wv.evaluateJavaScript("Math.ceil(document.body.scrollHeight)") as? NSNumber)?.doubleValue ?? 400
        let finalHeight = max(80, min(12000, Int(ceil(measuredHeight))))

        wv.frame = CGRect(x: -CGFloat(widthPx + 200), y: 0, width: CGFloat(widthPx), height: CGFloat(finalHeight))
        wv.layoutIfNeeded()
        try? await Task.sleep(nanoseconds: 60_000_000)

        // Capture in vertical tiles so very long Markdown notes never hit GPU texture limits
        let tileMaxHeight = 2000
        var tiles: [(y: Int, image: UIImage)] = []
        var offsetY = 0

        while offsetY < finalHeight {
            let sliceHeight = min(tileMaxHeight, finalHeight - offsetY)
            let snapConfig = WKSnapshotConfiguration()
            snapConfig.rect = CGRect(x: 0, y: offsetY, width: widthPx, height: sliceHeight)
            snapConfig.snapshotWidth = NSNumber(value: widthPx)
            let tile = try await wv.takeSnapshot(configuration: snapConfig)
            tiles.append((offsetY, tile))
            offsetY += sliceHeight
        }

        if tiles.count == 1 {
            return tiles[0].image
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: widthPx, height: finalHeight), format: format)
        return renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: widthPx, height: finalHeight))
            for item in tiles {
                item.image.draw(in: CGRect(x: 0, y: item.y, width: widthPx, height: Int(item.image.size.height)))
            }
        }
    }

    private static func activeWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
            ?? UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            if let cont = self.loadContinuation {
                self.loadContinuation = nil
                cont.resume()
            }
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in
            if let cont = self.loadContinuation {
                self.loadContinuation = nil
                cont.resume(throwing: error)
            }
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in
            if let cont = self.loadContinuation {
                self.loadContinuation = nil
                cont.resume(throwing: error)
            }
        }
    }
}
