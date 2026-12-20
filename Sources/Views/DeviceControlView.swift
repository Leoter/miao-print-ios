import SwiftUI
import UIKit

struct DeviceControlView: View {
    @EnvironmentObject var ble: PaperangBLEManager

    var body: some View {
        NavigationStack {
            List {
                // Status card
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: ble.isReadyToPrint ? "printer.filled.and.paper" : "antenna.radiowaves.left.and.right")
                                .font(.title2)
                                .foregroundStyle(ble.isReadyToPrint ? Color.green : Color.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ble.connectionStatusText)
                                    .font(.headline)
                                Text(ble.selectedModel.displayName)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if ble.connectedPeripheral != nil {
                                Button("断开", role: .destructive) {
                                    ble.disconnect()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }

                        if ble.isReadyToPrint {
                            Divider()
                            HStack(spacing: 16) {
                                statusBadge(icon: "battery.100", title: "电量", value: ble.deviceInfo.batteryPercent.map { "\($0)%" } ?? "--")
                                statusBadge(icon: "thermometer.medium", title: "温度", value: ble.deviceInfo.temperatureCelsius.map { "\($0)°C" } ?? "--")
                                statusBadge(icon: "cpu", title: "固件", value: ble.deviceInfo.firmwareVersion ?? "--")
                                statusBadge(icon: "tag", title: "型号", value: ble.deviceInfo.modelName ?? "--")
                            }

                            HStack(spacing: 10) {
                                Button {
                                    ble.feedPaper(lines: 100)
                                } label: {
                                    Label("走纸", systemImage: "arrow.up.doc")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                Button {
                                    ble.printHardwareSelfTest()
                                } label: {
                                    Label("打印自检页", systemImage: "checklist.checked")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                Button {
                                    ble.refreshDeviceStatus()
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                // BLE Scanner
                Section {
                    HStack {
                        Button {
                            if ble.isScanning {
                                ble.stopScan()
                            } else {
                                ble.startScan()
                            }
                        } label: {
                            HStack {
                                if ble.isScanning {
                                    ProgressView().controlSize(.small)
                                    Text("停止扫描")
                                } else {
                                    Image(systemName: "magnifyingglass")
                                    Text("扫描附近喵喵机")
                                }
                            }
                        }
                        Spacer()
                        Toggle("全部蓝牙", isOn: $ble.showAllBLEDevices)
                            .labelsHidden()
                        Text("全部")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if ble.visiblePrinters.isEmpty {
                        Text(ble.isScanning ? "正在搜索蓝牙信号，请确保喵喵机已开机..." : "点击上方按钮扫描设备；如未识别到，可打开右侧“全部”开关")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(ble.visiblePrinters) { item in
                            Button {
                                ble.connect(to: item)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(item.name)
                                                .font(.body.weight(.medium))
                                                .foregroundStyle(.primary)
                                            if item.isLikelyPaperang {
                                                Text("Paperang")
                                                    .font(.caption2.weight(.semibold))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color.accentColor.opacity(0.15))
                                                    .foregroundStyle(Color.accentColor)
                                                    .clipShape(Capsule())
                                            }
                                        }
                                        Text(item.advertisedServices.isEmpty ? "\(item.id.uuidString.prefix(13))..." : "服务: \(item.advertisedServices.joined(separator: ", "))")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Text("\(item.rssi) dBm")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    Text("蓝牙连接（免登录直连）")
                }

                // Print settings
                Section("打印参数") {
                    Picker("打印机型号", selection: $ble.selectedModel) {
                        ForEach(PaperangModel.allCases) { m in
                            Text(m.shortName).tag(m)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("打印浓度")
                            Spacer()
                            Text("\(ble.heatDensity)%")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: Binding(
                            get: { Double(ble.heatDensity) },
                            set: { ble.heatDensity = Int($0) }
                        ), in: 10...100, step: 5) { editing in
                            if !editing { ble.applyHeatDensity() }
                        }
                    }

                    Stepper("打印前走纸：\(ble.feedBeforeLines) 行", value: $ble.feedBeforeLines, in: 0...200, step: 8)
                    Stepper("打印后走纸：\(ble.feedAfterLines) 行", value: $ble.feedAfterLines, in: 0...400, step: 15)
                }

                // Diagnostics & Compatibility
                Section("BLE 协议兼容与诊断") {
                    NavigationLink {
                        BLEDiagnosticsView()
                    } label: {
                        HStack {
                            Label("GATT 特征与收发日志", systemImage: "wrench.and.screwdriver")
                            Spacer()
                            Text("MTU \(ble.negotiatedMTU)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("设备管理")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func statusBadge(icon: String, title: String, value: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct BLEDiagnosticsView: View {
    @EnvironmentObject var ble: PaperangBLEManager
    @State private var copied = false

    var body: some View {
        List {
            Section("传输与兼容选项") {
                Picker("写入模式", selection: $ble.writeMode) {
                    ForEach(BLEWriteMode.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                Stepper("分片发送间隔：\(ble.interChunkDelayMs) ms", value: $ble.interChunkDelayMs, in: 0...60, step: 2)
                Picker("单帧载荷上限", selection: $ble.maxPacketPayloadBytes) {
                    Text("1008 B (P2 14行 · 默认)").tag(1008)
                    Text("504 B (P2 7行 · 稳健)").tag(504)
                    Text("288 B (P2 4行 · 保守)").tag(288)
                }
                Toggle("浓度指令用 1 字节 (兼容旧固件)", isOn: $ble.useSingleByteDensity)
                Toggle("跳过密钥握手（直用 0x35769521）", isOn: $ble.useStandardCRCSeed)
            }

            Section("已发现的 GATT 特征（点击可手动切换通道）") {
                if ble.discoveredCharacteristics.isEmpty {
                    Text("连接设备后将自动列出全部 Service 与 Characteristic UUID")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(ble.discoveredCharacteristics) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.characteristicUUID)
                                .font(.caption.monospaced().weight(.semibold))
                            Text("Service: \(item.serviceUUID) · [\(item.propertiesDescription)]")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                            HStack(spacing: 8) {
                                if item.canWrite || item.canWriteWithoutResponse {
                                    let isActive = ble.activeWriteCharacteristicUUID == item.characteristicUUID
                                    Button(isActive ? "当前写通道" : "设为写通道") {
                                        ble.selectWriteCharacteristic(id: item.id)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                    .tint(isActive ? .green : .accentColor)
                                }
                                if item.canNotify {
                                    let isActive = ble.activeNotifyCharacteristicUUID == item.characteristicUUID
                                    Button(isActive ? "当前通知通道" : "设为通知通道") {
                                        ble.selectNotifyCharacteristic(id: item.id)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                    .tint(isActive ? .blue : .secondary)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            Section {
                HStack {
                    Button {
                        UIPasteboard.general.string = ble.exportedLogText
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    } label: {
                        Label(copied ? "已复制" : "复制完整诊断日志", systemImage: "doc.on.doc")
                    }
                    Spacer()
                    Button("清空", role: .destructive) {
                        ble.clearLogs()
                    }
                }

                if ble.logs.isEmpty {
                    Text("暂无日志")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(ble.logs.reversed()) { entry in
                        Text(entry.formattedLine)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(entry.direction == "ERR" ? .red : (entry.direction == "RX" ? .blue : .primary))
                    }
                }
            } header: {
                Text("收发日志 (\(ble.logs.count))")
            }
        }
        .navigationTitle("BLE 诊断")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(copied ? "已复制" : "复制日志") {
                    UIPasteboard.general.string = ble.exportedLogText
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                }
            }
        }
    }
}
