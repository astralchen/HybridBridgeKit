import Foundation
@preconcurrency import WebKit
import HybridBridgeCore
import HybridBridgeJavaScript

#if canImport(UIKit)
@preconcurrency import UIKit
#endif

/// 注入到 `WKWebView` 的 Cookie 配置。
///
/// 示例：
///
/// ```swift
/// let cookie = HybridBridgeCookie(
///     name: "session",
///     value: "token",
///     domain: "example.com",
///     isSecure: true
/// )
/// ```
public struct HybridBridgeCookie: Sendable, Codable, Equatable {
    public var name: String
    public var value: String
    public var domain: String
    public var path: String
    public var isSecure: Bool
    public var expires: Date?

    public init(
        name: String,
        value: String,
        domain: String,
        path: String = "/",
        isSecure: Bool = true,
        expires: Date? = nil
    ) {
        self.name = name
        self.value = value
        self.domain = domain
        self.path = path
        self.isSecure = isSecure
        self.expires = expires
    }

    public func makeHTTPCookie() -> HTTPCookie? {
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: name,
            .value: value,
            .domain: domain,
            .path: path
        ]

        if isSecure {
            properties[.secure] = "TRUE"
        }

        if let expires {
            properties[.expires] = expires
        }

        return HTTPCookie(properties: properties)
    }
}

/// `HybridBridgeWebView` 的轻量加载状态。
///
/// 该状态只描述 WebView 导航生命周期，便于宿主页面展示加载 UI 或记录日志。
public enum HybridBridgeLoadingState: Sendable, Equatable {
    case idle
    case provisionalNavigationStarted
    case committed
    case finished
    case failed(String)
    case cancelled

    public var isLoading: Bool {
        switch self {
        case .provisionalNavigationStarted, .committed:
            return true
        case .idle, .finished, .failed, .cancelled:
            return false
        }
    }
}

/// 额外注入到 `WKWebView` 的用户脚本配置。
///
/// 示例：
///
/// ```swift
/// let script = HybridBridgeUserScript(
///     source: "window.appVersion = '1.0.0';",
///     injectionTime: .atDocumentStart,
///     forMainFrameOnly: true
/// )
/// ```
public struct HybridBridgeUserScript: Sendable, Codable, Equatable {
    public enum InjectionTime: String, Sendable, Codable, Equatable {
        case atDocumentStart
        case atDocumentEnd

        var webKitValue: WKUserScriptInjectionTime {
            switch self {
            case .atDocumentStart:
                return .atDocumentStart
            case .atDocumentEnd:
                return .atDocumentEnd
            }
        }
    }

    public var source: String
    public var injectionTime: InjectionTime
    public var forMainFrameOnly: Bool

    public init(
        source: String,
        injectionTime: InjectionTime = .atDocumentStart,
        forMainFrameOnly: Bool = false
    ) {
        self.source = source
        self.injectionTime = injectionTime
        self.forMainFrameOnly = forMainFrameOnly
    }
}

/// Hybrid bridge 的主配置入口。
///
/// 默认配置偏安全：不允许任何网络 host，阻止 `javascript` 和 `data` scheme，
/// 不允许 `file` URL。生产环境应显式声明允许访问的 host。
///
/// 示例：
///
/// ```swift
/// let configuration = HybridBridgeConfiguration(
///     allowedHosts: ["example.com", "m.example.com"],
///     blockedSchemes: ["javascript", "data"],
///     timeout: 20,
///     debugLoggingEnabled: true,
///     autoInjectJavaScript: true,
///     customUserAgent: "HybridBridgeExample/1.0",
///     cookies: [
///         HybridBridgeCookie(
///             name: "session",
///             value: "token",
///             domain: "example.com"
///         )
///     ],
///     extraUserScripts: [
///         HybridBridgeUserScript(source: "window.appName = 'Demo';")
///     ]
/// )
/// ```
public struct HybridBridgeConfiguration: Sendable, Equatable {
    public var allowedHosts: Set<String>
    public var blockedSchemes: Set<String>
    public var timeout: TimeInterval
    public var debugLoggingEnabled: Bool
    public var autoInjectJavaScript: Bool
    public var customUserAgent: String?
    public var cookies: [HybridBridgeCookie]
    public var extraUserScripts: [HybridBridgeUserScript]
    public var allowsFileURLs: Bool
    public var defaultTrustPolicy: HybridBridgePageTrustPolicy
    public var defaultHandlerPolicy: HybridBridgeHandlerPolicy
    public var maxMessageBytes: Int
    public var allowedMethodPattern: String
    public var reservedMethodPrefixes: Set<String>
    public var nonceMode: HybridBridgeNonceMode

