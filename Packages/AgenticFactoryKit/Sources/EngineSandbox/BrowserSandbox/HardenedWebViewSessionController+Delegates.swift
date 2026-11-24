// ABOUTME: EngineSandbox/BrowserSandbox/HardenedWebViewSessionController+Delegates.swift
// ROLE: Реализация WKNavigationDelegate и WKUIDelegate для HardenedWebViewSessionController с фильтрацией Split-Horizon и перехватом скачиваний.
// BOUNDARIES: Запрещены импорты AppKit/SwiftUI и обход политики валидации URL.
// CONTEXT: Модуль EngineSandbox (BrowserSandbox) пакета AgenticFactoryKit.

package import Foundation
package import WebKit
import Domain

// MARK: - Соответствие WKNavigationDelegate и WKUIDelegate

extension HardenedWebViewSessionController: WKNavigationDelegate, WKUIDelegate {
    package func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
        guard let targetURL = navigationAction.request.url else { decisionHandler(.cancel); return }
        if isSyntheticHTMLLoadActive, targetURL.scheme?.lowercased() == Self.syntheticWebDataSchemeToken {
            decisionHandler(.allow)
            return
        }
        let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
        switch validateAndRecordURLPolicy(targetURL) {
        case .success:
            decisionHandler(navigationAction.shouldPerformDownload ? .download : .allow)
        case let .failure(policyError):
            if isMainFrame {
                completeInFlightNavigation(with: .failure(policyError))
            }
            decisionHandler(.cancel)
        }
    }

    package func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void
    ) {
        if let responseURL = navigationResponse.response.url {
            if case let .failure(policyError) = validateAndRecordURLPolicy(responseURL) {
                if navigationResponse.isForMainFrame {
                    completeInFlightNavigation(with: .failure(policyError))
                }
                decisionHandler(.cancel)
                return
            }
            if navigationResponse.isForMainFrame {
                if let httpResponse = navigationResponse.response as? HTTPURLResponse {
                    recordHTTPStatusCode(httpResponse.statusCode)
                }
                recordVisitedURL(responseURL)
            }
        }
        decisionHandler(navigationResponse.canShowMIMEType ? .allow : .download)
    }

    package func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = downloadHandler
        completeInFlightNavigation(with: .success(()))
    }

    package func webView(
        _ webView: WKWebView,
        navigationResponse: WKNavigationResponse,
        didBecome download: WKDownload
    ) {
        download.delegate = downloadHandler
        completeInFlightNavigation(with: .success(()))
    }

    package func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation?) {
        markNavigationStarted()
    }

    package func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
        if let activeURL = webView.url {
            recordVisitedURL(activeURL)
        }
        markNavigationFinished()
        completeInFlightNavigation(with: .success(()))
    }

    package func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: any Error) {
        markNavigationFinished()
        completeInFlightNavigation(with: .failure(BrowserSandboxError.navigationFailed(error.localizedDescription)))
    }

    package func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation?,
        withError error: any Error
    ) {
        markNavigationFinished()
        completeInFlightNavigation(with: .failure(BrowserSandboxError.navigationFailed(error.localizedDescription)))
    }

    package func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        nil
    }

    package func webView(
        _ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor () -> Void
    ) {
        completionHandler()
    }

    package func webView(
        _ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor (Bool) -> Void
    ) {
        completionHandler(false)
    }

    package func webView(
        _ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
        initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor (String?) -> Void
    ) {
        completionHandler(nil)
    }

    package func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void
    ) {
        decisionHandler(.deny)
    }

    package func webView(
        _ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
        initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor ([URL]?) -> Void
    ) {
        completionHandler(consumeStagedUploadFilesForOpenPanel(allowsMultipleSelection: parameters
                .allowsMultipleSelection))
    }
}
