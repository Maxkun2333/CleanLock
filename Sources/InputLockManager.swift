import Cocoa
import SwiftUI
import ApplicationServices
import IOKit.pwr_mgt

enum PowerButtonGuard {
    private static let loginWindowDomain = "com.apple.loginwindow" as CFString
    private static let disableImmediateLockKey = "DisableScreenLockImmediate" as CFString

    private static let overrideActiveDefaultsKey = "CleanLock.ScreenLockOverrideActive"
    private static let previousExistedDefaultsKey = "CleanLock.PrevScreenLockExisted"
    private static let previousBoolDefaultsKey = "CleanLock.PrevScreenLockBool"

    /// Blocks short-press Touch ID / Power button from locking macOS while CleanLock is active.
    static func enableWhileLocked() {
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: overrideActiveDefaultsKey) {
            let existing = CFPreferencesCopyAppValue(disableImmediateLockKey, loginWindowDomain)
            defaults.set(existing != nil, forKey: previousExistedDefaultsKey)
            if let boolVal = existing as? Bool {
                defaults.set(boolVal, forKey: previousBoolDefaultsKey)
            }
            defaults.set(true, forKey: overrideActiveDefaultsKey)
        }

        CFPreferencesSetAppValue(disableImmediateLockKey, kCFBooleanTrue, loginWindowDomain)
        _ = CFPreferencesAppSynchronize(loginWindowDomain)
    }

    /// Restores the user's original loginwindow Touch ID / Power button lock behavior.
    static func restoreIfNeeded() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: overrideActiveDefaultsKey) else { return }

        if defaults.bool(forKey: previousExistedDefaultsKey) {
            let prevBool: CFBoolean = defaults.bool(forKey: previousBoolDefaultsKey) ? kCFBooleanTrue : kCFBooleanFalse
            CFPreferencesSetAppValue(disableImmediateLockKey, prevBool, loginWindowDomain)
        } else {
            CFPreferencesSetAppValue(disableImmediateLockKey, nil, loginWindowDomain)
        }
        _ = CFPreferencesAppSynchronize(loginWindowDomain)

        defaults.set(false, forKey: overrideActiveDefaultsKey)
        defaults.removeObject(forKey: previousExistedDefaultsKey)
        defaults.removeObject(forKey: previousBoolDefaultsKey)
    }
}

private func keyboardTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let manager = Unmanaged<InputLockManager>.fromOpaque(userInfo).takeUnretainedValue()
    return manager.handleKeyboardTapEvent(proxy: proxy, type: type, event: event)
}

private func pointerAndSystemTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let manager = Unmanaged<InputLockManager>.fromOpaque(userInfo).takeUnretainedValue()
    return manager.handlePointerAndSystemTapEvent(proxy: proxy, type: type, event: event)
}

final class InputLockManager: ObservableObject {
    static let shared = InputLockManager()

    @Published private(set) var isLocked: Bool = false
    @Published private(set) var hasAccessibilityPermission: Bool = AXIsProcessTrusted()
    @Published var unlockCombo: UnlockCombo = UnlockCombo.load() {
        didSet {
            unlockCombo.save()
        }
    }

    /// Fallback auto-unlock timer in minutes (0 = disabled, default = 5 minutes safety net)
    @Published var autoUnlockMinutes: Int = {
        if UserDefaults.standard.object(forKey: "CleanLock.AutoUnlockMinutes") == nil {
            return 5
        }
        return UserDefaults.standard.integer(forKey: "CleanLock.AutoUnlockMinutes")
    }() {
        didSet {
            UserDefaults.standard.set(autoUnlockMinutes, forKey: "CleanLock.AutoUnlockMinutes")
        }
    }

    @Published private(set) var activeModifierFlags: CGEventFlags = []
    @Published private(set) var activePressedKeys: Set<UInt16> = []
    @Published private(set) var blockedCount: Int = 0
    @Published private(set) var remainingSeconds: Int? = nil
    @Published var errorMessage: String? = nil

    private var keyboardTapPort: CFMachPort?
    private var keyboardRunLoopSource: CFRunLoopSource?
    private var pointerTapPort: CFMachPort?
    private var pointerRunLoopSource: CFRunLoopSource?

    private var permissionPollTimer: Timer?
    private var countdownTimer: Timer?
    private var isCursorHidden: Bool = false
    private var hidKeyStateReliable: Bool = false
    private var keyDownTimestamps: [UInt16: CFTimeInterval] = [:]

    private var overlayWindows: [NSWindow] = []
    private var screenObserver: NSObjectProtocol?
    private var resignActiveObserver: NSObjectProtocol?
    private var systemScreenLockObserver: NSObjectProtocol?
    private var displaySleepAssertionID: IOPMAssertionID = 0
    private var hasDisplaySleepAssertion: Bool = false

