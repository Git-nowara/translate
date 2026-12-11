import AppKit
import Foundation

@MainActor
enum UpdateClient {
    private static let releaseAPI = URL(string: "https://api.github.com/repos/Git-nowara/translate/releases/latest")!
    private static let macAssetName = "QuickTranslate-macOS.zip"

    static func checkAndInstall() {
        Task { @MainActor in
            guard let team = signingTeamIdentifier(for: Bundle.main.bundleURL),
                  !team.isEmpty, team != "not set" else {
                show("暂不可安全更新", "当前应用没有稳定的 Apple 签名身份。为避免更新后辅助功能或屏幕录制权限失效，暂不自动替换。请先使用固定的 Apple Development / Developer ID 证书构建并安装一次。")
                return
            }
            do {
                let release = try await fetchRelease()
                let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
                let latest = release.tag.replacingOccurrences(of: "v", with: "")
                guard compare(latest, isNewerThan: current) else {
                    show("已是最新版本", "当前版本：\(current)")
                    return
                }
                guard let asset = release.assets.first(where: { $0.name == macAssetName }),
                      let url = URL(string: asset.url) else {
                    show("发现新版本 \(latest)", "暂未找到 macOS 安装包。")
                    return
                }
                let alert = NSAlert()
                alert.messageText = "发现 QuickTranslate 更新"
                alert.informativeText = "当前版本：\(current)\n最新版本：\(latest)\n\n更新会替换应用程序文件，不会清理用户配置、快捷键或本地数据。为保留 macOS 辅助功能和屏幕录制权限，新版本必须使用相同的稳定签名身份。"
                alert.alertStyle = .informational
                alert.addButton(withTitle: "下载并安装")
                alert.addButton(withTitle: "稍后")
                guard alert.runModal() == .alertFirstButtonReturn else { return }
                try await downloadAndInstall(from: url)
            } catch {
                show("检查更新失败", error.localizedDescription)
            }
        }
    }

    private static func signingTeamIdentifier(for url: URL) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["-dv", "--verbose=4", url.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let output = String(data: data, encoding: .utf8) ?? ""
            return output.split(separator: "\n").first(where: { $0.hasPrefix("TeamIdentifier=") })
                .map { String($0.dropFirst("TeamIdentifier=".count)) }
        } catch {
            return nil
        }
    }

    private struct Release {
        struct Asset { let name: String; let url: String }
        let tag: String
        let assets: [Asset]
    }

    private static func fetchRelease() async throws -> Release {
        var request = URLRequest(url: releaseAPI)
        request.setValue("QuickTranslate-macOS", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw NSError(domain: "QuickTranslate.Update", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "无法读取 GitHub 最新 Release。"])
        }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let tag = json?["tag_name"] as? String ?? ""
        let assets = (json?["assets"] as? [[String: Any]] ?? []).compactMap { item -> Release.Asset? in
            guard let name = item["name"] as? String, let url = item["browser_download_url"] as? String else { return nil }
            return Release.Asset(name: name, url: url)
        }
        guard !tag.isEmpty else { throw NSError(domain: "QuickTranslate.Update", code: 2) }
        return Release(tag: tag, assets: assets)
    }

    private static func downloadAndInstall(from url: URL) async throws {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw NSError(domain: "QuickTranslate.Update", code: 3,
                          userInfo: [NSLocalizedDescriptionKey: "下载更新包失败。"])
        }
        let archive = FileManager.default.temporaryDirectory.appendingPathComponent("QuickTranslate-update-\(UUID().uuidString).zip")
        try data.write(to: archive, options: .atomic)
        let appPath = Bundle.main.bundleURL.path
        let helper = FileManager.default.temporaryDirectory.appendingPathComponent("qt-update-\(UUID().uuidString).command")
        let script = """
        #!/bin/zsh
        set -euo pipefail
        PID=\(ProcessInfo.processInfo.processIdentifier)
        ARCHIVE=\(shellQuote(archive.path))
        APP=\(shellQuote(appPath))
        WORK="$(mktemp -d)"
        trap 'rm -rf "$WORK"' EXIT
        while kill -0 "$PID" 2>/dev/null; do sleep 1; done
        ditto -x -k "$ARCHIVE" "$WORK"
        NEW_APP="$(find "$WORK" -maxdepth 3 -name 'QuickTranslate.app' -type d -print -quit)"
        [[ -n "$NEW_APP" ]] || exit 10
        OLD_TEAM="$(codesign -dv --verbose=4 "$APP" 2>&1 | sed -n 's/^TeamIdentifier=//p' | head -n 1)"
        NEW_TEAM="$(codesign -dv --verbose=4 "$NEW_APP" 2>&1 | sed -n 's/^TeamIdentifier=//p' | head -n 1)"
        [[ -n "$OLD_TEAM" && "$OLD_TEAM" != "not set" && "$OLD_TEAM" == "$NEW_TEAM" ]] || exit 11
        codesign --verify --deep --strict "$NEW_APP"
        BACKUP="$WORK/QuickTranslate.previous.app"
        ditto "$APP" "$BACKUP"
        rm -rf "$APP"
        if ! ditto "$NEW_APP" "$APP"; then
          rm -rf "$APP"
          ditto "$BACKUP" "$APP"
          exit 12
        fi
        open "$APP"
        rm -f "$ARCHIVE"
        """
        try script.write(to: helper, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helper.path)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = [helper.path]
        try process.run()
        NSApp.terminate(nil)
    }

    private static func compare(_ lhs: String, isNewerThan rhs: String) -> Bool {
        let a = lhs.split(separator: ".").compactMap { Int($0) }
        let b = rhs.split(separator: ".").compactMap { Int($0) }
        for index in 0..<max(a.count, b.count) {
            let left = index < a.count ? a[index] : 0
            let right = index < b.count ? b[index] : 0
            if left != right { return left > right }
        }
        return false
    }

    private static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func show(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}
