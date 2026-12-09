import AVFAudio
import XCTest
@testable import Glider

final class GameAudioBufferTests: XCTestCase {
    func testBundledEffectsKeepTheirDurationOnOnePlaybackFormat() throws {
        let url = try XCTUnwrap(Bundle.main.resourceURL).appendingPathComponent("GameAssets")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil))
        var sourceRates = Set<Double>()
        var decodedCount = 0
        for case let sound as URL in files where sound.pathExtension == "wav" {
            let source = try AVAudioFile(forReading: sound)
            sourceRates.insert(source.processingFormat.sampleRate)
            let buffer = try XCTUnwrap(GameAudioBuffer.load(sound), sound.lastPathComponent)
            XCTAssertEqual(buffer.format, GameAudioBuffer.format)
            XCTAssertEqual(Double(buffer.frameLength) / buffer.format.sampleRate,
                           Double(source.length) / source.processingFormat.sampleRate, accuracy: 0.001,
                           sound.lastPathComponent)
            decodedCount += 1
        }
        XCTAssertGreaterThan(sourceRates.count, 2)
        XCTAssertGreaterThan(decodedCount, 50)
    }

    func testMissingOrNonAudioFileIsSilent() throws {
        let resources = try XCTUnwrap(Bundle.main.resourceURL)
        XCTAssertNil(GameAudioBuffer.load(resources.appendingPathComponent("missing-effect.wav")))
        XCTAssertNil(GameAudioBuffer.load(resources.appendingPathComponent("GameAssets/Images/1000.png")))
    }
}
