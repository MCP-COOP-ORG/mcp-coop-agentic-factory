// ABOUTME: FeatureDiagnostics/Browser/BrowserModalTokens.swift
// ROLE: Локальные визуальные константы компоновки XL-окна браузера и поповера аудита безопасности.
// BOUNDARIES: Запрещены бизнес-логика и импорты WebKit/AppKit/EngineSandbox.
// CONTEXT: Модуль FeatureDiagnostics (Browser) пакета AgenticFactoryKit.

import SwiftUI

enum BrowserModalTokens {
    static let progressBarHeight: CGFloat = 2
    static let viewportFrameBorderWidth: CGFloat = 1
    static let auditPopoverWidth: CGFloat = 380
    static let auditScrollMaxHeight: CGFloat = 260
    static let auditAlertDotSize: CGFloat = 6
    static let auditAlertDotOffset: CGFloat = 4
    static let viewportPadding: CGFloat = 12
    static let performancePillWidth: CGFloat = 98
    static let takeOverBorderOpacity: Double = 0.7
    static let readOnlyBorderOpacity: Double = 0.25
    static let httpSuccessMin = 200
    static let httpRedirectMin = 300
    static let httpClientErrorMin = 400
    static let httpServerErrorMin = 500
}
