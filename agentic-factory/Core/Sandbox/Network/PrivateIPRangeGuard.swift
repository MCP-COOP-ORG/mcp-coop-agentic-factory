//
//  PrivateIPRangeGuard.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Network
//  Пост-DNS защита от SSRF и DNS Rebinding: валидация IPv4/IPv6 адресов, блокировка loopback/RFC1918/CGNAT/link-local/cloud-metadata диапазонов и безопасный резолвер хостов (AC-6 / Sendable / Typed Throws)
//

import Darwin
import Foundation

// MARK: - Ошибки анти-SSRF валидации (PrivateIPRangeGuardError)

/// Типизированные ошибки проверки сетевого назначения и разрешения DNS (`AC-6`).
nonisolated public enum PrivateIPRangeGuardError: Error, LocalizedError, Sendable, Equatable {
    case emptyHost
    case invalidPort(UInt16)
    case unparseableIPAddress(String)
    case blockedIPAddress(host: String, resolvedIP: String, reason: String)
    case dnsResolutionFailed(host: String, reason: String)

    public var errorDescription: String? {
        switch self {
        case .emptyHost:
            return "Target host must not be empty."
        case let .invalidPort(port):
            return "Target port \(port) is invalid."
        case let .unparseableIPAddress(ip):
            return "Unable to parse IP address '\(ip)'."
        case let .blockedIPAddress(host, resolvedIP, reason):
            return "Outbound connection to '\(host)' (\(resolvedIP)) blocked by SSRF guard: \(reason)."
        case let .dnsResolutionFailed(host, reason):
            return "DNS resolution failed for '\(host)': \(reason)."
        }
    }
}

// MARK: - Анти-SSRF и DNS Rebinding фильтр (PrivateIPRangeGuard)

