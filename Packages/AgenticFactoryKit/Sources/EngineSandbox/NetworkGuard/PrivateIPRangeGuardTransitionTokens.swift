// ABOUTME: EngineSandbox/NetworkGuard/PrivateIPRangeGuardTransitionTokens.swift
// ROLE: Битовые маски и префиксы переходных IPv6-диапазонов (NAT64, IPv4-compatible, 6to4, Teredo) для PrivateIPRangeGuard.
// BOUNDARIES: Исключительно константы без логики и сетевых вызовов.
// CONTEXT: Выделенный файл *Tokens.swift для соблюдения Zero-Hardcode правил в PrivateIPRangeGuard+TransitionCIDRs.

import Foundation

enum IPv6TransitionTokens {
    static let byte0x00: UInt8 = 0x00
    static let byte0x01: UInt8 = 0x01
    static let byte0x02: UInt8 = 0x02
    static let byte0x20: UInt8 = 0x20
    static let byte0x64: UInt8 = 0x64
    static let byte0x9B: UInt8 = 0x9B
    static let byte0xFF: UInt8 = 0xFF

    static let nat64WellKnownPrefix: [UInt8] = [
        byte0x00, byte0x64, byte0xFF, byte0x9B,
        byte0x00, byte0x00, byte0x00, byte0x00,
        byte0x00, byte0x00, byte0x00, byte0x00
    ]
    static let nat64LocalPrefix: [UInt8] = [
        byte0x00, byte0x64, byte0xFF, byte0x9B, byte0x00, byte0x01
    ]
    static let sixToFourBytes: (UInt8, UInt8) = (byte0x20, byte0x02)
    static let teredoPrefix: [UInt8] = [byte0x20, byte0x01, byte0x00, byte0x00]
    static let ipv4CompatiblePrefixZeroCount = 12
    static let sixToFourIPv4Offset = 2
    static let embeddedTailOffset = 12
    static let teredoXorMask: UInt8 = byte0xFF
    static let byte1Offset = 1
    static let byte2Offset = 2
    static let byte3Offset = 3
    static let shift24: UInt32 = 24
    static let shift16: UInt32 = 16
    static let shift8: UInt32 = 8
}
