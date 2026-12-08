import UIKit
import WebKit

/// CPULON skeleton: a single full-screen WKWebView.
/// Features (tabs, bookmarks, history, Lite Mode, AI, games, …) come later.
class ViewController: UIViewController, WKNavigationDelegate {

    private var webView: WKWebView!

    override func loadView() {
        let config = WKWebViewConfiguration()
        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        view = webView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        if let url = URL(string: "https://duckduckgo.com") {
            webView.load(URLRequest(url: url))
        }
    }
}
