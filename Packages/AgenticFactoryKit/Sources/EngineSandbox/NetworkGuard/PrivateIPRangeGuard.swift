// ABOUTME: EngineSandbox/NetworkGuard/PrivateIPRangeGuard.swift
// ROLE: Пост-DNS защита от SSRF и DNS Rebinding с проверкой IPv4/IPv6 CIDR-диапазонов (loopback, RFC1918, CGNAT, link-local, metadata).
// BOUNDARIES: nonisolated, SE-0458; запрещены установление TCP-соединений, зависимости от UI/AppStrings и нетипизированные ошибки.
// CONTEXT: Проверяет разрешённые IP-адреса и sockaddr для SandboxEgressProxyService, ZeroSecretGatewayService и BrowserSplitHorizonPolicy.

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
    enum Masks {
        static let slash8Mask: UInt32 = 0xFF00_0000
        static let slash10Mask: UInt32 = 0xFFC0_0000
        static let slash12Mask: UInt32 = 0xFFF0_0000
        static let slash15Mask: UInt32 = 0xFFFE_0000
        static let slash16Mask: UInt32 = 0xFFFF_0000
        static let slash24Mask: UInt32 = 0xFFFF_FF00
        static let slash4Mask: UInt32 = 0xF000_0000

        static let unspecifiedZeroNet: UInt32 = 0x0000_0000
        static let loopbackNet: UInt32 = 0x7F00_0000
        static let exactLoopbackHost: UInt32 = 0x7F00_0001
        static let rfc1918ClassANet: UInt32 = 0x0A00_0000
        static let rfc1918ClassBNet: UInt32 = 0xAC10_0000
        static let ietfProtocolNet: UInt32 = 0xC000_0000
        static let rfc1918ClassCNet: UInt32 = 0xC0A8_0000
        static let benchmarkNet: UInt32 = 0xC612_0000
        static let cgnatNet: UInt32 = 0x6440_0000
        static let linkLocalMetadataNet: UInt32 = 0xA9FE_0000
        static let multicastNet: UInt32 = 0xE000_0000
        static let futureReservedNet: UInt32 = 0xF000_0000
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
        static let reasonIETFProtocolIPv4 = "IETF protocol assignments 192.0.0.0/24"
        static let reasonBenchmarkIPv4 = "Benchmarking network 198.18.0.0/15"
        static let reasonReservedFutureIPv4 = "Reserved future-use network 240.0.0.0/4"
        static let reasonBroadcast = "Limited broadcast address 255.255.255.255"
        static let reasonMalformedIPv6 = "Malformed IPv6 byte length"
        static let reasonIPv6Loopback = "IPv6 loopback ::1"
        static let reasonIPv6Unspecified = "IPv6 unspecified address ::"
        static let reasonIPv6ULA = "IPv6 Unique Local Address fc00::/7"
        static let reasonIPv6LinkLocal = "IPv6 link-local fe80::/10"
        static let reasonIPv6Multicast = "IPv6 multicast ff00::/8"
        static let ipv6MappedFirstSentinelIndex = 10
        static let ipv6MappedSecondSentinelIndex = 11
        static let ipv6MappedOctet0Index = 12
        static let ipv6MappedOctet1Index = 13
        static let ipv6MappedOctet2Index = 14
        static let ipv6MappedOctet3Index = 15
        static let shift24Bits: UInt32 = 24
        static let shift16Bits: UInt32 = 16
        static let shift8Bits: UInt32 = 8
        static let exactLoopbackIPv4String = "127.0.0.1"
        static let exactLoopbackIPv6String = "::1"
        static let localhostHostname = "localhost"
        static let reasonNonLoopbackAddress = "Address is not an exact loopback target"
    }

    /// Проверяет, является ли хост точным локальным loopback-именем или литералом (`127.0.0.1`, `::1`, `localhost`).
    package static func isExactLoopbackHostName(_ host: String) -> Bool {
        let normalizedHost = LocalPermissionTokens.normalizeDomain(host)
        return normalizedHost == Masks.exactLoopbackIPv4String
            || normalizedHost == Masks.exactLoopbackIPv6String
            || normalizedHost == Masks.localhostHostname
    }

    /// Проверяет, что хост является loopback-адресом (`127.0.0.1`, `::1`, `localhost`) и все DNS-записи ведут только на
    /// loopback.
    package static func resolveAndValidateLoopbackOnly(
        _ host: String,
        port: UInt16
    ) throws(PrivateIPRangeGuardError) -> String {
        guard port > 0 else {
            throw .invalidPort(port)
        }
        let normalizedHost = LocalPermissionTokens.normalizeDomain(host)
        guard isExactLoopbackHostName(normalizedHost) else {
            throw .blockedIPAddress(
                host: host,
                resolvedIP: normalizedHost,
                reason: Masks.reasonNonLoopbackAddress
            )
        }
        if normalizedHost == Masks.exactLoopbackIPv4String || normalizedHost == Masks.exactLoopbackIPv6String {
            return normalizedHost
        }
        return try resolveAndValidateViaGetAddrInfo(
            normalizedHost: normalizedHost,
            port: port,
            allowedLoopbackPorts: [port],
            loopbackOnly: true
        )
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
        // Указатель на C-строку и адрес структуры in_addr валидны на время синхронного вызова inet_pton.
        if cleaned.withCString({ unsafe inet_pton(AF_INET, $0, &addr4) }) == 1 {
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
        // Указатель на C-строку и адрес структуры in6_addr валидны на время синхронного вызова inet_pton.
        if cleaned.withCString({ unsafe inet_pton(AF_INET6, $0, &addr6) }) == 1 {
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
        // Указатель addressPointer валиден на время синхронного обхода списка getaddrinfo.
        let family = unsafe Int32(addressPointer.pointee.sa_family)
        if family == AF_INET {
            // Чтение sockaddr_in и форматирование IPv4-строки выполняются синхронно без удержания указателей.
            var addr = unsafe UnsafeRawPointer(addressPointer).assumingMemoryBound(to: sockaddr_in.self).pointee
                .sin_addr
            var buffer = [UInt8](repeating: 0, count: Int(INET_ADDRSTRLEN))
            let converted = buffer.withUnsafeMutableBytes { rawBuffer in
                unsafe inet_ntop(
                    AF_INET,
                    &addr,
                    rawBuffer.baseAddress?.assumingMemoryBound(to: CChar.self),
                    socklen_t(INET_ADDRSTRLEN)
                )
            }
            guard unsafe converted != nil else {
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
            // Чтение sockaddr_in6 и форматирование IPv6-строки выполняются синхронно без удержания указателей.
            var addr6 = unsafe UnsafeRawPointer(addressPointer).assumingMemoryBound(to: sockaddr_in6.self).pointee
                .sin6_addr
            var buffer = [UInt8](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            let converted = buffer.withUnsafeMutableBytes { rawBuffer in
                unsafe inet_ntop(
                    AF_INET6,
                    &addr6,
                    rawBuffer.baseAddress?.assumingMemoryBound(to: CChar.self),
                    socklen_t(INET6_ADDRSTRLEN)
                )
            }
            guard unsafe converted != nil else {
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
        // Проверка IPv4-литерала выполняется синхронно без удержания указателей.
        if normalizedHost.withCString({ unsafe inet_pton(AF_INET, $0, &literalAddr4) }) == 1 {
            try validateIPAddress(
                normalizedHost,
                host: normalizedHost,
                port: port,
                allowedLoopbackPorts: allowedLoopbackPorts
            )
            return normalizedHost
        }
        var literalAddr6 = in6_addr()
        // Проверка IPv6-литерала выполняется синхронно без удержания указателей.
        if normalizedHost.withCString({ unsafe inet_pton(AF_INET6, $0, &literalAddr6) }) == 1 {
            try validateIPAddress(
                normalizedHost,
                host: normalizedHost,
                port: port,
                allowedLoopbackPorts: allowedLoopbackPorts
            )
            return normalizedHost
        }

        return try resolveAndValidateViaGetAddrInfo(
            normalizedHost: normalizedHost,
            port: port,
            allowedLoopbackPorts: allowedLoopbackPorts
        )
    }

    private static func resolveAndValidateViaGetAddrInfo(
        normalizedHost: String,
        port: UInt16,
        allowedLoopbackPorts: Set<UInt16>,
        loopbackOnly: Bool = false
    ) throws(PrivateIPRangeGuardError) -> String {
        // Системный вызов getaddrinfo и обход списка addrinfo освобождаются через defer freeaddrinfo.
        var hints = unsafe addrinfo()
        unsafe hints.ai_family = AF_UNSPEC
        unsafe hints.ai_socktype = SOCK_STREAM
        unsafe hints.ai_protocol = IPPROTO_TCP

        var infoPointer: UnsafeMutablePointer<addrinfo>?
        let status = unsafe getaddrinfo(normalizedHost, String(port), &hints, &infoPointer)
        guard status == 0, let firstInfo = unsafe infoPointer else {
            let message = status != 0 ? unsafe String(cString: gai_strerror(status)) : Masks.noAddressRecordsReason
            throw .dnsResolutionFailed(host: normalizedHost, reason: message)
        }
        defer { unsafe freeaddrinfo(firstInfo) }

        var firstValidatedIPv4: String?
        var firstValidatedIPv6: String?
        var cursor: UnsafeMutablePointer<addrinfo>? = unsafe firstInfo

        while let entry = unsafe cursor {
            defer { unsafe cursor = entry.pointee.ai_next }
            guard let sockAddr = unsafe entry.pointee.ai_addr else { continue }
            let family = unsafe Int32(sockAddr.pointee.sa_family)
            guard family == AF_INET || family == AF_INET6 else { continue }

            let validatedIP = try unsafe validateSockAddr(
                sockAddr,
                host: normalizedHost,
                port: port,
                allowedLoopbackPorts: allowedLoopbackPorts
            )
            if loopbackOnly, !isExactLoopbackIPText(validatedIP) {
                throw .blockedIPAddress(
                    host: normalizedHost,
                    resolvedIP: validatedIP,
                    reason: Masks.reasonNonLoopbackAddress
                )
            }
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

    private static func isExactLoopbackIPText(_ ipText: String) -> Bool {
        let lower = ipText.lowercased()
        return lower == Masks.exactLoopbackIPv4String
            || lower == Masks.exactLoopbackIPv6String
            || lower == "::ffff:\(Masks.exactLoopbackIPv4String)"
    }

    // MARK: - Внутренние классификаторы диапазонов IPv4 и IPv6

    private struct IPv4SubnetRule: Sendable {
        let mask: UInt32
        let network: UInt32
        let reason: String
    }

    private static let ipv4SubnetRules: [IPv4SubnetRule] = [
        IPv4SubnetRule(mask: Masks.slash8Mask, network: Masks.unspecifiedZeroNet, reason: Masks.reasonUnspecifiedIPv4),
        IPv4SubnetRule(mask: Masks.slash8Mask, network: Masks.rfc1918ClassANet, reason: Masks.reasonRFC1918ClassA),
        IPv4SubnetRule(mask: Masks.slash12Mask, network: Masks.rfc1918ClassBNet, reason: Masks.reasonRFC1918ClassB),
        IPv4SubnetRule(mask: Masks.slash24Mask, network: Masks.ietfProtocolNet, reason: Masks.reasonIETFProtocolIPv4),
        IPv4SubnetRule(mask: Masks.slash16Mask, network: Masks.rfc1918ClassCNet, reason: Masks.reasonRFC1918ClassC),
        IPv4SubnetRule(mask: Masks.slash15Mask, network: Masks.benchmarkNet, reason: Masks.reasonBenchmarkIPv4),
        IPv4SubnetRule(mask: Masks.slash10Mask, network: Masks.cgnatNet, reason: Masks.reasonCGNAT),
        IPv4SubnetRule(
            mask: Masks.slash16Mask,
            network: Masks.linkLocalMetadataNet,
            reason: Masks.reasonLinkLocalMetadata
        ),
        IPv4SubnetRule(mask: Masks.slash4Mask, network: Masks.multicastNet, reason: Masks.reasonMulticastIPv4),
        IPv4SubnetRule(mask: Masks.slash4Mask, network: Masks.futureReservedNet, reason: Masks.reasonReservedFutureIPv4)
    ]

    static func blockReasonForIPv4(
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
        if ipv4 == Masks.broadcastAddress {
            return Masks.reasonBroadcast
        }
        return ipv4SubnetRules.first { (ipv4 & $0.mask) == $0.network }?.reason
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
            && bytes[Masks.ipv6MappedFirstSentinelIndex] == Masks.ipv6MappedSentinelByte
            && bytes[Masks.ipv6MappedSecondSentinelIndex] == Masks.ipv6MappedSentinelByte
        if isIPv4Mapped {
            let mappedIPv4 = (UInt32(bytes[Masks.ipv6MappedOctet0Index]) << Masks.shift24Bits)
                | (UInt32(bytes[Masks.ipv6MappedOctet1Index]) << Masks.shift16Bits)
                | (UInt32(bytes[Masks.ipv6MappedOctet2Index]) << Masks.shift8Bits)
                | UInt32(bytes[Masks.ipv6MappedOctet3Index])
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

        if let transitionReason = blockReasonForIPv6TransitionCIDR(
            bytes,
            port: port,
            allowedLoopbackPorts: allowedLoopbackPorts
        ) {
            return transitionReason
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
        // Копирование 16 байт структуры in6_addr в массив [UInt8] происходит синхронно в пределах вызова.
        withUnsafeBytes(of: address) { unsafe Array($0) }
    }

    private static func sanitizeIPLiteral(_ raw: String) -> String {
        var cleaned = LocalPermissionTokens.normalizeDomain(raw)
        if let zoneIndex = cleaned.firstIndex(of: Masks.ipv6ZoneDelimiter) {
            cleaned = String(cleaned[..<zoneIndex])
        }
        return cleaned
    }
}
