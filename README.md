# notch-biseo

맥북 노치를 누르거나 ⌥ Space를 누른 채 말하면, 노치에서 검은 패널이 내려와 지금 화면을 보고 일을 처리하는 Mac 개인 비서.

*A notch-style personal assistant for macOS. Click the notch or hold ⌥ Space, and Claude Code answers while looking at your screen.*

<p align="center">
  <img src="docs/images/panel.png" alt="노치에서 내려온 비서 패널" width="605">
</p>

## 실제로 쓰는 모습

공모전 공고를 보다가 노치를 눌러 "이 화면 요약해줘"라고 물었다. 비서는 포스터 속 작은 글씨까지 읽어 주최, 자격, 상금, 접수 방법을 정리했다. 마감 시각이 이미 지났다는 점도 짚었다.

<p align="center">
  <img src="docs/images/demo-summary.png" alt="공모전 공고 화면 위에 비서가 요약을 보여주는 모습">
</p>

이어서 "주최 측에 내년에도 이 공모전 하는지 물어보는 메일 초안 써줘"라고 했다. 비서는 포스터에서 문의 메일 주소를 찾아 받는 사람, 제목, 본문을 채운 Outlook 작성 창을 연다. 보내기는 사람이 누른다.

<p align="center">
  <img src="docs/images/demo-mail.png" alt="비서가 쓴 문의 메일 초안">
</p>

<sub>두 장 모두 실제 화면이다. 사진 속 이름과 학교는 가렸다. 이때 브라우저에 Outlook 로그인이 안 돼 있어서 뒤의 작성 창은 열리지 않았다.</sub>

## 왜 만들었나

Instagram 릴스에서 VoiceOS 홍보 영상을 봤다. 단축키를 누르고 말하면 화면 위에서 패널이 내려와 일을 대신 해 준다. 같은 경험을 내 도구에 붙여서 쓰고 싶었다.

- 두뇌는 Claude Code CLI(`claude -p`)다. 내가 쓰는 CLAUDE.md 규칙, 연결해 둔 MCP 도구, 브라우저 자동화가 비서에서도 그대로 돈다.
- 한국어로 말하고 한국어로 답을 받는다.
- 별도 API 키 없이 Claude 구독으로 돈다. 주간 사용 횟수 제한이 없다.

## 할 수 있는 일

- **화면 보고 답하기**: 패널을 열 때 마우스가 있는 화면을 찍어서 질문과 같이 보낸다. "이거", "여기"가 지금 화면을 가리킨다.
- **메일 초안 쓰기**: Outlook 웹 작성 창을 채워서 연다. 보내기는 사람이 누른다.
- **브라우저 작업**: 사이트를 열고 누르고 입력한다. 로그인이 필요하면 로그인 화면을 띄우고 "됐어"를 기다린다.
- **이어 묻기**: 패널이 열려 있는 동안은 같은 대화로 이어진다.

## 쓰는 법

| 동작 | 결과 |
|---|---|
| 노치 클릭 | 패널이 열리고 바로 타이핑할 수 있다. 다시 누르면 닫힌다 |
| ⌥ Space 누른 채 말하기 | 떼는 순간 말한 내용과 화면을 보낸다 |
| ⌥ Space 짧게 누르기 | 타이핑 입력칸이 열린다 |
| Enter | 보내기 |
| Esc, 패널 바깥 클릭 | 닫기. 일하는 중이면 숨기기만 하고, 끝나면 패널이 다시 내려온다 |
| 정지 버튼 | 하던 일을 멈춘다 |

일하는 동안 패널에 "Aside로 브라우저 작업 중…"처럼 지금 하는 일이 한 줄로 보인다. 메뉴 막대 아이콘도 바뀐다.

## 설치

필요한 것:

