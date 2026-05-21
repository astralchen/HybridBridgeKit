import XCTest
import WebKit
import HybridBridgeCore
@testable import HybridBridgeWebKit

final class HybridBridgeWebKitTests: XCTestCase {
    func testDefaultConfigurationValues() {
        let configuration = HybridBridgeConfiguration()

        XCTAssertEqual(configuration.timeout, 30)
        XCTAssertFalse(configuration.debugLoggingEnabled)
        XCTAssertTrue(configuration.autoInjectJavaScript)
        XCTAssertEqual(configuration.blockedSchemes, ["javascript", "data"])
        XCTAssertFalse(configuration.allowsFileURLs)
        XCTAssertEqual(configuration.maxMessageBytes, 64 * 1024)
        XCTAssertEqual(configuration.allowedMethodPattern, "^[A-Za-z0-9._-]{1,80}$")
        XCTAssertEqual(configuration.reservedMethodPrefixes, ["__HybridBridge", "webkit.", "internal."])
        XCTAssertEqual(configuration.nonceMode, .disabled)
        XCTAssertFalse(configuration.defaultTrustPolicy.allowsFileURLs)
    }

    func testCookieCanCreateFoundationHTTPCookie() {
        let expires = Date(timeIntervalSince1970: 1_800_000_000)
        let cookie = HybridBridgeCookie(
            name: "session",
            value: "abc",
            domain: "example.com",
            path: "/account",
            isSecure: true,
            expires: expires
        )

        let httpCookie = cookie.makeHTTPCookie()

        XCTAssertEqual(httpCookie?.name, "session")
        XCTAssertEqual(httpCookie?.value, "abc")
        XCTAssertEqual(httpCookie?.domain, "example.com")
        XCTAssertEqual(httpCookie?.path, "/account")
        XCTAssertEqual(httpCookie?.isSecure, true)
        XCTAssertEqual(httpCookie?.expiresDate, expires)

        let insecureCookie = HybridBridgeCookie(
            name: "plain",
            value: "123",
            domain: "example.com",
            isSecure: false
        ).makeHTTPCookie()
        XCTAssertEqual(insecureCookie?.isSecure, false)
    }

    func testAllowedHostNavigationDecision() {
        let configuration = HybridBridgeConfiguration(allowedHosts: ["example.com"])
        let evaluator = NavigationPolicyEvaluator(configuration: configuration)

        XCTAssertEqual(evaluator.decision(for: URL(string: "https://example.com/a")!), .allow)
        XCTAssertEqual(evaluator.decision(for: URL(string: "https://evil.com/a")!), .cancel)
    }

    func testBlockedSchemeNavigationDecision() {
        let configuration = HybridBridgeConfiguration(allowedHosts: ["example.com"])
        let evaluator = NavigationPolicyEvaluator(configuration: configuration)

        XCTAssertEqual(evaluator.decision(for: URL(string: "javascript:alert(1)")!), .cancel)
        XCTAssertEqual(evaluator.decision(for: URL(string: "data:text/plain,hello")!), .cancel)
    }

    func testUserScriptConfigurationIncludesBundledBridge() {
        let configuration = HybridBridgeConfiguration(autoInjectJavaScript: true)
        let scripts = HybridBridgeUserScriptFactory.makeUserScripts(configuration: configuration)

        XCTAssertTrue(scripts.contains { $0.source.contains("window.HybridBridge") })
    }

    func testUserScriptConfigurationUsesConfiguredTimeout() {
        let configuration = HybridBridgeConfiguration(
            timeout: 1.5,
            autoInjectJavaScript: true
        )
        let scripts = HybridBridgeUserScriptFactory.makeUserScripts(configuration: configuration)

        XCTAssertTrue(scripts.contains { $0.source.contains("var requestTimeout = 1500;") })
    }