    public init(
        allowedHosts: Set<String> = [],
        blockedSchemes: Set<String> = ["javascript", "data"],
        timeout: TimeInterval = 30,
        debugLoggingEnabled: Bool = false,
        autoInjectJavaScript: Bool = true,
        customUserAgent: String? = nil,
        cookies: [HybridBridgeCookie] = [],
        extraUserScripts: [HybridBridgeUserScript] = [],
        allowsFileURLs: Bool = false,
        defaultTrustPolicy: HybridBridgePageTrustPolicy? = nil,
        defaultHandlerPolicy: HybridBridgeHandlerPolicy = HybridBridgeHandlerPolicy(),
        maxMessageBytes: Int = 64 * 1024,
        allowedMethodPattern: String = "^[A-Za-z0-9._-]{1,80}$",
        reservedMethodPrefixes: Set<String> = ["__HybridBridge", "webkit.", "internal."],
        nonceMode: HybridBridgeNonceMode = .disabled
    ) {
        self.allowedHosts = allowedHosts
        self.blockedSchemes = Set(blockedSchemes.map { $0.lowercased() })
        self.timeout = timeout
        self.debugLoggingEnabled = debugLoggingEnabled
        self.autoInjectJavaScript = autoInjectJavaScript
        self.customUserAgent = customUserAgent
        self.cookies = cookies
        self.extraUserScripts = extraUserScripts
        self.allowsFileURLs = allowsFileURLs
        self.defaultTrustPolicy = defaultTrustPolicy ?? HybridBridgePageTrustPolicy(
            allowedSchemes: ["https"],
            exactHosts: allowedHosts,
            allowsFileURLs: allowsFileURLs
        )
        self.defaultHandlerPolicy = defaultHandlerPolicy
        self.maxMessageBytes = maxMessageBytes
        self.allowedMethodPattern = allowedMethodPattern
        self.reservedMethodPrefixes = reservedMethodPrefixes
        self.nonceMode = nonceMode
    }
}

/// WebView 导航策略判断结果。
public enum NavigationPolicy: Sendable, Equatable {
    case allow
    case cancel
}

/// 根据 `HybridBridgeConfiguration` 判断 URL 是否允许加载。
///
/// 示例：
///
/// ```swift
/// let evaluator = NavigationPolicyEvaluator(
///     configuration: HybridBridgeConfiguration(allowedHosts: ["example.com"])
/// )
/// let policy = evaluator.decision(for: URL(string: "https://example.com")!)
/// ```
public struct NavigationPolicyEvaluator: Sendable {
    public var configuration: HybridBridgeConfiguration

    public init(configuration: HybridBridgeConfiguration) {
        self.configuration = configuration
    }

    public func decision(for url: URL) -> NavigationPolicy {
        guard let scheme = url.scheme?.lowercased() else {
            return .cancel
        }

        if configuration.blockedSchemes.contains(scheme) {
            return .cancel
        }

        if scheme == "file" {
            return configuration.allowsFileURLs ? .allow : .cancel
        }

        guard scheme == "http" || scheme == "https" else {
            return .cancel
        }

        guard let host = url.host?.lowercased() else {
            return .cancel
        }

        return configuration.allowedHosts.contains(host) ? .allow : .cancel
    }
}

/// 根据配置生成 WebKit 可注入脚本。
///
/// 当 `autoInjectJavaScript` 为 `true` 时，工厂会把内置 bridge 脚本放在首位，
/// 并使用配置中的 `timeout` 生成 H5 侧超时时间。
public struct HybridBridgeUserScriptFactory: Sendable {
    public static func makeUserScripts(configuration: HybridBridgeConfiguration) -> [HybridBridgeUserScript] {
        var scripts = configuration.extraUserScripts
        if configuration.autoInjectJavaScript {
            let timeoutMilliseconds = Int(max(configuration.timeout, 0) * 1_000)
            scripts.insert(
                HybridBridgeUserScript(
                    source: HybridBridgeJavaScript.makeSource(timeoutMilliseconds: timeoutMilliseconds)
                ),
                at: 0
            )
        }
        return scripts
    }

    @MainActor
    public static func makeWKUserScripts(configuration: HybridBridgeConfiguration) -> [WKUserScript] {
        makeUserScripts(configuration: configuration).map { script in
            WKUserScript(
                source: script.source,
                injectionTime: script.injectionTime.webKitValue,
                forMainFrameOnly: script.forMainFrameOnly
            )
        }
    }
}

/// 轻量调试日志工具。
///
/// 日志默认关闭；开启后只记录调用链路和状态，不输出完整敏感 payload。
///
/// 示例：
///
/// ```swift
/// let logger = HybridBridgeLogger(isEnabled: true)
/// logger.log(.callStarted(method: "web.info", id: "hb-1"))
/// ```
public struct HybridBridgeLogger: Sendable {
    public var isEnabled: Bool

    public init(isEnabled: Bool = false) {
        self.isEnabled = isEnabled
    }

    public func redactedPayloadDescription(method: String, id: String) -> String {
        "HybridBridge method=\(method) id=\(id) payload=<redacted>"
    }

    public static func redactedURLString(_ url: URL) -> String {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.query = nil
        components?.fragment = nil
        return components?.string ?? url.absoluteString
    }

