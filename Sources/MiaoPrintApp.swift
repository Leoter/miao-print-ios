import SwiftUI

@main
struct MiaoPrintApp: App {
    @StateObject private var ble = PaperangBLEManager()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(ble)
                .tint(Color(red: 0.96, green: 0.43, blue: 0.25))
        }
    }
}

struct RootTabView: View {
    @EnvironmentObject var ble: PaperangBLEManager
    @State private var selectedTab: Int = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                MarkdownPrintView(switchToDeviceTab: { selectedTab = 3 })
                    .tabItem {
                        Label("Markdown", systemImage: "doc.richtext")
                    }
                    .tag(0)

                ImagePrintView(switchToDeviceTab: { selectedTab = 3 })
                    .tabItem {
                        Label("图片", systemImage: "photo.on.rectangle.angled")
                    }
                    .tag(1)

                QRCodePrintView(switchToDeviceTab: { selectedTab = 3 })
                    .tabItem {
                        Label("码/标签", systemImage: "qrcode")
                    }
                    .tag(2)

                DeviceControlView()
                    .tabItem {
                        Label("设备", systemImage: ble.isReadyToPrint ? "printer.filled.and.paper" : "antenna.radiowaves.left.and.right")
                    }
                    .tag(3)
            }

            if ble.isPrinting {
                PrintProgressBanner()
                    .padding(.horizontal, 16)
                    .padding(.bottom, 60)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: ble.isPrinting)
        .alert("提示", isPresented: Binding(
            get: { ble.lastError != nil },
            set: { if !$0 { ble.lastError = nil } }
        )) {
            Button("确定", role: .cancel) { ble.lastError = nil }
        } message: {
            Text(ble.lastError ?? "")
        }
    }
}

struct ConnectionStatusPill: View {
    @EnvironmentObject var ble: PaperangBLEManager
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Circle()
                    .fill(ble.isReadyToPrint ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
                Text(ble.isReadyToPrint ? (ble.deviceInfo.modelName ?? ble.selectedModel.rawValue) : "未连接")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                if let bat = ble.deviceInfo.batteryPercent, ble.isReadyToPrint {
                    Text("\(bat)%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color(.secondarySystemBackground))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct PrintProgressBanner: View {
    @EnvironmentObject var ble: PaperangBLEManager

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "printer.fill")
                    .foregroundStyle(Color.accentColor)
                Text(ble.printStatusMessage.isEmpty ? "正在打印..." : ble.printStatusMessage)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text("\(Int(ble.printProgress * 100))%")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
                Button("取消") {
                    ble.cancelPrint()
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            ProgressView(value: ble.printProgress)
        }
        .padding(14)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.14), radius: 12, y: 4)
    }
}

struct ThermalPaperPreviewCard: View {
    let image: UIImage
    let widthPixels: Int
    let heightLines: Int

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Label("热敏纸预览（所见即所得）", systemImage: "eye")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(widthPixels) × \(heightLines) px")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Image(uiImage: image)
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.black.opacity(0.12), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
