//
//  Merchant.swift
//  Uno
//
//  Created by Luca Moukheiber on 5/21/26.
//

import Foundation
import CoreLocation

struct Merchant: Identifiable {
    let id: UUID = UUID()
    let name: String
    let coordinate: CLLocationCoordinate2D
    let categoryCode: String
    var distance: CLLocationDistance? = nil
}
