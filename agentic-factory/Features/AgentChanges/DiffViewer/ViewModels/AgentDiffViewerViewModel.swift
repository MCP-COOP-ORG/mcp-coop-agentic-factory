//
//  AgentDiffViewerViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/AgentChanges/DiffViewer/ViewModels
//  Изолированная @Observable ViewModel модального мульти-файлового просмотрщика изменений (AgentDiffViewerModalView):
//  неотфильтрованный поток A -> Z, автофокус на выбранный файл, раскрытие контекста и откат (AC-1..AC-5 / SRP / DRY)
//

import Foundation
import Observation

/// Изолированная стейт-машина модального окна мульти-файлового просмотра изменений (`AgentDiffViewerModalView`, `AC-1..AC-5`).
/// Переиспользует `InspectorGroupExpansionState<String>` и `ScrollEdgeFadeState` (`100% DRY`).
@Observable
@MainActor
public final class AgentDiffViewerViewModel: Identifiable {
    public let id: UUID

    /// Неотфильтрованный список документов диффа для всех изменённых файлов рабочего дерева, отсортированный `A -> Z` по `relativePath` (`AC-1`).
    public private(set) var documents: [AgentFileDiffDocument]

    /// Идентификатор файла, по которому кликнул пользователь в `Inspector -> Changes` для начального автоскролла в центр окна (`AC-1`).
    public private(set) var initialFocusedFileID: UUID

    /// Состояние сворачивания/раскрытия карточек файлов по ключу `relativePath` (по умолчанию все карточки раскрыты — `AC-2`, `100% DRY`).
    public var cardExpansionState = InspectorGroupExpansionState<String>()

    /// Состояние верхней и нижней градиентных масок скролла списка карточек (`100% DRY`).
    public var scrollFadeState: ScrollEdgeFadeState = .hidden

    /// Активная выбранная внешняя IDE из `AppProfileStore` (`nil`, если не выбрана — `AC-2`, `AC-4`).
    public var externalIDE: ExternalIDESelection?

    /// Выполняется ли в данный момент операция отката изменений (`Revert File` / `Revert All Changes`).
    public private(set) var isReverting = false

    /// Счётчик поколений асинхронной загрузки документов для повторного автоскролла `ScrollViewReader` после подгрузки ханков.
    public private(set) var documentLoadGeneration: Int = 0

    /// Множество `relativePath` карточек, для которых дифф уже загружен в память (`on-demand` кэш).
    private var loadedRelativePaths: Set<String> = []

    /// Множество `relativePath` карточек, находящихся в процессе фоновой догрузки диффа.
    private var loadingRelativePaths: Set<String> = []

    /// Асинхронный колбэк ленивой (`on-demand`) подгрузки документа диффа одного файла при открытии или развороте карточки.
    public var onLoadFileDiff: ((AgentChangedFileItem) async -> AgentFileDiffDocument)?

    /// Асинхронный колбэк отката изменений одного файла рабочей области (`AC-2`, `AC-5`).
    public var onRevertFile: ((AgentChangedFileItem) async -> Bool)?

    /// Асинхронный колбэк глобального отката всех незакоммиченных изменений рабочей области (`AC-4`, `AC-5`).
    public var onRevertAllFiles: (() async -> Bool)?

    /// Колбэк открытия конкретного изменённого файла в настроенной внешней IDE (`AC-2`).
    public var onOpenFileInIDE: ((AgentChangedFileItem, ExternalIDESelection) -> Void)?

    /// Колбэк открытия корневой папки рабочей области в настроенной внешней IDE (`AC-4`).
    public var onOpenProjectInIDE: ((ExternalIDESelection) -> Void)?

    /// Колбэк перехода в `Settings -> Appearance` при клике на `+ Add IDE` (`AC-4`).
    public var onRequestAddIDE: (() -> Void)?

    /// Колбэк закрытия модального окна (`AC-4`, `AC-5`).
    public var onDismiss: (() -> Void)?

