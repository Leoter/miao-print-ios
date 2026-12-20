import SwiftUI
import UIKit

struct MarkdownPrintView: View {
    @EnvironmentObject var ble: PaperangBLEManager
    var switchToDeviceTab: () -> Void

    @State private var markdownText: String = MarkdownTemplate.presets[0].content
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

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Mode switch + templates
                HStack(spacing: 10) {
                    Picker("模式", selection: $mode) {
                        ForEach(EditorMode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)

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
                        Label("模板", systemImage: "sparkles.rectangle.stack")
                            .font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()

                    Button {
                        showStyleSheet = true
                    } label: {
                        Image(systemName: "textformat.size")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(.systemGroupedBackground))

                if mode == .edit {
                    editorContent
                } else {
                    previewContent
                }

                // Bottom action bar
                HStack(spacing: 12) {
                    Button {
                        editorFocused = false
                        mode = .preview
                        triggerRender()
                    } label: {
                        Label("刷新预览", systemImage: "eye")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .disabled(markdownText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isRendering)

                    Button {
                        editorFocused = false
                        renderAndPrint()
                    } label: {
                        if isRendering {
                            ProgressView()
                                .tint(.white)
                                .frame(maxWidth: .infinity)
                        } else {
                            Label("立即打印", systemImage: "printer.fill")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(markdownText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isRendering || ble.isPrinting)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(.systemBackground))
                .overlay(Divider(), alignment: .top)
            }
            .navigationTitle("Markdown 打印")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    ConnectionStatusPill(onTap: switchToDeviceTab)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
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
                .padding(12)
                .scrollContentBackground(.hidden)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
        }
        .background(Color(.systemGroupedBackground))
    }

    private var previewContent: some View {
        ScrollView {
            VStack(spacing: 14) {
                if isRendering {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("正在按 \(ble.selectedModel.printWidthDots)px 宽度排版渲染...")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 60)
                } else if let err = renderError {
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.largeTitle)
                            .foregroundStyle(.orange)
                        Text(err)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 50)
                } else if let job = previewJob {
                    ThermalPaperPreviewCard(
                        image: job.previewImage,
                        widthPixels: job.widthPixels,
                        heightLines: job.heightLines
                    )
                } else {
                    Text("点击“刷新预览”查看热敏纸排版效果")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 60)
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
    }

    private func snippetButton(_ label: String, insert: String) -> some View {
        Button(label) {
            markdownText.append(insert)
        }
        .font(.caption.weight(.medium))
        .buttonStyle(.bordered)
        .controlSize(.mini)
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
            Form {
                Section("字体与排版") {
                    VStack(alignment: .leading) {
                        HStack {
                            Text("基准字号")
                            Spacer()
                            Text("\(Int(style.fontSize)) px").foregroundStyle(.secondary)
                        }
                        Slider(value: $style.fontSize, in: 20...44, step: 2)
                    }
                    VStack(alignment: .leading) {
                        HStack {
                            Text("行距倍率")
                            Spacer()
                            Text(String(format: "%.2f", style.lineHeight)).foregroundStyle(.secondary)
                        }
                        Slider(value: $style.lineHeight, in: 1.15...2.0, step: 0.05)
                    }
                    VStack(alignment: .leading) {
                        HStack {
                            Text("左右边距")
                            Spacer()
                            Text("\(Int(style.horizontalPadding)) px").foregroundStyle(.secondary)
                        }
                        Slider(value: $style.horizontalPadding, in: 8...48, step: 2)
                    }
                }
                Section("小票装饰") {
                    Toggle("显示顶部日期时间栏", isOn: $style.showHeaderTimestamp)
                    Toggle("添加小票边框", isOn: $style.showReceiptBorder)
                }
            }
            .navigationTitle("Markdown 排版设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        onApply()
                        dismiss()
                    }
                }
            }
        }
    }
}
