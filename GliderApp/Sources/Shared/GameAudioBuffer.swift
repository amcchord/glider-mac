import AVFAudio
#if canImport(AudioToolbox)
import AudioToolbox
#endif

/// AVAudioPlayerNode plays every scheduled buffer at its connection rate.
/// Classic house sounds have several different rates, even within one room.
enum GameAudioBuffer {
    static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
    private static let maxFrames: UInt32 = 4_194_304

    static func load(_ url: URL) -> AVAudioPCMBuffer? {
        #if !canImport(AudioToolbox)
        // watchOS exposes AVFAudio but not ExtAudioFile. Convert the bundled
        // samples to the same stereo connection rate used by the other shells.
        guard let file = try? AVAudioFile(forReading: url),
              file.length > 0, file.length <= Int64(maxFrames) else { return nil }
        let source = file.processingFormat
        let capacity = ceil(Double(file.length) * format.sampleRate / source.sampleRate) + 256
        guard capacity > 0, capacity <= Double(maxFrames),
              let converter = AVAudioConverter(from: source, to: format),
              let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(capacity)) else { return nil }
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { requested, status in
            guard let chunk = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: requested),
                  (try? file.read(into: chunk)) != nil, chunk.frameLength > 0 else {
                status.pointee = .endOfStream
                return nil
            }
            status.pointee = .haveData
            return chunk
        }
        guard status != .error, output.frameLength > 0 else { return nil }
        return output
        #else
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
        let estimated = ceil(Double(length) * format.sampleRate / source.mSampleRate)
        guard estimated > 0, estimated <= Double(maxFrames) else { return nil }
        var client = format.streamDescription.pointee
        size = UInt32(MemoryLayout.size(ofValue: client))
        guard ExtAudioFileSetProperty(file, kExtAudioFileProperty_ClientDataFormat, size, &client) == noErr else {
            return nil
        }

        // Loop ExtAudioFileRead until EOF (ioNumberFrames == 0) because sample-rate
        // conversion and compressed/imported formats may return partial reads per call.
        let paddedEstimate = UInt32(min(Double(maxFrames), estimated + 256))
        let chunkCapacity = min(maxFrames, max(4096, min(65_536, paddedEstimate)))
        guard let chunk = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunkCapacity),
              let chunkChannels = chunk.floatChannelData else { return nil }

        var leftSamples: [Float] = []
        var rightSamples: [Float] = []
        leftSamples.reserveCapacity(Int(paddedEstimate))
        rightSamples.reserveCapacity(Int(paddedEstimate))

        while leftSamples.count < Int(maxFrames) {
            let remaining = Int(maxFrames) - leftSamples.count
            var count = UInt32(min(Int(chunkCapacity), remaining))
            // Resetting frameLength restores mDataByteSize before every read.
            chunk.frameLength = count
            let status = ExtAudioFileRead(file, &count, chunk.mutableAudioBufferList)
            guard status == noErr else { return nil }
            if count == 0 {
                break
            }
            let frameCount = Int(count)
            leftSamples.append(contentsOf: UnsafeBufferPointer(start: chunkChannels[0], count: frameCount))
            rightSamples.append(contentsOf: UnsafeBufferPointer(start: chunkChannels[1], count: frameCount))
        }

        guard !leftSamples.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(leftSamples.count)),
              let destChannels = buffer.floatChannelData else { return nil }
        buffer.frameLength = UInt32(leftSamples.count)
        leftSamples.withUnsafeBufferPointer { sourceBuffer in
            if let base = sourceBuffer.baseAddress {
                destChannels[0].update(from: base, count: sourceBuffer.count)
            }
        }
        rightSamples.withUnsafeBufferPointer { sourceBuffer in
            if let base = sourceBuffer.baseAddress {
                destChannels[1].update(from: base, count: sourceBuffer.count)
            }
        }
        return buffer
        #endif
    }
}
