// Kopierad från Misoki: Misoki/Core/Audio/ListeningHeadTracker.swift @ 2c4107c7
import AVFoundation
import CoreMotion
import simd

/// Owns one output stage's sensor subscription. No microphone or render-thread work.
/// The lock fences callbacks before the owner detaches its environment node.
/// The first `startDeviceMotionUpdates` shows iOS's motion permission prompt, so
/// Info.plist must have `NSMotionUsageDescription`.
final class ListeningHeadTracker {
    /// Post this to make the direction the head faces now the centre of the sound stage.
    static let recenterNotification = Notification.Name("com.enovira.tona.recenterHead")
    private let motion = CMHeadphoneMotionManager()
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "com.enovira.tona.headMotion"
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInteractive
        return queue
    }()
    private let lock = NSLock()
    private var generation = 0
    private var pose = ListeningHeadPose()
    private weak var environment: AVAudioEnvironmentNode?
    private var observer: NSObjectProtocol?
    private var lastUpdate: TimeInterval = 0
    private var message = String(localized: "Huvudspårning av")

    var status: String {
        lock.lock(); defer { lock.unlock() }
        if lastUpdate > 0 && ProcessInfo.processInfo.systemUptime - lastUpdate > 2 {
            return String(localized: "Huvudspårning saknar rörelsedata · ljudbilden är fryst")
        }
        return message
    }

    func start(environment: AVAudioEnvironmentNode) {
        stop()
        lock.lock()
        self.environment = environment
        pose.recenter()
        let token = generation
        if CMHeadphoneMotionManager.authorizationStatus() == .denied ||
            CMHeadphoneMotionManager.authorizationStatus() == .restricted {
            message = String(localized: "Fast ljudbild · tillåt Rörelse och kondition för huvudspårning")
            lock.unlock()
            return
        }
        guard motion.isDeviceMotionAvailable else {
            message = String(localized: "Fast ljudbild · huvudspårning är inte tillgänglig med dessa hörlurar")
            lock.unlock()
            return
        }
        message = String(localized: "Huvudspårning väntar på rörelsedata")
        lock.unlock()
        observer = NotificationCenter.default.addObserver(forName: Self.recenterNotification,
                                                          object: nil, queue: nil) { [weak self] _ in
            guard let self else { return }
            self.lock.lock(); defer { self.lock.unlock() }
            self.pose.recenter()
        }
        motion.startDeviceMotionUpdates(to: queue) { [weak self] sample, error in
            guard let self else { return }
            self.lock.lock(); defer { self.lock.unlock() }
            guard self.generation == token, let room = self.environment else { return }
            guard error == nil, let sample else {
                self.message = String(localized: "Huvudspårning otillgänglig · ljudbilden är fryst")
                self.lastUpdate = 0
                return
            }
            // Do not label replayed or stale sensor samples as live tracking.
            let now = ProcessInfo.processInfo.systemUptime
            guard sample.timestamp.isFinite, now - sample.timestamp < 2,
                  sample.timestamp > self.lastUpdate else { return }
            let q = sample.attitude.quaternion
            // Gravity keeps a new centre level (ListeningHeadPose.level).
            let gravity = SIMD3<Double>(sample.gravity.x, sample.gravity.y, sample.gravity.z)
            guard let orientation = self.pose.orientation(for: simd_quatd(ix: q.x, iy: q.y, iz: q.z, r: q.w),
                                                          gravity: gravity) else { return }
            room.listenerVectorOrientation = orientation
            self.lastUpdate = sample.timestamp
            self.message = String(localized: "Huvudspårning aktiv")
        }
    }

    func stop() {
        lock.lock()
        generation += 1
        environment = nil
        pose.recenter()
        lastUpdate = 0
        message = String(localized: "Huvudspårning av")
        lock.unlock()
        motion.stopDeviceMotionUpdates()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }

    deinit { stop() }
}
