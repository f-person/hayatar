import Foundation

/// Once per device and, with sync on, once per iCloud account: a fetched copy cannot undo it, nor a later device redo it.
enum DictionaryOverride {
    static let appliedKey = "hasAppliedDictionaryOverride"

    static func apply(to storage: Storage) {
        let syncedCloud = storage.shouldUseCloud ? storage.cloud : nil
        let isAppliedOnDevice = storage.local.bool(forKey: appliedKey)
        // With sync on the choice is read from iCloud, so iCloud's marker tells whether that choice was overridden.
        if !(syncedCloud?.bool(forKey: appliedKey) ?? isAppliedOnDevice) {
            let choice = Preference<String>(storage: storage, key: .spellCheckDictionary)
            let stored = choice.value
            let replacement = dictionary(replacing: SpellCheckDictionary(rawValue: stored)).rawValue
            if replacement != stored {
                choice.value = replacement
            }
            syncedCloud?.set(true, forKey: appliedKey)
        }
        if !isAppliedOnDevice {
            storage.local.set(true, forKey: appliedKey)
        }
    }

    static func dictionary(replacing stored: SpellCheckDictionary?) -> SpellCheckDictionary {
        guard let stored else { return .hayatarReformed }
        switch stored.orthography {
        case .classical: return stored
        case .reformed: return .hayatarReformed
        }
    }
}
