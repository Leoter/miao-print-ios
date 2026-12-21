import CoreBluetooth
import Foundation
import UIKit

struct DiscoveredPrinter: Identifiable, Equatable {
    let id: UUID
    let peripheral: CBPeripheral
    var name: String
    var rssi: Int
    var advertisedServices: [String]
    var isLikelyPaperang: Bool
    var lastSeen: Date

    static func == (lhs: DiscoveredPrinter, rhs: DiscoveredPrinter) -> Bool {
        lhs.id == rhs.id &&
        lhs.name == rhs.name &&
        lhs.rssi == rhs.rssi &&
        lhs.advertisedServices == rhs.advertisedServices &&
        lhs.isLikelyPaperang == rhs.isLikelyPaperang
    }
}

struct DiscoveredCharacteristicInfo: Identifiable, Hashable {
    let id: String
    let serviceUUID: String
    let characteristicUUID: String
    let propertiesDescription: String
    let canWrite: Bool
    let canWriteWithoutResponse: Bool
    let canNotify: Bool
}

struct BLELogEntry: Identifiable {
    let id = UUID()
    let timestamp: Date
    let direction: String // INFO, TX, RX, ERR
    let message: String

    var formattedLine: String {
        let f = Self.formatter.string(from: timestamp)
        return "[\(f)] [\(direction)] \(message)"
    }

    private static let formatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss.SSS"
        return df
    }()
}

struct PrinterDeviceInfo {
    var modelName: String?
    var firmwareVersion: String?
    var serialNumber: String?
    var batteryPercent: Int?
    var voltageMillivolts: Int?
    var temperatureCelsius: Int?
    var heatDensity: Int?
    var statusHex: String?
    var btMacHex: String?
}

enum BLEWriteMode: String, CaseIterable, Identifiable {
    case withoutResponse = "快速无应答 (推荐)"
    case withResponse = "稳健带应答"

    var id: String { rawValue }
}

@MainActor
final class PaperangBLEManager: NSObject, ObservableObject {
    // MARK: - Published Connection State
    @Published var bluetoothState: CBManagerState = .unknown
    @Published var isScanning: Bool = false
    @Published var showAllBLEDevices: Bool = false
    @Published var discoveredPrinters: [DiscoveredPrinter] = []
    @Published var connectedPeripheral: CBPeripheral?
    @Published var connectingPeripheralID: UUID?
    @Published var connectionStatusText: String = "未连接"
    @Published var isReadyToPrint: Bool = false
    @Published var isPrinting: Bool = false
    @Published var printProgress: Double = 0
    @Published var printStatusMessage: String = ""
    @Published var lastError: String?
    @Published var toastMessage: String?

    // MARK: - Device Telemetry & GATT Discovery
    @Published var deviceInfo = PrinterDeviceInfo()
    @Published var discoveredCharacteristics: [DiscoveredCharacteristicInfo] = []
    @Published var activeWriteCharacteristicUUID: String?
    @Published var activeNotifyCharacteristicUUID: String?
    @Published var negotiatedMTU: Int = 20
    @Published var logs: [BLELogEntry] = []

    // MARK: - Persistent Printer Settings
    @Published var selectedModel: PaperangModel {
        didSet { UserDefaults.standard.set(selectedModel.rawValue, forKey: Keys.model) }
    }
    @Published var heatDensity: Int {
        didSet { UserDefaults.standard.set(heatDensity, forKey: Keys.density) }
    }
    @Published var feedBeforeLines: Int {
        didSet { UserDefaults.standard.set(feedBeforeLines, forKey: Keys.feedBefore) }
    }
    @Published var feedAfterLines: Int {
        didSet { UserDefaults.standard.set(feedAfterLines, forKey: Keys.feedAfter) }
    }
    @Published var writeMode: BLEWriteMode {
        didSet { UserDefaults.standard.set(writeMode.rawValue, forKey: Keys.writeMode) }
    }
    @Published var interChunkDelayMs: Int {
        didSet { UserDefaults.standard.set(interChunkDelayMs, forKey: Keys.chunkDelay) }
    }
    @Published var useSingleByteDensity: Bool {
        didSet { UserDefaults.standard.set(useSingleByteDensity, forKey: Keys.singleByteDensity) }
    }
    @Published var maxPacketPayloadBytes: Int {
        didSet { UserDefaults.standard.set(maxPacketPayloadBytes, forKey: Keys.maxPayload) }
    }
    @Published var useStandardCRCSeed: Bool {
        didSet { UserDefaults.standard.set(useStandardCRCSeed, forKey: Keys.standardCRC) }
    }

