import SwiftUI
import UIKit

struct QRCodePrintView: View {
    @EnvironmentObject var ble: PaperangBLEManager
    var switchToDeviceTab: () -> Void

    enum CodeMode: String, CaseIterable, Identifiable {
        case qr = "二维码"
        case wifi = "Wi-Fi 码"
        case barcode = "条形码"
        var id: String { rawValue }
    }

    @State private var codeMode: CodeMode = .qr
    @State private var payload: String = "https://github.com"
    @State private var titleText: String = "扫码访问"
    @State private var subtitleText: String = ""
    @State private var wifiSSID: String = ""
    @State private var wifiPassword: String = ""
    @State private var wifiSecurity: String = "WPA"
    @State private var previewJob: ThermalPrintJob?

    var effectivePayload: String {
        switch codeMode {
        case .wifi:
            let s = escapeWiFi(wifiSSID)
            let p = escapeWiFi(wifiPassword)
            return "WIFI:T:\(wifiSecurity);S:\(s);P:\(p);;"
        case .qr, .barcode:
            return payload
        }
    }

    var effectiveTitle: String {
        if !titleText.trimmingCharacters(in: .whitespaces).isEmpty { return titleText }
        return codeMode == .wifi && !wifiSSID.isEmpty ? "Wi-Fi: \(wifiSSID)" : ""
    }

    var effectiveSubtitle: String {
        if !subtitleText.trimmingCharacters(in: .whitespaces).isEmpty { return subtitleText }
        switch codeMode {
        case .wifi:
            return wifiPassword.isEmpty ? "无密码" : "密码：\(wifiPassword)"
        case .barcode, .qr:
            return payload
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 16) {
                        // Capsule mode switcher
                        HStack(spacing: 6) {
                            ForEach(CodeMode.allCases) { m in
                                let selected = codeMode == m
                                Button {
                                    codeMode = m
                                } label: {
                                    Text(m.rawValue)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(selected ? MiaoTheme.onAccent : .primary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(
                                            Capsule().fill(selected ? MiaoTheme.accent : Color.clear)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(4)
                        .background(MiaoTheme.surface)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(MiaoTheme.border, lineWidth: 1))

                        // Input card
                        MiaoCard {
                            VStack(spacing: 12) {
                                if codeMode == .wifi {
                                    TextField("Wi-Fi 名称 (SSID)", text: $wifiSSID)
                                        .miaoInputField()
                                    TextField("Wi-Fi 密码", text: $wifiPassword)
                                        .miaoInputField()
                                    HStack(spacing: 8) {
                                        ForEach([("WPA", "WPA/WPA2"), ("WEP", "WEP"), ("nopass", "无密码")], id: \.0) { item in
                                            let selected = wifiSecurity == item.0
                                            Button {
                                                wifiSecurity = item.0
                                            } label: {
                                                Text(item.1)
                                                    .font(.caption.weight(.semibold))
                                                    .foregroundStyle(selected ? MiaoTheme.onAccent : .primary)
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 8)
                                                    .background(
                                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                            .fill(selected ? MiaoTheme.accent : MiaoTheme.subtleSurface)
                                                    )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                } else {
                                    HStack(spacing: 8) {
                                        TextField(codeMode == .barcode ? "输入字母/数字条码内容" : "输入网址、文本或单号", text: $payload)
                                            .miaoInputField()
                                        Button {
                                            if let s = UIPasteboard.general.string {
                                                payload = s
                                            }
                                        } label: {
                                            Image(systemName: "doc.on.clipboard")
                                        }
                                        .buttonStyle(MiaoSecondaryButtonStyle(compact: false))
                                    }
                                }

                                TextField("顶部标题（可选）", text: $titleText)
                                    .miaoInputField()
                                TextField("底部备注（留空自动显示内容）", text: $subtitleText)
                                    .miaoInputField()
                            }
                        }

                        if let job = previewJob {
                            ThermalPaperPreviewCard(
                                image: job.previewImage,
                                widthPixels: job.widthPixels,
                                heightLines: job.heightLines,
                                dpi: ble.selectedModel.dpi
                            )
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
                        guard let job = previewJob else { return }
                        if !ble.isReadyToPrint {
                            switchToDeviceTab()
                            ble.lastError = "请先在“设备”页连接喵喵机"
                            return
                        }
                        ble.printJob(job)
                    } label: {
                        MiaoInlineIconLabel(title: "打印\(codeMode.rawValue)", systemImage: "printer.fill", spacing: 8)
                    }
                    .buttonStyle(MiaoPrimaryButtonStyle(isDisabled: previewJob == nil || ble.isPrinting))
                    .disabled(previewJob == nil || ble.isPrinting)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .background(MiaoTheme.canvas)
            }
            .background(MiaoTheme.canvas.ignoresSafeArea())
            .navigationTitle("二维码 / 条码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    ConnectionStatusPill(onTap: switchToDeviceTab)
                }
            }
            .onAppear { regenerate() }
            .onChange(of: codeMode) { _ in regenerate() }
            .onChange(of: payload) { _ in regenerate() }
            .onChange(of: titleText) { _ in regenerate() }
            .onChange(of: subtitleText) { _ in regenerate() }
            .onChange(of: wifiSSID) { _ in regenerate() }
            .onChange(of: wifiPassword) { _ in regenerate() }
            .onChange(of: wifiSecurity) { _ in regenerate() }
            .onChange(of: ble.selectedModel) { _ in regenerate() }
        }
    }

    private func regenerate() {
        let content = effectivePayload
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            previewJob = nil
            return
        }
        let width = ble.selectedModel.printWidthDots
        guard let card = ThermalImageProcessor.renderCodeCard(
            content: content,
            isBarcode: codeMode == .barcode,
            title: effectiveTitle,
            subtitle: effectiveSubtitle,
            targetWidth: width
        ) else {
            previewJob = nil
            return
        }
        let opts = ThermalProcessOptions(
            targetWidth: width,
            algorithm: .threshold,
            threshold: 160,
            brightness: 0,
            contrast: 1.0,
            invert: false,
            rotate90Clockwise: false
        )
        previewJob = ThermalImageProcessor.process(card, options: opts)
    }

    private func escapeWiFi(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: ":", with: "\\:")
    }
}
