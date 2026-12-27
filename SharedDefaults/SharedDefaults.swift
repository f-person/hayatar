//
//  SharedDefaults.swift
//  SharedDefaults
//
//  Created by arshak ‎ on 07.04.23.
//

import Foundation

public class SharedDefaults {
    public convenience init(canAccessCloud: Bool) {
        self.init(canAccessCloud: canAccessCloud, localSuiteName: SharedDefaults.appGroupID) {
            FileManager.default.ubiquityIdentityToken != nil ? NSUbiquitousKeyValueStore.default : nil
        }
    }
    
    init(canAccessCloud: Bool, localSuiteName: String, signedInCloudStore: @escaping () -> NSUbiquitousKeyValueStore?) {
        NSLog("++ Init defaults")
        self.canAccessCloud = canAccessCloud
        self.localSuiteName = localSuiteName
        self.signedInCloudStore = signedInCloudStore
    }
    
    deinit {
        NSLog("++ DeInit defaults")
    }
    
    private let canAccessCloud: Bool
    private let localSuiteName: String
    private let signedInCloudStore: () -> NSUbiquitousKeyValueStore?
    
    public static let appGroupID = "group.dev.fperson.hayatar.shareddefaults"
    
    public var localStore: UserDefaults? {
        UserDefaults(suiteName: localSuiteName)
    }
    
    private var cloudStore: NSUbiquitousKeyValueStore? {
        canAccessCloud ? signedInCloudStore() : nil
    }
    
    private var shouldUseCloud: Bool {
        let enableSyncKey = PreferenceKey.enableSync
        lazy var isSyncEnabled = cloudStore?.bool(forKey: enableSyncKey.rawValue) ?? enableSyncKey.defaultValue as! Bool
        
        return canAccessCloud && isSyncEnabled
    }
    
    // Every opener (keyboard, app, capture) gets the one-time dictionary move before its first read or write.
    private lazy var storages: Storage = {
        let storage = Storage(local: localStore!, cloud: cloudStore, shouldUseCloud: shouldUseCloud)
        DictionaryOverride.apply(to: storage)
        return storage
    }()
    
    public lazy var enableHapticFeedback = Preference<Bool>(storage: storages, key: .enableHapticFeedback)
    public lazy var enableAudioFeedback = Preference<Bool>(storage: storages, key: .enableAudioFeedback)
    public lazy var colonCalloutCharacters = Preference<String>(storage: storages, key: .colonCalloutCharacters)
    public lazy var commaCalloutCharacters = Preference<String>(storage: storages, key: .commaCalloutCharacters)
    public lazy var enableAutocapitalization = Preference<Bool>(storage: storages, key: .enableAutocapitalization)
    public lazy var displayCalloutHints = Preference<Bool>(storage: storages, key: .displayCalloutHints)
    public lazy var replaceYev = Preference<Bool>(storage: storages, key: .replaceYev)
    public lazy var spellCheckDictionary = Preference<String>(storage: storages, key: .spellCheckDictionary)
    public lazy var layout = Preference<String>(storage: storages, key: .layout)
    public lazy var enableSuggestions = Preference<Bool>(storage: storages, key: .enableSuggestions)
    public lazy var commaReplacement = Preference<String>(storage: storages, key: .commaReplacement)
    public lazy var colonReplacement = Preference<String>(storage: storages, key: .colonReplacement)
    public lazy var displayColon = Preference<Bool>(storage: storages, key: .displayColon)
    public lazy var favorLikelyLetters = Preference<Bool>(storage: storages, key: .favorLikelyLetters)
    public lazy var enableSwipeTyping = Preference<Bool>(storage: storages, key: .enableSwipeTyping)
    public lazy var vyunKeyTypesU = Preference<Bool>(storage: storages, key: .vyunKeyTypesU)
    public lazy var keyboardTheme = Preference<String>(storage: storages, key: .keyboardTheme)
    public lazy var suggestionBarHeight = Preference<String>(storage: storages, key: .suggestionBarHeight)
    public lazy var keySize = Preference<String>(storage: storages, key: .keySize)
    public lazy var showEmojiKey = Preference<Bool>(storage: storages, key: .showEmojiKey)

    public lazy var enableSync: Preference<Bool> = {
        var storage = storages
        storage.shouldUseCloud = canAccessCloud
        return Preference<Bool>(storage: storage, key: .enableSync)
    }()
    
    public func resetToDefaults() {
        enableHapticFeedback.value = enableHapticFeedback.key.defaultValue as! Bool
        enableAudioFeedback.value = enableAudioFeedback.key.defaultValue as! Bool
        colonCalloutCharacters.value = colonCalloutCharacters.key.defaultValue as! String
        commaCalloutCharacters.value = commaCalloutCharacters.key.defaultValue as! String
        enableAutocapitalization.value = enableAutocapitalization.key.defaultValue as! Bool
        displayCalloutHints.value = displayCalloutHints.key.defaultValue as! Bool
        replaceYev.value = replaceYev.key.defaultValue as! Bool
        spellCheckDictionary.value = spellCheckDictionary.key.defaultValue as! String
        colonReplacement.value = colonReplacement.key.defaultValue as! String
        displayColon.value = displayColon.key.defaultValue as! Bool
        vyunKeyTypesU.value = vyunKeyTypesU.key.defaultValue as! Bool
        keyboardTheme.value = keyboardTheme.key.defaultValue as! String
        suggestionBarHeight.value = suggestionBarHeight.key.defaultValue as! String
        keySize.value = keySize.key.defaultValue as! String
    }
    
    public func syncPreferencesToCloud() {
        guard let iCloudStore = cloudStore else {
            NSLog("Error: iCloud store is not available")
            return
        }
        
        for key in PreferenceKey.allCases {
            let localValue = getLocal(key.rawValue, defaultValue: key.defaultValue)
            iCloudStore.set(localValue, forKey: key.rawValue)
        }
    }
    
    public func stopSyncingWithCloud() {
        for key in PreferenceKey.allCases {
            cloudStore?.removeObject(forKey: key.rawValue)
        }
    }
    
    public func syncPreferencesToLocal() {
        guard let iCloudStore = cloudStore else {
            NSLog("Error: iCloud store is not available")
            return
        }
        
        for key in PreferenceKey.allCases {
            let cloudValue = iCloudStore.object(forKey: key.rawValue) ?? key.defaultValue
            localStore?.set(cloudValue, forKey: key.rawValue)
        }
    }
    
    private func getLocal<T>(_ key: String, defaultValue: T) -> T {
        return localStore?.object(forKey: key) as? T ?? defaultValue
    }
    
    /**
     Fetches cloud preferences if sync is enabled.
     */
    public func maybeFetchCloudPreferences() {
        if enableSync.value {
            syncPreferencesToLocal()
        }
    }
}