    /// Handshake packet (SET_CRC_KEY = 0x18) always authenticates against factory seed 0x35769521
    /// and carries payload (newKey ^ 0x35769521). Sending 0x35769521 XORs the printer's session key
    /// to 0x00000000, so all subsequent frames (TX & RX) use 0x00000000 unless legacy mode is toggled.
    var sessionCRCSeed: UInt32 {
        useStandardCRCSeed ? PaperangProtocol.defaultCRCSeed : PaperangProtocol.standardCRCSeed
    }

    var visiblePrinters: [DiscoveredPrinter] {
        let base = showAllBLEDevices ? discoveredPrinters : discoveredPrinters.filter { $0.isLikelyPaperang }
        return base.sorted { lhs, rhs in
            if lhs.isLikelyPaperang != rhs.isLikelyPaperang {
                return lhs.isLikelyPaperang
            }
            return lhs.rssi > rhs.rssi
        }
    }

    // MARK: - Private BLE Plumbing
    private var centralManager: CBCentralManager!
    private var writeCharacteristic: CBCharacteristic?
    private var notifyCharacteristic: CBCharacteristic?
    private var characteristicLookup: [String: CBCharacteristic] = [:]
    private let frameParser = PaperangFrameParser()
    private var cancelPrintRequested = false
    private var activePrintTask: Task<Void, Never>?

    private var writeResponseContinuation: CheckedContinuation<Error?, Never>?
    private var readyToWriteContinuation: CheckedContinuation<Void, Never>?

    private enum Keys {
        static let lastPeripheralID = "miaoprint.lastPeripheralID"
        static let model = "miaoprint.model"
        static let density = "miaoprint.density"
        static let feedBefore = "miaoprint.feedBefore"
        static let feedAfter = "miaoprint.feedAfter"
        static let writeMode = "miaoprint.writeMode"
        static let chunkDelay = "miaoprint.chunkDelay"
        static let singleByteDensity = "miaoprint.singleByteDensity"
        static let maxPayload = "miaoprint.maxPayload"
        static let standardCRC = "miaoprint.standardCRC"
    }

