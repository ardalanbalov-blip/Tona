import Foundation
import Testing
@testable import Tona

struct FollowRoomRuleTests {
    /// 10 ms blocks over the median window.
    private let blocks = Int(FollowRoomRule.medianSeconds * 100)

    @Test func medianIgnoresADoorSlamInTheWindow() throws {
        // A quiet room at -60 dBFS and a door that slams for 300 ms at 0 dBFS.
        var powers = [Float](repeating: 1e-6, count: blocks)
        for index in 120..<150 { powers[index] = 1 }
        let median = try #require(FollowRoomRule.median(powers))
        #expect(abs(FollowRoomRule.roomDB(medianPower: median) - -60) < 0.01)
    }

    @Test func medianFollowsTheRoomWhenMostOfTheWindowChanges() throws {
        var powers = [Float](repeating: 1e-6, count: blocks)
        for index in 0..<(blocks * 2 / 3) { powers[index] = 1e-4 }
        let median = try #require(FollowRoomRule.median(powers))
        #expect(abs(FollowRoomRule.roomDB(medianPower: median) - -40) < 0.01)
    }

    @Test func medianOfEvenCountsEmptyAndNonFiniteValues() {
        #expect(FollowRoomRule.median([]) == nil)
        #expect(FollowRoomRule.median([.nan, .infinity]) == nil)
        #expect(FollowRoomRule.median([3, 1, 2]) == 2)
        #expect(FollowRoomRule.median([4, 1, 3, 2]) == 2.5)
        #expect(FollowRoomRule.median([2, .nan, 1, 3]) == 2)
    }

    @Test func roomLevelIsDBFSWithAFloor() {
        #expect(abs(FollowRoomRule.roomDB(medianPower: 1) - 0) < 1e-6)
        #expect(abs(FollowRoomRule.roomDB(medianPower: 0.01) - -20) < 1e-4)
        #expect(abs(FollowRoomRule.roomDB(medianPower: 0) - -120) < 1e-3)
        #expect(abs(FollowRoomRule.roomDB(medianPower: -1) - -120) < 1e-3)
        #expect(abs(FollowRoomRule.roomDB(medianPower: .nan) - -120) < 1e-3)
    }

    @Test func aQuieterRoomRaisesAndANoisierRoomLowers() {
        // 10 dB quieter than the reference raises the sound 5 dB.
        #expect(FollowRoomRule.target(roomDB: -60, referenceDB: -50, rangeDB: 6) == 5)
        #expect(FollowRoomRule.target(roomDB: -40, referenceDB: -50, rangeDB: 6) == -5)
        #expect(FollowRoomRule.target(roomDB: -50, referenceDB: -50, rangeDB: 6) == 0)
    }

    @Test func targetStaysInsideTheRange() {
        #expect(FollowRoomRule.target(roomDB: -90, referenceDB: -50, rangeDB: 6) == 6)
        #expect(FollowRoomRule.target(roomDB: -10, referenceDB: -50, rangeDB: 6) == -6)
        #expect(FollowRoomRule.target(roomDB: -90, referenceDB: -50, rangeDB: 2) == 2)
        #expect(FollowRoomRule.target(roomDB: -90, referenceDB: -50, rangeDB: -4) == 4)
        #expect(FollowRoomRule.target(roomDB: .nan, referenceDB: -50, rangeDB: 6) == 0)
        for room in stride(from: -120.0, through: 0, by: 5) {
            for range in [2.0, 6, 10] {
                let target = FollowRoomRule.target(roomDB: room, referenceDB: -55, rangeDB: range)
                #expect(abs(target) <= range)
            }
        }
    }

    @Test func stepNeverExceedsOneDBPerSecond() {
        #expect(FollowRoomRule.step(from: 0, toward: 6, seconds: 0.25) == 0.25)
        #expect(FollowRoomRule.step(from: 0, toward: 6, seconds: 1) == 1)
        #expect(FollowRoomRule.step(from: 0, toward: -6, seconds: 2) == -2)
        #expect(FollowRoomRule.step(from: 1, toward: 1.2, seconds: 1) == 1.2)
        #expect(FollowRoomRule.step(from: 3, toward: 6, seconds: 0) == 3)
        #expect(FollowRoomRule.step(from: 3, toward: 6, seconds: -1) == 3)
        #expect(FollowRoomRule.step(from: 3, toward: .nan, seconds: 1) == 3)
        for target in stride(from: -10.0, through: 10, by: 0.7) {
            for seconds in [0.1, 0.25, 0.5, 1, 3] {
                let next = FollowRoomRule.step(from: 0.3, toward: target, seconds: seconds)
                #expect(abs(next - 0.3) <= FollowRoomRule.maxStepDBPerSecond * seconds + 1e-12)
                #expect(abs(next - target) <= abs(0.3 - target) + 1e-12)
            }
        }
    }

    @Test func stepsReachTheTargetAtOneDBPerSecond() {
        // Four ticks a second, as AmbientLevelMeter: 6 dB takes 6 s.
        var offset = 0.0
        var ticks = 0
        while offset < 6, ticks < 1_000 {
            offset = FollowRoomRule.step(from: offset, toward: 6, seconds: 0.25)
            ticks += 1
        }
        #expect(ticks == 24)
        #expect(offset == 6)
    }

    @Test func meterWindowCoversTheMedianSeconds() {
        #expect(AmbientLevelMeter.windowCapacity(blocksPerSecond: 100) == 300)
        #expect(AmbientLevelMeter.windowCapacity(blocksPerSecond: 0) == 300)
        #expect(AmbientLevelMeter.windowCapacity(blocksPerSecond: .nan) == 300)
        #expect(AmbientLevelMeter.windowCapacity(blocksPerSecond: 1_000_000) == RoomLevelTap.ringBlocks)
    }
}
