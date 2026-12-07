import UIKit

final class PacketPanel: UIView, UITableViewDataSource {
    private let table = UITableView(frame: .zero, style: .plain)
    private let emptyLabel = UILabel()
    private let countLabel = UILabel()
    private var latestPacketNumber: Int?
    private var visibleCount = 0
    var packetForNumber: ((Int) -> TouchPacket?)?
    let packetLimitButton = UIButton(type: .system)
    let clearButton = UIButton(type: .system)
    let exportButton = UIButton(type: .system)
    let xDirectionButton = UIButton(type: .system)
    let yDirectionButton = UIButton(type: .system)
    let axisRangeButton = UIButton(type: .system)

    var isExporting = false {
        didSet {
            exportButton.configuration?.showsActivityIndicator = isExporting
            exportButton.isEnabled = !isExporting && visibleCount > 0
        }
    }

    init() {
        super.init(frame: .zero)
        backgroundColor = UIColor(white: 0.075, alpha: 1)
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = UIColor(white: 0.25, alpha: 1).cgColor
        clipsToBounds = true

        var limitAppearance = UIButton.Configuration.plain()
        limitAppearance.baseForegroundColor = .white
        limitAppearance.image = UIImage(systemName: "chevron.down")
        limitAppearance.imagePlacement = .trailing
        limitAppearance.imagePadding = 5
        limitAppearance.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 9, weight: .semibold)
        limitAppearance.contentInsets = .zero
        packetLimitButton.configuration = limitAppearance
        packetLimitButton.contentHorizontalAlignment = .leading
        packetLimitButton.accessibilityHint = "设置面板显示的包数"
        packetLimitButton.setContentHuggingPriority(.defaultLow, for: .horizontal)
        countLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        countLabel.textColor = .lightGray
        countLabel.numberOfLines = 2
        configure(clearButton, title: "清除")
        configure(exportButton, title: "导出 CSV")
        configure(xDirectionButton, title: "X →")
        configure(yDirectionButton, title: "Y ↓")
        configure(axisRangeButton, title: "量程")
        clearButton.accessibilityHint = "清除当前采集的数据"
        exportButton.accessibilityHint = "分享当前采集的 CSV 文件"
        xDirectionButton.accessibilityLabel = "X 轴方向"
        yDirectionButton.accessibilityLabel = "Y 轴方向"
        xDirectionButton.accessibilityHint = "轻点反转 X 轴方向"
        yDirectionButton.accessibilityHint = "轻点反转 Y 轴方向"
        axisRangeButton.accessibilityLabel = "坐标轴量程"
        axisRangeButton.accessibilityHint = "分别设置 X 和 Y 的最大值"

        emptyLabel.text = "触摸屏幕以记录触点"
        emptyLabel.textColor = .lightGray
        emptyLabel.font = .systemFont(ofSize: 13)
        emptyLabel.textAlignment = .center

        table.register(PacketCell.self, forCellReuseIdentifier: PacketCell.reuseIdentifier)
        table.dataSource = self
        table.backgroundColor = .clear
        table.separatorColor = UIColor(white: 0.22, alpha: 1)
        table.separatorInset = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        table.contentInsetAdjustmentBehavior = .never
        table.estimatedRowHeight = 74
        table.rowHeight = UITableView.automaticDimension
        table.allowsSelection = false

