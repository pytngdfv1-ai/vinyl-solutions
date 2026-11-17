package vinyl.solutions

import android.media.audiofx.Visualizer
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import kotlin.math.abs
import kotlin.math.sqrt

/** Nivel real de lo que suena (Visualizer sobre la sesión de audio del reproductor). */
object LevelMeter : EventChannel.StreamHandler {
    private var viz: Visualizer? = null
    private var sink: EventChannel.EventSink? = null
    private val ui = Handler(Looper.getMainLooper())

    fun start(session: Int): Boolean {
        stop()
        return try {
            val v = Visualizer(session)
            v.captureSize = Visualizer.getCaptureSizeRange()[0].coerceAtLeast(256)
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

                override fun onFftDataCapture(vz: Visualizer?, fft: ByteArray?, rate: Int) {}
            }, Visualizer.getMaxCaptureRate(), true, false)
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
