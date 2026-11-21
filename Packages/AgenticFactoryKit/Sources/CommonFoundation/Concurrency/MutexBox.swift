// ABOUTME: CommonFoundation/Concurrency/MutexBox.swift
// ROLE: Универсальный потокобезопасный контейнер поверх Synchronization.Mutex для синхронного доступа к изменяемому состоянию.
// BOUNDARIES: Запрещено использовать устаревший NSLock, семафоры и @unchecked Sendable обходные пути.
// CONTEXT: .context/entities/modules/mod-domain.md

import Synchronization

/// Потокобезопасный контейнер на базе `Synchronization.Mutex` для синхронной защиты разделяемого состояния.
package final class MutexBox<Value: Sendable>: Sendable {
    private let storage: Mutex<Value>

    /// Инициализирует контейнер заданным начальным значением.
    package init(_ initialValue: Value) {
        self.storage = Mutex(initialValue)
    }

    /// Выполняет синхронную операцию внутри критической секции блокировки с прямым доступом к изменяемому значению.
    package func withLock<R>(_ body: (inout sending Value) throws -> sending R) rethrows -> R {
        try storage.withLock { value in
            try body(&value)
        }
    }

    /// Считывает снимок текущего состояния под блокировкой без модификации.
    package func read<R>(_ body: (Value) throws -> sending R) rethrows -> R {
        try storage.withLock { value in
            try body(value)
        }
    }

    /// Модифицирует состояние под блокировкой и возвращает результат замыкания.
    // periphery:ignore
    package func mutate<R>(_ body: (inout sending Value) throws -> sending R) rethrows -> R {
        try storage.withLock { value in
            try body(&value)
        }
    }

    /// Текущее значение состояния под атомарной блокировкой.
    package var value: Value {
        get { storage.withLock { $0 } }
        set { storage.withLock { $0 = newValue } }
    }

    /// Атомарно заменяет текущее значение новым и возвращает предыдущее значение.
    package func swap(_ newValue: Value) -> Value {
        storage.withLock { current in
            let previous = current
            current = newValue
            return previous
        }
    }
}

/// Потокобезопасный целочисленный счётчик без actor-hop и оверхеда очередей задач.
package final class AtomicCounter: Sendable {
    private let storage: Mutex<Int>

    /// Создаёт счётчик с начальным значением (по умолчанию 0).
    package init(_ initialValue: Int = 0) {
        self.storage = Mutex(initialValue)
    }

    /// Инкрементирует счётчик на единицу и возвращает обновлённое значение.
    @discardableResult
    package func increment() -> Int {
        storage.withLock { value in
            value += 1
            return value
        }
    }

    /// Декрементирует счётчик на единицу и возвращает обновлённое значение.
    // periphery:ignore
    @discardableResult
    package func decrement() -> Int {
        storage.withLock { value in
            value -= 1
            return value
        }
    }

    /// Прибавляет произвольное дельта-значение и возвращает новое состояние счётчика.
    // periphery:ignore
    @discardableResult
    package func add(_ delta: Int) -> Int {
        storage.withLock { value in
            value += delta
            return value
        }
    }

    /// Сбрасывает счётчик в указанное значение и возвращает прежнее значение.
    // periphery:ignore
    @discardableResult
    package func reset(to newValue: Int = 0) -> Int {
        storage.withLock { value in
            let previous = value
            value = newValue
            return previous
        }
    }

    /// Текущее значение счётчика.
    // periphery:ignore
    package var value: Int {
        storage.withLock { $0 }
    }
}