        let header = UIStackView(arrangedSubviews: [packetLimitButton, clearButton, exportButton])
        header.alignment = .center
        header.spacing = 8
        let directionRow = UIStackView(arrangedSubviews: [countLabel, xDirectionButton, yDirectionButton, axisRangeButton])
        directionRow.alignment = .center
        directionRow.spacing = 8
        for child in [header, directionRow, table, emptyLabel] {
            child.translatesAutoresizingMaskIntoConstraints = false
            addSubview(child)
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            header.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            header.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            packetLimitButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            clearButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            exportButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            directionRow.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 2),
            directionRow.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            directionRow.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            xDirectionButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 36),
            yDirectionButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 36),
            axisRangeButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 36),
            table.topAnchor.constraint(equalTo: directionRow.bottomAnchor, constant: 4),
            table.leadingAnchor.constraint(equalTo: leadingAnchor),
            table.trailingAnchor.constraint(equalTo: trailingAnchor),
            table.bottomAnchor.constraint(equalTo: bottomAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: table.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: table.centerYAnchor)
        ])
        clearButton.isEnabled = false
        exportButton.isEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func showRecent(latestNumber: Int?, retainedCount: Int, limit: Int, resetScroll: Bool = false) {
        let numberOfRows = min(retainedCount, limit)
        if latestPacketNumber != latestNumber || visibleCount != numberOfRows {
            latestPacketNumber = latestNumber
            visibleCount = numberOfRows
            table.reloadData()
        }
        let limitTitle = "最近 \(limit.formatted()) 包"
        if packetLimitButton.configuration?.title != limitTitle {
            packetLimitButton.configuration?.title = limitTitle
        }
        let summary = "已记录 \(retainedCount.formatted()) / \(TouchRecorder.packetLimit.formatted()) 包"
        if countLabel.text != summary { countLabel.text = summary }
        clearButton.isEnabled = retainedCount > 0
        exportButton.isEnabled = retainedCount > 0 && !isExporting
        emptyLabel.isHidden = retainedCount > 0
        if resetScroll || retainedCount == 0 { table.setContentOffset(.zero, animated: false) }
    }

    func updateAxes(_ axes: CoordinateAxes) {
        xDirectionButton.configuration?.title = "X \(axes.xArrow)"
        yDirectionButton.configuration?.title = "Y \(axes.yArrow)"
        xDirectionButton.accessibilityValue = axes.xTitle
        yDirectionButton.accessibilityValue = axes.yTitle
        let x = axes.xMaximum.map { String($0) } ?? "自动"
        let y = axes.yMaximum.map { String($0) } ?? "自动"
        axisRangeButton.accessibilityValue = "X \(x)，Y \(y)"
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        visibleCount
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: PacketCell.reuseIdentifier, for: indexPath)
        if let packetCell = cell as? PacketCell, let latestPacketNumber,
           let packet = packetForNumber?(latestPacketNumber - indexPath.row) {
            packetCell.configure(with: packet)
        }
        return cell
    }

    private func configure(_ button: UIButton, title: String) {
        var configuration = UIButton.Configuration.tinted()
        configuration.title = title
        configuration.baseForegroundColor = .white
        configuration.baseBackgroundColor = UIColor(white: 0.25, alpha: 1)
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 10, bottom: 7, trailing: 10)
        button.configuration = configuration
    }
}

private final class PacketCell: UITableViewCell {
    static let reuseIdentifier = "Packet"
    private let packetLabel = UILabel()
    private let intervalLabel = UILabel()
    private let contacts = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        packetLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        packetLabel.textColor = .white
        packetLabel.adjustsFontSizeToFitWidth = true
        packetLabel.minimumScaleFactor = 0.75
        intervalLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        intervalLabel.textColor = .lightGray
        intervalLabel.textAlignment = .right

        let header = UIStackView(arrangedSubviews: [packetLabel, intervalLabel])
        header.spacing = 8
        contacts.axis = .vertical
        contacts.spacing = 6
        let content = UIStackView(arrangedSubviews: [header, contacts])
        content.axis = .vertical
        content.spacing = 9
        content.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            content.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            content.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
            content.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(with packet: TouchPacket) {
        packetLabel.text = "包 #\(packet.number) · X\(packet.axes.xArrow) Y\(packet.axes.yArrow)"
        let interval = packet.intervalMilliseconds.map {
            "\($0.formatted(.number.precision(.fractionLength(2)))) ms"
        } ?? "—"
        intervalLabel.text = "距上一包 \(interval)"
        contacts.arrangedSubviews.forEach { $0.removeFromSuperview() }

        for point in packet.points {
            let coordinates = packet.coordinates(for: point)
            let x = TouchPoint.formatCoordinate(coordinates.x)
            let y = TouchPoint.formatCoordinate(coordinates.y)
            let labels = [
                makeContactLabel("#\(point.number) \(point.phase.title)", alignment: .left),
                makeContactLabel("X \(x)", alignment: .right),
                makeContactLabel("Y \(y)", alignment: .right)
            ]
            let row = UIStackView(arrangedSubviews: labels)
            row.distribution = .fillEqually
            row.spacing = 4
            let contact = UIStackView(arrangedSubviews: [row])
            contact.axis = .vertical
            contact.spacing = 3
            var accessibility = labels.compactMap(\.text)
            if let hold = point.holdMilliseconds {
                let text = "按住 \(hold.formatted(.number.precision(.fractionLength(2)))) ms"
                let duration = makeContactLabel(text, alignment: .right)
                duration.textColor = .lightGray
                contact.addArrangedSubview(duration)
                accessibility.append(text)
            }
            contact.isAccessibilityElement = true
            contact.accessibilityLabel = accessibility.joined(separator: "，")
            contacts.addArrangedSubview(contact)
        }
    }

    private func makeContactLabel(_ text: String, alignment: NSTextAlignment) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        label.textColor = UIColor(white: 0.88, alpha: 1)
        label.textAlignment = alignment
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.65
        return label
    }
}
