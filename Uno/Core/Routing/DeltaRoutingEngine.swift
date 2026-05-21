//
//  DeltaRoutingEngine.swift
//  Uno
//
//  Created by Luca Moukheiber on 5/21/26.
//

import Foundation
import CoreLocation

struct DeltaRoutingEngine {
    // The default catch-all baseline (e.g., Venture X at 2%)
    let baselineYield: Double = 0.02
    
    /// Evaluates a cluster of merchants, drops zero-yield targets, and allocates memory using a Round-Robin strategy.
    func optimizeHardwareSlots(merchants: [Merchant], wallet: [CreditCard]) -> [Merchant] {
        // 1. Calculate positive deltas and group them into category buckets
        var categoryBuckets: [String: [Merchant]] = [:]
        var categoryDeltas: [String: Double] = [:]
        
        for merchant in merchants {
            guard let bestCard = findBestCard(for: merchant.categoryCode, in: wallet) else { continue }
            
            let delta = bestCard.yield(for: merchant.categoryCode) - baselineYield
            
            // Only bucket merchants that beat the 2% Venture X baseline
            if delta > 0 {
                categoryBuckets[merchant.categoryCode, default: []].append(merchant)
                categoryDeltas[merchant.categoryCode] = delta
            }
        }
        
        // 2. Sort the categories so highest-yield gets picked first in each round
        let sortedCategories = categoryBuckets.keys.sorted { cat1, cat2 in
            return (categoryDeltas[cat1] ?? 0) > (categoryDeltas[cat2] ?? 0)
        }
        
        // 3. Round-Robin Allocation (The Dealer)
        var finalFences: [Merchant] = []
        var keepDealing = true
        
        while keepDealing {
            keepDealing = false
            
            for category in sortedCategories {
                // If this category bucket still has merchants, deal one to the hardware
                if var merchantsInBucket = categoryBuckets[category], !merchantsInBucket.isEmpty {
                    
                    let merchant = merchantsInBucket.removeFirst()
                    finalFences.append(merchant)
                    
                    // Update the bucket
                    categoryBuckets[category] = merchantsInBucket
                    keepDealing = true // We dealt a card, so keep the loop alive
                    
                    // Hard cap at Apple's 19 background limits
                    if finalFences.count == 19 {
                        return finalFences
                    }
                }
            }
        }
        
        return finalFences
    }
    
    /// Helper: Finds the highest-yielding card in the wallet for a specific category
    private func findBestCard(for category: String, in wallet: [CreditCard]) -> CreditCard? {
        return wallet.max(by: { $0.yield(for: category) < $1.yield(for: category) })
    }
}
