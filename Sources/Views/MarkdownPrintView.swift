import SwiftUI
import UIKit

struct MarkdownPrintView: View {
    @EnvironmentObject var ble: PaperangBLEManager
    var switchToDeviceTab: () -> Void

    @AppStorage("miaoprint.markdownDraft") private var markdownText: String = MarkdownTemplate.presets[0].content
    @State private var style = MarkdownStyleOptions()
    @State private var showStyleSheet = false
    @State private var isRendering = false
    @State private var previewJob: ThermalPrintJob?
    @State private var renderError: String?
    @State private var mode: EditorMode = .edit
    @FocusState private var editorFocused: Bool

    private let renderer = MarkdownSnapshotRenderer()

    enum EditorMode: String, CaseIterable, Identifiable {
        case edit = "编辑"
        case preview = "预览"
        var id: String { rawValue }
    }

    private var isEmptyText: Bool {
        markdownText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Top control bar
                HStack(spacing: 10) {
                    // Warm capsule segmented switcher
                    HStack(spacing: 4) {
                        ForEach(EditorMode.allCases) { m in
                            let selected = mode == m
                            Button {
                                mode = m
                            } label: {
                                Text(m.rawValue)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(selected ? MiaoTheme.onAccent : .primary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(
                                        Capsule().fill(selected ? MiaoTheme.accent : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(MiaoTheme.surface)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(MiaoTheme.border, lineWidth: 1))

                    Spacer()

                    Menu {
                        ForEach(MarkdownTemplate.presets) { preset in
                            Button {
                                markdownText = preset.content
                                if mode == .preview { triggerRender() }
                            } label: {
                                Label(preset.title, systemImage: preset.icon)
                            }
                        }
                        Divider()
                        Button {
                            if let clip = UIPasteboard.general.string, !clip.isEmpty {
                                markdownText = clip
                                if mode == .preview { triggerRender() }
                            }
                        } label: {
                            Label("粘贴剪贴板文本", systemImage: "doc.on.clipboard")
                        }
                        Button(role: .destructive) {
                            markdownText = ""
                            previewJob = nil
                        } label: {
                            Label("清空内容", systemImage: "trash")
                        }
                    } label: {
                        MiaoInlineIconLabel(title: "模板", systemImage: "sparkles.rectangle.stack", spacing: 5)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MiaoTheme.accent)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .background(Capsule().fill(MiaoTheme.bannerTint))
                            .overlay(Capsule().stroke(MiaoTheme.border, lineWidth: 1))
                    }

                    Button {
                        showStyleSheet = true
                    } label: {
                        MiaoInlineIconLabel(title: "排版", systemImage: "textformat.size", spacing: 5)
                    }
                    .buttonStyle(MiaoSecondaryButtonStyle(compact: true))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                if mode == .edit {
                    editorContent
                } else {
                    previewContent
                }

                // Bottom sticky bar
                VStack(spacing: 0) {
                    Divider().overlay(MiaoTheme.border)
                    HStack(spacing: 10) {
                        Button {
                            editorFocused = false
                            mode = .preview
                            triggerRender()
                        } label: {
                            MiaoInlineIconLabel(title: "预览", systemImage: "eye", spacing: 6)
                        }
                        .buttonStyle(MiaoSecondaryButtonStyle(compact: false))
                        .disabled(isEmptyText || isRendering)

                        Button {
                            editorFocused = false
                            renderAndPrint()
                        } label: {
                            HStack(spacing: 8) {
                                if isRendering {
                                    ProgressView().tint(MiaoTheme.onAccent)
                                } else {
                                    Image(systemName: "printer.fill")
                                }
                                Text("立即打印")
                            }
                        }
                        .buttonStyle(MiaoPrimaryButtonStyle(isDisabled: isEmptyText || isRendering || ble.isPrinting))
                        .disabled(isEmptyText || isRendering || ble.isPrinting)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .background(MiaoTheme.canvas)
            }
            .background(MiaoTheme.canvas.ignoresSafeArea())
            .navigationTitle("Markdown 打印")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    ConnectionStatusPill(onTap: switchToDeviceTab)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            snippetButton("# 标题", insert: "\n# ")
                            snippetButton("待办", insert: "\n- [ ] ")
                            snippetButton("加粗", insert: "**加粗**")
                            snippetButton("引用", insert: "\n> ")
                            snippetButton("代码", insert: "`代码`")
                            snippetButton("表格", insert: "\n| 列1 | 列2 |\n| --- | --- |\n| 内容 | 内容 |\n")
                            snippetButton("分割线", insert: "\n---\n")
                        }
                    }
                    Button("完成") { editorFocused = false }
                        .fontWeight(.semibold)
                }
            }
            .onChange(of: mode) { newMode in
                if newMode == .preview {
                    triggerRender()
                }
            }
            .onChange(of: ble.selectedModel) { _ in
                if mode == .preview { triggerRender() }
            }
            .sheet(isPresented: $showStyleSheet) {
                MarkdownStyleSheet(style: $style) {
                    if mode == .preview { triggerRender() }
                }
                .presentationDetents([.medium])
            }
        }
    }

    private var editorContent: some View {
        VStack(spacing: 0) {
            TextEditor(text: $markdownText)
                .font(.system(.body, design: .monospaced))
                .focused($editorFocused)
                .padding(14)
                .scrollContentBackground(.hidden)
                .background(MiaoTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: MiaoTheme.cardCornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: MiaoTheme.cardCornerRadius, style: .continuous)
                        .stroke(MiaoTheme.border, lineWidth: 1)
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
    }

    private var previewContent: some View {
        ScrollView {
            VStack(spacing: 14) {
                if isRendering {
                    MiaoCard {
                        VStack(spacing: 10) {
                            ProgressView().tint(MiaoTheme.accent)
                            Text("正在按 \(ble.selectedModel.printWidthDots)px 宽度排版渲染...")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 48)
                    }
                } else if let err = renderError {
                    MiaoCard {
                        VStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle")
                                .font(.largeTitle)
                                .foregroundStyle(.orange)
                            Text(err)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 36)
                    }
                } else if let job = previewJob {
                    ThermalPaperPreviewCard(
                        image: job.previewImage,
                        widthPixels: job.widthPixels,
                        heightLines: job.heightLines,
                        dpi: ble.selectedModel.dpi
                    )
                } else {
                    MiaoCard {
                        Text("点击下方“刷新预览”查看热敏纸排版效果")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 48)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    private func snippetButton(_ label: String, insert: String) -> some View {
        Button(label) {
            markdownText.append(insert)
        }
        .buttonStyle(MiaoSecondaryButtonStyle(compact: true))
    }

    private func triggerRender() {
        let text = markdownText
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            previewJob = nil
            return
        }
        isRendering = true
        renderError = nil
        let width = ble.selectedModel.printWidthDots
        let currentStyle = style

        Task {
            do {
                let rawImage = try await renderer.render(markdown: text, widthPx: width, style: currentStyle)
                let options = ThermalProcessOptions(
                    targetWidth: width,
                    algorithm: .threshold,
                    threshold: 176,
                    brightness: 0,
                    contrast: 1.15,
                    invert: false,
                    rotate90Clockwise: false
                )
                let job = ThermalImageProcessor.process(rawImage, options: options)
                self.previewJob = job
                self.isRendering = false
            } catch {
                self.renderError = "渲染失败：\(error.localizedDescription)"
                self.isRendering = false
            }
        }
    }

    private func renderAndPrint() {
        guard ble.isReadyToPrint else {
            switchToDeviceTab()
            ble.lastError = "请先在“设备”页连接喵喵机"
            return
        }
        let text = markdownText
        let width = ble.selectedModel.printWidthDots
        let currentStyle = style
        isRendering = true
        renderError = nil

        Task {
            do {
                let rawImage = try await renderer.render(markdown: text, widthPx: width, style: currentStyle)
                let options = ThermalProcessOptions(
                    targetWidth: width,
                    algorithm: .threshold,
                    threshold: 176,
                    brightness: 0,
                    contrast: 1.15,
                    invert: false,
                    rotate90Clockwise: false
                )
                guard let job = ThermalImageProcessor.process(rawImage, options: options) else {
                    self.renderError = "位图转换失败"
                    self.isRendering = false
                    return
                }
                self.previewJob = job
                self.isRendering = false
                ble.printJob(job)
            } catch {
                self.renderError = "渲染失败：\(error.localizedDescription)"
                self.isRendering = false
            }
        }
    }
}

private struct MarkdownStyleSheet: View {
    @Binding var style: MarkdownStyleOptions
    var onApply: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    MiaoSectionHeader(title: "字体与排版")
                    MiaoCard {
                        VStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("基准字号").font(.subheadline)
                                    Spacer()
                                    Text("\(Int(style.fontSize)) px").font(.caption.monospacedDigit()).foregroundStyle(MiaoTheme.accent)
                                }
                                Slider(value: $style.fontSize, in: 20...44, step: 2).tint(MiaoTheme.accent)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("行距倍率").font(.subheadline)
                                    Spacer()
                                    Text(String(format: "%.2f", style.lineHeight)).font(.caption.monospacedDigit()).foregroundStyle(MiaoTheme.accent)
                                }
                                Slider(value: $style.lineHeight, in: 1.15...2.0, step: 0.05).tint(MiaoTheme.accent)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("左右边距").font(.subheadline)
                                    Spacer()
                                    Text("\(Int(style.horizontalPadding)) px").font(.caption.monospacedDigit()).foregroundStyle(MiaoTheme.accent)
                                }
                                Slider(value: $style.horizontalPadding, in: 8...48, step: 2).tint(MiaoTheme.accent)
                            }
                        }
                    }

                    MiaoSectionHeader(title: "小票装饰")
                    MiaoCard {
                        VStack(spacing: 12) {
                            Toggle("显示顶部日期时间栏", isOn: $style.showHeaderTimestamp)
                                .font(.subheadline)
                            Divider().overlay(MiaoTheme.border)
                            Toggle("添加小票边框", isOn: $style.showReceiptBorder)
                                .font(.subheadline)
                        }
                    }
                }
                .padding(16)
            }
            .background(MiaoTheme.canvas.ignoresSafeArea())
            .navigationTitle("Markdown 排版")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        onApply()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