    override init() {
        let defaults = UserDefaults.standard
        self.selectedModel = PaperangModel(rawValue: defaults.string(forKey: Keys.model) ?? "") ?? .p2
        let savedDensity = defaults.object(forKey: Keys.density) as? Int
        self.heatDensity = savedDensity ?? 75
        let savedFeedBefore = defaults.object(forKey: Keys.feedBefore) as? Int
        self.feedBeforeLines = savedFeedBefore ?? 24
        let savedFeedAfter = defaults.object(forKey: Keys.feedAfter) as? Int
        self.feedAfterLines = savedFeedAfter ?? 150
        self.writeMode = BLEWriteMode(rawValue: defaults.string(forKey: Keys.writeMode) ?? "") ?? .withoutResponse
        let savedDelay = defaults.object(forKey: Keys.chunkDelay) as? Int
        self.interChunkDelayMs = savedDelay ?? 12
        self.useSingleByteDensity = defaults.bool(forKey: Keys.singleByteDensity)
        let savedPayload = defaults.object(forKey: Keys.maxPayload) as? Int
        self.maxPacketPayloadBytes = savedPayload ?? 1008
        self.useStandardCRCSeed = defaults.bool(forKey: Keys.standardCRC)

        super.init()
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    // MARK: - Logging
    func log(_ direction: String, _ message: String) {
        logs.append(BLELogEntry(timestamp: Date(), direction: direction, message: message))
        if logs.count > 300 {
            logs.removeFirst(logs.count - 300)
        }
    }

    func clearLogs() {
        logs.removeAll()
    }

    var exportedLogText: String {
        var lines: [String] = []
        lines.append("MiaoPrint Diagnostic Log")
        lines.append("Model: \(selectedModel.displayName) | MTU: \(negotiatedMTU) | WriteMode: \(writeMode.rawValue)")
        lines.append("WriteChar: \(activeWriteCharacteristicUUID ?? "nil") | NotifyChar: \(activeNotifyCharacteristicUUID ?? "nil")")
        lines.append("--- Discovered Characteristics ---")
        for item in discoveredCharacteristics {
            lines.append("  SVC \(item.serviceUUID) -> CHR \(item.characteristicUUID) [\(item.propertiesDescription)]")
        }
        lines.append("--- Events ---")
        lines.append(contentsOf: logs.map(\.formattedLine))
        return lines.joined(separator: "\n")
    }

    func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if self.toastMessage == message {
                self.toastMessage = nil
            }
        }
    }

    // MARK: - Scan / Connect
    func startScan() {
        guard centralManager.state == .poweredOn else {
            lastError = "蓝牙尚未开启，请先在系统设置中打开蓝牙。"
            return
        }
        lastError = nil
        discoveredPrinters.removeAll()
        isScanning = true
        connectionStatusText = connectedPeripheral == nil ? "正在扫描附近蓝牙..." : connectionStatusText
        log("INFO", "开始扫描 BLE 外设")
        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
    }

    func stopScan() {
        if isScanning {
            centralManager.stopScan()
            isScanning = false
            log("INFO", "停止扫描")
            if connectedPeripheral == nil {
                connectionStatusText = "未连接"
            }
        }
    }

    func connect(to printer: DiscoveredPrinter) {
        stopScan()
        lastError = nil
        if let existing = connectedPeripheral, existing.identifier != printer.id {
            centralManager.cancelPeripheralConnection(existing)
        }
        connectionStatusText = "正在连接 \(printer.name)..."
        log("INFO", "连接外设 \(printer.name) (\(printer.id.uuidString))")
        connectingPeripheralID = printer.id
        connectedPeripheral = printer.peripheral
        printer.peripheral.delegate = self
        centralManager.connect(printer.peripheral, options: nil)
    }

    func tryAutoReconnect() {
        guard centralManager.state == .poweredOn, connectedPeripheral == nil else { return }
        guard let saved = UserDefaults.standard.string(forKey: Keys.lastPeripheralID),
              let uuid = UUID(uuidString: saved) else { return }
        let peripherals = centralManager.retrievePeripherals(withIdentifiers: [uuid])
        guard let target = peripherals.first else { return }
        let name = target.name ?? "上次连接的喵喵机"
        log("INFO", "尝试自动回连 \(name) (\(uuid.uuidString))")
        connectionStatusText = "自动回连 \(name)..."
        connectedPeripheral = target
        target.delegate = self
        centralManager.connect(target, options: nil)
    }

    func disconnect() {
        cancelPrint()
        guard let p = connectedPeripheral else { return }
        log("INFO", "主动断开连接 \(p.name ?? p.identifier.uuidString)")
        centralManager.cancelPeripheralConnection(p)
        cleanupConnectionState()
    }

    func selectWriteCharacteristic(id: String) {
        guard let ch = characteristicLookup[id] else { return }
        writeCharacteristic = ch
        activeWriteCharacteristicUUID = ch.uuid.uuidString
        updateMTU()
        isReadyToPrint = (connectedPeripheral?.state == .connected && writeCharacteristic != nil)
        log("INFO", "手动切换写特征 -> \(ch.uuid.uuidString) (MTU: \(negotiatedMTU))")
    }

    func selectNotifyCharacteristic(id: String) {
        guard let peripheral = connectedPeripheral, let ch = characteristicLookup[id] else { return }
        if let prev = notifyCharacteristic, prev != ch {
            peripheral.setNotifyValue(false, for: prev)
        }
        notifyCharacteristic = ch
        activeNotifyCharacteristicUUID = ch.uuid.uuidString
        peripheral.setNotifyValue(true, for: ch)
        log("INFO", "手动切换通知特征 -> \(ch.uuid.uuidString)")
    }

    // MARK: - High-level Printer Commands
    private func performCRCHandshake() async {
        guard !useStandardCRCSeed else { return }
        // Payload = 0x35769521 ^ 0x00000000 = 0x35769521, signed with factory seed 0x35769521.
        // Firmware computes newKey = payload ^ 0x35769521 = 0x00000000 for all subsequent packets.
        let pkt = PaperangProtocol.makeRegisterCRCKeyPacket(
            key: PaperangProtocol.defaultCRCSeed,
            crcSeed: PaperangProtocol.defaultCRCSeed
        )
        await sendFrame(pkt, label: "SET_CRC_KEY(->0x00000000)")
        try? await Task.sleep(nanoseconds: 100_000_000)
    }

    func refreshDeviceStatus() {
        guard isReadyToPrint else { return }
        Task {
            log("INFO", "查询设备信息与状态 (sessionCRC=0x\(String(format: "%08X", sessionCRCSeed)))...")
            await performCRCHandshake()
            let queries: [PaperangCommand] = [.getModel, .getVersion, .getBattery, .getVoltage, .getTemp, .getHeatDensity, .getStatus, .getSN]
            for cmd in queries {
                guard isReadyToPrint else { break }
                await sendFrame(PaperangProtocol.makeGetPacket(cmd, crcSeed: sessionCRCSeed), label: cmd.description)
                try? await Task.sleep(nanoseconds: 120_000_000)
            }
        }
    }

    func applyHeatDensity() {
        guard isReadyToPrint else { return }
        Task {
            let pkt = PaperangProtocol.makeSetHeatDensityPacket(
                density: heatDensity,
                useSingleByte: useSingleByteDensity,
                crcSeed: sessionCRCSeed
            )
            await sendFrame(pkt, label: "SET_HEAT_DENSITY(\(heatDensity))")
        }
    }

    func feedPaper(lines: Int = 80) {
        guard isReadyToPrint else { return }
        let clamped = UInt16(max(1, min(1000, lines)))
        Task {
            await sendFrame(PaperangProtocol.makeFeedPacket(lines: clamped, crcSeed: sessionCRCSeed), label: "FEED(\(clamped))")
        }
    }

    func printHardwareSelfTest() {
        guard isReadyToPrint else { return }
        Task {
            await performCRCHandshake()
            await sendFrame(PaperangProtocol.makeTestPagePacket(crcSeed: sessionCRCSeed), label: "PRINT_TEST_PAGE")
        }
    }

    func cancelPrint() {
        cancelPrintRequested = true
        activePrintTask?.cancel()
        activePrintTask = nil
        if isPrinting {
            isPrinting = false
            printStatusMessage = "已取消打印"
            log("INFO", "用户取消当前打印任务")
        }
    }

    func printJob(_ job: ThermalPrintJob) {
        guard isReadyToPrint else {
            lastError = "请先连接喵喵机再打印"
            return
        }
        guard !isPrinting else {
            lastError = "当前已有打印任务正在进行"
            return
        }
        lastError = nil
        cancelPrintRequested = false
        isPrinting = true
        printProgress = 0
        printStatusMessage = "准备打印 (\(job.widthPixels)×\(job.heightLines)px)..."

        activePrintTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isPrinting = false
                self.activePrintTask = nil
            }

            let seed = self.sessionCRCSeed
            let packets = PaperangProtocol.makeBitmapPackets(
                bitmapData: job.bitmapData,
                widthBytes: job.widthBytes,
                maxPayloadBytes: self.maxPacketPayloadBytes,
                crcSeed: seed
            )
            guard !packets.isEmpty else {
                self.lastError = "位图数据为空，无法打印"
                return
            }

            self.log("INFO", "开始打印任务: \(job.widthPixels)x\(job.heightLines)px, \(job.bitmapData.count)B, 分 \(packets.count) 帧")

            // 1. Handshake & config
            await self.performCRCHandshake()
            await self.sendFrame(PaperangProtocol.makeSetPaperTypePacket(0, crcSeed: seed), label: "SET_PAPER_TYPE(0)")
            try? await Task.sleep(nanoseconds: 40_000_000)
            await self.sendFrame(
                PaperangProtocol.makeSetHeatDensityPacket(
                    density: self.heatDensity,
                    useSingleByte: self.useSingleByteDensity,
                    crcSeed: seed
                ),
                label: "SET_HEAT_DENSITY(\(self.heatDensity))"
            )
            try? await Task.sleep(nanoseconds: 40_000_000)

            if self.feedBeforeLines > 0 {
                await self.sendFrame(
                    PaperangProtocol.makeFeedPacket(lines: UInt16(min(500, self.feedBeforeLines)), crcSeed: seed),
                    label: "FEED_BEFORE(\(self.feedBeforeLines))"
                )
                try? await Task.sleep(nanoseconds: 50_000_000)
            }

            // 2. Stream bitmap packets
            for (idx, packet) in packets.enumerated() {
                if self.cancelPrintRequested || Task.isCancelled {
                    self.printStatusMessage = "打印已取消"
                    return
                }
                self.printStatusMessage = "正在发送第 \(idx + 1)/\(packets.count) 帧..."
                let ok = await self.writeRawData(packet, logDetail: idx == 0 || idx == packets.count - 1)
                if !ok {
                    self.lastError = "蓝牙写入中断，请检查连接后重试"
                    self.printStatusMessage = "打印失败"
                    return
                }
                self.printProgress = Double(idx + 1) / Double(packets.count)
            }

            // 3. Feed after printing so tear bar clears content
            if self.feedAfterLines > 0 && !self.cancelPrintRequested && !Task.isCancelled {
                self.printStatusMessage = "走纸中..."
                try? await Task.sleep(nanoseconds: 60_000_000)
                await self.sendFrame(
                    PaperangProtocol.makeFeedPacket(lines: UInt16(min(600, self.feedAfterLines)), crcSeed: seed),
                    label: "FEED_AFTER(\(self.feedAfterLines))"
                )
            }

            self.printProgress = 1.0
            self.printStatusMessage = "打印完成"
            self.log("INFO", "打印任务发送完成")
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            self.showToast("已发送到喵喵机")
        }
    }

    // MARK: - Low-level BLE Chunked Writer
    private func sendFrame(_ data: Data, label: String) async {
        log("TX", "\(label) (\(data.count)B): \(data.prefix(24).hexString)\(data.count > 24 ? " ..." : "")")
        _ = await writeRawData(data, logDetail: false)
    }

    private func writeRawData(_ data: Data, logDetail: Bool) async -> Bool {
        guard let peripheral = connectedPeripheral,
              peripheral.state == .connected,
              let characteristic = writeCharacteristic else {
            log("ERR", "写入失败：未连接或未找到写特征")
            return false
        }

        let desiredType: CBCharacteristicWriteType
        switch writeMode {
        case .withoutResponse:
            desiredType = characteristic.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        case .withResponse:
            desiredType = characteristic.properties.contains(.write) ? .withResponse : .withoutResponse
        }

        let maxLen = max(20, peripheral.maximumWriteValueLength(for: desiredType))
        negotiatedMTU = maxLen
        var offset = 0

        while offset < data.count {
            if cancelPrintRequested || Task.isCancelled { return false }
            let end = min(offset + maxLen, data.count)
            let chunk = data.subdata(in: offset..<end)

            if desiredType == .withoutResponse {
                if !peripheral.canSendWriteWithoutResponse {
                    await waitUntilReadyToWrite(peripheral: peripheral)
                }
                peripheral.writeValue(chunk, for: characteristic, type: .withoutResponse)
                if interChunkDelayMs > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(interChunkDelayMs) * 1_000_000)
                }
            } else {
                let err = await writeWithResponse(chunk, peripheral: peripheral, characteristic: characteristic)
                if let err {
                    log("ERR", "带应答写入失败: \(err.localizedDescription)")
                    return false
                }
            }

            offset = end
        }

        if logDetail {
            log("TX", "位图帧已写入 \(data.count)B (MTU=\(maxLen), mode=\(desiredType == .withoutResponse ? "noRsp" : "rsp"))")
        }
        return true
    }

    private func writeWithResponse(
        _ chunk: Data,
        peripheral: CBPeripheral,
        characteristic: CBCharacteristic
    ) async -> Error? {
        await withCheckedContinuation { continuation in
            self.writeResponseContinuation = continuation
            peripheral.writeValue(chunk, for: characteristic, type: .withResponse)
        }
    }

    private func waitUntilReadyToWrite(peripheral: CBPeripheral) async {
        if peripheral.canSendWriteWithoutResponse { return }
        await withCheckedContinuation { continuation in
            self.readyToWriteContinuation = continuation
        }
    }

    // MARK: - Helpers
    private func cleanupConnectionState() {
        connectedPeripheral = nil
        connectingPeripheralID = nil
        writeCharacteristic = nil
        notifyCharacteristic = nil
        activeWriteCharacteristicUUID = nil
        activeNotifyCharacteristicUUID = nil
        discoveredCharacteristics.removeAll()
        characteristicLookup.removeAll()
        deviceInfo = PrinterDeviceInfo()
        frameParser.reset()
        isReadyToPrint = false
        isPrinting = false
        connectionStatusText = "未连接"
        if let c = writeResponseContinuation {
            writeResponseContinuation = nil
            c.resume(returning: NSError(domain: "MiaoPrint", code: -1, userInfo: [NSLocalizedDescriptionKey: "蓝牙已断开"]))
        }
        if let r = readyToWriteContinuation {
            readyToWriteContinuation = nil
            r.resume()
        }
    }

    private func updateMTU() {
        guard let peripheral = connectedPeripheral else { return }
        let type: CBCharacteristicWriteType = (writeMode == .withoutResponse) ? .withoutResponse : .withResponse
        negotiatedMTU = max(20, peripheral.maximumWriteValueLength(for: type))
    }

    private func isLikelyPaperangDevice(name: String, serviceUUIDs: [String]) -> Bool {
        let lower = name.lowercased()
        let keywords = ["paperang", "miaomiao", "p2", "p1", "c1", "c2", "f1", "f2", "printer", "喵喵"]
        if keywords.contains(where: { lower.contains($0) }) {
            return true
        }
        let upperServices = Set(serviceUUIDs.map { $0.uppercased() })
        for uuid in PaperangProtocol.preferredServiceUUIDs {
            if upperServices.contains(uuid.uppercased()) {
                return true
            }
        }
        return false
    }

    private func autoSelectBestCharacteristics() {
        let all = Array(characteristicLookup.values)
        guard !all.isEmpty else { return }

        // 1. Pick write characteristic by priority list, then fallback to any writable characteristic in preferred service, then any writable.
        if let matched = matchCharacteristic(all, priorityUUIDs: PaperangProtocol.preferredWriteUUIDs, predicate: {
            $0.properties.contains(.writeWithoutResponse) || $0.properties.contains(.write)
        }) {
            writeCharacteristic = matched
        } else if let preferredSvcChar = all.first(where: { ch in
            let svc = ch.service?.uuid.uuidString.uppercased() ?? ""
            return PaperangProtocol.preferredServiceUUIDs.contains(svc) &&
                   (ch.properties.contains(.writeWithoutResponse) || ch.properties.contains(.write))
        }) {
            writeCharacteristic = preferredSvcChar
        } else {
            writeCharacteristic = all.first(where: {
                $0.properties.contains(.writeWithoutResponse) || $0.properties.contains(.write)
            })
        }

        // 2. Pick notify characteristic by priority list, then fallback.
        if let matched = matchCharacteristic(all, priorityUUIDs: PaperangProtocol.preferredNotifyUUIDs, predicate: {
            $0.properties.contains(.notify) || $0.properties.contains(.indicate)
        }) {
            notifyCharacteristic = matched
        } else if let preferredSvcChar = all.first(where: { ch in
            let svc = ch.service?.uuid.uuidString.uppercased() ?? ""
            return PaperangProtocol.preferredServiceUUIDs.contains(svc) &&
                   (ch.properties.contains(.notify) || ch.properties.contains(.indicate))
        }) {
            notifyCharacteristic = preferredSvcChar
        } else {
            notifyCharacteristic = all.first(where: {
                $0.properties.contains(.notify) || $0.properties.contains(.indicate)
            })
        }

        let previousWriteUUID = activeWriteCharacteristicUUID
        activeWriteCharacteristicUUID = writeCharacteristic?.uuid.uuidString
        activeNotifyCharacteristicUUID = notifyCharacteristic?.uuid.uuidString
        updateMTU()

        if let notify = notifyCharacteristic, let peripheral = connectedPeripheral {
            peripheral.setNotifyValue(true, for: notify)
        }

        if let write = writeCharacteristic {
            isReadyToPrint = true
            let devName = connectedPeripheral?.name ?? "喵喵机"
            connectionStatusText = "已连接 · \(devName)"
            if previousWriteUUID != write.uuid.uuidString {
                log("INFO", "自动匹配通道成功 Write=\(write.uuid.uuidString) Notify=\(activeNotifyCharacteristicUUID ?? "无") MTU=\(negotiatedMTU)")
                refreshDeviceStatus()
            }
        } else {
            isReadyToPrint = false
            connectionStatusText = "已连接（未发现可写特征）"
            log("ERR", "已连接外设，但未找到任何可写 GATT 特征")
        }
    }

    private func matchCharacteristic(
        _ list: [CBCharacteristic],
        priorityUUIDs: [String],
        predicate: (CBCharacteristic) -> Bool
    ) -> CBCharacteristic? {
        for target in priorityUUIDs {
            if let hit = list.first(where: { $0.uuid.uuidString.uppercased() == target.uppercased() && predicate($0) }) {
                return hit
            }
        }
        return nil
    }

    private func handleIncomingFrame(_ frame: PaperangFrame) {
        let name = frame.command?.description ?? String(format: "0x%02X", frame.commandByte)
        log("RX", "\(name) (\(frame.payload.count)B, CRC:\(frame.crcValid ? "OK" : "BAD")): \(frame.payload.hexString)")

        guard let cmd = frame.command else { return }
        switch cmd {
        case .sentModel:
            let modelStr = PaperangProtocol.cleanASCII(frame.payload)
            if !modelStr.isEmpty {
                deviceInfo.modelName = modelStr
                if modelStr.uppercased().contains("P2") {
                    selectedModel = .p2
                } else if modelStr.uppercased().contains("P1") {
                    selectedModel = .p1
                }
            }
        case .sentVersion:
            let ascii = PaperangProtocol.cleanASCII(frame.payload)
            if !ascii.isEmpty && ascii.allSatisfy({ $0.isASCII && ($0.asciiValue ?? 0) >= 32 }) {
                deviceInfo.firmwareVersion = ascii
            } else if !frame.payload.isEmpty {
                let parts = frame.payload.map { String($0) }.joined(separator: ".")
                deviceInfo.firmwareVersion = parts
            }
        case .sentSN:
            let sn = PaperangProtocol.cleanASCII(frame.payload)
            if !sn.isEmpty { deviceInfo.serialNumber = sn }
        case .sentBattery:
            if let b = frame.payload.first {
                deviceInfo.batteryPercent = Int(b)
            }
        case .sentVoltage:
            if frame.payload.count >= 2 {
                let mv = Int(frame.payload[0]) | (Int(frame.payload[1]) << 8)
                deviceInfo.voltageMillivolts = mv
            }
        case .sentTemp:
            if let t = frame.payload.first {
                deviceInfo.temperatureCelsius = Int(t)
            }
        case .sentHeatDensity:
            if frame.payload.count >= 2 {
                let d = Int(frame.payload[0]) | (Int(frame.payload[1]) << 8)
                deviceInfo.heatDensity = d
            } else if let d = frame.payload.first {
                deviceInfo.heatDensity = Int(d)
                // Printer reported 1-byte density, auto-align density write format
                useSingleByteDensity = true
            }
        case .sentStatus:
            deviceInfo.statusHex = frame.payload.hexString
        case .sentBtMac:
            deviceInfo.btMacHex = frame.payload.hexString
        default:
            break
        }
    }

    private func describeProperties(_ props: CBCharacteristicProperties) -> String {
        var tags: [String] = []
        if props.contains(.read) { tags.append("Read") }
        if props.contains(.write) { tags.append("Write") }
        if props.contains(.writeWithoutResponse) { tags.append("WriteNoRsp") }
        if props.contains(.notify) { tags.append("Notify") }
        if props.contains(.indicate) { tags.append("Indicate") }
        return tags.joined(separator: ",")
    }
}

