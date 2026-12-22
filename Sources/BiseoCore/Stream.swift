import Foundation

/// `claude -p --output-format stream-json` 한 줄에서 패널이 쓸 사건만 뽑는다.
public enum AgentEvent: Equatable, Sendable {
    case session(String)
    case text(String)
    case tool(String)   // 사람이 읽는 진행 한 줄
    case done(String)
    case failed(String)
}

public func parseStreamLine(_ line: String) -> [AgentEvent] {
    guard let data = line.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let type = obj["type"] as? String else { return [] }

    switch type {
    case "system":
        if obj["subtype"] as? String == "init", let id = obj["session_id"] as? String { return [.session(id)] }
        return []
    case "assistant":
        let content = (obj["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
        return content.compactMap { block in
            switch block["type"] as? String {
            case "text":
                guard let t = block["text"] as? String, !t.isEmpty else { return nil }
                return .text(t)
            case "tool_use":
                return .tool(toolLabel(name: block["name"] as? String ?? "", input: block["input"] as? [String: Any] ?? [:]))
            default:
                return nil
            }
        }
    case "result":
        let text = obj["result"] as? String ?? ""
        if obj["is_error"] as? Bool == true {
            return [.failed(text.split(separator: "\n").first.map(String.init) ?? "알 수 없는 오류")]
        }
        return [.done(text)]
    default:
        return []
    }
}

func toolLabel(name: String, input: [String: Any]) -> String {
    if name == "Bash" {
        let cmd = input["command"] as? String ?? ""
        return cmd.contains("aside") ? "Aside로 브라우저 작업 중…" : "명령 실행 중…"
    }
    if name.contains("Microsoft_365__outlook") { return "Outlook 확인 중…" }
    if name.contains("Notion") { return "노션 확인 중…" }
    if name.hasPrefix("mcp__") { return "\(name.components(separatedBy: "__").last ?? name) 사용 중…" }
    return "\(name) 사용 중…"
}
