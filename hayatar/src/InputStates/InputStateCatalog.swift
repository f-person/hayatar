import UIKit

enum InputStateCatalog {
    static let states: [InputState] =
        keyboardTypes + returnKeys + returnKeyEnablement + autocapitalization + correction
        + appearance + contentTypes + documentContexts + realWorld

    static func states(in section: InputStateSection) -> [InputState] {
        states.filter { $0.section == section }
    }

    private static let keyboardTypes: [InputState] = [
        keyboardType(.default, "Ordinary text: notes, messages, most form fields. The letters page opens first."),
        keyboardType(.asciiCapable, "Fields that accept only ASCII: usernames, promo codes, licence keys. A keyboard that declares IsASCIICapable = false, as Hayatar does, is not eligible here."),
        keyboardType(.numbersAndPunctuation, "Fields that mostly take digits but allow text: postal codes, amounts with units. The numbers page opens first."),
        keyboardType(.URL, "Address fields: a browser's address bar, a server or website field in a form."),
        keyboardType(.numberPad, "Whole numbers: quantities, verification codes, PINs. A digit pad on iPhone. iOS shows its own pad in place of Hayatar."),
        keyboardType(.phonePad, "Phone numbers: a dialer, the phone field of a contact. iOS never offers a custom keyboard here."),
        keyboardType(.namePhonePad, "A field that takes either a person's name or a phone number: a recipient field. iOS never offers a custom keyboard here."),
        keyboardType(.emailAddress, "Email fields: sign-in forms, mail recipients."),
        keyboardType(.decimalPad, "Numbers with a fraction: prices, weights, measurements. A digit pad with a decimal separator. iOS shows its own pad in place of Hayatar."),
        keyboardType(.twitter, "Social post composers, where @ and # are typed often."),
        keyboardType(.webSearch, "A field that takes a search term or a web address: a browser's unified bar."),
        keyboardType(.asciiCapableNumberPad, "Digits that must be 0-9 in every locale: card numbers, numeric passcodes. iOS shows its own pad in place of Hayatar."),
    ]

    private static func keyboardType(_ type: UIKeyboardType, _ occurrence: String) -> InputState {
        InputState(type.name, in: .keyboardType, title: ".\(type.name)", occurrence: occurrence) {
            $0.keyboardType = type
        }
    }

    private static let returnKeys: [InputState] = [
        returnKey(.default, "A field that asks for nothing special. In a text view the key inserts a line break."),
        returnKey(.go, "The text is a destination to open: an address bar, the last field of a sign-in form."),
        returnKey(.google, "A search that is handed to Google. Shown as a search key."),
        returnKey(.join, "Joining something: a Wi-Fi password prompt, a meeting or game code."),
        returnKey(.next, "A form with more fields: return moves to the next one."),
        returnKey(.route, "A destination to get directions to: a maps search field."),
        returnKey(.search, "A search field: return runs the search."),
        returnKey(.send, "A single-line chat or comment field: return sends the message."),
        returnKey(.yahoo, "A search that is handed to Yahoo. Shown as a search key."),
        returnKey(.done, "The last field of a form or an inline editor: return ends editing."),
        returnKey(.emergencyCall, "The emergency dialer on the lock screen."),
        returnKey(.continue, "A step of a multi-screen flow: onboarding, checkout."),
    ]

    private static func returnKey(_ type: UIReturnKeyType, _ occurrence: String) -> InputState {
        InputState(type.name, in: .returnKey, title: ".\(type.name)", occurrence: occurrence, document: .caretAfter("Text")) {
            $0.returnKeyType = type
        }
    }