/// Чистый системный фильтр приватных, локальных и служебных IP-диапазонов (`AC-6`).
/// Резолвит хостнеймы на стороне хоста и возвращает проверенный IP-адрес для прямого подключения без повторного DNS-запроса.
nonisolated public enum PrivateIPRangeGuard: Sendable {
    private enum Masks {
        static let slash8Mask: UInt32 = 0xFF00_0000
        static let slash10Mask: UInt32 = 0xFFC0_0000
        static let slash12Mask: UInt32 = 0xFFF0_0000
        static let slash16Mask: UInt32 = 0xFFFF_0000
        static let slash4Mask: UInt32 = 0xF000_0000

        static let unspecifiedZeroNet: UInt32 = 0x0000_0000       // 0.0.0.0/8
        static let loopbackNet: UInt32 = 0x7F00_0000              // 127.0.0.0/8
        static let exactLoopbackHost: UInt32 = 0x7F00_0001        // 127.0.0.1
        static let rfc1918ClassANet: UInt32 = 0x0A00_0000         // 10.0.0.0/8
        static let rfc1918ClassBNet: UInt32 = 0xAC10_0000         // 172.16.0.0/12
        static let rfc1918ClassCNet: UInt32 = 0xC0A8_0000         // 192.168.0.0/16
        static let cgnatNet: UInt32 = 0x6440_0000                 // 100.64.0.0/10
        static let linkLocalMetadataNet: UInt32 = 0xA9FE_0000     // 169.254.0.0/16
        static let multicastNet: UInt32 = 0xE000_0000             // 224.0.0.0/4
        static let broadcastAddress: UInt32 = 0xFFFF_FFFF         // 255.255.255.255

        static let ipv6ByteCount = 16
        static let ipv6MappedPrefixZeroCount = 10
        static let ipv6ULAFirstByteMask: UInt8 = 0xFE
        static let ipv6ULAFirstBytePrefix: UInt8 = 0xFC           // fc00::/7
        static let ipv6LinkLocalFirstByte: UInt8 = 0xFE           // fe80::/10
        static let ipv6LinkLocalSecondByteMask: UInt8 = 0xC0
        static let ipv6LinkLocalSecondBytePrefix: UInt8 = 0x80
        static let ipv6MulticastFirstByte: UInt8 = 0xFF           // ff00::/8
    }

    /// Быстрая булева проверка строкового IPv4/IPv6 адреса с опциональным белым списком loopback-портов (`AC-6`).
    public static func isAddressAllowed(
        _ ipString: String,
        port: UInt16 = 0,
        allowedLoopbackPorts: Set<UInt16> = []
    ) -> Bool {
        do {
            try validateIPAddress(ipString, host: ipString, port: port, allowedLoopbackPorts: allowedLoopbackPorts)
            return true
        } catch {
            return false
        }
    }

    /// Проверяет строковое представление IPv4 или IPv6 адреса и выбрасывает ошибку при попадании в запрещённый диапазон (`AC-6`).
    public static func validateIPAddress(
        _ ipString: String,
        host: String? = nil,
        port: UInt16 = 0,
        allowedLoopbackPorts: Set<UInt16> = []
    ) throws(PrivateIPRangeGuardError) {
        let cleaned = sanitizeIPLiteral(ipString)
        let effectiveHost = host ?? cleaned
        guard !cleaned.isEmpty else {
            throw .unparseableIPAddress(ipString)
        }

        var addr4 = in_addr()
        if cleaned.withCString({ inet_pton(AF_INET, $0, &addr4) }) == 1 {
            let hostOrderIPv4 = UInt32(bigEndian: addr4.s_addr)
            if let blockReason = blockReasonForIPv4(hostOrderIPv4, port: port, allowedLoopbackPorts: allowedLoopbackPorts) {
                throw .blockedIPAddress(host: effectiveHost, resolvedIP: cleaned, reason: blockReason)
            }
            return
        }

        var addr6 = in6_addr()
        if cleaned.withCString({ inet_pton(AF_INET6, $0, &addr6) }) == 1 {
            let bytes = ipv6Bytes(from: addr6)
            if let blockReason = blockReasonForIPv6(bytes, port: port, allowedLoopbackPorts: allowedLoopbackPorts) {
                throw .blockedIPAddress(host: effectiveHost, resolvedIP: cleaned, reason: blockReason)
            }
            return
        }

        throw .unparseableIPAddress(ipString)
    }

    /// Валидирует структуру `sockaddr` из `getaddrinfo` и возвращает канонический текстовый IP (`AC-6`).
    public static func validateSockAddr(
        _ addressPointer: UnsafePointer<sockaddr>,
        host: String? = nil,
        port: UInt16 = 0,
        allowedLoopbackPorts: Set<UInt16> = []
    ) throws(PrivateIPRangeGuardError) -> String {
        let family = Int32(addressPointer.pointee.sa_family)
        if family == AF_INET {
            let sinPtr = UnsafeRawPointer(addressPointer).assumingMemoryBound(to: sockaddr_in.self)
            var addr = sinPtr.pointee.sin_addr
            var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET, &addr, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil else {
                throw .unparseableIPAddress("<AF_INET>")
            }
            let ipText = String(cString: buffer)
            let hostOrderIPv4 = UInt32(bigEndian: addr.s_addr)
            if let reason = blockReasonForIPv4(hostOrderIPv4, port: port, allowedLoopbackPorts: allowedLoopbackPorts) {
                throw .blockedIPAddress(host: host ?? ipText, resolvedIP: ipText, reason: reason)
            }
            return ipText
        }

        if family == AF_INET6 {
            let sin6Ptr = UnsafeRawPointer(addressPointer).assumingMemoryBound(to: sockaddr_in6.self)
            var addr6 = sin6Ptr.pointee.sin6_addr
            var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            guard inet_ntop(AF_INET6, &addr6, &buffer, socklen_t(INET6_ADDRSTRLEN)) != nil else {
                throw .unparseableIPAddress("<AF_INET6>")
            }
            let ipText = String(cString: buffer)
            let bytes = ipv6Bytes(from: addr6)
            if let reason = blockReasonForIPv6(bytes, port: port, allowedLoopbackPorts: allowedLoopbackPorts) {
                throw .blockedIPAddress(host: host ?? ipText, resolvedIP: ipText, reason: reason)
            }
            return ipText
        }

        throw .unparseableIPAddress("<family:\(family)>")
    }

    /// Резолвит хост через `getaddrinfo`, проверяет ВСЕ возвращённые A/AAAA-записи (защита от DNS Rebinding)
    /// и возвращает первый проверенный IP-адрес для прямого сокетного подключения (`AC-6`).
    public static func resolveAndValidateHost(
        _ host: String,
        port: UInt16,
        allowedLoopbackPorts: Set<UInt16> = []
    ) throws(PrivateIPRangeGuardError) -> String {
        guard port > 0 else {
            throw .invalidPort(port)
        }
        let normalizedHost = sanitizeHostInput(host)
        guard !normalizedHost.isEmpty else {
            throw .emptyHost
        }

        // Если передан готовый IP-литерал, проверяем его напрямую без обращения к системному DNS.
        var literalAddr4 = in_addr()
        if normalizedHost.withCString({ inet_pton(AF_INET, $0, &literalAddr4) }) == 1 {
            try validateIPAddress(normalizedHost, host: normalizedHost, port: port, allowedLoopbackPorts: allowedLoopbackPorts)
            return normalizedHost
        }
        var literalAddr6 = in6_addr()
        if normalizedHost.withCString({ inet_pton(AF_INET6, $0, &literalAddr6) }) == 1 {
            try validateIPAddress(normalizedHost, host: normalizedHost, port: port, allowedLoopbackPorts: allowedLoopbackPorts)
            return normalizedHost
        }

        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        hints.ai_protocol = IPPROTO_TCP

        var infoPointer: UnsafeMutablePointer<addrinfo>?
        let status = getaddrinfo(normalizedHost, String(port), &hints, &infoPointer)
        guard status == 0, let firstInfo = infoPointer else {
            let message = status != 0 ? String(cString: gai_strerror(status)) : "No address records returned"
            throw .dnsResolutionFailed(host: normalizedHost, reason: message)
        }
        defer { freeaddrinfo(firstInfo) }

        var firstValidatedIPv4: String?
        var firstValidatedIPv6: String?
        var cursor: UnsafeMutablePointer<addrinfo>? = firstInfo

        while let entry = cursor {
            defer { cursor = entry.pointee.ai_next }
            guard let sockAddr = entry.pointee.ai_addr else { continue }
            let family = Int32(sockAddr.pointee.sa_family)
            guard family == AF_INET || family == AF_INET6 else { continue }

            let validatedIP = try validateSockAddr(
                sockAddr,
                host: normalizedHost,
                port: port,
                allowedLoopbackPorts: allowedLoopbackPorts
            )
            if family == AF_INET && firstValidatedIPv4 == nil {
                firstValidatedIPv4 = validatedIP
            } else if family == AF_INET6 && firstValidatedIPv6 == nil {
                firstValidatedIPv6 = validatedIP
            }
        }

        if let preferredIPv4 = firstValidatedIPv4 {
            return preferredIPv4
        }
        if let fallbackIPv6 = firstValidatedIPv6 {
            return fallbackIPv6
        }
        throw .dnsResolutionFailed(host: normalizedHost, reason: "No usable IPv4 or IPv6 records")
    }

    // MARK: - Внутренние классификаторы диапазонов IPv4 и IPv6

    private static func blockReasonForIPv4(
        _ ipv4: UInt32,
        port: UInt16,
        allowedLoopbackPorts: Set<UInt16>
    ) -> String? {
        if (ipv4 & Masks.slash8Mask) == Masks.loopbackNet {
            if ipv4 == Masks.exactLoopbackHost && port > 0 && allowedLoopbackPorts.contains(port) {
                return nil
            }
            return "Loopback range 127.0.0.0/8"
        }
        if (ipv4 & Masks.slash8Mask) == Masks.unspecifiedZeroNet {
            return "Unspecified network 0.0.0.0/8"
        }
        if (ipv4 & Masks.slash8Mask) == Masks.rfc1918ClassANet {
            return "Private RFC1918 network 10.0.0.0/8"
        }
        if (ipv4 & Masks.slash12Mask) == Masks.rfc1918ClassBNet {
            return "Private RFC1918 network 172.16.0.0/12"
        }
        if (ipv4 & Masks.slash16Mask) == Masks.rfc1918ClassCNet {
            return "Private RFC1918 network 192.168.0.0/16"
        }
        if (ipv4 & Masks.slash10Mask) == Masks.cgnatNet {
            return "Carrier-grade NAT RFC6598 network 100.64.0.0/10"
        }
        if (ipv4 & Masks.slash16Mask) == Masks.linkLocalMetadataNet {
            return "Link-local / cloud metadata network 169.254.0.0/16"
        }
        if (ipv4 & Masks.slash4Mask) == Masks.multicastNet {
            return "Multicast network 224.0.0.0/4"
        }
        if ipv4 == Masks.broadcastAddress {
            return "Limited broadcast address 255.255.255.255"
        }
        return nil
    }

    private static func blockReasonForIPv6(
        _ bytes: [UInt8],
        port: UInt16,
        allowedLoopbackPorts: Set<UInt16>
    ) -> String? {
        guard bytes.count == Masks.ipv6ByteCount else {
            return "Malformed IPv6 byte length"
        }

        // Проверка IPv4-mapped IPv6 адресов ::ffff:a.b.c.d (::ffff:0:0/96).
        let isIPv4Mapped = bytes[0..<Masks.ipv6MappedPrefixZeroCount].allSatisfy({ $0 == 0 })
            && bytes[10] == 0xFF
            && bytes[11] == 0xFF
        if isIPv4Mapped {
            let mappedIPv4 = (UInt32(bytes[12]) << 24)
                | (UInt32(bytes[13]) << 16)
                | (UInt32(bytes[14]) << 8)
                | UInt32(bytes[15])
            if let mappedReason = blockReasonForIPv4(mappedIPv4, port: port, allowedLoopbackPorts: allowedLoopbackPorts) {
                return "IPv4-mapped IPv6 (\(mappedReason))"
            }
            return nil
        }

        // Loopback ::1
        if bytes[0..<15].allSatisfy({ $0 == 0 }) && bytes[15] == 1 {
            if port > 0 && allowedLoopbackPorts.contains(port) {
                return nil
            }
            return "IPv6 loopback ::1"
        }

        // Unspecified ::
        if bytes.allSatisfy({ $0 == 0 }) {
            return "IPv6 unspecified address ::"
        }

        // Unique Local Address fc00::/7
        if (bytes[0] & Masks.ipv6ULAFirstByteMask) == Masks.ipv6ULAFirstBytePrefix {
            return "IPv6 Unique Local Address fc00::/7"
        }

        // Link-local fe80::/10
        if bytes[0] == Masks.ipv6LinkLocalFirstByte
            && (bytes[1] & Masks.ipv6LinkLocalSecondByteMask) == Masks.ipv6LinkLocalSecondBytePrefix {
            return "IPv6 link-local fe80::/10"
        }

        // Multicast ff00::/8
        if bytes[0] == Masks.ipv6MulticastFirstByte {
            return "IPv6 multicast ff00::/8"
        }

        return nil
    }

    private static func ipv6Bytes(from address: in6_addr) -> [UInt8] {
        withUnsafeBytes(of: address) { Array($0) }
    }

    private static func sanitizeIPLiteral(_ raw: String) -> String {
        var cleaned = sanitizeHostInput(raw)
        if let zoneIndex = cleaned.firstIndex(of: "%") {
            cleaned = String(cleaned[..<zoneIndex])
        }
        return cleaned
    }

    private static func sanitizeHostInput(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") && trimmed.count >= 2 {
            trimmed = String(trimmed.dropFirst().dropLast())
        }
        while trimmed.hasSuffix(".") {
            trimmed.removeLast()
        }
        return trimmed.lowercased()
    }
}
