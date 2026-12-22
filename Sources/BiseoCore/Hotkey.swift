import Foundation

public enum HotkeyEvent: Equatable, Sendable {
    case down
    case up(held: TimeInterval)
}

/// 단축키 판정에 쓰는 키 입력만 추린 것.
public enum KeyInput: Equatable, Sendable {
    case spaceDown(option: Bool, others: Bool)  // others = ⌘⌃⇧ 중 하나라도
    case spaceUp
    case optionUp
}

/// ⌥ Space를 누르는 동안 말하기. `swallow`가 true면 그 키는 다른 앱에 보내지 않는다.
public struct HotkeyState {
    private var downAt: TimeInterval?
    public init() {}

    public mutating func handle(_ input: KeyInput, at t: TimeInterval) -> (event: HotkeyEvent?, swallow: Bool) {
        switch input {
        case .spaceDown(let option, let others):
            if downAt != nil { return (nil, true) }           // 키 반복
            guard option && !others else { return (nil, false) }
            downAt = t
            return (.down, true)
        case .spaceUp, .optionUp:
            guard let start = downAt else { return (nil, false) }
            downAt = nil
            return (.up(held: t - start), input == .spaceUp)
        }
    }
}

public enum PressKind: Equatable, Sendable { case tap, hold }

public func pressKind(held: TimeInterval) -> PressKind { held < 0.3 ? .tap : .hold }
