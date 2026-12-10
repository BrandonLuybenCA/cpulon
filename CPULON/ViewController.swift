import UIKit
import WebKit

// MARK: - CPULON Wave 2
//
// Wave 1: address bar (URLs or search), tabs, back / forward / reload /
// home, bookmarks, history, start page.
// Wave 2: Lite Mode, tab groups, split screen, notes on pages, themes,
// sessions, custom search shortcuts, picture-in-picture, ad/tracker
// blocker, full-page screenshot.
//
// Layout rule learned from the v0.2.0 launch crash: never activate a
// constraint between two views before both share a hierarchy. In
// viewDidLoad the order is groups row, tab strip, address bar, bottom
// bar, then container — the container pins to bottomBar.topAnchor, so
// the bottom bar must exist first.

// MARK: - Persistence (bookmarks + history, stored in UserDefaults)

struct CPULONBookmark: Codable, Equatable {
    var title: String
    var url: String
}

struct CPULONHistoryEntry: Codable, Equatable {
    var title: String
    var url: String
    var date: Date
}

final class CPULONStore {
    static let shared = CPULONStore()

    private let defaults = UserDefaults.standard
    private let bookmarksKey = "cpulon.bookmarks.v1"
    private let historyKey = "cpulon.history.v1"
    private let maxHistory = 200

    var bookmarks: [CPULONBookmark] {
        get { load(key: bookmarksKey) }
        set { save(value: newValue, key: bookmarksKey) }
    }

    var history: [CPULONHistoryEntry] {
        get { load(key: historyKey) }
        set { save(value: newValue, key: historyKey) }
    }

    func isBookmarked(url: String) -> Bool {
        bookmarks.contains { $0.url == url }
    }

    /// Toggles the bookmark. Returns true when the page is now bookmarked.
    @discardableResult
    func toggleBookmark(title: String, url: String) -> Bool {
        var current = bookmarks
        if let index = current.firstIndex(where: { $0.url == url }) {
            current.remove(at: index)
            bookmarks = current
            return false
        }
        current.insert(CPULONBookmark(title: title, url: url), at: 0)
        bookmarks = current
        return true
    }

    func removeBookmark(url: String) {
        bookmarks = bookmarks.filter { $0.url != url }
    }

    func addHistory(title: String, url: String) {
        guard !url.isEmpty else { return }
        var current = history
        // Don't record the same page twice in a row (reloads).
        if current.first?.url == url { return }
        current.insert(CPULONHistoryEntry(title: title, url: url, date: Date()), at: 0)
        if current.count > maxHistory {
            current = Array(current.prefix(maxHistory))
        }
        history = current
    }

    func clearHistory() {
        history = []
    }

    private func load<T: Decodable>(key: String) -> [T] {
        guard let data = defaults.data(forKey: key),
              let value = try? JSONDecoder().decode([T].self, from: data) else { return [] }
        return value
    }

    private func save<T: Encodable>(value: [T], key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }
}

// MARK: - Start page

enum CPULONStartPage {
    static let quickLinks: [(title: String, url: String)] = [
        ("DuckDuckGo", "https://duckduckgo.com"),
        ("Google", "https://www.google.com"),
        ("YouTube", "https://www.youtube.com"),
        ("Wikipedia", "https://www.wikipedia.org"),
        ("GitHub", "https://github.com"),
        ("Reddit", "https://www.reddit.com"),
        ("X", "https://x.com"),
        ("Apple", "https://www.apple.com"),
    ]

