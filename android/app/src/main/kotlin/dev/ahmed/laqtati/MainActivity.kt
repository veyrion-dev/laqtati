package dev.ahmed.laqtati

import android.Manifest
import android.app.DownloadManager
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.provider.MediaStore
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import androidx.documentfile.provider.DocumentFile
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Platform bridges: network kind, publishing finished files visibly
 * (MediaStore Downloads/Laqtati on API 29+, or a user-picked SAF
 * folder), sharing, deletion, folder picker, foreground-service
 * control, and share-intent intake. Browser cookies never leave the
 * WebView; nothing here reads them.
 */
class MainActivity : FlutterActivity() {
    private val executor = Executors.newCachedThreadPool()
    private var shareSink: EventChannel.EventSink? = null
    private var pendingFolder: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        EngineBridge(applicationContext, messenger)
        EventChannel(messenger, SHARE_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    shareSink = events
                }

                override fun onCancel(arguments: Any?) {
                    shareSink = null
                }
            }
        )
        MethodChannel(messenger, PLATFORM_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "networkKind" -> result.success(networkKind())
                "publishFile" -> executor.execute {
                    val published = publishFile(
                        path = call.argument<String>("path").orEmpty(),
                        fileName = call.argument<String>("fileName").orEmpty(),
                        mimeType = call.argument<String>("mimeType") ?: "video/mp4",
                        customFolder = call.argument<Boolean>("customFolder") == true,
                        customFolderUri = call.argument<String>("customFolderUri"),
                    )
                    runOnUiThread { result.success(published) }
                }
                "pickFolder" -> {
                    pendingFolder = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                        addFlags(
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                        )
                    }
                    @Suppress("DEPRECATION")
                    startActivityForResult(intent, REQ_FOLDER)
                }
                "share" -> result.success(
                    share(
                        contentUri = call.argument<String>("contentUri"),
                        path = call.argument<String>("path"),
                        mimeType = call.argument<String>("mimeType") ?: "*/*",
                        title = call.argument<String>("title").orEmpty(),
                    )
                )
                "deleteUri" -> executor.execute {
                    val uri = call.argument<String>("contentUri").orEmpty()
                    val deleted = try {
                        contentResolver.delete(Uri.parse(uri), null, null) > 0
                    } catch (_: Exception) {
                        false
                    }
                    runOnUiThread { result.success(deleted) }
                }
                "openDownloads" -> result.success(
                    try {
                        startActivity(Intent(DownloadManager.ACTION_VIEW_DOWNLOADS))
                        true
                    } catch (_: Exception) {
                        false
                    }
                )
                "initialSharedText" -> result.success(sharedTextOf(intent))
                "foregroundDownloads" -> {
                    DownloadForegroundService.update(
                        applicationContext,
                        count = call.argument<Int>("count") ?: 0,
                        title = call.argument<String>("title").orEmpty(),
                        percent = call.argument<Int>("percent") ?: 0,
                    )
                    result.success(null)
                }
                "freeSpaceBytes" -> {
                    val path = call.argument<String>("path").orEmpty()
                    result.success(
                        try {
                            StatFs(path).availableBytes
                        } catch (_: Exception) {
                            null
                        }
                    )
                }
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= 33 &&
                        ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.POST_NOTIFICATIONS
                        ) != PackageManager.PERMISSION_GRANTED
                    ) {
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                            REQ_NOTIFICATIONS
                        )
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        sharedTextOf(intent)?.let { shareSink?.success(it) }
    }

    private fun sharedTextOf(intent: Intent?): String? {
        if (intent == null) return null
        return when (intent.action) {
            Intent.ACTION_SEND -> intent.getStringExtra(Intent.EXTRA_TEXT)
            Intent.ACTION_VIEW -> intent.dataString
            else -> null
        }
    }

    private fun networkKind(): String {
        val manager = getSystemService(ConnectivityManager::class.java)
            ?: return "other"
        val network = manager.activeNetwork ?: return "none"
        val caps = manager.getNetworkCapabilities(network) ?: return "none"
        return when {
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "mobile"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "other"
            else -> "other"
        }
    }

    /**
     * Copies the finished private file to its visible home. Returns
     * null when publishing is impossible (pre-API-29 without a chosen
     * folder, revoked SAF grant, …) — Dart then keeps the private
     * file and labels its location honestly.
     */
    private fun publishFile(
        path: String,
        fileName: String,
        mimeType: String,
        customFolder: Boolean,
        customFolderUri: String?,
    ): Map<String, String>? {
        val source = File(path)
        if (!source.exists()) return null
        return try {
            if (customFolder && customFolderUri != null) {
                val tree = DocumentFile.fromTreeUri(this, Uri.parse(customFolderUri))
                    ?: return null
                val created = tree.createFile(mimeType, fileName) ?: return null
                contentResolver.openOutputStream(created.uri)?.use { out ->
                    source.inputStream().use { it.copyTo(out) }
                } ?: return null
                mapOf(
                    "contentUri" to created.uri.toString(),
                    "locationLabel" to (tree.name ?: "Folder"),
                )
            } else if (Build.VERSION.SDK_INT >= 29) {
                val collection = when {
                    mimeType.startsWith("video/") ->
                        MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                    mimeType.startsWith("audio/") ->
                        MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                    else ->
                        MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                }
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
                    put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                    put(
                        MediaStore.MediaColumns.RELATIVE_PATH,
                        Environment.DIRECTORY_DOWNLOADS + "/Laqtati"
                    )
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }
                val uri = contentResolver.insert(collection, values) ?: return null
                contentResolver.openOutputStream(uri)?.use { out ->
                    source.inputStream().use { it.copyTo(out) }
                } ?: return null
                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                contentResolver.update(uri, values, null, null)
                mapOf(
                    "contentUri" to uri.toString(),
                    "locationLabel" to "Downloads/Laqtati",
                )
            } else {
                null
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun share(
        contentUri: String?,
        path: String?,
        mimeType: String,
        title: String,
    ): Boolean {
        return try {
            val uri = when {
                contentUri != null -> Uri.parse(contentUri)
                path != null -> FileProvider.getUriForFile(
                    this,
                    "$packageName.fileprovider",
                    File(path)
                )
                else -> return false
            }
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = mimeType
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_TITLE, title)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(Intent.createChooser(intent, title))
            true
        } catch (_: Exception) {
            false
        }
    }

    @Deprecated("Folder picker result")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_FOLDER) return
        val result = pendingFolder ?: return
        pendingFolder = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            )
        } catch (_: Exception) {
            // Non-persistable grant: publishing will fail honestly later.
        }
        val name = DocumentFile.fromTreeUri(this, uri)?.name ?: "Folder"
        result.success(mapOf("uri" to uri.toString(), "name" to name))
    }

    companion object {
        private const val PLATFORM_CHANNEL = "dev.ahmed.laqtati/platform"
        private const val SHARE_CHANNEL = "dev.ahmed.laqtati/share"
        private const val REQ_FOLDER = 4201
        private const val REQ_NOTIFICATIONS = 4202
    }
}
