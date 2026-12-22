# 개인 비서 (Mac) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** ⌥Space 누르고 말하면 화면 위 노치에서 패널이 내려오고, `claude -p`가 화면 캡처와 말을 받아 일을 처리하는 Mac 메뉴 막대 앱.

**Architecture:** Swift Package 하나. 순수 로직(`BiseoCore`: stream-json 파싱, claude 인자 조립, 누름 판정, 잠금 해제 판정)은 테스트되는 라이브러리, 화면·소리·창(`Biseo`)은 실행 파일. `build.sh`가 `.app` 번들로 묶고 Apple Development 인증서로 서명.

**Tech Stack:** Swift 6.4, AppKit + SwiftUI, ScreenCaptureKit, Speech(`SFSpeechRecognizer` ko-KR), AVFoundation, XCTest. 외부 의존성 없음.

**Spec:** `docs/specs/2026-12-22-personal-assistant-design.md`

## Global Constraints

- macOS 27 / arm64. 외부 패키지 추가 금지.
- `claude` 경로: `~/.local/bin/claude`. 작업 폴더 `~/Desktop`.
- 토큰: `~/.biseo/token` 있으면 `CLAUDE_CODE_OAUTH_TOKEN` 환경변수로 전달. 없으면 그냥 실행.
- 단축키 ⌥ Option + Space. 짧게/길게 기준 0.3초.
- 패널: 화면 맨 위 가운데, 폭 화면의 40%, 최대 높이 화면의 60%, 검정 바탕 흰 글씨.
- 메일 발송·제출·게시·결제·삭제는 하지 않음. 잠금 목록은 `Deny.tools` 한 곳.
- 사용자 글(패널 문구)은 한국어, 쉬운 말.

## Review Focus

1. stream-json에 JSON 아닌 줄·모르는 type 섞임 → 무시하고 계속 (Task 1 테스트).
2. 아주 짧게 눌렀다 뗐는데 음성 인식 결과 빈 문자열 → 타이핑 모드 (Task 1 `PressKind` + Task 3 흐름).
3. "해" 다음 요청에서 잠금이 다시 걸리는지 → `AgentArgs` 테스트 (Task 1).
4. 다른 키 조합(⌥Space⌘ 등) 누름 → 반응 안 함 (Task 1 `HotkeyState` 테스트).
5. `claude` 실패(401 등) → 패널에 오류 첫 줄 (Task 1 파서가 `is_error` 결과를 에러로).

---

### Task 1: BiseoCore 로직 + 테스트

**Files:**
- Create: `Package.swift`
- Create: `Sources/BiseoCore/Stream.swift` — stream-json 한 줄 → `AgentEvent`
- Create: `Sources/BiseoCore/AgentArgs.swift` — claude 인자, 잠금 목록, 시스템 지시, 잠금 해제 판정
- Create: `Sources/BiseoCore/Hotkey.swift` — ⌥Space 상태 판정
- Test: `Tests/BiseoCoreTests/CoreTests.swift`

**Interfaces (Produces):**
- `enum AgentEvent: Equatable { case session(String), text(String), tool(String), done(String), failed(String) }`
- `func parseStreamLine(_ line: String) -> [AgentEvent]`
  - `system/init` → `.session(id)`
  - `assistant` 메시지 content: `text` → `.text`, `tool_use` → `.tool(사람이 읽는 한 줄)` (예: `mcp__aside…` → "Aside로 브라우저 작업 중…", `Bash` → "명령 실행 중…", 그 외 "<이름> 사용 중…")
  - `result`: `is_error == false` → `.done(result)`, true → `.failed(result 첫 줄)`
  - JSON 아님/모르는 type → `[]`
- `enum Deny { static let tools: [String] }`
- `func agentArguments(prompt: String, resume: String?, unlocked: Bool) -> [String]` — 항상 `-p prompt --output-format stream-json --verbose --dangerously-skip-permissions --append-system-prompt Prompt.system`; `resume` 있으면 `--resume id`; `unlocked == false`면 `--disallowedTools` + `Deny.tools`.
- `func isUnlockPhrase(_ s: String) -> Bool` — 공백·문장부호 뺀 뒤 "해", "해줘", "보내", "보내줘", "진행해", "진행해줘", "응해" 와 같으면 true.
- `enum Prompt { static let system: String }` — 스펙 5.3 요지 그대로.
- `struct HotkeyState { mutating func update(option: Bool, control: Bool, others: Bool, at t: TimeInterval) -> HotkeyEvent? }`, `enum HotkeyEvent: Equatable { case down, up(held: TimeInterval) }` — ⌥Space만 눌림(다른 수식키 없음) 되면 `.down`, 그 상태에서 하나라도 떼면 `.up(held:)`.
- `func pressKind(held: TimeInterval) -> PressKind`, `enum PressKind { case tap, hold }` — 0.3초 미만 tap.

