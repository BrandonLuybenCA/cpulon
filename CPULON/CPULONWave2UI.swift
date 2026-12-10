import UIKit

// MARK: - CPULON Wave 2
//
// The management screens for tab groups, sessions, page notes and custom
// search shortcuts. Each one is presented inside a navigation controller
// and reports back through closures; the store writes happen here.

// MARK: - Tab groups

final class CPULONGroupsViewController: UITableViewController {

    /// The group the tab strip is currently filtered to (nil = All).
    var currentFilterID: String?
    /// The group the active tab belongs to (nil = Ungrouped).
    var currentTabGroupID: String?
    /// Fired when the user picks a filter in section 0.
    var onFilterSelected: ((String?) -> Void)?
    /// Fired when the user moves the current tab in section 1.
    var onAssignCurrentTab: ((String?) -> Void)?
    /// Fired after a group is added or renamed.
    var onGroupsChanged: (() -> Void)?
    /// Fired when a group is deleted, with the deleted group's id, so the
    /// browser can ungroup any tabs that were in it.
    var onGroupDeleted: ((String) -> Void)?

    private var groups: [CPULONTabGroup] { CPULONStore.shared.tabGroups }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Tab Groups"
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done, target: self, action: #selector(done))
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .add, target: self, action: #selector(addGroup))
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
    }

    @objc private func done() {
        dismiss(animated: true)
    }

    @objc private func addGroup() {
        let alert = UIAlertController(
            title: "New Group", message: "Name this group of tabs.", preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "Group name" }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Add", style: .default) { [weak self] _ in
            guard let self = self else { return }
            let name = alert.textFields?.first?.text?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else { return }
            var current = CPULONStore.shared.tabGroups
            let color = CPULONTabGroup.presetColors[
                current.count % CPULONTabGroup.presetColors.count]
            current.append(CPULONTabGroup(
                id: UUID().uuidString, name: name, colorHex: color))
            CPULONStore.shared.tabGroups = current
            self.tableView.reloadData()
            self.onGroupsChanged?()
        })
        present(alert, animated: true)
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 2 }

    override func tableView(
        _ tableView: UITableView, titleForHeaderInSection section: Int
    ) -> String? {
        section == 0 ? "Show tabs in" : "Move the current tab to"
    }

    override func tableView(
        _ tableView: UITableView, numberOfRowsInSection section: Int
    ) -> Int {
        groups.count + 1
    }

    override func tableView(
        _ tableView: UITableView, cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        var content = cell.defaultContentConfiguration()
        if indexPath.row == 0 {
            content.text = indexPath.section == 0 ? "All Tabs" : "Ungrouped"
            let checked = indexPath.section == 0
                ? (currentFilterID == nil)
                : (currentTabGroupID == nil)
            cell.accessoryType = checked ? .checkmark : .none
        } else {
            let group = groups[indexPath.row - 1]
            content.text = group.name
            content.textProperties.color = UIColor(hex: group.colorHex) ?? .label
            if indexPath.section == 0 {
                // Checkmark when this is the active filter, otherwise a
                // detail button to rename the group.
                cell.accessoryType = (currentFilterID == group.id)
                    ? .checkmark : .detailDisclosureButton
            } else {
                cell.accessoryType = (currentTabGroupID == group.id)
                    ? .checkmark : .none
            }
        }
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(
        _ tableView: UITableView, didSelectRowAt indexPath: IndexPath
    ) {
        tableView.deselectRow(at: indexPath, animated: true)
        let groupID: String? = indexPath.row == 0
            ? nil : groups[indexPath.row - 1].id
        if indexPath.section == 0 {
            onFilterSelected?(groupID)
        } else {
            onAssignCurrentTab?(groupID)
        }
        dismiss(animated: true)
    }

    override func tableView(
        _ tableView: UITableView,
        accessoryButtonTappedForRowWith indexPath: IndexPath
    ) {
        guard indexPath.section == 0, indexPath.row > 0 else { return }
        let group = groups[indexPath.row - 1]
        let alert = UIAlertController(
            title: "Rename Group", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.text = group.name }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Save", style: .default) { [weak self] _ in
            guard let self = self else { return }
            let name = alert.textFields?.first?.text?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else { return }
            var current = CPULONStore.shared.tabGroups
            if let index = current.firstIndex(where: { $0.id == group.id }) {
                current[index].name = name
                CPULONStore.shared.tabGroups = current
            }
            self.tableView.reloadData()
            self.onGroupsChanged?()
        })
        present(alert, animated: true)
    }

    override func tableView(
        _ tableView: UITableView,
        commit editingStyle: UITableViewCell.EditingStyle,
        forRowAt indexPath: IndexPath
    ) {
        guard editingStyle == .delete,
              indexPath.section == 0, indexPath.row > 0 else { return }
        let group = groups[indexPath.row - 1]
        CPULONStore.shared.tabGroups = CPULONStore.shared.tabGroups.filter {
            $0.id != group.id
        }
        // Both sections list the groups, so reload the whole table.
        tableView.reloadData()
        onGroupDeleted?(group.id)
        onGroupsChanged?()
    }
}

