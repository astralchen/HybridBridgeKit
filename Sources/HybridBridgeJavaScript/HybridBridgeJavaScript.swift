import Foundation

/// 内置 H5 bridge 脚本导出入口。
///
/// 默认情况下 `HybridBridgeWebView` 会自动注入这份脚本；如果业务希望由 H5
/// 自行引入，也可以把 `source` 输出为静态资源，协议与自动注入完全一致。
///
/// H5 示例：
///
/// ```javascript
/// const info = await window.HybridBridge.call('device.info', {});
///
/// window.HybridBridge.call('device.info', {}, function (response) {
///   if (response.error) {
///     console.log(response.error.code);
///     return;
///   }
///   console.log(response.result);
/// });
///
/// const off = window.HybridBridge.on('native.event', function (payload) {
///   console.log(payload);
/// });
/// ```
public enum HybridBridgeJavaScript: Sendable {
    /// 默认请求超时时间，单位为毫秒。
    public static let defaultTimeoutMilliseconds = 30_000

    /// 默认脚本源码。
    ///
    /// 该源码会安装 `window.HybridBridge`，并提供：
    /// `call(name, params)`、`call(name, params, callback)`、
    /// `on(event, handler)` 和 `register(name, handler)`。
    public static let source = makeSource(timeoutMilliseconds: defaultTimeoutMilliseconds)

