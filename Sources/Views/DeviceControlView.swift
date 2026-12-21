import CoreBluetooth
import SwiftUI
import UIKit

struct DeviceControlView: View {
    @EnvironmentObject var ble: PaperangBLEManager

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Hero device banner (LiveContainer LCAppBanner inspired)
                    MiaoCard(tinted: true) {
                        VStack(spacing: 14) {
                            HStack(spacing: 14) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(MiaoTheme.accent)
                                        .frame(width: 56, height: 56)
                                    Image(systemName: ble.isReadyToPrint ? "printer.filled.and.paper" : "antenna.radiowaves.left.and.right")
                                        .font(.title2.weight(.semibold))
                                        .foregroundStyle(MiaoTheme.onAccent)
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(ble.connectionStatusText)
                                        .font(.headline)
                                        .lineLimit(1)
                                    Text(ble.selectedModel.displayName)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if ble.connectedPeripheral != nil {
                                    Button("断开") {
                                        ble.disconnect()
                                    }
                                    .buttonStyle(MiaoSecondaryButtonStyle(compact: true))
                                } else {
                                    Button(ble.isScanning ? "停止" : "扫描") {
                                        if ble.isScanning { ble.stopScan() } else { ble.startScan() }
                                    }
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(MiaoTheme.onAccent)
                                    .padding(.horizontal, 14)
                                    .frame(height: 32)
                                    .background(Capsule().fill(MiaoTheme.accent))
                                    .buttonStyle(.plain)
                                }
                            }

                            if ble.isReadyToPrint {
                                Divider().overlay(MiaoTheme.border)

                                HStack(spacing: 10) {
                                    telemetryChip(icon: "battery.100", title: "电量", value: ble.deviceInfo.batteryPercent.map { "\($0)%" } ?? "--")
                                    telemetryChip(icon: "thermometer.medium", title: "温度", value: ble.deviceInfo.temperatureCelsius.map { "\($0)°C" } ?? "--")
                                    telemetryChip(icon: "cpu", title: "固件", value: ble.deviceInfo.firmwareVersion ?? "--")
                                    telemetryChip(icon: "tag", title: "型号", value: ble.deviceInfo.modelName ?? "--")
                                }

                                HStack(spacing: 8) {
                                    Button {
                                        ble.feedPaper(lines: 100)
                                    } label: {
                                        MiaoInlineIconLabel(title: "走纸", systemImage: "arrow.up.doc", spacing: 5)
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(MiaoSecondaryButtonStyle(compact: true))

                                    Button {
                                        ble.printHardwareSelfTest()
                                    } label: {
                                        MiaoInlineIconLabel(title: "自检页", systemImage: "doc.plaintext", spacing: 5)
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(MiaoSecondaryButtonStyle(compact: true))

                                    Button {
                                        ble.refreshDeviceStatus()
                                    } label: {
                                        Image(systemName: "arrow.clockwise")
                                    }
                                    .buttonStyle(MiaoSecondaryButtonStyle(compact: true))
                                }
                            }
                        }
                    }

                    // Bluetooth Discovery Section
                    HStack {
                        MiaoSectionHeader(title: "蓝牙设备（免登录直连）")
                        Spacer()
                        HStack(spacing: 6) {
                            Text("全部")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Toggle("全部蓝牙", isOn: $ble.showAllBLEDevices)
                                .labelsHidden()
                                .scaleEffect(0.85)
                        }
                    }

                    if ble.visiblePrinters.isEmpty {
                        MiaoCard {
                            VStack(spacing: 12) {
                                if ble.isScanning {
                                    ProgressView().tint(MiaoTheme.accent)
                                    Text("正在搜索附近的喵喵机，请确认开机并绿灯常亮...")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .multilineTextAlignment(.center)
                                } else {
                                    Text("暂未发现设备，点击下方开始扫描")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Button {
                                        ble.startScan()
                                    } label: {
                                        MiaoInlineIconLabel(title: "扫描附近喵喵机", systemImage: "magnifyingglass", spacing: 6)
                                    }
                                    .buttonStyle(MiaoPrimaryButtonStyle())
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        }
                    } else {
                        VStack(spacing: 10) {
                            ForEach(ble.visiblePrinters) { item in
                                MiaoCard(padding: 14) {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .fill(item.isLikelyPaperang ? MiaoTheme.bannerTint : MiaoTheme.subtleSurface)
                                                .frame(width: 44, height: 44)
                                            Image(systemName: item.isLikelyPaperang ? "printer.fill" : "dot.radiowaves.left.and.right")
                                                .foregroundStyle(item.isLikelyPaperang ? MiaoTheme.accent : .secondary)
                                        }

                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 6) {
                                                Text(item.name)
                                                    .font(.subheadline.weight(.semibold))
                                                    .lineLimit(1)
                                                if item.isLikelyPaperang {
                                                    Text("Paperang")
                                                        .font(.caption2.weight(.semibold))
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(MiaoTheme.bannerTint)
                                                        .foregroundStyle(MiaoTheme.accent)
                                                        .clipShape(Capsule())
                                                }
                                            }
                                            Text("\(item.rssi) dBm · \(item.advertisedServices.isEmpty ? "\(item.id.uuidString.prefix(13))..." : item.advertisedServices.joined(separator: ", "))")
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }

                                        Spacer()

                                        Button {
                                            ble.connect(to: item)
                                        } label: {
                                            if ble.connectingPeripheralID == item.id {
                                                ProgressView()
                                                    .controlSize(.small)
                                                    .tint(MiaoTheme.onAccent)
                                                    .frame(width: 44, height: 32)
                                            } else {
                                                Text("连接")
                                                    .font(.caption.weight(.semibold))
                                                    .foregroundStyle(MiaoTheme.onAccent)
                                                    .padding(.horizontal, 14)
                                                    .frame(height: 32)
                                            }
                                        }
                                        .background(Capsule().fill(MiaoTheme.accent))
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            if !ble.isScanning {
                                Button {
                                    ble.startScan()
                                } label: {
                                    MiaoInlineIconLabel(title: "重新扫描", systemImage: "arrow.clockwise", spacing: 6)
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(MiaoSecondaryButtonStyle(compact: false))
                            }
                        }
                    }

                    // Print Parameters Section
                    MiaoSectionHeader(title: "打印参数")

                    MiaoCard {
                        VStack(spacing: 14) {
                            HStack(spacing: 8) {
                                ForEach(PaperangModel.allCases) { m in
                                    let selected = ble.selectedModel == m
                                    Button {
                                        ble.selectedModel = m
                                    } label: {
                                        Text(m.shortName)
                                            .font(.subheadline.weight(.semibold))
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

                            Divider().overlay(MiaoTheme.border)

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("打印浓度").font(.subheadline)
                                    Spacer()
                                    Text("\(ble.heatDensity)%")
                                        .font(.subheadline.monospacedDigit().weight(.semibold))
                                        .foregroundStyle(MiaoTheme.accent)
                                }
                                Slider(value: Binding(
                                    get: { Double(ble.heatDensity) },
                                    set: { ble.heatDensity = Int($0) }
                                ), in: 10...100, step: 5) { editing in
                                    if !editing { ble.applyHeatDensity() }
                                }
                                .tint(MiaoTheme.accent)
                            }

                            Divider().overlay(MiaoTheme.border)

                            Stepper("打印前走纸：\(ble.feedBeforeLines) 行", value: $ble.feedBeforeLines, in: 0...200, step: 8)
                                .font(.subheadline)
                            Stepper("打印后走纸：\(ble.feedAfterLines) 行", value: $ble.feedAfterLines, in: 0...400, step: 15)
                                .font(.subheadline)
                        }
                    }

                    // Diagnostics Link
                    MiaoSectionHeader(title: "协议兼容与诊断")

                    NavigationLink {
                        BLEDiagnosticsView()
                    } label: {
                        MiaoCard(padding: 14) {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(MiaoTheme.bannerTint)
                                        .frame(width: 40, height: 40)
                                    Image(systemName: "wrench.and.screwdriver.fill")
                                        .foregroundStyle(MiaoTheme.accent)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("GATT 特征与收发日志")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text("MTU \(ble.negotiatedMTU) · 日志 \(ble.logs.count) 条")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .background(MiaoTheme.canvas.ignoresSafeArea())
            .navigationTitle("设备管理")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if !ble.isReadyToPrint && ble.connectedPeripheral == nil && !ble.isScanning && ble.bluetoothState == .poweredOn {
                    ble.startScan()
                }
            }
        }
    }

    private func telemetryChip(icon: String, title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(MiaoTheme.accent)
            Text(value)
                .font(.caption.weight(.bold))
                .lineLimit(1)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(MiaoTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct BLEDiagnosticsView: View {
    @EnvironmentObject var ble: PaperangBLEManager
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                MiaoSectionHeader(title: "传输与兼容选项")

                MiaoCard {
                    VStack(spacing: 12) {
                        HStack {
                            Text("写入模式").font(.subheadline)
                            Spacer()
                            Picker("写入模式", selection: $ble.writeMode) {
                                ForEach(BLEWriteMode.allCases) { m in
                                    Text(m.rawValue).tag(m)
                                }
                            }
                            .pickerStyle(.menu)
                        }

                        Divider().overlay(MiaoTheme.border)
                        Stepper("分片间隔：\(ble.interChunkDelayMs) ms", value: $ble.interChunkDelayMs, in: 0...60, step: 2)
                            .font(.subheadline)

                        Divider().overlay(MiaoTheme.border)
                        HStack {
                            Text("单帧载荷上限").font(.subheadline)
                            Spacer()
                            Picker("单帧载荷上限", selection: $ble.maxPacketPayloadBytes) {
                                Text("1008 B (默认)").tag(1008)
                                Text("504 B (稳健)").tag(504)
                                Text("288 B (保守)").tag(288)
                            }
                            .pickerStyle(.menu)
                        }

                        Divider().overlay(MiaoTheme.border)
                        Toggle("浓度指令用 1 字节 (兼容旧固件)", isOn: $ble.useSingleByteDensity)
                            .font(.subheadline)
                        Toggle("跳过密钥握手（直用 0x35769521）", isOn: $ble.useStandardCRCSeed)
                            .font(.subheadline)
                    }
                }

                MiaoSectionHeader(title: "已发现的 GATT 特征", trailing: "\(ble.discoveredCharacteristics.count) 个")

                if ble.discoveredCharacteristics.isEmpty {
                    MiaoCard {
                        Text("连接设备后将自动列出全部 Service 与 Characteristic UUID")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    VStack(spacing: 10) {
                        ForEach(ble.discoveredCharacteristics) { item in
                            MiaoCard(padding: 12) {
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
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(isActive ? MiaoTheme.onAccent : MiaoTheme.accent)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(Capsule().fill(isActive ? MiaoTheme.accent : MiaoTheme.bannerTint))
                                            .buttonStyle(.plain)
                                        }
                                        if item.canNotify {
                                            let isActive = ble.activeNotifyCharacteristicUUID == item.characteristicUUID
                                            Button(isActive ? "当前通知通道" : "设为通知通道") {
                                                ble.selectNotifyCharacteristic(id: item.id)
                                            }
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(isActive ? .white : .secondary)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(Capsule().fill(isActive ? Color.blue : MiaoTheme.subtleSurface))
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                MiaoSectionHeader(title: "收发日志", trailing: "\(ble.logs.count) 条")

                MiaoCard(padding: 12) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Button {
                                copyLogs()
                            } label: {
                                MiaoInlineIconLabel(title: copied ? "已复制" : "复制完整诊断日志", systemImage: "doc.on.doc", spacing: 5)
                            }
                            .buttonStyle(MiaoSecondaryButtonStyle(compact: true))

                            Spacer()

                            Button("清空") {
                                ble.clearLogs()
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.red)
                        }

                        Divider().overlay(MiaoTheme.border)

                        if ble.logs.isEmpty {
                            Text("暂无日志")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            LazyVStack(alignment: .leading, spacing: 4) {
                                ForEach(ble.logs.reversed()) { entry in
                                    Text(entry.formattedLine)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(entry.direction == "ERR" ? .red : (entry.direction == "RX" ? MiaoTheme.accent : .primary))
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(MiaoTheme.canvas.ignoresSafeArea())
        .navigationTitle("BLE 诊断")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(copied ? "已复制" : "复制日志") {
                    copyLogs()
                }
                .fontWeight(.semibold)
            }
        }
    }

    private func copyLogs() {
        UIPasteboard.general.string = ble.exportedLogText
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
    }
}