// MARK: - Sessions

final class CPULONSessionsViewController: UITableViewController {

    /// The tabs currently open, for saving as a session.
    var currentTabs: [(title: String, url: String)] = []
    var onRestore: ((CPULONSession) -> Void)?

    private var sessions: [CPULONSession] { CPULONStore.shared.sessions }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Sessions"
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done, target: self, action: #selector(done))
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "Save", style: .plain, target: self, action: #selector(saveCurrent))
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
    }

    @objc private func done() {
        dismiss(animated: true)
    }

    @objc private func saveCurrent() {
        guard !currentTabs.isEmpty else { return }
        let alert = UIAlertController(
            title: "Save Session",
            message: "\(currentTabs.count) open tab(s) will be saved.",
            preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "Session name" }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Save", style: .default) { [weak self] _ in
            guard let self = self else { return }
            let name = alert.textFields?.first?.text?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else { return }
            CPULONStore.shared.saveSession(name: name, tabs: self.currentTabs)
            self.tableView.reloadData()
        })
        present(alert, animated: true)
    }

    override func tableView(
        _ tableView: UITableView, numberOfRowsInSection section: Int
    ) -> Int {
        sessions.count
    }

    override func tableView(
        _ tableView: UITableView, cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        let session = sessions[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = session.name
        content.secondaryText = "\(session.urls.count) tabs • " +
            CPULONSessionsViewController.dateFormatter.string(from: session.date)
        content.secondaryTextProperties.color = .secondaryLabel
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(
        _ tableView: UITableView, didSelectRowAt indexPath: IndexPath
    ) {
        tableView.deselectRow(at: indexPath, animated: true)
        let session = sessions[indexPath.row]
        dismiss(animated: true) { [weak self] in
            self?.onRestore?(session)
        }
    }

    override func tableView(
        _ tableView: UITableView,
        commit editingStyle: UITableViewCell.EditingStyle,
        forRowAt indexPath: IndexPath
    ) {
        guard editingStyle == .delete else { return }
        CPULONStore.shared.removeSession(id: sessions[indexPath.row].id)
        tableView.deleteRows(at: [indexPath], with: .automatic)
    }

    override func tableView(
        _ tableView: UITableView, titleForFooterInSection section: Int
    ) -> String? {
        sessions.isEmpty
            ? "No saved sessions yet. Open some tabs, then tap Save."
            : nil
    }
}

// MARK: - Page notes

final class CPULONNotesViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {

    var currentURL: String = ""
    var currentTitle: String = ""
    var onOpenURL: ((String) -> Void)?

    private let hintLabel = UILabel()
    private let textView = UITextView()
    private let tableView = UITableView()

    private var notes: [CPULONNote] { CPULONStore.shared.notes }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Notes"
        view.backgroundColor = .systemBackground
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done, target: self, action: #selector(done))
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "Save", style: .done, target: self, action: #selector(saveNote))

        hintLabel.text = currentTitle.isEmpty ? currentURL : currentTitle
        hintLabel.font = .systemFont(ofSize: 13)
        hintLabel.textColor = .secondaryLabel
        hintLabel.numberOfLines = 2
        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hintLabel)

        textView.font = .systemFont(ofSize: 16)
        textView.backgroundColor = .secondarySystemBackground
        textView.layer.cornerRadius = 10
        textView.text = CPULONStore.shared.note(for: currentURL)?.text ?? ""
        textView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(textView)

        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            hintLabel.topAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            hintLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            hintLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            textView.topAnchor.constraint(equalTo: hintLabel.bottomAnchor, constant: 8),
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            textView.heightAnchor.constraint(equalToConstant: 140),
            tableView.topAnchor.constraint(equalTo: textView.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
    }

    @objc private func done() {
        dismiss(animated: true)
    }

    @objc private func saveNote() {
        guard !currentURL.isEmpty else {
            showAlert(title: "Notes", message: "Open a page first to attach a note to it.")
            return
        }
        let text = textView.text.trimmingCharacters(in: .whitespacesAndNewlines)
        CPULONStore.shared.upsertNote(url: currentURL, title: currentTitle, text: text)
        textView.resignFirstResponder()
        tableView.reloadData()
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    func tableView(
        _ tableView: UITableView, numberOfRowsInSection section: Int
    ) -> Int {
        notes.count
    }

    func tableView(
        _ tableView: UITableView, cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        let note = notes[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = note.title.isEmpty ? note.url : note.title
        content.secondaryText = note.text
        content.secondaryTextProperties.color = .secondaryLabel
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(
        _ tableView: UITableView, didSelectRowAt indexPath: IndexPath
    ) {
        tableView.deselectRow(at: indexPath, animated: true)
        let url = notes[indexPath.row].url
        dismiss(animated: true) { [weak self] in
            self?.onOpenURL?(url)
        }
    }

    func tableView(
        _ tableView: UITableView,
        commit editingStyle: UITableViewCell.EditingStyle,
        forRowAt indexPath: IndexPath
    ) {
        guard editingStyle == .delete else { return }
        CPULONStore.shared.removeNote(id: notes[indexPath.row].id)
        tableView.deleteRows(at: [indexPath], with: .automatic)
    }
}

// MARK: - Custom search shortcuts

final class CPULONShortcutsViewController: UITableViewController {

    private var shortcuts: [CPULONSearchShortcut] {
        CPULONSettings.shared.searchShortcuts
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Search Shortcuts"
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done, target: self, action: #selector(done))
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .add, target: self, action: #selector(addShortcut))
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
    }

    @objc private func done() {
        dismiss(animated: true)
    }

    @objc private func addShortcut() {
        let alert = UIAlertController(
            title: "New Shortcut",
            message: "Type a prefix, then a search. Example: g cats searches "
                + "Google for cats. The URL must contain {q} where the search goes.",
            preferredStyle: .alert)
        alert.addTextField {
            $0.placeholder = "Prefix (e.g. g)"
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        }
        alert.addTextField { $0.placeholder = "Name (e.g. Google)" }
        alert.addTextField {
            $0.placeholder = "URL with {q}"
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
            $0.keyboardType = .URL
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Add", style: .default) { [weak self] _ in
            guard let self = self else { return }
            let fields = alert.textFields ?? []
            let prefix = fields.count > 0
                ? (fields[0].text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let name = fields.count > 1
                ? (fields[1].text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let template = fields.count > 2
                ? (fields[2].text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let testURL = template.replacingOccurrences(of: "{q}", with: "test")
            guard !prefix.isEmpty, !prefix.contains(" "), !name.isEmpty,
                  template.contains("{q}"), URL(string: testURL) != nil else {
                self.showInvalidAlert()
                return
            }
            var current = CPULONSettings.shared.searchShortcuts
            // A prefix can only mean one thing: replace any existing one.
            current.removeAll(where: { $0.prefix == prefix })
            current.append(CPULONSearchShortcut(
                prefix: prefix, name: name, urlTemplate: template))
            CPULONSettings.shared.searchShortcuts = current
            self.tableView.reloadData()
        })
        present(alert, animated: true)
    }

    private func showInvalidAlert() {
        let alert = UIAlertController(
            title: "Check the shortcut",
            message: "The prefix can't contain spaces, and the URL must contain {q}.",
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    override func tableView(
        _ tableView: UITableView, numberOfRowsInSection section: Int
    ) -> Int {
        shortcuts.count
    }

    override func tableView(
        _ tableView: UITableView, cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        let shortcut = shortcuts[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = "\(shortcut.prefix) — \(shortcut.name)"
        content.secondaryText = shortcut.urlTemplate
        content.secondaryTextProperties.color = .secondaryLabel
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(
        _ tableView: UITableView,
        commit editingStyle: UITableViewCell.EditingStyle,
        forRowAt indexPath: IndexPath
    ) {
        guard editingStyle == .delete else { return }
        var current = CPULONSettings.shared.searchShortcuts
        current.remove(at: indexPath.row)
        CPULONSettings.shared.searchShortcuts = current
        tableView.deleteRows(at: [indexPath], with: .automatic)
    }

    override func tableView(
        _ tableView: UITableView, titleForFooterInSection section: Int
    ) -> String? {
        "In the address bar, type a prefix and a space, then your search. Example: g cats"
    }
}
