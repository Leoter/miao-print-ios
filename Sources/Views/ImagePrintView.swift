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
            ScrollView {
                VStack(spacing: 16) {
                    // Source pickers
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Label("相册", systemImage: "photo")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            if let img = UIPasteboard.general.image {
                                sourceImage = img
                                reprocess()
                            } else {
                                ble.lastError = "剪贴板里当前没有图片"
                            }
                        } label: {
                            Label("剪贴板", systemImage: "doc.on.clipboard")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button {
                                showCamera = true
                            } label: {
                                Label("拍照", systemImage: "camera")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                    }

                    // Preview area
                    if let job = processedJob {
                        ThermalPaperPreviewCard(
                            image: job.previewImage,
                            widthPixels: job.widthPixels,
                            heightLines: job.heightLines
                        )
                    } else {
                        VStack(spacing: 12) {
                            Image(systemName: "photo.badge.plus")
                                .font(.system(size: 44))
                                .foregroundStyle(.secondary)
                            Text("从相册选择照片、粘贴截图或直接拍照")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Text("支持 Atkinson / Floyd-Steinberg 等多种热敏抖动算法实时预览")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 52)
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    // Controls
                    VStack(alignment: .leading, spacing: 14) {
                        Text("热敏图像处理")
                            .font(.headline)

                        VStack(alignment: .leading, spacing: 6) {
                            Picker("抖动算法", selection: $options.algorithm) {
                                ForEach(DitherAlgorithm.allCases) { algo in
                                    Text(algo.rawValue).tag(algo)
                                }
                            }
                            .pickerStyle(.segmented)
                            Text(options.algorithm.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("黑白阈值")
                                Spacer()
                                Text("\(options.threshold)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            Slider(value: Binding(
                                get: { Double(options.threshold) },
                                set: { options.threshold = Int($0) }
                            ), in: 40...220, step: 1)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("亮度微调")
                                Spacer()
                                Text(String(format: "%+.0f%%", options.brightness * 100))
                                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            Slider(value: $options.brightness, in: -0.4...0.4, step: 0.02)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("对比度")
                                Spacer()
                                Text(String(format: "%.2fx", options.contrast))
                                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            Slider(value: $options.contrast, in: 0.6...2.0, step: 0.05)
                        }

                        HStack {
                            Toggle("旋转 90°（长条竖打）", isOn: $options.rotate90Clockwise)
                        }
                        Toggle("黑白反色", isOn: $options.invert)

                        HStack {
                            Button("重置参数") {
                                options = ThermalProcessOptions(targetWidth: ble.selectedModel.printWidthDots)
                            }
                            .font(.footnote)
                            Spacer()
                        }
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                    Button {
                        guard let job = processedJob else { return }
                        if !ble.isReadyToPrint {
                            switchToDeviceTab()
                            ble.lastError = "请先连接喵喵机"
                            return
                        }
                        ble.printJob(job)
                    } label: {
                        Label("打印此图片", systemImage: "printer.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(processedJob == nil || ble.isPrinting || isProcessing)
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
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
