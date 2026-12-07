import UIKit
import Darwin

final class TouchViewController: UIViewController {
    private static let xReversedKey = "touchCoordinates.xReversed"
    private static let yReversedKey = "touchCoordinates.yReversed"
    private static let xMaximumKey = "touchCoordinates.xMaximum"
    private static let yMaximumKey = "touchCoordinates.yMaximum"
    private static let visiblePacketLimitKey = "visiblePacketLimit"

    private let canvas = TouchCanvas()
    private let panel = PacketPanel()
    private let toggle = UIButton(type: .system)
    private var recorder = TouchRecorder()
    private var panelRefreshQueued = false
    private var visiblePacketLimit: Int = {
        let saved = UserDefaults.standard.integer(forKey: visiblePacketLimitKey)
        return (1...TouchRecorder.packetLimit).contains(saved) ? saved : 100
    }()
    private var axes = CoordinateAxes(
        xReversed: UserDefaults.standard.bool(forKey: xReversedKey),
        yReversed: UserDefaults.standard.bool(forKey: yReversedKey),
        xMaximum: UserDefaults.standard.object(forKey: xMaximumKey) as? Double,
        yMaximum: UserDefaults.standard.object(forKey: yMaximumKey) as? Double
    )

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        view.isMultipleTouchEnabled = true
        panel.isHidden = true
        panel.packetForNumber = { [weak self] number in self?.recorder.packet(number: number) }
        panel.packetLimitButton.addTarget(self, action: #selector(editPacketLimit), for: .touchUpInside)
        panel.clearButton.addTarget(self, action: #selector(clearRecording), for: .touchUpInside)
        panel.exportButton.addTarget(self, action: #selector(exportRecording), for: .touchUpInside)
        panel.xDirectionButton.addTarget(self, action: #selector(reverseX), for: .touchUpInside)
        panel.yDirectionButton.addTarget(self, action: #selector(reverseY), for: .touchUpInside)
        panel.axisRangeButton.addTarget(self, action: #selector(editAxisRange), for: .touchUpInside)
        toggle.addTarget(self, action: #selector(togglePanel), for: .touchUpInside)
        updateAxes()
        updateToggle()

        for child in [panel, toggle, canvas] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let safe = view.safeAreaLayoutGuide
        let panelWidth = panel.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -24)
        panelWidth.priority = .defaultHigh
        let panelHeight = panel.heightAnchor.constraint(equalTo: safe.heightAnchor, multiplier: 0.47)
        panelHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            canvas.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            canvas.topAnchor.constraint(equalTo: view.topAnchor),
            canvas.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            toggle.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -12),
            toggle.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -10),
            toggle.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            panel.trailingAnchor.constraint(equalTo: toggle.trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: toggle.topAnchor, constant: -8),
            panel.topAnchor.constraint(greaterThanOrEqualTo: safe.topAnchor, constant: 4),
            panel.leadingAnchor.constraint(greaterThanOrEqualTo: safe.leadingAnchor, constant: 12),
            panel.widthAnchor.constraint(lessThanOrEqualToConstant: 440),
            panel.heightAnchor.constraint(lessThanOrEqualToConstant: 420),
            panelWidth,
            panelHeight
        ])
    }

    func record(_ event: UIEvent, in window: UIWindow) {
        guard isViewLoaded, let touches = event.allTouches else { return }
        let changes = touches.compactMap { touch -> TouchChange? in
            guard touch.window === window,
                  touch.type == .direct || touch.type == .pencil || touch.type == .indirectPointer
            else { return nil }

            let phase: TouchPhase
            switch touch.phase {
            case .began: phase = .began
            case .moved: phase = .moved
            case .ended: phase = .ended
            case .cancelled: phase = .cancelled
            default: return nil
            }

            let isControl = presentedViewController != nil ||
                (touch.view.map { $0.isDescendant(of: toggle) || $0.isDescendant(of: panel) } ?? false)
            return TouchChange(
                identity: ObjectIdentifier(touch),
                location: touch.location(in: canvas),
                phase: phase,
                timestamp: touch.timestamp,
                isControl: isControl
            )
        }.sorted {
            if $0.location.x == $1.location.x { return $0.location.y < $1.location.y }
            return $0.location.x < $1.location.x
        }

        guard !changes.isEmpty else { return }
        recorder.record(changes, at: event.timestamp, canvasSize: canvas.bounds.size, axes: axes)
        canvas.points = recorder.activePoints
        queuePanelRefresh()
    }

    func pauseRecording() {
        recorder.pause()
        canvas.points = []
    }

    @objc private func togglePanel() {
        panel.isHidden.toggle()
        updateToggle()
        if !panel.isHidden {
            refreshPanel(resetScroll: true)
        }
    }

    @objc private func clearRecording() {
        recorder.clearPackets()
        refreshPanel(resetScroll: true)
    }

    @objc private func editPacketLimit() {
        let alert = UIAlertController(
            title: "显示最近多少包",
            message: "输入 1 到 \(TouchRecorder.packetLimit.formatted()) 之间的整数。",
            preferredStyle: .alert
        )
        alert.addTextField { field in
            field.text = String(self.visiblePacketLimit)
            field.keyboardType = .numberPad
            field.clearButtonMode = .whileEditing
            field.accessibilityLabel = "显示包数"
        }
        guard let field = alert.textFields?.first else { return }
        let save = UIAlertAction(title: "保存", style: .default) { [weak self, weak field] _ in
            guard let self, let value = Self.packetLimit(from: field?.text) else { return }
            self.visiblePacketLimit = value
            UserDefaults.standard.set(value, forKey: Self.visiblePacketLimitKey)
            self.refreshPanel(resetScroll: true)
        }
        field.addAction(UIAction { [weak field, weak save] _ in
            save?.isEnabled = Self.packetLimit(from: field?.text) != nil
        }, for: .editingChanged)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(save)
        present(alert, animated: true)
    }

    private static func packetLimit(from text: String?) -> Int? {
        guard let text, let value = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)),
              (1...TouchRecorder.packetLimit).contains(value) else { return nil }
        return value
    }

    @objc private func reverseX() {
        axes.xReversed.toggle()
        UserDefaults.standard.set(axes.xReversed, forKey: Self.xReversedKey)
        updateAxes()
    }

    @objc private func reverseY() {
        axes.yReversed.toggle()
        UserDefaults.standard.set(axes.yReversed, forKey: Self.yReversedKey)
        updateAxes()
    }

    @objc private func editAxisRange() {
        let alert = UIAlertController(
            title: "坐标轴量程",
            message: "输入各轴的最大值。留空时，X 使用窗口宽度，Y 使用窗口高度（pt）。",
            preferredStyle: .alert
        )
        alert.addTextField { field in
            field.placeholder = "X 轴最大值（自动）"
            field.keyboardType = .decimalPad
            field.accessibilityLabel = "X 轴最大值"
            field.text = self.axes.xMaximum.map { String($0) }
        }
        alert.addTextField { field in
            field.placeholder = "Y 轴最大值（自动）"
            field.keyboardType = .decimalPad
            field.accessibilityLabel = "Y 轴最大值"
            field.text = self.axes.yMaximum.map { String($0) }
        }
        guard let fields = alert.textFields, fields.count == 2 else { return }
        let xField = fields[0]
        let yField = fields[1]
        let save = UIAlertAction(title: "保存", style: .default) { [weak self, weak xField, weak yField] _ in
            guard let self else { return }
            self.axes.xMaximum = Self.axisMaximum(from: xField?.text ?? "")
            self.axes.yMaximum = Self.axisMaximum(from: yField?.text ?? "")
            UserDefaults.standard.set(self.axes.xMaximum, forKey: Self.xMaximumKey)
            UserDefaults.standard.set(self.axes.yMaximum, forKey: Self.yMaximumKey)
            self.updateAxes()
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(save)
        for field in fields {
            field.addAction(UIAction { [weak save, weak xField, weak yField] _ in
                let values = [xField?.text ?? "", yField?.text ?? ""]
                save?.isEnabled = values.allSatisfy { text in
                    text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || Self.axisMaximum(from: text) != nil
                }
            }, for: .editingChanged)
        }
        present(alert, animated: true)
    }

    private static func axisMaximum(from text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: Locale.current.decimalSeparator ?? ".", with: ".")
        guard let value = Double(cleaned), value.isFinite, value > 0 else { return nil }
        return value
    }

    private func updateAxes() {
        canvas.axes = axes
        panel.updateAxes(axes)
    }

    @objc private func exportRecording() {
        guard recorder.packetCount > 0, !panel.isExporting, let scene = view.window?.windowScene else { return }
        let packets = recorder.packetsInOrder()
        let device = captureDevice(for: scene.screen)
        let date = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).timeSeparator(.omitted))
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("TouchInspector-\(date)-\(UUID().uuidString.prefix(8)).csv")
        panel.isExporting = true

        Task { [weak self] in
            defer { self?.panel.isExporting = false }
            do {
                try await Task.detached(priority: .userInitiated) {
                    try TouchCSV.write(packets, device: device, to: url)
                }.value
                guard let self, self.view.window != nil, self.presentedViewController == nil else {
                    try? FileManager.default.removeItem(at: url)
                    return
                }

                let share = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                let anchor = self.panel.isHidden ? self.toggle : self.panel.exportButton
                share.popoverPresentationController?.sourceView = anchor
                share.popoverPresentationController?.sourceRect = anchor.bounds
                share.completionWithItemsHandler = { _, _, _, _ in
                    try? FileManager.default.removeItem(at: url)
                }
                self.present(share, animated: true)
            } catch {
                try? FileManager.default.removeItem(at: url)
                guard let self, self.view.window != nil, self.presentedViewController == nil else { return }
                let alert = UIAlertController(title: "无法导出 CSV", message: error.localizedDescription, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "好", style: .default))
                self.present(alert, animated: true)
            }
        }
    }

    private func captureDevice(for screen: UIScreen) -> CaptureDevice {
        var info = utsname()
        let machine = uname(&info) == 0 ? withUnsafeBytes(of: &info.machine) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        } : ""
        #if targetEnvironment(simulator)
        let hardwareModel = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? machine
        let environment = "模拟器"
        #else
        let hardwareModel = machine
        let environment = "真机"
        #endif
        let device = UIDevice.current
        let nativeSize = screen.nativeBounds.size
        return CaptureDevice(
            family: device.model,
            hardwareModel: hardwareModel,
            system: device.userInterfaceIdiom == .pad ? "iPadOS" : device.systemName,
            systemVersion: device.systemVersion,
            nativeWidth: Int(nativeSize.width),
            nativeHeight: Int(nativeSize.height),
            maximumFramesPerSecond: screen.maximumFramesPerSecond,
            environment: environment
        )
    }

    private func updateToggle() {
        var appearance = UIButton.Configuration.filled()
        appearance.title = panel.isHidden ? "展开" : "收起"
        appearance.image = UIImage(systemName: panel.isHidden ? "chevron.up" : "chevron.down")
        appearance.imagePlacement = .trailing
        appearance.imagePadding = 8
        appearance.contentInsets = NSDirectionalEdgeInsets(top: 9, leading: 14, bottom: 9, trailing: 14)
        appearance.baseForegroundColor = .white
        appearance.baseBackgroundColor = UIColor(white: 0.14, alpha: 1)
        appearance.background.strokeColor = UIColor(white: 0.3, alpha: 1)
        appearance.background.strokeWidth = 1
        appearance.cornerStyle = .capsule
        appearance.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        toggle.configuration = appearance
        toggle.accessibilityHint = panel.isHidden ? "显示触点坐标和事件间隔" : "隐藏触控记录"
    }

    private func queuePanelRefresh() {
        guard !panel.isHidden, !panelRefreshQueued else { return }
        panelRefreshQueued = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 30) { [weak self] in
            guard let self else { return }
            self.panelRefreshQueued = false
            if !self.panel.isHidden {
                self.refreshPanel()
            }
        }
    }

    private func refreshPanel(resetScroll: Bool = false) {
        panel.showRecent(
            latestNumber: recorder.latestPacketNumber, retainedCount: recorder.packetCount,
            limit: visiblePacketLimit, resetScroll: resetScroll
        )
    }
}
