package com.yunconnect.app

import android.app.Activity
import android.app.DownloadManager
import android.content.ClipboardManager
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.view.DragEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val multicastChannelName = "yun_connect/multicast"
    private val filesChannelName = "yun_connect/files"

    private val reqPickFiles = 4011
    private val reqPickFolder = 4012

    private var multicastLock: WifiManager.MulticastLock? = null
    private var wifiLock: WifiManager.WifiLock? = null
    private var filesChannel: MethodChannel? = null
    private var pendingResult: MethodChannel.Result? = null
    private var pendingMode: Int = 0

    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, multicastChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "acquire" -> {
                        acquireMulticastLock()
                        result.success(null)
                    }
                    "release" -> {
                        releaseMulticastLock()
                        result.success(null)
                    }
                    "acquireWifiLock" -> {
                        acquireWifiLock()
                        result.success(null)
                    }
                    "releaseWifiLock" -> {
                        releaseWifiLock()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, filesChannelName)
        filesChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "pickFiles" -> startPickFiles(result)
                "pickFolder" -> startPickFolder(result)
                "readClipboard" -> readSystemClipboard(result)
                "openFolder" -> {
                    val opened = try {
                        val intent = Intent(DownloadManager.ACTION_VIEW_DOWNLOADS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        true
                    } catch (_: Exception) {
                        false
                    }
                    result.success(opened)
                }
                "saveToDownloads" -> {
                    val tempPath = call.argument<String>("tempPath")
                    val subDir = call.argument<String>("subDir") ?: ""
                    val fileName = call.argument<String>("fileName") ?: "file"
                    val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                    if (tempPath.isNullOrEmpty()) {
                        result.error("INVALID_ARGS", "Thiếu đường dẫn tempPath", null)
                        return@setMethodCallHandler
                    }
                    ioExecutor.execute {
                        try {
                            val savedLabel = saveToDownloads(tempPath, subDir, fileName, mimeType)
                            mainHandler.post { result.success(savedLabel) }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error("SAVE_FAILED", e.message ?: "Không lưu được file", null)
                            }
                        }
                    }
                }
                "clearStaging" -> {
                    ioExecutor.execute {
                        val staging = File(cacheDir, "yun_connect_staging")
                        if (staging.exists()) {
                            staging.deleteRecursively()
                        }
                        mainHandler.post { result.success(null) }
                    }
                }
                else -> result.notImplemented()
            }
        }

        setupDragAndDrop(channel)
        handleShareIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleShareIntent(intent)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            filesChannel?.invokeMethod("onWindowFocused", null)
        }
    }

    private fun handleShareIntent(intent: Intent?) {
        val action = intent?.action ?: return
        val channel = filesChannel ?: return
        if (action == Intent.ACTION_SEND) {
            @Suppress("DEPRECATION")
            val streamUri = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
            if (streamUri != null) {
                ioExecutor.execute {
                    try {
                        val staged = stageFileUris(listOf(streamUri))
                        mainHandler.post { channel.invokeMethod("onFilesDropped", staged) }
                    } catch (_: Exception) {}
                }
            } else {
                val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()
                if (!text.isNullOrEmpty()) {
                    mainHandler.post { channel.invokeMethod("onTextDropped", text) }
                }
            }
        } else if (action == Intent.ACTION_SEND_MULTIPLE) {
            @Suppress("DEPRECATION")
            val uris = intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM) ?: return
            if (uris.isNotEmpty()) {
                ioExecutor.execute {
                    try {
                        val staged = stageFileUris(uris)
                        mainHandler.post { channel.invokeMethod("onFilesDropped", staged) }
                    } catch (_: Exception) {}
                }
            }
        }
    }

    private fun setupDragAndDrop(channel: MethodChannel) {
        window?.decorView?.setOnDragListener { _, event ->
            when (event.action) {
                DragEvent.ACTION_DRAG_STARTED -> true
                DragEvent.ACTION_DRAG_ENTERED -> {
                    channel.invokeMethod("onDragEnter", null)
                    true
                }
                DragEvent.ACTION_DRAG_EXITED, DragEvent.ACTION_DRAG_ENDED -> {
                    channel.invokeMethod("onDragExit", null)
                    true
                }
                DragEvent.ACTION_DROP -> {
                    channel.invokeMethod("onDragExit", null)
                    val clip = event.clipData ?: return@setOnDragListener false
                    val uris = mutableListOf<Uri>()
                    val texts = mutableListOf<String>()
                    for (i in 0 until clip.itemCount) {
                        val item = clip.getItemAt(i) ?: continue
                        val uri = item.uri
                        if (uri != null) {
                            uris.add(uri)
                        } else {
                            val txt = item.coerceToText(this)?.toString()?.trim()
                            if (!txt.isNullOrEmpty()) {
                                texts.add(txt)
                            }
                        }
                    }
                    if (uris.isNotEmpty()) {
                        val perm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                            requestDragAndDropPermissions(event)
                        } else {
                            null
                        }
                        ioExecutor.execute {
                            try {
                                val staged = stageFileUris(uris)
                                mainHandler.post {
                                    channel.invokeMethod("onFilesDropped", staged)
                                }
                            } catch (_: Exception) {
                            } finally {
                                perm?.release()
                            }
                        }
                        return@setOnDragListener true
                    }
                    if (texts.isNotEmpty()) {
                        channel.invokeMethod("onTextDropped", texts.joinToString("\n"))
                        return@setOnDragListener true
                    }
                    false
                }
                else -> false
            }
        }
    }

    private fun readSystemClipboard(result: MethodChannel.Result) {
        val cm = getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
        val clip = cm?.primaryClip
        if (clip == null || clip.itemCount == 0) {
            result.success(mapOf("text" to "", "androidFiles" to emptyList<Map<String, Any>>()))
            return
        }
        val uris = mutableListOf<Uri>()
        val texts = mutableListOf<String>()
        for (i in 0 until clip.itemCount) {
            val item = clip.getItemAt(i) ?: continue
            val uri = item.uri
            val scheme = uri?.scheme?.lowercase()
            if (uri != null && (scheme == "content" || scheme == "file")) {
                uris.add(uri)
            }
            val rawText = item.text?.toString()?.trim()
            if (!rawText.isNullOrEmpty()) {
                texts.add(rawText)
            } else if (uri == null || (scheme != "content" && scheme != "file")) {
                val coerced = try {
                    item.coerceToText(this)?.toString()?.trim()
                } catch (_: Exception) {
                    null
                }
                if (!coerced.isNullOrEmpty()) {
                    texts.add(coerced)
                }
            }
        }
        val joinedText = texts.distinct().joinToString("\n")
        if (uris.isEmpty()) {
            result.success(mapOf("text" to joinedText, "androidFiles" to emptyList<Map<String, Any>>()))
            return
        }
        ioExecutor.execute {
            val staged = try {
                stageFileUris(uris)
            } catch (_: Exception) {
                emptyList<Map<String, Any>>()
            }
            mainHandler.post {
                result.success(mapOf("text" to joinedText, "androidFiles" to staged))
            }
        }
    }

    private fun startPickFiles(result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("BUSY", "Đang mở trình chọn file khác.", null)
            return
        }
        pendingResult = result
        pendingMode = reqPickFiles
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }
        @Suppress("DEPRECATION")
        startActivityForResult(intent, reqPickFiles)
    }

    private fun startPickFolder(result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("BUSY", "Đang mở trình chọn thư mục khác.", null)
            return
        }
        pendingResult = result
        pendingMode = reqPickFolder
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
        @Suppress("DEPRECATION")
        startActivityForResult(intent, reqPickFolder)
    }

    @Deprecated("Sử dụng callback Activity mặc định của FlutterActivity cho SAF")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != reqPickFiles && requestCode != reqPickFolder) return

        val callback = pendingResult ?: return
        pendingResult = null
        pendingMode = 0

        if (resultCode != Activity.RESULT_OK || data == null) {
            callback.success(emptyList<Map<String, Any>>())
            return
        }

        if (requestCode == reqPickFiles) {
            val uris = mutableListOf<Uri>()
            val clip = data.clipData
            if (clip != null) {
                for (i in 0 until clip.itemCount) {
                    clip.getItemAt(i)?.uri?.let { uris.add(it) }
                }
            } else {
                data.data?.let { uris.add(it) }
            }

            ioExecutor.execute {
                try {
                    val items = stageFileUris(uris)
                    mainHandler.post { callback.success(items) }
                } catch (e: Exception) {
                    mainHandler.post {
                        callback.error("PICK_FAILED", e.message ?: "Không đọc được file đã chọn", null)
                    }
                }
            }
        } else if (requestCode == reqPickFolder) {
            val treeUri = data.data
            if (treeUri == null) {
                callback.success(emptyList<Map<String, Any>>())
                return
            }
            ioExecutor.execute {
                try {
                    val items = stageFolderTree(treeUri)
                    mainHandler.post { callback.success(items) }
                } catch (e: Exception) {
                    mainHandler.post {
                        callback.error("PICK_FOLDER_FAILED", e.message ?: "Không đọc được thư mục", null)
                    }
                }
            }
        }
    }

    private fun stageFileUris(uris: List<Uri>): List<Map<String, Any>> {
        val batchDir = File(File(cacheDir, "yun_connect_staging"), UUID.randomUUID().toString())
        batchDir.mkdirs()
        val result = mutableListOf<Map<String, Any>>()

        for (uri in uris) {
            val displayName = queryDisplayName(uri) ?: "file_${UUID.randomUUID().toString().take(8)}"
            val safeName = sanitizeSegment(displayName)
            val mimeType = contentResolver.getType(uri) ?: "application/octet-stream"
            val destFile = uniqueLocalFile(batchDir, safeName)
            val size = copyUriToFile(uri, destFile)
            result.add(
                mapOf(
                    "path" to destFile.absolutePath,
                    "name" to safeName,
                    "relativePath" to safeName,
                    "size" to size,
                    "mimeType" to mimeType
                )
            )
        }
        return result
    }

    private fun stageFolderTree(treeUri: Uri): List<Map<String, Any>> {
        val batchDir = File(File(cacheDir, "yun_connect_staging"), UUID.randomUUID().toString())
        batchDir.mkdirs()

        val rootDocId = DocumentsContract.getTreeDocumentId(treeUri)
        val rootName = queryTreeRootName(treeUri, rootDocId) ?: "Folder"
        val safeRoot = sanitizeSegment(rootName)
        val collected = mutableListOf<Map<String, Any>>()

        walkDocumentTree(
            treeUri = treeUri,
            parentDocId = rootDocId,
            prefixPath = safeRoot,
            batchDir = batchDir,
            depth = 0,
            out = collected
        )
        return collected
    }

    private fun walkDocumentTree(
        treeUri: Uri,
        parentDocId: String,
        prefixPath: String,
        batchDir: File,
        depth: Int,
        out: MutableList<Map<String, Any>>
    ) {
        if (depth > 12 || out.size >= 2000) return

        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocId)
        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE
        )

        contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
            val idIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
            val nameIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
            val mimeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)

            while (cursor.moveToNext() && out.size < 2000) {
                val docId = if (idIdx >= 0) cursor.getString(idIdx) else continue
                val rawName = if (nameIdx >= 0) cursor.getString(nameIdx) else null
                val mime = if (mimeIdx >= 0) cursor.getString(mimeIdx) else null
                val safeName = sanitizeSegment(rawName ?: "item")

                if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                    walkDocumentTree(
                        treeUri = treeUri,
                        parentDocId = docId,
                        prefixPath = "$prefixPath/$safeName",
                        batchDir = batchDir,
                        depth = depth + 1,
                        out = out
                    )
                } else {
                    val docUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)
                    val destFile = uniqueLocalFile(batchDir, "${UUID.randomUUID().toString().take(8)}_$safeName")
                    val size = copyUriToFile(docUri, destFile)
                    val relativePath = "$prefixPath/$safeName"
                    out.add(
                        mapOf(
                            "path" to destFile.absolutePath,
                            "name" to safeName,
                            "relativePath" to relativePath,
                            "size" to size,
                            "mimeType" to (mime ?: "application/octet-stream")
                        )
                    )
                }
            }
        }
    }

    private fun queryTreeRootName(treeUri: Uri, rootDocId: String): String? {
        val docUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, rootDocId)
        contentResolver.query(
            docUri,
            arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME),
            null,
            null,
            null
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                return cursor.getString(0)
            }
        }
        return null
    }

    private fun queryDisplayName(uri: Uri): String? {
        contentResolver.query(
            uri,
            arrayOf(OpenableColumns.DISPLAY_NAME),
            null,
            null,
            null
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                return cursor.getString(0)
            }
        }
        return null
    }

    private fun copyUriToFile(uri: Uri, destFile: File): Long {
        var total = 0L
        contentResolver.openInputStream(uri)?.use { input ->
            FileOutputStream(destFile).use { output ->
                val buffer = ByteArray(512 * 1024)
                while (true) {
                    val read = input.read(buffer)
                    if (read <= 0) break
                    output.write(buffer, 0, read)
                    total += read
                }
            }
        } ?: throw IllegalStateException("Không mở được luồng đọc cho URI đã chọn.")
        return total
    }

    private fun saveToDownloads(
        tempPath: String,
        subDir: String,
        fileName: String,
        mimeType: String
    ): String {
        val srcFile = File(tempPath)
        if (!srcFile.exists()) {
            throw IllegalStateException("File tạm không tồn tại.")
        }

        val cleanSub = subDir
            .replace('\\', '/')
            .split('/')
            .map { sanitizeSegment(it) }
            .filter { it.isNotEmpty() && it != "." && it != ".." }
            .joinToString("/")
        val cleanName = sanitizeSegment(fileName)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val relativeFolder = if (cleanSub.isEmpty()) {
                "${Environment.DIRECTORY_DOWNLOADS}/YunConnect"
            } else {
                "${Environment.DIRECTORY_DOWNLOADS}/YunConnect/$cleanSub"
            }

            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, cleanName)
                put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                put(MediaStore.MediaColumns.RELATIVE_PATH, relativeFolder)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }

            val resolver = contentResolver
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Không tạo được mục MediaStore Downloads.")

            try {
                resolver.openOutputStream(uri)?.use { output ->
                    FileInputStream(srcFile).use { input ->
                        val buffer = ByteArray(512 * 1024)
                        while (true) {
                            val read = input.read(buffer)
                            if (read <= 0) break
                            output.write(buffer, 0, read)
                        }
                    }
                } ?: throw IllegalStateException("Không mở được luồng ghi MediaStore.")

                val doneValues = ContentValues().apply {
                    put(MediaStore.MediaColumns.IS_PENDING, 0)
                }
                resolver.update(uri, doneValues, null, null)
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            } finally {
                srcFile.delete()
            }

            return "$relativeFolder/$cleanName"
        }

        // Fallback cho Android 9 (API <= 28)
        val baseDir = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: filesDir
        val targetDir = if (cleanSub.isEmpty()) {
            File(baseDir, "YunConnect")
        } else {
            File(File(baseDir, "YunConnect"), cleanSub)
        }
        targetDir.mkdirs()
        val destFile = uniqueLocalFile(targetDir, cleanName)
        FileInputStream(srcFile).use { input ->
            FileOutputStream(destFile).use { output ->
                val buffer = ByteArray(512 * 1024)
                while (true) {
                    val read = input.read(buffer)
                    if (read <= 0) break
                    output.write(buffer, 0, read)
                }
            }
        }
        srcFile.delete()
        return destFile.absolutePath
    }

    private fun sanitizeSegment(raw: String): String {
        val cleaned = raw.trim()
            .replace(Regex("[\\x00-\\x1F\\x7F<>:\"/\\\\|?*]"), "_")
            .trim('.')
            .trim()
        return if (cleaned.isEmpty() || cleaned == "." || cleaned == "..") "file" else cleaned.take(120)
    }

    private fun uniqueLocalFile(dir: File, fileName: String): File {
        val dot = fileName.lastIndexOf('.')
        val hasExt = dot > 0 && dot < fileName.length - 1
        val stem = if (hasExt) fileName.substring(0, dot) else fileName
        val ext = if (hasExt) fileName.substring(dot) else ""
        var candidate = File(dir, fileName)
        var idx = 1
        while (candidate.exists()) {
            candidate = File(dir, "$stem ($idx)$ext")
            idx++
        }
        return candidate
    }

    // Android mặc định lọc bỏ gói UDP multicast để tiết kiệm pin; cần giữ MulticastLock khi discovery chạy.
    private fun acquireMulticastLock() {
        if (multicastLock == null) {
            val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
            multicastLock = wifiManager?.createMulticastLock("yun_connect")?.apply {
                setReferenceCounted(false)
            }
        }
        if (multicastLock?.isHeld == false) {
            multicastLock?.acquire()
        }
    }

    private fun releaseMulticastLock() {
        if (multicastLock?.isHeld == true) {
            multicastLock?.release()
        }
    }

    private fun acquireWifiLock() {
        if (wifiLock == null) {
            val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                WifiManager.WIFI_MODE_FULL_LOW_LATENCY
            } else {
                @Suppress("DEPRECATION")
                WifiManager.WIFI_MODE_FULL_HIGH_PERF
            }
            wifiLock = wifiManager?.createWifiLock(mode, "yun_connect_transfer")?.apply {
                setReferenceCounted(false)
            }
        }
        if (wifiLock?.isHeld == false) {
            wifiLock?.acquire()
        }
    }

    private fun releaseWifiLock() {
        if (wifiLock?.isHeld == true) {
            wifiLock?.release()
        }
    }

    override fun onDestroy() {
        releaseWifiLock()
        releaseMulticastLock()
        ioExecutor.shutdownNow()
        super.onDestroy()
    }
}
