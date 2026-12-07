import Foundation

struct CaptureDevice: Sendable {
    let family: String
    let hardwareModel: String
    let system: String
    let systemVersion: String
    let nativeWidth: Int
    let nativeHeight: Int
    let maximumFramesPerSecond: Int
    let environment: String
}

enum TouchCSV {
    private static let numberFormat = FloatingPointFormatStyle<Double>.number
        .locale(Locale(identifier: "en_US_POSIX"))
        .grouping(.never)
        .precision(.fractionLength(0...3))

    static func write(_ packets: [TouchPacket], device: CaptureDevice, to url: URL) throws {
        let headers = [
            "设备系列", "硬件型号标识", "系统", "系统版本",
            "原生屏幕宽_px", "原生屏幕高_px", "屏幕最大刷新率_Hz", "运行环境",
            "包编号", "事件时间_ms_开机后", "距上一包_ms", "窗口宽_pt", "窗口高_pt", "X轴方向", "Y轴方向",
            "X轴最大值", "Y轴最大值", "X坐标单位", "Y坐标单位",
            "触点编号", "状态", "X坐标", "Y坐标", "X_pt", "Y_pt", "按住总时长_ms"
        ]
        let deviceColumns = row([
            device.family, device.hardwareModel, device.system, device.systemVersion,
            String(device.nativeWidth), String(device.nativeHeight),
            String(device.maximumFramesPerSecond), device.environment
        ])

        // The byte-order mark lets Excel recognize the UTF-8 column headers and values.
        try Data([0xEF, 0xBB, 0xBF]).write(to: url)
        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }
        try file.seekToEnd()
        var buffer = row(headers) + "\r\n"
        for packet in packets {
            let packetColumns = row([
                String(packet.number), decimal(packet.timestamp * 1_000), decimal(packet.intervalMilliseconds),
                decimal(Double(packet.canvasSize.width)), decimal(Double(packet.canvasSize.height)),
                packet.axes.xTitle, packet.axes.yTitle,
                decimal(packet.axes.xMaximum ?? Double(packet.canvasSize.width)),
                decimal(packet.axes.yMaximum ?? Double(packet.canvasSize.height)),
                packet.axes.xUnit, packet.axes.yUnit
            ])
            let prefix = deviceColumns + "," + packetColumns + ","
            for point in packet.points {
                let coordinates = packet.coordinates(for: point)
                buffer += prefix + row([
                    String(point.number), point.phase.title,
                    decimal(Double(coordinates.x)), decimal(Double(coordinates.y)),
                    decimal(Double(point.location.x)), decimal(Double(point.location.y)),
                    decimal(point.holdMilliseconds)
                ]) + "\r\n"

                if buffer.utf8.count >= 65_536 {
                    try file.write(contentsOf: Data(buffer.utf8))
                    buffer.removeAll(keepingCapacity: true)
                }
            }
        }
        if !buffer.isEmpty {
            try file.write(contentsOf: Data(buffer.utf8))
        }
    }

    private static func decimal(_ number: Double?) -> String {
        number.map { $0.formatted(numberFormat) } ?? ""
    }

    private static func row(_ values: [String]) -> String {
        values.map { value in
            guard value.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return value }
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }.joined(separator: ",")
    }
}
