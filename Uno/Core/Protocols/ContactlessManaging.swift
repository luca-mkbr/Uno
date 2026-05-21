//
//  ContactlessManaging.swift
//  Uno
//
//  Created by Luca Moukheiber on 5/21/26.
//

import Foundation
import LocalAuthentication

/// Defines the hardware execution boundary for the Secure Element.
protocol ContactlessManaging: Actor {
    var activeTokenID: String? { get }
    
    /// Pre-stages the token in the background based on geofence data.
    func prestageCredential(tokenID: String) async
    
    /// Executes the final synchronous swap during the biometric window.
    /// - Parameters:
    ///   - tokenID: The mathematically optimized card token.
    ///   - timeout: The strict millisecond constraint to protect the EMV clock.
    
    func executeConcurrentSwap(
        timeout: TimeInterval,
        softwareCalculation: @escaping () async throws -> String
    ) async throws -> Bool
}