    public init(
        id: UUID = UUID(),
        documents: [AgentFileDiffDocument] = [],
        initialFocusedFileID: UUID = UUID(),
        externalIDE: ExternalIDESelection? = nil,
        onRevertFile: ((AgentChangedFileItem) async -> Bool)? = nil,
        onRevertAllFiles: (() async -> Bool)? = nil,
        onOpenFileInIDE: ((AgentChangedFileItem, ExternalIDESelection) -> Void)? = nil,
        onOpenProjectInIDE: ((ExternalIDESelection) -> Void)? = nil,
        onRequestAddIDE: (() -> Void)? = nil,
        onDismiss: (() -> Void)? = nil
    ) {
        self.id = id
        self.documents = Self.sortDocuments(documents)
        self.initialFocusedFileID = initialFocusedFileID
        self.externalIDE = externalIDE
        self.onRevertFile = onRevertFile
        self.onRevertAllFiles = onRevertAllFiles
        self.onOpenFileInIDE = onOpenFileInIDE
        self.onOpenProjectInIDE = onOpenProjectInIDE
        self.onRequestAddIDE = onRequestAddIDE
        self.onDismiss = onDismiss
    }

    // MARK: - Сортировка и управление раскрытием карточек (AC-1, AC-2)

    /// Детерминированно сортирует документы диффа по алфавиту (`A -> Z`) относительно `fileItem.relativePath` (`AC-1`).
    public static func sortDocuments(_ items: [AgentFileDiffDocument]) -> [AgentFileDiffDocument] {
        items.sorted {
            $0.fileItem.relativePath.localizedStandardCompare($1.fileItem.relativePath) == .orderedAscending
        }
    }

    /// Возвращает `true`, если карточка файла с путём `relativePath` раскрыта (`AC-2`).
    public func isFileExpanded(_ relativePath: String) -> Bool {
        cardExpansionState.isExpanded(relativePath)
    }

    /// Переключает состояние раскрытия/сворачивания тела карточки файла и при раскрытии лениво подгружает дифф, если он ещё не в кэше (`AC-2`).
    public func toggleFileExpansion(_ relativePath: String) {
        cardExpansionState.toggle(relativePath)
        if cardExpansionState.isExpanded(relativePath) {
            loadFileDiffIfNeeded(forRelativePath: relativePath)
        }
    }

    /// Обновляет состояние градиентной маски скролла.
    public func updateScrollFadeState(_ newState: ScrollEdgeFadeState) {
        guard scrollFadeState != newState else {
            return
        }
        scrollFadeState = newState
    }

    /// Конфигурирует постоянный экземпляр ViewModel перед открытием модального окна `.sheet(isPresented:)`:
    /// сворачивает все карточки кроме выбранного файла (`focusedID`), чтобы открывался и подгружался только он.
    public func configure(
        documents newDocuments: [AgentFileDiffDocument],
        initialFocusedFileID focusedID: UUID,
        externalIDE ide: ExternalIDESelection?
    ) {
        let sortedDocs = Self.sortDocuments(newDocuments)
        let collapsedPaths = Set(
            sortedDocs
                .filter { $0.id != focusedID }
                .map { $0.fileItem.relativePath }
        )
        cardExpansionState.replaceCollapsedKeys(collapsedPaths)
        loadedRelativePaths = Set(
            sortedDocs
                .filter { !$0.segments.isEmpty || $0.isBinary }
                .map { $0.fileItem.relativePath }
        )
        loadingRelativePaths.removeAll()
        scrollFadeState = .hidden
        isReverting = false
        initialFocusedFileID = focusedID
        externalIDE = ide
        documents = sortedDocs
        documentLoadGeneration &+= 1
    }

    /// Запускает асинхронную подгрузку диффа только для начального выбранного файла (`initialFocusedFileID`).
    public func loadInitialFocusedFileDiff() {
        guard let focusedDoc = documents.first(where: { $0.id == initialFocusedFileID }) else {
            return
        }
        loadFileDiffIfNeeded(forRelativePath: focusedDoc.fileItem.relativePath)
    }

