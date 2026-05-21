//
//  LocationSimulator.swift
//  Uno
//
//  Created by Luca Moukheiber on 5/21/26.
//

import Combine
import Foundation
import CoreLocation

@MainActor
class LocationSimulator: ObservableObject {
    @Published var activeGeofenceCount: Int = 0
    @Published var activeGeofenceMemory: [Merchant] = []
    
    // Abstracted behind the protocol, but we inject the concrete Mock for the UI
    let hardwareManager: MockSecureElement
    private let routingEngine = DeltaRoutingEngine()
    
    let mockWallet: [CreditCard] = [
        // The Baseline Default (Fallback)
        CreditCard(id: "CARD_VENTURE_X_2_PERCENT", name: "Capital One Venture X", baselineYield: 0.02, categoryYields: [:]),
        
        // High-Yield Dining/Grocery
        CreditCard(id: "CARD_SAVOR_3_PERCENT", name: "Capital One Savor", baselineYield: 0.01, categoryYields: ["Dining": 0.03, "Entertainment": 0.03, "Groceries": 0.03]),
        
        // Rotating 5% Category (e.g., Gas for this quarter)
        CreditCard(id: "CARD_DISCOVER_5_PERCENT", name: "Discover it Cash Back", baselineYield: 0.01, categoryYields: ["Gas": 0.05])
    ]
    
    init(hardwareManager: MockSecureElement) {
        self.hardwareManager = hardwareManager
    }
    
    /// Simulates crossing the 300m macro-fence boundary.
    func simulateMacroFenceCross() async {
        let environment = generateMockDenseEnvironment()
        
        // 1. The engine calculates deltas and mathematically drops the 40 boutiques
        let optimizedFences = routingEngine.optimizeHardwareSlots(merchants: environment, wallet: mockWallet)
        
        // Update HUD readout
        self.activeGeofenceCount = optimizedFences.count
        
        // 2. Simulate the user crossing into one of the newly registered micro-fences (e.g., a Restaurant)
        if let topTarget = optimizedFences.first {
            // Find the mathematically best card to pre-stage
            let bestCard = mockWallet.max(by: { $0.yield(for: topTarget.categoryCode) < $1.yield(for: topTarget.categoryCode) })
            if let targetID = bestCard?.id {
                await hardwareManager.prestageCredential(tokenID: targetID)
            }
        }
    }
    
    /// Executes the background pre-staging using live Apple Maps data.
        func simulateLiveMapFenceCross() async throws {
            let fetcher = LocationFetcher()
            
            // 1. Get the actual device/simulator GPS coordinate
            let liveLocation = try await fetcher.requestCurrentLocation()
            
            // 2. Ping Apple Maps for real restaurants in a 300m radius
            let liveMerchants = try await fetcher.fetchRealLocalMerchants(near: liveLocation.coordinate)
            
            // 3. Pass Apple's data into your mathematical routing engine
                    var optimizedFences = routingEngine.optimizeHardwareSlots(merchants: liveMerchants, wallet: mockWallet)
                    
                    // 4. SPATIAL SORTING: Calculate exact distances and sort for the UI
                    for i in 0..<optimizedFences.count {
                        let merchantLoc = CLLocation(latitude: optimizedFences[i].coordinate.latitude, longitude: optimizedFences[i].coordinate.longitude)
                        optimizedFences[i].distance = liveLocation.distance(from: merchantLoc)
                    }
                    
                    // Sort the array from closest (0m) to furthest (300m)
                    optimizedFences.sort { ($0.distance ?? .infinity) < ($1.distance ?? .infinity) }
            
                    // 5. Update the HUD Memory Ledger on the main thread
                    DispatchQueue.main.async {
                        self.activeGeofenceCount = optimizedFences.count
                        self.activeGeofenceMemory = optimizedFences
                    }
            
            // 5. Pre-stage the best card based on the CLOSEST target, not the highest overall yield
                    let closestTarget = optimizedFences.min { merchantA, merchantB in
                        let locA = CLLocation(latitude: merchantA.coordinate.latitude, longitude: merchantA.coordinate.longitude)
                        let locB = CLLocation(latitude: merchantB.coordinate.latitude, longitude: merchantB.coordinate.longitude)
                        
                        // Compare the physical distance from the user to both merchants
                        return liveLocation.distance(from: locA) < liveLocation.distance(from: locB)
                    }
                    
                    if let target = closestTarget {
                        let bestCard = mockWallet.max(by: { $0.yield(for: target.categoryCode) < $1.yield(for: target.categoryCode) })
                        if let targetID = bestCard?.id {
                            await hardwareManager.prestageCredential(tokenID: targetID)
                            
                            // Optional: Print to console to prove it worked
                            print("Pre-staging \(targetID) for closest merchant: \(target.name)")
                        }
                    }
        }
    
    private func generateMockDenseEnvironment() -> [Merchant] {
        var environment: [Merchant] = []
        
        // 40 Boutiques (Yields 0% delta against the 2% baseline -> Will be dropped)
        for i in 1...40 {
            environment.append(Merchant(name: "Boutique \(i)", coordinate: CLLocationCoordinate2D(), categoryCode: "Apparel"))
        }
        // 10 Restaurants (Yields +2% delta against the baseline -> Will be registered)
        for i in 1...10 {
            environment.append(Merchant(name: "Restaurant \(i)", coordinate: CLLocationCoordinate2D(), categoryCode: "Dining"))
        }
        return environment
    }
}
