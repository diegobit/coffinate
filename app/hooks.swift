// Runs as the user, never with elevated privileges.
import Foundation

typealias Object = [String: Any]
enum Problem: Error { case malformed, changed, arguments }
let fm = FileManager.default
let args = CommandLine.arguments
let env = ProcessInfo.processInfo.environment

func config(_ agent: String, _ mode: String) throws -> String {
    let claude = agent == "claude"
    let home = fm.homeDirectoryForCurrentUser
    let base = env[claude ? "CLAUDE_CONFIG_DIR" : "CODEX_HOME"].map { URL(fileURLWithPath: $0) }
        ?? home.appendingPathComponent(claude ? ".claude" : ".codex")
    let dir = env["COFFINATE_DRY_RUN"] == "1"
        ? URL(fileURLWithPath: env["COFFINATE_HOME"]!).appendingPathComponent(agent) : base
    let file = dir.appendingPathComponent(claude ? "settings.json" : "hooks.json")
    let url = file.resolvingSymlinksInPath()
    let exists = fm.fileExists(atPath: url.path)
    if !exists && (try? fm.destinationOfSymbolicLink(atPath: file.path)) != nil { throw Problem.malformed }
    let old = exists ? try Data(contentsOf: url) : Data("{}".utf8)
    guard var root = try JSONSerialization.jsonObject(with: old) as? Object,
          var hooks = (root["hooks"] ?? Object()) as? Object else { throw Problem.malformed }
    let binary = URL(fileURLWithPath: args[0]).deletingLastPathComponent().appendingPathComponent("coffinate").path
    let quoted = "'" + binary.replacingOccurrences(of: "'", with: "'\\''") + "'"
    let command = "[ -x \(quoted) ] && \(quoted) hook \(agent) || true # coffinate:v3"
    let events = ["UserPromptSubmit","PreToolUse","PostToolUse","PermissionRequest","Stop","SessionEnd","Interrupt"]
        + (claude ? ["PostToolUseFailure","StopFailure","Elicitation","ElicitationResult"] : ["PreModelRequest"])
    var found = false
    var complete = true
    for event in events {
        guard let groups = (hooks[event] ?? []) as? [Object] else { throw Problem.malformed }
        var matched = false
        var clean = [Object]()
        for var group in groups {
            guard let entries = group["hooks"] as? [Object] else { throw Problem.malformed }
            let kept = entries.filter { entry in
                guard entry["type"] as? String == "command", let cmd = entry["command"] as? String,
                      cmd.hasPrefix("[ -x "), cmd.contains("/Contents/MacOS/coffinate"),
                      cmd.hasSuffix(" hook \(agent) || true # coffinate:v3") || cmd.hasSuffix(" hook \(agent) || true")
                else { return true }
                found = true
                if cmd == command { matched = true }
                return false
            }
            if kept.count == entries.count { clean.append(group) }
            else if !kept.isEmpty { group["hooks"] = kept; clean.append(group) }
        }
        complete = complete && matched
        if mode == "connect" { clean.append(["hooks": [["type":"command","command":command,"timeout":3]]]) }
        if clean.isEmpty { hooks.removeValue(forKey: event) } else { hooks[event] = clean }
    }
    if mode == "status" { return complete ? "connected" : (found ? "partial" : "off") }
    if mode == "disconnect" && !found { return "off" }
    if hooks.isEmpty { root.removeValue(forKey: "hooks") } else { root["hooks"] = hooks }
    var data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])
    data.append(10)
    if data != old {
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions:0o700])
        let tmp = url.deletingLastPathComponent().appendingPathComponent(".coffinate-" + UUID().uuidString)
        defer { try? fm.removeItem(at: tmp) }
        let perms = exists ? (try fm.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int ?? 0o600) : 0o600
        guard fm.createFile(atPath: tmp.path, contents: data, attributes: [.posixPermissions:perms]),
              exists ? (try Data(contentsOf: url)) == old : !fm.fileExists(atPath: url.path),
              rename(tmp.path, url.path) == 0 else { throw Problem.changed }
    }
    return mode == "connect" ? "connected" : "off"
}

do {
    guard args.count == 3, ["claude","codex"].contains(args[1]),
          ["connect","disconnect","status"].contains(args[2]) else { throw Problem.arguments }
    print(try config(args[1], args[2]))
} catch { print("error"); exit(1) }
