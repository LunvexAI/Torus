import Foundation
#if canImport(IOBluetooth) && os(macOS)
import IOBluetooth
#endif

/// 支持私有 RFCOMM 降噪协议的耳机品牌分类
public enum OmniHeadphoneBrand: String, CaseIterable, Sendable, Equatable {
    case apple
    case huawei
    case oppoOnePlusRealme
    case xiaomiRedmi
    case generic

    /// 纯设备名称识别耳机协议家族
    public static func detect(deviceName: String) -> OmniHeadphoneBrand {
        let lower = deviceName.lowercased()
        if lower.contains("airpods") || lower.contains("beats") {
            return .apple
        }
        if lower.contains("huawei") || lower.contains("freebuds") || lower.contains("freelace") || lower.contains("honor") || lower.contains("earbuds") {
            return .huawei
        }
        if lower.contains("oppo") || lower.contains("enco") || lower.contains("oneplus") || lower.contains("heymelody") || lower.contains("realme") || lower.contains("buds air") {
            return .oppoOnePlusRealme
        }
        if lower.contains("xiaomi") || lower.contains("redmi") || lower.contains("mi air") || lower.contains("buds 4") || lower.contains("buds 5") || lower.contains("buds 6") {
            return .xiaomiRedmi
        }
        return .generic
    }

    public var supportsRFCOMMListeningMode: Bool {
        switch self {
        case .huawei, .oppoOnePlusRealme, .xiaomiRedmi:
            return true
        case .apple, .generic:
            return false
        }
    }

    public var supportedListeningModes: [OmniPeripheralInfo.ListeningMode] {
        switch self {
        case .huawei, .oppoOnePlusRealme, .xiaomiRedmi:
            return [.noiseCancellation, .off, .transparency]
        case .apple, .generic:
            return []
        }
    }
}

/// 多品牌蓝牙耳机降噪指令封包编码器（纯函数，无 I/O，便于 100% 单元测试校验）
public enum OmniHeadphoneProtocolEncoder: Sendable {
    /// CRC16-XMODEM（多项式 0x1021，初值 0x0000，高位在前）
    public static func crc16XModem(_ bytes: [UInt8]) -> UInt16 {
        var crc: UInt16 = 0x0000
        for byte in bytes {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 {
                if (crc & 0x8000) != 0 {
                    crc = (crc << 1) ^ 0x1021
                } else {
                    crc <<= 1
                }
            }
        }
        return crc
    }

    /// 华为 FreeBuds (`0x5A 0x00` 帧头，Service `0x2B` / Command `0x04`，TLV 模式码 + CRC16-XMODEM 尾部)
    public static func encodeHuaweiListeningModePacket(_ mode: OmniPeripheralInfo.ListeningMode) -> [UInt8] {
        let modeByte: UInt8
        let subMode: UInt8
        switch mode {
        case .off:
            modeByte = 0x00
            subMode = 0x00
        case .noiseCancellation:
            modeByte = 0x01
            subMode = 0x02 // Cozy / Ultra 默认强降噪档
        case .transparency:
            modeByte = 0x02
            subMode = 0x00
        case .adaptive:
            modeByte = 0x01
            subMode = 0x03 // Dynamic ANC
        }
        // Payload: ServiceID(0x2B), CommandID(0x04), Type(0x01), Len(0x02), [modeByte, subMode]
        let payload: [UInt8] = [0x2B, 0x04, 0x01, 0x02, modeByte, subMode]
        let length = UInt16(payload.count + 1) // 协议头长度字段含 Command 帧余长定义
        var frame: [UInt8] = [0x5A, 0x00, UInt8((length >> 8) & 0xFF), UInt8(length & 0xFF)]
        frame.append(contentsOf: payload)
        let crc = crc16XModem(frame)
        frame.append(UInt8((crc >> 8) & 0xFF))
        frame.append(UInt8(crc & 0xFF))
        return frame
    }

