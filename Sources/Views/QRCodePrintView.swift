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
        case .barcode:
            return payload
        case .qr:
            return payload
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("类型", selection: $codeMode) {
                        ForEach(CodeMode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)

                    VStack(spacing: 12) {
                        if codeMode == .wifi {
                            TextField("Wi-Fi 名称 (SSID)", text: $wifiSSID)
                                .textFieldStyle(.roundedBorder)
                            TextField("Wi-Fi 密码", text: $wifiPassword)
                                .textFieldStyle(.roundedBorder)
                            Picker("加密方式", selection: $wifiSecurity) {
                                Text("WPA / WPA2").tag("WPA")
                                Text("WEP").tag("WEP")
                                Text("无密码").tag("nopass")
                            }
                            .pickerStyle(.segmented)
                        } else {
                            HStack {
                                TextField(codeMode == .barcode ? "输入字母/数字条码内容" : "输入网址、文本或单号", text: $payload)
                                    .textFieldStyle(.roundedBorder)
                                Button {
                                    if let s = UIPasteboard.general.string {
                                        payload = s
                                    }
                                } label: {
                                    Image(systemName: "doc.on.clipboard")
                                }
                                .buttonStyle(.bordered)
                            }
                        }

                        TextField("顶部标题（可选）", text: $titleText)
                            .textFieldStyle(.roundedBorder)
                        TextField("底部备注（留空自动显示内容）", text: $subtitleText)
                            .textFieldStyle(.roundedBorder)
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                    if let job = previewJob {
                        ThermalPaperPreviewCard(
                            image: job.previewImage,
                            widthPixels: job.widthPixels,
                            heightLines: job.heightLines
                        )
                    }

                    Button {
                        guard let job = previewJob else { return }
                        if !ble.isReadyToPrint {
                            switchToDeviceTab()
                            ble.lastError = "请先连接喵喵机"
                            return
                        }
                        ble.printJob(job)
                    } label: {
                        Label("打印\(codeMode.rawValue)", systemImage: "printer.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(previewJob == nil || ble.isPrinting)
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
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
