import AVFoundation
import NoiseKit
import XCTest
@testable import MarblesApp

final class AudioOutputTests: XCTestCase {
    /// Exercise the actual source-node callback with AVFoundation buffers, without opening a device.
    func testRenderBlockChecksFormatAndWritesBothChannels() throws {
        let rate = 48_000.0
        let mixer = Mixer(sampleRate: rate, seed: 1)
        mixer.play(.binaural)
        let render = AudioOutput.renderBlock(for: mixer)
        var silent: ObjCBool = false
        var time = AudioTimeStamp()
        func buffer(channels: AVAudioChannelCount) throws -> AVAudioPCMBuffer {
            let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels))
            let output = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512))
            output.frameLength = 512
            return output
        }
        let mono = try buffer(channels: 1)
        let stereo = try buffer(channels: 2)
        XCTAssertEqual(render(&silent, &time, 512, mono.mutableAudioBufferList), kAudio_ParamError)
        XCTAssertEqual(render(&silent, &time, 513, stereo.mutableAudioBufferList), kAudio_ParamError)
        XCTAssertEqual(render(&silent, &time, 512, stereo.mutableAudioBufferList), noErr)
        let samples = try XCTUnwrap(stereo.floatChannelData)
        var left = [Float](repeating: 0, count: 512)
        var right = left
        let reference = Mixer(sampleRate: rate, seed: 1)
        reference.play(.binaural)
        reference.render(left: &left, right: &right, frames: 512)
        XCTAssertEqual(Array(UnsafeBufferPointer(start: samples[0], count: 512)), left)
        XCTAssertEqual(Array(UnsafeBufferPointer(start: samples[1], count: 512)), right)
    }
}