// MARK: - CBCentralManagerDelegate
extension PaperangBLEManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        Task { @MainActor in
            self.bluetoothState = state
            switch state {
            case .poweredOn:
                self.log("INFO", "蓝牙已就绪 (PoweredOn)")
                self.tryAutoReconnect()
            case .poweredOff:
                self.log("ERR", "系统蓝牙已关闭")
                self.cleanupConnectionState()
            case .unauthorized:
                self.log("ERR", "缺少蓝牙访问权限")
                self.lastError = "请在系统设置中授予 MiaoPrint 蓝牙权限"
            case .unsupported:
                self.log("ERR", "当前设备不支持 BLE")
            default:
                break
            }
        }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = advName ?? peripheral.name ?? "未命名设备"
        let svcUUIDs = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID])?.map { $0.uuidString } ?? []
        let rssiVal = RSSI.intValue

        Task { @MainActor in
            let likely = self.isLikelyPaperangDevice(name: name, serviceUUIDs: svcUUIDs)
            if let idx = self.discoveredPrinters.firstIndex(where: { $0.id == peripheral.identifier }) {
                self.discoveredPrinters[idx].name = name
                self.discoveredPrinters[idx].rssi = rssiVal
                self.discoveredPrinters[idx].advertisedServices = svcUUIDs
                self.discoveredPrinters[idx].isLikelyPaperang = likely
                self.discoveredPrinters[idx].lastSeen = Date()
            } else {
                self.discoveredPrinters.append(DiscoveredPrinter(
                    id: peripheral.identifier,
                    peripheral: peripheral,
                    name: name,
                    rssi: rssiVal,
                    advertisedServices: svcUUIDs,
                    isLikelyPaperang: likely,
                    lastSeen: Date()
                ))
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: Keys.lastPeripheralID)
            self.connectingPeripheralID = nil
            self.connectionStatusText = "已连接，正在发现服务..."
            self.discoveredCharacteristics.removeAll()
            self.characteristicLookup.removeAll()
            self.frameParser.reset()
            self.log("INFO", "蓝牙连接成功，开始发现 GATT 服务")
            peripheral.delegate = self
            peripheral.discoverServices(nil)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let msg = error?.localizedDescription ?? "未知原因"
        Task { @MainActor in
            self.log("ERR", "连接失败: \(msg)")
            self.lastError = "连接失败：\(msg)"
            self.cleanupConnectionState()
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let msg = error?.localizedDescription
        Task { @MainActor in
            self.log("INFO", "蓝牙已断开\(msg.map { " (\($0))" } ?? "")")
            self.cleanupConnectionState()
        }
    }
}