- macOS 14 이상 (macOS 27, Apple Silicon에서 만들고 썼다)
- Xcode
- [Claude Code](https://code.claude.com/docs/en/overview) CLI가 `~/.local/bin/claude`에 있어야 한다
- Apple Development 서명 인증서. Xcode → Settings → Accounts에서 Apple ID로 만든다. 같은 인증서로 서명해야 다시 빌드해도 macOS 권한이 풀리지 않는다.

```sh
git clone https://github.com/hidudu0/notch-biseo.git
cd notch-biseo
swift test                    # 로직 테스트
./build.sh                    # ~/Applications/비서.app 으로 빌드하고 서명
open ~/Applications/비서.app
```

처음 실행하면 권한을 켜 달라는 창이 뜬다.

| 권한 | 쓰는 곳 |
|---|---|
| 손쉬운 사용 | 다른 앱이 앞에 있어도 ⌥ Space를 감지 |
| 화면 기록 | 화면 캡처 |
| 마이크, 음성 인식 | 말하기 (기기 안에서 인식할 수 있으면 기기 안에서 한다) |
| 전체 디스크 접근 (선택) | 비서가 폴더를 열 때마다 뜨는 허용 창을 없앤다 |

### Claude 로그인 유지

비서는 `claude`를 백그라운드로 실행한다. 대화형 로그인이 만료되면 비서도 멈추므로 장기 토큰을 만들어 둔다.

```sh
claude setup-token            # 브라우저 로그인 후 토큰이 출력된다. 토큰을 복사한다
mkdir -p ~/.biseo && chmod 700 ~/.biseo
pbpaste > ~/.biseo/token && chmod 600 ~/.biseo/token
```

`~/.biseo/token`이 없으면 기존 `claude` 로그인으로 돈다.

## 안전장치

> [!WARNING]
> 비서는 `claude -p --dangerously-skip-permissions`로 돈다. 패널에서 허용 버튼을 누를 수 없어서다. Claude가 확인 없이 이 Mac에서 명령을 실행할 수 있다는 뜻이다.

그래서 아래처럼 막는다.

- **도구 잠금**: 메일·메시지 발송, 삭제, 돈이 드는 생성 도구는 `--disallowedTools`로 막고 실행한다. 목록은 `Sources/BiseoCore/AgentArgs.swift`의 `Deny.tools` 한 곳에 있다.
- **"해"로 한 번만 풀기**: 비서가 할 일을 보여주고 멈추면, 이어서 "해"(또는 "보내", "진행해")라고 말할 때 그 한 번만 잠금 없이 실행한다. 다음 요청은 다시 잠긴다.
- **시스템 지시**: 발송·제출·게시·결제·삭제는 하지 말고 먼저 물어보라고 지시한다. 브라우저에서 보내기 버튼을 누르는 일은 도구 잠금으로 못 막아서 이 지시에 기댄다.

화면 캡처는 질문과 같이 Anthropic으로 간다. 보이면 안 되는 창은 닫고 물어본다. 캡처 파일은 대화가 끝나면 지운다.

## 구조

Swift Package 하나에 외부 의존성은 없다. 테스트할 로직은 `BiseoCore`, 화면·소리·창은 `Biseo`에 둔다.

| 파일 | 하는 일 |
|---|---|
| `Sources/BiseoCore/AgentArgs.swift` | claude 실행 인자, 시스템 지시, 잠금 목록, "해" 판정 |
| `Sources/BiseoCore/AgentRunner.swift` | claude 프로세스 실행, 출력을 줄 단위로 읽기 |
| `Sources/BiseoCore/Stream.swift` | stream-json 한 줄을 세션·글·도구·끝·실패 사건으로 바꾸기 |
| `Sources/BiseoCore/Hotkey.swift` | ⌥ Space 누름·뗌 판정 |
| `Sources/Biseo/App.swift` | 메뉴 막대, 노치 클릭, 단축키 이벤트 탭, 포커스 |
| `Sources/Biseo/Assistant.swift` | 패널 상태와 흐름 |
| `Sources/Biseo/Panel.swift` | 노치 모양 패널(SwiftUI), 노치 위 클릭 영역 |
| `Sources/Biseo/Capture.swift` | 화면 캡처(ScreenCaptureKit) |
| `Sources/Biseo/Speech.swift` | 한국어 음성 인식(SFSpeechRecognizer) |

설계와 구현 계획은 [`docs/specs`](docs/specs/2026-12-22-personal-assistant-design.md), [`docs/plans`](docs/plans/2026-12-22-personal-assistant.md)에 있다.

실제 claude까지 부르는 테스트는 기본으로 건너뛴다. 돌리려면:

```sh
BISEO_LIVE=1 swift test --filter LiveTests
```

## 내 환경에 맞춘 부분

다른 Mac에서 쓰려면 아래를 고친다.

- `Sources/BiseoCore/AgentArgs.swift`: 시스템 지시(Outlook 기본, 지원 모음 규칙), 잠금 목록의 MCP 도구 이름, 모델 `claude-opus-5-6`
- `Sources/BiseoCore/AgentRunner.swift`: 작업 폴더 `~/Desktop`, claude 경로
- `Resources/Info.plist`: 번들 ID
- 브라우저 작업과 Outlook 답장은 Aside 브라우저(`aside` CLI)를 쓴다고 가정한다

## 라이선스

[MIT](LICENSE)
