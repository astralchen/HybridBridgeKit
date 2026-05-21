import XCTest
@testable import HybridBridgeJavaScript

final class HybridBridgeJavaScriptTests: XCTestCase {
    func testSourceDefinesHybridBridgeGlobal() {
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("window.HybridBridge"))
    }

    func testSourceDefinesPromiseCallPath() {
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("new Promise"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("postMessage"))
    }

    func testSourceExportsSameProtocolWithConfigurableTimeout() {
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("var requestTimeout = 30000;"))

        let customSource = HybridBridgeJavaScript.makeSource(timeoutMilliseconds: 1500)

        XCTAssertTrue(customSource.contains("var requestTimeout = 1500;"))
        XCTAssertTrue(customSource.contains("id: id"))
        XCTAssertTrue(customSource.contains("method: String(name)"))
        XCTAssertTrue(customSource.contains("params: safePayload(params)"))
        XCTAssertTrue(customSource.contains("callbackId: callbackId"))
    }

    func testSourceDefinesCallbackCompatibilityPath() {
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("typeof callback === 'function'"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("callbackId"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("entry.callback({ result: result, error: null })"))
    }

    func testSourceDefinesEventSubscriptionPath() {
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("on: function"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("__HybridBridgeEmitEvent"))
    }

    func testSourceDefinesNativeToWebRPCPath() {
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("nativeHandlers"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("function register(name, handler)"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("__HybridBridgeCallFromNative"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("sendNativeResponse"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("Promise.resolve(handler"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("handlerNotFound"))
    }

    func testSourceDefinesSecurityEnvelopeFields() {
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("sessionId"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("nonce"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("userGesture"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("protocolVersion"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("__HybridBridgeConfigureSecurity"))
    }

    func testSourceGuardsMalformedResponsesAndDuplicates() {
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("try {"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("delete pending[id]"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("if (!entry)"))
        XCTAssertTrue(HybridBridgeJavaScript.source.contains("clearTimeout(entry.timeout)"))
    }

    func testFixtureDocumentsPublicWebProtocol() throws {
        let fixtureURL = try XCTUnwrap(
            Bundle.module.url(
                forResource: "bridge-example",
                withExtension: "html"
            )
        )
        let fixture = try String(contentsOf: fixtureURL, encoding: .utf8)

        XCTAssertTrue(fixture.contains("Content-Security-Policy"))
        XCTAssertTrue(fixture.contains("window.HybridBridge.call('device.info', {})"))
        XCTAssertTrue(fixture.contains("window.HybridBridge.call('device.info', {}, function"))
        XCTAssertTrue(fixture.contains("window.HybridBridge.on('native.event'"))
        XCTAssertTrue(fixture.contains("window.HybridBridge.register('web.info'"))
        XCTAssertTrue(fixture.contains("window.HybridBridge.call('auth.demo'"))
        XCTAssertTrue(fixture.contains("示例不在网页侧保存真实 token"))
    }
}
