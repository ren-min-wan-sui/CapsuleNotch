import Accelerate

/// Turns a stream of audio samples into one level per frequency band, from low to high.
nonisolated final class AudioBandAnalyzer {
    static let bandCount = 6

    /// Band borders in Hz.
    private static let bandEdges: [Float] = [40, 130, 320, 750, 1_800, 4_500, 12_000]
    /// Music and speech carry less energy the higher the band, so higher bands get a boost in dB.
    private static let bandBoost: [Float] = [0, 0, 2, 5, 9, 14]
    private static let fftSize = 1_024
    private static let hopSize = 512
    /// Quieter than this counts as silence.
    private static let silenceThreshold: Float = -72
    /// The loudest band of the recent past maps to 1, but never anything quieter than this.
    private static let minimumReference: Float = -48
    private static let dynamicRange: Float = 30
    private static let referenceDecayPerSecond: Float = 4

    /// Levels from 0 (silent) to 1 (as loud as the loudest recent band).
    private(set) var levels = [Float](repeating: 0, count: bandCount)

    private let sampleRate: Float
    private let setup: FFTSetup
    private let log2Size: vDSP_Length
    private var history = [Float](repeating: 0, count: fftSize)
    private var pendingCount = 0
    private var window = [Float](repeating: 0, count: fftSize)
    private var windowed = [Float](repeating: 0, count: fftSize)
    private var real = [Float](repeating: 0, count: fftSize / 2)
    private var imaginary = [Float](repeating: 0, count: fftSize / 2)
    private var power = [Float](repeating: 0, count: fftSize / 2)
    private let bandBins: [Range<Int>]
    private var reference = minimumReference

    init?(sampleRate: Double) {
        let log2Size = vDSP_Length(Self.fftSize.trailingZeroBitCount)
        guard sampleRate > 0, let setup = vDSP_create_fftsetup(log2Size, FFTRadix(kFFTRadix2)) else { return nil }
        self.sampleRate = Float(sampleRate)
        self.setup = setup
        self.log2Size = log2Size

        let binWidth = Float(sampleRate) / Float(Self.fftSize)
        let lastBin = Self.fftSize / 2
        bandBins = (0..<Self.bandCount).map { band in
            let lower = min(max(Int((Self.bandEdges[band] / binWidth).rounded()), 1), lastBin - 1)
            let upper = min(max(Int((Self.bandEdges[band + 1] / binWidth).rounded()), lower + 1), lastBin)
            return lower..<upper
        }
        vDSP_hann_window(&window, vDSP_Length(Self.fftSize), Int32(vDSP_HANN_DENORM))
    }

    deinit {
        vDSP_destroy_fftsetup(setup)
    }

    /// - Parameter sample: Returns the mono sample at the given index.
    func process(count: Int, sample: (Int) -> Float) {
        for index in 0..<count {
            history[Self.fftSize - Self.hopSize + pendingCount] = sample(index)
            pendingCount += 1
            if pendingCount == Self.hopSize {
                analyze()
                history.withUnsafeMutableBufferPointer { buffer in
                    guard let base = buffer.baseAddress else { return }
                    base.update(from: base + Self.hopSize, count: Self.fftSize - Self.hopSize)
                }
                pendingCount = 0
            }
        }
    }

    private func analyze() {
        let size = vDSP_Length(Self.fftSize)
        let halfSize = Self.fftSize / 2

        vDSP_vmul(history, 1, window, 1, &windowed, 1, size)
        real.withUnsafeMutableBufferPointer { realBuffer in
            imaginary.withUnsafeMutableBufferPointer { imaginaryBuffer in
                guard let realBase = realBuffer.baseAddress, let imaginaryBase = imaginaryBuffer.baseAddress else { return }
                var split = DSPSplitComplex(realp: realBase, imagp: imaginaryBase)
                windowed.withUnsafeBytes { bytes in
                    guard let complex = bytes.bindMemory(to: DSPComplex.self).baseAddress else { return }
                    vDSP_ctoz(complex, 2, &split, 1, vDSP_Length(halfSize))
                }
                vDSP_fft_zrip(setup, &split, 1, log2Size, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &power, 1, vDSP_Length(halfSize))
            }
        }

        let scale = 4 / Float(Self.fftSize * Self.fftSize)
        var decibels = [Float](repeating: -160, count: Self.bandCount)
        for (band, bins) in bandBins.enumerated() {
            var energy: Float = 0
            for bin in bins { energy += power[bin] }
            decibels[band] = 10 * log10(max(energy * scale, 1e-16))
        }

        let isSilent = (decibels.max() ?? -160) < Self.silenceThreshold
        for band in 0..<Self.bandCount { decibels[band] += Self.bandBoost[band] }

        let hopDuration = Float(Self.hopSize) / sampleRate
        reference = max(
            reference - Self.referenceDecayPerSecond * hopDuration,
            isSilent ? Self.minimumReference : (decibels.max() ?? Self.minimumReference),
            Self.minimumReference
        )

        for band in 0..<Self.bandCount {
            let target = isSilent ? 0 : min(max((decibels[band] - reference) / Self.dynamicRange + 1, 0), 1)
            // Bars jump up with the sound and fall back a little slower, so single beats stay visible.
            let timeConstant: Float = target > levels[band] ? 0.012 : 0.085
            levels[band] += (target - levels[band]) * (1 - exp(-hopDuration / timeConstant))
        }
    }
}
