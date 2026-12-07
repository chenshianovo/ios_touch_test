import UIKit

final class TouchCanvas: UIView {
    private let crosshairs = CAShapeLayer()
    private let dots = CAShapeLayer()
    private let labelFont = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
    private var labels: [UILabel] = []

    var points: [TouchPoint] = [] {
        didSet {
            updateMarkers()
            setNeedsLayout()
        }
    }
    var axes = CoordinateAxes() {
        didSet { setNeedsLayout() }
    }

    init() {
        super.init(frame: .zero)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true

        crosshairs.fillColor = nil
        crosshairs.strokeColor = UIColor.white.withAlphaComponent(0.48).cgColor
        dots.fillColor = UIColor.white.cgColor
        dots.zPosition = 1
        layer.addSublayer(crosshairs)
        layer.addSublayer(dots)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if crosshairs.frame != bounds || crosshairs.contentsScale != contentScaleFactor {
            updateMarkers()
        }
        layoutLabels(in: bounds.inset(by: safeAreaInsets).insetBy(dx: 4, dy: 4))
    }

    private func updateMarkers() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if crosshairs.frame != bounds {
            crosshairs.frame = bounds
            dots.frame = bounds
        }
        if crosshairs.contentsScale != contentScaleFactor {
            crosshairs.contentsScale = contentScaleFactor
            dots.contentsScale = contentScaleFactor
        }
        crosshairs.lineWidth = 1 / contentScaleFactor
        guard !points.isEmpty else {
            crosshairs.path = nil
            dots.path = nil
            return
        }

        let lines = CGMutablePath()
        let circles = CGMutablePath()
        for point in points {
            let location = point.location
            lines.move(to: CGPoint(x: bounds.minX, y: location.y))
            lines.addLine(to: CGPoint(x: bounds.maxX, y: location.y))
            lines.move(to: CGPoint(x: location.x, y: bounds.minY))
            lines.addLine(to: CGPoint(x: location.x, y: bounds.maxY))
            circles.addEllipse(in: CGRect(x: location.x - 4, y: location.y - 4, width: 8, height: 8))
        }
        crosshairs.path = lines
        dots.path = circles
    }

    private enum Edge: CaseIterable {
        case top, left, bottom, right

        var isHorizontal: Bool { self == .top || self == .bottom }
    }

    private struct Caption {
        let text: String
        let size: CGSize
    }

    private func layoutLabels(in labelBounds: CGRect) {
        guard !labelBounds.isEmpty, !points.isEmpty else {
            for label in labels { label.isHidden = true }
            return
        }

        let captions = points.map { point in
            let coordinates = axes.coordinates(at: point.location, in: bounds.size)
            let prefix = points.count > 1 ? "#\(point.number) " : ""
            return (
                position: point.location,
                x: caption("\(prefix)X \(TouchPoint.formatCoordinate(coordinates.x))"),
                y: caption("\(prefix)Y \(TouchPoint.formatCoordinate(coordinates.y))")
            )
        }
        var occupied = points.map {
            CGRect(x: $0.location.x - 5, y: $0.location.y - 5, width: 10, height: 10)
        }
        var visibleCount = 0
        for edge in Edge.allCases {
            for point in captions {
                let position = edge.isHorizontal ? point.position.x : point.position.y
                let content = edge.isHorizontal ? point.x : point.y
                guard let frame = labelFrame(size: content.size, edge: edge, coordinate: position,
                                             in: labelBounds, avoiding: occupied) else { continue }

                occupied.append(frame.insetBy(dx: -2, dy: -2))
                let label = labelView(at: visibleCount)
                if label.text != content.text { label.text = content.text }
                if label.frame != frame { label.frame = frame }
                label.isHidden = false
                visibleCount += 1
            }
        }
        for label in labels.dropFirst(visibleCount) { label.isHidden = true }
    }

    private func caption(_ text: String) -> Caption {
        let size = (text as NSString).size(withAttributes: [.font: labelFont])
        return Caption(text: text, size: CGSize(width: ceil(size.width) + 10, height: ceil(size.height) + 4))
    }

    private func labelView(at index: Int) -> UILabel {
        if index < labels.count { return labels[index] }

        let label = UILabel()
        label.font = labelFont
        label.textColor = .white
        label.textAlignment = .center
        label.backgroundColor = UIColor(white: 0.04, alpha: 0.94)
        label.layer.cornerRadius = 4
        label.layer.masksToBounds = true
        label.isUserInteractionEnabled = false
        addSubview(label)
        labels.append(label)
        return label
    }

    private func labelFrame(size: CGSize, edge: Edge, coordinate: CGFloat, in area: CGRect,
                            avoiding occupied: [CGRect]) -> CGRect? {
        let horizontal = edge.isHorizontal
        let length = horizontal ? size.width : size.height
        let minOrigin = horizontal ? area.minX : area.minY
        let maxOrigin = (horizontal ? area.maxX : area.maxY) - length
        let depth = horizontal ? size.height : size.width
        guard maxOrigin >= minOrigin else { return nil }
        let desiredOrigin = coordinate - length / 2

        func makeFrame(origin: CGFloat, inset: CGFloat) -> CGRect {
            switch edge {
            case .top: CGRect(origin: CGPoint(x: origin, y: area.minY + inset), size: size)
            case .left: CGRect(origin: CGPoint(x: area.minX + inset, y: origin), size: size)
            case .bottom: CGRect(origin: CGPoint(x: origin, y: area.maxY - depth - inset), size: size)
            case .right: CGRect(origin: CGPoint(x: area.maxX - depth - inset, y: origin), size: size)
            }
        }

        let preferred = makeFrame(origin: min(max(desiredOrigin, minOrigin), maxOrigin), inset: 0)
        if area.contains(preferred), !occupied.contains(where: { $0.intersects(preferred) }) {
            return preferred
        }

        var origins = [desiredOrigin]
        for other in occupied {
            origins.append((horizontal ? other.minX : other.minY) - length)
            origins.append(horizontal ? other.maxX : other.maxY)
        }

        var best: (frame: CGRect, cost: CGFloat)?
        for lane in 0..<3 {
            let inset = CGFloat(lane) * (depth + 3)
            for candidate in origins {
                let origin = min(max(candidate, minOrigin), maxOrigin)
                let cost = abs(origin - desiredOrigin) + inset * 1.5
                if let best, best.cost <= cost { continue }
                let frame = makeFrame(origin: origin, inset: inset)
                guard area.contains(frame), !occupied.contains(where: { $0.intersects(frame) }) else { continue }
                best = (frame, cost)
            }
        }
        return best?.frame
    }
}
