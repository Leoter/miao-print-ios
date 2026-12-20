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
    @State private var showCamera = false
    @State private var isProcessing = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 16) {
                        // Top upload / preview zone
                        if let job = processedJob {
                            VStack(spacing: 10) {
                                ThermalPaperPreviewCard(
                                    image: job.previewImage,
                                    widthPixels: job.widthPixels,
                                    heightLines: job.heightLines
                                )

                                HStack(spacing: 10) {
                                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                        Label("更换图片", systemImage: "photo.on.rectangle")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(MiaoSecondaryButtonStyle(compact: true))

                                    Button {
                                        pasteFromClipboard()
                                    } label: {
                                        Label("剪贴板", systemImage: "doc.on.clipboard")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(MiaoSecondaryButtonStyle(compact: true))

                                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                        Button {
                                            showCamera = true
                                        } label: {
                                            Label("拍照", systemImage: "camera")
                                                .frame(maxWidth: .infinity)
                                        }
                                        .buttonStyle(MiaoSecondaryButtonStyle(compact: true))
                                    }

                                    Button {
                                        sourceImage = nil
                                        processedJob = nil
                                        selectedPhotoItem = nil
                                    } label: {
                                        Image(systemName: "xmark")
                                    }
                                    .buttonStyle(MiaoSecondaryButtonStyle(compact: true))
                                }
                            }
                        } else {
                            // Whole placeholder card is tappable to upload from photo library!
                            VStack(spacing: 12) {
                                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                    VStack(spacing: 14) {
                                        ZStack {
                                            Circle()
                                                .fill(MiaoTheme.bannerTint)
                                                .frame(width: 70, height: 70)
                                            Image(systemName: "photo.badge.plus")
                                                .font(.system(size: 30, weight: .semibold))
                                                .foregroundStyle(MiaoTheme.accent)
                                        }
                                        VStack(spacing: 5) {
                                            Text("点击选择图片")
                                                .font(.headline)
                                                .foregroundStyle(.primary)
                                            Text("支持实时黑白热敏抖动预览 · 宽度自动适配 \(ble.selectedModel.printWidthDots)px")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .multilineTextAlignment(.center)
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 44)
                                    .padding(.horizontal, 16)
                                    .background(MiaoTheme.subtleSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: MiaoTheme.cardCornerRadius, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: MiaoTheme.cardCornerRadius, style: .continuous)
                                            .stroke(MiaoTheme.accent.opacity(0.28), style: StrokeStyle(lineWidth: 1.5, dash: [7, 5]))
                                    )
                                }
                                .buttonStyle(.plain)

                                HStack(spacing: 10) {
                                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                        Label("相册选图", systemImage: "photo")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(MiaoSecondaryButtonStyle(compact: false))

                                    Button {
                                        pasteFromClipboard()
                                    } label: {
                                        Label("粘贴剪贴板", systemImage: "doc.on.clipboard")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(MiaoSecondaryButtonStyle(compact: false))

                                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                        Button {
                                            showCamera = true
                                        } label: {
                                            Label("拍照", systemImage: "camera")
                                        }
                                        .buttonStyle(MiaoSecondaryButtonStyle(compact: false))
                                    }
                                }
                            }
                        }

                        // Algorithm & Tuning Card
                        MiaoSectionHeader(title: "热敏图像处理", trailing: ble.selectedModel.shortName)

                        MiaoCard {
                            VStack(alignment: .leading, spacing: 16) {
                                // Algorithm pills
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text("抖动模式")
                                            .font(.subheadline.weight(.semibold))
                                        Spacer()
                                        Button("重置") {
                                            options = ThermalProcessOptions(targetWidth: ble.selectedModel.printWidthDots)
                                        }
                                        .buttonStyle(MiaoSecondaryButtonStyle(compact: true))
                                    }

                                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                                        ForEach(DitherAlgorithm.allCases) { algo in
                                            let selected = options.algorithm == algo
                                            Button {
                                                options.algorithm = algo
                                            } label: {
                                                Text(algo.rawValue)
                                                    .font(.caption.weight(.semibold))
                                                    .foregroundStyle(selected ? MiaoTheme.onAccent : .primary)
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 9)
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
                                }

                                Divider().overlay(MiaoTheme.border)

                                sliderRow(
                                    title: "黑白阈值",
                                    valueText: "\(options.threshold)",
                                    value: Binding(
                                        get: { Double(options.threshold) },
                                        set: { options.threshold = Int($0) }
                                    ),
                                    range: 40...220,
                                    step: 1
                                )

                                sliderRow(
                                    title: "亮度微调",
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

                                Divider().overlay(MiaoTheme.border)

                                Toggle("旋转 90°（长条竖打）", isOn: $options.rotate90Clockwise)
                                    .font(.subheadline)
                                Toggle("黑白反色", isOn: $options.invert)
                                    .font(.subheadline)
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
                        HStack(spacing: 8) {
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
