//
//  MockSecureElement.swift
//  Uno
//
//  Created by Luca Moukheiber on 5/21/26.
//

import Foundation
import LocalAuthentication

actor MockSecureElement: ContactlessManaging {
    private(set) var activeTokenID: String? = "CARD_DEFAULT_2_PERCENT"
    
    func prestageCredential(tokenID: String) {
        // Simulates the background macro-fence allocation
        self.activeTokenID = tokenID
        print("Hardware Armed: Token \(tokenID) pre-staged via background fence.")
    }
    
    func executeConcurrentSwap(
            timeout: TimeInterval,
            softwareCalculation: @escaping () async throws -> String
        ) async throws -> Bool {
            
            // 1. We create the tasks, but keep their results out of the actor state initially
            let result = try await withThrowingTaskGroup(of: Result<String, Error>.self) { group in
                
                // Watchdog Timer
                group.addTask {
                    try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                    throw NSError(domain: "Timeout", code: 408)
                }
                
                // Execution Task
                group.addTask {
                    let context = LAContext()
                    // Run auth and math concurrently
                    async let auth: Bool = context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Confirm Payment")
                    async let token: String = try await softwareCalculation()
                    
                    if try await auth {
                        return .success(try await token)
                    } else {
                        return .failure(NSError(domain: "AuthFailed", code: 401))
                    }
                }
                
                // Await the first one to finish (Either the success or the timeout error)
                let firstResult = try await group.next()!
                group.cancelAll()
                return firstResult
            }
            
            // 2. Handle the result safely here (Back in the Actor's isolated context)
            switch result {
            case .success(let token):
                self.activeTokenID = token
                print("Concurrent Swap Successful: Token \(token) locked.")
                return true
            case .failure(let error):
                print("Swap Aborted: \(error.localizedDescription)")
                return false
            }
        }
}
