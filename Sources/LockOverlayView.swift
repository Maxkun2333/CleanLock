import SwiftUI

struct KeyCapBadgeView: View {
    let item: KeyCapItem
    var isPressed: Bool = false
    var large: Bool = false

    var body: some View {
        HStack(spacing: large ? 6 : 4) {
            Text(item.symbol)
                .font(.system(size: large ? 20 : 14, weight: .bold, design: .rounded))
            if !item.label.isEmpty {
                Text(item.label)
                    .font(.system(size: large ? 15 : 12, weight: .semibold, design: .rounded))
            }
        }
        .padding(.horizontal, large ? 16 : 11)
        .padding(.vertical, large ? 11 : 7)
        .foregroundStyle(isPressed ? Color.white : Color.primary)
        .background(
            RoundedRectangle(cornerRadius: large ? 12 : 8, style: .continuous)
                .fill(
                    isPressed
                        ? LinearGradient(
                            colors: [Color.green, Color(red: 0.10, green: 0.68, blue: 0.36)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        : LinearGradient(
                            colors: [
                                Color(nsColor: .controlBackgroundColor),
                                Color(nsColor: .windowBackgroundColor)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: large ? 12 : 8, style: .continuous)
                .strokeBorder(
                    isPressed ? Color.green.opacity(0.9) : Color.primary.opacity(0.16),
                    lineWidth: isPressed ? 2 : 1
                )
        )
        .shadow(
            color: isPressed ? Color.green.opacity(0.45) : Color.black.opacity(0.12),
            radius: isPressed ? 8 : 2,
            x: 0,
            y: isPressed ? 0 : 2
        )
        .scaleEffect(isPressed ? 1.05 : 1.0)
        .animation(.easeOut(duration: 0.12), value: isPressed)
    }
}

struct LockOverlayView: View {
    @ObservedObject var manager: InputLockManager
    let isPrimaryDisplay: Bool

    var body: some View {
        ZStack {
            // Calm dark translucent backdrop across the entire screen
            Color.black.opacity(0.84)
                .ignoresSafeArea()

            RadialGradient(
                colors: [
                    Color.blue.opacity(0.16),
                    Color.clear
                ],
                center: .center,
                startRadius: 40,
                endRadius: 520
            )
            .ignoresSafeArea()

            if isPrimaryDisplay {
                primaryCard
            } else {
                secondaryCard
            }
        }
        .environment(\.colorScheme, .dark)
    }

    private var primaryCard: some View {
        VStack(spacing: 26) {
            ZStack {
                Circle()
                    .fill(Color.blue.opacity(0.18))
                    .frame(width: 84, height: 84)
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(Color.cyan)
            }

            VStack(spacing: 8) {
                Text("键盘与触控板已锁定")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text("所有按键、电源/触控 ID 锁屏键、鼠标与触控板手势均已屏蔽，请放心擦拭清洁")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(.white.opacity(0.72))
            }

            // Live blocked input feedback pill
            HStack(spacing: 8) {
                Circle()
                    .fill(Color.green)
                    .frame(width: 8, height: 8)
                Text("已安全拦截 \(manager.blockedCount) 次擦拭按键 / 触碰")
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.88))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(Color.white.opacity(0.08))
            )

            Divider()
                .overlay(Color.white.opacity(0.12))
                .padding(.horizontal, 16)

            // Unlock instructions with real-time keycap highlight
            VStack(spacing: 14) {
                Text("同时按下以下组合键即可解锁（按下时会亮起绿色）")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))

                HStack(spacing: 10) {
                    let items = manager.unlockCombo.items
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Text("+")
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.5))
                        }
                        KeyCapBadgeView(
                            item: item,
                            isPressed: manager.unlockCombo.isItemPressed(
                                item,
                                activeFlags: manager.activeModifierFlags,
                                pressedKeys: manager.activePressedKeys
                            ),
                            large: true
                        )
                    }
                }
            }

            if let remaining = manager.remainingSeconds {
                Text("安全兜底：\(formatTime(remaining)) 后自动解锁")
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.48))
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, 44)
        .padding(.vertical, 38)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(white: 0.12).opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                )
        )
        .shadow(color: Color.black.opacity(0.5), radius: 30, x: 0, y: 16)
    }

    private var secondaryCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 32))
                .foregroundStyle(Color.cyan)
            Text("键盘与触控板已锁定")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("同时按下 \(manager.unlockCombo.summaryText) 解锁")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(32)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(white: 0.12).opacity(0.9))
        )
    }

    private func formatTime(_ totalSeconds: Int) -> String {
        let mins = totalSeconds / 60
        let secs = totalSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}