    private init() {
        // Self-heal if previous session exited abnormally while locked
        PowerButtonGuard.restoreIfNeeded()
        startPermissionPolling()
    }

    deinit {
        unlock()
        permissionPollTimer?.invalidate()
    }

    // MARK: - Accessibility Permission

    func refreshAccessibilityStatus() {
        let trusted = AXIsProcessTrusted()
        if hasAccessibilityPermission != trusted {
            hasAccessibilityPermission = trusted
        }
        if trusted && errorMessage != nil {
            errorMessage = nil
        }
    }

    func requestAccessibilityPermission() {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [promptKey: true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        hasAccessibilityPermission = trusted

        if !trusted {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    private func startPermissionPolling() {
        permissionPollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            if !self.isLocked {
                self.refreshAccessibilityStatus()
            }
        }
    }

    // MARK: - Lock / Unlock Lifecycle

    func startLockWithBriefDelay() {
        refreshAccessibilityStatus()
        guard hasAccessibilityPermission else {
            requestAccessibilityPermission()
            errorMessage = "请先在「系统设置 → 隐私与安全性 → 辅助功能」中勾选允许 CleanLock，授权后即可一键锁定。"
            return
        }

        errorMessage = nil
        // Slight delay lets the mouseUp click animation finish cleanly before freezing input
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            self?.lock()
        }
    }

    func lock() {
        guard !isLocked else { return }
        refreshAccessibilityStatus()
        guard hasAccessibilityPermission else {
            requestAccessibilityPermission()
            errorMessage = "未检测到辅助功能权限，无法拦截全局键盘与触控板输入。"
            return
        }

        // Reset tracking state
        activeModifierFlags = []
        activePressedKeys.removeAll()
        keyDownTimestamps.removeAll()
        blockedCount = 0

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        // STEP 1: Create keyboard-only tap FIRST.
        // Per Apple CGEvent.h, if keyboard monitoring is not permitted, a keyboard-only mask
        // guarantees tapCreate returns nil so we NEVER lock mouse/trackpad without keyboard unlock working.
        let keyboardMask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue)

        guard let kbTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: keyboardMask,
            callback: keyboardTapCallback,
            userInfo: selfPtr
        ) else {
            errorMessage = "无法创建键盘拦截器，请确认已在「辅助功能」权限中开启 CleanLock（如已勾选，可先关闭再重新勾选一次）。"
            requestAccessibilityPermission()
            return
        }