    func testDebugLoggerRedactsPayloadAndCanBeDisabled() {
        let enabledLogger = HybridBridgeLogger(isEnabled: true)
        let disabledLogger = HybridBridgeLogger(isEnabled: false)

        XCTAssertEqual(
            enabledLogger.message(for: .receivedMessage(method: "device.info", id: "req-1")),
            "HybridBridge receivedMessage method=device.info id=req-1 payload=<redacted>"
        )
        XCTAssertEqual(
            enabledLogger.message(for: .lateResponseIgnored(id: "req-2")),
            "HybridBridge lateResponseIgnored id=req-2 payload=<redacted>"
        )
        XCTAssertEqual(
            enabledLogger.message(for: .pendingRequestsCancelled(reason: "navigationInterrupted")),
            "HybridBridge pendingRequestsCancelled reason=navigationInterrupted payload=<redacted>"
        )
        XCTAssertEqual(
            enabledLogger.message(for: .handlerOverridden(name: "device.info")),
            "HybridBridge handlerOverridden name=device.info payload=<redacted>"
        )
        XCTAssertEqual(
            enabledLogger.message(for: .handlerRegistered(name: "device.info", didOverride: false)),
            "HybridBridge handlerRegistered name=device.info didOverride=false payload=<redacted>"
        )
        XCTAssertEqual(
            enabledLogger.message(for: .handlerUnregistered(name: "device.info")),
            "HybridBridge handlerUnregistered name=device.info payload=<redacted>"
        )
        XCTAssertEqual(
            enabledLogger.message(for: .callStarted(method: "web.info", id: "req-3")),
            "HybridBridge callStarted method=web.info id=req-3 payload=<redacted>"
        )
        XCTAssertEqual(
            enabledLogger.message(for: .responseReceived(id: "req-3", hasError: false)),
            "HybridBridge responseReceived id=req-3 hasError=false payload=<redacted>"
        )
        XCTAssertEqual(
            enabledLogger.message(for: .requestTimedOut(id: "req-4")),
            "HybridBridge requestTimedOut id=req-4 payload=<redacted>"
        )
        XCTAssertEqual(
            enabledLogger.message(for: .requestCancelled(id: "req-5", reason: "navigationInterrupted")),
            "HybridBridge requestCancelled id=req-5 reason=navigationInterrupted payload=<redacted>"
        )
        XCTAssertEqual(
            enabledLogger.message(for: .navigationBlocked(URL(string: "https://evil.com/path?token=secret#frag")!)),
            "HybridBridge navigationBlocked url=https://evil.com/path"
        )
        XCTAssertFalse(
            enabledLogger.message(for: .navigationAllowed(URL(string: "https://example.com/app?cookie=secret")!))?.contains("secret") ?? true
        )
        XCTAssertNil(disabledLogger.message(for: .receivedMessage(method: "device.info", id: "req-1")))
    }

    func testUserScriptConfigurationSupportsNativeToWebRPC() {
        let configuration = HybridBridgeConfiguration(autoInjectJavaScript: true)
        let scripts = HybridBridgeUserScriptFactory.makeUserScripts(configuration: configuration)

        XCTAssertTrue(scripts.contains { $0.source.contains("__HybridBridgeCallFromNative") })
        XCTAssertTrue(scripts.contains { $0.source.contains("function register(name, handler)") })
    }

    func testLoadingStateTracksWhetherWebViewIsLoading() {
        XCTAssertFalse(HybridBridgeLoadingState.idle.isLoading)
        XCTAssertTrue(HybridBridgeLoadingState.provisionalNavigationStarted.isLoading)
        XCTAssertTrue(HybridBridgeLoadingState.committed.isLoading)
        XCTAssertFalse(HybridBridgeLoadingState.finished.isLoading)
        XCTAssertFalse(HybridBridgeLoadingState.failed("boom").isLoading)
        XCTAssertFalse(HybridBridgeLoadingState.cancelled.isLoading)
    }

    @MainActor
    func testWebViewAppliesUserAgentAndCookieConfiguration() {
        let cookie = HybridBridgeCookie(name: "session", value: "abc", domain: "example.com")
        let configuration = HybridBridgeConfiguration(
            allowedHosts: ["example.com"],
            customUserAgent: "HybridBridgeKitTests/1.0",
            cookies: [cookie]
        )

        let webView = HybridBridgeWebView(bridgeConfiguration: configuration)

        XCTAssertEqual(webView.customUserAgent, "HybridBridgeKitTests/1.0")
        XCTAssertEqual(webView.loadingState, .idle)
        XCTAssertEqual(webView.bridgeConfiguration.cookies, [cookie])
    }

