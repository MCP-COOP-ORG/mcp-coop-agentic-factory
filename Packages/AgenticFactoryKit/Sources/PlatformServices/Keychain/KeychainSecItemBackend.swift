// ABOUTME: PlatformServices/Keychain/KeychainSecItemBackend.swift
// ROLE: Struct-witness адаптер системных вызовов SecItem с приоритетом Data Protection Keychain и фолбэком на legacy.
// BOUNDARIES: Изолирован в PlatformServices; запрещены зависимости от UI, Domain-сторов и модальных диалогов при миграции.
// CONTEXT: Обеспечивает общий доступ Debug/Release сборок к сейфу Keychain по Team ID + Bundle ID и тестируемость без ОС-диалогов.

package import Foundation
import LocalAuthentication
import Security

/// Низкоуровневый драйвер `SecItem*` с явным выбором Data Protection Keychain или legacy-хранилища.
package struct KeychainSecItemDriver: Sendable {
    package var exists: @Sendable (_ query: [String: String], _ useDataProtection: Bool, _ allowUI: Bool) -> OSStatus
    package var update: @Sendable (_ query: [String: String], _ data: Data, _ useDataProtection: Bool) -> OSStatus
    package var add: @Sendable (_ query: [String: String], _ data: Data, _ useDataProtection: Bool) -> OSStatus
    package var copyMatching: @Sendable (
        _ query: [String: String],
        _ useDataProtection: Bool,
        _ allowUI: Bool
    ) -> (status: OSStatus, data: Data?)
    package var delete: @Sendable (_ query: [String: String], _ useDataProtection: Bool) -> OSStatus

    package init(
        exists: @escaping @Sendable (_ query: [String: String], _ useDataProtection: Bool, _ allowUI: Bool) -> OSStatus,
        update: @escaping @Sendable (_ query: [String: String], _ data: Data, _ useDataProtection: Bool) -> OSStatus,
        add: @escaping @Sendable (_ query: [String: String], _ data: Data, _ useDataProtection: Bool) -> OSStatus,
        copyMatching: @escaping @Sendable (
            _ query: [String: String],
            _ useDataProtection: Bool,
            _ allowUI: Bool
        ) -> (status: OSStatus, data: Data?),
        delete: @escaping @Sendable (_ query: [String: String], _ useDataProtection: Bool) -> OSStatus
    ) {
        self.exists = exists
        self.update = update
        self.add = add
        self.copyMatching = copyMatching
        self.delete = delete
    }
}

