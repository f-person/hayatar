//
//  AppView.swift
//  hayatar
//
//  Created by arshak ‎ on 29.04.23.
//

import Foundation
import SwiftUI

class SelectionData: ObservableObject {
    @Published var selection = 0
}

struct AppView: View {
    @StateObject private var selectionData = SelectionData()
    
    var body: some View {
        TabView(selection: $selectionData.selection) {
            AboutView()
                .environmentObject(selectionData)
                .tabItem {
                    Image(systemName: "sparkles")
                    Text("About")
                }
                .tag(0)
            
            WhenShown { PreferencesView() }
                .tabItem {
                    Image(systemName: "gear")
                    Text("Preferences")
                }
                .tag(1)

            WhenShown { InputStatesView() }
                .tabItem {
                    Image(systemName: "keyboard")
                    Text("Input States")
                }
                .tag(2)
        }
    }
}

/// Makes a tab's screen when the tab is first opened. The settings screen asks iCloud for the account and may
/// copy settings from it as it is made, which held up the app's first frame when done at launch.
private struct WhenShown<Content: View>: View {
    let content: () -> Content

    var body: some View {
        content()
    }
}

struct AppView_Previews: PreviewProvider {
    static var previews: some View {
        AppView()
    }
}