    @MainActor
    func testWebViewRejectsInvalidMethodBeforeDispatch() {
        let webView = HybridBridgeWebView()
        let request = BridgeRequest(id: "bad-method", method: "webkit.messageHandlers", params: .null)

        let rejection = webView.securityRejection(for: request)

        XCTAssertEqual(rejection?.id, "bad-method")
        XCTAssertEqual(rejection?.error?.code, BridgeError.Code.invalidMethod.rawValue)
    }

    @MainActor
    func testWebViewRejectsOversizedParamsBeforeDispatch() {
        let configuration = HybridBridgeConfiguration(
            defaultHandlerPolicy: HybridBridgeHandlerPolicy(maxParamsBytes: 16)
        )
        let webView = HybridBridgeWebView(bridgeConfiguration: configuration)
        let request = BridgeRequest(
            id: "large-params",
            method: "device.info",
            params: .object(["blob": .string(String(repeating: "x", count: 64))])
        )

        let rejection = webView.securityRejection(for: request)

        XCTAssertEqual(rejection?.id, "large-params")
        XCTAssertEqual(rejection?.error?.code, BridgeError.Code.payloadTooLarge.rawValue)
    }

    @MainActor
    func testWebViewRejectsOversizedResponseBeforeCompletingPendingRequest() {
        let configuration = HybridBridgeConfiguration(
            defaultHandlerPolicy: HybridBridgeHandlerPolicy(maxResponseBytes: 16)
        )
        let webView = HybridBridgeWebView(bridgeConfiguration: configuration)
        let response = BridgeResponse(
            id: "large-response",
            result: .object(["blob": .string(String(repeating: "x", count: 64))]),
            error: nil
        )

        let rejection = webView.securityRejection(for: response)

        XCTAssertEqual(rejection?.id, "large-response")
        XCTAssertEqual(rejection?.error?.code, BridgeError.Code.payloadTooLarge.rawValue)
    }

    @MainActor
    func testWebViewRegisterAsyncStoresHandlerPolicy() async {
        let webView = HybridBridgeWebView()
        let policy = HybridBridgeHandlerPolicy(
            trustPolicy: HybridBridgePageTrustPolicy(exactHosts: ["m.example.com"]),
            requiresTrustedPage: true,
            maxParamsBytes: 1_024
        )

        webView.registerAsync(name: "auth.token", policy: policy) { _ in
            .string("token")
        }
        await Task.yield()

        let storedPolicy = await webView.router.policy(for: "auth.token")
        XCTAssertEqual(storedPolicy, policy)
    }

    @MainActor
    func testWebViewRegisterSensitiveAsyncStoresSensitivePolicy() async {
        let webView = HybridBridgeWebView()
        let trustPolicy = HybridBridgePageTrustPolicy(exactHosts: ["m.example.com"])

        webView.registerSensitiveAsync(name: "auth.token", trustPolicy: trustPolicy) { _ in
            .string("token")
        }
        await Task.yield()

        let storedPolicy = await webView.router.policy(for: "auth.token")
        XCTAssertTrue(storedPolicy?.isSensitive ?? false)
        XCTAssertTrue(storedPolicy?.requiresTrustedPage ?? false)
        XCTAssertTrue(storedPolicy?.requiresNonce ?? false)
        XCTAssertEqual(storedPolicy?.trustPolicy?.exactHosts, ["m.example.com"])
    }