    private static let returnKeyEnablement: [InputState] = [
        InputState("defaultEmpty", in: .returnKeyEnablement, title: "Empty, default return key",
                   occurrence: "A field that refuses empty input, before the first character is typed.") {
            $0.enablesReturnKeyAutomatically = true
        },
        InputState("searchEmpty", in: .returnKeyEnablement, title: "Empty, search key",
                   occurrence: "A search field before a term is typed: there is nothing to search for yet.") {
            $0.enablesReturnKeyAutomatically = true
            $0.returnKeyType = .search
        },
        InputState("sendEmpty", in: .returnKeyEnablement, title: "Empty, send key",
                   occurrence: "A chat field before a message is typed.") {
            $0.enablesReturnKeyAutomatically = true
            $0.returnKeyType = .send
        },
        InputState("sendWithText", in: .returnKeyEnablement, title: "With text, send key",
                   occurrence: "The same chat field once it holds text: the key becomes active.",
                   document: .caretAfter("On my way")) {
            $0.enablesReturnKeyAutomatically = true
            $0.returnKeyType = .send
        },
    ]

    private static let autocapitalization: [InputState] = [
        autocapitalizationState("sentencesEmpty", .sentences, title: "Sentences, empty field",
                                occurrence: "The default. The first letter of a new text is capitalised.", .empty),
        autocapitalizationState("sentencesMidSentence", .sentences, title: "Sentences, inside a sentence",
                                occurrence: "The caret follows a word and a space in the middle of a sentence.", .caretAfter("Hello there ")),
        autocapitalizationState("sentencesMidWord", .sentences, title: "Sentences, inside a word",
                                occurrence: "The caret follows a letter.", .caretAfter("Hel")),
        autocapitalizationState("sentencesAfterPeriod", .sentences, title: "Sentences, after a full stop",
                                occurrence: "The caret follows a full stop and a space: a new sentence begins.", .caretAfter("Hello there. ")),
        autocapitalizationState("sentencesAfterPeriodNoSpace", .sentences, title: "Sentences, right after a full stop",
                                occurrence: "The caret follows a full stop with no space yet.", .caretAfter("Hello there.")),
        autocapitalizationState("sentencesAfterQuestionMark", .sentences, title: "Sentences, after a question mark",
                                occurrence: "The caret follows a question mark and a space.", .caretAfter("How are you? ")),
        autocapitalizationState("sentencesAfterVerjaket", .sentences, title: "Sentences, after an Armenian full stop",
                                occurrence: "The caret follows the Armenian full stop (։) and a space.", .caretAfter("Բարև ձեզ։ ")),
        autocapitalizationState("sentencesAfterLineBreak", .sentences, title: "Sentences, on a new line",
                                occurrence: "The caret is at the start of a new line in a multi-line text.", .caretAfter("First line\n"), host: .textView),
        autocapitalizationState("wordsEmpty", .words, title: "Words, empty field",
                                occurrence: "Name and title fields: every word starts with a capital.", .empty),
        autocapitalizationState("wordsAfterSpace", .words, title: "Words, after a space",
                                occurrence: "A name field after the first name and a space.", .caretAfter("Anna ")),
        autocapitalizationState("wordsMidWord", .words, title: "Words, inside a word",
                                occurrence: "A name field while a name is being typed.", .caretAfter("Ann")),
        autocapitalizationState("allCharactersEmpty", .allCharacters, title: "All characters, empty field",
                                occurrence: "Codes written in capitals: booking references, plate numbers, vouchers.", .empty),
        autocapitalizationState("allCharactersMidWord", .allCharacters, title: "All characters, inside a word",
                                occurrence: "The same field while the code is being typed.", .caretAfter("AB")),
        autocapitalizationState("noneEmpty", .none, title: "None, empty field",
                                occurrence: "Fields where case matters: usernames, emails, addresses, code.", .empty),
        autocapitalizationState("noneAfterPeriod", .none, title: "None, after a full stop",
                                occurrence: "The same field after a full stop and a space: shift stays off.", .caretAfter("first. ")),
    ]

    private static func autocapitalizationState(
        _ slug: String,
        _ type: UITextAutocapitalizationType,
        title: String,
        occurrence: String,
        _ document: DocumentContext,
        host: InputHost = .textField
    ) -> InputState {
        InputState(slug, in: .autocapitalization, title: title, occurrence: occurrence, host: host, document: document) {
            $0.autocapitalizationType = type
        }
    }