    public func message(for event: HybridBridgeLogEvent) -> String? {
        guard isEnabled else {
            return nil
        }

        switch event {
        case let .receivedMessage(method, id):
            return "HybridBridge receivedMessage method=\(method) id=\(id) payload=<redacted>"
        case let .invalidMessage(reason):
            return "HybridBridge invalidMessage reason=\(reason) payload=<redacted>"
        case let .sentResponse(id, hasError):
            return "HybridBridge sentResponse id=\(id) hasError=\(hasError) payload=<redacted>"
        case let .lateResponseIgnored(id):
            return "HybridBridge lateResponseIgnored id=\(id) payload=<redacted>"
        case let .pendingRequestsCancelled(reason):
            return "HybridBridge pendingRequestsCancelled reason=\(reason) payload=<redacted>"
        case let .handlerRegistered(name, didOverride):
            return "HybridBridge handlerRegistered name=\(name) didOverride=\(didOverride) payload=<redacted>"
        case let .handlerOverridden(name):
            return "HybridBridge handlerOverridden name=\(name) payload=<redacted>"
        case let .handlerUnregistered(name):
            return "HybridBridge handlerUnregistered name=\(name) payload=<redacted>"
        case let .callStarted(method, id):
            return "HybridBridge callStarted method=\(method) id=\(id) payload=<redacted>"
        case let .responseReceived(id, hasError):
            return "HybridBridge responseReceived id=\(id) hasError=\(hasError) payload=<redacted>"
        case let .requestTimedOut(id):
            return "HybridBridge requestTimedOut id=\(id) payload=<redacted>"
        case let .requestCancelled(id, reason):
            return "HybridBridge requestCancelled id=\(id) reason=\(reason) payload=<redacted>"
        case let .navigationAllowed(url):
            return "HybridBridge navigationAllowed url=\(Self.redactedURLString(url))"
        case let .navigationBlocked(url):
            return "HybridBridge navigationBlocked url=\(Self.redactedURLString(url))"
        case let .javaScriptEvaluationFailed(message):
            return "HybridBridge javaScriptEvaluationFailed message=\(message)"
        case let .securityRejected(code, method, id, url, bytes):
            let urlText = url.map(Self.redactedURLString) ?? "unknown"
            let bytesText = bytes.map(String.init) ?? "unknown"
            return "HybridBridge securityRejected code=\(code) method=\(method) id=\(id) url=\(urlText) bytes=\(bytesText) payload=<redacted>"
        case let .loadingStateChanged(state):
            return "HybridBridge loadingStateChanged state=\(state)"
        case let .cookieApplied(name, domain):
            return "HybridBridge cookieApplied name=\(name) domain=\(domain) value=<redacted>"
        case let .lifecycle(message):
            return "HybridBridge lifecycle message=\(message)"
        }
    }

    public func log(_ event: HybridBridgeLogEvent) {
        guard let message = message(for: event) else {
            return
        }
        print(message)
    }
}

/// bridge 可观测事件。
///
/// 事件用于 debug 日志和测试断言，payload 内容会在日志中脱敏。
public enum HybridBridgeLogEvent: Sendable, Equatable {
    case receivedMessage(method: String, id: String)
    case invalidMessage(reason: String)
    case sentResponse(id: String, hasError: Bool)
    case lateResponseIgnored(id: String)
    case pendingRequestsCancelled(reason: String)
    case handlerRegistered(name: String, didOverride: Bool)
    case handlerOverridden(name: String)
    case handlerUnregistered(name: String)
    case callStarted(method: String, id: String)
    case responseReceived(id: String, hasError: Bool)
    case requestTimedOut(id: String)
    case requestCancelled(id: String, reason: String)
    case navigationAllowed(URL)
    case navigationBlocked(URL)
    case javaScriptEvaluationFailed(String)
    case securityRejected(code: String, method: String, id: String, url: URL?, bytes: Int?)
    case loadingStateChanged(HybridBridgeLoadingState)
    case cookieApplied(name: String, domain: String)
    case lifecycle(String)
}

/// 弱引用脚本消息代理。
///
/// `WKUserContentController` 会强持有 message handler，直接传入 WebView 容器
/// 容易形成循环引用。该代理只弱持有真实 delegate，用于安全释放。
@MainActor
public final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    private weak var delegate: (any WKScriptMessageHandler)?

    public init(delegate: (any WKScriptMessageHandler)?) {
        self.delegate = delegate
        super.init()
    }

    public func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

