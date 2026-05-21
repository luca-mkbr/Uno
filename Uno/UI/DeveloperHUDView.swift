import SwiftUI
import CoreLocation

struct DeveloperHUDView: View {
    @StateObject private var simulator: LocationSimulator
    
    // Local UI state observing the async hardware manager
    @State private var currentHardwareToken: String = "CARD_VENTURE_X_2_PERCENT"
    @State private var transactionLog: String = "SYSTEM IDLE"
    @State private var isExecuting: Bool = false
    
    init(hardwareManager: MockSecureElement) {
        // Initialize the simulator with the injected hardware mock
        _simulator = StateObject(wrappedValue: LocationSimulator(hardwareManager: hardwareManager))
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // MARK: - Top Half: State Readout & Memory Ledger
            VStack(alignment: .leading, spacing: 16) {
                Text("SECURE ELEMENT DIAGNOSTICS")
                    .font(.caption)
                    .foregroundColor(.gray)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("ACTIVE HARDWARE TOKEN:")
                        .font(.caption2)
                    Text(currentHardwareToken)
                        .font(.system(.title3, design: .monospaced))
                        .fontWeight(.bold)
                        .foregroundColor(currentHardwareToken == "CARD_VENTURE_X_2_PERCENT" ? .blue : .green)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("MEMORY: \(simulator.activeGeofenceCount) / 19 SLOTS ALLOCATED")
                        .font(.caption2)
                    
                    // THE HARDWARE MEMORY LEDGER
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            if simulator.activeGeofenceMemory.isEmpty {
                                Text("[MEMORY EMPTY - SYSTEM ASLEEP]")
                                    .foregroundColor(.gray)
                            } else {
                                ForEach(simulator.activeGeofenceMemory) { merchant in
                                    HStack {
                                        Text("[\(merchant.categoryCode.uppercased())]")
                                            .foregroundColor(.yellow)
                                        Text(merchant.name)
                                            .foregroundColor(.white)
                                            .lineLimit(1) // Keep long names from wrapping
                                        
                                        Spacer() // Pushes the distance to the far right
                                        
                                        // Print the distance dynamically
                                        if let distance = merchant.distance {
                                            Text(String(format: "%.0fm", distance))
                                                .foregroundColor(.gray)
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 140)
                    .padding(8)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(4)
                }
                .font(.system(.caption, design: .monospaced))
                
                Divider().background(Color.gray)
                
                Text(transactionLog)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(transactionLog.contains("SUCCESS") ? .green : .orange)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black)
            .colorScheme(.dark)
            
            // MARK: - Bottom Half: Action Controls
            VStack(spacing: 16) {
                
                // ACTION 1: Deterministic Mock Data (Proves the Math)
                Button(action: triggerBackgroundPrestage) {
                    Text("1. Background Pre-Stage (Mock Data)")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.gray)
                .disabled(isExecuting)
                
                // ACTION 2: Live Apple Maps Data (Proves the Network Capability)
                Button(action: triggerLiveMapPrestage) {
                    if isExecuting && transactionLog.contains("PINGING") {
                        ProgressView().tint(.white)
                    } else {
                        Text("2. Background Pre-Stage (Live Apple Maps)")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
                .disabled(isExecuting)
                
                // ACTION 3: The Circuit Breaker Race (Proves the Edge Case Fallback)
                Button(action: triggerConcurrentSwap) {
                    if isExecuting && transactionLog.contains("REQUESTING") {
                        ProgressView().tint(.white)
                    } else {
                        Text("3. Concurrent Swap (The 400ms EMV Race)")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .disabled(isExecuting)
                
                // ACTION 4: Reset System
                Button(action: resetSystem) {
                    Text("Reset System State")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .padding(.top, 10)
                .disabled(isExecuting)
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onAppear { syncHardwareState() }
    }
    
    // MARK: - Execution Intents
    
    private func triggerBackgroundPrestage() {
        isExecuting = true
        Task {
            await simulator.simulateMacroFenceCross()
            syncHardwareState()
            transactionLog = "MOCK PRE-STAGE SUCCESSFUL. READY FOR ZERO-LATENCY TAP."
            isExecuting = false
        }
    }
    
    private func triggerLiveMapPrestage() {
        isExecuting = true
        transactionLog = "PINGING APPLE MAPS SATELLITES & SERVERS..."
        
        Task {
            do {
                try await simulator.simulateLiveMapFenceCross()
                syncHardwareState()
                transactionLog = "LIVE MAPS PRE-STAGE SUCCESSFUL. MEMORY LOADED."
            } catch {
                transactionLog = "NETWORK/LOCATION ERROR: \(error.localizedDescription)"
            }
        isExecuting = false
        }
    }
    
    private func triggerConcurrentSwap() {
        isExecuting = true
        transactionLog = "REQUESTING BIOMETRICS & POLLING GPS SATELLITES..."
        
        Task {
            do {
                let locationFetcher = LocationFetcher()
                
                // Execute the hardware mock race against our live GPS fetch
                let success = try await simulator.hardwareManager.executeConcurrentSwap(timeout: 0.400) {
                    
                    let liveLocation = try await locationFetcher.requestCurrentLocation()
                    print("GPS Lock Acquired at: \(liveLocation.coordinate.latitude)")
                    
                    // Mocking the category resolution for the race condition
                    let targetCategory = "Dining"
                    let bestCard = simulator.mockWallet.max(by: { $0.yield(for: targetCategory) < $1.yield(for: targetCategory) })
                    return bestCard?.id ?? "CARD_VENTURE_X_2_PERCENT"
                }
                
                syncHardwareState()
                transactionLog = success ? "CONCURRENT SWAP SUCCESS: EXECUTED WITHIN EMV LIMITS." : "SWAP ABORTED (GPS TIMEOUT). PRESERVING BASELINE."
            } catch {
                transactionLog = "HARDWARE ERROR: \(error.localizedDescription)"
            }
            isExecuting = false
        }
    }
    
    private func resetSystem() {
        isExecuting = true
        Task {
            await simulator.hardwareManager.prestageCredential(tokenID: "CARD_VENTURE_X_2_PERCENT")
            // Ensure UI updates are pushed to the main thread
            DispatchQueue.main.async {
                simulator.activeGeofenceCount = 0
                simulator.activeGeofenceMemory.removeAll()
            }
            syncHardwareState()
            transactionLog = "SYSTEM RESET TO BASELINE."
            isExecuting = false
        }
    }
    
    private func syncHardwareState() {
        Task {
            let token = await simulator.hardwareManager.activeTokenID ?? "UNKNOWN"
            DispatchQueue.main.async {
                self.currentHardwareToken = token
            }
        }
    }
}