    private static let correction: [InputState] = [
        InputState("defaultPartialWord", in: .correction, title: "Default, a word in progress",
                   occurrence: "Ordinary text while a word is being typed: the bar offers completions.",
                   document: .caretAfter("I will be the")),
        InputState("defaultMisspelledWord", in: .correction, title: "Default, a misspelled word",
                   occurrence: "Ordinary text with a typo before the caret: the bar offers a correction.",
                   document: .caretAfter("I will be thier")),
        InputState("defaultArmenianPartialWord", in: .correction, title: "Default, an Armenian word in progress",
                   occurrence: "Armenian text while a word is being typed.",
                   document: .caretAfter("Բարի լույ")),
        InputState("autocorrectionYes", in: .correction, title: "Autocorrection forced on",
                   occurrence: "A host that insists on correction whatever the user's setting.",
                   document: .caretAfter("I will be thier")) {
            $0.autocorrectionType = .yes
        },
        InputState("autocorrectionNo", in: .correction, title: "Autocorrection off",
                   occurrence: "Fields whose text is no dictionary word: usernames, search terms, codes.",
                   document: .caretAfter("I will be thier")) {
            $0.autocorrectionType = .no
        },
        InputState("autocorrectionAndSpellCheckingNo", in: .correction, title: "Autocorrection and spell checking off",
                   occurrence: "Fields that want the text untouched and unmarked.",
                   document: .caretAfter("I will be thier")) {
            $0.autocorrectionType = .no
            $0.spellCheckingType = .no
        },
        InputState("smartPunctuationNo", in: .correction, title: "Smart punctuation off",
                   occurrence: "Fields where straight quotes and double hyphens must survive: code, command lines, markup.",
                   document: .caretAfter("say ")) {
            $0.smartQuotesType = .no
            $0.smartDashesType = .no
            $0.smartInsertDeleteType = .no
        },
    ]

    private static let appearance: [InputState] = [
        InputState("default", in: .appearance, title: ".default",
                   occurrence: "Nearly every field: the keyboard follows the system's light or dark mode.") {
            $0.keyboardAppearance = .default
        },
        InputState("light", in: .appearance, title: ".light",
                   occurrence: "A host that is always light, whatever the system mode.") {
            $0.keyboardAppearance = .light
        },
        InputState("dark", in: .appearance, title: ".dark",
                   occurrence: "A host that is always dark: Spotlight, media and camera apps, dark-only designs.") {
            $0.keyboardAppearance = .dark
        },
    ]

    private static let contentTypes: [InputState] = [
        InputState("securePassword", in: .contentType, title: "Password, secure entry",
                   occurrence: "Any password field. iOS replaces a custom keyboard with its own while the field is focused.") {
            $0.isSecureTextEntry = true
            $0.textContentType = .password
        },
        InputState("secureNewPassword", in: .contentType, title: "New password, secure entry",
                   occurrence: "The password field of a sign-up form, where iOS can suggest a strong password.") {
            $0.isSecureTextEntry = true
            $0.textContentType = .newPassword
        },
        InputState("username", in: .contentType, title: "Username",
                   occurrence: "The account field of a sign-in form: AutoFill offers saved accounts.") {
            $0.textContentType = .username
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        },
        InputState("oneTimeCode", in: .contentType, title: "One-time code",
                   occurrence: "A verification code field: iOS offers the code from a just-received message.") {
            $0.textContentType = .oneTimeCode
            $0.keyboardType = .numberPad
        },
        InputState("oneTimeCodeDefaultKeyboard", in: .contentType, title: "One-time code, default keyboard type",
                   occurrence: "A verification code field that takes letters as well as digits.") {
            $0.textContentType = .oneTimeCode
        },
        InputState("emailAddress", in: .contentType, title: "Email address",
                   occurrence: "An email field that asks for AutoFill of the user's own addresses.") {
            $0.textContentType = .emailAddress
            $0.keyboardType = .emailAddress
            $0.autocapitalizationType = .none
        },
        InputState("name", in: .contentType, title: "Name",
                   occurrence: "A full-name field in a contact or checkout form.") {
            $0.textContentType = .name
            $0.autocapitalizationType = .words
        },
        InputState("telephoneNumber", in: .contentType, title: "Telephone number",
                   occurrence: "A phone field in a contact or checkout form.") {
            $0.textContentType = .telephoneNumber
            $0.keyboardType = .phonePad
        },
        InputState("fullStreetAddress", in: .contentType, title: "Street address",
                   occurrence: "An address field in a delivery or billing form.") {
            $0.textContentType = .fullStreetAddress
            $0.autocapitalizationType = .words
        },
        InputState("postalCode", in: .contentType, title: "Postal code",
                   occurrence: "A postal code field in an address form.") {
            $0.textContentType = .postalCode
            $0.keyboardType = .numbersAndPunctuation
        },
        InputState("creditCardNumber", in: .contentType, title: "Card number",
                   occurrence: "The card number field of a payment form.") {
            $0.textContentType = .creditCardNumber
            $0.keyboardType = .numberPad
        },
        InputState("url", in: .contentType, title: "URL",
                   occurrence: "A website field in a profile or contact form.") {
            $0.textContentType = .URL
            $0.keyboardType = .URL
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        },
    ]

