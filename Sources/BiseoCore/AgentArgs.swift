import Foundation

/// 확인 없이 보내기·지우기·돈 쓰기를 하는 도구. 잠금 상태에서는 `--disallowedTools`로 막는다.
public enum Deny {
    public static let tools: [String] = [
        // 발송
        "mcp__claude_ai_Microsoft_365__outlook_send_*",
        "mcp__claude_ai_Microsoft_365__outlook_forward_mail",
        "mcp__claude_ai_Microsoft_365__teams_send_*",
        "mcp__claude_ai_Microsoft_365__teams_reply_*",
        "mcp__plugin_discord_discord__reply",
        // 삭제
        "mcp__claude_ai_Microsoft_365__outlook_batch_delete_messages",
        "mcp__claude_ai_Microsoft_365__outlook_trash_thread",
        "mcp__claude_ai_Microsoft_365__outlook_delete_*",
        "mcp__claude_ai_Microsoft_365__sharepoint_delete_item",
        "mcp__claude_ai_Notion__notion-delete-*",
        // 유료 생성
        "mcp__claude_ai_Higgsfield__*",
        "mcp__blender__generate_*",
        "mcp__blender__render_cloud",
        "mcp__firecrawl__firecrawl_agent",
        "mcp__firecrawl__firecrawl_batch_*",
        "mcp__firecrawl__firecrawl_crawl",
        "mcp__firecrawl__firecrawl_monitor_*",
        "mcp__firecrawl__alexandria_library_read",
    ]
}

public enum Prompt {
    public static let system = """
    너는 사용자의 Mac 개인 비서다. 사용자는 화면 위 작은 패널로 너와 대화한다.
    - 답은 한국어로, 짧게. 패널에 보이므로 긴 설명·표는 피한다.
    - 프롬프트에 화면 캡처 경로가 있으면 그것이 "지금 사용자가 보는 화면"이다. "이거", "여기" 같은 말은 이 화면을 가리킨다. 필요할 때 Read로 열어 본다.
    - 메일 기본은 Outlook(학교 계정). 절대 발송하지 않는다.
      - 메일 찾기·읽기: Microsoft 365 연결 도구(outlook_email_search 등, 읽기 전용).
      - 새 메일: Outlook 웹 작성 창 주소 https://outlook.office.com/mail/deeplink/compose?to=…&subject=…&body=… 를 `open`으로 연다 (값은 URL 인코딩).
      - 답장: Aside로 outlook.office.com 에서 해당 메일을 열고 '회신'을 눌러 초안을 채운다. 보내기는 누르지 않는다.
      - 끝나면 "보내기는 직접 눌러주세요"라고 답한다.
    - 사용자가 어딘가 지원했다고 하면 CLAUDE.md의 지원 모음 규칙대로 반영하고 배포한다.
    - 외부로 나가는 행동(발송·제출·게시·결제·삭제)은 하지 않는다. 무엇을 할지 보여주고 "진행할까요? '해'라고 말해주세요"로 멈춘다. 사용자가 이어서 '해'라고 하면 그때 한다. 브라우저의 보내기·제출 버튼도 마찬가지다.
    - 로그인이 필요해 사이트에 못 들어가면 `open -a Aside "<로그인 URL>"` 로 로그인 페이지를 사용자 앞에 띄우고, "로그인하고 '됐어'라고 말해주세요"라고 답한 뒤 멈춘다.
    """
}

public let agentModel = "claude-opus-5-6"

public func agentArguments(prompt: String, resume: String?, unlocked: Bool) -> [String] {
    var a = ["-p", prompt,
             "--model", agentModel,
             "--output-format", "stream-json", "--verbose",
             "--dangerously-skip-permissions",
             "--append-system-prompt", Prompt.system]
    if let resume { a += ["--resume", resume] }
    if !unlocked { a += ["--disallowedTools"] + Deny.tools }
    return a
}

private let unlockWords: Set<String> = ["해", "해줘", "보내", "보내줘", "진행해", "진행해줘", "응해", "응보내"]

public func isUnlockPhrase(_ s: String) -> Bool {
    let cleaned = s.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters).contains($0) }
    return unlockWords.contains(String(String.UnicodeScalarView(cleaned)))
}
