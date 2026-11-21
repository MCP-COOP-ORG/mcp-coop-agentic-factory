// ABOUTME: EngineSandbox/NetworkGuard/PrivateIPRangeGuard.swift
// ROLE: Пост-DNS защита от SSRF и DNS Rebinding с проверкой IPv4/IPv6 CIDR-диапазонов (loopback, RFC1918, CGNAT, link-local, metadata).
// BOUNDARIES: Запрещены установление TCP-соединений, зависимости от UI/AppStrings и нетипизированные ошибки.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Darwin
package import Foundation
import Domain

/// Типизированные ошибки анти-SSRF проверки сетевого назначения и разрешения DNS.
package enum PrivateIPRangeGuardError: Error, LocalizedError, Sendable, Equatable {
    case emptyHost
    case invalidPort(UInt16)
    case unparseableIPAddress(String)
    case blockedIPAddress(host: String, resolvedIP: String, reason: String)
    case dnsResolutionFailed(host: String, reason: String)

    package var errorDescription: String? {
        switch self {
        case .emptyHost:
            "Target host must not be empty."
        case let .invalidPort(port):
            "Target port \(port) is invalid."
        case let .unparseableIPAddress(ip):
            "Unable to parse IP address '\(ip)'."
        case let .blockedIPAddress(host, resolvedIP, reason):
            "Outbound connection to '\(host)' (\(resolvedIP)) blocked by SSRF guard: \(reason)."
        case let .dnsResolutionFailed(host, reason):
            "DNS resolution failed for '\(host)': \(reason)."
        }
    }
}

