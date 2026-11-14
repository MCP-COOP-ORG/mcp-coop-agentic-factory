// ABOUTME: CommonFoundationTests/ConcurrencyPrimitivesTests.swift
// ROLE: Модульные тесты потокобезопасного контейнера MutexBox, счётчика AtomicCounter и координатора CoalescingGate.
// BOUNDARIES: Запрещено использовать устаревший XCTest, сторонние блокировки и глобальное мутабельное состояние.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation
import Testing
import CommonFoundation

@Suite("MutexBox & AtomicCounter Concurrency Primitives")
struct MutexBoxTests {
    @Test("Инициализирует MutexBox и выполняет безопасное синхронное чтение")
    func initialValueAndDirectRead() {
        let box = MutexBox<String>("initial")
        #expect(box.value == "initial")
        let readResult = box.read { $0.uppercased() }
        #expect(readResult == "INITIAL")
    }

    @Test("Модифицирует состояние под блокировкой и возвращает вычисленный результат")
    func mutateModifiesStateAndReturnsResult() {
        let box = MutexBox<[Int]>([1, 2, 3])
        let newCount = box.mutate { items in
            items.append(4)
            return items.count
        }
        #expect(newCount == 4)
        #expect(box.value == [1, 2, 3, 4])
    }

    @Test("Атомарно заменяет значение через swap и возвращает предшествующее значение")
    func swapReplacesValueAndReturnsPrevious() {
        let box = MutexBox<Int>(42)
        let old = box.swap(100)
        #expect(old == 42)
        #expect(box.value == 100)
    }

    @Test("Корректно пробрасывает пользовательские ошибки из read и mutate")
    func rethrowsErrorsFromMutateAndRead() {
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

    @Test("Обеспечивает гонку-безопасную модификацию под параллельной нагрузкой withTaskGroup")
    func parallelMutationsWithTaskGroup() async {
        let box = MutexBox<[Int]>([])
        let taskCount = 50

        await withTaskGroup(of: Void.self) { group in
            for i in 0..<taskCount {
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

    @Test("AtomicCounter выполняет атомарные инкременты, декременты, add и reset")
    func atomicCounterOperations() {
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

    @Test("AtomicCounter корректно суммирует параллельные операции в конкурентных задачах")
    func atomicCounterParallelIncrements() async {
        let counter = AtomicCounter(0)
        let iterations = 100

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<iterations {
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
    @Test("Дедуплицирует конкурентные задачи для одного ключа в единственный вызов операции")
    func deduplicatesConcurrentTasksForSameKey() async throws {
        let gate = CoalescingGate<String, Int>()
        let executionCounter = AtomicCounter(0)
        let concurrentRequests = 10

        let results = try await withThrowingTaskGroup(of: Int.self) { group in
            for _ in 0..<concurrentRequests {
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

    @Test("Выполняет разные ключи независимо и параллельно")
    func executesDistinctKeysIndependently() async throws {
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

    @Test("Очищает ключ реестра после успешного завершения и позволяет повторный вызов")
    func cleansUpKeyAfterCompletion() async throws {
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

    @Test("Очищает ключ реестра при выбросе ошибки и позволяет повторный запуск")
    func cleansUpKeyWhenOperationThrows() async {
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
}