    /// OPPO / OnePlus / realme HeyMelody GATT-over-RFCOMM 降噪控制帧
    public static func encodeOppoHeyMelodyPacket(_ mode: OmniPeripheralInfo.ListeningMode) -> [UInt8] {
        let modeByte: UInt8
        switch mode {
        case .off: modeByte = 0x01
        case .transparency: modeByte = 0x02
        case .noiseCancellation, .adaptive: modeByte = 0x04
        }
        // Frame: Header 0xAA, OpCode 0x03 0x07 (ANC), Payload [0x01, modeByte], Checksum
        let body: [UInt8] = [0xAA, 0x05, 0x03, 0x07, 0x01, modeByte]
        let checksum = body.reduce(UInt8(0)) { $0 &+ $1 }
        return body + [checksum]
    }

    /// 小米 / Redmi Buds SPP 控制帧
    public static func encodeXiaomiListeningModePacket(_ mode: OmniPeripheralInfo.ListeningMode) -> [UInt8] {
        let modeByte: UInt8
        switch mode {
        case .off: modeByte = 0x00
        case .noiseCancellation: modeByte = 0x01
        case .transparency: modeByte = 0x02
        case .adaptive: modeByte = 0x03
        }
        // Frame: Header 0xFD 0xDC, Cmd 0x01 (Set ANC), Len 0x01, modeByte, CRC8 XOR
        let headerAndBody: [UInt8] = [0xFD, 0xDC, 0x01, 0x01, modeByte]
        let xorSum = headerAndBody.reduce(UInt8(0)) { $0 ^ $1 }
        return headerAndBody + [xorSum]
    }

    public static func encodePacket(
        for brand: OmniHeadphoneBrand,
        mode: OmniPeripheralInfo.ListeningMode
    ) -> [UInt8]? {
        switch brand {
        case .huawei:
            return encodeHuaweiListeningModePacket(mode)
        case .oppoOnePlusRealme:
            return encodeOppoHeyMelodyPacket(mode)
        case .xiaomiRedmi:
            return encodeXiaomiListeningModePacket(mode)
        case .apple, .generic:
            return nil
        }
    }
}

/// macOS IOBluetooth RFCOMM 多品牌耳机降噪控制器（仅在打开通道且 writeSync 实际成功后返回 true）
public enum OmniBluetoothRFCOMMListeningModeController: Sendable {
    public static func sendListeningMode(
        deviceName: String,
        preferredAddress: String? = nil,
        mode: OmniPeripheralInfo.ListeningMode
    ) -> Bool {
        let brand = OmniHeadphoneBrand.detect(deviceName: deviceName)
        guard brand.supportsRFCOMMListeningMode,
              let packet = OmniHeadphoneProtocolEncoder.encodePacket(for: brand, mode: mode) else {
            return false
        }

        #if canImport(IOBluetooth) && os(macOS)
        guard let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else {
            return false
        }
        let targetAddrNorm = preferredAddress?.filter(\.isHexDigit).uppercased()
        let candidates = paired.filter { dev in
            guard dev.isConnected() else { return false }
            if let targetAddrNorm, !targetAddrNorm.isEmpty,
               let devAddr = dev.addressString?.filter(\.isHexDigit).uppercased(),
               devAddr == targetAddrNorm {
                return true
            }
            if let name = dev.name {
                return name.localizedCaseInsensitiveContains(deviceName) || deviceName.localizedCaseInsensitiveContains(name)
            }
            return false
        }

        for device in candidates {
            guard let services = device.services as? [IOBluetoothSDPServiceRecord] else { continue }
            var channelID: BluetoothRFCOMMChannelID = 0
            for record in services {
                var candidateChannel: BluetoothRFCOMMChannelID = 0
                if record.getRFCOMMChannelID(&candidateChannel) == kIOReturnSuccess, candidateChannel > 0 {
                    channelID = candidateChannel
                    break
                }
            }
            guard channelID > 0 else { continue }

            var channel: IOBluetoothRFCOMMChannel?
            let openStatus = device.openRFCOMMChannelSync(&channel, withChannelID: channelID, delegate: nil)
            guard openStatus == kIOReturnSuccess, let rfcomm = channel else {
                continue
            }
            defer { _ = rfcomm.close() }

            var mutablePacket = packet
            let writeStatus = mutablePacket.withUnsafeMutableBytes { buf -> IOReturn in
                guard let base = buf.baseAddress else { return kIOReturnBadArgument }
                return rfcomm.writeSync(base, length: UInt16(buf.count))
            }
            if writeStatus == kIOReturnSuccess {
                return true
            }
        }
        return false
        #else
        return false
        #endif
    }
}
