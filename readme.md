# Request for Comments (RFC): Migrating Uno Wallet to Native Secure Element Architecture

---

## 1. Executive Summary

**Context & Objective:** A root-cause analysis of Uno Wallet's core execution path reveals a critical structural bottleneck: the Apple Shortcuts transaction loop. Regardless of how optimized the underlying card-selection algorithm is, the physical payment execution currently relies on a multi-step, high-friction routing sequence.

**Proposal:** This RFC proposes migrating the core engineering focus to deprecate the Shortcuts workaround entirely. By leveraging Apple's `SecureElementCredential` API, Uno Wallet can provision proprietary Java Card applets directly into the iPhone's Secure Element. This transitions Uno from a loosely coupled routing utility to a native, default contactless payment application. This architecture guarantees sub-50ms card hot-swapping, flawless real-time ledger synchronization, and restores the instantaneous checkout flow users expect from native Apple Pay.

---

## 2. Root Cause Analysis: The Core Architectural Problem

The current implementation utilizes a multi-step execution chain:

> **Hardware Double-Tap → Uno App → Optional User-Configurable Intervention Window → Apple Shortcut → Apple Wallet**

An objective review of this architecture reveals three critical flaws that compromise product quality, system stability, and user trust:

### 2.1 Point-of-Sale UX Friction

Contactless payments must be frictionless to compete with default Apple Pay. Even if a user configures their manual-override window to zero seconds, forcing the operating system to bounce across three distinct application boundaries introduces unavoidable UI latency and jarring visual context switches at the checkout counter. It fundamentally operates and feels like a workaround rather than a premium, native financial utility.

### 2.2 Architectural Fragility & Inter-Process Dependencies

The current flow requires hopping across OS-level boundaries outside of Uno's control. This design is inherently fragile. It requires the user to successfully install and maintain a custom Shortcut during onboarding. If the user accidentally modifies or deletes the Shortcut, the core functionality of the product breaks silently, without Uno's backend having direct visibility into the failure state.

### 2.3 The Ledger State "Black Hole"

Currently, the Uno app only records the internal execution trigger of the Apple Shortcut; it is entirely blind to the physical realities of the payment terminal. If the user triggers the Shortcut but ultimately cancels the payment at the terminal, or if the transaction is declined by the issuing bank, Uno Wallet still logs a false positive in its transaction history. Because the app cannot pull cryptographic validation from the hardware to confirm a cleared tap, the internal UI ledger cannot be trusted as an objective source of truth.

---

## 3. Proposed Native Architecture

To achieve a zero-latency, deterministic payment flow, Uno Wallet must migrate from a software-level routing utility to a hardware-integrated financial application. This architecture leverages Apple's `SecureElementCredential` framework to execute logic directly at the microchip level. The proposed system is divided into three sequential layers, ordered chronologically by the lifecycle of a payment.

### 3.A The Provisioning Layer: Apple Business Register & Java Card Isolation

Standard Apple Wallet cards cannot be dynamically routed by a third-party application; Uno must control its own cryptographic vault.

**Mechanism:** Uno Wallet will register a proprietary, signed Java Card applet via the Apple Business Register (ABR). When a user links a credit card (e.g., Capital One Venture X) within the Uno app, Uno's backend authenticates the token with the issuing bank and instructs Apple's configuration servers to provision the credential securely over-the-air.

**System Advantage:** The tokens reside strictly within Uno's isolated domain on the physical Secure Element (SE). This guarantees absolute cryptographic separation from other iOS processes and allows the application to act as the primary gatekeeper for card emulation.

### 3.B The Contextual Intelligence Engine (Predictive Pre-Staging)

Because EMVCo standards dictate a strict 500ms timeout for contactless handshakes, the application cannot wait until the user reaches the terminal to select a card. The optimal token must be pre-staged in the SE's active memory before the device enters the NFC field.

**The Location-to-Category Routing Pipeline:**

Credit card rewards are conditional variables, not static numbers. The routing engine cannot simply pick the "highest cash-back card" without first resolving location context, because the optimal card changes depending on the merchant category. The engine solves the following pipeline for every payment:

1. **Input (Location):** The device detects the user has crossed a geofence.
2. **Resolution (Merchant):** The local database maps coordinates to a specific merchant (e.g., Trader Joe's).
3. **Translation (MCC):** The system maps the merchant to its Merchant Category Code (e.g., MCC 5411 — Grocery Stores).
4. **Optimization (Delta Calculation):** The engine filters the user's wallet array for that MCC, identifies the card with the highest cash-back yield, and computes its delta against the user's flat-rate baseline card.
5. **Output (Pre-Staging):** The Secure Element token is swapped to the winning card before the user ever reaches the register.

**Dynamic Rolling-Fence Architecture:**

iOS strictly limits applications to 20 active background geofences, rendering naive static fencing useless in dense environments. This architecture addresses the constraint with two design decisions:

*Hardware Slot Conservation via Zero-Delta Pruning:* The routing engine treats the 19 available micro-fence slots as scarce resources. A geofence slot is only allocated to a merchant if that merchant requires a token swap — meaning its best card's cash-back rate strictly exceeds the user's flat-rate baseline card. If a merchant's best card yields the same rate as the baseline, the system deliberately registers zero geofences for it. When the user taps at that merchant, the hardware's pre-existing default state is already the correct card. The system remains asleep, preserves battery, and the transaction clears correctly with zero CPU overhead.

*Round-Robin Stratified Allocation:* Among the remaining positive-delta merchants, slots are not awarded by raw yield rank. A purely greedy sort suffers from category starvation: if 10 gas stations (+3%) and 10 restaurants (+2%) are present, they consume all 19 slots before a single grocery store (+1%) is registered. The user then silently receives the 2% baseline card inside the grocery store despite a superior card existing. To guarantee category representation, the engine groups merchants by category, sorts categories by descending yield delta, and deals one slot per category per round — cycling until all 19 slots are filled or candidates are exhausted. Within each category, slot order is intentionally non-deterministic at the allocation stage; proximity is resolved in a separate post-processing pass described in Section 4.B.

*The Rolling Macro-Fence:* To manage slot allocation dynamically, the app registers a single 300-meter "macro-fence" centered on the user. The remaining 19 slots are populated by the round-robin allocator against that bubble's merchant set. Upon crossing the macro-boundary, a low-power background thread clears the array and recalculates the next 19 targets.

### 3.C The Execution & Ledger Sync Layer (Zero-Latency Emulation)

This layer completely replaces the Shortcuts OS-hop, taking control at the hardware trigger level.

**Native Hot-Swapping:** When the user double-clicks the power button or hovers near a terminal, iOS kernel-level routing instantly wakes Uno as the default contactless app. Uno initiates a native `CredentialSession`. Based on the state provided by the Intelligence Engine, it executes a hardware-level instruction to activate the optimal card token. The entire predictive calculation and hardware hot-swap execute concurrently during the Face ID biometric scan, rendering the processing time entirely invisible to the user and reducing perceived latency to zero.

**NFC State Machine — Why the Timing Works:**

The EMV contactless protocol designates the POS terminal as the active RF master. The terminal continuously emits a 13.56 MHz magnetic field and cannot be paused or instructed to wait by software. The 500ms transaction clock begins the moment the Secure Element acknowledges the terminal's first cryptographic handshake (`SELECT PPSE`).

However, an unauthenticated iPhone refuses to initiate this handshake. When a locked device enters the terminal's RF field, the Secure Enclave has not yet authorized a session, so the Secure Element responds to the terminal's polling without initiating a cryptographic exchange. The terminal interprets this as a locked device and uses the RF wake signal purely to illuminate the iOS UI, prompting the user to authenticate. The 500ms transaction clock has not started.

The clock only begins after the user double-taps and Face ID clears, passing a cryptographic key from the Secure Enclave to the Secure Element (the "Armed" state). This biometric authorization window is therefore the only time our software is allowed to execute routing logic — and it is physically isolated from the terminal's timeout.

This architecture is valid across all three physical interaction states:

| Interaction State | Pre-Staging Available | Routing Window |
|---|---|---|
| **Background Pre-Staged** ("Always Allow") | Yes — token swapped minutes before arrival | None required at tap |
| **Pre-Armed** (double-tap in line, then walk to terminal) | Partial — Face ID window used for foreground lock | ~300ms Face ID scan |
| **Hover-First** (hold phone to terminal, then double-tap) | No — app was asleep | ~300ms Face ID scan after double-tap |

**Wired Actions (Fixing the Ledger):** To solve the transaction history "black hole," this architecture implements the Wired Actions protocol over the internal SE serial bus. Immediately following a successful NFC field exchange, the Uno iOS app queries the Java Card applet to extract the cryptographic receipt of the EMV handshake. This allows the Uno UI to render a confirmed, objective transaction ledger instantly — bypassing the multi-day clearing delay of standard banking networks.

---

## 4. MVP Implementation (Simulator Proof-of-Concept)

Because Apple restricts physical Secure Element execution and `SecureElementCredential` API access to enterprise-entitled provisioning profiles, raw SE hot-swapping cannot be executed on an unauthorized local device. A flawless system architecture, however, must be completely modular and independently testable regardless of hardware locks.

To prove the execution logic of this proposal, the MVP is engineered using Protocol-Oriented Abstraction.

### 4.A Hardware Abstraction (Protocol Contracts)

The hardware execution layer is abstracted behind a Swift protocol interface (`ContactlessWalletManaging`).

- In **production**, this protocol injects the true Apple `CredentialSession` payload.
- In this **MVP**, it injects a deterministic state-machine mock that simulates the sub-50ms cryptographic token swap.

This proves that the moment Uno receives its enterprise ABR keys, the production routing code can be dropped into the application with zero architectural rewrites.

### 4.B The Round-Robin Routing Engine (The Core Algorithm)

The MVP actively demonstrates the two-phase slot allocation algorithm required to operate within the 20-geofence hardware limit.

**Phase 1 — Round-Robin Slot Allocation (`DeltaRoutingEngine`):**

1. The engine establishes the user's flat-rate card (e.g., 2%) as the system default and pre-stages it in the Secure Element's active slot.
2. When the macro-fence triggers, the engine scans merchants within the 300-meter bubble, queries the wallet for the best card per merchant category, and computes each merchant's yield delta: `(Best Card Rate for Category) - (Baseline Card Rate)`.
3. Merchants with a delta of 0% or less are pruned entirely — the default state already handles them correctly, and registering a geofence would waste a hardware slot with no financial benefit.
4. The remaining merchants are grouped into category buckets. The buckets are sorted by descending yield delta, and a round-robin dealer assigns one slot per category per round, guaranteeing that every qualifying category secures at least one hardware slot before any single category claims a second. This prevents high-density categories from starving lower-yield categories out of memory.
5. Allocation stops when all 19 slots are filled or all candidates are exhausted.

**Phase 2 — Proximity Sort & Pre-Staging (`LocationSimulator`):**

Within-category slot order is intentionally non-deterministic during allocation, because all merchants in a category map to the same card — the specific merchant registered is financially irrelevant. Once the 19-slot set is returned, a post-processing pass calculates the physical distance from the user's live GPS coordinate to each allocated merchant and sorts the full result set from closest to furthest. The Secure Element is then pre-staged with the card corresponding to the **closest** allocated merchant, regardless of which category that merchant belongs to. When the user crosses a micro-fence, the engine confirms the token. When the user enters a merchant with no registered fence, the hardware remains asleep and the default card executes automatically.

### 4.C The Interactive Developer HUD

To validate the system visually, the MVP includes a Developer HUD overlay, allowing a reviewer to simulate the exact OS-level execution sequence on a local simulator:

- **Simulate Location Drift:** Inject coordinates to cross a macro-fence boundary and observe the engine drop zero-delta merchants while registering high-yield micro-fences.
- **Execute Tap:** Trigger the system's Face ID verification hook via `LocalAuthentication`.
- **Verify Concurrency:** Observe the routing engine execute the card hot-swap concurrently during the biometric scan, confirming that perceived latency is reduced to zero.

---

## 5. Tradeoffs, Alternatives, & Architectural Fallbacks

A dependable financial utility requires exhaustive planning for system limitations. Because this architecture relies on strict iOS hardware and platform constraints, it introduces specific edge cases that require deterministic fallbacks.

### Tradeoff 1: Geofence Saturation (The 19-Slot Limit)

**The Risk:** A 300-meter macro-fence in hyper-dense areas (e.g., Midtown Manhattan) may contain 40+ high-delta merchants. Apple strictly limits the hardware to 19 background micro-fence slots, meaning 21+ merchants must be actively ignored by the background hardware.

**Alternative Considered — Ambient Radio Fingerprinting (Wi-Fi/BLE):** The ideal technical workaround to the 20-geofence limit is bypassing CoreLocation entirely and scanning ambient Wi-Fi BSSIDs and Bluetooth Low Energy (BLE) beacons in the background. A dense urban environment's radio fingerprint can resolve a user's location to within a few meters — far more precisely than a geofence polygon. This approach was explicitly rejected. Apple's App Store Review Guidelines strictly prohibit financial applications from harvesting background ambient radio telemetry due to covert tracking and privacy concerns. Attempting this would result in an immediate App Store rejection, regardless of technical merit.

**Alternative Considered — Greedy Delta Sort:** The most intuitive approach within CoreLocation's sandbox is to sort all positive-delta merchants by raw yield and award the 19 slots to the top-ranked merchants. We explicitly rejected this due to category starvation: in a mixed environment containing 10 gas stations (+3%) and 10 restaurants (+2%), all 19 slots are consumed before a single grocery store (+1%) is registered. The user then silently receives the 2% baseline card at the grocery store despite a superior card existing in their wallet. A financially optimal algorithm cannot exhibit this failure mode.

**The Chosen Architecture — Round-Robin Stratified Allocation:** The engine groups positive-delta merchants by category, sorts categories by descending yield delta, and deals one slot per category per round until all 19 slots are filled. This guarantees that every qualifying merchant category secures at least one hardware slot before any category claims a second. The inherent consequence of this design is that in extreme density scenarios, even the round-robin allocator may exhaust all 19 slots before registering every qualifying merchant. A user walking into an unregistered merchant will silently receive the 2% baseline card. This is a conscious tradeoff: we accept incomplete coverage at the margin in exchange for deterministic category representation, system stability, and App Store compliance.

### Tradeoff 2: Privacy Downgrades & Temporal Timeouts

**The Risk:** The predictive macro-fence architecture requires "Always Allow" background location permissions. If a user restricts this to "While Using," the background pre-staging engine is disabled. Because the app could not swap the card when the user walked into the store, it must attempt to fetch a synchronous, foreground GPS lock during the Face ID authorization window at the register.

**The Architectural Tradeoff:** A synchronous, cold-start GPS lock can take 1,000ms or more indoors — far exceeding the ~300ms Face ID window available before the Secure Element arms and the terminal's 500ms EMV clock begins. To prevent a hung transaction, the architecture enforces a strict 400ms execution timeout on the foreground location fetch. If the system cannot confidently resolve the location before the clock expires, it aborts the calculation and safely executes the pre-staged default baseline card. This mirrors the same fallback behavior as Tradeoff 1: the system consciously prioritizes a guaranteed zero-latency transaction over exhaustive algorithmic optimization.

### Tradeoff 3: Vertical Ambiguity (The Z-Axis Problem)

**The Risk:** In multi-story shopping centers, a merchant offering a high yield (e.g., Dining, 3rd Floor) may share the exact 2D latitude and longitude as a merchant offering no yield delta (e.g., Apparel, 2nd Floor). While CoreLocation exposes altitude data, indoor vertical accuracy is notoriously noisy and unreliable.

**The Architectural Tradeoff:** If the background routing engine detects overlapping 2D merchant polygons with conflicting category yields upon the user entering the building — well before they reach any checkout counter — it refuses to guess. The system defaults the Secure Element to the safe baseline card and immediately pushes a Live Activity to the Lock Screen (e.g., "Inside Westfield Mall: Defaulting to 2% card. Tap here to optimize for Dining"). By shifting the resolution from the algorithm to the user minutes before the point-of-sale, the system preserves the zero-latency checkout window while maintaining transparency and user trust.

### Tradeoff 4: Express Transit Subsystems (Zero-Compute Taps)

**The Risk:** Apple's Express Transit protocol allows users to tap locked devices at transit turnstiles without biometric authentication. Because this interaction bypasses the main Application Processor entirely, the Uno iOS app cannot execute contextual routing logic during the tap.

**The System Clause:** This architecture relies on pre-configuration for transit. Within the Uno UI, the user designates their optimal travel card (e.g., Chase Sapphire at 3% on Transit). Uno executes a one-time `SecureElementCredential` write command that flags that specific token within the Java Card applet as the `ExpressTransit` default. When a transit terminal queries the sleeping device, the Secure Element autonomously transmits the correct card with zero OS-level intervention required.

---
