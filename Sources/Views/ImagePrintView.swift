import PhotosUI
import SwiftUI
import UIKit

struct ImagePrintView: View {
    @EnvironmentObject var ble: PaperangBLEManager
    var switchToDeviceTab: () -> Void

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var sourceImage: UIImage?
    @State private var processedJob: ThermalPrintJob?
    @State private var options = ThermalProcessOptions()
    @State private var showFineTuning = false
    @State private var showCamera = false
    @State private var isProcessing = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 14) {
                        // Top upload / preview zone
                        if let job = processedJob {
                            VStack(spacing: 12) {
                                ThermalPaperPreviewCard(
                                    image: job.previewImage,
                                    widthPixels: job.widthPixels,
                                    heightLines: job.heightLines,
                                    dpi: ble.selectedModel.dpi,
                                    onClear: {
                                        sourceImage = nil
                                        processedJob = nil
                                        selectedPhotoItem = nil
                                    }
                                )

                                quickActionTiles(hasImage: true)
                            }
                        } else {
                            VStack(spacing: 12) {
                                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                    VStack(spacing: 14) {
                                        ZStack {
                                            Circle()
                                                .fill(MiaoTheme.bannerTint)
                                                .frame(width: 68, height: 68)
                                            Image(systemName: "photo.badge.plus")
                                                .font(.system(size: 28, weight: .semibold))
                                                .foregroundStyle(MiaoTheme.accent)
                                        }
                                        VStack(spacing: 5) {
                                            Text("点击此处选择图片")
                                                .font(.headline)
                                                .foregroundStyle(.primary)
                                            Text("自动适配 \(ble.selectedModel.printWidthDots)px 热敏纸 · 实时黑白预览")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .multilineTextAlignment(.center)
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 42)
                                    .padding(.horizontal, 16)
                                    .background(MiaoTheme.subtleSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: MiaoTheme.cardCornerRadius, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: MiaoTheme.cardCornerRadius, style: .continuous)
                                            .stroke(MiaoTheme.accent.opacity(0.28), style: StrokeStyle(lineWidth: 1.5, dash: [7, 5]))
                                    )
                                }
                                .buttonStyle(.plain)

                                quickActionTiles(hasImage: false)
                            }
                        }

                        // Print Mode & Fine-tuning Card
                        MiaoSectionHeader(title: "打印模式", trailing: ble.selectedModel.shortName)

                        MiaoCard {
                            VStack(alignment: .leading, spacing: 14) {
                                // 4 plain-Chinese modes; selecting a mode automatically updates threshold / brightness / contrast
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                                    ForEach(DitherAlgorithm.allCases) { mode in
                                        let selected = options.algorithm == mode
                                        Button {
                                            selectMode(mode)
                                        } label: {
                                            Text(mode.rawValue)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(selected ? MiaoTheme.onAccent : .primary)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.85)
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 10)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                        .fill(selected ? MiaoTheme.accent : MiaoTheme.subtleSurface)
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                Text(options.algorithm.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                // Quick orientation / invert row
                                HStack(spacing: 8) {
                                    toggleChip(title: "旋转 90°", systemImage: "rotate.right", isOn: $options.rotate90Clockwise)
                                    toggleChip(title: "黑白反色", systemImage: "circle.lefthalf.filled", isOn: $options.invert)
                                }

                                Divider().overlay(MiaoTheme.border)

                                // Collapsible fine-tuning sliders
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        showFineTuning.toggle()
                                    }
                                } label: {
                                    HStack {
                                        MiaoInlineIconLabel(
                                            title: "画面微调（阈值 \(options.threshold) · 对比 \(String(format: "%.2fx", options.contrast))）",
                                            systemImage: "slider.horizontal.3"
                                        )
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(MiaoTheme.accent)
                                        Spacer()
                                        Image(systemName: showFineTuning ? "chevron.up" : "chevron.down")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if showFineTuning {
                                    VStack(alignment: .leading, spacing: 14) {
                                        sliderRow(
                                            title: "黑白深浅",
                                            valueText: "\(options.threshold)",
                                            value: Binding(
                                                get: { Double(options.threshold) },
                                                set: { options.threshold = Int($0) }
                                            ),
                                            range: 40...220,
                                            step: 1
                                        )

                                        sliderRow(
                                            title: "亮度",
                                            valueText: String(format: "%+.0f%%", options.brightness * 100),
                                            value: $options.brightness,
                                            range: -0.4...0.4,
                                            step: 0.02
                                        )

                                        sliderRow(
                                            title: "对比度",
                                            valueText: String(format: "%.2fx", options.contrast),
                                            value: $options.contrast,
                                            range: 0.6...2.0,
                                            step: 0.05
                                        )

                                        HStack {
                                            Spacer()
                                            Button("重置当前模式参数") {
                                                selectMode(options.algorithm)
                                                options.rotate90Clockwise = false
                                                options.invert = false
                                            }
                                            .buttonStyle(MiaoSecondaryButtonStyle(compact: true))
                                        }
                                    }
                                    .padding(.top, 4)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 20)
                }

                // Bottom sticky print bar
                VStack(spacing: 0) {
                    Divider().overlay(MiaoTheme.border)
                    Button {
                        guard let job = processedJob else { return }
                        if !ble.isReadyToPrint {
                            switchToDeviceTab()
                            ble.lastError = "请先在“设备”页连接喵喵机"
                            return
                        }
                        ble.printJob(job)
                    } label: {
                        HStack(alignment: .center, spacing: 8) {
                            if isProcessing {
                                ProgressView().tint(MiaoTheme.onAccent)
                            } else {
                                Image(systemName: "printer.fill")
                            }
                            Text(processedJob == nil ? "请先选择图片" : "立即打印图片")
                        }
                    }
                    .buttonStyle(MiaoPrimaryButtonStyle(isDisabled: processedJob == nil || ble.isPrinting || isProcessing))
                    .disabled(processedJob == nil || ble.isPrinting || isProcessing)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .background(MiaoTheme.canvas)
            }
            .background(MiaoTheme.canvas.ignoresSafeArea())
            .navigationTitle("图片打印")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    ConnectionStatusPill(onTap: switchToDeviceTab)
                }
            }
            .onChange(of: selectedPhotoItem) { newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let uiImg = UIImage(data: data) {
                        sourceImage = uiImg
                        reprocess()
                    }
                }
            }
            .onChange(of: options) { _ in reprocess() }
            .onChange(of: ble.selectedModel) { _ in
                options.targetWidth = ble.selectedModel.printWidthDots
                reprocess()
            }
            .onAppear {
                options.targetWidth = ble.selectedModel.printWidthDots
            }
            .sheet(isPresented: $showCamera) {
                CameraPicker { img in
                    sourceImage = img
                    reprocess()
                }
            }
        }
    }

    private func selectMode(_ mode: DitherAlgorithm) {
        options.algorithm = mode
        options.threshold = mode.recommendedThreshold
        options.brightness = mode.recommendedBrightness
        options.contrast = mode.recommendedContrast
    }

    @ViewBuilder
    private func quickActionTiles(hasImage: Bool) -> some View {
        HStack(spacing: 10) {
            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                MiaoActionTileLabel(title: hasImage ? "换图" : "相册", systemImage: "photo.on.rectangle")
            }
            .buttonStyle(.plain)

            Button {
                pasteFromClipboard()
            } label: {
                MiaoActionTileLabel(title: "剪贴板", systemImage: "doc.on.clipboard")
            }
            .buttonStyle(.plain)

            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button {
                    showCamera = true
                } label: {
                    MiaoActionTileLabel(title: "拍照", systemImage: "camera")
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func toggleChip(title: String, systemImage: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            MiaoInlineIconLabel(title: title, systemImage: systemImage, spacing: 5)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isOn.wrappedValue ? MiaoTheme.onAccent : MiaoTheme.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isOn.wrappedValue ? MiaoTheme.accent : MiaoTheme.bannerTint)
                )
        }
        .buttonStyle(.plain)
    }

    private func sliderRow(
        title: String,
        valueText: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text(valueText)
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(MiaoTheme.accent)
            }
            Slider(value: value, in: range, step: step)
                .tint(MiaoTheme.accent)
        }
    }

    private func pasteFromClipboard() {
        if let img = UIPasteboard.general.image {
            sourceImage = img
            reprocess()
            ble.showToast("已从剪贴板导入图片")
        } else {
            ble.lastError = "剪贴板里当前没有图片"
        }
    }

    private func reprocess() {
        guard let src = sourceImage else {
            processedJob = nil
            return
        }
        var currentOptions = options
        currentOptions.targetWidth = ble.selectedModel.printWidthDots
        isProcessing = true
        Task.detached(priority: .userInitiated) {
            let result = ThermalImageProcessor.process(src, options: currentOptions)
            await MainActor.run {
                self.processedJob = result
                self.isProcessing = false
            }
        }
    }
}

private struct CameraPicker: UIViewControllerRepresentable {
    var onPicked: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage {
                parent.onPicked(img)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