/// Абстракция системных вызовов `SecItem*` для детерминированного модульного тестирования веток ошибок без диалогов
/// macOS.
package struct KeychainSecItemBackend: Sendable {
    package var exists: @Sendable (_ query: [String: String]) -> OSStatus
    package var update: @Sendable (_ query: [String: String], _ attributesData: Data) -> OSStatus
    package var add: @Sendable (_ query: [String: String], _ valueData: Data) -> OSStatus
    package var copyMatching: @Sendable (_ query: [String: String]) -> (status: OSStatus, data: Data?)
    package var delete: @Sendable (_ query: [String: String]) -> OSStatus

    package init(
        exists: @escaping @Sendable (_ query: [String: String]) -> OSStatus,
        update: @escaping @Sendable (_ query: [String: String], _ attributesData: Data) -> OSStatus,
        add: @escaping @Sendable (_ query: [String: String], _ valueData: Data) -> OSStatus,
        copyMatching: @escaping @Sendable (_ query: [String: String]) -> (status: OSStatus, data: Data?),
        delete: @escaping @Sendable (_ query: [String: String]) -> OSStatus
    ) {
        self.exists = exists
        self.update = update
        self.add = add
        self.copyMatching = copyMatching
        self.delete = delete
    }

    package static let live = makeDataProtectionAware(
        driver: KeychainSecItemDriver(
            exists: secItemExists,
            update: secItemUpdate,
            add: secItemAdd,
            copyMatching: secItemCopyMatching,
            delete: secItemDelete
        )
    )

    /// Строит бэкенд с приоритетом Data Protection Keychain, тихой миграцией из legacy и очисткой legacy при удалении.
    package static func makeDataProtectionAware(driver: KeychainSecItemDriver) -> Self {
        Self(
            exists: { baseQuery in
                let dpStatus = driver.exists(baseQuery, true, true)
                if dpStatus == errSecMissingEntitlement {
                    return driver.exists(baseQuery, false, true)
                }
                if dpStatus == errSecItemNotFound {
                    let legacyStatus = driver.exists(baseQuery, false, false)
                    if legacyStatus == errSecSuccess {
                        return errSecSuccess
                    }
                }
                return dpStatus
            },
            update: { baseQuery, data in
                let dpStatus = driver.update(baseQuery, data, true)
                if dpStatus == errSecMissingEntitlement {
                    return driver.update(baseQuery, data, false)
                }
                return dpStatus
            },
            add: { baseQuery, data in
                let dpStatus = driver.add(baseQuery, data, true)
                if dpStatus == errSecMissingEntitlement {
                    return driver.add(baseQuery, data, false)
                }
                return dpStatus
            },
            copyMatching: { baseQuery in
                let dpResult = driver.copyMatching(baseQuery, true, true)
                if dpResult.status == errSecMissingEntitlement {
                    return driver.copyMatching(baseQuery, false, true)
                }
                if dpResult.status == errSecItemNotFound {
                    let legacy = driver.copyMatching(baseQuery, false, false)
                    if legacy.status == errSecSuccess, let migratedData = legacy.data {
                        _ = driver.add(baseQuery, migratedData, true)
                        return legacy
                    }
                }
                return dpResult
            },
            delete: { baseQuery in
                let dpStatus = driver.delete(baseQuery, true)
                if dpStatus == errSecMissingEntitlement {
                    return driver.delete(baseQuery, false)
                }
                let legacyStatus = driver.delete(baseQuery, false)
                if dpStatus == errSecItemNotFound, legacyStatus == errSecSuccess {
                    return errSecSuccess
                }
                return dpStatus
            }
        )
    }

    private static func makeQuery(_ baseQuery: [String: String], useDataProtection: Bool) -> [String: Any] {
        var query: [String: Any] = baseQuery
        query[kSecClass as String] = kSecClassGenericPassword
        if useDataProtection {
            query[kSecUseDataProtectionKeychain as String] = true
        }
        return query
    }

    private static func secItemExists(
        _ baseQuery: [String: String],
        useDataProtection: Bool,
        allowUI: Bool
    ) -> OSStatus {
        var query = makeQuery(baseQuery, useDataProtection: useDataProtection)
        query[kSecReturnAttributes as String] = true
        query[kSecReturnData as String] = false
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        if !allowUI {
            let context = LAContext()
            context.interactionNotAllowed = true
            query[kSecUseAuthenticationContext as String] = context
        }
        var result: AnyObject?
        return unsafe SecItemCopyMatching(query as CFDictionary, &result)
    }

    private static func secItemCopyMatching(
        _ baseQuery: [String: String],
        useDataProtection: Bool,
        allowUI: Bool
    ) -> (status: OSStatus, data: Data?) {
        var query = makeQuery(baseQuery, useDataProtection: useDataProtection)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        if !allowUI {
            let context = LAContext()
            context.interactionNotAllowed = true
            query[kSecUseAuthenticationContext as String] = context
        }
        var result: AnyObject?
        let status = unsafe SecItemCopyMatching(query as CFDictionary, &result)
        return (status, result as? Data)
    }

    private static func secItemUpdate(_ baseQuery: [String: String], data: Data, useDataProtection: Bool) -> OSStatus {
        let query = makeQuery(baseQuery, useDataProtection: useDataProtection)
        let updateAttrs: [String: Any] = [kSecValueData as String: data]
        return SecItemUpdate(query as CFDictionary, updateAttrs as CFDictionary)
    }

    private static func secItemAdd(_ baseQuery: [String: String], data: Data, useDataProtection: Bool) -> OSStatus {
        var query = makeQuery(baseQuery, useDataProtection: useDataProtection)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(query as CFDictionary, nil)
    }

    private static func secItemDelete(_ baseQuery: [String: String], useDataProtection: Bool) -> OSStatus {
        SecItemDelete(makeQuery(baseQuery, useDataProtection: useDataProtection) as CFDictionary)
    }
}
