// ABOUTME: EngineSandbox/NetworkGuard/PrivateIPRangeGuard+TransitionCIDRs.swift
// ROLE: Блокировка переходных IPv6-диапазонов (NAT64, IPv4-compatible, 6to4, Teredo) с рекурсивной проверкой вложенного IPv4.
// BOUNDARIES: Чистые детерминированные побитовые проверки адресов без сетевого I/O и UI-зависимостей.
// CONTEXT: Расширение PrivateIPRangeGuard в модуле EngineSandbox (NetworkGuard) против SSRF-обходов через переходные CIDR.

import Foundation

extension PrivateIPRangeGuard {
    static func blockReasonForIPv6TransitionCIDR(
        _ bytes: [UInt8],
        port: UInt16,
        allowedLoopbackPorts: Set<UInt16>
    ) -> String? {
        if bytes.starts(with: IPv6TransitionTokens.nat64WellKnownPrefix) {
            let embedded = extractIPv4(bytes, offset: IPv6TransitionTokens.embeddedTailOffset)
            return formatReason(
                prefix: "NAT64 64:ff9b::/96",
                embeddedIPv4: embedded,
                port: port,
                allowedLoopbackPorts: allowedLoopbackPorts
            )
        }

        if bytes.starts(with: IPv6TransitionTokens.nat64LocalPrefix) {
            let embedded = extractIPv4(bytes, offset: IPv6TransitionTokens.embeddedTailOffset)
            return formatReason(
                prefix: "NAT64 local 64:ff9b:1::/48",
                embeddedIPv4: embedded,
                port: port,
                allowedLoopbackPorts: allowedLoopbackPorts
            )
        }

        if bytes[0 ..< IPv6TransitionTokens.ipv4CompatiblePrefixZeroCount].allSatisfy({ $0 == 0 }) {
            let embedded = extractIPv4(bytes, offset: IPv6TransitionTokens.embeddedTailOffset)
            return formatReason(
                prefix: "IPv4-compatible IPv6 ::/96",
                embeddedIPv4: embedded,
                port: port,
                allowedLoopbackPorts: allowedLoopbackPorts
            )
        }

        if bytes[0] == IPv6TransitionTokens.sixToFourBytes.0, bytes[1] == IPv6TransitionTokens.sixToFourBytes.1 {
            let embedded = extractIPv4(bytes, offset: IPv6TransitionTokens.sixToFourIPv4Offset)
            return formatReason(
                prefix: "6to4 2002::/16",
                embeddedIPv4: embedded,
                port: port,
                allowedLoopbackPorts: allowedLoopbackPorts
            )
        }

        if bytes.starts(with: IPv6TransitionTokens.teredoPrefix) {
            let deobfuscated = extractIPv4(
                bytes,
                offset: IPv6TransitionTokens.embeddedTailOffset,
                xorMask: IPv6TransitionTokens.teredoXorMask
            )
            return formatReason(
                prefix: "Teredo 2001::/32",
                embeddedIPv4: deobfuscated,
                port: port,
                allowedLoopbackPorts: allowedLoopbackPorts
            )
        }

        return nil
    }

    private static func extractIPv4(_ bytes: [UInt8], offset: Int, xorMask: UInt8 = 0) -> UInt32 {
        let b0 = UInt32(bytes[offset] ^ xorMask)
        let b1 = UInt32(bytes[offset + IPv6TransitionTokens.byte1Offset] ^ xorMask)
        let b2 = UInt32(bytes[offset + IPv6TransitionTokens.byte2Offset] ^ xorMask)
        let b3 = UInt32(bytes[offset + IPv6TransitionTokens.byte3Offset] ^ xorMask)
        return (b0 << IPv6TransitionTokens.shift24)
            | (b1 << IPv6TransitionTokens.shift16)
            | (b2 << IPv6TransitionTokens.shift8)
            | b3
    }

    private static func formatReason(
        prefix: String,
        embeddedIPv4: UInt32,
        port: UInt16,
        allowedLoopbackPorts: Set<UInt16>
    ) -> String {
        if let innerReason = blockReasonForIPv4(
            embeddedIPv4,
            port: port,
            allowedLoopbackPorts: allowedLoopbackPorts
        ) {
            return "\(prefix) (\(innerReason))"
        }
        return prefix
    }
}
