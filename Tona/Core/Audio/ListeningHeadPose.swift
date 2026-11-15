// Kopierad från Misoki: Misoki/Core/Audio/ListeningHeadPose.swift @ 2c4107c7
import AVFoundation
import simd

/// Relative headphone attitude, recentered on the first valid sample.
/// Core Motion headphone axes: x right, y forward, z up. Audio axes:
/// x right, y up, z back. Rotate vectors instead of subtracting Euler angles.
///
/// With the sample's gravity, the centre keeps only the direction the head
/// faces, level: looking down at the phone while starting the sound or
/// recentering does not tilt the sound once you look up. Without gravity the
/// whole attitude is the centre.
struct ListeningHeadPose {
    private var reference: simd_quatd?

    mutating func recenter() { reference = nil }

    mutating func orientation(for attitude: simd_quatd, gravity: SIMD3<Double>? = nil) -> AVAudio3DVectorOrientation? {
        let components = attitude.vector
        let length = simd_length(components)
        guard components.x.isFinite, components.y.isFinite,
              components.z.isFinite, components.w.isFinite,
              length.isFinite, length > 0.000001 else { return nil }
        let current = simd_normalize(attitude)
        if reference == nil { reference = Self.level(current, gravity: gravity) ?? current }
        let relative = reference!.inverse * current
        let forward = relative.act(SIMD3<Double>(0, 1, 0))
        let up = relative.act(SIMD3<Double>(0, 0, 1))
        func audioVector(_ v: SIMD3<Double>) -> AVAudio3DVector {
            AVAudio3DVector(x: Float(v.x), y: Float(v.z), z: Float(-v.y))
        }
        return AVAudio3DVectorOrientation(forward: audioVector(forward), up: audioVector(up))
    }

    /// The attitude facing the same way, level: up against gravity, forward
    /// the head's forward on the horizontal plane. Nil without usable gravity
    /// or when the head points almost straight up or down.
    static func level(_ attitude: simd_quatd, gravity: SIMD3<Double>?) -> simd_quatd? {
        guard let gravity, gravity.x.isFinite, gravity.y.isFinite, gravity.z.isFinite else { return nil }
        let strength = simd_length(gravity)
        guard strength > 0.5, strength < 1.5 else { return nil }
        let up = -attitude.act(gravity / strength)
        let forward = attitude.act(SIMD3<Double>(0, 1, 0))
        let flat = forward - simd_dot(forward, up) * up
        guard simd_length(flat) > 0.3 else { return nil }
        let ahead = simd_normalize(flat)
        let right = simd_cross(ahead, up)
        return simd_normalize(simd_quatd(simd_double3x3(columns: (right, ahead, up))))
    }
}
