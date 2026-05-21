//
//  ContentView.swift
//  Uno
//
//  Created by Luca Moukheiber on 5/21/26.
//

import Foundation

struct CreditCard: Identifiable {
    let id: String
    let name: String
    let baselineYield: Double
    let categoryYields: [String: Double]
    
    /// Returns the specific yield for a category, falling back to the baseline if unmapped.
    func yield(for categoryCode: String) -> Double {
        return categoryYields[categoryCode] ?? baselineYield
    }
}
