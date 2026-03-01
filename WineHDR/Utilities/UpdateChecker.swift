import AppKit

enum UpdateChecker {

    private static let releasesURL = "https://api.github.com/repos/cashcon57/WineHDR/releases/latest"

    /// Check GitHub for a newer release. Non-blocking — runs on a background queue.
    static func checkOnLaunch() {
        DispatchQueue.global(qos: .utility).async {
            check()
        }
    }

    private static func check() {
        guard let url = URL(string: releasesURL) else { return }

        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 10

        let (data, response, error) = URLSession.shared.synchronousDataTask(with: request)

        guard error == nil,
              let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200,
              let data = data else { return }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tagName = json["tag_name"] as? String,
              let htmlURL = json["html_url"] as? String else { return }

        let remoteVersion = tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        let localVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"

        guard compareVersions(remoteVersion, isNewerThan: localVersion) else { return }

        let body = json["body"] as? String ?? ""

        // Find DMG download URL from assets if available
        var dmgURL: String?
        if let assets = json["assets"] as? [[String: Any]] {
            dmgURL = assets.first(where: {
                ($0["name"] as? String)?.hasSuffix(".dmg") == true
            })?["browser_download_url"] as? String
        }

        DispatchQueue.main.async {
            showUpdateAlert(
                version: remoteVersion,
                notes: body,
                downloadURL: dmgURL ?? htmlURL
            )
        }
    }

    private static func compareVersions(_ remote: String, isNewerThan local: String) -> Bool {
        let r = remote.split(separator: ".").compactMap { Int($0) }
        let l = local.split(separator: ".").compactMap { Int($0) }
        let count = max(r.count, l.count)
        for i in 0..<count {
            let rv = i < r.count ? r[i] : 0
            let lv = i < l.count ? l[i] : 0
            if rv > lv { return true }
            if rv < lv { return false }
        }
        return false
    }

    private static func showUpdateAlert(version: String, notes: String, downloadURL: String) {
        let alert = NSAlert()
        alert.messageText = "WineHDR v\(version) Available"
        alert.informativeText = notes.isEmpty
            ? "A new version of WineHDR is available."
            : String(notes.prefix(500))
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Download")
        alert.addButton(withTitle: "Later")

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            if let url = URL(string: downloadURL) {
                NSWorkspace.shared.open(url)
            }
        }
    }
}

// MARK: - Synchronous URLSession helper (background thread only)
private extension URLSession {
    func synchronousDataTask(with request: URLRequest) -> (Data?, URLResponse?, Error?) {
        var data: Data?
        var response: URLResponse?
        var error: Error?
        let semaphore = DispatchSemaphore(value: 0)
        let task = self.dataTask(with: request) { d, r, e in
            data = d; response = r; error = e
            semaphore.signal()
        }
        task.resume()
        semaphore.wait()
        return (data, response, error)
    }
}
