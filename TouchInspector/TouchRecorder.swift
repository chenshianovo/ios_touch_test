import Foundation

enum TouchPhase: Sendable {
    case began, moved, stationary, ended, cancelled

    var isFinished: Bool { self == .ended || self == .cancelled }

    var title: String {
        switch self {
        case .began: "按下"
        case .moved: "移动"
        case .stationary: "保持"
        case .ended: "抬起"
        case .cancelled: "取消"
        }
    }
}

struct TouchChange {
    let identity: ObjectIdentifier
    let location: CGPoint
    let phase: TouchPhase
    let timestamp: TimeInterval
    let isControl: Bool
}

struct TouchPoint: Sendable {
    let number: Int
    let location: CGPoint
    let phase: TouchPhase
    let holdMilliseconds: Double?

    static func formatCoordinate(_ value: CGFloat) -> String {
        Double(value).formatted(.number.grouping(.never).precision(.fractionLength(1)))
    }
}

struct CoordinateAxes: Sendable {
    var xReversed = false
    var yReversed = false
    var xMaximum: Double?
    var yMaximum: Double?

    var xArrow: String { xReversed ? "←" : "→" }
    var yArrow: String { yReversed ? "↑" : "↓" }
    var xTitle: String { xReversed ? "从右向左" : "从左向右" }
    var yTitle: String { yReversed ? "从下向上" : "从上向下" }
    var xUnit: String { xMaximum == nil ? "pt" : "自定义" }
    var yUnit: String { yMaximum == nil ? "pt" : "自定义" }

    func coordinates(at position: CGPoint, in size: CGSize) -> CGPoint {
        let x = xReversed ? size.width - position.x : position.x
        let y = yReversed ? size.height - position.y : position.y
        return CGPoint(
            x: scale(x, length: size.width, maximum: xMaximum),
            y: scale(y, length: size.height, maximum: yMaximum)
        )
    }

    private func scale(_ value: CGFloat, length: CGFloat, maximum: Double?) -> CGFloat {
        guard let maximum, length > 0 else { return value }
        return value / length * CGFloat(maximum)
    }
}

struct TouchPacket: Sendable {
    let number: Int
    let timestamp: TimeInterval
    let intervalMilliseconds: Double?
    let canvasSize: CGSize
    let axes: CoordinateAxes
    let points: [TouchPoint]

    func coordinates(for point: TouchPoint) -> CGPoint {
        axes.coordinates(at: point.location, in: canvasSize)
    }
}

struct TouchRecorder {
    static let packetLimit = 100_000

    private struct ActiveTouch {
        let point: TouchPoint
        let startedAt: TimeInterval?
        let isControl: Bool
    }

    private let capacity: Int
    private var packets: [TouchPacket] = []
    private var nextWriteIndex = 0
    private(set) var activePoints: [TouchPoint] = []
    private var activeByIdentity: [ObjectIdentifier: ActiveTouch] = [:]
    private var previousTimestamp: TimeInterval?
    private var nextPointNumber = 1
    private var nextPacketNumber = 1

    var packetCount: Int { packets.count }
    var latestPacketNumber: Int? { packets.isEmpty ? nil : nextPacketNumber - 1 }

    init(capacity: Int = Self.packetLimit) {
        precondition(capacity > 0)
        self.capacity = capacity
    }

    mutating func record(_ changes: [TouchChange], at timestamp: TimeInterval, canvasSize: CGSize,
                         axes: CoordinateAxes) {
        guard !changes.isEmpty else { return }

        var packetPoints: [ObjectIdentifier: TouchPoint] = [:]
        for (identity, contact) in activeByIdentity where !contact.isControl {
            let point = contact.point
            packetPoints[identity] = TouchPoint(
                number: point.number, location: point.location, phase: .stationary, holdMilliseconds: nil
            )
        }
        var hasRecordedChange = false
        for change in changes {
            let previous = activeByIdentity[change.identity]
            let number = previous?.point.number ?? nextPointNumber
            if previous == nil {
                nextPointNumber += 1
            }

            let startedAt = previous?.startedAt ?? (change.phase == .began ? change.timestamp : nil)
            let isControl = previous?.isControl ?? change.isControl
            let hold = change.phase.isFinished ? startedAt.map { max(0, change.timestamp - $0) * 1_000 } : nil
            let point = TouchPoint(number: number, location: change.location, phase: change.phase, holdMilliseconds: hold)
            if !isControl {
                hasRecordedChange = true
                packetPoints[change.identity] = point
            }
            if change.phase.isFinished {
                activeByIdentity.removeValue(forKey: change.identity)
            } else {
                activeByIdentity[change.identity] = ActiveTouch(point: point, startedAt: startedAt, isControl: isControl)
            }
        }

        activePoints = activeByIdentity.values.map(\.point).sorted { $0.number < $1.number }
        guard hasRecordedChange else { return }

        let packet = TouchPacket(
            number: nextPacketNumber,
            timestamp: timestamp,
            intervalMilliseconds: previousTimestamp.map { max(0, timestamp - $0) * 1_000 },
            canvasSize: canvasSize,
            axes: axes,
            points: packetPoints.values.sorted { $0.number < $1.number }
        )
        if packets.count < capacity {
            packets.append(packet)
        } else {
            packets[nextWriteIndex] = packet
            nextWriteIndex = (nextWriteIndex + 1) % capacity
        }
        nextPacketNumber += 1
        previousTimestamp = timestamp
    }

    func packet(number: Int) -> TouchPacket? {
        let firstNumber = nextPacketNumber - packets.count
        guard number >= firstNumber, number < nextPacketNumber else { return nil }
        return packets[(nextWriteIndex + number - firstNumber) % packets.count]
    }

    func packetsInOrder() -> [TouchPacket] {
        guard nextWriteIndex != 0 else { return packets }
        return Array(packets[nextWriteIndex...] + packets[..<nextWriteIndex])
    }

    mutating func clearPackets() {
        packets.removeAll()
        nextWriteIndex = 0
        previousTimestamp = nil
        nextPacketNumber = 1
    }

    mutating func pause() {
        activeByIdentity.removeAll()
        activePoints.removeAll()
        previousTimestamp = nil
    }
}