    @MainActor
    func testRequestContextUsesCurrentPageURLSessionNonceAndTrustPolicy() {
        let configuration = HybridBridgeConfiguration(
            defaultTrustPolicy: HybridBridgePageTrustPolicy(
                exactHosts: ["m.example.com"],
                pathPrefixes: ["/app"]
            ),
            nonceMode: .enabled
        )
        let webView = HybridBridgeWebView(bridgeConfiguration: configuration)
        let request = BridgeRequest(
            id: "ctx",
            method: "device.info",
            params: .null,
            sessionId: webView.pageSessionID,
            nonce: webView.pageNonce,
            userGesture: true
        )

        let context = webView.requestContext(
            for: request,
            pageURL: URL(string: "https://m.example.com/app/home")
        )

        XCTAssertEqual(context.origin, "https://m.example.com")
        XCTAssertEqual(context.pageSessionID, webView.pageSessionID)
        XCTAssertTrue(context.isTrustedPage)
        XCTAssertTrue(context.userGesture)
        XCTAssertTrue(context.isNonceValid)
    }

    @MainActor
    func testPageSessionRotationChangesSessionAndRejectsOldSessionResponse() {
        let webView = HybridBridgeWebView()
        let oldSession = webView.pageSessionID
        let oldNonce = webView.pageNonce

        webView.rotatePageSession()

        XCTAssertNotEqual(webView.pageSessionID, oldSession)
        XCTAssertNotEqual(webView.pageNonce, oldNonce)

        let rejection = webView.securityRejection(for: BridgeResponse(
            id: "late",
            result: .string("late"),
            error: nil,
            sessionId: oldSession
        ))

        XCTAssertEqual(rejection?.error?.code, BridgeError.Code.sessionExpired.rawValue)
    }

    @MainActor
    func testNonceEnabledRejectsMissingOrWrongNonce() {
        let configuration = HybridBridgeConfiguration(nonceMode: .enabled)
        let webView = HybridBridgeWebView(bridgeConfiguration: configuration)

        let missing = webView.securityRejection(for: BridgeRequest(
            id: "missing",
            method: "device.info",
            params: .null,
            sessionId: webView.pageSessionID
        ))
        let wrong = webView.securityRejection(for: BridgeRequest(
            id: "wrong",
            method: "device.info",
            params: .null,
            sessionId: webView.pageSessionID,
            nonce: "wrong"
        ))
        let valid = webView.securityRejection(for: BridgeRequest(
            id: "valid",
            method: "device.info",
            params: .null,
            sessionId: webView.pageSessionID,
            nonce: webView.pageNonce
        ))

        XCTAssertEqual(missing?.error?.code, BridgeError.Code.invalidNonce.rawValue)
        XCTAssertEqual(wrong?.error?.code, BridgeError.Code.invalidNonce.rawValue)
        XCTAssertNil(valid)
    }

    func testSecurityLoggerRedactsSensitiveURLAndPayload() {
        let logger = HybridBridgeLogger(isEnabled: true)
        let message = logger.message(for: .securityRejected(
            code: "untrustedPage",
            method: "auth.token",
            id: "req-1",
            url: URL(string: "https://m.example.com/app?token=secret#frag"),
            bytes: 128
        ))

        XCTAssertEqual(
            message,
            "HybridBridge securityRejected code=untrustedPage method=auth.token id=req-1 url=https://m.example.com/app bytes=128 payload=<redacted>"
        )
        XCTAssertFalse(message?.contains("secret") ?? true)
    }

    func testCookieAndUserScriptModelsCanCrossTaskBoundary() async {
        let cookie = HybridBridgeCookie(name: "token", value: "abc", domain: "example.com")
        let script = HybridBridgeUserScript(source: "window.flag = true;")

        let returned = await Task.detached {
            (cookie, script)
        }.value

        XCTAssertEqual(returned.0, cookie)
        XCTAssertEqual(returned.1, script)
    }

    @MainActor
    func testWeakScriptMessageProxyDoesNotRetainDelegate() {
        var delegate: ScriptMessageRecorder? = ScriptMessageRecorder()
        weak var weakDelegate: ScriptMessageRecorder?
        weakDelegate = delegate

        _ = WeakScriptMessageHandler(delegate: delegate)
        delegate = nil

        XCTAssertNil(weakDelegate)
    }
}

@MainActor
private final class ScriptMessageRecorder: NSObject, WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {}
}
