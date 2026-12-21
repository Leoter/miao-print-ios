import SwiftUI

@main
struct MiaoPrintApp: App {
    @StateObject private var ble = PaperangBLEManager()

    init() {
        MiaoTheme.applyGlobalAppearance()
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(ble)
                .tint(MiaoTheme.accent)
        }
    }
}

struct RootTabView: View {
    @EnvironmentObject var ble: PaperangBLEManager
    @State private var selectedTab: Int = 0

    var body: some View {
        ZStack {
            TabView(selection: $selectedTab) {
                ImagePrintView(switchToDeviceTab: { selectedTab = 3 })
                    .tabItem {
                        Label("图片", systemImage: "photo.on.rectangle.angled")
                    }
                    .tag(0)

                MarkdownPrintView(switchToDeviceTab: { selectedTab = 3 })
                    .tabItem {
                        Label("Markdown", systemImage: "doc.richtext")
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

            // Bottom print progress floating card
            if ble.isPrinting {
                VStack {
                    Spacer()
                    PrintProgressBanner()
                        .padding(.horizontal, 16)
                        .padding(.bottom, 64)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Top lightweight success toast
            if let toast = ble.toastMessage {
                VStack {
                    MiaoToastBanner(message: toast)
                        .padding(.top, 54)
                    Spacer()
                }
                .allowsHitTesting(false)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: ble.isPrinting)
        .animation(.easeInOut(duration: 0.22), value: ble.toastMessage)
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