    private static let documentContexts: [InputState] = [
        InputState("empty", in: .documentContext, title: "Empty document",
                   occurrence: "A field that was just focused and holds nothing."),
        InputState("endOfWord", in: .documentContext, title: "Caret at the end of a word",
                   occurrence: "While typing, or after tapping at the end of existing text.",
                   document: .caretAfter("Hello world")),
        InputState("afterSpace", in: .documentContext, title: "Caret after a space",
                   occurrence: "Between words: the bar predicts the next word.",
                   document: .caretAfter("Hello world ")),
        InputState("afterDoubleSpace", in: .documentContext, title: "Caret after two spaces",
                   occurrence: "After a double tap on space where the full stop shortcut did not apply.",
                   document: .caretAfter("Hello world  ")),
        InputState("insideWord", in: .documentContext, title: "Caret inside a word",
                   occurrence: "After tapping into a word to fix it.",
                   document: DocumentContext(beforeCaret: "Hello wo", afterCaret: "rld again")),
        InputState("startOfDocument", in: .documentContext, title: "Caret at the start, text after",
                   occurrence: "After moving the caret to the very beginning of existing text.",
                   document: DocumentContext(afterCaret: "hello world")),
        InputState("wordSelected", in: .documentContext, title: "A word selected",
                   occurrence: "After a double tap on a word: typing replaces the selection.",
                   document: DocumentContext(beforeCaret: "Hello ", selected: "world", afterCaret: " again")),
        InputState("everythingSelected", in: .documentContext, title: "Everything selected",
                   occurrence: "After Select All, or in a field that selects its content on focus.",
                   document: DocumentContext(selected: "Hello world")),
        InputState("afterDigit", in: .documentContext, title: "Caret after a digit",
                   occurrence: "After a number was typed in ordinary text.",
                   document: .caretAfter("Room 12")),
        InputState("afterOpeningQuote", in: .documentContext, title: "Caret after an opening quote",
                   occurrence: "At the start of quoted speech.",
                   document: .caretAfter("She said \"")),
        InputState("afterEmoji", in: .documentContext, title: "Caret after an emoji",
                   occurrence: "After an emoji was inserted: one visible character, several code units to delete.",
                   document: .caretAfter("Nice 👍🏽")),
        InputState("multiLineEnd", in: .documentContext, title: "End of a multi-line text",
                   occurrence: "A note or a long message with several paragraphs.",
                   host: .textView,
                   document: .caretAfter("First paragraph.\n\nSecond paragraph")),
        InputState("emptyLineBetweenParagraphs", in: .documentContext, title: "Empty line between paragraphs",
                   occurrence: "The caret sits on a blank line with text above and below.",
                   host: .textView,
                   document: DocumentContext(beforeCaret: "First paragraph.\n", afterCaret: "\nSecond paragraph.")),
    ]