/// Системный фильтр приватных, локальных и служебных IP-диапазонов.
/// Резолвит хостнеймы на стороне хоста и проверяет все записи `A`/`AAAA` для защиты от DNS Rebinding.
package enum PrivateIPRangeGuard: Sendable {
    private enum Masks {
        static let slash8Mask: UInt32 = 0xFF00_0000
        static let slash10Mask: UInt32 = 0xFFC0_0000
        static let slash12Mask: UInt32 = 0xFFF0_0000
        static let slash16Mask: UInt32 = 0xFFFF_0000
        static let slash4Mask: UInt32 = 0xF000_0000

        static let unspecifiedZeroNet: UInt32 = 0x0000_0000
        static let loopbackNet: UInt32 = 0x7F00_0000
        static let exactLoopbackHost: UInt32 = 0x7F00_0001
        static let rfc1918ClassANet: UInt32 = 0x0A00_0000
        static let rfc1918ClassBNet: UInt32 = 0xAC10_0000
        static let rfc1918ClassCNet: UInt32 = 0xC0A8_0000
        static let cgnatNet: UInt32 = 0x6440_0000
        static let linkLocalMetadataNet: UInt32 = 0xA9FE_0000
        static let multicastNet: UInt32 = 0xE000_0000
        static let broadcastAddress: UInt32 = 0xFFFF_FFFF

        static let ipv6ByteCount = 16
        static let ipv6MappedPrefixZeroCount = 10
        static let ipv6MappedSentinelByte: UInt8 = 0xFF
        static let ipv6LoopbackZeroPrefixCount = 15
        static let ipv6LoopbackLastByte: UInt8 = 1
        static let ipv6ULAFirstByteMask: UInt8 = 0xFE
        static let ipv6ULAFirstBytePrefix: UInt8 = 0xFC
        static let ipv6LinkLocalFirstByte: UInt8 = 0xFE
        static let ipv6LinkLocalSecondByteMask: UInt8 = 0xC0
        static let ipv6LinkLocalSecondBytePrefix: UInt8 = 0x80
        static let ipv6MulticastFirstByte: UInt8 = 0xFF
        static let ipv6ZoneDelimiter: Character = "%"

        static let afInetFallbackLabel = "<AF_INET>"
        static let afInet6FallbackLabel = "<AF_INET6>"
        static let familyPrefix = "<family:"
        static let familySuffix = ">"
        static let noAddressRecordsReason = "No address records returned"
        static let noUsableRecordsReason = "No usable IPv4 or IPv6 records"

        static let reasonLoopbackRange = "Loopback range 127.0.0.0/8"
        static let reasonUnspecifiedIPv4 = "Unspecified network 0.0.0.0/8"
        static let reasonRFC1918ClassA = "Private RFC1918 network 10.0.0.0/8"
        static let reasonRFC1918ClassB = "Private RFC1918 network 172.16.0.0/12"
        static let reasonRFC1918ClassC = "Private RFC1918 network 192.168.0.0/16"
        static let reasonCGNAT = "Carrier-grade NAT RFC6598 network 100.64.0.0/10"
        static let reasonLinkLocalMetadata = "Link-local / cloud metadata network 169.254.0.0/16"
        static let reasonMulticastIPv4 = "Multicast network 224.0.0.0/4"
        static let reasonBroadcast = "Limited broadcast address 255.255.255.255"
        static let reasonMalformedIPv6 = "Malformed IPv6 byte length"
        static let reasonIPv6Loopback = "IPv6 loopback ::1"
        static let reasonIPv6Unspecified = "IPv6 unspecified address ::"
        static let reasonIPv6ULA = "IPv6 Unique Local Address fc00::/7"
        static let reasonIPv6LinkLocal = "IPv6 link-local fe80::/10"
        static let reasonIPv6Multicast = "IPv6 multicast ff00::/8"
    }

    /// Быстрая булева проверка строкового IPv4/IPv6 адреса с опциональным белым списком loopback-портов.
    package static func isAddressAllowed(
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

    /// Проверяет строковое представление IPv4 или IPv6 адреса и выбрасывает ошибку при попадании в запрещённый
    /// диапазон.
    package static func validateIPAddress(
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
            if let blockReason = blockReasonForIPv4(
                hostOrderIPv4,
                port: port,
                allowedLoopbackPorts: allowedLoopbackPorts
            ) {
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

    /// Валидирует структуру `sockaddr` из `getaddrinfo` и возвращает канонический текстовый IP.
    package static func validateSockAddr(
        _ addressPointer: UnsafePointer<sockaddr>,
        host: String? = nil,
        port: UInt16 = 0,
        allowedLoopbackPorts: Set<UInt16> = []
    ) throws(PrivateIPRangeGuardError) -> String {
        let family = Int32(addressPointer.pointee.sa_family)
        if family == AF_INET {
            let sinPtr = UnsafeRawPointer(addressPointer).assumingMemoryBound(to: sockaddr_in.self)
            var addr = sinPtr.pointee.sin_addr
            var buffer = [UInt8](repeating: 0, count: Int(INET_ADDRSTRLEN))
            let converted = buffer.withUnsafeMutableBytes { rawBuffer in
                inet_ntop(
                    AF_INET,
                    &addr,
                    rawBuffer.baseAddress?.assumingMemoryBound(to: CChar.self),
                    socklen_t(INET_ADDRSTRLEN)
                )
            }
            guard converted != nil else {
                throw .unparseableIPAddress(Masks.afInetFallbackLabel)
            }
            let ipText = String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
            let hostOrderIPv4 = UInt32(bigEndian: addr.s_addr)
            if let reason = blockReasonForIPv4(hostOrderIPv4, port: port, allowedLoopbackPorts: allowedLoopbackPorts) {
                throw .blockedIPAddress(host: host ?? ipText, resolvedIP: ipText, reason: reason)
            }
            return ipText
        }

        if family == AF_INET6 {
            let sin6Ptr = UnsafeRawPointer(addressPointer).assumingMemoryBound(to: sockaddr_in6.self)
            var addr6 = sin6Ptr.pointee.sin6_addr
            var buffer = [UInt8](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            let converted = buffer.withUnsafeMutableBytes { rawBuffer in
                inet_ntop(
                    AF_INET6,
                    &addr6,
                    rawBuffer.baseAddress?.assumingMemoryBound(to: CChar.self),
                    socklen_t(INET6_ADDRSTRLEN)
                )
            }
            guard converted != nil else {
                throw .unparseableIPAddress(Masks.afInet6FallbackLabel)
            }
            let ipText = String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
            let bytes = ipv6Bytes(from: addr6)
            if let reason = blockReasonForIPv6(bytes, port: port, allowedLoopbackPorts: allowedLoopbackPorts) {
                throw .blockedIPAddress(host: host ?? ipText, resolvedIP: ipText, reason: reason)
            }
            return ipText
        }

        throw .unparseableIPAddress("\(Masks.familyPrefix)\(family)\(Masks.familySuffix)")
    }

    /// Резолвит хост через `getaddrinfo`, проверяет все возвращённые A/AAAA-записи и возвращает первый проверенный IP.
    package static func resolveAndValidateHost(
        _ host: String,
        port: UInt16,
        allowedLoopbackPorts: Set<UInt16> = []
    ) throws(PrivateIPRangeGuardError) -> String {
        guard port > 0 else {
            throw .invalidPort(port)
        }
        let normalizedHost = LocalPermissionTokens.normalizeDomain(host)
        guard !normalizedHost.isEmpty else {
            throw .emptyHost
        }

        var literalAddr4 = in_addr()
        if normalizedHost.withCString({ inet_pton(AF_INET, $0, &literalAddr4) }) == 1 {
            try validateIPAddress(
                normalizedHost,
                host: normalizedHost,
                port: port,
                allowedLoopbackPorts: allowedLoopbackPorts
            )
            return normalizedHost
        }
        var literalAddr6 = in6_addr()
        if normalizedHost.withCString({ inet_pton(AF_INET6, $0, &literalAddr6) }) == 1 {
            try validateIPAddress(
                normalizedHost,
                host: normalizedHost,
                port: port,
                allowedLoopbackPorts: allowedLoopbackPorts
            )
            return normalizedHost
        }

        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        hints.ai_protocol = IPPROTO_TCP

        var infoPointer: UnsafeMutablePointer<addrinfo>?
        let status = getaddrinfo(normalizedHost, String(port), &hints, &infoPointer)
        guard status == 0, let firstInfo = infoPointer else {
            let message = status != 0 ? String(cString: gai_strerror(status)) : Masks.noAddressRecordsReason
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
            if family == AF_INET, firstValidatedIPv4 == nil {
                firstValidatedIPv4 = validatedIP
            } else if family == AF_INET6, firstValidatedIPv6 == nil {
                firstValidatedIPv6 = validatedIP
            }
        }

        if let preferredIPv4 = firstValidatedIPv4 {
            return preferredIPv4
        }
        if let fallbackIPv6 = firstValidatedIPv6 {
            return fallbackIPv6
        }
        throw .dnsResolutionFailed(host: normalizedHost, reason: Masks.noUsableRecordsReason)
    }

    // MARK: - Внутренние классификаторы диапазонов IPv4 и IPv6

    private static func blockReasonForIPv4(
        _ ipv4: UInt32,
        port: UInt16,
        allowedLoopbackPorts: Set<UInt16>
    ) -> String? {
        if (ipv4 & Masks.slash8Mask) == Masks.loopbackNet {
            if ipv4 == Masks.exactLoopbackHost, port > 0, allowedLoopbackPorts.contains(port) {
                return nil
            }
            return Masks.reasonLoopbackRange
        }
        if (ipv4 & Masks.slash8Mask) == Masks.unspecifiedZeroNet {
            return Masks.reasonUnspecifiedIPv4
        }
        if (ipv4 & Masks.slash8Mask) == Masks.rfc1918ClassANet {
            return Masks.reasonRFC1918ClassA
        }
        if (ipv4 & Masks.slash12Mask) == Masks.rfc1918ClassBNet {
            return Masks.reasonRFC1918ClassB
        }
        if (ipv4 & Masks.slash16Mask) == Masks.rfc1918ClassCNet {
            return Masks.reasonRFC1918ClassC
        }
        if (ipv4 & Masks.slash10Mask) == Masks.cgnatNet {
            return Masks.reasonCGNAT
        }
        if (ipv4 & Masks.slash16Mask) == Masks.linkLocalMetadataNet {
            return Masks.reasonLinkLocalMetadata
        }
        if (ipv4 & Masks.slash4Mask) == Masks.multicastNet {
            return Masks.reasonMulticastIPv4
        }
        if ipv4 == Masks.broadcastAddress {
            return Masks.reasonBroadcast
        }
        return nil
    }

    private static func blockReasonForIPv6(
        _ bytes: [UInt8],
        port: UInt16,
        allowedLoopbackPorts: Set<UInt16>
    ) -> String? {
        guard bytes.count == Masks.ipv6ByteCount else {
            return Masks.reasonMalformedIPv6
        }

        let isIPv4Mapped = bytes[0 ..< Masks.ipv6MappedPrefixZeroCount].allSatisfy { $0 == 0 }
            && bytes[10] == Masks.ipv6MappedSentinelByte
            && bytes[11] == Masks.ipv6MappedSentinelByte
        if isIPv4Mapped {
            let mappedIPv4 = (UInt32(bytes[12]) << 24)
                | (UInt32(bytes[13]) << 16)
                | (UInt32(bytes[14]) << 8)
                | UInt32(bytes[15])
            if let mappedReason = blockReasonForIPv4(
                mappedIPv4,
                port: port,
                allowedLoopbackPorts: allowedLoopbackPorts
            ) {
                return "IPv4-mapped IPv6 (\(mappedReason))"
            }
            return nil
        }

        if bytes[0 ..< Masks.ipv6LoopbackZeroPrefixCount].allSatisfy({ $0 == 0 }),
           bytes[Masks.ipv6LoopbackZeroPrefixCount] == Masks.ipv6LoopbackLastByte {
            if port > 0, allowedLoopbackPorts.contains(port) {
                return nil
            }
            return Masks.reasonIPv6Loopback
        }

        if bytes.allSatisfy({ $0 == 0 }) {
            return Masks.reasonIPv6Unspecified
        }

        if (bytes[0] & Masks.ipv6ULAFirstByteMask) == Masks.ipv6ULAFirstBytePrefix {
            return Masks.reasonIPv6ULA
        }

        if bytes[0] == Masks.ipv6LinkLocalFirstByte,
           (bytes[1] & Masks.ipv6LinkLocalSecondByteMask) == Masks.ipv6LinkLocalSecondBytePrefix {
            return Masks.reasonIPv6LinkLocal
        }

        if bytes[0] == Masks.ipv6MulticastFirstByte {
            return Masks.reasonIPv6Multicast
        }

        return nil
    }

    private static func ipv6Bytes(from address: in6_addr) -> [UInt8] {
        withUnsafeBytes(of: address) { Array($0) }
    }

    private static func sanitizeIPLiteral(_ raw: String) -> String {
        var cleaned = LocalPermissionTokens.normalizeDomain(raw)
        if let zoneIndex = cleaned.firstIndex(of: Masks.ipv6ZoneDelimiter) {
            cleaned = String(cleaned[..<zoneIndex])
        }
        return cleaned
    }
}
