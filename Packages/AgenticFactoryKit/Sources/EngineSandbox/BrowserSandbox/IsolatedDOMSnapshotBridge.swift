// ABOUTME: EngineSandbox/BrowserSandbox/IsolatedDOMSnapshotBridge.swift
// ROLE: Изолированный JS-мост в выделенном WKContentWorld для санитизации DOM от скрытых Prompt Injection и действий по [ref=N].
// BOUNDARIES: Запрещены импорты AppKit/SwiftUI, мутация атрибутов DOM страницы и доступ скриптов из WKContentWorld.page.
// CONTEXT: Обеспечивает безопасное извлечение интерактивных элементов и выполнение кликов/ввода для HardenedWebViewSessionController.

internal import WebKit
import Domain
import Foundation

/// Изолированный мост извлечения интерактивного DOM и выполнения `[ref=N]` действий внутри
/// `WKContentWorld.world(name:)`.
/// Хранит ссылки на живые DOM-элементы в `globalThis.__mcpCoopElementRefs` изолированного мира, оставаясь невидимым для
/// `WKContentWorld.page`.
@MainActor
package final class IsolatedDOMSnapshotBridge {
    private enum BridgeTokens {
        static let minimumInteractiveElements = 1
        static let minimumLabelCharacters = 16
        static let minimumValueCharacters = 16
        static let minimumVisibleTextCharacters = 128
        static let missingRefSentinel = -1
        static let fallbackInvalidRef = 0

        static let argMaxElements = "maxElements"
        static let argMaxLabelChars = "maxLabelChars"
        static let argMaxValueChars = "maxValueChars"
        static let argMaxTextChars = "maxTextChars"
        static let argPasswordMask = "passwordMask"
        static let argKind = "kind"
        static let argRefIndex = "refIndex"
        static let argValue = "value"
        static let argScrollDeltaY = "scrollDeltaY"

        static let invalidSnapshotPayloadMessage = "Isolated DOM bridge returned invalid snapshot payload."
        static let invalidActionPayloadMessage = "Isolated DOM bridge returned malformed action response."
        static let defaultActionFailureMessage = "Action execution failed."
    }

    private nonisolated struct RawElementDTO: Decodable, Sendable {
        let refIndex: Int
        let role: String
        let label: String
        let tagName: String
        let valuePreview: String?
        let isDisabled: Bool
    }

    private nonisolated struct RawSnapshotDTO: Decodable, Sendable {
        let url: String
        let title: String
        let elements: [RawElementDTO]
        let visibleText: String
    }

    private nonisolated struct RawActionOutcomeDTO: Decodable, Sendable {
        let ok: Bool
        // swiftlint:disable:next discouraged_optional_boolean
        let invalidRef: Bool?
        let reason: String?
        let summary: String?
        let url: String?
        let title: String?
    }

    let contentWorld: WKContentWorld
    package let maxInteractiveElements: Int
    package let maxLabelCharacters: Int
    package let maxValuePreviewCharacters: Int
    package let maxVisibleTextCharacters: Int
    private let dlpScrubber: OutputDLPScrubber
    private let auditLogger: any SecurityAuditLogging?

    package init(
        contentWorldName: String = SandboxTokens.browserAgentContentWorldName,
        maxInteractiveElements: Int = SandboxTokens.browserDOMMaxInteractiveElements,
        maxLabelCharacters: Int = SandboxTokens.browserDOMMaxLabelCharacters,
        maxValuePreviewCharacters: Int = SandboxTokens.browserDOMMaxValuePreviewCharacters,
        maxVisibleTextCharacters: Int = SandboxTokens.browserDOMMaxVisibleTextCharacters,
        dlpScrubber: OutputDLPScrubber = OutputDLPScrubber(),
        auditLogger: any SecurityAuditLogging? = SecurityAuditLedgerStore.shared
    ) {
        self.contentWorld = WKContentWorld.world(name: contentWorldName)
        self.maxInteractiveElements = max(BridgeTokens.minimumInteractiveElements, maxInteractiveElements)
        self.maxLabelCharacters = max(BridgeTokens.minimumLabelCharacters, maxLabelCharacters)
        self.maxValuePreviewCharacters = max(BridgeTokens.minimumValueCharacters, maxValuePreviewCharacters)
        self.maxVisibleTextCharacters = max(BridgeTokens.minimumVisibleTextCharacters, maxVisibleTextCharacters)
        self.dlpScrubber = dlpScrubber
        self.auditLogger = auditLogger
    }

    /// Извлекает видимый текст и интерактивные элементы `[ref=N]` в изолированном `WKContentWorld`, отбрасывая скрытые
    /// узлы.
    func captureSnapshot(
        from webView: WKWebView,
        horizonMode: BrowserNetworkHorizonMode
    ) async throws -> BrowserDOMSnapshot {
        let arguments: [String: Any] = [
            BridgeTokens.argMaxElements: maxInteractiveElements,
            BridgeTokens.argMaxLabelChars: maxLabelCharacters,
            BridgeTokens.argMaxValueChars: maxValuePreviewCharacters,
            BridgeTokens.argMaxTextChars: maxVisibleTextCharacters,
            BridgeTokens.argPasswordMask: SandboxTokens.browserPasswordMaskedPreview
        ]
        let rawResponse = try await webView.callAsyncJavaScript(
            Self.snapshotFunctionBody,
            arguments: arguments,
            contentWorld: contentWorld
        )
        guard let jsonString = rawResponse as? String,
              let jsonData = jsonString.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(RawSnapshotDTO.self, from: jsonData) else {
            throw BrowserSandboxError.navigationFailed(BridgeTokens.invalidSnapshotPayloadMessage)
        }

        let scrubbedElements = await scrubElements(decoded.elements)
        let scrubbedTitle = await dlpScrubber.scrubAndAudit(
            decoded.title,
            source: "browser.dom.title"
        ).text
        let scrubbedVisibleText = await dlpScrubber.scrubAndAudit(
            decoded.visibleText,
            source: "browser.dom.visibleText"
        ).text

        var inspectionSegments: [String] = [scrubbedTitle, scrubbedVisibleText]
        for element in scrubbedElements {
            inspectionSegments.append(element.label)
            if let valuePreview = element.valuePreview {
                inspectionSegments.append(valuePreview)
            }
        }
        let injectionSignals = BrowserSplitHorizonPolicy.detectPromptInjectionSignals(in: inspectionSegments)
        let resolvedURL = decoded.url.isEmpty
            ? (webView.url?.absoluteString ?? SandboxTokens.browserAboutBlankURLString)
            : decoded.url

        if !injectionSignals.isEmpty, let auditLogger {
            await auditLogger.record(
                SecurityAuditEvent(
                    kind: .browserPromptInjectionStripped,
                    summary: "Detected \(injectionSignals.count) prompt-injection signal(s) in DOM snapshot.",
                    target: resolvedURL,
                    tier: nil
                )
            )
        }

        return BrowserDOMSnapshot(
            url: resolvedURL,
            title: scrubbedTitle,
            horizonMode: horizonMode,
            interactiveElements: scrubbedElements,
            visibleTextExcerpt: scrubbedVisibleText,
            detectedInjectionSignals: injectionSignals
        )
    }

    private func scrubElements(_ rawElements: [RawElementDTO]) async -> [BrowserDOMElementRef] {
        var elements: [BrowserDOMElementRef] = []
        elements.reserveCapacity(rawElements.count)
        for element in rawElements {
            let label = await dlpScrubber.scrubAndAudit(element.label, source: "browser.dom.label").text
            let preview: String? = if let rawPreview = element.valuePreview {
                await dlpScrubber.scrubAndAudit(rawPreview, source: "browser.dom.value").text
            } else {
                nil
            }
            elements.append(
                BrowserDOMElementRef(
                    refIndex: element.refIndex,
                    role: element.role,
                    label: label,
                    tagName: element.tagName,
                    valuePreview: preview,
                    isDisabled: element.isDisabled
                )
            )
        }
        return elements
    }

    /// Выполняет `click`, `fill`, `select` или `scroll` внутри изолированного `WKContentWorld` по сохранённому
    /// `refIndex`.
    func performAction(
        _ request: BrowserActionRequest,
        in webView: WKWebView
    ) async throws -> BrowserActionExecutionResult {
        if request.kind != .scroll {
            guard let refIndex = request.refIndex, refIndex > 0 else {
                throw BrowserSandboxError.invalidElementReference(request.refIndex ?? BridgeTokens.fallbackInvalidRef)
            }
        } else if let explicitRef = request.refIndex, explicitRef <= 0 {
            throw BrowserSandboxError.invalidElementReference(explicitRef)
        }

        let arguments: [String: Any] = [
            BridgeTokens.argKind: request.kind.rawValue,
            BridgeTokens.argRefIndex: request.refIndex ?? BridgeTokens.missingRefSentinel,
            BridgeTokens.argValue: request.value ?? SandboxTokens.emptyEnvironmentValue,
            BridgeTokens.argScrollDeltaY: request.scrollDeltaY ?? SandboxTokens.browserDefaultScrollDeltaY
        ]
        let rawResponse = try await webView.callAsyncJavaScript(
            Self.actionFunctionBody,
            arguments: arguments,
            contentWorld: contentWorld
        )
        guard let jsonString = rawResponse as? String,
              let jsonData = jsonString.data(using: .utf8),
              let outcome = try? JSONDecoder().decode(RawActionOutcomeDTO.self, from: jsonData) else {
            throw BrowserSandboxError.navigationFailed(BridgeTokens.invalidActionPayloadMessage)
        }

        if !outcome.ok {
            if outcome.invalidRef == true {
                throw BrowserSandboxError.invalidElementReference(request.refIndex ?? BridgeTokens.fallbackInvalidRef)
            }
            throw BrowserSandboxError.navigationFailed(outcome.reason ?? BridgeTokens.defaultActionFailureMessage)
        }

        return BrowserActionExecutionResult(
            action: request.kind,
            refIndex: request.refIndex,
            appliedSummary: outcome.summary ?? request.kind.rawValue,
            resultingURL: outcome.url ?? webView.url?.absoluteString,
            resultingTitle: outcome.title ?? webView.title
        )
    }

    // MARK: - Скрипты изолированного WKContentWorld

    private static let snapshotFunctionBody = """
    const SKIP_TAGS = new Set(['SCRIPT', 'STYLE', 'NOSCRIPT', 'TEMPLATE', 'HEAD', 'META', 'LINK']);
    const ROLES = new Set(['button','link','textbox','searchbox','checkbox','radio','switch','combobox','listbox','menuitem','option','tab']);
    const norm = (s, lim) => {
        if (!s) return '';
        const c = String(s).replace(/\\s+/g, ' ').trim();
        return c.length > lim ? c.slice(0, lim) : c;
    };
    function isHidden(el) {
        if (!el || el.nodeType !== Node.ELEMENT_NODE || SKIP_TAGS.has(el.tagName)) return true;
        if (el.hidden === true || el.hasAttribute('hidden')) return true;
        if ((el.getAttribute('aria-hidden') || '').toLowerCase() === 'true') return true;
        if (el.tagName === 'INPUT' && (el.getAttribute('type') || '').toLowerCase() === 'hidden') return true;
        const st = window.getComputedStyle(el);
        if (!st) return false;
        if (st.display === 'none' || st.visibility === 'hidden' || st.visibility === 'collapse') return true;
        const op = parseFloat(st.opacity), fs = parseFloat(st.fontSize);
        return (!Number.isNaN(op) && op <= 0) || (!Number.isNaN(fs) && fs <= 0);
    }
    function visibleTextOf(root, lim) {
        const parts = []; let len = 0;
        (function walk(n) {
            if (!n || len >= lim || n.nodeType === Node.COMMENT_NODE) return;
            if (n.nodeType === Node.TEXT_NODE) {
                const t = (n.nodeValue || '').replace(/\\s+/g, ' ').trim();
                if (t) { parts.push(t); len += t.length + 1; }
                return;
            }
            if (n.nodeType !== Node.ELEMENT_NODE || isHidden(n)) return;
            for (let i = 0; i < n.childNodes.length && len < lim; i++) walk(n.childNodes[i]);
        })(root);
        return norm(parts.join(' '), lim);
    }
    function roleOf(el) {
        const explicit = (el.getAttribute('role') || '').trim().toLowerCase();
        if (ROLES.has(explicit)) return explicit;
        const tag = el.tagName;
        if (tag === 'A' && el.hasAttribute('href')) return 'link';
        if (tag === 'BUTTON' || tag === 'SUMMARY') return 'button';
        if (tag === 'SELECT') return 'combobox';
        if (tag === 'TEXTAREA' || el.isContentEditable) return 'textbox';
        if (tag === 'INPUT') {
            const tp = (el.getAttribute('type') || 'text').toLowerCase();
            if (tp === 'hidden') return null;
            if (tp === 'checkbox' || tp === 'radio') return tp;
            return (tp === 'submit' || tp === 'button' || tp === 'reset') ? 'button' : 'textbox';
        }
        return null;
    }
    function labelOf(el, lim) {
        const aria = el.getAttribute('aria-label');
        if (aria && aria.trim()) return norm(aria, lim);
        if (el.id && document.querySelector) {
            const esc = window.CSS && CSS.escape ? CSS.escape(el.id) : el.id.replace(/"/g, '');
            const lbl = document.querySelector(`label[for="${esc}"]`);
            if (lbl && !isHidden(lbl)) { const t = visibleTextOf(lbl, lim); if (t) return t; }
        }
        const wrap = el.closest ? el.closest('label') : null;
        if (wrap && !isHidden(wrap)) { const t = visibleTextOf(wrap, lim); if (t) return t; }
        const hint = el.getAttribute('placeholder') || el.getAttribute('title') || el.getAttribute('alt');
        if (hint && hint.trim()) return norm(hint, lim);
        const inner = visibleTextOf(el, lim);
        if (inner) return inner;
        return norm(el.getAttribute('name') || el.getAttribute('value') || el.tagName.toLowerCase(), lim);
    }
    const refMap = new Map(), elements = [], textChunks = [];
    let textLen = 0;
    (function walkDOM(node) {
        if (!node || node.nodeType === Node.COMMENT_NODE) return;
        if (node.nodeType === Node.TEXT_NODE) {
            if (textLen < maxTextChars) {
                const t = (node.nodeValue || '').replace(/\\s+/g, ' ').trim();
                if (t) { textChunks.push(t); textLen += t.length + 1; }
            }
            return;
        }
        if (node.nodeType !== Node.ELEMENT_NODE || isHidden(node)) return;
        if (elements.length < maxElements) {
            const role = roleOf(node);
            if (role) {
                const ref = elements.length + 1;
                refMap.set(ref, node);
                let valPrev = null;
                if (node.tagName === 'INPUT' || node.tagName === 'TEXTAREA' || node.tagName === 'SELECT') {
                    const tp = (node.getAttribute('type') || '').toLowerCase(), raw = node.value || '';
                    if (raw.length > 0) valPrev = tp === 'password' ? passwordMask : norm(raw, maxValueChars);
                }
                elements.push({
                    refIndex: ref, role, label: labelOf(node, maxLabelChars),
                    tagName: node.tagName.toLowerCase(), valuePreview: valPrev,
                    isDisabled: Boolean(node.disabled) || (node.getAttribute('aria-disabled') || '').toLowerCase() === 'true'
                });
            }
        }
        for (let i = 0; i < node.childNodes.length; i++) walkDOM(node.childNodes[i]);
    })(document.body);
    globalThis.__mcpCoopElementRefs = refMap;
    return JSON.stringify({
        url: String(window.location.href || ''),
        title: norm(document.title || '', maxLabelChars),
        elements, visibleText: norm(textChunks.join(' '), maxTextChars)
    });
    """

    private static let actionFunctionBody = """
    const refs = globalThis.__mcpCoopElementRefs;
    const state = (summary) => JSON.stringify({ ok: true, summary, url: String(window.location.href || ''), title: String(document.title || '') });
    if (kind === 'scroll' && refIndex < 0) {
        window.scrollBy({ top: scrollDeltaY, left: 0, behavior: 'instant' });
        return state(`Scrolled viewport by ${scrollDeltaY}px`);
    }
    if (!refs || !(refs instanceof Map) || !refs.has(refIndex)) return JSON.stringify({ ok: false, invalidRef: true });
    const target = refs.get(refIndex);
    if (!target || !target.isConnected) return JSON.stringify({ ok: false, invalidRef: true });
    if (target.scrollIntoView) target.scrollIntoView({ block: 'center', inline: 'nearest', behavior: 'instant' });
    if (kind === 'scroll') {
        target.scrollBy({ top: scrollDeltaY, left: 0, behavior: 'instant' });
        return state(`Scrolled [ref=${refIndex}] by ${scrollDeltaY}px`);
    }
    if (kind === 'click') {
        if (target.focus) target.focus();
        target.click();
        return state(`Clicked [ref=${refIndex}]`);
    }
    if (kind === 'fill') {
        if (target.focus) target.focus();
        if (target.isContentEditable) {
            target.textContent = value;
        } else {
            const proto = target.tagName === 'TEXTAREA' ? window.HTMLTextAreaElement.prototype : window.HTMLInputElement.prototype;
            const desc = proto ? Object.getOwnPropertyDescriptor(proto, 'value') : null;
            if (desc && desc.set) desc.set.call(target, value); else target.value = value;
        }
        target.dispatchEvent(new Event('input', { bubbles: true }));
        target.dispatchEvent(new Event('change', { bubbles: true }));
        return state(`Filled [ref=${refIndex}]`);
    }
    if (kind === 'select') {
        if (target.tagName !== 'SELECT') return JSON.stringify({ ok: false, reason: 'Target element is not a <select> control.' });
        const desired = String(value);
        let matched = false;
        for (let i = 0; i < target.options.length; i++) {
            const opt = target.options[i];
            if (opt.value === desired || (opt.text || '').trim() === desired) { target.selectedIndex = i; matched = true; break; }
        }
        if (!matched) return JSON.stringify({ ok: false, reason: `Option '${desired}' not found in [ref=${refIndex}].` });
        target.dispatchEvent(new Event('input', { bubbles: true }));
        target.dispatchEvent(new Event('change', { bubbles: true }));
        return state(`Selected '${desired}' on [ref=${refIndex}]`);
    }
    return JSON.stringify({ ok: false, reason: `Unsupported action kind '${kind}'.` });
    """
}
