import HybridBridgeCore
import HybridBridgeWebKit
import UIKit

@MainActor
final class ViewController: UIViewController {
    private let webView: HybridBridgeWebView
    private let eventButton = UIButton(type: .system)

    init() {
        let configuration = HybridBridgeConfiguration(
            allowedHosts: [],
            debugLoggingEnabled: true,
            allowsFileURLs: true,
            nonceMode: .requiredForSensitiveHandlers
        )
        self.webView = HybridBridgeWebView(bridgeConfiguration: configuration)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) 不支持")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "HybridBridgeKit"
        view.backgroundColor = .systemBackground

        configureNativeButton()
        configureWebView()
        registerHandlers()
        loadLocalHTML()
    }

    private func configureNativeButton() {
        eventButton.setTitle("原生发送事件", for: .normal)
        eventButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        eventButton.backgroundColor = .systemBlue
        eventButton.tintColor = .white
        eventButton.layer.cornerRadius = 8
        eventButton.addTarget(self, action: #selector(sendNativeEvent), for: .touchUpInside)
        eventButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(eventButton)

        NSLayoutConstraint.activate([
            eventButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            eventButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            eventButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            eventButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    private func configureWebView() {
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)

        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: eventButton.bottomAnchor, constant: 12),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func registerHandlers() {
        webView.register(name: "device.info") { _, completion in
            completion(.success(.object([
                "platform": .string("iOS"),
                "minimum": .string("13.0"),
                "bridge": .string("HybridBridgeKit")
            ])))
        }

        webView.registerAsync(name: "echo") { request in
            request.params
        }

        webView.registerSensitiveAsync(name: "auth.demo", trustPolicy: nil) { _ in
            .object([
                "tokenPreview": .string("demo-token-redacted"),
                "note": .string("示例不返回真实 token，生产建议由原生代理请求后端")
            ])
        }
    }

    private func loadLocalHTML() {
        guard let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "WebContent") else {
            assertionFailure("缺少 WebContent/index.html")
            return
        }

        webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }

    @objc
    private func sendNativeEvent() {
        webView.emit(event: "native.event", payload: .object([
            "message": .string("来自原生按钮的事件"),
            "timestamp": .number(Date().timeIntervalSince1970)
        ]))

        Task { [webView] in
            do {
                let result = try await webView.callJavaScript(
                    method: "web.info",
                    params: .object([
                        "message": .string("原生正在调用网页 handler"),
                        "timestamp": .number(Date().timeIntervalSince1970)
                    ])
                )
                print("网页 RPC 返回：\(result)")
            } catch {
                print("网页 RPC 失败：\(error)")
            }
        }
    }
}
