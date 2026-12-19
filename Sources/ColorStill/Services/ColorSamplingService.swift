import AppKit
import ColorStillCore

/// The short confirmation sound played when a pick succeeds (never on cancel).
@MainActor
enum PickSound {
    private static let sound: NSSound? = {
        let sound = NSSound(named: NSSound.Name("Pop"))
        sound?.volume = 0.6
        return sound
    }()

    static func play() {
        guard let sound else { return }
        if sound.isPlaying { sound.stop() }
        sound.play()
    }
}

/// Screen sampling through AppKit's `NSColorSampler`, which shows the system magnifier loupe.
/// It does not require Screen Recording permission.
@MainActor
final class ColorSamplingService {
    struct Sample {
        var color: ColorValue
        var spaceName: String?
    }

    private var sampler: NSColorSampler?

    var isSampling: Bool { sampler != nil }

    /// Returns nil when the user cancels (Escape or a click that samples nothing).
    func sample() async -> Sample? {
        guard sampler == nil else { return nil }
        let sampler = NSColorSampler()
        self.sampler = sampler
        defer { self.sampler = nil }
        return await withCheckedContinuation { (continuation: CheckedContinuation<Sample?, Never>) in
            sampler.show { picked in
                guard let picked else {
                    continuation.resume(returning: nil)
                    return
                }
                guard let value = ColorValue(nsColor: picked) else {
                    Log.sampling.error("Sampled color could not be converted to RGB")
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: Sample(color: value.normalized, spaceName: picked.colorSpace.localizedName))
            }
        }
    }
}
