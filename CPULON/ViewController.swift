import UIKit
import WebKit

// MARK: - CPULON Wave 1
//
// Basic browser UI: address bar (URLs or search), tabs (open / close /
// switch), back / forward / reload / home, bookmarks, history, and a start
// page with quick links. Later waves add Lite Mode, tab groups, themes,
// AI, games, and the rest — none of that lives here yet.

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

    static func html(bookmarks: [CPULONBookmark]) -> String {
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
        body { font-family: -apple-system, sans-serif; background: #0b1220; color: #ffffff; margin: 0; padding: 32px 20px; }
        h1 { font-size: 34px; margin: 8px 0 4px; }
        p { color: #9fb3d1; margin: 0 0 24px; }
        h2 { font-size: 15px; color: #9fb3d1; margin: 28px 0 12px; text-transform: uppercase; letter-spacing: 1px; }
        .grid { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; }
        .link { display: block; background: #16233d; color: #ffffff; text-decoration: none; padding: 16px; border-radius: 12px; font-size: 17px; text-align: center; }
        .link.bookmark { background: #1d2f52; text-align: left; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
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
    }

    private var tabs: [Tab] = []
    private var activeIndex = 0

    private var activeWebView: WKWebView { tabs[activeIndex].webView }

    // Top chrome: tab strip row, address bar row.
    private let tabRow = UIView()
    private let tabScrollView = UIScrollView()
    private let tabStackView = UIStackView()
    private let addressRow = UIView()
    private let addressField = UITextField()

    // Middle: the active tab's web view lives here.
    private let containerView = UIView()

    // Bottom chrome.
    private let bottomBar = UIToolbar()
    private var backButton: UIBarButtonItem!
    private var forwardButton: UIBarButtonItem!
    private var bookmarkButton: UIBarButtonItem!
    private var menuButton: UIBarButtonItem!

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        setupTabStrip()
        setupAddressBar()
        setupBottomBar()
        setupContainer()
        newTab(select: true)
    }

    // MARK: Layout

    private func setupTabStrip() {
        tabRow.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tabRow)
        NSLayoutConstraint.activate([
            tabRow.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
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
        NSLayoutConstraint.activate([
            containerView.topAnchor.constraint(equalTo: addressRow.bottomAnchor),
            containerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            containerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            containerView.bottomAnchor.constraint(equalTo: bottomBar.topAnchor),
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

    @objc private func newTabTapped() {
        newTab(select: true)
    }

    private func newTab(select: Bool) {
        let config = WKWebViewConfiguration()
        config.processPool = Self.processPool
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        tabs.append(Tab(webView: webView, title: "New Tab", showingStartPage: true))
        if select {
            selectTab(at: tabs.count - 1)
            loadStartPage()
        }
        rebuildTabStrip()
    }

    private func selectTab(at index: Int) {
        guard tabs.indices.contains(index) else { return }
        activeWebView.removeFromSuperview()
        activeIndex = index
        let webView = activeWebView
        webView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: containerView.topAnchor),
            webView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
        ])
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
        tabs[index].webView.removeFromSuperview()
        tabs.remove(at: index)
        if tabs.isEmpty {
            newTab(select: true)
            return
        }
        if wasActive {
            selectTab(at: min(index, tabs.count - 1))
        } else {
            if index < activeIndex {
                activeIndex -= 1
            }
            rebuildTabStrip()
        }
    }

    private func rebuildTabStrip() {
        tabStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, tab) in tabs.enumerated() {
            tabStackView.addArrangedSubview(
                makeTabChip(title: tab.title, index: index, active: index == activeIndex))
        }
    }

    private func makeTabChip(title: String, index: Int, active: Bool) -> UIView {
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

        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: chip.leadingAnchor, constant: 8),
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

    // MARK: Navigation

    private func loadStartPage() {
        let html = CPULONStartPage.html(bookmarks: CPULONStore.shared.bookmarks)
        tabs[activeIndex].showingStartPage = true
        activeWebView.loadHTMLString(html, baseURL: URL(string: "https://duckduckgo.com"))
    }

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

    @objc private func showMenu() {
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Bookmarks", style: .default) { [weak self] _ in
            self?.showList(mode: .bookmarks)
        })
        sheet.addAction(UIAlertAction(title: "History", style: .default) { [weak self] _ in
            self?.showList(mode: .history)
        })
        sheet.addAction(UIAlertAction(title: "New Tab", style: .default) { [weak self] _ in
            self?.newTab(select: true)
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
        let nav = UINavigationController(rootViewController: list)
        present(nav, animated: true)
    }

    private func refreshChrome() {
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
    private func resolveAddressInput(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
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