// MARK: - CBPeripheralDelegate
extension PaperangBLEManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let services = peripheral.services ?? []
        let errText = error?.localizedDescription
        Task { @MainActor in
            if let errText {
                self.log("ERR", "发现服务失败: \(errText)")
                return
            }
            self.log("INFO", "发现 \(services.count) 个 GATT 服务")
            for service in services {
                peripheral.discoverCharacteristics(nil, for: service)
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let svcUUID = service.uuid.uuidString
        let chars = service.characteristics ?? []
        let errText = error?.localizedDescription
        Task { @MainActor in
            if let errText {
                self.log("ERR", "发现特征失败 (\(svcUUID)): \(errText)")
                return
            }
            for ch in chars {
                let key = "\(svcUUID)/\(ch.uuid.uuidString)"
                self.characteristicLookup[key] = ch
                let info = DiscoveredCharacteristicInfo(
                    id: key,
                    serviceUUID: svcUUID,
                    characteristicUUID: ch.uuid.uuidString,
                    propertiesDescription: self.describeProperties(ch.properties),
                    canWrite: ch.properties.contains(.write),
                    canWriteWithoutResponse: ch.properties.contains(.writeWithoutResponse),
                    canNotify: ch.properties.contains(.notify) || ch.properties.contains(.indicate)
                )
                if !self.discoveredCharacteristics.contains(info) {
                    self.discoveredCharacteristics.append(info)
                }
                self.log("INFO", "GATT \(svcUUID) -> \(ch.uuid.uuidString) [\(info.propertiesDescription)]")
            }

            // Re-evaluate best write/notify channel as characteristics arrive
            self.autoSelectBestCharacteristics()
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let value = characteristic.value, !value.isEmpty else { return }
        Task { @MainActor in
            let frames = self.frameParser.append(value, crcSeed: self.sessionCRCSeed)
            if frames.isEmpty {
                self.log("RX", "Raw (\(value.count)B): \(value.hexString)")
            } else {
                for frame in frames {
                    self.handleIncomingFrame(frame)
                }
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        Task { @MainActor in
            if let cont = self.writeResponseContinuation {
                self.writeResponseContinuation = nil
                cont.resume(returning: error)
            }
        }
    }

    nonisolated func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        Task { @MainActor in
            if let cont = self.readyToWriteContinuation {
                self.readyToWriteContinuation = nil
                cont.resume()
            }
        }
    }
}
