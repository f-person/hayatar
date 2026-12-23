//
//  hayatarApp.swift
//  hayatar
//
//  Created by arshak ‎ on 25.03.23.
//

import SwiftUI

@main
struct hayatarApp: App {
    init() {
        InputStateCaptureRequest.applySuggestionsLaunchArgument()
    }

    var body: some Scene {
        WindowGroup {
            if let captureRequest = InputStateCaptureRequest.fromLaunchArguments {
                InputStateCaptureView(request: captureRequest)
            } else {
                AppView()
            }
        }
    }
}
