// ABOUTME: Domain/ValueObjects/DiffIntentModels.swift
// ROLE: Чистые доменные модели намерений, архитектурного влияния (.context/) и атрибуции хэндоффов (#H-N) для диффа.
// BOUNDARIES: Запрещены импорты UI/Engine*, файловый I/O и мутабельное состояние.
// CONTEXT: Связывает изменённые файлы в Diff Viewer с модулями/контрактами графа контекста и конвертами #H-N.

import Foundation

/// Детерминированная сводка затронутых узлов `.context/` и неотслеживаемых путей для списка файлов диффа.
package struct DiffArchitecturalImpact: Sendable, Equatable {
    package static let empty = Self()

    package let affectedModuleIDs: [String]
    package let affectedContractIDs: [String]
    package let untrackedRelativePaths: [String]

    package init(
        affectedModuleIDs: [String] = [],
        affectedContractIDs: [String] = [],
        untrackedRelativePaths: [String] = []
    ) {
        self.affectedModuleIDs = affectedModuleIDs
        self.affectedContractIDs = affectedContractIDs
        self.untrackedRelativePaths = untrackedRelativePaths
    }
}

/// Атрибуция конкретного файла в диффе к породившим его конвертам `#H-N` и ролям агентов.
package struct DiffFileAttribution: Sendable, Equatable {
    package let handoffIDs: [HandoffID]
    package let authorRoleSlugs: [String]
    package let latestStatus: HandoffOutcomeStatus?
    package let latestHeadline: String?

    package init(
        handoffIDs: [HandoffID] = [],
        authorRoleSlugs: [String] = [],
        latestStatus: HandoffOutcomeStatus? = nil,
        latestHeadline: String? = nil
    ) {
        self.handoffIDs = handoffIDs
        self.authorRoleSlugs = authorRoleSlugs
        self.latestStatus = latestStatus
        self.latestHeadline = latestHeadline
    }
}

/// Объединённые метаданные архитектурного влияния `.context/` и атрибуции `#H-N` для текущего диффа.
package struct DiffIntentMetadata: Sendable, Equatable {
    package static let empty = Self()

    package let impact: DiffArchitecturalImpact
    package let attributionsByPath: [String: DiffFileAttribution]

    package init(
        impact: DiffArchitecturalImpact = .empty,
        attributionsByPath: [String: DiffFileAttribution] = [:]
    ) {
        self.impact = impact
        self.attributionsByPath = attributionsByPath
    }

    /// Возвращает атрибуцию файла по канонизированному относительному пути.
    package func attribution(for relativePath: String) -> DiffFileAttribution? {
        let canonical = ContextSteeringScope.canonicalRelativePath(relativePath)
        return attributionsByPath[canonical] ?? attributionsByPath[relativePath]
    }
}

/// Структурированный фидбэк ревьюера по файлу или чанку диффа для возврата в композер автора.
package struct DiffHunkRejectionFeedback: Sendable, Equatable {
    package let relativePath: String
    package let userComment: String
    package let handoffCode: String?
    package let affectedModuleIDs: [String]

    package init(
        relativePath: String,
        userComment: String,
        handoffCode: String? = nil,
        affectedModuleIDs: [String] = []
    ) {
        self.relativePath = relativePath
        self.userComment = userComment
        self.handoffCode = handoffCode
        self.affectedModuleIDs = affectedModuleIDs
    }
}