/// 生产级 Web 容器。
///
/// `HybridBridgeWebView` 封装 `WKWebView`、脚本注入、导航策略、Cookie、UA、
/// message handler 生命周期，以及 Swift 与 H5 的双向 RPC。
///
/// 所有 WebKit 操作都隔离在主 actor 上；handler 路由和 pending request
/// 由 actor 管理，满足 Swift 6 严格并发检查。
///
/// 示例：
///
/// ```swift
/// let configuration = HybridBridgeConfiguration(
///     allowedHosts: ["example.com"],
///     timeout: 15,
///     debugLoggingEnabled: true
/// )
///
/// let webView = HybridBridgeWebView(bridgeConfiguration: configuration)
///
/// webView.register(name: "device.info") { request, completion in
///     completion(.success(.object([
///         "system": .string("iOS"),
///         "params": request.params
///     ])))
/// }
///
/// webView.registerAsync(name: "echo") { request in
///     request.params
/// }
/// ```
@MainActor
public final class HybridBridgeWebView: WKWebView, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    /// WebKit script message handler 名称。
    ///
    /// H5 脚本会通过 `window.webkit.messageHandlers.HybridBridge.postMessage`
    /// 与原生通信。
    public nonisolated static let messageHandlerName = "HybridBridge"

    /// 创建 WebView 时使用的 bridge 配置。
    public let bridgeConfiguration: HybridBridgeConfiguration

    /// 原生 handler 路由表。
    public let router: BridgeRouter

    /// 原生调用网页时使用的 pending request 管理器。
    public let callbackManager: BridgeCallbackManager

    /// 当前页面 session id。主 frame 开始导航时会轮换。
    public private(set) var pageSessionID: String

    /// 当前页面 session nonce。nonce 模式关闭时仍会生成，但不会强制校验。
    public private(set) var pageNonce: String

    /// 当前加载状态。
    public private(set) var loadingState: HybridBridgeLoadingState = .idle {
        didSet {
            logger.log(.loadingStateChanged(loadingState))
        }
    }

    private let policyEvaluator: NavigationPolicyEvaluator
    private let logger: HybridBridgeLogger
    private let userContentControllerBox: UserContentControllerBox
    private let rateLimiter: HybridBridgeRateLimiter
    private var weakMessageHandler: WeakScriptMessageHandler?

    /// 创建 bridge WebView。
    ///
    /// - Parameters:
    ///   - bridgeConfiguration: 安全策略、超时、Cookie、UA 和脚本注入配置。
    ///   - router: 原生 handler 路由表，默认创建独立实例。
    ///   - callbackManager: native-to-web pending request 管理器，默认创建独立实例。
    ///
    /// 示例：
    ///
    /// ```swift
    /// let webView = HybridBridgeWebView(
    ///     bridgeConfiguration: HybridBridgeConfiguration(
    ///         allowedHosts: ["example.com"],
    ///         debugLoggingEnabled: true
    ///     )
    /// )
    /// webView.load(URLRequest(url: URL(string: "https://example.com")!))
    /// ```
    public init(
        bridgeConfiguration: HybridBridgeConfiguration = HybridBridgeConfiguration(),
        router: BridgeRouter = BridgeRouter(),
        callbackManager: BridgeCallbackManager = BridgeCallbackManager()
    ) {
        self.bridgeConfiguration = bridgeConfiguration
        self.router = router
        self.callbackManager = callbackManager
        self.pageSessionID = Self.makeSessionToken(prefix: "hbs")
        self.pageNonce = Self.makeSessionToken(prefix: "hbn")
        self.policyEvaluator = NavigationPolicyEvaluator(configuration: bridgeConfiguration)
        self.logger = HybridBridgeLogger(isEnabled: bridgeConfiguration.debugLoggingEnabled)
        self.rateLimiter = HybridBridgeRateLimiter()

        let webConfiguration = WKWebViewConfiguration()
        let userContentController = WKUserContentController()
        for script in HybridBridgeUserScriptFactory.makeWKUserScripts(configuration: bridgeConfiguration) {
            userContentController.addUserScript(script)
        }
        webConfiguration.userContentController = userContentController
        Self.applyCookies(
            bridgeConfiguration.cookies,
            to: webConfiguration.websiteDataStore.httpCookieStore,
            logger: logger
        )
        self.userContentControllerBox = UserContentControllerBox(userContentController)

        super.init(frame: .zero, configuration: webConfiguration)

        let proxy = WeakScriptMessageHandler(delegate: self)
        weakMessageHandler = proxy
        userContentController.add(proxy, name: Self.messageHandlerName)
        navigationDelegate = self
        uiDelegate = self
        customUserAgent = bridgeConfiguration.customUserAgent
        logger.log(.lifecycle("HybridBridgeWebView initialized"))
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) 不支持，请使用 init(bridgeConfiguration:router:)")
    }

    deinit {
        let box = userContentControllerBox
        let logger = logger
        let callbackManager = callbackManager
        Task { @MainActor in
            box.userContentController.removeScriptMessageHandler(forName: Self.messageHandlerName)
            box.userContentController.removeAllUserScripts()
            let cancelledCount = await callbackManager.cancelAll(error: .init(
                code: .webViewUnavailable,
                message: "WebView 已释放"
            ))
            if cancelledCount > 0 {
                logger.log(.pendingRequestsCancelled(reason: BridgeError.Code.webViewUnavailable.rawValue))
            }
            logger.log(.lifecycle("HybridBridgeWebView deinitialized"))
        }
    }

    /// 注册闭包形式的原生 handler。
    ///
    /// H5 可通过 `window.HybridBridge.call(name, params)` 调用该 handler。
    /// 同名重复注册会覆盖旧 handler；开启 debug 日志时会记录覆盖事件。
    ///
    /// 示例：
    ///
    /// ```swift
    /// webView.register(name: "device.info") { request, completion in
    ///     completion(.success(.object([
    ///         "systemName": .string(UIDevice.current.systemName),
    ///         "systemVersion": .string(UIDevice.current.systemVersion)
    ///     ])))
    /// }
    /// ```
    public func register(name: String, handler: @escaping BridgeHandler) {
        register(name: name, policy: nil, handler: handler)
    }

    /// 注册带 handler 级安全策略的闭包 handler。
    ///
    /// `policy` 会在业务 handler 执行前参与校验；未通过时请求会直接返回结构化错误。
    public func register(
        name: String,
        policy: HybridBridgeHandlerPolicy?,
        handler: @escaping BridgeHandler
    ) {
        Task { @MainActor in
            let didOverride = await router.register(name: name, policy: policy, handler: handler)
            logger.log(.handlerRegistered(name: name, didOverride: didOverride))
            if didOverride {
                logger.log(.handlerOverridden(name: name))
            }
        }
    }

    /// 注册 async/await 形式的原生 handler。
    ///
    /// 适合 Swift 6 并发代码。handler 返回值会作为 `result` 返回给 H5，
    /// 抛出的 `BridgeError` 会作为 `{ code, message, details }` 返回。
    ///
    /// 示例：
    ///
    /// ```swift
    /// webView.registerAsync(name: "settings.read") { request in
    ///     .object([
    ///         "theme": .string("dark"),
    ///         "request": request.params
    ///     ])
    /// }
    /// ```
    public func registerAsync(name: String, handler: @escaping AsyncBridgeHandler) {
        registerAsync(name: name, policy: nil, handler: handler)
    }

    /// 注册带 handler 级安全策略的 async handler。
    ///
    /// 示例：
    ///
    /// ```swift
    /// webView.registerAsync(
    ///     name: "auth.token",
    ///     policy: .sensitive(trustPolicy: tokenPolicy)
    /// ) { request in
    ///     .object(["token": .string("...")])
    /// }
    /// ```
    public func registerAsync(
        name: String,
        policy: HybridBridgeHandlerPolicy?,
        handler: @escaping AsyncBridgeHandler
    ) {
        Task { @MainActor in
            let didOverride = await router.registerAsync(name: name, policy: policy, handler: handler)
            logger.log(.handlerRegistered(name: name, didOverride: didOverride))
            if didOverride {
                logger.log(.handlerOverridden(name: name))
            }
        }
    }

    /// 注册敏感闭包 handler。
    ///
    /// 该 API 默认启用可信页面、nonce、payload 限制和敏感日志脱敏策略。
    public func registerSensitive(
        name: String,
        trustPolicy: HybridBridgePageTrustPolicy?,
        handler: @escaping BridgeHandler
    ) {
        register(name: name, policy: .sensitive(trustPolicy: trustPolicy), handler: handler)
    }

    /// 注册敏感 async handler。
    ///
    /// 适合 `auth.token`、`user.profile`、`payment.*` 等敏感能力。
    public func registerSensitiveAsync(
        name: String,
        trustPolicy: HybridBridgePageTrustPolicy?,
        handler: @escaping AsyncBridgeHandler
    ) {
        registerAsync(name: name, policy: .sensitive(trustPolicy: trustPolicy), handler: handler)
    }

    /// 移除原生 handler。
    ///
    /// 已经开始派发的请求会继续使用进入请求时捕获的 handler 快照；
    /// 后续新请求将返回 `handlerNotFound`。
    ///
    /// 示例：
    ///
    /// ```swift
    /// webView.unregister(name: "settings.read")
    /// ```
    public func unregister(name: String) {
        Task { @MainActor in
            await router.unregister(name: name)
            logger.log(.handlerUnregistered(name: name))
        }
    }

    /// 向 H5 广播事件。
    ///
    /// H5 通过 `window.HybridBridge.on(event, handler)` 订阅事件。
    /// 该方法只调用固定的 bridge 入口，不执行来自消息体的动态脚本。
    ///
    /// Swift 示例：
    ///
    /// ```swift
    /// webView.emit(
    ///     event: "native.event",
    ///     payload: .object(["scene": .string("foreground")])
    /// )
    /// ```
    ///
    /// H5 示例：
    ///
    /// ```javascript
    /// const off = window.HybridBridge.on('native.event', function (payload) {
    ///   console.log(payload.scene);
    /// });
    /// ```
    public func emit(event: String, payload: JSONValue) {
        evaluateFixedBridgeCall(function: "__HybridBridgeEmitEvent", arguments: [.string(event), payload])
    }

    /// 调用网页注册的 handler，并通过 completion 接收结果。
    ///
    /// 每次调用都会创建独立 request id，并按同一 id 匹配网页响应。
    /// 超时、导航中断、WebView 释放、JS 执行失败和正常响应之间只会产生一个最终结果。
    ///
    /// Swift 示例：
    ///
    /// ```swift
    /// webView.callJavaScript(
    ///     method: "web.info",
    ///     params: .object(["source": .string("native")])
    /// ) { result in
    ///     switch result {
    ///     case let .success(value):
    ///         print(value)
    ///     case let .failure(error):
    ///         print(error.code, error.message)
    ///     }
    /// }
    /// ```
    ///
    /// H5 需要先注册对应 handler：
    ///
    /// ```javascript
    /// window.HybridBridge.register('web.info', function (params) {
    ///   return { title: document.title, params: params };
    /// });
    /// ```
    public func callJavaScript(
        method: String,
        params: JSONValue,
        completion: @escaping @Sendable (Result<JSONValue, BridgeError>) -> Void
    ) {
        Task { @MainActor in
            let logger = logger
            let loggedCompletion: @Sendable (Result<JSONValue, BridgeError>) -> Void = { result in
                switch result {
                case .success:
                    break
                case let .failure(error):
                    if error.code == BridgeError.Code.requestTimedOut.rawValue {
                        logger.log(.requestTimedOut(id: error.details?.bridgeIDDescription ?? "unknown"))
                    } else if error.isCancellationLike {
                        logger.log(.requestCancelled(
                            id: error.details?.bridgeIDDescription ?? "unknown",
                            reason: error.code
                        ))
                    }
                }

                Task { @MainActor in
                    completion(result)
                }
            }
            let request = await callbackManager.makeRequest(
                method: method,
                params: params,
                sessionId: pageSessionID,
                nonce: bridgeConfiguration.nonceMode == .disabled ? nil : pageNonce,
                timeout: bridgeConfiguration.timeout,
                completion: loggedCompletion
            )
            logger.log(.callStarted(method: method, id: request.id))
            let script = nativeToWebCallScript(request: request)
            evaluateJavaScriptCompat(script) { errorMessage in
                self.logger.log(.javaScriptEvaluationFailed(errorMessage))
                Task {
                    let didCancel = await self.callbackManager.cancel(
                        id: request.id,
                        error: .init(
                            code: .javaScriptEvaluationFailed,
                            message: errorMessage
                        )
                    )
                    if !didCancel {
                        await MainActor.run {
                            self.logger.log(.lateResponseIgnored(id: request.id))
                        }
                    }
                }
            }
        }
    }

    /// 调用网页注册的 handler，并以 async/await 接收结果。
    ///
    /// 示例：
    ///
    /// ```swift
    /// Task { @MainActor in
    ///     do {
    ///         let value = try await webView.callJavaScript(
    ///             method: "web.info",
    ///             params: .object(["source": .string("native")])
    ///         )
    ///         print(value)
    ///     } catch let error as BridgeError {
    ///         print(error.code, error.message)
    ///     }
    /// }
    /// ```
    public func callJavaScript(method: String, params: JSONValue) async throws -> JSONValue {
        try await withCheckedThrowingContinuation { continuation in
            callJavaScript(method: method, params: params) { result in
                continuation.resume(with: result)
            }
        }
    }

    public func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        if let rejection = oversizedMessageRejection(from: message.body) {
            logger.log(.invalidMessage(reason: rejection.error?.code ?? "payloadTooLarge"))
            logger.log(.securityRejected(
                code: rejection.error?.code ?? "payloadTooLarge",
                method: extractMessageMethod(from: message.body) ?? "unknown",
                id: rejection.id,
                url: url,
                bytes: encodedMessageByteCount(from: message.body)
            ))
            sendResponse(rejection)
            return
        }

        guard let bridgeMessage = decodeMessage(from: message.body) else {
            logger.log(.invalidMessage(reason: "decode failed"))
            if let id = extractMessageID(from: message.body) {
                sendResponse(.invalidMessage(id: id, reason: "decode failed"))
            }
            return
        }

        switch bridgeMessage {
        case let .request(request):
            let context = requestContext(for: request)
            if let rejection = securityRejection(for: request, context: context) {
                logger.log(.invalidMessage(reason: rejection.error?.code ?? "policyRejected"))
                logger.log(.securityRejected(
                    code: rejection.error?.code ?? "policyRejected",
                    method: request.method,
                    id: request.id,
                    url: context.url,
                    bytes: try? HybridBridgePayloadSizer.encodedByteCount(request.params)
                ))
                sendResponse(rejection)
                return
            }

            logger.log(.receivedMessage(method: request.method, id: request.id))
            Task {
                let policy = (await router.policy(for: request.method))?.merged(withDefault: bridgeConfiguration.defaultHandlerPolicy)
                    ?? bridgeConfiguration.defaultHandlerPolicy
                if let rateLimitPolicy = policy.rateLimitPolicy {
                    let limit = await rateLimiter.checkAndRecord(
                        handlerName: request.method,
                        pageSessionID: context.pageSessionID,
                        policy: rateLimitPolicy
                    )
                    if !limit.isAllowed {
                        let response = BridgeResponse(id: request.id, result: nil, error: limit.error)
                        await MainActor.run {
                            self.logger.log(.invalidMessage(reason: limit.error?.code ?? "rateLimited"))
                            self.logger.log(.securityRejected(
                                code: limit.error?.code ?? "rateLimited",
                                method: request.method,
                                id: request.id,
                                url: context.url,
                                bytes: try? HybridBridgePayloadSizer.encodedByteCount(request.params)
                            ))
                            self.sendResponse(response)
                        }
                        return
                    }
                }

                let response = await router.dispatch(
                    request,
                    context: context,
                    defaultPolicy: bridgeConfiguration.defaultHandlerPolicy
                )
                await MainActor.run {
                    self.sendResponse(response)
                }
            }
        case let .response(response):
            let responseToComplete = securityRejection(for: response) ?? response
            logger.log(.responseReceived(id: response.id, hasError: response.error != nil))
            Task {
                let didComplete = await callbackManager.complete(responseToComplete)
                if !didComplete {
                    await MainActor.run {
                        self.logger.log(.lateResponseIgnored(id: response.id))
                    }
                }
            }
        }
    }

    func securityRejection(for request: BridgeRequest) -> BridgeResponse? {
        securityRejection(for: request, context: requestContext(for: request))
    }

    func securityRejection(for request: BridgeRequest, context: BridgeRequestContext) -> BridgeResponse? {
        let methodValidator = HybridBridgeMethodValidator(
            reservedMethodPrefixes: bridgeConfiguration.reservedMethodPrefixes,
            allowedMethodPattern: bridgeConfiguration.allowedMethodPattern
        )

        if let error = methodValidator.validate(request.method) {
            return BridgeResponse(id: request.id, result: nil, error: error)
        }

        let policy = bridgeConfiguration.defaultHandlerPolicy
        if let error = HybridBridgePayloadSizer.validate(
            request.params,
            kind: "params",
            maxBytes: policy.maxParamsBytes
        ) {
            return BridgeResponse(id: request.id, result: nil, error: error)
        }

        if let sessionId = request.sessionId, sessionId != pageSessionID {
            return BridgeResponse(id: request.id, result: nil, error: .sessionExpired(id: sessionId))
        }

        if bridgeConfiguration.nonceMode == .enabled,
           request.nonce != pageNonce {
            return BridgeResponse(id: request.id, result: nil, error: .invalidNonce())
        }

        if bridgeConfiguration.defaultHandlerPolicy.requiresTrustedPage,
           !context.isTrustedPage {
            return BridgeResponse(id: request.id, result: nil, error: .untrustedPage(context.origin ?? "unknown"))
        }

        return nil
    }

    func securityRejection(for response: BridgeResponse) -> BridgeResponse? {
        guard let result = response.result else {
            return nil
        }

        if let sessionId = response.sessionId, sessionId != pageSessionID {
            return BridgeResponse(id: response.id, result: nil, error: .sessionExpired(id: sessionId))
        }

        if let error = HybridBridgePayloadSizer.validate(
            result,
            kind: "response",
            maxBytes: bridgeConfiguration.defaultHandlerPolicy.maxResponseBytes
        ) {
            return BridgeResponse(id: response.id, result: nil, error: error)
        }

        return nil
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }

        switch policyEvaluator.decision(for: url) {
        case .allow:
            logger.log(.navigationAllowed(url))
            decisionHandler(.allow)
        case .cancel:
            logger.log(.navigationBlocked(url))
            decisionHandler(.cancel)
        }
    }

    public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        rotatePageSession()
        cancelPendingRequests(
            error: .init(
                code: .navigationInterrupted,
                message: "页面导航中断所有待完成的网页请求"
            ),
            reason: BridgeError.Code.navigationInterrupted.rawValue
        )
        loadingState = .provisionalNavigationStarted
    }

    public func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        loadingState = .committed
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loadingState = .finished
        configureJavaScriptSecurity()
    }

    public func webView(
        _ webView: WKWebView,
        didFail navigation: WKNavigation!,
        withError error: Error
    ) {
        loadingState = .failed(error.localizedDescription)
    }

    public func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        loadingState = .failed(error.localizedDescription)
    }

    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loadingState = .failed("Web content process terminated")
        rotatePageSession()
    }

    private func sendResponse(_ response: BridgeResponse) {
        guard let data = try? JSONEncoder().encode(response),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        evaluateJavaScriptCompat("window.__HybridBridgeReceiveResponse(\(json));")
        logger.log(.sentResponse(id: response.id, hasError: response.error != nil))
    }

    private func nativeToWebCallScript(request: BridgeRequest) -> String {
        guard let data = try? JSONEncoder().encode(request),
              let json = String(data: data, encoding: .utf8) else {
            return "window.__HybridBridgeCallFromNative(null);"
        }
        return "window.__HybridBridgeCallFromNative(\(json));"
    }

    private func configureJavaScriptSecurity() {
        let nonceValue: JSONValue = bridgeConfiguration.nonceMode == .disabled ? .null : .string(pageNonce)
        let payload: JSONValue = .object([
            "protocolVersion": .number(1),
            "sessionId": .string(pageSessionID),
            "nonce": nonceValue
        ])
        evaluateFixedBridgeCall(function: "__HybridBridgeConfigureSecurity", arguments: [payload])
    }

    public func requestContext(for request: BridgeRequest) -> BridgeRequestContext {
        requestContext(for: request, pageURL: url)
    }

    public func requestContext(for request: BridgeRequest, pageURL: URL?) -> BridgeRequestContext {
        let trusted = bridgeConfiguration.defaultTrustPolicy.evaluate(pageURL)
        return BridgeRequestContext(
            url: pageURL,
            origin: Self.originDescription(for: pageURL),
            isMainFrame: true,
            pageSessionID: pageSessionID,
            isTrustedPage: trusted,
            userGesture: request.userGesture == true,
            nonce: request.nonce,
            isNonceValid: bridgeConfiguration.nonceMode == .disabled || request.nonce == pageNonce
        )
    }

    private func evaluateFixedBridgeCall(function: String, arguments: [JSONValue]) {
        evaluateJavaScriptCompat(fixedBridgeScript(function: function, arguments: arguments))
    }

    private func evaluateJavaScriptCompat(
        _ script: String,
        onFailure: (@MainActor @Sendable (String) -> Void)? = nil
    ) {
        if #available(iOS 15.0, *) {
            Task { @MainActor [weak self] in
                guard let self else {
                    return
                }
                do {
                    _ = try await evaluateJavaScript(script)
                } catch {
                    onFailure?(String(describing: error))
                }
            }
        } else {
            evaluateJavaScript(script) { _, error in
                if let error {
                    onFailure?(String(describing: error))
                }
            }
        }
    }

    private func fixedBridgeScript(function: String, arguments: [JSONValue]) -> String {
        let encodedArguments = arguments.compactMap { value -> String? in
            guard let data = try? JSONEncoder().encode(value) else {
                return nil
            }
            return String(data: data, encoding: .utf8)
        }
        return "window.\(function)(\(encodedArguments.joined(separator: ",")));"
    }

    private func decodeMessage(from body: Any) -> BridgeMessage? {
        guard JSONSerialization.isValidJSONObject(body),
              let data = try? JSONSerialization.data(withJSONObject: body),
              let message = try? JSONDecoder().decode(BridgeMessage.self, from: data) else {
            return nil
        }
        return message
    }

    private func oversizedMessageRejection(from body: Any) -> BridgeResponse? {
        guard bridgeConfiguration.maxMessageBytes > 0,
              JSONSerialization.isValidJSONObject(body),
              let data = try? JSONSerialization.data(withJSONObject: body),
              data.count > bridgeConfiguration.maxMessageBytes,
              let id = extractMessageID(from: body) else {
            return nil
        }

        return BridgeResponse(
            id: id,
            result: nil,
            error: .payloadTooLarge(
                kind: "message",
                limit: bridgeConfiguration.maxMessageBytes,
                actual: data.count
            )
        )
    }

    private func extractMessageID(from body: Any) -> String? {
        guard let dictionary = body as? [String: Any] else {
            return nil
        }
        return dictionary["id"] as? String
    }

    private func extractMessageMethod(from body: Any) -> String? {
        guard let dictionary = body as? [String: Any] else {
            return nil
        }
        return dictionary["method"] as? String
    }

    private func encodedMessageByteCount(from body: Any) -> Int? {
        guard JSONSerialization.isValidJSONObject(body),
              let data = try? JSONSerialization.data(withJSONObject: body) else {
            return nil
        }
        return data.count
    }

    private func cancelPendingRequests(error: BridgeError, reason: String) {
        let callbackManager = callbackManager
        let logger = logger
        Task {
            let cancelledCount = await callbackManager.cancelAll(error: error)
            if cancelledCount > 0 {
                await MainActor.run {
                    logger.log(.pendingRequestsCancelled(reason: reason))
                }
            }
        }
    }

    public func rotatePageSession() {
        pageSessionID = Self.makeSessionToken(prefix: "hbs")
        pageNonce = Self.makeSessionToken(prefix: "hbn")
        let pageSessionID = pageSessionID
        let rateLimiter = rateLimiter
        Task {
            await rateLimiter.reset(pageSessionID: pageSessionID)
        }
        logger.log(.lifecycle("pageSession rotated"))
    }

    private static func makeSessionToken(prefix: String) -> String {
        "\(prefix)-\(UUID().uuidString)"
    }

    private static func originDescription(for url: URL?) -> String? {
        guard let url,
              let scheme = url.scheme,
              let host = url.host else {
            return nil
        }

        if let port = url.port {
            return "\(scheme)://\(host):\(port)"
        }
        return "\(scheme)://\(host)"
    }

    private static func applyCookies(
        _ cookies: [HybridBridgeCookie],
        to cookieStore: WKHTTPCookieStore,
        logger: HybridBridgeLogger
    ) {
        for cookie in cookies {
            guard let httpCookie = cookie.makeHTTPCookie() else {
                continue
            }
            cookieStore.setCookie(httpCookie)
            logger.log(.cookieApplied(name: cookie.name, domain: cookie.domain))
        }
    }
}

