import Foundation

/// Supported Paperang / MiaoMiaoJi printer models.
enum PaperangModel: String, CaseIterable, Identifiable {
    case p2 = "P2"
    case p1 = "P1"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .p2: return "喵喵机 P2 / P2S (300dpi · 576px)"
        case .p1: return "喵喵机 P1 / P1S (200dpi · 384px)"
        }
    }

    var shortName: String {
        switch self {
        case .p2: return "P2 (576px)"
        case .p1: return "P1 (384px)"
        }
    }

    var printWidthDots: Int {
        switch self {
        case .p2: return 576
        case .p1: return 384
        }
    }

    var lineBytes: Int {
        printWidthDots / 8
    }

    var dpi: Int {
        switch self {
        case .p2: return 300
        case .p1: return 200
        }
    }

    var defaultMaxPayloadBytes: Int {
        switch self {
        case .p2: return 1008 // 72 * 14 lines
        case .p1: return 960  // 48 * 20 lines
        }
    }
}

/// Paperang binary protocol command codes.
enum PaperangCommand: UInt8, CustomStringConvertible {
    case printBitmap = 0x00
    case printBitmapCompress = 0x01
    case firmwareData = 0x02
    case usbUpdateFirmware = 0x03
    case getVersion = 0x04
    case sentVersion = 0x05
    case getModel = 0x06
    case sentModel = 0x07
    case getBtMac = 0x08
    case sentBtMac = 0x09
    case getSN = 0x0A
    case sentSN = 0x0B
    case getStatus = 0x0C
    case sentStatus = 0x0D
    case getVoltage = 0x0E
    case sentVoltage = 0x0F
    case getBattery = 0x10
    case sentBattery = 0x11
    case getTemp = 0x12
    case sentTemp = 0x13
    case setFactoryStatus = 0x14
    case getFactoryStatus = 0x15
    case sentFactoryStatus = 0x16
    case sentBtStatus = 0x17
    case setCrcKey = 0x18
    case setHeatDensity = 0x19
    case feedPaper = 0x1A
    case printTestPage = 0x1B
    case getHeatDensity = 0x1C
    case sentHeatDensity = 0x1D
    case setPowerDownTime = 0x1E
    case getPowerDownTime = 0x1F
    case sentPowerDownTime = 0x20
    case feedToHeadLine = 0x21
    case printDefaultPara = 0x22
    case getBoardVersion = 0x23
    case sentBoardVersion = 0x24
    case getHwInfo = 0x25
    case sentHwInfo = 0x26
    case setMaxGapLength = 0x27
    case getMaxGapLength = 0x28
    case sentMaxGapLength = 0x29
    case getPaperType = 0x2A
    case sentPaperType = 0x2B
    case setPaperType = 0x2C
    case getCountryName = 0x2D
    case sentCountryName = 0x2E
    case disconnectBt = 0x2F