    /// Лениво подгружает документ диффа для карточки с путём `relativePath`, если он ещё не загружен в память.
    public func loadFileDiffIfNeeded(forRelativePath relativePath: String) {
        guard !loadedRelativePaths.contains(relativePath),
              !loadingRelativePaths.contains(relativePath),
              let onLoadFileDiff,
              let doc = documents.first(where: { $0.fileItem.relativePath == relativePath }) else {
            return
        }
        loadingRelativePaths.insert(relativePath)
        let targetItem = doc.fileItem
        Task { [weak self] in
            let loadedDoc = await onLoadFileDiff(targetItem)
            self?.applyLoadedDocument(loadedDoc)
        }
    }

    private func applyLoadedDocument(_ loadedDoc: AgentFileDiffDocument) {
        let relativePath = loadedDoc.fileItem.relativePath
        loadingRelativePaths.remove(relativePath)
        loadedRelativePaths.insert(relativePath)
        guard let index = documents.firstIndex(where: {
            $0.id == loadedDoc.id || $0.fileItem.relativePath == relativePath
        }) else {
            return
        }
        let targetID = documents[index].id
        documents[index] = loadedDoc
        if targetID == initialFocusedFileID {
            documentLoadGeneration &+= 1
        }
    }

    /// Асинхронно заменяет список документов после фонового расчёта диффов, сохраняя сортировку `A -> Z`.
    public func replaceDocuments(_ newDocuments: [AgentFileDiffDocument]) {
        let sortedDocs = Self.sortDocuments(newDocuments)
        documents = sortedDocs
        loadedRelativePaths = Set(
            sortedDocs
                .filter { !$0.segments.isEmpty || $0.isBinary }
                .map { $0.fileItem.relativePath }
        )
        documentLoadGeneration &+= 1
    }

    // MARK: - Раскрытие скрытых строк контекста (AC-3)

    /// Раскрывает скрытый диапазон неизменённых строк `rangeID` внутри карточки файла `fileID` (`AC-3`).
    public func expandCollapsedRange(
        fileID: UUID,
        rangeID: UUID,
        maxExpandLines: Int = AgentFileDiffDocument.defaultExpandStepLineCount
    ) {
        guard let index = documents.firstIndex(where: { $0.id == fileID }) else {
            return
        }
        documents[index] = documents[index].expandingCollapsedRange(
            id: rangeID,
            maxExpandLines: maxExpandLines
        )
    }

    // MARK: - Выборочный и глобальный откат изменений (AC-2, AC-4, AC-5)

    /// Откатывает изменения в одном файле `fileItem`, удаляет его карточку из потока и автоматически закрывает модалку,
    /// если в списке больше не осталось файлов (`AC-2`, `AC-5`).
    public func revertFile(_ fileItem: AgentChangedFileItem) async {
        guard !isReverting else {
            return
        }
        isReverting = true
        defer { isReverting = false }

        let succeeded = await onRevertFile?(fileItem) ?? true
        guard succeeded else {
            return
        }

        documents.removeAll {
            $0.id == fileItem.id || $0.fileItem.relativePath == fileItem.relativePath
        }

        if documents.isEmpty {
            onDismiss?()
        }
    }

    /// Откатывает все незакоммиченные изменения рабочей области и немедленно закрывает модальное окно (`AC-4`, `AC-5`).
    public func revertAllChanges() async {
        guard !isReverting, !documents.isEmpty else {
            return
        }
        isReverting = true
        defer { isReverting = false }

        let succeeded = await onRevertAllFiles?() ?? true
        guard succeeded else {
            return
        }

        documents.removeAll()
        onDismiss?()
    }

    // MARK: - Интеграция с внешней IDE (AC-2, AC-4)

    /// Открывает конкретный файл `fileItem` в настроенной внешней IDE (`AC-2`).
    public func openFileInIDE(_ fileItem: AgentChangedFileItem) {
        guard let externalIDE else {
            return
        }
        onOpenFileInIDE?(fileItem, externalIDE)
    }

    /// Выполняет действие левой кнопки нижнего футера:
    /// - если IDE настроена — открывает корневую рабочую директорию в ней;
    /// - если IDE не выбрана (`+ Add IDE`) — закрывает модалку диффа и открывает `Settings -> Appearance` (`AC-4`).
    public func performFooterIDEAction() {
        if let externalIDE {
            onOpenProjectInIDE?(externalIDE)
        } else {
            onDismiss?()
            onRequestAddIDE?()
        }
    }
}
