//
//  Item.swift
//  agentic-factory
//
//  Created by Виталий Шпаковский on 28/10/2026.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
