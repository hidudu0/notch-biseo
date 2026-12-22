import XCTest
@testable import BiseoCore

final class CoreTests: XCTestCase {
    func testParseInit() {
        let line = #"{"type":"system","subtype":"init","session_id":"abc","tools":[]}"#
        XCTAssertEqual(parseStreamLine(line), [.session("abc")])
    }

    func testParseText() {
        let line = #"{"type":"assistant","message":{"content":[{"type":"thinking","thinking":""},{"type":"text","text":"안녕"}]}}"#
        XCTAssertEqual(parseStreamLine(line), [.text("안녕")])
    }

    func testParseToolUse() {
        let aside = #"{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"aside --agent claude-code hi"}}]}}"#
        XCTAssertEqual(parseStreamLine(aside), [.tool("Aside로 브라우저 작업 중…")])
        let bash = #"{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"ls"}}]}}"#
        XCTAssertEqual(parseStreamLine(bash), [.tool("명령 실행 중…")])
        let mail = #"{"type":"assistant","message":{"content":[{"type":"tool_use","name":"mcp__claude_ai_Microsoft_365__outlook_email_search","input":{}}]}}"#
        XCTAssertEqual(parseStreamLine(mail), [.tool("Outlook 확인 중…")])
        let other = #"{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Read","input":{}}]}}"#
        XCTAssertEqual(parseStreamLine(other), [.tool("Read 사용 중…")])
    }

    func testParseResultOK() {
        let line = #"{"type":"result","subtype":"success","is_error":false,"result":"끝","session_id":"abc"}"#
        XCTAssertEqual(parseStreamLine(line), [.done("끝")])
    }

    func testParseResultError() {
        let line = #"{"type":"result","subtype":"success","is_error":true,"result":"Failed to authenticate. API Error: 401\nmore","session_id":"abc"}"#
        XCTAssertEqual(parseStreamLine(line), [.failed("Failed to authenticate. API Error: 401")])
    }

    func testGarbageLine() {
        XCTAssertEqual(parseStreamLine("Warning: sign-in ends"), [])
        XCTAssertEqual(parseStreamLine(#"{"type":"rate_limit_event"}"#), [])
        XCTAssertEqual(parseStreamLine(""), [])
    }

    func testArgsLockedHasDeny() {
        let a = agentArguments(prompt: "hi", resume: nil, unlocked: false)
        XCTAssertEqual(Array(a.prefix(2)), ["-p", "hi"])
        XCTAssertTrue(a.contains("--dangerously-skip-permissions"))
        XCTAssertTrue(a.contains("--append-system-prompt"))
        let i = a.firstIndex(of: "--disallowedTools")!
        XCTAssertEqual(Array(a[(i + 1)...].prefix(Deny.tools.count)), Deny.tools)
        XCTAssertTrue(Deny.tools.contains("mcp__claude_ai_Microsoft_365__outlook_send_*"))
        XCTAssertFalse(a.contains("--resume"))
        XCTAssertEqual(a[a.firstIndex(of: "--model")! + 1], "claude-opus-5-6")
    }

    func testArgsUnlockedNoDeny() {
        XCTAssertFalse(agentArguments(prompt: "해", resume: "abc", unlocked: true).contains("--disallowedTools"))
    }

    func testArgsResume() {
        let a = agentArguments(prompt: "hi", resume: "abc", unlocked: false)
        let i = a.firstIndex(of: "--resume")!
        XCTAssertEqual(a[i + 1], "abc")
    }

    func testUnlockPhrase() {
        XCTAssertTrue(isUnlockPhrase("해!"))
        XCTAssertTrue(isUnlockPhrase(" 보내줘 "))
        XCTAssertTrue(isUnlockPhrase("진행해."))
        XCTAssertFalse(isUnlockPhrase("해외 메일 찾아줘"))
        XCTAssertFalse(isUnlockPhrase(""))
    }

    func testHotkeyOptionSpace() {
        var h = HotkeyState()
        XCTAssertEqual(h.handle(.spaceDown(option: true, others: false), at: 1).event, .down)
        XCTAssertTrue(h.handle(.spaceDown(option: true, others: false), at: 1.1).swallow)   // 반복은 삼킴
        let up = h.handle(.spaceUp, at: 1.5)
        XCTAssertEqual(up.event, .up(held: 0.5))
        XCTAssertTrue(up.swallow)
    }

    func testHotkeyOptionReleasedFirst() {
        var h = HotkeyState()
        _ = h.handle(.spaceDown(option: true, others: false), at: 0)
        XCTAssertEqual(h.handle(.optionUp, at: 0.4).event, .up(held: 0.4))
        XCTAssertEqual(h.handle(.spaceUp, at: 0.5).swallow, false)
    }

    func testPlainSpaceAndOtherCombosPassThrough() {
        var h = HotkeyState()
        XCTAssertEqual(h.handle(.spaceDown(option: false, others: false), at: 0).swallow, false)
        XCTAssertNil(h.handle(.spaceDown(option: true, others: true), at: 0).event)   // ⌘⌥Space 등
        XCTAssertNil(h.handle(.spaceUp, at: 1).event)
    }

    func testPressKind() {
        XCTAssertEqual(pressKind(held: 0.29), .tap)
        XCTAssertEqual(pressKind(held: 0.3), .hold)
    }
}

/// 실제 `claude`를 부른다. 느리고 구독을 쓰므로 `BISEO_LIVE=1`일 때만 돈다.
/// 실행: BISEO_LIVE=1 swift test --filter LiveTests
final class LiveTests: XCTestCase {
    func testRealClaudeRoundTrip() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["BISEO_LIVE"] == "1")
        let runner = AgentRunner()
        let done = expectation(description: "result")
        var events: [AgentEvent] = []
        runner.run(prompt: "다른 말 없이 OK 한 단어만 답해", resume: nil, unlocked: false) { e in
            events.append(e)
            if case .done = e { done.fulfill() }
            if case .failed = e { done.fulfill() }
        }
        wait(for: [done], timeout: 120)
        XCTAssertTrue(events.contains { if case .session = $0 { return true }; return false })
        XCTAssertEqual(events.last, .done("OK"))
    }
}
