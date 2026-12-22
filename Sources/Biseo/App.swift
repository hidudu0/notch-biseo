import AppKit
import Combine
import ServiceManagement
import BiseoCore

@main
enum Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model: Assistant
    private let panel: NotchPanel
    private let trigger = NotchTrigger()
    private var statusItem: NSStatusItem!
    private var hotkey = HotkeyState()
    private var tap: CFMachPort?
    private var monitors: [Any] = []
    private var bag = Set<AnyCancellable>()
    private var trustTimer: Timer?
    private var previousApp: NSRunningApplication?

    override init() {
        model = Assistant()
        panel = NotchPanel(model: model)
        super.init()
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        setUpStatusItem()
        setUpEditMenu()

        trigger.onClick = { [weak self] in
            guard let self else { return }
            self.model.visible ? self.model.escape() : self.model.openTyping()
        }
        trigger.placeOnNotch()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.trigger.placeOnNotch() }
        }

        model.onShow = { [weak self] in
            self?.panel.placeOnMouseScreen()
            self?.panel.orderFrontRegardless()
        }
        model.onHide = { [weak self] in
            self?.giveFocusBack()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { // 노치 크기로 접히는 애니메이션이 끝난 뒤
                guard let self, !self.model.visible else { return }
                self.panel.orderOut(nil)
            }
        }
        model.$focusToken.dropFirst().sink { [weak self] _ in self?.takeFocus() }.store(in: &bag)
        model.$working.sink { [weak self] in self?.updateIcon(working: $0) }.store(in: &bag)

        // 패널 바깥 클릭 = 닫기. 마우스 전역 감시는 권한이 필요 없다.
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.model.visible else { return }
                self.model.escape()
            }
        } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard e.keyCode == 53, let self, self.model.visible else { return e }
            self.model.escape(); return nil
        } as Any)

        if AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary) {
            installKeyTap()
        } else {
            // 손쉬운 사용 권한이 켜지면 그때 단축키를 건다.
            trustTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
                MainActor.assumeIsolated {
                    guard AXIsProcessTrusted() else { return }
                    timer.invalidate()
                    self?.installKeyTap()
                }
            }
        }
        // 권한 창은 처음 한 번만 뜬다 (이미 허용했으면 아무것도 안 뜬다). 설정 화면은 메뉴에서만 연다.
        Listener.requestPermissions { _ in }
    }

    // MARK: 포커스 (패널에 바로 타이핑되게)

    private func takeFocus() {
        if !NSApp.isActive { previousApp = NSWorkspace.shared.frontmostApplication }
        NSApp.activate()
        panel.makeKey()
    }

    private func giveFocusBack() {
        guard NSApp.isActive, let app = previousApp else { return }
        previousApp = nil
        app.activate()
    }

    // MARK: ⌥ Space 단축키

    /// Space를 다른 앱에 보내지 않고 가로채야 해서 이벤트 탭을 쓴다 (손쉬운 사용 권한 필요).
    private func installKeyTap() {
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, info in
            let me = Unmanaged<AppDelegate>.fromOpaque(info!).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = me.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                return Unmanaged.passUnretained(event)
            }
            let swallow = MainActor.assumeIsolated { me.handleKey(type: type, event: event) }
            return swallow ? nil : Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: CGEventMask(mask), callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            model.error = "단축키를 걸지 못했어요. 손쉬운 사용 권한을 확인해 주세요."
            return
        }
        self.tap = tap
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func handleKey(type: CGEventType, event: CGEvent) -> Bool {
        let flags = event.flags
        let input: KeyInput
        switch type {
        case .keyDown where event.getIntegerValueField(.keyboardEventKeycode) == 49:
            input = .spaceDown(option: flags.contains(.maskAlternate),
                               others: !flags.intersection([.maskCommand, .maskControl, .maskShift]).isEmpty)
        case .keyUp where event.getIntegerValueField(.keyboardEventKeycode) == 49:
            input = .spaceUp
        case .flagsChanged where !flags.contains(.maskAlternate):
            input = .optionUp
        default:
            return false
        }
        let result = hotkey.handle(input, at: ProcessInfo.processInfo.systemUptime)
        switch result.event {
        case .down: model.hotkeyDown()
        case .up(let held): model.hotkeyUp(held: held)
        case nil: break
        }
        return result.swallow
    }

    // MARK: 메뉴 막대

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        updateIcon(working: false)
        let menu = NSMenu()
        menu.addItem(withTitle: "비서 열기", action: #selector(openPanel), keyEquivalent: "").target = self
        let login = NSMenuItem(title: "로그인 시 자동 실행", action: #selector(toggleLogin(_:)), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(withTitle: "권한 설정 열기", action: #selector(openPermissions), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }

    /// 메뉴 막대가 없는 앱이라 ⌘X·⌘C·⌘V·⌘A가 입력칸에 안 먹는다. 보이지 않는 편집 메뉴로 단축키만 단다.
    private func setUpEditMenu() {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let item = NSMenuItem()
        item.submenu = edit
        NSApp.mainMenu = NSMenu()
        NSApp.mainMenu?.addItem(item)
    }

    private func updateIcon(working: Bool) {
        let name = working ? "ellipsis.circle.fill" : "sparkle"
        statusItem?.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: working ? "비서 일하는 중" : "비서")
    }

    @objc private func openPanel() { model.openTyping() }

    @objc private func openPermissions() {
        if !AXIsProcessTrusted() { Permissions.openAccessibilitySettings() }
        else if !CGPreflightScreenCaptureAccess() { Permissions.openScreenRecordingSettings() }
        else { Permissions.openMicrophoneSettings() }
    }

    @objc private func toggleLogin(_ item: NSMenuItem) {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            model.error = "자동 실행 설정 실패: \(error.localizedDescription)"
        }
        item.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }
}
