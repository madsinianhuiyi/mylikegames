import Cocoa
import WebKit

// Use the original site UI. WebKit handles cookies in an ephemeral session.
// No JavaScript is injected and nothing is downloaded until the user acts.
final class DownloadPage: NSObject, NSWindowDelegate, WKUIDelegate, WKNavigationDelegate, WKDownloadDelegate {
  private let page: URL
  private let folder: URL
  private let mode: String
  private let hint: String
  private let panel = NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .resizable],
                              backing: .buffered, defer: false)
  private let status = NSTextField(wrappingLabelWithString: "")
  private let web: WKWebView
  private var complete: ((Bool, String?) -> Void)?
  private var active: [ObjectIdentifier: (WKDownload, String)] = [:]
  private var received = Set<String>()
  private var timer: Timer?

  init?(_ args: [String:String]) {
    guard let url = args["url"].flatMap(URL.init(string:)), url.scheme == "https",
          let host = url.host, let kind = args["mode"], let dest = args["folder"],
          kind == "arcade" ? host == "www.mamedev.org" : host.hasSuffix(".itch.io") else { return nil }
    let root = URL(fileURLWithPath: dest, isDirectory: true).standardizedFileURL
    guard root.lastPathComponent.hasPrefix("site-"),
          root.deletingLastPathComponent().lastPathComponent == "downloads" else { return nil }
    page = url
    folder = root
    mode = kind
    hint = args["hint"] ?? ""
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    web = WKWebView(frame: .zero, configuration: config)
    super.init()
  }

  func show(over owner: NSWindow, completion: @escaping (Bool, String?) -> Void) {
    complete = completion
    panel.title = "原站下载 · " + (page.host ?? "")
    panel.delegate = self
    panel.isReleasedWhenClosed = false
    panel.setContentSize(NSSize(width: min(960,owner.frame.width),height: min(720,owner.frame.height-35)))
    web.navigationDelegate = self
    web.uiDelegate = self
    let cancel = NSButton(title: "取消", target: self, action: #selector(stop))
    cancel.keyEquivalent = "\u{1b}"
    status.stringValue = hint
    let content = panel.contentView!
    for view in [status, cancel, web] as [NSView] {
      view.translatesAutoresizingMaskIntoConstraints = false
      content.addSubview(view)
    }
    NSLayoutConstraint.activate([
      cancel.topAnchor.constraint(equalTo: content.topAnchor,constant: 12),
      cancel.trailingAnchor.constraint(equalTo: content.trailingAnchor,constant: -14),
      status.leadingAnchor.constraint(equalTo: content.leadingAnchor,constant: 16),
      status.trailingAnchor.constraint(equalTo: cancel.leadingAnchor,constant: -12),
      status.topAnchor.constraint(equalTo: content.topAnchor,constant: 14),
      web.topAnchor.constraint(greaterThanOrEqualTo: status.bottomAnchor,constant: 12),
      web.topAnchor.constraint(greaterThanOrEqualTo: cancel.bottomAnchor,constant: 10),
      web.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      web.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      web.bottomAnchor.constraint(equalTo: content.bottomAnchor)
    ])
    let top = web.topAnchor.constraint(equalTo: content.topAnchor,constant: 54)
    top.priority = .defaultHigh
    top.isActive = true
    owner.beginSheet(panel)
    web.load(URLRequest(url: page,timeoutInterval: 30))
    timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in self?.progress() }
  }

  private func finish(_ success: Bool, _ reason: String? = nil) {
    guard let callback = complete else { return }
    complete = nil
    timer?.invalidate()
    for (job, _) in active.values { job.cancel(nil) }
    active.removeAll()
    web.stopLoading()
    web.uiDelegate = nil
    web.navigationDelegate = nil
    panel.sheetParent?.endSheet(panel)
    callback(success,reason)
  }

  @objc private func stop() { finish(false) }
  func windowShouldClose(_ sender: NSWindow) -> Bool { stop(); return false }

  private func allowed(_ url: URL?) -> Bool {
    guard let url = url, url.scheme == "https", url.user == nil, url.port == nil,
          let host = url.host else { return false }
    if mode == "arcade" { return host == "www.mamedev.org" || host == "mamedev.org" }
    return host == page.host || host == "itch.io" || host.hasSuffix(".itch.zone")
        || host.hasSuffix(".hwcdn.net") || host.hasSuffix(".itch.io")
  }

  func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction,
               decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    if action.targetFrame?.isMainFrame == false { decisionHandler(.allow); return }
    guard allowed(action.request.url) else { decisionHandler(.cancel); return }
    if action.targetFrame == nil {
      decisionHandler(.cancel)
      view.load(action.request)
    } else {
      decisionHandler(action.shouldPerformDownload ? .download : .allow)
    }
  }

  func webView(_ view: WKWebView, decidePolicyFor response: WKNavigationResponse,
               decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
    let name = response.response.suggestedFilename ?? ""
    let file = ["zip","cue","bin"].contains((name as NSString).pathExtension.lowercased())
    if !response.canShowMIMEType || file {
      decisionHandler(allowed(response.response.url) ? .download : .cancel)
    } else { decisionHandler(.allow) }
  }

  func webView(_ view: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
    download.delegate = self
  }
  func webView(_ view: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
    download.delegate = self
  }
  func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
    let e = error as NSError
    if e.code != NSURLErrorCancelled && !(e.domain == "WebKitErrorDomain" && e.code == 102) {
      finish(false,"原站暂时无法访问，请重试或用外部浏览器打开。")
    }
  }
  func webView(_ view: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
               initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
    status.stringValue = mode == "arcade" ? hint : String(message.prefix(120))
    completionHandler()
  }

  private var limit: Int64 { (mode == "arcade" ? 16 : 256) * 1024 * 1024 }
  private func progress() {
    guard !active.isEmpty else { return }
    let amount = active.values.reduce(Int64(0)) { $0 + $1.0.progress.completedUnitCount }
    if amount > limit { finish(false,"文件超过容量限制。"); return }
    status.stringValue = "正在下载 · " + ByteCountFormatter.string(fromByteCount: amount,countStyle: .file)
  }

  func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                suggestedFilename name: String, completionHandler: @escaping (URL?) -> Void) {
    let ext = (name as NSString).pathExtension.lowercased()
    let valid = mode == "pair" ? ["bin","cue"].contains(ext) : ext == "zip"
    guard complete != nil, allowed(response.url), valid,
          response.expectedContentLength <= limit, !received.contains(ext),
          !active.values.contains(where: { $0.1 == ext }),
          name == (name as NSString).lastPathComponent, !name.contains("\\"), !name.contains(":") else {
      completionHandler(nil)
      status.stringValue = "请选择对应的游戏文件。" + hint
      return
    }
    active[ObjectIdentifier(download)] = (download,ext)
    completionHandler(folder.appendingPathComponent(mode == "pair" ? name : "source.zip"))
  }

  func downloadDidFinish(_ download: WKDownload) {
    guard let (_, ext) = active.removeValue(forKey:ObjectIdentifier(download)) else { return }
    received.insert(ext)
    if mode != "pair" || received.count == 2 { finish(true) }
    else { status.stringValue = "已收到 " + ext.uppercased() + "，请继续下载另一个文件。" }
  }
  func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
    if active[ObjectIdentifier(download)] != nil { finish(false,"下载中断，请重试。") }
  }
}
