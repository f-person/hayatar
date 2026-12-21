//
//  KeyboardView.swift
//  Armenian
//
//  Created by arshak ‎ on 23.04.23.
//

import Foundation
import SwiftUI
import KeyboardKit
import SharedDefaults

struct KeyboardView: View {
    let shouldDisplayCalloutHints: Bool
    let keyboardAppearance: KeyboardAppearance
    let keyboardActionHandler: KeyboardActionHandler
    let keyboardLayoutProvider: KeyboardLayoutProvider
    let calloutContext: KeyboardCalloutContext?
    let insertAutocompleteSuggestion: (AutocompleteSuggestion) -> Void
    let width: CGFloat
    let layout: SLayout
    
    @EnvironmentObject private var autocompleteContext: AutocompleteContext
    @EnvironmentObject private var keyboardContext: KeyboardContext
    
    var body: some View {
        let hintFont = self.hintFont
        let hintPadding = self.hintPadding
        
        return VStack (spacing: 0) {
            autocompleteToolbar
            
            SystemKeyboard(
                layout: keyboardLayoutProvider.keyboardLayout(for: keyboardContext),
                appearance: keyboardAppearance,
                actionHandler: keyboardActionHandler,
                autocompleteContext: autocompleteContext,
                autocompleteToolbar: .none,
                autocompleteToolbarAction: insertAutocompleteSuggestion,
                keyboardContext: keyboardContext,
                calloutContext: calloutContext,
                width: width,
                buttonContent: { item in
                    let content = SystemKeyboardButtonContent(
                        action: item.action,
                        appearance: keyboardAppearance,
                        keyboardContext: keyboardContext
                    )
                    
                    Group {
                        if !shouldDisplayCalloutHints {
                            content
                        } else if case .character(let char) = item.action,
                                  let singleCallout = layout.singleCharacterCallouts[char.lowercased()] {
                            
                            ZStack {
                                content
                                Text(singleCallout)
                                    .font(hintFont)
                                    .foregroundColor(Color.secondary)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                                    .padding(hintPadding)
                                    // A hacky fix for the keyboardType button. If I try to render just `content`
                                    // when `isAlphabetic` is true, it will always render with `isPressed == true`.
                                    .opacity(keyboardContext.keyboardType.isAlphabetic ? 1 : 0)
                            }
                        } else {
                            content
                        }
                    }
                    .reportingDrawnKey(name: drawnKeyName(of: item.action), label: drawnKeyLabel(of: item.action))
                }
            )
        }
        .writingDrawnKeysReport()
    }
    
    /// The name the test script taps a key by; the same names iOS gives its own keys.
    private func drawnKeyName(of action: KeyboardAction) -> String {
        switch action {
        case .character(let character): return character
        case .backspace: return "delete"
        case .shift: return "shift"
        case .space: return "space"
        case .primary: return "return"
        case .nextKeyboard: return "globe"
        case .keyboardType(let type):
            return type.isAlphabetic || keyboardContext.keyboardType.isAlphabetic ? "more" : "shift"
        default: return "other"
        }
    }

    private func drawnKeyLabel(of action: KeyboardAction) -> String {
        if case .character(let character) = action { return character }
        return ""
    }

    private var hintFont: Font {
        if keyboardContext.deviceType == .pad {
            return .system(size: 14)
        } else {
            return .system(size: 10)
        }
    }
    
    private var hintPadding: EdgeInsets {
        if keyboardContext.deviceType == .pad {
            return .init(top: 3, leading: 0, bottom: 0, trailing: 5)
        } else {
            return .init(top: 1, leading: 0, bottom: 0, trailing: 2)
        }
    }
    
    
    private var autocompleteToolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            AutocompleteToolbar(
                suggestions: autocompleteContext.suggestions,
                locale: keyboardContext.locale,
                suggestionAction: insertAutocompleteSuggestion
            )
        }
        .opacity(keyboardContext.prefersAutocomplete ? 1 : 0) // Still allocate height to make room for callouts
    }
}
