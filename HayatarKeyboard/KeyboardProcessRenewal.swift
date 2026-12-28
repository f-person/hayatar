import Foundation
import os

/// What iOS itself keeps of every opening stays in the process for good (2 to 35 KB an opening, measured). A closed
/// keyboard that has opened often, or has little left before iOS's memory limit, ends its process: the next opening
/// starts a new one in time, where a process ended under a showing keyboard leaves iOS's own keyboard in its place.
enum KeyboardProcessRenewal {
    static let mostOpenings = 500
    static let leastAvailableBytes = 16 * 1_048_576

    private static var openings = 0

    static func keyboardOpened() {
        openings += 1
    }

    static func keyboardClosed() {
        // The simulator sets no limit and answers 0.
        let availableBytes = os_proc_available_memory()
        let isShortOfMemory = availableBytes > 0 && availableBytes < leastAvailableBytes
        guard openings >= mostOpenings || isShortOfMemory else { return }
        exit(0)
    }
}