- [ ] Step 1: 테스트 작성 — `testParseInit`, `testParseText`, `testParseToolUse`, `testParseResultOK`, `testParseResultError`, `testGarbageLine` (→ `[]`), `testArgsLockedHasDeny`, `testArgsUnlockedNoDeny`, `testArgsResume`, `testUnlockPhrase` ("해!", " 보내줘 " true / "해외 메일" false), `testHotkeyDownUp`, `testHotkeyIgnoresCommand`, `testPressKind` (0.29→tap, 0.3→hold).
- [ ] Step 2: `swift test` → 컴파일 실패 확인.
- [ ] Step 3: 구현.
- [ ] Step 4: `swift test` → 전부 PASS.

### Task 2: 시스템 연결부 (캡처·음성·claude 실행)

**Files:**
- Create: `Sources/Biseo/Capture.swift` — `func captureScreen(under point: NSPoint, excluding: [CGWindowID]) async throws -> URL` (ScreenCaptureKit `SCScreenshotManager.captureImage`, PNG를 `NSTemporaryDirectory()/biseo-<uuid>.png`에 저장, 긴 변 최대 1600px)
- Create: `Sources/Biseo/Speech.swift` — `final class Listener { var onLevel: (Float)->Void; var onText: (String)->Void; func start() throws; func stop() -> String }` (ko-KR, `requiresOnDeviceRecognition` 가능하면 true, 부분 결과 표시)
- Create: `Sources/Biseo/Agent.swift` — `final class AgentRunner { func run(prompt: String, resume: String?, unlocked: Bool, onEvent: @escaping (AgentEvent)->Void); func stop() }` (Process, cwd `~/Desktop`, 토큰 env, PATH에 `~/.local/bin:/opt/homebrew/bin:/usr/local/bin` 추가, stdout 줄 단위로 `parseStreamLine`, 종료 코드≠0이고 `.done/.failed` 없었으면 stderr 첫 줄로 `.failed`)

- [ ] Step 1: 구현.
- [ ] Step 2: `swift build` 통과.

### Task 3: 패널 UI + 앱 흐름

**Files:**
- Create: `Sources/Biseo/Panel.swift` — `NSPanel`(borderless, nonactivating, `.statusBar` 레벨, 모든 Space) + SwiftUI `PanelView`. 노치 모양(위 모서리 바깥으로 벌어짐, 아래 큰 라운드), 상태별 화면: 듣는 중(파형 막대 5개, 소리 크기 반응), 입력칸, 질문 말풍선, 진행 한 줄, 답(markdown, 스크롤), 오류. 스프링 애니메이션으로 높이 변화. 정지 버튼.
- Create: `Sources/Biseo/Assistant.swift` — `@MainActor final class Assistant: ObservableObject`: 상태(`idle/listening/typing/working/answered`), 질문, 진행, 답, 오류, `sessionID`, 다음 실행 `unlocked`. 흐름은 스펙 5.1 그대로 (Esc는 숨기기만; 일 끝나면 다시 표시; 일하는 중 새 요청은 stop 후 resume).
- Create: `Sources/Biseo/App.swift` — `@main`. 메뉴 막대 아이콘(대기 `sparkle`, 일하는 중 `ellipsis.circle`), 메뉴: 열기, 로그인 시 자동 실행(`SMAppService.mainApp`), 종료. 전역 `flagsChanged` 모니터 + 로컬 모니터 → `HotkeyState`. Esc는 패널 로컬 키 처리. 권한 없을 때 안내 문구 + 시스템 설정 열기.
- Create: `Resources/Info.plist` (LSUIElement, 마이크·음성인식 설명, 번들 ID `com.dudukim.biseo`, 이름 "비서")
- Create: `build.sh` — `swift build -c release` → `build/비서.app` 조립 → `codesign --force --sign <첫 Apple Development 인증서 해시>`

- [ ] Step 1: 구현.
- [ ] Step 2: `./build.sh` 성공, `codesign -v build/비서.app` 통과.
- [ ] Step 3: 실행 → 메뉴 막대 아이콘, 메뉴 "열기"로 패널 열기 → 타이핑 "안녕" → 답 표시 확인 (스크린샷).
- [ ] Step 4: 권한(마이크·화면 기록·손쉬운 사용) 켠 뒤 ⌥Space 길게 눌러 말하기 확인 — 사용자 손 필요.