        // STEP 2: Create pointer, trackpad gesture, scroll, and media/system button tap.
        let pointerMask = Self.buildPointerAndSystemEventMask()
        guard let ptrTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: pointerMask,
            callback: pointerAndSystemTapCallback,
            userInfo: selfPtr
        ) else {
            CFMachPortInvalidate(kbTap)
            errorMessage = "无法创建触控板/鼠标拦截器，请检查辅助功能权限。"
            return
        }

        let kbSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, kbTap, 0)
        let ptrSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, ptrTap, 0)

        self.keyboardTapPort = kbTap
        self.keyboardRunLoopSource = kbSource
        self.pointerTapPort = ptrTap
        self.pointerRunLoopSource = ptrSource

        if let kbSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), kbSource, .commonModes)
        }
        if let ptrSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), ptrSource, .commonModes)
        }

        CGEvent.tapEnable(tap: kbTap, enable: true)
        CGEvent.tapEnable(tap: ptrTap, enable: true)

        isLocked = true

        // STEP 3: Present fullscreen lock shield across all displays & lock cursor/gestures/power button
        PowerButtonGuard.enableWhileLocked()
        acquireDisplaySleepAssertion()
        NSApp.activate(ignoringOtherApps: true)
        showOverlayWindows()
        applyLockedPresentationOptions()
        CGAssociateMouseAndMouseCursorPosition(0)
        hideCursorIfNeeded()
        registerLockObservers()
        startAutoUnlockCountdownIfNeeded()
    }

    func unlock() {
        // Always ensure taps, power button pref, and cursor state are cleaned up idempotently
        let wasLocked = isLocked
        isLocked = false

        countdownTimer?.invalidate()
        countdownTimer = nil
        remainingSeconds = nil

        unregisterLockObservers()
        tearDownEventTaps()

        PowerButtonGuard.restoreIfNeeded()
        releaseDisplaySleepAssertion()

        CGAssociateMouseAndMouseCursorPosition(1)
        unhideCursorIfNeeded()
        NSApp.presentationOptions = []

        closeOverlayWindows()

        activeModifierFlags = []
        activePressedKeys.removeAll()
        keyDownTimestamps.removeAll()

        if wasLocked {
            NSApp.activate(ignoringOtherApps: true)
            for window in NSApp.windows where !(window is LockShieldWindow) {
                if window.canBecomeMain {
                    window.makeKeyAndOrderFront(nil)
                }
            }
        }
    }

    // MARK: - Event Tap Handlers

    fileprivate func handleKeyboardTapEvent(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = keyboardTapPort {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return nil
        }

        guard isLocked else {
            return Unmanaged.passUnretained(event)
        }

        let relevantModifiers: CGEventFlags = [.maskControl, .maskAlternate, .maskShift, .maskCommand]
        let currentMods = event.flags.intersection(relevantModifiers)
        let rawKeyCode = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        let now = CACurrentMediaTime()

        var updatedKeys = activePressedKeys

        switch type {
        case .keyDown:
            if !KeyCodeMapper.isModifierKeyCode(rawKeyCode) {
                if CGEventSource.keyState(.hidSystemState, key: rawKeyCode) {
                    hidKeyStateReliable = true
                    updatedKeys = updatedKeys.filter { key in
                        key == rawKeyCode || CGEventSource.keyState(.hidSystemState, key: key)
                    }
                } else {
                    updatedKeys = updatedKeys.filter { key in
                        key == rawKeyCode || (now - (keyDownTimestamps[key] ?? 0)) <= 2.5
                    }
                }
                updatedKeys.insert(rawKeyCode)
                keyDownTimestamps[rawKeyCode] = now
            }
            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                blockedCount += 1
            }

        case .keyUp:
            updatedKeys.remove(rawKeyCode)
            keyDownTimestamps.removeValue(forKey: rawKeyCode)

        case .flagsChanged:
            if hidKeyStateReliable && !updatedKeys.isEmpty {
                updatedKeys = updatedKeys.filter { key in
                    CGEventSource.keyState(.hidSystemState, key: key)
                }
            }

        default:
            break
        }

        if activeModifierFlags != currentMods {
            activeModifierFlags = currentMods
        }
        if activePressedKeys != updatedKeys {
            activePressedKeys = updatedKeys
        }

        // Check simultaneous unlock combination
        if unlockCombo.matches(activeFlags: currentMods, pressedKeys: updatedKeys) {
            DispatchQueue.main.async { [weak self] in
                self?.unlock()
            }
        }

        // Swallow all keyboard input while locked
        return nil
    }

    fileprivate func handlePointerAndSystemTapEvent(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = pointerTapPort {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return nil
        }

        guard isLocked else {
            return Unmanaged.passUnretained(event)
        }

        // NX_SYSDEFINED = 14: block media keys, brightness, volume, illumination, power/eject, aux mouse buttons
        if type.rawValue == 14 {
            if let nsEvent = NSEvent(cgEvent: event) {
                let subtype = Int(nsEvent.subtype.rawValue)
                // 1 = power key, 7 = aux mouse buttons, 8 = media/volume/brightness keys, 10 = eject
                if subtype == 1 || subtype == 7 || subtype == 8 || subtype == 10 {
                    // For subtype 8, bit 8..15 of data1 holds key state (0xA = keyDown)
                    let keyState = (nsEvent.data1 & 0xFF00) >> 8
                    if subtype != 8 || keyState == 0x0A {
                        blockedCount += 1
                    }
                    return nil
                }
            }
            return Unmanaged.passUnretained(event)
        }

        if type == .leftMouseDown || type == .rightMouseDown || type == .otherMouseDown {
            blockedCount += 1
        }

        // Swallow all mouse, trackpad, scroll, pressure, and gesture events
        return nil
    }

    private static func buildPointerAndSystemEventMask() -> CGEventMask {
        let rawTypes: [UInt32] = [
            CGEventType.leftMouseDown.rawValue,
            CGEventType.leftMouseUp.rawValue,
            CGEventType.rightMouseDown.rawValue,
            CGEventType.rightMouseUp.rawValue,
            CGEventType.mouseMoved.rawValue,
            CGEventType.leftMouseDragged.rawValue,
            CGEventType.rightMouseDragged.rawValue,
            8,  // mouseEntered
            9,  // mouseExited
            14, // NX_SYSDEFINED (media/volume/brightness/aux buttons)
            18, // rotate
            19, // beginGesture
            20, // endGesture
            CGEventType.scrollWheel.rawValue,
            CGEventType.tabletPointer.rawValue,
            CGEventType.tabletProximity.rawValue,
            CGEventType.otherMouseDown.rawValue,
            CGEventType.otherMouseUp.rawValue,
            CGEventType.otherMouseDragged.rawValue,
            28, // NX_ZOOM
            29, // gesture
            30, // magnify
            31, // swipe
            32, // smartMagnify
            33, // quickLook
            34, // pressure (Force Touch)
            37, // directTouch (Touch Bar)
            38, // changeMode
            40  // mouseCancelled
        ]

        var mask: CGEventMask = 0
        for raw in rawTypes where raw < 63 {
            mask |= (CGEventMask(1) << CGEventMask(raw))
        }
        return mask
    }

    private func tearDownEventTaps() {
        if let kbTap = keyboardTapPort {
            CGEvent.tapEnable(tap: kbTap, enable: false)
            if let kbSource = keyboardRunLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), kbSource, .commonModes)
            }
            CFMachPortInvalidate(kbTap)
        }
        keyboardRunLoopSource = nil
        keyboardTapPort = nil

        if let ptrTap = pointerTapPort {
            CGEvent.tapEnable(tap: ptrTap, enable: false)
            if let ptrSource = pointerRunLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), ptrSource, .commonModes)
            }
            CFMachPortInvalidate(ptrTap)
        }
        pointerRunLoopSource = nil
        pointerTapPort = nil
    }

    // MARK: - Presentation Options, Cursor & Shield Windows

    private func applyLockedPresentationOptions() {
        var options: NSApplication.PresentationOptions = [
            .hideDock,
            .hideMenuBar,
            .disableProcessSwitching,
            .disableForceQuit,
            .disableSessionTermination,
            .disableHideApplication,
            .disableAppleMenu,
            .disableCursorLocationAssistance
        ]
        if #available(macOS 27.0, *) {
            // NSApplicationPresentationDisableScreenCornerInteractions (1 << 15),
            // constructed by rawValue so older macOS SDKs (e.g. GitHub Actions macos-latest) compile cleanly.
            options.insert(NSApplication.PresentationOptions(rawValue: 1 << 15))
        }
        NSApp.presentationOptions = options
    }

    private func acquireDisplaySleepAssertion() {
        releaseDisplaySleepAssertion()
        var assertionID: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "CleanLock keyboard cleaning mode" as CFString,
            &assertionID
        )
        if result == kIOReturnSuccess {
            displaySleepAssertionID = assertionID
            hasDisplaySleepAssertion = true
        }
    }

    private func releaseDisplaySleepAssertion() {
        if hasDisplaySleepAssertion {
            IOPMAssertionRelease(displaySleepAssertionID)
            displaySleepAssertionID = 0
            hasDisplaySleepAssertion = false
        }
    }

    private func hideCursorIfNeeded() {
        if !isCursorHidden {
            NSCursor.hide()
            isCursorHidden = true
        }
    }

    private func unhideCursorIfNeeded() {
        if isCursorHidden {
            NSCursor.unhide()
            isCursorHidden = false
        }
    }

    private func showOverlayWindows() {
        closeOverlayWindows()
        let screens = NSScreen.screens
        let primaryScreen = NSScreen.main ?? screens.first

        for screen in screens {
            let isPrimary = (screen == primaryScreen)
            let window = LockShieldWindow(screen: screen, isPrimary: isPrimary, manager: self)
            window.orderFrontRegardless()
            overlayWindows.append(window)
        }
        overlayWindows.first?.makeKey()
    }

    private func closeOverlayWindows() {
        for window in overlayWindows {
            window.orderOut(nil)
            window.close()
        }
        overlayWindows.removeAll()
    }

    private func registerLockObservers() {
        unregisterLockObservers()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isLocked else { return }
            self.showOverlayWindows()
        }

        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isLocked else { return }
            NSApp.activate(ignoringOtherApps: true)
            CGAssociateMouseAndMouseCursorPosition(0)
        }

        // Safety fallback: if an MDM policy ever forces macOS screen lock anyway, auto-unlock CleanLock
        // so the user can type their password on the system login screen.
        systemScreenLockObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.unlock()
        }
    }

    private func unregisterLockObservers() {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
        if let resignActiveObserver {
            NotificationCenter.default.removeObserver(resignActiveObserver)
            self.resignActiveObserver = nil
        }
        if let systemScreenLockObserver {
            DistributedNotificationCenter.default().removeObserver(systemScreenLockObserver)
            self.systemScreenLockObserver = nil
        }
    }

    private func startAutoUnlockCountdownIfNeeded() {
        countdownTimer?.invalidate()
        countdownTimer = nil

        guard autoUnlockMinutes > 0 else {
            remainingSeconds = nil
            return
        }

        remainingSeconds = autoUnlockMinutes * 60
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, self.isLocked else { return }
            guard let current = self.remainingSeconds else { return }
            if current <= 1 {
                self.unlock()
            } else {
                self.remainingSeconds = current - 1
            }
        }
    }
}

final class LockShieldWindow: NSWindow {
    init(screen: NSScreen, isPrimary: Bool, manager: InputLockManager) {
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        self.setFrame(screen.frame, display: true)
        self.isReleasedWhenClosed = false
        self.level = .screenSaver
        self.backgroundColor = .clear
        self.isOpaque = false
        self.hasShadow = false
        self.ignoresMouseEvents = false
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        self.contentView = NSHostingView(
            rootView: LockOverlayView(manager: manager, isPrimaryDisplay: isPrimary)
        )
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