    var description: String {
        switch self {
        case .printBitmap: return "PRINT_BITMAP"
        case .printBitmapCompress: return "PRINT_BITMAP_COMPRESS"
        case .firmwareData: return "FIRMWARE_DATA"
        case .usbUpdateFirmware: return "USB_UPDATE_FIRMWARE"
        case .getVersion: return "GET_VERSION"
        case .sentVersion: return "SENT_VERSION"
        case .getModel: return "GET_MODEL"
        case .sentModel: return "SENT_MODEL"
        case .getBtMac: return "GET_BT_MAC"
        case .sentBtMac: return "SENT_BT_MAC"
        case .getSN: return "GET_SN"
        case .sentSN: return "SENT_SN"
        case .getStatus: return "GET_STATUS"
        case .sentStatus: return "SENT_STATUS"
        case .getVoltage: return "GET_VOLTAGE"
        case .sentVoltage: return "SENT_VOLTAGE"
        case .getBattery: return "GET_BATTERY"
        case .sentBattery: return "SENT_BATTERY"
        case .getTemp: return "GET_TEMP"
        case .sentTemp: return "SENT_TEMP"
        case .setFactoryStatus: return "SET_FACTORY"
        case .getFactoryStatus: return "GET_FACTORY"
        case .sentFactoryStatus: return "SENT_FACTORY"
        case .sentBtStatus: return "SENT_BT_STATUS"
        case .setCrcKey: return "SET_CRC_KEY"
        case .setHeatDensity: return "SET_HEAT_DENSITY"
        case .feedPaper: return "FEED_PAPER"
        case .printTestPage: return "PRINT_TEST_PAGE"
        case .getHeatDensity: return "GET_HEAT_DENSITY"
        case .sentHeatDensity: return "SENT_HEAT_DENSITY"
        case .setPowerDownTime: return "SET_POWER_DOWN_TIME"
        case .getPowerDownTime: return "GET_POWER_DOWN_TIME"
        case .sentPowerDownTime: return "SENT_POWER_DOWN_TIME"
        case .feedToHeadLine: return "FEED_TO_HEAD_LINE"
        case .printDefaultPara: return "PRINT_DEFAULT_PARA"
        case .getBoardVersion: return "GET_BOARD_VERSION"
        case .sentBoardVersion: return "SENT_BOARD_VERSION"
        case .getHwInfo: return "GET_HW_INFO"
        case .sentHwInfo: return "SENT_HW_INFO"
        case .setMaxGapLength: return "SET_MAX_GAP"
        case .getMaxGapLength: return "GET_MAX_GAP"
        case .sentMaxGapLength: return "SENT_MAX_GAP"
        case .getPaperType: return "GET_PAPER_TYPE"
        case .sentPaperType: return "SENT_PAPER_TYPE"
        case .setPaperType: return "SET_PAPER_TYPE"
        case .getCountryName: return "GET_COUNTRY_NAME"
        case .sentCountryName: return "SENT_COUNTRY_NAME"
        case .disconnectBt: return "DISCONNECT_BT"
        }
    }
}

struct PaperangFrame {
    let commandByte: UInt8
    let packetRemain: UInt8
    let payload: Data
    let crc32: UInt32
    let crcValid: Bool

    var command: PaperangCommand? {
        PaperangCommand(rawValue: commandByte)
    }
}

enum PaperangProtocol {
    static let frameHeader: UInt8 = 0x02
    static let frameFooter: UInt8 = 0x03
    static let defaultCRCSeed: UInt32 = 0x35769521
    static let standardCRCSeed: UInt32 = 0x00000000
    static let maxPacketData: Int = 1023

    // Known Paperang / MiaoMiaoJi BLE UUIDs
    static let preferredServiceUUIDs: [String] = [
        "49535343-FE7D-4AE5-8FA9-9FAFD205E455",
        "0000FEE7-0000-1000-8000-00805F9B34FB",
        "FEE7",
        "0000FF00-0000-1000-8000-00805F9B34FB",
        "FF00",
        "000018F0-0000-1000-8000-00805F9B34FB",
        "18F0",
        "0000AE30-0000-1000-8000-00805F9B34FB",
        "AE30"
    ]

    static let preferredWriteUUIDs: [String] = [
        "49535343-8841-43F4-A8D4-ECBE34729BB3",
        "49535343-6DAA-4D02-ABF6-19569ACA69FE",
        "0000FF02-0000-1000-8000-00805F9B34FB",
        "FF02",
        "00002AF1-0000-1000-8000-00805F9B34FB",
        "2AF1",
        "0000FEC7-0000-1000-8000-00805F9B34FB",
        "FEC7",
        "0000AE01-0000-1000-8000-00805F9B34FB",
        "AE01"
    ]

    static let preferredNotifyUUIDs: [String] = [
        "49535343-1E4D-4BD9-BA61-23C647249616",
        "0000FF01-0000-1000-8000-00805F9B34FB",
        "FF01",
        "00002AF0-0000-1000-8000-00805F9B34FB",
        "2AF0",
        "0000FEC8-0000-1000-8000-00805F9B34FB",
        "FEC8",
        "0000AE02-0000-1000-8000-00805F9B34FB",
        "AE02"
    ]

