import AppKit
import Combine
import UserNotifications

/// Tells the user when a newer release is out.
///
/// Once a day, it asks GitHub for the latest published release of this repo
/// and compares its tag with the running version. That one request is the
/// app's only network traffic, and nothing goes with it but the app's name and
/// version as the User-Agent GitHub requires. A newer version shows as a row in
/// the panel and as one macOS notification per version; clicking either opens
/// the release page. Installing stays manual, as the README's Install section
/// describes: this app is not notarized, so it does not replace itself.
///
/// The notification permission is asked for the first time there is an update
/// to report, not at first launch. The Updates section of the panel turns the
/// check off.
///
/// An ObservableObject, which the panel's Updates rows observe with @ObservedObject.
@MainActor
final class UpdateChecker: NSObject, ObservableObject {
    static let shared = UpdateChecker()

    struct Release: Equatable {
        let version: String
        let page: URL
    }

    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case failed
        case available(Release)
    }

    @Published private(set) var status: Status = .idle

    /// The newer release, if there is one. Drives the row in the panel.
    var available: Release? {
        if case .available(let release) = status { return release }
        return nil
    }

    // The three lines to change per app.
    private static let repoSlug = "goranimperator/imperator-crt-overlay"
    private static let appName = "Imperator CRT Overlay"
    private static let userAgentName = "Imperator-CRT-Overlay"

    static let enabledKey = "checkForUpdates"
    private static let lastCheckKey = "lastUpdateCheck"
    private static let notifiedKey = "notifiedUpdateVersion"
    /// The newest release found, kept so a relaunch, or a later check that
    /// fails, does not make the update row vanish while the update is still out.
    private static let knownVersionKey = "latestKnownVersion"
    private static let knownPageKey = "latestKnownPage"
    private static let interval: TimeInterval = 24 * 60 * 60
    private static let latestURL = URL(string: "https://api.github.com/repos/\(repoSlug)/releases/latest")!

    private var timer: Timer?

    /// On by default; read through `object(forKey:)` because `bool(forKey:)`
    /// reports an unset key as false.
    var isEnabled: Bool {
        UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    func start() {
        UNUserNotificationCenter.current().delegate = self
        restoreKnownUpdate()
        // An hourly tick that only checks once a day has passed, so a Mac that
        // slept through the 24-hour mark still checks soon after it wakes, and
        // a failed check is retried within the hour.
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { _ in
            Task { @MainActor in UpdateChecker.shared.checkIfDue() }
        }
        checkIfDue()
    }

    /// Brings back an update found earlier, as long as it is still newer than
    /// the running version.
    private func restoreKnownUpdate() {
        let d = UserDefaults.standard
        guard let version = d.string(forKey: Self.knownVersionKey),
              let page = d.string(forKey: Self.knownPageKey).flatMap(URL.init(string:)),
              Self.isNewer(version, than: Self.currentVersion) else {
            d.removeObject(forKey: Self.knownVersionKey)
            d.removeObject(forKey: Self.knownPageKey)
            return
        }
        status = .available(Release(version: version, page: page))
    }

    func checkIfDue() {
        guard isEnabled else { return }
        let last = UserDefaults.standard.double(forKey: Self.lastCheckKey)
        guard Date().timeIntervalSince1970 - last >= Self.interval else { return }
        Task { await check() }
    }

    /// Checks now. Check Now calls this directly, which is an explicit request
    /// and so runs even with the daily check switched off.
    func check() async {
        guard status != .checking else { return }
        // A failed check leaves a known update showing instead of replacing it.
        let previous = status
        let onFailure: Status = available != nil ? previous : .failed
        status = .checking

        var request = URLRequest(url: Self.latestURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("\(Self.userAgentName)/\(Self.currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                status = onFailure
                return
            }
            let latest = try JSONDecoder().decode(LatestRelease.self, from: data)
            // Only a successful check counts toward the daily interval, so a
            // failure is retried on the next hourly tick.
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastCheckKey)

            let version = latest.tagName.hasPrefix("v") ? String(latest.tagName.dropFirst()) : latest.tagName
            guard Self.isNewer(version, than: Self.currentVersion) else {
                UserDefaults.standard.removeObject(forKey: Self.knownVersionKey)
                UserDefaults.standard.removeObject(forKey: Self.knownPageKey)
                status = .upToDate
                return
            }
            let release = Release(version: version, page: latest.htmlURL)
            UserDefaults.standard.set(version, forKey: Self.knownVersionKey)
            UserDefaults.standard.set(release.page.absoluteString, forKey: Self.knownPageKey)
            status = .available(release)
            await notifyOnce(release)
        } catch {
            status = onFailure
        }
    }

    /// Opens a release page, and only a GitHub page over HTTPS: the link comes
    /// from a network response, and nothing else should be opened from it.
    static func open(_ url: URL) {
        guard url.scheme == "https", url.host(percentEncoded: false) == "github.com" else { return }
        NSWorkspace.shared.open(url)
    }

    /// Numeric comparison, component by component, so 1.0.10 is newer than
    /// 1.0.9. A missing component counts as 0, and a suffix such as -rc1 is
    /// ignored.
    nonisolated static func isNewer(_ candidate: String, than current: String) -> Bool {
        // Leading digits of each component, so 1.0.6-rc1 reads as 1.0.6.
        func parts(_ v: String) -> [Int] {
            v.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
        }
        let a = parts(candidate)
        let b = parts(current)
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0
            let y = index < b.count ? b[index] : 0
            if x != y { return x > y }
        }
        return false
    }

    /// One notification per version, and the permission question only once
    /// there is something to say.
    private func notifyOnce(_ release: Release) async {
        guard UserDefaults.standard.string(forKey: Self.notifiedKey) != release.version else { return }
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return }

        let content = UNMutableNotificationContent()
        content.title = "\(Self.appName) \(release.version) is available"
        content.body = "You have \(Self.currentVersion). Click to open the release page."
        content.userInfo = ["url": release.page.absoluteString]
        let request = UNNotificationRequest(identifier: "update-\(release.version)", content: content, trigger: nil)
        try? await center.add(request)
        UserDefaults.standard.set(release.version, forKey: Self.notifiedKey)
    }
}

extension UpdateChecker: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard let string = response.notification.request.content.userInfo["url"] as? String,
              let url = URL(string: string) else { return }
        await MainActor.run { UpdateChecker.open(url) }
    }

    /// Show the banner even when the app is frontmost.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

/// The two fields of GitHub's "latest release" response the check uses.
private struct LatestRelease: Decodable {
    let tagName: String
    let htmlURL: URL

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
    }
}
