package vinyl.solutions

import android.media.audiofx.Visualizer
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import kotlin.math.abs
import kotlin.math.log10
import kotlin.math.pow
import kotlin.math.sqrt

/** Nivel real de lo que suena (Visualizer sobre la sesión de audio del reproductor). */
object LevelMeter : EventChannel.StreamHandler {
    private var viz: Visualizer? = null
    private var sink: EventChannel.EventSink? = null
    var fftSink: EventChannel.EventSink? = null
    const val BANDS = 32
    private val ui = Handler(Looper.getMainLooper())

    fun start(session: Int): Boolean {
        stop()
        return try {
            val v = Visualizer(session)
            val rng = Visualizer.getCaptureSizeRange()
            v.captureSize = 1024.coerceIn(rng[0], rng[1])
            v.setDataCaptureListener(object : Visualizer.OnDataCaptureListener {
                override fun onWaveFormDataCapture(vz: Visualizer?, wf: ByteArray?, rate: Int) {
                    if (wf == null || wf.isEmpty()) return
                    var sum = 0.0
                    var peak = 0.0
                    for (b in wf) {
                        val x = ((b.toInt() and 0xFF) - 128) / 128.0
                        sum += x * x
                        peak = maxOf(peak, abs(x))
                    }
                    val rms = sqrt(sum / wf.size)
                    ui.post { sink?.success(listOf(rms, peak)) }
                }

                override fun onFftDataCapture(vz: Visualizer?, fft: ByteArray?, rate: Int) {
                    if (fft == null || fft.size < 8) return
                    val n = fft.size / 2 // bins útiles (re, im)
                    val hz = (rate / 1000.0) / 2.0 / n // Hz por bin (rate en mHz, Nyquist = rate/2)
                    val out = DoubleArray(BANDS)
                    for (b in 0 until BANDS) {
                        // bandas logarítmicas de 40 Hz a 16 kHz
                        val lo = 40.0 * (400.0).pow(b.toDouble() / BANDS)
                        val hi = 40.0 * (400.0).pow((b + 1).toDouble() / BANDS)
                        val i0 = (lo / hz).toInt().coerceIn(1, n - 1)
                        val i1 = (hi / hz).toInt().coerceIn(i0, n - 1)
                        var peak = 0.0
                        for (k in i0..i1) {
                            val re = fft[2 * k].toDouble()
                            val im = fft[2 * k + 1].toDouble()
                            peak = maxOf(peak, sqrt(re * re + im * im))
                        }
                        // 0..1 en escala dB (≈ 0–46 dB útiles) y algo de realce a agudos
                        val db = 20.0 * log10(peak + 1.0)
                        out[b] = ((db / 46.0) * (0.85 + 0.3 * b / BANDS)).coerceIn(0.0, 1.0)
                    }
                    ui.post { fftSink?.success(out.toList()) }
                }
            }, Visualizer.getMaxCaptureRate(), true, true)
            v.enabled = true
            viz = v
            true
        } catch (e: Throwable) {
            viz = null
            false
        }
    }

    fun stop() {
        try {
            viz?.enabled = false
            viz?.release()
        } catch (_: Throwable) {
        }
        viz = null
    }

    override fun onListen(args: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(args: Any?) {
        sink = null
    }
}

/** Espectro (32 bandas logarítmicas, 0..1) del Visualizer. */
object SpectrumStream : EventChannel.StreamHandler {
    override fun onListen(args: Any?, events: EventChannel.EventSink?) {
        LevelMeter.fftSink = events
    }

    override fun onCancel(args: Any?) {
        LevelMeter.fftSink = null
    }
}
