//
//  AppScrollEdgeFadeModifier.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Единый переиспользуемый механизм мягкого градиентного затухания краёв при вертикальном скролле (DRY / KISS / SOLID / Zero Magic Numbers)
//

import SwiftUI

/// Чистая модель состояния видимости верхней и нижней градиентных масок скролла.
/// Переиспользуется в верхней области `WorkspaceTopColumnScaffoldView`, инспекторе `InspectorTabScaffoldView`, области вывода `AgentOutputView` и композере `PromptComposerView`.
public struct ScrollEdgeFadeState: Sendable, Equatable {
    /// Показывать ли мягкую маску растворения у верхнего края (контент ушёл вверх при скролле).
    public let showTopFade: Bool
    /// Показывать ли мягкую маску растворения у нижнего края (внизу остался скрытый контент).
    public let showBottomFade: Bool

    nonisolated public static let hidden = ScrollEdgeFadeState(showTopFade: false, showBottomFade: false)

    nonisolated public init(showTopFade: Bool = false, showBottomFade: Bool = false) {
        self.showTopFade = showTopFade
        self.showBottomFade = showBottomFade
    }

    /// Вычисляет состояние верхнего и нижнего градиентного затухания по метрикам вертикального скролла.
    /// - Parameters:
    ///   - contentOffsetY: Смещение контента сверху (`>= 0`, насколько пикселей контент ушёл вверх за верхний край viewport).
    ///   - contentHeight: Полная высота контента внутри скролл-контейнера.
    ///   - viewportHeight: Видимая высота окна скролл-контейнера.
    ///   - threshold: Субпиксельный порог чувствительности (`ThemeDimensions.Common.standard.layoutSubpixelThreshold`).
    nonisolated public static func calculate(
        contentOffsetY: CGFloat,
        contentHeight: CGFloat,
        viewportHeight: CGFloat,
        threshold: CGFloat? = nil
    ) -> ScrollEdgeFadeState {
        let resolvedThreshold = threshold ?? ThemeDimensions.Common.standard.layoutSubpixelThreshold
        guard viewportHeight > resolvedThreshold, contentHeight > viewportHeight + resolvedThreshold else {
            return .hidden
        }
        let maxScrollOffset = max(0, contentHeight - viewportHeight)
        let showTop = contentOffsetY > resolvedThreshold
        let showBottom = (maxScrollOffset - contentOffsetY) > resolvedThreshold
        return ScrollEdgeFadeState(showTopFade: showTop, showBottomFade: showBottom)
    }

    /// Удобный хелпер для `onScrollGeometryChange(for: ScrollEdgeFadeState.self)`.
    nonisolated public static func calculate(
        from geometry: ScrollGeometry,
        threshold: CGFloat? = nil
    ) -> ScrollEdgeFadeState {
        calculate(
            contentOffsetY: max(0, geometry.contentOffset.y + geometry.contentInsets.top),
            contentHeight: geometry.contentSize.height,
            viewportHeight: geometry.containerSize.height,
            threshold: threshold
        )
    }
}

/// Модификатор, накладывающий тонкую альфа-маску градиентного растворения на верхний и/или нижний край скроллируемой области.
/// Использует `.mask` с прозрачностью (от `Color.clear` к `Color.black`), поэтому работает поверх любого фона темы оформления без цветовых артефактов.
public struct AppScrollEdgeFadeModifier: ViewModifier {
    public let state: ScrollEdgeFadeState
    public let fadeHeight: CGFloat

    @Environment(\.theme) private var theme

    public init(state: ScrollEdgeFadeState, fadeHeight: CGFloat) {
        self.state = state
        self.fadeHeight = fadeHeight
    }

    @ViewBuilder
    public func body(content: Content) -> some View {
        if state.showTopFade || state.showBottomFade {
            content.mask {
                GeometryReader { proxy in
                    let totalHeight = max(1, proxy.size.height)
                    let maxAllowedFade = totalHeight * theme.dimensions.common.scrollFadeMaxContainerRatio
                    let clampedFade = min(max(0, fadeHeight), maxAllowedFade)
                    let topFraction = state.showTopFade ? (clampedFade / totalHeight) : 0
                    let bottomFraction = state.showBottomFade ? (clampedFade / totalHeight) : 0

                    LinearGradient(
                        stops: [
                            .init(color: state.showTopFade ? .clear : .black, location: 0),
                            .init(color: .black, location: topFraction),
                            .init(color: .black, location: max(topFraction, 1.0 - bottomFraction)),
                            .init(color: state.showBottomFade ? .clear : .black, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .animation(AppAnimations.microInteraction, value: state)
                }
            }
        } else {
            content
        }
    }
}

public extension View {
    /// Применяет мягкую градиентную маску растворения краёв при вертикальном скролле (`DRY`).
    func appScrollEdgeFade(
        state: ScrollEdgeFadeState,
        fadeHeight: CGFloat
    ) -> some View {
        modifier(AppScrollEdgeFadeModifier(state: state, fadeHeight: fadeHeight))
    }

    /// Отслеживает геометрию вертикального `ScrollView` и автоматически накладывает градиентную маску затухания краёв (`100% DRY`).
    func appScrollEdgeFadeTracking(
        state: ScrollEdgeFadeState,
        fadeHeight: CGFloat,
        threshold: CGFloat? = nil,
        onStateChange: @escaping (ScrollEdgeFadeState) -> Void
    ) -> some View {
        self
            .onScrollGeometryChange(
                for: ScrollEdgeFadeState.self,
                of: { geometry in
                    ScrollEdgeFadeState.calculate(from: geometry, threshold: threshold)
                },
                action: { _, newState in
                    onStateChange(newState)
                }
            )
            .appScrollEdgeFade(state: state, fadeHeight: fadeHeight)
    }

    /// Binding-перегрузка для локального `@State private var scrollFadeState: ScrollEdgeFadeState` (`WorkspaceTopColumnScaffoldView`).
    func appScrollEdgeFadeTracking(
        state: Binding<ScrollEdgeFadeState>,
        fadeHeight: CGFloat,
        threshold: CGFloat? = nil
    ) -> some View {
        appScrollEdgeFadeTracking(
            state: state.wrappedValue,
            fadeHeight: fadeHeight,
            threshold: threshold,
            onStateChange: { newState in
                state.wrappedValue = newState
            }
        )
    }
}
