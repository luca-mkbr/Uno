//
//  UnoApp.swift
//  Uno
//
//  Created by Luca Moukheiber on 5/21/26.
//

import SwiftUI

@main
struct UnoApp: App {
    private let secureElementMock = MockSecureElement()
    
    var body: some Scene {
        WindowGroup {
            DeveloperHUDView(hardwareManager: secureElementMock)
        }
    }
}
