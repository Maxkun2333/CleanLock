import SwiftUI

struct MainView: View {
    @ObservedObject var manager: InputLockManager
    @State private var isShowingRecorder: Bool = false

    private let timeoutOptions: [(label: String, minutes: Int)] = [
        ("关闭", 0),
        ("1 分钟", 1),
        ("3 分钟", 3),
        ("5 分钟", 5),
        ("10 分钟", 10)
    ]

    var body: some View {
        VStack(spacing: 20) {
            // Header
            VStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.16, green: 0.48, blue: 0.96),
                                    Color(red: 0.12, green: 0.34, blue: 0.82)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 64, height: 64)
                        .shadow(color: Color.blue.opacity(0.28), radius: 10, x: 0, y: 5)

                    Image(systemName: "keyboard.badge.eye.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(.white)
                }

                Text("净键锁 CleanLock")
                    .font(.system(size: 21, weight: .bold, design: .rounded))

                Text("一键锁定键盘与触控板，安心擦拭清洁 Mac")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 6)

            // Permission Banner or Ready Status
            permissionSection

            // Unlock Combo Card
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("解锁快捷键（同时按下）", systemImage: "key.horizontal.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("修改按键") {
                        isShowingRecorder = true
                    }
                    .buttonStyle(.link)
                    .font(.system(size: 12, weight: .medium))
                }

                HStack(spacing: 8) {
                    let items = manager.unlockCombo.items
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Text("+")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        KeyCapBadgeView(item: item, isPressed: false, large: false)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )
            )

            // Error Message if any
            if let error = manager.errorMessage {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.orange.opacity(0.10))
                )
            }

            // Primary Start Lock Button
            Button {
                manager.startLockWithBriefDelay()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 16, weight: .semibold))
                    Text("开始锁定")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            manager.hasAccessibilityPermission
                                ? LinearGradient(
                                    colors: [
                                        Color(red: 0.15, green: 0.50, blue: 0.98),
                                        Color(red: 0.11, green: 0.38, blue: 0.88)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                                : LinearGradient(
                                    colors: [Color.gray.opacity(0.65), Color.gray.opacity(0.55)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                        )
                )
                .shadow(
                    color: manager.hasAccessibilityPermission ? Color.blue.opacity(0.28) : Color.clear,
                    radius: 8,
                    x: 0,
                    y: 4
                )
            }
            .buttonStyle(.plain)

            // Footer: Safety Auto-Unlock Timeout
            HStack {
                Text("超时自动解锁（安全兜底）")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("", selection: $manager.autoUnlockMinutes) {
                    ForEach(timeoutOptions, id: \.minutes) { opt in
                        Text(opt.label).tag(opt.minutes)
                    }
                }
                .labelsHidden()
                .frame(width: 105)
                .controlSize(.small)
            }
            .padding(.horizontal, 4)
        }
        .padding(24)
        .frame(width: 400)
        .sheet(isPresented: $isShowingRecorder) {
            ComboRecorderSheet(initialCombo: manager.unlockCombo) { newCombo in
                manager.unlockCombo = newCombo
            }
        }
        .onAppear {
            manager.refreshAccessibilityStatus()
        }
    }

    @ViewBuilder
    private var permissionSection: some View {
        if manager.hasAccessibilityPermission {
            HStack(spacing: 6) {
                Circle()
                    .fill(Color.green)
                    .frame(width: 8, height: 8)
                Text("辅助功能权限已就绪")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(Color.green.opacity(0.10))
            )
        } else {
            HStack(spacing: 12) {
                Image(systemName: "hand.raised.shield.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(.orange)

                VStack(alignment: .leading, spacing: 2) {
                    Text("需要开启「辅助功能」权限")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text("允许拦截输入（更新后若已勾选，先关再开一次即可）")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("去开启") {
                    manager.requestAccessibilityPermission()
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.small)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.orange.opacity(0.10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.orange.opacity(0.30), lineWidth: 1)
                    )
            )
        }
    }
}
