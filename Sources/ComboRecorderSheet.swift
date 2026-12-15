import SwiftUI
import Cocoa

struct ComboRecorderSheet: View {
    let initialCombo: UnlockCombo
    let onSave: (UnlockCombo) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var recordedCombo: UnlockCombo
    @State private var peakBurstCombo: UnlockCombo? = nil
    @State private var liveModifiers: NSEvent.ModifierFlags = []
    @State private var liveKeys: Set<UInt16> = []
    @State private var statusHint: String = "请同时按下 2 ~ 4 个按键录制新的解锁组合键"
    @State private var isHintWarning: Bool = false
    @State private var eventMonitor: Any? = nil

    init(initialCombo: UnlockCombo, onSave: @escaping (UnlockCombo) -> Void) {
        self.initialCombo = initialCombo
        self.onSave = onSave
        self._recordedCombo = State(initialValue: initialCombo)
    }

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text("设置解锁组合键")
                    .font(.system(size: 17, weight: .bold))
                Text("擦拭键盘时建议选择分布在键盘左右两侧的 2 ~ 4 个按键")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            // Keycap preview box
            VStack(spacing: 14) {
                let displayCombo = currentPreviewCombo
                HStack(spacing: 8) {
                    let items = displayCombo.items
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Text("+")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        KeyCapBadgeView(
                            item: item,
                            isPressed: isHoldingAnyKey,
                            large: false
                        )
                    }
                }
                .frame(minHeight: 42)

                Text(statusHint)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isHintWarning ? Color.orange : Color.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                isHoldingAnyKey ? Color.accentColor : Color.primary.opacity(0.12),
                                lineWidth: isHoldingAnyKey ? 2 : 1
                            )
                    )
            )

            HStack {
                Button("恢复默认 (⌃ + ⌥ + U)") {
                    recordedCombo = .defaultCombo
                    peakBurstCombo = nil
                    isHintWarning = false
                    statusHint = "已恢复默认组合键：⌃ Control + ⌥ Option + U"
                }
                .buttonStyle(.link)
                .font(.system(size: 12))

                Spacer()

                Button("取消") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("保存") {
                    onSave(recordedCombo)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!recordedCombo.isValid)
            }
        }
        .padding(24)
        .frame(width: 420)
        .onAppear {
            startMonitoring()
        }
        .onDisappear {
            stopMonitoring()
        }
    }

    private var isHoldingAnyKey: Bool {
        !liveModifiers.isEmpty || !liveKeys.isEmpty
    }

    private var currentPreviewCombo: UnlockCombo {
        if let peak = peakBurstCombo, peak.totalKeyCount > 0, isHoldingAnyKey {
            return peak
        }
        return recordedCombo
    }

    private func startMonitoring() {
        stopMonitoring()
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { event in
            handleLocalKeyEvent(event)
            return nil
        }
    }

    private func stopMonitoring() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
    }

    private func handleLocalKeyEvent(_ event: NSEvent) {
        let wasIdle = !isHoldingAnyKey
        let relevantMask: NSEvent.ModifierFlags = [.control, .option, .shift, .command]
        let mods = event.modifierFlags.intersection(relevantMask)
        let code = event.keyCode

        switch event.type {
        case .keyDown:
            if !KeyCodeMapper.isModifierKeyCode(code) {
                liveKeys.insert(code)
            }
        case .keyUp:
            liveKeys.remove(code)
        case .flagsChanged:
            break
        default:
            break
        }
        liveModifiers = mods

        let liveCombo = UnlockCombo(
            useControl: liveModifiers.contains(.control),
            useOption: liveModifiers.contains(.option),
            useShift: liveModifiers.contains(.shift),
            useCommand: liveModifiers.contains(.command),
            keyCodes: Array(liveKeys).sorted()
        )

        if wasIdle && liveCombo.totalKeyCount > 0 {
            peakBurstCombo = liveCombo
        } else if liveCombo.totalKeyCount > 0 {
            if let existingPeak = peakBurstCombo {
                if liveCombo.totalKeyCount >= existingPeak.totalKeyCount {
                    peakBurstCombo = liveCombo
                }
            } else {
                peakBurstCombo = liveCombo
            }
        }

        if let peak = peakBurstCombo {
            if peak.isValid {
                recordedCombo = peak
                isHintWarning = false
                statusHint = "已录制 \(peak.totalKeyCount) 键组合：\(peak.summaryText)"
            } else if peak.totalKeyCount == 1 {
                isHintWarning = true
                statusHint = "至少需要同时按下 2 个按键（避免擦拭时单键误触解锁）"
            } else if peak.totalKeyCount > 4 {
                isHintWarning = true
                statusHint = "最多支持同时按下 4 个按键，请减少按键数量"
            }
        }

        if !isHoldingAnyKey {
            peakBurstCombo = nil
        }
    }
}