    // Precomputed IEEE 802.3 CRC32 lookup table (polynomial 0xEDB88320).
    private static let crc32Table: [UInt32] = {
        (0..<256).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 {
                if (c & 1) != 0 {
                    c = 0xEDB88320 ^ (c >> 1)
                } else {
                    c >>= 1
                }
            }
            return c
        }
    }()

    /// Matches Python's `zlib.crc32(data, seed) & 0xFFFFFFFF`.
    static func crc32(_ data: Data, seed: UInt32 = defaultCRCSeed) -> UInt32 {
        var crc = seed ^ 0xFFFFFFFF
        for byte in data {
            let idx = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = crc32Table[idx] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }

    /// Pack a single Paperang frame:
    /// [0x02] [CMD:1B] [packetRemain:1B] [dataLen:2B LE] [DATA] [CRC32:4B LE] [0x03]
    static func pack(
        command: PaperangCommand,
        payload: Data = Data(),
        packetRemain: UInt8 = 0,
        crcSeed: UInt32 = defaultCRCSeed
    ) -> Data {
        var frame = Data(capacity: payload.count + 10)
        frame.append(frameHeader)
        frame.append(command.rawValue)
        frame.append(packetRemain)

        var lenLE = UInt16(payload.count).littleEndian
        withUnsafeBytes(of: &lenLE) { frame.append(contentsOf: $0) }

        frame.append(payload)

        var crcLE = crc32(payload, seed: crcSeed).littleEndian
        withUnsafeBytes(of: &crcLE) { frame.append(contentsOf: $0) }

        frame.append(frameFooter)
        return frame
    }

    /// Register CRC key (default 0x35769521 -> 0218000400219576351cdf442103).
    static func makeRegisterCRCKeyPacket(key: UInt32 = defaultCRCSeed, crcSeed: UInt32 = defaultCRCSeed) -> Data {
        var keyLE = key.littleEndian
        let payload = withUnsafeBytes(of: &keyLE) { Data($0) }
        return pack(command: .setCrcKey, payload: payload, packetRemain: 0, crcSeed: crcSeed)
    }

    /// Single-byte GET query packet (payload = [0x01]).
    static func makeGetPacket(_ command: PaperangCommand, crcSeed: UInt32 = defaultCRCSeed) -> Data {
        pack(command: command, payload: Data([0x01]), packetRemain: 0, crcSeed: crcSeed)
    }

    /// Feed thermal paper by `lines` dot-rows (uint16 LE).
    static func makeFeedPacket(lines: UInt16, crcSeed: UInt32 = defaultCRCSeed) -> Data {
        var value = lines.littleEndian
        let payload = withUnsafeBytes(of: &value) { Data($0) }
        return pack(command: .feedPaper, payload: payload, packetRemain: 0, crcSeed: crcSeed)
    }

    /// Set paper type: 0 = standard thermal paper, 1 = continuous/label.
    static func makeSetPaperTypePacket(_ type: UInt8 = 0, crcSeed: UInt32 = defaultCRCSeed) -> Data {
        pack(command: .setPaperType, payload: Data([type]), packetRemain: 0, crcSeed: crcSeed)
    }

    /// Set thermal heat density (0...100).
    /// Supports both 2-byte uint16 LE (paperang-p2-lib) and 1-byte uint8 (legacy gen2) modes.
    static func makeSetHeatDensityPacket(
        density: Int,
        useSingleByte: Bool = false,
        crcSeed: UInt32 = defaultCRCSeed
    ) -> Data {
        let clamped = max(0, min(100, density))
        let payload: Data
        if useSingleByte {
            payload = Data([UInt8(clamped)])
        } else {
            var value = UInt16(clamped).littleEndian
            payload = withUnsafeBytes(of: &value) { Data($0) }
        }
        return pack(command: .setHeatDensity, payload: payload, packetRemain: 0, crcSeed: crcSeed)
    }

    /// Print built-in hardware self-test page.
    static func makeTestPagePacket(crcSeed: UInt32 = defaultCRCSeed) -> Data {
        pack(command: .printTestPage, payload: Data([0x00]), packetRemain: 0, crcSeed: crcSeed)
    }

    /// Split raw monochrome bitmap into row-aligned Paperang print packets.
    static func makeBitmapPackets(
        bitmapData: Data,
        widthBytes: Int,
        maxPayloadBytes: Int = 1008,
        crcSeed: UInt32 = defaultCRCSeed
    ) -> [Data] {
        guard widthBytes > 0, !bitmapData.isEmpty else { return [] }
        let safeMax = min(maxPacketData, max(widthBytes, maxPayloadBytes))
        let linesPerPacket = max(1, safeMax / widthBytes)
        let bytesPerPacket = linesPerPacket * widthBytes
        let totalLines = bitmapData.count / widthBytes
        let usableBytes = totalLines * widthBytes
        guard usableBytes > 0 else { return [] }

        let totalPackets = (totalLines + linesPerPacket - 1) / linesPerPacket
        var packets: [Data] = []
        packets.reserveCapacity(totalPackets)

        var offset = 0
        var packetIndex = 0
        while offset < usableBytes {
            let chunkSize = min(bytesPerPacket, usableBytes - offset)
            let chunk = bitmapData.subdata(in: offset..<(offset + chunkSize))
            packetIndex += 1
            let remaining = totalPackets - packetIndex
            let remainByte = UInt8(min(255, remaining))
            packets.append(pack(command: .printBitmap, payload: chunk, packetRemain: remainByte, crcSeed: crcSeed))
            offset += chunkSize
        }
        return packets
    }

    static func cleanASCII(_ data: Data) -> String {
        let trimmed = data.prefix(while: { $0 != 0 })
        return String(data: trimmed, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}

/// Streaming frame reassembler for BLE notifications.
final class PaperangFrameParser {
    private var buffer = Data()

    func reset() {
        buffer.removeAll(keepingCapacity: false)
    }

    func append(_ chunk: Data, crcSeed: UInt32 = PaperangProtocol.defaultCRCSeed) -> [PaperangFrame] {
        buffer.append(chunk)
        var frames: [PaperangFrame] = []

        while buffer.count >= 10 {
            guard let headerIndex = buffer.firstIndex(of: PaperangProtocol.frameHeader) else {
                buffer.removeAll(keepingCapacity: false)
                break
            }
            if headerIndex > buffer.startIndex {
                buffer.removeSubrange(buffer.startIndex..<headerIndex)
            }
            guard buffer.count >= 10 else { break }

            let cmdByte = buffer[buffer.startIndex + 1]
            let remainByte = buffer[buffer.startIndex + 2]
            let lenLow = UInt16(buffer[buffer.startIndex + 3])
            let lenHigh = UInt16(buffer[buffer.startIndex + 4])
            let dataLen = Int(lenLow | (lenHigh << 8))

            // Guard against corrupted huge length values
            if dataLen > 2048 {
                buffer.removeFirst()
                continue
            }

            let frameLength = 5 + dataLen + 4 + 1
            guard buffer.count >= frameLength else {
                // Wait for more BLE chunks
                break
            }

            let footer = buffer[buffer.startIndex + frameLength - 1]
            guard footer == PaperangProtocol.frameFooter else {
                buffer.removeFirst()
                continue
            }

            let payloadStart = buffer.startIndex + 5
            let payloadEnd = payloadStart + dataLen
            let payload = Data(buffer[payloadStart..<payloadEnd])

            let crcStart = payloadEnd
            let b0 = UInt32(buffer[crcStart])
            let b1 = UInt32(buffer[crcStart + 1]) << 8
            let b2 = UInt32(buffer[crcStart + 2]) << 16
            let b3 = UInt32(buffer[crcStart + 3]) << 24
            let receivedCRC = b0 | b1 | b2 | b3
            let expectedCRC = PaperangProtocol.crc32(payload, seed: crcSeed)

            frames.append(PaperangFrame(
                commandByte: cmdByte,
                packetRemain: remainByte,
                payload: payload,
                crc32: receivedCRC,
                crcValid: receivedCRC == expectedCRC
            ))
            buffer.removeFirst(frameLength)
        }

        if buffer.count > 4096 {
            buffer.removeAll(keepingCapacity: false)
        }

        return frames
    }
}

extension Data {
    var hexString: String {
        map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}
