import UIKit
import WebKit

// MARK: - CPULON Wave 2
//
// Settings (Lite Mode, ad/tracker blocking, themes, custom search
// shortcuts, active tab group) plus the content-rule lists that power
// Lite Mode and the ad/tracker blocker. All persisted in UserDefaults.

// MARK: - Themes

enum CPULONTheme: String, CaseIterable {
    case system
    case light
    case dark
    case midnight

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        case .midnight: return "Midnight"
        }
    }

    var userInterfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        case .midnight: return .dark
        }
    }
}

// MARK: - Custom search shortcuts

struct CPULONSearchShortcut: Codable, Equatable {
    var prefix: String
    var name: String
    var urlTemplate: String

    /// Builds the search URL for a query, or nil when the template has no {q}.
    func url(for query: String) -> URL? {
        guard urlTemplate.contains("{q}") else { return nil }
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        return URL(string: urlTemplate.replacingOccurrences(of: "{q}", with: encoded))
    }

    static let defaults: [CPULONSearchShortcut] = [
        CPULONSearchShortcut(prefix: "g", name: "Google", urlTemplate: "https://www.google.com/search?q={q}"),
        CPULONSearchShortcut(prefix: "d", name: "DuckDuckGo", urlTemplate: "https://duckduckgo.com/?q={q}"),
        CPULONSearchShortcut(prefix: "y", name: "YouTube", urlTemplate: "https://www.youtube.com/results?search_query={q}"),
        CPULONSearchShortcut(prefix: "w", name: "Wikipedia", urlTemplate: "https://en.wikipedia.org/wiki/Special:Search?search={q}"),
        CPULONSearchShortcut(prefix: "gh", name: "GitHub", urlTemplate: "https://github.com/search?q={q}"),
    ]
}

// MARK: - Settings store

final class CPULONSettings {
    static let shared = CPULONSettings()

    private let defaults = UserDefaults.standard
    private let liteKey = "cpulon.liteMode.v1"
    private let adBlockKey = "cpulon.adBlock.v1"
    private let themeKey = "cpulon.theme.v1"
    private let shortcutsKey = "cpulon.shortcuts.v1"
    private let activeGroupKey = "cpulon.activeGroup.v1"

    /// Lite Mode: blocks images, video/audio and web fonts, and stops media
    /// autoplay — for slow data. Off by default.
    var liteMode: Bool {
        get { defaults.bool(forKey: liteKey) }
        set { defaults.set(newValue, forKey: liteKey) }
    }

    /// Ad / tracker blocker. On by default.
    var adBlockEnabled: Bool {
        get {
            if defaults.object(forKey: adBlockKey) == nil { return true }
            return defaults.bool(forKey: adBlockKey)
        }
        set { defaults.set(newValue, forKey: adBlockKey) }
    }

    var theme: CPULONTheme {
        get {
            if let raw = defaults.string(forKey: themeKey),
               let value = CPULONTheme(rawValue: raw) {
                return value
            }
            return .system
        }
        set { defaults.set(newValue.rawValue, forKey: themeKey) }
    }

    var searchShortcuts: [CPULONSearchShortcut] {
        get {
            guard let data = defaults.data(forKey: shortcutsKey),
                  let value = try? JSONDecoder().decode([CPULONSearchShortcut].self, from: data) else {
                return CPULONSearchShortcut.defaults
            }
            return value
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: shortcutsKey)
            }
        }
    }

    /// The tab-group filter. nil means "All" (no filter).
    var activeGroupID: String? {
        get { defaults.string(forKey: activeGroupKey) }
        set {
            if let value = newValue {
                defaults.set(value, forKey: activeGroupKey)
            } else {
                defaults.removeObject(forKey: activeGroupKey)
            }
        }
    }
}

// MARK: - Content rule lists (Lite Mode + ad/tracker blocker)
//
// Both lists are compiled once at launch. A tab's configuration gets the
// enabled lists when the tab is created, and toggling a feature calls
// refreshAll() so live tabs pick the change up on their next load — no
// tab has to be recreated, so back/forward history is kept.

final class CPULONContentRules {
    static let liteIdentifier = "cpulon-lite-v1"
    static let adBlockIdentifier = "cpulon-adblock-v1"

    private static var liteList: WKContentRuleList?
    private static var adBlockList: WKContentRuleList?
    private static var controllers = NSHashTable<WKUserContentController>.weakObjects()
    private static var didStartCompile = false

    /// Starts compiling both rule lists (once). Safe to call repeatedly.
    static func prepare() {
        guard !didStartCompile else { return }
        didStartCompile = true
        compileLite()
        compileAdBlock()
    }

    /// Adds the currently enabled lists to a tab's controller, and remembers
    /// the controller so later toggles can update it.
    static func apply(to controller: WKUserContentController) {
        controllers.add(controller)
        addEnabledLists(to: controller)
    }

    /// Re-applies the enabled lists to every live tab. Call after a toggle.
    static func refreshAll() {
        for controller in controllers.allObjects {
            controller.removeAllContentRuleLists()
            addEnabledLists(to: controller)
        }
    }

    private static func addEnabledLists(to controller: WKUserContentController) {
        if let lite = liteList, CPULONSettings.shared.liteMode {
            controller.add(lite)
        }
        if let ad = adBlockList, CPULONSettings.shared.adBlockEnabled {
            controller.add(ad)
        }
    }

    private static func compileLite() {
        // Lite Mode: block images, video/audio and web fonts outright.
        let json = """
        [{"trigger":{"url-filter":".*","resource-type":["image","media","font"]},"action":{"type":"block"}}]
        """
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: liteIdentifier, encodedContentRuleList: json
        ) { list, _ in
            guard let list = list else { return }
            DispatchQueue.main.async {
                liteList = list
                refreshAll()
            }
        }
    }

    private static func compileAdBlock() {
        // Well-known ad and tracker domains. Any request to one of them —
        // any resource type — is blocked.
        let domains = [
            "doubleclick.net", "googlesyndication.com", "google-analytics.com",
            "googletagmanager.com", "googleadservices.com", "adsense.com",
            "adservice.google.com", "facebook.net", "connect.facebook.net",
            "analytics.twitter.com", "ads.twitter.com", "amazon-adsystem.com",
            "ads.yahoo.com", "scorecardresearch.com", "quantserve.com",
            "outbrain.com", "taboola.com", "criteo.com", "adsrvr.org",
            "moatads.com", "hotjar.com", "mixpanel.com", "segment.io",
            "amplitude.com", "newrelic.com", "fullstory.com",
        ]
        var rules: [[String: Any]] = []
        for domain in domains {
            let escaped = domain.replacingOccurrences(of: ".", with: "\\.")
            rules.append([
                "trigger": ["url-filter": ".*\(escaped)/.*"],
                "action": ["type": "block"],
            ])
        }
        guard let data = try? JSONSerialization.data(withJSONObject: rules, options: []),
              let json = String(data: data, encoding: .utf8) else { return }
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: adBlockIdentifier, encodedContentRuleList: json
        ) { list, _ in
            guard let list = list else { return }
            DispatchQueue.main.async {
                adBlockList = list
                refreshAll()
            }
        }
    }
}