    /// The start page, colored for the current theme. Light uses a white
    /// page; dark keeps the navy look; midnight goes deeper navy.
    static func html(bookmarks: [CPULONBookmark], isDark: Bool, isMidnight: Bool) -> String {
        let background = isMidnight ? "#050914" : (isDark ? "#0b1220" : "#ffffff")
        let text = isDark ? (isMidnight ? "#e8f0ff" : "#ffffff") : "#111827"
        let secondary = isDark ? (isMidnight ? "#8fa8cc" : "#9fb3d1") : "#6b7280"
        let card = isMidnight ? "#0e1a33" : (isDark ? "#16233d" : "#f3f4f6")
        let bookmarkCard = isMidnight ? "#12233f" : (isDark ? "#1d2f52" : "#e5e7eb")
        var links = ""
        for link in quickLinks {
            links += "<a class=\"link\" href=\"\(link.url)\">\(link.title)</a>\n"
        }
        var bookmarkSection = ""
        if !bookmarks.isEmpty {
            var items = ""
            for mark in bookmarks {
                items += "<a class=\"link bookmark\" href=\"\(escape(mark.url))\">\(escape(mark.title))</a>\n"
            }
            bookmarkSection = "<h2>Bookmarks</h2><div class=\"grid\">\(items)</div>"
        }
        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        body { font-family: -apple-system, sans-serif; background: \(background); color: \(text); margin: 0; padding: 32px 20px; }
        h1 { font-size: 34px; margin: 8px 0 4px; }
        p { color: \(secondary); margin: 0 0 24px; }
        h2 { font-size: 15px; color: \(secondary); margin: 28px 0 12px; text-transform: uppercase; letter-spacing: 1px; }
        .grid { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; }
        .link { display: block; background: \(card); color: \(text); text-decoration: none; padding: 16px; border-radius: 12px; font-size: 17px; text-align: center; }
        .link.bookmark { background: \(bookmarkCard); text-align: left; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
        </style>
        </head>
        <body>
        <h1>CPULON</h1>
        <p>Your browser. Type an address or a search above.</p>
        <div class="grid">
        \(links)
        </div>
        \(bookmarkSection)
        </body>
        </html>
        """
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

// MARK: - Bookmarks / History list

final class CPULONListViewController: UITableViewController {

    enum Mode {
        case bookmarks
        case history
    }

    private let mode: Mode
    var onSelect: ((String) -> Void)?

    init(mode: Mode) {
        self.mode = mode
        super.init(style: .plain)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        switch mode {
        case .bookmarks:
            title = "Bookmarks"
        case .history:
            title = "History"
            navigationItem.rightBarButtonItem = UIBarButtonItem(
                title: "Clear", style: .plain, target: self, action: #selector(clearHistory))
        }
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done, target: self, action: #selector(done))
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
    }

    @objc private func done() {
        dismiss(animated: true)
    }

    @objc private func clearHistory() {
        CPULONStore.shared.clearHistory()
        tableView.reloadData()
    }

    private var rows: [(title: String, url: String)] {
        switch mode {
        case .bookmarks:
            return CPULONStore.shared.bookmarks.map { ($0.title, $0.url) }
        case .history:
            return CPULONStore.shared.history.map { ($0.title, $0.url) }
        }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        let row = rows[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = row.title
        content.secondaryText = row.url
        content.secondaryTextProperties.color = .secondaryLabel
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let url = rows[indexPath.row].url
        dismiss(animated: true) { [weak self] in
            self?.onSelect?(url)
        }
    }

    override func tableView(
        _ tableView: UITableView,
        commit editingStyle: UITableViewCell.EditingStyle,
        forRowAt indexPath: IndexPath
    ) {
        guard mode == .bookmarks, editingStyle == .delete else { return }
        CPULONStore.shared.removeBookmark(url: rows[indexPath.row].url)
        tableView.deleteRows(at: [indexPath], with: .automatic)
    }
}

// MARK: - Browser

final class ViewController: UIViewController, WKNavigationDelegate, WKUIDelegate, UITextFieldDelegate {

    // Tabs share one process pool, so logins and cookies carry across tabs.
    private static let processPool = WKProcessPool()

    private struct Tab {
        let webView: WKWebView
        var title: String
        var showingStartPage: Bool
        var groupID: String?
        /// A URL to load the first time this tab is shown (session restore).
        var pendingURL: String?
    }

    private var tabs: [Tab] = []
    private var activeIndex = 0

    private var activeWebView: WKWebView { tabs[activeIndex].webView }

    /// Tabs visible under the current group filter (nil = All).
    private var visibleTabIndices: [Int] {
        let activeID = CPULONSettings.shared.activeGroupID
        return tabs.indices.filter { activeID == nil || tabs[$0].groupID == activeID }
    }

    // Top chrome: groups row, tab strip row, address bar row.
    private let groupsRow = UIView()
    private let groupsScrollView = UIScrollView()
    private let groupsStackView = UIStackView()
    private let tabRow = UIView()
    private let tabScrollView = UIScrollView()
    private let tabStackView = UIStackView()
    private let addressRow = UIView()
    private let addressField = UITextField()

    // Middle: the active tab's web view lives here; the split pane's second
    // tab lives in splitContainerView when split screen is on.
    private let containerView = UIView()
    private let splitContainerView = UIView()
    private var containerTrailingNormal: NSLayoutConstraint!
    private var splitLeading: NSLayoutConstraint!
    private var splitTrailing: NSLayoutConstraint!
    private var splitWidth: NSLayoutConstraint!
    private var splitOn = false
    private var splitSecondIndex: Int?

    // Bottom chrome.
    private let bottomBar = UIToolbar()
    private var backButton: UIBarButtonItem!
    private var forwardButton: UIBarButtonItem!
    private var bookmarkButton: UIBarButtonItem!
    private var menuButton: UIBarButtonItem!

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        CPULONContentRules.prepare()
        applyTheme()
        setupGroupsRow()
        setupTabStrip()
        setupAddressBar()
        // The bottom bar must be set up before the container: the container
        // pins its bottom to bottomBar.topAnchor (v0.2.0 launch crash).
        setupBottomBar()
        setupContainer()
        rebuildGroupsRow()
        newTab(select: true)
    }

    // MARK: Layout

    private func setupGroupsRow() {
        groupsRow.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(groupsRow)
        NSLayoutConstraint.activate([
            groupsRow.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            groupsRow.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            groupsRow.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            groupsRow.heightAnchor.constraint(equalToConstant: 36),
        ])

        groupsScrollView.translatesAutoresizingMaskIntoConstraints = false
        groupsScrollView.showsHorizontalScrollIndicator = false
        groupsRow.addSubview(groupsScrollView)
        groupsStackView.axis = .horizontal
        groupsStackView.spacing = 8
        groupsStackView.alignment = .center
        groupsStackView.translatesAutoresizingMaskIntoConstraints = false
        groupsScrollView.addSubview(groupsStackView)
        NSLayoutConstraint.activate([
            groupsScrollView.topAnchor.constraint(equalTo: groupsRow.topAnchor),
            groupsScrollView.bottomAnchor.constraint(equalTo: groupsRow.bottomAnchor),
            groupsScrollView.leadingAnchor.constraint(equalTo: groupsRow.leadingAnchor, constant: 8),
            groupsStackView.topAnchor.constraint(equalTo: groupsScrollView.topAnchor),
            groupsStackView.bottomAnchor.constraint(equalTo: groupsScrollView.bottomAnchor),
            groupsStackView.leadingAnchor.constraint(equalTo: groupsScrollView.leadingAnchor),
            groupsStackView.trailingAnchor.constraint(equalTo: groupsScrollView.trailingAnchor),
            groupsStackView.heightAnchor.constraint(equalTo: groupsScrollView.heightAnchor),
        ])

        let manageButton = UIButton(type: .system)
        manageButton.setTitle("Manage", for: .normal)
        manageButton.titleLabel?.font = .systemFont(ofSize: 13)
        manageButton.addTarget(self, action: #selector(showGroups), for: .touchUpInside)
        manageButton.translatesAutoresizingMaskIntoConstraints = false
        groupsRow.addSubview(manageButton)
        NSLayoutConstraint.activate([
            manageButton.topAnchor.constraint(equalTo: groupsRow.topAnchor),
            manageButton.bottomAnchor.constraint(equalTo: groupsRow.bottomAnchor),
            manageButton.trailingAnchor.constraint(equalTo: groupsRow.trailingAnchor, constant: -4),
            manageButton.widthAnchor.constraint(equalToConstant: 64),
            groupsScrollView.trailingAnchor.constraint(equalTo: manageButton.leadingAnchor, constant: -4),
        ])
    }

    private func setupTabStrip() {
        tabRow.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tabRow)
        NSLayoutConstraint.activate([
            tabRow.topAnchor.constraint(equalTo: groupsRow.bottomAnchor),
            tabRow.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tabRow.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tabRow.heightAnchor.constraint(equalToConstant: 44),
        ])

        tabScrollView.translatesAutoresizingMaskIntoConstraints = false
        tabScrollView.showsHorizontalScrollIndicator = false
        tabRow.addSubview(tabScrollView)
        tabStackView.axis = .horizontal
        tabStackView.spacing = 8
        tabStackView.alignment = .center
        tabStackView.translatesAutoresizingMaskIntoConstraints = false
        tabScrollView.addSubview(tabStackView)
        NSLayoutConstraint.activate([
            tabScrollView.topAnchor.constraint(equalTo: tabRow.topAnchor),
            tabScrollView.bottomAnchor.constraint(equalTo: tabRow.bottomAnchor),
            tabScrollView.leadingAnchor.constraint(equalTo: tabRow.leadingAnchor, constant: 8),
            tabStackView.topAnchor.constraint(equalTo: tabScrollView.topAnchor),
            tabStackView.bottomAnchor.constraint(equalTo: tabScrollView.bottomAnchor),
            tabStackView.leadingAnchor.constraint(equalTo: tabScrollView.leadingAnchor),
            tabStackView.trailingAnchor.constraint(equalTo: tabScrollView.trailingAnchor),
            tabStackView.heightAnchor.constraint(equalTo: tabScrollView.heightAnchor),
        ])

        let plusButton = UIButton(type: .system)
        plusButton.setImage(UIImage(systemName: "plus"), for: .normal)
        plusButton.addTarget(self, action: #selector(newTabTapped), for: .touchUpInside)
        plusButton.translatesAutoresizingMaskIntoConstraints = false
        tabRow.addSubview(plusButton)
        NSLayoutConstraint.activate([
            plusButton.topAnchor.constraint(equalTo: tabRow.topAnchor),
            plusButton.bottomAnchor.constraint(equalTo: tabRow.bottomAnchor),
            plusButton.trailingAnchor.constraint(equalTo: tabRow.trailingAnchor, constant: -4),
            plusButton.widthAnchor.constraint(equalToConstant: 44),
            tabScrollView.trailingAnchor.constraint(equalTo: plusButton.leadingAnchor, constant: -4),
        ])
    }

    private func setupAddressBar() {
        addressRow.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(addressRow)
        NSLayoutConstraint.activate([
            addressRow.topAnchor.constraint(equalTo: tabRow.bottomAnchor),
            addressRow.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            addressRow.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            addressRow.heightAnchor.constraint(equalToConstant: 48),
        ])

        addressField.placeholder = "Search or enter address"
        addressField.backgroundColor = .secondarySystemBackground
        addressField.layer.cornerRadius = 10
        addressField.clearButtonMode = .whileEditing
        addressField.returnKeyType = .go
        addressField.autocapitalizationType = .none
        addressField.autocorrectionType = .no
        addressField.keyboardType = .URL
        addressField.delegate = self
        let iconView = UIView(frame: CGRect(x: 0, y: 0, width: 32, height: 20))
        let icon = UIImageView(image: UIImage(systemName: "magnifyingglass"))
        icon.frame = CGRect(x: 10, y: 2, width: 16, height: 16)
        icon.tintColor = .secondaryLabel
        iconView.addSubview(icon)
        addressField.leftView = iconView
        addressField.leftViewMode = .always
        addressField.translatesAutoresizingMaskIntoConstraints = false
        addressRow.addSubview(addressField)
        NSLayoutConstraint.activate([
            addressField.topAnchor.constraint(equalTo: addressRow.topAnchor, constant: 4),
            addressField.bottomAnchor.constraint(equalTo: addressRow.bottomAnchor, constant: -4),
            addressField.leadingAnchor.constraint(equalTo: addressRow.leadingAnchor, constant: 8),
            addressField.trailingAnchor.constraint(equalTo: addressRow.trailingAnchor, constant: -8),
        ])
    }

    private func setupContainer() {
        containerView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(containerView)
        containerTrailingNormal = containerView.trailingAnchor.constraint(
            equalTo: view.trailingAnchor)
        NSLayoutConstraint.activate([
            containerView.topAnchor.constraint(equalTo: addressRow.bottomAnchor),
            containerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            containerView.bottomAnchor.constraint(equalTo: bottomBar.topAnchor),
            containerTrailingNormal,
        ])

        // Split screen's right pane. Hidden until split screen is on. Its
        // leading/trailing/width constraints are only active in split mode,
        // so they can never fight the normal trailing constraint.
        splitContainerView.translatesAutoresizingMaskIntoConstraints = false
        splitContainerView.isHidden = true
        view.addSubview(splitContainerView)
        splitLeading = splitContainerView.leadingAnchor.constraint(
            equalTo: containerView.trailingAnchor)
        splitTrailing = splitContainerView.trailingAnchor.constraint(
            equalTo: view.trailingAnchor)
        splitWidth = splitContainerView.widthAnchor.constraint(
            equalTo: containerView.widthAnchor)
        NSLayoutConstraint.activate([
            splitContainerView.topAnchor.constraint(equalTo: addressRow.bottomAnchor),
            splitContainerView.bottomAnchor.constraint(equalTo: bottomBar.topAnchor),
        ])
    }

    private func setupBottomBar() {
        backButton = UIBarButtonItem(
            image: UIImage(systemName: "chevron.left"), style: .plain,
            target: self, action: #selector(goBack))
        forwardButton = UIBarButtonItem(
            image: UIImage(systemName: "chevron.right"), style: .plain,
            target: self, action: #selector(goForward))
        let reload = UIBarButtonItem(
            image: UIImage(systemName: "arrow.clockwise"), style: .plain,
            target: self, action: #selector(reloadPage))
        let home = UIBarButtonItem(
            image: UIImage(systemName: "house"), style: .plain,
            target: self, action: #selector(goHome))
        bookmarkButton = UIBarButtonItem(
            image: UIImage(systemName: "star"), style: .plain,
            target: self, action: #selector(toggleBookmark))
        menuButton = UIBarButtonItem(
            image: UIImage(systemName: "ellipsis.circle"), style: .plain,
            target: self, action: #selector(showMenu))
        let flex = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        bottomBar.items = [
            backButton, flex, forwardButton, flex, reload, flex,
            home, flex, bookmarkButton, flex, menuButton,
        ]
        bottomBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bottomBar)
        NSLayoutConstraint.activate([
            bottomBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomBar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
    }

    // MARK: Tabs

    private func makeWebViewConfiguration() -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        config.processPool = Self.processPool
        config.allowsPictureInPictureMediaPlayback = true
        // Lite Mode stops media autoplay; otherwise autoplay is allowed.
        if CPULONSettings.shared.liteMode {
            config.mediaTypesRequiringUserActionForPlayback = .all
        } else {
            config.mediaTypesRequiringUserActionForPlayback = []
        }
        CPULONContentRules.prepare()
        CPULONContentRules.apply(to: config.userContentController)
        return config
    }

    @objc private func newTabTapped() {
        newTab(select: true)
    }

    /// Creates a tab. When urlString is given, the tab loads it the first
    /// time it is shown (session restore); otherwise it shows the start
    /// page. New tabs join the currently filtered group.
    private func newTab(select: Bool, urlString: String? = nil, groupID: String? = nil) {
        let config = makeWebViewConfiguration()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        let gid = groupID ?? CPULONSettings.shared.activeGroupID
        tabs.append(Tab(
            webView: webView, title: "New Tab",
            showingStartPage: urlString == nil, groupID: gid, pendingURL: urlString))
        if select {
            selectTab(at: tabs.count - 1)
        }
        rebuildTabStrip()
    }

    private func selectTab(at index: Int) {
        guard tabs.indices.contains(index) else { return }
        let previousIndex = activeIndex
        // Pull the current active web view out of the left pane. The index
        // can be stale right after a tab was closed, so guard it.
        if tabs.indices.contains(activeIndex) {
            tabs[activeIndex].webView.removeFromSuperview()
        }
        activeIndex = index
        let webView = activeWebView
        // It may currently live in the right (split) pane — pull it out.
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: containerView.topAnchor),
            webView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
        ])
        // First showing: load a pending session URL, or the start page.
        if let pending = tabs[activeIndex].pendingURL, let url = URL(string: pending) {
            tabs[activeIndex].pendingURL = nil
            tabs[activeIndex].showingStartPage = false
            webView.load(URLRequest(url: url))
        } else if tabs[activeIndex].showingStartPage && webView.url == nil {
            loadStartPage()
        }
        updateSplitSecondPane(previousIndex: previousIndex)
        refreshChrome()
        rebuildTabStrip()
    }

    @objc private func tabChipTapped(_ sender: UIButton) {
        selectTab(at: sender.tag)
    }

    @objc private func closeTabTapped(_ sender: UIButton) {
        let index = sender.tag
        guard tabs.indices.contains(index) else { return }
        let wasActive = index == activeIndex
        let wasSecond = splitOn && index == splitSecondIndex
        tabs[index].webView.removeFromSuperview()
        tabs.remove(at: index)
        if wasSecond {
            splitSecondIndex = nil
        }
        if tabs.isEmpty {
            if splitOn {
                setSplitScreen(false)
            }
            newTab(select: true)
            return
        }
        if wasActive {
            selectTab(at: min(index, tabs.count - 1))
        } else {
            if index < activeIndex {
                activeIndex -= 1
            }
            if let second = splitSecondIndex, index < second {
                splitSecondIndex = second - 1
            }
            rebuildTabStrip()
            if splitOn {
                updateSplitSecondPane()
            }
        }
        // Split screen needs two tabs; drop out of it if only one is left.
        if splitOn && tabs.count < 2 {
            setSplitScreen(false)
        }
    }

    /// Puts a second tab in the right pane while split screen is on. The
    /// second tab is the previously active tab when possible, so the two
    /// panes swap when the user picks another tab.
    private func updateSplitSecondPane(previousIndex: Int? = nil) {
        guard splitOn else { return }
        var candidate: Int? = splitSecondIndex
        if candidate == nil || candidate == activeIndex
            || !tabs.indices.contains(candidate!) {
            if let prev = previousIndex, prev != activeIndex,
               tabs.indices.contains(prev) {
                candidate = prev
            } else {
                candidate = tabs.indices.first(where: { $0 != activeIndex })
            }
        }
        splitSecondIndex = candidate
        guard let second = candidate else { return }
        let webView = tabs[second].webView
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = false
        splitContainerView.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: splitContainerView.topAnchor),
            webView.bottomAnchor.constraint(equalTo: splitContainerView.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: splitContainerView.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: splitContainerView.trailingAnchor),
        ])
        if let pending = tabs[second].pendingURL, let url = URL(string: pending) {
            tabs[second].pendingURL = nil
            tabs[second].showingStartPage = false
            webView.load(URLRequest(url: url))
        } else if tabs[second].showingStartPage && webView.url == nil {
            loadStartPageHTML(into: webView)
        }
    }

    /// Turns split screen on or off. Turning it on needs two tabs, so one
    /// is created when there is only one.
    private func setSplitScreen(_ on: Bool) {
        if on == splitOn {
            return
        }
        if on {
            if tabs.count < 2 {
                newTab(select: false)
            }
            splitOn = true
            splitContainerView.isHidden = false
            containerTrailingNormal.isActive = false
            splitLeading.isActive = true
            splitTrailing.isActive = true
            splitWidth.isActive = true
            splitSecondIndex = tabs.indices.first(where: { $0 != activeIndex })
            updateSplitSecondPane()
        } else {
            splitOn = false
            splitSecondIndex = nil
            splitContainerView.subviews.forEach { $0.removeFromSuperview() }
            splitLeading.isActive = false
            splitTrailing.isActive = false
            splitWidth.isActive = false
            containerTrailingNormal.isActive = true
            splitContainerView.isHidden = true
        }
        refreshChrome()
        rebuildTabStrip()
    }

    @objc private func toggleSplitScreen() {
        setSplitScreen(!splitOn)
    }

    // MARK: Tab strip + groups row

    private func rebuildTabStrip() {
        tabStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for index in visibleTabIndices {
            let tab = tabs[index]
            tabStackView.addArrangedSubview(makeTabChip(
                title: tab.title, index: index,
                active: index == activeIndex, groupID: tab.groupID))
        }
    }

    private func makeTabChip(
        title: String, index: Int, active: Bool, groupID: String?
    ) -> UIView {
        let chip = UIView()
        chip.backgroundColor = active ? .secondarySystemBackground : .tertiarySystemBackground
        chip.layer.cornerRadius = 8
        chip.translatesAutoresizingMaskIntoConstraints = false
        chip.widthAnchor.constraint(equalToConstant: 128).isActive = true
        chip.heightAnchor.constraint(equalToConstant: 32).isActive = true

        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.label, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 13)
        button.titleLabel?.lineBreakMode = .byTruncatingTail
        button.contentHorizontalAlignment = .left
        button.tag = index
        button.addTarget(self, action: #selector(tabChipTapped(_:)), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        chip.addSubview(button)

        let close = UIButton(type: .system)
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        close.tintColor = .secondaryLabel
        close.tag = index
        close.addTarget(self, action: #selector(closeTabTapped(_:)), for: .touchUpInside)
        close.translatesAutoresizingMaskIntoConstraints = false
        chip.addSubview(close)

        var titleLeading: NSLayoutXAxisAnchor = chip.leadingAnchor
        var titleOffset: CGFloat = 8
        if let groupID = groupID,
           let group = CPULONStore.shared.tabGroups.first(where: { $0.id == groupID }),
           let color = UIColor(hex: group.colorHex) {
            let dot = UIView()
            dot.backgroundColor = color
            dot.layer.cornerRadius = 4
            dot.translatesAutoresizingMaskIntoConstraints = false
            chip.addSubview(dot)
            NSLayoutConstraint.activate([
                dot.leadingAnchor.constraint(equalTo: chip.leadingAnchor, constant: 8),
                dot.centerYAnchor.constraint(equalTo: chip.centerYAnchor),
                dot.widthAnchor.constraint(equalToConstant: 8),
                dot.heightAnchor.constraint(equalToConstant: 8),
            ])
            titleLeading = dot.trailingAnchor
            titleOffset = 4
        }
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: titleLeading, constant: titleOffset),
            button.topAnchor.constraint(equalTo: chip.topAnchor),
            button.bottomAnchor.constraint(equalTo: chip.bottomAnchor),
            button.trailingAnchor.constraint(equalTo: close.leadingAnchor, constant: -2),
            close.trailingAnchor.constraint(equalTo: chip.trailingAnchor, constant: -4),
            close.centerYAnchor.constraint(equalTo: chip.centerYAnchor),
            close.widthAnchor.constraint(equalToConstant: 20),
            close.heightAnchor.constraint(equalToConstant: 20),
        ])
        return chip
    }

    private func rebuildGroupsRow() {
        groupsStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let activeID = CPULONSettings.shared.activeGroupID
        groupsStackView.addArrangedSubview(makeGroupChip(
            title: "All", groupID: nil, active: activeID == nil, colorHex: nil))
        for group in CPULONStore.shared.tabGroups {
            groupsStackView.addArrangedSubview(makeGroupChip(
                title: group.name, groupID: group.id,
                active: activeID == group.id, colorHex: group.colorHex))
        }
    }

    private func makeGroupChip(
        title: String, groupID: String?, active: Bool, colorHex: String?
    ) -> UIView {
        let button = UIButton(type: .system)
        button.backgroundColor = active ? .secondarySystemBackground : .tertiarySystemBackground
        button.layer.cornerRadius = 8
        button.contentEdgeInsets = UIEdgeInsets(top: 4, left: 10, bottom: 4, right: 10)
        // The group id rides on the accessibility identifier (a tag is Int
        // and can't hold it).
        button.accessibilityIdentifier = groupID ?? ""
        button.addTarget(self, action: #selector(groupChipTapped(_:)), for: .touchUpInside)
        if let hex = colorHex, let color = UIColor(hex: hex) {
            let dot = NSAttributedString(
                string: "● ",
                attributes: [
                    .foregroundColor: color,
                    .font: UIFont.systemFont(ofSize: 11),
                ])
            let text = NSAttributedString(
                string: title,
                attributes: [
                    .foregroundColor: active ? UIColor.label : UIColor.secondaryLabel,
                    .font: UIFont.systemFont(
                        ofSize: 13, weight: active ? .semibold : .regular),
                ])
            let combined = NSMutableAttributedString()
            combined.append(dot)
            combined.append(text)
            button.setAttributedTitle(combined, for: .normal)
        } else {
            button.setTitle(title, for: .normal)
            button.setTitleColor(
                active ? .label : .secondaryLabel, for: .normal)
            button.titleLabel?.font = .systemFont(
                ofSize: 13, weight: active ? .semibold : .regular)
        }
        return button
    }

    @objc private func groupChipTapped(_ sender: UIButton) {
        let identifier = sender.accessibilityIdentifier ?? ""
        setGroupFilter(identifier.isEmpty ? nil : identifier)
    }

    /// Filters the tab strip to one group (nil = All). When the active tab
    /// is hidden by the filter, the first visible tab is shown instead.
    private func setGroupFilter(_ groupID: String?) {
        CPULONSettings.shared.activeGroupID = groupID
        rebuildGroupsRow()
        rebuildTabStrip()
        if !visibleTabIndices.contains(activeIndex) {
            if let first = visibleTabIndices.first {
                selectTab(at: first)
            } else {
                newTab(select: true)
            }
        }
    }

    // MARK: Start page + theme

    private func startPageHTML() -> String {
        let theme = CPULONSettings.shared.theme
        let isDark: Bool
        switch theme {
        case .light:
            isDark = false
        case .dark, .midnight:
            isDark = true
        case .system:
            isDark = traitCollection.userInterfaceStyle == .dark
        }
        return CPULONStartPage.html(
            bookmarks: CPULONStore.shared.bookmarks,
            isDark: isDark, isMidnight: theme == .midnight)
    }

    private func loadStartPageHTML(into webView: WKWebView) {
        webView.loadHTMLString(startPageHTML(), baseURL: URL(string: "https://duckduckgo.com"))
    }

    private func loadStartPage() {
        tabs[activeIndex].showingStartPage = true
        loadStartPageHTML(into: activeWebView)
    }

    private func applyTheme() {
        let theme = CPULONSettings.shared.theme
        overrideUserInterfaceStyle = theme.userInterfaceStyle
        // Midnight tints the chrome rows deep navy; the other themes leave
        // the rows to follow the system background.
        let navy = UIColor(hex: "#0b1220")
        groupsRow.backgroundColor = theme == .midnight ? navy : nil
        tabRow.backgroundColor = theme == .midnight ? navy : nil
        addressRow.backgroundColor = theme == .midnight ? navy : nil
    }

    private func presentInNav(_ viewController: UIViewController) {
        viewController.overrideUserInterfaceStyle =
            CPULONSettings.shared.theme.userInterfaceStyle
        let nav = UINavigationController(rootViewController: viewController)
        nav.overrideUserInterfaceStyle =
            CPULONSettings.shared.theme.userInterfaceStyle
        present(nav, animated: true)
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    // MARK: Navigation

    @objc private func goBack() {
        activeWebView.goBack()
    }

    @objc private func goForward() {
        activeWebView.goForward()
    }

    @objc private func reloadPage() {
        activeWebView.reload()
    }

    @objc private func goHome() {
        loadStartPage()
    }

    @objc private func toggleBookmark() {
        guard let url = activeWebView.url,
              let scheme = url.scheme, scheme.hasPrefix("http") else { return }
        let title: String
        if let pageTitle = activeWebView.title, !pageTitle.isEmpty {
            title = pageTitle
        } else {
            title = url.host ?? url.absoluteString
        }
        let nowBookmarked = CPULONStore.shared.toggleBookmark(title: title, url: url.absoluteString)
        bookmarkButton.image = UIImage(systemName: nowBookmarked ? "star.fill" : "star")
    }

    // MARK: Menu + Wave 2 features

    @objc private func showMenu() {
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "New Tab", style: .default) { [weak self] _ in
            self?.newTab(select: true)
        })
        sheet.addAction(UIAlertAction(title: "Bookmarks", style: .default) { [weak self] _ in
            self?.showList(mode: .bookmarks)
        })
        sheet.addAction(UIAlertAction(title: "History", style: .default) { [weak self] _ in
            self?.showList(mode: .history)
        })
        sheet.addAction(UIAlertAction(title: "Tab Groups…", style: .default) { [weak self] _ in
            self?.showGroups()
        })
        sheet.addAction(UIAlertAction(title: "Sessions…", style: .default) { [weak self] _ in
            self?.showSessions()
        })
        sheet.addAction(UIAlertAction(title: "Notes…", style: .default) { [weak self] _ in
            self?.showNotes()
        })
        sheet.addAction(UIAlertAction(title: "Search Shortcuts…", style: .default) { [weak self] _ in
            self?.showSearchShortcuts()
        })
        sheet.addAction(UIAlertAction(title: "Themes…", style: .default) { [weak self] _ in
            self?.showThemes()
        })
        let liteTitle = CPULONSettings.shared.liteMode ? "✓ Lite Mode" : "Lite Mode"
        sheet.addAction(UIAlertAction(title: liteTitle, style: .default) { [weak self] _ in
            self?.toggleLiteMode()
        })
        let adTitle = CPULONSettings.shared.adBlockEnabled
            ? "✓ Block Ads & Trackers" : "Block Ads & Trackers"
        sheet.addAction(UIAlertAction(title: adTitle, style: .default) { [weak self] _ in
            self?.toggleAdBlock()
        })
        let splitTitle = splitOn ? "✓ Split Screen" : "Split Screen"
        sheet.addAction(UIAlertAction(title: splitTitle, style: .default) { [weak self] _ in
            self?.toggleSplitScreen()
        })
        sheet.addAction(UIAlertAction(title: "Picture in Picture", style: .default) { [weak self] _ in
            self?.enterPictureInPicture()
        })
        sheet.addAction(UIAlertAction(title: "Full-Page Screenshot", style: .default) { [weak self] _ in
            self?.captureFullPageScreenshot()
        })
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        if let popover = sheet.popoverPresentationController {
            popover.barButtonItem = menuButton
        }
        present(sheet, animated: true)
    }

    private func showList(mode: CPULONListViewController.Mode) {
        let list = CPULONListViewController(mode: mode)
        list.onSelect = { [weak self] urlString in
            guard let self = self, let url = URL(string: urlString) else { return }
            self.activeWebView.load(URLRequest(url: url))
        }
        presentInNav(list)
    }

    @objc private func showGroups() {
        let groups = CPULONGroupsViewController()
        groups.currentFilterID = CPULONSettings.shared.activeGroupID
        groups.currentTabGroupID = tabs[activeIndex].groupID
        groups.onFilterSelected = { [weak self] groupID in
            self?.setGroupFilter(groupID)
        }
        groups.onAssignCurrentTab = { [weak self] groupID in
            guard let self = self else { return }
            self.tabs[self.activeIndex].groupID = groupID
            // Follow the tab into its new group so it stays visible.
            self.setGroupFilter(groupID)
        }
        groups.onGroupsChanged = { [weak self] in
            self?.rebuildGroupsRow()
            self?.rebuildTabStrip()
        }
        groups.onGroupDeleted = { [weak self] groupID in
            guard let self = self else { return }
            for index in self.tabs.indices where self.tabs[index].groupID == groupID {
                self.tabs[index].groupID = nil
            }
            if CPULONSettings.shared.activeGroupID == groupID {
                CPULONSettings.shared.activeGroupID = nil
            }
            self.rebuildGroupsRow()
            self.rebuildTabStrip()
        }
        presentInNav(groups)
    }

    @objc private func showSessions() {
        let sessions = CPULONSessionsViewController()
        sessions.currentTabs = tabs.compactMap { tab in
            guard let url = tab.webView.url,
                  let scheme = url.scheme, scheme.hasPrefix("http") else { return nil }
            return (title: tab.title, url: url.absoluteString)
        }
        sessions.onRestore = { [weak self] session in
            self?.restoreSession(session)
        }
        presentInNav(sessions)
    }

    private func restoreSession(_ session: CPULONSession) {
        for tab in tabs {
            tab.webView.removeFromSuperview()
        }
        tabs.removeAll()
        activeIndex = 0
        if splitOn {
            setSplitScreen(false)
        }
        for (index, urlString) in session.urls.enumerated() {
            newTab(select: index == 0, urlString: urlString)
        }
        if tabs.isEmpty {
            newTab(select: true)
        }
    }

    @objc private func showNotes() {
        let notes = CPULONNotesViewController()
        if let url = activeWebView.url,
           let scheme = url.scheme, scheme.hasPrefix("http") {
            notes.currentURL = url.absoluteString
            notes.currentTitle = activeWebView.title ?? url.host ?? url.absoluteString
        } else {
            notes.currentURL = ""
            notes.currentTitle = "Start page"
        }
        notes.onOpenURL = { [weak self] urlString in
            guard let self = self, let url = URL(string: urlString) else { return }
            self.activeWebView.load(URLRequest(url: url))
        }
        presentInNav(notes)
    }

    @objc private func showSearchShortcuts() {
        presentInNav(CPULONShortcutsViewController())
    }

    @objc private func showThemes() {
        let sheet = UIAlertController(title: "Theme", message: nil, preferredStyle: .actionSheet)
        for theme in CPULONTheme.allCases {
            let title = theme == CPULONSettings.shared.theme
                ? "✓ \(theme.displayName)" : theme.displayName
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self = self else { return }
                CPULONSettings.shared.theme = theme
                self.applyTheme()
                if self.tabs[self.activeIndex].showingStartPage {
                    self.loadStartPage()
                }
                self.refreshChrome()
            })
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        if let popover = sheet.popoverPresentationController {
            popover.barButtonItem = menuButton
        }
        present(sheet, animated: true)
    }

    @objc private func toggleLiteMode() {
        CPULONSettings.shared.liteMode.toggle()
        CPULONContentRules.refreshAll()
        // The new rules apply on the next load, so reload this page.
        activeWebView.reload()
    }

    @objc private func toggleAdBlock() {
        CPULONSettings.shared.adBlockEnabled.toggle()
        CPULONContentRules.refreshAll()
        activeWebView.reload()
    }

    @objc private func enterPictureInPicture() {
        // Finds the first video on the page and asks it for picture-in-
        // picture. The promise resolves to a short status string.
        let javaScript = """
        (() => {
          const video = document.querySelector('video');
          if (!video) return 'none';
          if (document.pictureInPictureElement) {
            document.exitPictureInPicture();
            return 'exited';
          }
          return video.requestPictureInPicture()
            .then(() => 'ok')
            .catch(e => 'err:' + (e && e.message ? e.message : 'not allowed'));
        })();
        """
        activeWebView.evaluateJavaScript(javaScript) { [weak self] result, error in
            guard let self = self else { return }
            if let error = error {
                self.showAlert(title: "Picture in Picture", message: error.localizedDescription)
                return
            }
            let value = (result as? String) ?? ""
            if value == "none" {
                self.showAlert(
                    title: "Picture in Picture",
                    message: "No video found on this page.")
            } else if value.hasPrefix("err:") {
                self.showAlert(
                    title: "Picture in Picture",
                    message: String(value.dropFirst(4)))
            }
            // "ok" and "exited" need no message — PiP opened or closed.
        }
    }

    @objc private func captureFullPageScreenshot() {
        let measureScript = "Math.max(document.body ? document.body.scrollHeight : 0, "
            + "document.documentElement ? document.documentElement.scrollHeight : 0)"
        activeWebView.evaluateJavaScript(measureScript) { [weak self] result, error in
            guard let self = self else { return }
            guard error == nil, let heightNumber = result as? NSNumber else {
                self.showAlert(title: "Screenshot", message: "Couldn't measure this page.")
                return
            }
            let fullHeight = CGFloat(heightNumber.doubleValue)
            let width = self.activeWebView.bounds.width
            guard fullHeight > 0, width > 0 else {
                self.showAlert(title: "Screenshot", message: "Couldn't measure this page.")
                return
            }
            // Bound the capture so a very tall page can't spike memory.
            let captureHeight = min(fullHeight, 8000)
            let scale = UIScreen.main.scale
            let config = WKSnapshotConfiguration()
            config.rect = CGRect(x: 0, y: 0, width: width, height: captureHeight)
            config.snapshotWidth = NSNumber(value: Float(min(width * scale, 1200)))
            self.activeWebView.takeSnapshot(with: config) { image, error in
                guard let image = image, error == nil else {
                    self.showAlert(title: "Screenshot", message: "Couldn't capture this page.")
                    return
                }
                let activity = UIActivityViewController(
                    activityItems: [image], applicationActivities: nil)
                if let popover = activity.popoverPresentationController {
                    popover.barButtonItem = self.menuButton
                }
                self.present(activity, animated: true)
            }
        }
    }

    private func refreshChrome() {
        // Tabs can be momentarily empty (e.g. while a session restores).
        guard tabs.indices.contains(activeIndex) else { return }
        let webView = activeWebView
        let tab = tabs[activeIndex]
        addressField.text = tab.showingStartPage ? "" : webView.url?.absoluteString ?? ""
        backButton.isEnabled = webView.canGoBack
        forwardButton.isEnabled = webView.canGoForward
        let bookmarked = webView.url.map {
            CPULONStore.shared.isBookmarked(url: $0.absoluteString)
        } ?? false
        bookmarkButton.image = UIImage(systemName: bookmarked ? "star.fill" : "star")
    }

    // MARK: Address bar

    func textFieldDidBeginEditing(_ textField: UITextField) {
        textField.selectAll(nil)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        guard let text = textField.text,
              let url = resolveAddressInput(text) else { return false }
        activeWebView.load(URLRequest(url: url))
        textField.resignFirstResponder()
        return true
    }

    /// A bare word becomes a DuckDuckGo search; anything with a dot and no
    /// spaces becomes a URL (https:// added when the scheme is missing).
    /// A leading "prefix " (e.g. "g cats") uses a custom search shortcut.
    private func resolveAddressInput(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        // Custom search shortcuts: "prefix query".
        let parts = trimmed.split(separator: " ", maxSplits: 1)
        if parts.count == 2 {
            let prefix = String(parts[0])
            if let shortcut = CPULONSettings.shared.searchShortcuts.first(
                where: { $0.prefix == prefix }) {
                return shortcut.url(for: String(parts[1]))
            }
        }
        if trimmed.contains(" ") {
            return searchURL(for: trimmed)
        }
        if let url = URL(string: trimmed), url.scheme != nil {
            return url
        }
        if trimmed.contains(".") {
            return URL(string: "https://" + trimmed)
        }
        return searchURL(for: trimmed)
    }

    private func searchURL(for query: String) -> URL? {
        var components = URLComponents(string: "https://duckduckgo.com/")
        components?.queryItems = [URLQueryItem(name: "q", value: query)]
        return components?.url
    }

    // MARK: WKNavigationDelegate

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        if let url = navigationAction.request.url,
           let scheme = url.scheme, scheme.hasPrefix("http"),
           let index = tabs.firstIndex(where: { $0.webView == webView }) {
            tabs[index].showingStartPage = false
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        guard webView == activeWebView else { return }
        refreshChrome()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView == activeWebView else { return }
        if let index = tabs.firstIndex(where: { $0.webView == webView }) {
            if webView.url == nil || webView.url?.absoluteString == "about:blank" {
                tabs[index].showingStartPage = true
            }
            if let url = webView.url, let scheme = url.scheme, scheme.hasPrefix("http") {
                let title: String
                if let pageTitle = webView.title, !pageTitle.isEmpty {
                    title = pageTitle
                } else {
                    title = url.host ?? url.absoluteString
                }
                CPULONStore.shared.addHistory(title: title, url: url.absoluteString)
            }
        }
        updateTabTitle(for: webView)
        refreshChrome()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        guard webView == activeWebView else { return }
        refreshChrome()
    }

    private func updateTabTitle(for webView: WKWebView) {
        guard let index = tabs.firstIndex(where: { $0.webView == webView }) else { return }
        let title: String
        if let pageTitle = webView.title, !pageTitle.isEmpty {
            title = pageTitle
        } else if let host = webView.url?.host {
            title = host
        } else {
            title = "New Tab"
        }
        tabs[index].title = title
        rebuildTabStrip()
    }

    // MARK: WKUIDelegate

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        // Links that would open a new window ("Open in new tab") load in this tab.
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }
}
