// ABOUTME: EngineRuntimeTests/EngineRuntimeTestHelpers.swift
// ROLE: Переиспользуемые in-memory стабы и хелперы для тестов EngineRuntimeTests.
// BOUNDARIES: Только для тестового таргета EngineRuntimeTests; без сетевого и дискового I/O.
// CONTEXT: Общие тестовые двойники для сьютов EngineRuntimeTests.

import CommonFoundation
import Domain
import Foundation

final class InMemoryTestKeychainStore: LLMKeychainStoring, Sendable {
    private let keys: MutexBox<[UUID: String]>

    init(_ initial: [UUID: String] = [:]) {
        self.keys = MutexBox(initial)
    }

    func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        keys.withLock { $0[modelID] = apiKey }
    }

    func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        keys.withLock { $0[modelID] }
    }

    func deleteAPIKey(forModelID modelID: UUID) throws {
        keys.withLock { _ = $0.removeValue(forKey: modelID) }
    }
}
