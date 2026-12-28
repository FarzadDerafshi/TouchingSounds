package app.touchingsounds

import android.content.ContentValues
import android.content.Context
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.webkit.CookieManager
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.net.HttpURLConnection
import java.net.URL
import java.util.TimeZone
import kotlin.concurrent.thread
import kotlin.math.roundToInt

// Everything here uses the application context: the radio outlives this screen.
class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val native = Native(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "touchingsounds/native")
            .setMethodCallHandler(native::handle)
    }
}

private class Native(private val app: Context) {
    private val audio = app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val main = Handler(Looper.getMainLooper())

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "cookies" -> {
                CookieManager.getInstance().flush()
                result.success(CookieManager.getInstance().getCookie(call.arguments as String) ?: "")
            }
            "timeZone" -> result.success(TimeZone.getDefault().id)
            "volume" -> {
                val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                result.success((audio.getStreamVolume(AudioManager.STREAM_MUSIC) * 100.0 / max).roundToInt())
            }
            "setVolume" -> {
                val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                try {
                    audio.setStreamVolume(AudioManager.STREAM_MUSIC, ((call.arguments as Int) * max / 100.0).roundToInt(), 0)
                } catch (_: SecurityException) { /* do not disturb */ }
                result.success(null)
            }
            "keepWifi" -> { keepWifi(call.arguments as Boolean); result.success(null) }
            "speakerPost" -> inBackground(result) {
                speakerPost(call.argument<String>("path")!!, call.argument<String>("xml")!!)
            }
            "savePicture" -> inBackground(result) {
                savePicture(call.argument<ByteArray>("bytes")!!, call.argument<String>("name")!!, call.argument<String>("mime")!!)
            }
            else -> result.notImplemented()
        }
    }

    private fun inBackground(result: MethodChannel.Result, work: () -> Any) {
        thread {
            try {
                val r = work()
                main.post { result.success(r) }
            } catch (e: Exception) {
                main.post { result.error("failed", e.message, null) }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun keepWifi(on: Boolean) {
        val held = wifiLock ?: (app.getSystemService(Context.WIFI_SERVICE) as WifiManager)
            .createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "touchingsounds:radio")
            .apply { setReferenceCounted(false) }.also { wifiLock = it }
        if (on) held.acquire() else if (held.isHeld) held.release()
    }

    /** The speaker's own network has no internet, so Android would send this over mobile data. */
    @Suppress("DEPRECATION")
    private fun speakerPost(path: String, xml: String): Int {
        val cm = app.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val wifi = cm.allNetworks.firstOrNull {
            cm.getNetworkCapabilities(it)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
        } ?: throw IllegalStateException("Not on Wi-Fi")
        val c = wifi.openConnection(URL("http://192.0.2.1:8090$path")) as HttpURLConnection
        try {
            c.connectTimeout = 8000
            c.readTimeout = 40000
            c.requestMethod = "POST"
            c.doOutput = true
            c.setRequestProperty("Content-Type", "text/xml")
            c.outputStream.use { it.write(xml.toByteArray()) }
            return c.responseCode
        } finally {
            c.disconnect()
        }
    }

    private fun savePicture(bytes: ByteArray, name: String, mime: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, mime)
            put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/TouchingSounds")
        }
        val uri = app.contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values) ?: return false
        app.contentResolver.openOutputStream(uri)?.use { it.write(bytes) } ?: return false
        return true
    }

    companion object {
        private var wifiLock: WifiManager.WifiLock? = null
    }
}
