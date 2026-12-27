import AudioToolbox
import CoreAudio
import Foundation
import os

/// Measures the sound that the Mac is playing, for views that draw it.
///
/// Audio is read through a private Core Audio tap that does not change what is heard. Samples are analyzed in memory
/// and discarded. The tap only exists while a view needs it. Without the "System Audio Recording" permission
/// macOS delivers silence, so the levels stay at zero.
nonisolated final class SystemAudioLevelMonitor: @unchecked Sendable {
    static let shared = SystemAudioLevelMonitor()

    /// Audio taps need macOS 14.2.
    static var isSupported: Bool {
        if #available(macOS 14.2, *) { true } else { false }
    }

    /// Views come and go when the notch changes its size, so the tap is kept for a moment.
    private static let stopDelay: TimeInterval = 1.5
    /// Levels older than this are treated as silence.
    private static let staleInterval: TimeInterval = 0.25

    private struct Published {
        var levels = [Float](repeating: 0, count: AudioBandAnalyzer.bandCount)
        var updatedAt: TimeInterval = 0
    }

    private let published = OSAllocatedUnfairLock(initialState: Published())
    private let controlQueue = DispatchQueue(label: "DynamicNotch.SystemAudioLevelMonitor.control")
    private let audioQueue = DispatchQueue(label: "DynamicNotch.SystemAudioLevelMonitor.audio", qos: .userInteractive)
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DynamicNotch", category: "SystemAudioLevel")

    // The properties below are only used on `controlQueue`.
    private var userCount = 0
    private var pendingStop: DispatchWorkItem?
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    private var isObservingOutputDevice = false

    private init() {}

    /// Current level per band, from low to high frequencies.
    var levels: [Float] {
        let now = ProcessInfo.processInfo.systemUptime
        return published.withLock { state in
            now - state.updatedAt < Self.staleInterval
                ? state.levels
                : [Float](repeating: 0, count: AudioBandAnalyzer.bandCount)
        }
    }

    /// Every call must be balanced with `endUse()`.
    func beginUse() {
        controlQueue.async { [self] in
            userCount += 1
            pendingStop?.cancel()
            pendingStop = nil
            if ioProcID == nil { startTap() }
        }
    }

    func endUse() {
        controlQueue.async { [self] in
            userCount = max(userCount - 1, 0)
            guard userCount == 0, pendingStop == nil else { return }

            let stop = DispatchWorkItem { [weak self] in
                self?.pendingStop = nil
                self?.stopTap()
            }
            pendingStop = stop
            controlQueue.asyncAfter(deadline: .now() + Self.stopDelay, execute: stop)
        }
    }

    private func startTap() {
        guard #available(macOS 14.2, *) else { return }
        observeOutputDeviceIfNeeded()

        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: ownProcessObjects())
        description.name = "CapsuleNotch waveform"
        description.isPrivate = true
        description.muteBehavior = .unmuted

        var status = AudioHardwareCreateProcessTap(description, &tapID)
        guard status == noErr else { return fail("create tap", status) }

        var format = AudioStreamBasicDescription()
        var formatSize = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var formatAddress = Self.address(kAudioTapPropertyFormat)
        status = AudioObjectGetPropertyData(tapID, &formatAddress, 0, nil, &formatSize, &format)
        guard status == noErr else { return fail("read tap format", status) }
        guard format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mBitsPerChannel == 32,
              let analyzer = AudioBandAnalyzer(sampleRate: format.mSampleRate) else {
            return fail("use tap format", kAudioHardwareUnsupportedOperationError)
        }

        let device: [String: Any] = [
            kAudioAggregateDeviceNameKey: "CapsuleNotch waveform",
            kAudioAggregateDeviceUIDKey: "DynamicNotch.waveform.\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString]]
        ]
        status = AudioHardwareCreateAggregateDevice(device as CFDictionary, &deviceID)
        guard status == noErr else { return fail("create device", status) }

        status = AudioDeviceCreateIOProcIDWithBlock(&ioProcID, deviceID, audioQueue) { [published] _, input, _, _, _ in
            Self.analyze(input, with: analyzer)
            let levels = analyzer.levels
            let now = ProcessInfo.processInfo.systemUptime
            published.withLock { $0 = Published(levels: levels, updatedAt: now) }
        }
        guard status == noErr, let ioProcID else { return fail("create IO", status) }

        status = AudioDeviceStart(deviceID, ioProcID)
        guard status == noErr else { return fail("start", status) }
        logger.info("Audio tap started at \(format.mSampleRate, privacy: .public) Hz")
    }

    private func stopTap() {
        if let ioProcID {
            AudioDeviceStop(deviceID, ioProcID)
            AudioDeviceDestroyIOProcID(deviceID, ioProcID)
        }
        if deviceID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(deviceID) }
        if #available(macOS 14.2, *), tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        ioProcID = nil
        deviceID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
    }

    private func fail(_ step: String, _ status: OSStatus) {
        logger.error("Audio tap failed to \(step, privacy: .public): \(status, privacy: .public)")
        stopTap()
    }

    /// The tap follows the output device, for example when headphones are connected.
    private func observeOutputDeviceIfNeeded() {
        guard !isObservingOutputDevice else { return }
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        let status = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject), &address, controlQueue
        ) { [weak self] _, _ in
            guard let self, self.userCount > 0 else { return }
            self.stopTap()
            self.startTap()
        }
        isObservingOutputDevice = status == noErr
    }

    private func ownProcessObjects() -> [AudioObjectID] {
        var pid = ProcessInfo.processInfo.processIdentifier
        var object = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = Self.address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address,
            UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object
        )
        return status == noErr && object != kAudioObjectUnknown ? [object] : []
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    private static func analyze(_ input: UnsafePointer<AudioBufferList>, with analyzer: AudioBandAnalyzer) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let first = buffers.first, let left = first.mData?.assumingMemoryBound(to: Float.self) else { return }

        let channels = max(Int(first.mNumberChannels), 1)
        let frames = Int(first.mDataByteSize) / (MemoryLayout<Float>.size * channels)
        if channels > 1 {
            analyzer.process(count: frames) { (left[$0 * channels] + left[$0 * channels + 1]) * 0.5 }
        } else if buffers.count > 1, let right = buffers[1].mData?.assumingMemoryBound(to: Float.self) {
            analyzer.process(count: frames) { (left[$0] + right[$0]) * 0.5 }
        } else {
            analyzer.process(count: frames) { left[$0] }
        }
    }
}
