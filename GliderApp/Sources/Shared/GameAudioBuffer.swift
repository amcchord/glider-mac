import AVFAudio
import AudioToolbox

/// AVAudioPlayerNode plays every scheduled buffer at its connection rate.
/// Classic house sounds have several different rates, even within one room.
enum GameAudioBuffer {
    static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!

    static func load(_ url: URL) -> AVAudioPCMBuffer? {
        var handle: ExtAudioFileRef?
        guard ExtAudioFileOpenURL(url as CFURL, &handle) == noErr, let file = handle else { return nil }
        defer { ExtAudioFileDispose(file) }

        var source = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout.size(ofValue: source))
        guard ExtAudioFileGetProperty(file, kExtAudioFileProperty_FileDataFormat, &size, &source) == noErr,
              source.mSampleRate.isFinite, source.mSampleRate > 0 else { return nil }
        var length: Int64 = 0
        size = UInt32(MemoryLayout.size(ofValue: length))
        guard ExtAudioFileGetProperty(file, kExtAudioFileProperty_FileLengthFrames, &size, &length) == noErr,
              length > 0 else { return nil }
        // House audio is decoded into memory. Bound the allocation before converting to UInt32.
        let frames = ceil(Double(length) * format.sampleRate / source.mSampleRate)
        guard frames > 0, frames <= 4_194_304 else { return nil }
        var client = format.streamDescription.pointee
        size = UInt32(MemoryLayout.size(ofValue: client))
        guard ExtAudioFileSetProperty(file, kExtAudioFileProperty_ClientDataFormat, size, &client) == noErr,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(frames)) else { return nil }
        var count = buffer.frameCapacity
        buffer.frameLength = count
        guard ExtAudioFileRead(file, &count, buffer.mutableAudioBufferList) == noErr, count > 0 else { return nil }
        buffer.frameLength = count
        return buffer
    }
}