    private static let realWorld: [InputState] = [
        InputState("searchBar", in: .realWorld, title: "Search bar",
                   occurrence: "The search field of Settings, Mail, the App Store or any list with a search bar.",
                   host: .searchField) {
            $0.returnKeyType = .search
            $0.enablesReturnKeyAutomatically = true
        },
        InputState("browserAddressBar", in: .realWorld, title: "Browser address bar",
                   occurrence: "A browser's combined search and address field.") {
            $0.keyboardType = .webSearch
            $0.returnKeyType = .go
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        },
        InputState("messageComposer", in: .realWorld, title: "Message composer",
                   occurrence: "The multi-line field of a chat app: return inserts a line break, a button sends.",
                   host: .textView),
        InputState("tapRecordingField", in: .realWorld, title: "Field for recording taps",
                   occurrence: "A multi-line field holding one space, with no automatic capitals: where a script records which key each tap goes to.",
                   host: .textView,
                   document: .caretAfter(" ")) {
            $0.autocapitalizationType = .none
        },
        InputState("selectionRecordingText", in: .realWorld, title: "Text for recording selections",
                   occurrence: "Sentences over several lines with the caret inside a word: where a script records how a caret or a selection moves.",
                   host: .textView,
                   document: DocumentContext(beforeCaret: "Alpha beta gamma. Delta epsilon zeta eta.\nTheta iota ka",
                                             afterCaret: "ppa lambda mu.\n\nNu xi omicron.")) {
            $0.autocapitalizationType = .none
        },
        InputState("singleLineChat", in: .realWorld, title: "Single-line chat field",
                   occurrence: "A comment or chat field that sends on return.") {
            $0.returnKeyType = .send
            $0.enablesReturnKeyAutomatically = true
        },
        InputState("signInEmail", in: .realWorld, title: "Sign-in, email step",
                   occurrence: "The first field of a sign-in form.") {
            $0.keyboardType = .emailAddress
            $0.textContentType = .username
            $0.returnKeyType = .next
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
        },
        InputState("signInPassword", in: .realWorld, title: "Sign-in, password step",
                   occurrence: "The last field of a sign-in form.") {
            $0.isSecureTextEntry = true
            $0.textContentType = .password
            $0.returnKeyType = .go
        },
        InputState("verificationCode", in: .realWorld, title: "Verification code",
                   occurrence: "The six-digit code step of a two-factor sign-in.") {
            $0.keyboardType = .numberPad
            $0.textContentType = .oneTimeCode
        },
        InputState("contactName", in: .realWorld, title: "Contact name",
                   occurrence: "The first-name field of a new contact.") {
            $0.textContentType = .givenName
            $0.autocapitalizationType = .words
            $0.autocorrectionType = .no
            $0.returnKeyType = .next
        },
        InputState("paymentAmount", in: .realWorld, title: "Payment amount",
                   occurrence: "The amount field of a banking or expense app.") {
            $0.keyboardType = .decimalPad
        },
        InputState("mapsSearch", in: .realWorld, title: "Maps search",
                   occurrence: "The destination field of a maps app.",
                   host: .searchField) {
            $0.returnKeyType = .route
            $0.autocorrectionType = .no
        },
        InputState("socialPost", in: .realWorld, title: "Social post",
                   occurrence: "The composer of a social network app.",
                   host: .textView) {
            $0.keyboardType = .twitter
        },
        InputState("codeEditor", in: .realWorld, title: "Code editor or terminal",
                   occurrence: "A field that takes code or commands: nothing is capitalised, corrected or replaced.",
                   host: .textView,
                   document: .caretAfter("let name = ")) {
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
            $0.spellCheckingType = .no
            $0.smartQuotesType = .no
            $0.smartDashesType = .no
            $0.smartInsertDeleteType = .no
        },
        InputState("darkNote", in: .realWorld, title: "Note in an always-dark app",
                   occurrence: "A multi-line editor in an app with a dark-only design.",
                   host: .textView,
                   document: .caretAfter("Shopping list\n")) {
            $0.keyboardAppearance = .dark
        },
    ]
}
