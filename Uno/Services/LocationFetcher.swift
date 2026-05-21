import Foundation
import CoreLocation
import MapKit

/// An actor that safely wraps CoreLocation and MapKit into a modern async/await execution.
actor LocationFetcher: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var activeContinuation: CheckedContinuation<CLLocation, Error>?
    
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }
    
    func requestCurrentLocation() async throws -> CLLocation {
        // Ensure we have permissions to simulate the "While Using" state
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        
        return try await withCheckedThrowingContinuation { continuation in
            self.activeContinuation = continuation
            manager.requestLocation() // Triggers the hardware GPS ping
        }
    }
    
    // MARK: - CoreLocation Delegate Methods
    
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.first else { return }
        Task {
            await resolveContinuation(returning: location)
        }
    }
    
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task {
            await resolveContinuation(throwing: error)
        }
    }
    
    private func resolveContinuation(returning location: CLLocation? = nil, throwing error: Error? = nil) {
        if let location = location {
            activeContinuation?.resume(returning: location)
        } else if let error = error {
            activeContinuation?.resume(throwing: error)
        }
        activeContinuation = nil
    }
}

// MARK: - Live Apple Maps Integration

extension LocationFetcher {
    
    /// Pulls an exhaustive list of live merchants using Apple's strict POI dragnet.
        func fetchRealLocalMerchants(near coordinate: CLLocationCoordinate2D) async throws -> [Merchant] {
            // 1. Define the exact categories we care about (No natural language guessing)
            let targetCategories: [MKPointOfInterestCategory] = [
                .restaurant, .cafe, .bakery, .brewery, // Dining
                .foodMarket,                   // Groceries
                .gasStation                            // Gas
            ]
            
            let filter = MKPointOfInterestFilter(including: targetCategories)
            
            // 2. Create the specialized Point of Interest Request
            // This explicitly tells Apple Maps to respect the radius boundaries as strictly as possible.
            let request = MKLocalPointsOfInterestRequest(center: coordinate, radius: 300)
            request.pointOfInterestFilter = filter
            
            // 3. Execute the search
            let search = MKLocalSearch(request: request)
            let response = try await search.start()
            
            let userLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            
            // 4. Map the results and apply our 300m Hard Filter (Trust, but Verify)
            let validMerchants = response.mapItems.compactMap { item -> Merchant? in
                guard let name = item.name, let category = item.pointOfInterestCategory else { return nil }
                
                // The Hard Filter: Apple still occasionally leaks bounds by a few meters. We stop it here.
                let merchantLocation = CLLocation(latitude: item.placemark.coordinate.latitude, longitude: item.placemark.coordinate.longitude)
                guard userLocation.distance(from: merchantLocation) <= 300 else { return nil }
                
                // Map the category
                let unoCategory = self.mapAppleCategoryToUno(category)
                
                return Merchant(
                    name: name,
                    coordinate: item.placemark.coordinate,
                    categoryCode: unoCategory
                )
            }
            
            // Shuffle to prevent the UI from looking purely alphabetical or category-stacked
            return validMerchants.shuffled()
        }
    /// Translates Apple's MKPointOfInterestCategory into our Uno Wallet routing categories.
    /// The 'nonisolated' keyword allows child tasks to run this without blocking the actor.
    nonisolated private func mapAppleCategoryToUno(_ appleCategory: MKPointOfInterestCategory?) -> String {
        guard let category = appleCategory else { return "Apparel" } // Default to zero-yield fallback
        
        switch category {
        case .restaurant, .cafe, .bakery, .brewery:
            return "Dining"
        case .foodMarket:
            return "Groceries"
        case .gasStation:
            return "Gas"
        default:
            return "Apparel" // Treat any unmapped store as a 2% baseline target
        }
    }
}
