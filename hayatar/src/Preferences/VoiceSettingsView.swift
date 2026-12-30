import AVFoundation
import SharedDefaults
import SwiftUI

struct VoiceSettingsView: View {
    @StateObject private var download = VoiceDownload()
    @State private var microphone = AVCaptureDevice.authorizationStatus(for: .audio)

    private static func megabytes(_ byteCount: Double) -> String {
        String(format: "%.0f", byteCount / 1_000_000)
    }
    private static let totalMegabytes = megabytes(Double(VoiceFile.totalByteCount))

    var body: some View {
        Section(
            header: Text("Voice input"),
            footer: Text("Armenian speech is turned into text on this device, with no connection once the model is downloaded. The keyboard's microphone key needs the model, the microphone and Full Access.")
        ) {
            switch download.phase {
            case .absent:
                Button("Download Armenian speech model (\(Self.totalMegabytes) MB)") { download.start() }
            case .downloading(let fraction):
                ProgressView(value: fraction) {
                    HStack {
                        Text("Downloading Armenian speech model…")
                        Spacer()
                        Text("\(Self.megabytes(fraction * Double(VoiceFile.totalByteCount))) of \(Self.totalMegabytes) MB")
                            .foregroundColor(.secondary)
                            .monospacedDigit()
                    }
                }
            case .present:
                HStack {
                    Text("Armenian speech model downloaded")
                    Spacer()
                    Button("Remove") { download.remove() }.foregroundColor(.red)
                }
                microphoneRow
            case .failed(let reason):
                Text(reason).foregroundColor(.secondary)
                Button("Try again") { download.start() }
            }
        }
    }

    @ViewBuilder private var microphoneRow: some View {
        switch microphone {
        case .authorized:
            Text("Microphone allowed")
        case .notDetermined:
            Button("Allow the microphone") {
                AVCaptureDevice.requestAccess(for: .audio) { _ in
                    DispatchQueue.main.async { microphone = AVCaptureDevice.authorizationStatus(for: .audio) }
                }
            }
        default:
            Button("Allow the microphone in Settings") {
                if let settings = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(settings) }
            }
        }
    }
}
