// ABOUTME: CommonFoundationTests/ConcurrencyPrimitivesTests.swift
// ROLE: Модульные тесты потокобезопасного контейнера MutexBox, счётчика AtomicCounter и координатора CoalescingGate.
// BOUNDARIES: Запрещено использовать устаревший XCTest, сторонние блокировки и глобальное мутабельное состояние.
// CONTEXT: .context/entities/modules/mod-domain.md

import CommonFoundation
import Foundation
import Testing

@Suite("MutexBox & AtomicCounter Concurrency Primitives")
struct MutexBoxTests {
    @Test
    func `Инициализирует MutexBox и выполняет безопасное синхронное чтение`() {
        let box = MutexBox<String>("initial")
        #expect(box.value == "initial")
        let readResult = box.read { $0.uppercased() }
        #expect(readResult == "INITIAL")
    }

    @Test
    func `Модифицирует состояние под блокировкой и возвращает вычисленный результат`() {
        let box = MutexBox<[Int]>([1, 2, 3])
        let newCount = box.mutate { items in
            items.append(4)
            return items.count
        }
        #expect(newCount == 4)
        #expect(box.value == [1, 2, 3, 4])
    }

    @Test
    func `Атомарно заменяет значение через swap и возвращает предшествующее значение`() {
        let box = MutexBox<Int>(42)
        let old = box.swap(100)
        #expect(old == 42)
        #expect(box.value == 100)
    }

    @Test
    func `Корректно пробрасывает пользовательские ошибки из read и mutate`() {
        struct SampleError: Error, Equatable {}
        let box = MutexBox<Int>(10)

        #expect(throws: SampleError.self) {
            try box.read { _ in throw SampleError() }
        }

        #expect(throws: SampleError.self) {
            try box.mutate { _ in throw SampleError() }
        }
        #expect(box.value == 10)
    }

    @Test
    func `Обеспечивает гонку-безопасную модификацию под параллельной нагрузкой withTaskGroup`() async {
        let box = MutexBox<[Int]>([])
        let taskCount = 50

        await withTaskGroup(of: Void.self) { group in
            for i in 0 ..< taskCount {
                group.addTask {
                    box.mutate { items in
                        items.append(i)
                    }
                }
            }
        }

        let recordedItems = box.value
        #expect(recordedItems.count == taskCount)
        let uniqueCount = Set(recordedItems).count
        #expect(uniqueCount == taskCount)
    }

    @Test
    func `AtomicCounter выполняет атомарные инкременты, декременты, add и reset`() {
        let counter = AtomicCounter(10)
        #expect(counter.value == 10)
        #expect(counter.increment() == 11)
        #expect(counter.decrement() == 10)
        #expect(counter.add(5) == 15)
        #expect(counter.value == 15)
        let prev = counter.reset(to: 0)
        #expect(prev == 15)
        #expect(counter.value == 0)
    }

    @Test
    func `AtomicCounter корректно суммирует параллельные операции в конкурентных задачах`() async {
        let counter = AtomicCounter(0)
        let iterations = 100

        await withTaskGroup(of: Void.self) { group in
            for _ in 0 ..< iterations {
                group.addTask {
                    counter.increment()
                }
            }
        }

        #expect(counter.value == iterations)
    }
}

@Suite("CoalescingGate Single-Flight Coordination")
struct CoalescingGateTests {
    @Test
    func `Дедуплицирует конкурентные задачи для одного ключа в единственный вызов операции`() async throws {
        let gate = CoalescingGate<String, Int>()
        let executionCounter = AtomicCounter(0)
        let concurrentRequests = 10

        let results = try await withThrowingTaskGroup(of: Int.self) { group in
            for _ in 0 ..< concurrentRequests {
                group.addTask {
                    try await gate.execute(key: "resource_alpha") {
                        executionCounter.increment()
                        try await Task.sleep(for: .milliseconds(30))
                        return 42
                    }
                }
            }

            var outputs: [Int] = []
            for try await value in group {
                outputs.append(value)
            }
            return outputs
        }

        #expect(results.count == concurrentRequests)
        #expect(results.allSatisfy { $0 == 42 })
        #expect(executionCounter.value == 1)
        #expect(gate.inFlightCount == 0)
    }

    @Test
    func `Выполняет разные ключи независимо и параллельно`() async throws {
        let gate = CoalescingGate<String, String>()
        let counterA = AtomicCounter(0)
        let counterB = AtomicCounter(0)

        async let taskA = gate.execute(key: "key_a") {
            counterA.increment()
            return "result_a"
        }
        async let taskB = gate.execute(key: "key_b") {
            counterB.increment()
            return "result_b"
        }

        let (resA, resB) = try await (taskA, taskB)
        #expect(resA == "result_a")
        #expect(resB == "result_b")
        #expect(counterA.value == 1)
        #expect(counterB.value == 1)
        #expect(gate.inFlightCount == 0)
    }

    @Test
    func `Очищает ключ реестра после успешного завершения и позволяет повторный вызов`() async throws {
        let gate = CoalescingGate<String, Int>()
        let invocationCounter = AtomicCounter(0)

        let first = try await gate.execute(key: "reusable_key") {
            invocationCounter.increment()
            return 100
        }
        #expect(first == 100)
        #expect(gate.inFlightCount == 0)

        let second = try await gate.execute(key: "reusable_key") {
            invocationCounter.increment()
            return 200
        }
        #expect(second == 200)
        #expect(invocationCounter.value == 2)
        #expect(gate.inFlightCount == 0)
    }

    @Test
    func `Очищает ключ реестра при выбросе ошибки и позволяет повторный запуск`() async {
        struct TestFailure: Error, Equatable {}
        let gate = CoalescingGate<String, String>()
        let tries = AtomicCounter(0)

        await #expect(throws: TestFailure.self) {
            try await gate.execute(key: "failing_key") {
                tries.increment()
                throw TestFailure()
            }
        }
        #expect(gate.inFlightCount == 0)
        #expect(tries.value == 1)

        let fallbackResult = try? await gate.execute(key: "failing_key") {
            tries.increment()
            return "recovered"
        }
        #expect(fallbackResult == "recovered")
        #expect(tries.value == 2)
    }

    @Test
    func `Отмена одного ожидающего в CoalescingGate не отменяет операцию для остальных, а отмена всех очищает слот`(
    ) async throws {
        let gate = CoalescingGate<String, String>()
        let leaderTask = Task {
            try await gate.execute(key: "shared_key") {
                try await Task.sleep(for: .milliseconds(80))
                return "shared_done"
            }
        }
        await Task.yield()

        let cancelledWaiter = Task {
            try await gate.execute(key: "shared_key") { "unused" }
        }
        await Task.yield()
        cancelledWaiter.cancel()

        await #expect(throws: CancellationError.self) {
            _ = try await cancelledWaiter.value
        }
        #expect(try await leaderTask.value == "shared_done")
        #expect(gate.inFlightCount == 0)

        let soleTask = Task {
            try await gate.execute(key: "cancel_all_key") {
                try await Task.sleep(for: .seconds(5))
                return "unreachable"
            }
        }
        await Task.yield()
        soleTask.cancel()
        await #expect(throws: CancellationError.self) {
            _ = try await soleTask.value
        }
        #expect(gate.inFlightCount == 0)
    }
}