private final class UserContentControllerBox: @unchecked Sendable {
    let userContentController: WKUserContentController

    init(_ userContentController: WKUserContentController) {
        self.userContentController = userContentController
    }
}

private extension JSONValue {
    var bridgeIDDescription: String? {
        guard case let .object(values) = self,
              case let .string(id)? = values["id"] else {
            return nil
        }
        return id
    }
}

private extension BridgeError {
    var isCancellationLike: Bool {
        code == Code.requestCancelled.rawValue ||
            code == Code.navigationInterrupted.rawValue ||
            code == Code.webViewUnavailable.rawValue ||
            code == Code.javaScriptEvaluationFailed.rawValue
    }
}

#if canImport(UIKit)
/// UIKit 宿主控制器。
///
/// 该控制器把 `HybridBridgeWebView` 作为根视图，适合不需要自定义布局的最小接入。
///
/// 示例：
///
/// ```swift
/// let controller = HybridBridgeViewController(
///     configuration: HybridBridgeConfiguration(allowedHosts: ["example.com"])
/// )
/// controller.webView.registerAsync(name: "echo") { request in
///     request.params
/// }
/// navigationController?.pushViewController(controller, animated: true)
/// ```
@MainActor
public final class HybridBridgeViewController: UIViewController {
    /// 当前控制器承载的 bridge WebView。
    public let webView: HybridBridgeWebView

    /// 创建 UIKit bridge 容器。
    ///
    /// - Parameters:
    ///   - configuration: WebView 和 bridge 配置。
    ///   - router: 可选共享路由表，便于多个容器复用同一组原生 handler。
    public init(
        configuration: HybridBridgeConfiguration = HybridBridgeConfiguration(),
        router: BridgeRouter = BridgeRouter()
    ) {
        self.webView = HybridBridgeWebView(bridgeConfiguration: configuration, router: router)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) 不支持，请使用 init(configuration:router:)")
    }

    public override func loadView() {
        view = webView
    }
}
#endif
