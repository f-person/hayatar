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
        InputStateCaptureRequest.applySettingsLaunchArguments()
    }

    var body: some Scene {
        WindowGroup {
            if let captureRequest = InputStateCaptureRequest.fromLaunchArguments {
                InputStateCaptureView(request: captureRequest)
            } else if let themePickerCapture = ThemePickerCaptureView.fromLaunchArguments {
                themePickerCapture
            } else if let layoutPickerCapture = LayoutPickerCaptureView.fromLaunchArguments {
                layoutPickerCapture
            } else {
                AppView()
            }
        }
    }
}
