package dev.ahmed.laqtati

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLException
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * yt-dlp + FFmpeg on-device via youtubedl-android 0.18.1 (GPL-3.0),
 * wired directly instead of through the pub.dev `extractor` wrapper
 * (audited 2026-12-27: old Groovy build against our AGP 9.3.1
 * toolchain, broken output-path result, bundled aria2c, no speed).
 *
 * Pause = destroyProcessById; the partial `.part` file stays and the
 * next run resumes it with yt-dlp `--continue` (added Dart-side).
 */
class EngineBridge(context: Context, messenger: BinaryMessenger) {
    private val appContext = context.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val executor = Executors.newCachedThreadPool()

    @Volatile
    private var initialized = false
    private var progressSink: EventChannel.EventSink? = null

    init {
        MethodChannel(messenger, ENGINE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "init" -> run(result) { ensureInit(); null }
                "probe" -> {
                    val args = call.argument<List<String>>("args").orEmpty()
                    run(result) {
                        ensureInit()
                        val request = YoutubeDLRequest(emptyList())
                        request.addCommands(args)
                        YoutubeDL.getInstance().execute(request).out
                    }
                }
                "download" -> {
                    val jobId = call.argument<String>("jobId").orEmpty()
                    val args = call.argument<List<String>>("args").orEmpty()
                    val workDir = call.argument<String>("workDir").orEmpty()
                    val prefix = call.argument<String>("filePrefix").orEmpty()
                    run(result) {
                        ensureInit()
                        val request = YoutubeDLRequest(emptyList())
                        request.addCommands(args)
                        YoutubeDL.getInstance().execute(request, jobId) { progress, eta, line ->
                            main.post {
                                progressSink?.success(
                                    mapOf(
                                        "jobId" to jobId,
                                        "percent" to progress.toDouble(),
                                        "eta" to eta,
                                        "line" to line,
                                    )
                                )
                            }
                        }
                        // yt-dlp decides the final extension (merge /
                        // audio extraction), so find the finished file
                        // by job prefix, ignoring partials.
                        val finished = File(workDir).listFiles()
                            ?.filter {
                                it.isFile && it.name.startsWith("$prefix.") &&
                                    !it.name.endsWith(".part") &&
                                    !it.name.endsWith(".ytdl")
                            }
                            ?.maxByOrNull { it.length() }
                        finished?.absolutePath
                            ?: throw YoutubeDLException("output file missing")
                    }
                }
                "cancel" -> {
                    val jobId = call.argument<String>("jobId").orEmpty()
                    result.success(YoutubeDL.getInstance().destroyProcessById(jobId))
                }
                "engineVersion" -> run(result) {
                    ensureInit()
                    YoutubeDL.getInstance().versionName(appContext)
                }
                "updateEngine" -> run(result) {
                    ensureInit()
                    YoutubeDL.getInstance()
                        .updateYoutubeDL(appContext, YoutubeDL.UpdateChannel.STABLE)
                    YoutubeDL.getInstance().versionName(appContext)
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, PROGRESS_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    progressSink = events
                }

                override fun onCancel(arguments: Any?) {
                    progressSink = null
                }
            }
        )
    }

    @Synchronized
    private fun ensureInit() {
        if (initialized) return
        // First init unpacks the bundled Python + FFmpeg runtimes.
        YoutubeDL.getInstance().init(appContext)
        FFmpeg.getInstance().init(appContext)
        initialized = true
    }

    private fun run(result: MethodChannel.Result, block: () -> Any?) {
        executor.execute {
            try {
                val value = block()
                main.post { result.success(value) }
            } catch (e: YoutubeDL.CanceledException) {
                main.post { result.error("cancelled", "cancelled", null) }
            } catch (e: Exception) {
                // Raw extractor text goes to Dart only for mapping to a
                // named error state; it is never shown to the user.
                main.post { result.error("engine", e.message ?: "engine error", null) }
            }
        }
    }

    companion object {
        private const val ENGINE_CHANNEL = "dev.ahmed.laqtati/engine"
        private const val PROGRESS_CHANNEL = "dev.ahmed.laqtati/engine-progress"
    }
}