    /// 生成指定超时时间的 H5 bridge 脚本。
    ///
    /// - Parameter timeoutMilliseconds: H5 调原生请求的超时时间，单位为毫秒。
    /// - Returns: 可注入或静态托管的 JavaScript 源码。
    ///
    /// 示例：
    ///
    /// ```swift
    /// let script = HybridBridgeJavaScript.makeSource(timeoutMilliseconds: 15_000)
    /// let userScript = HybridBridgeUserScript(source: script)
    /// ```
    public static func makeSource(timeoutMilliseconds: Int) -> String {
        let timeout = max(timeoutMilliseconds, 0)
        return """
    (function () {
      'use strict';

      if (window.HybridBridge && window.HybridBridge.__installed) {
        return;
      }

      var pending = {};
      var listeners = {};
      var nativeHandlers = {};
      var sequence = 0;
      var requestTimeout = \(timeout);
      var protocolVersion = 1;
      var sessionId = null;
      var nonce = null;

      function nextId() {
        sequence += 1;
        return 'hb-js-' + Date.now() + '-' + sequence;
      }

      function safePayload(value) {
        if (value === undefined) {
          return null;
        }
        return value;
      }

      function postMessage(message) {
        var handler = window.webkit &&
          window.webkit.messageHandlers &&
          window.webkit.messageHandlers.HybridBridge;

        if (!handler || typeof handler.postMessage !== 'function') {
          throw new Error('HybridBridge native handler is unavailable');
        }

        handler.postMessage(message);
      }

      function withSecurityEnvelope(message) {
        message.protocolVersion = protocolVersion;
        message.sessionId = sessionId;
        message.nonce = nonce;
        message.userGesture = false;
        return message;
      }

      function bridgeError(code, message, details) {
        return {
          code: String(code),
          message: String(message),
          details: safePayload(details)
        };
      }

      function normalizeError(error) {
        if (error && error.code && error.message) {
          return {
            code: String(error.code),
            message: String(error.message),
            details: safePayload(error.details)
          };
        }

        return bridgeError(
          'handlerFailed',
          String(error && error.message ? error.message : error),
          null
        );
      }

      function sendNativeResponse(response) {
        try {
          postMessage(response);
        } catch (error) {
          // 原生侧不可用时无法再投递响应，只能保持页面主流程不被打断。
        }
      }

      function settle(id, response) {
        var entry = pending[id];
        if (!entry) {
          return;
        }

        delete pending[id];

        if (entry.timeout) {
          clearTimeout(entry.timeout);
        }

        if (response && response.error) {
          entry.reject(response.error);
          if (entry.callback) {
            entry.callback({ result: null, error: response.error });
          }
          return;
        }

        var result = response ? safePayload(response.result) : null;
        entry.resolve(result);
        if (entry.callback) {
          entry.callback({ result: result, error: null });
        }
      }

      function call(name, params, callback) {
        var id = nextId();
        var hasCallback = typeof callback === 'function';
        var callbackId = hasCallback ? id + '-callback' : null;

        var promise = new Promise(function (resolve, reject) {
          pending[id] = {
            resolve: resolve,
            reject: reject,
            callback: hasCallback ? callback : null,
            timeout: setTimeout(function () {
              settle(id, {
                id: id,
                error: {
                  code: 'requestTimedOut',
                  message: 'HybridBridge request timed out',
                  details: { id: id, method: name }
                }
              });
            }, requestTimeout)
          };

          try {
            postMessage(withSecurityEnvelope({
              id: id,
              method: String(name),
              params: safePayload(params),
              callbackId: callbackId
            }));
          } catch (error) {
            settle(id, {
              id: id,
              error: {
                code: 'nativeHandlerUnavailable',
                message: String(error && error.message ? error.message : error),
                details: { id: id, method: name }
              }
            });
          }
        });

        return promise;
      }

      function on(event, handler) {
        if (typeof handler !== 'function') {
          throw new TypeError('HybridBridge event handler must be a function');
        }

        var name = String(event);
        listeners[name] = listeners[name] || [];
        listeners[name].push(handler);

        return function unsubscribe() {
          var current = listeners[name] || [];
          listeners[name] = current.filter(function (candidate) {
            return candidate !== handler;
          });
        };
      }

      function register(name, handler) {
        if (typeof handler !== 'function') {
          throw new TypeError('HybridBridge native-to-web handler must be a function');
        }

        var method = String(name);
        nativeHandlers[method] = handler;

        return function unregister() {
          if (nativeHandlers[method] === handler) {
            delete nativeHandlers[method];
          }
        };
      }

      function handleNativeRequest(request) {
        try {
          if (!request || !request.id || !request.method) {
            return;
          }

          var id = String(request.id);
          var method = String(request.method);
          var handler = nativeHandlers[method];

          if (typeof handler !== 'function') {
            sendNativeResponse(withSecurityEnvelope({
              id: id,
              result: null,
              error: bridgeError(
                'handlerNotFound',
                '未找到网页 handler：' + method,
                { method: method }
              )
            }));
            return;
          }

          Promise.resolve(handler(safePayload(request.params), request)).then(function (result) {
            sendNativeResponse(withSecurityEnvelope({
              id: id,
              result: safePayload(result),
              error: null
            }));
          }, function (error) {
            sendNativeResponse(withSecurityEnvelope({
              id: id,
              result: null,
              error: normalizeError(error)
            }));
          });
        } catch (error) {
          if (request && request.id) {
            sendNativeResponse(withSecurityEnvelope({
              id: String(request.id),
              result: null,
              error: normalizeError(error)
            }));
          }
        }
      }

      window.__HybridBridgeConfigureSecurity = function (configuration) {
        try {
          if (!configuration) {
            return;
          }
          if (configuration.sessionId !== undefined) {
            sessionId = configuration.sessionId === null ? null : String(configuration.sessionId);
          }
          if (configuration.nonce !== undefined) {
            nonce = configuration.nonce === null ? null : String(configuration.nonce);
          }
          if (configuration.protocolVersion !== undefined) {
            protocolVersion = Number(configuration.protocolVersion) || protocolVersion;
          }
        } catch (error) {
          // 忽略安全配置异常，后续消息会由原生侧校验拒绝。
        }
      };

      window.__HybridBridgeReceiveResponse = function (response) {
        try {
          if (!response || !response.id) {
            return;
          }
          settle(String(response.id), response);
        } catch (error) {
          // 忽略异常响应，避免影响页面主流程。
        }
      };

      window.__HybridBridgeEmitEvent = function (event, payload) {
        try {
          var name = String(event);
          var handlers = (listeners[name] || []).slice();
          handlers.forEach(function (handler) {
            try {
              handler(safePayload(payload));
            } catch (error) {
              setTimeout(function () { throw error; }, 0);
            }
          });
        } catch (error) {
          // 忽略异常事件，保持 bridge 可用。
        }
      };

      window.__HybridBridgeCallFromNative = function (request) {
        handleNativeRequest(request);
      };

      window.HybridBridge = {
        __installed: true,
        call: call,
        register: register,
        handle: register,
        on: function (event, handler) {
          return on(event, handler);
        },
        _pendingCount: function () {
          return Object.keys(pending).length;
        }
      };
    }());
    """
    }
}
