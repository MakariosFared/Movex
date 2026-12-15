package dev.movex.movex

import android.app.PendingIntent
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors
import java.util.zip.ZipInputStream

class AppManagerPlugin(private val context: Context) : MethodChannel.MethodCallHandler {

    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "listInstalledApps" -> {
                val includeSystem = call.argument<Boolean>("includeSystem") ?: false
                executor.execute {
                    try {
                        val apps = queryInstalledApps(includeSystem)
                        mainHandler.post { result.success(apps) }
                    } catch (e: Exception) {
                        mainHandler.post { result.error("APP_LIST_ERR", e.message, null) }
                    }
                }
            }
            "getAppIcon" -> {
                val pkg = call.argument<String>("packageName")
                if (pkg.isNullOrBlank()) {
                    result.error("ARG_ERR", "packageName is required", null)
                    return
                }
                executor.execute {
                    try {
                        val bytes = loadIconPng(pkg)
                        mainHandler.post { result.success(bytes) }
                    } catch (e: Exception) {
                        mainHandler.post { result.success(null) }
                    }
                }
            }
            "installApk" -> {
                val filePath = call.argument<String>("filePath")
                if (filePath.isNullOrBlank()) {
                    result.error("ARG_ERR", "filePath is required", null)
                    return
                }
                executor.execute {
                    try {
                        val ok = installPackageFile(File(filePath))
                        mainHandler.post { result.success(ok) }
                    } catch (e: Exception) {
                        mainHandler.post { result.error("INSTALL_ERR", e.message, null) }
                    }
                }
            }
            "exportToPublicStorage" -> {
                val sourcePath = call.argument<String>("sourcePath")
                val fileName = call.argument<String>("fileName")
                val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                val category = call.argument<String>("category") ?: "other"
                if (sourcePath.isNullOrBlank() || fileName.isNullOrBlank()) {
                    result.success(false)
                    return
                }
                executor.execute {
                    val ok = try {
                        saveToPublicMediaStore(File(sourcePath), fileName, mimeType, category)
                    } catch (_: Exception) {
                        false
                    }
                    mainHandler.post { result.success(ok) }
                }
            }
            else -> result.notImplemented()
        }
    }

    @Suppress("DEPRECATION")
    private fun queryInstalledApps(includeSystem: Boolean): List<Map<String, Any>> {
        val pm = context.packageManager
        val appInfos = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getInstalledApplications(PackageManager.ApplicationInfoFlags.of(0))
        } else {
            pm.getInstalledApplications(0)
        }

        val list = mutableListOf<Map<String, Any>>()
        for (info in appInfos) {
            val isSystem = (info.flags and ApplicationInfo.FLAG_SYSTEM) != 0
            if (!includeSystem && isSystem) continue
            val basePath = info.publicSourceDir ?: info.sourceDir ?: continue
            val splits = info.splitPublicSourceDirs?.toList()
                ?: info.splitSourceDirs?.toList()
                ?: emptyList()

            var totalSize = File(basePath).let { if (it.exists()) it.length() else 0L }
            for (sp in splits) {
                val f = File(sp)
                if (f.exists()) totalSize += f.length()
            }

            val pkgInfo = try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    pm.getPackageInfo(info.packageName, PackageManager.PackageInfoFlags.of(0))
                } else {
                    pm.getPackageInfo(info.packageName, 0)
                }
            } catch (_: Exception) {
                null
            }

            val versionCode = if (pkgInfo != null) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    pkgInfo.longVersionCode
                } else {
                    pkgInfo.versionCode.toLong()
                }
            } else {
                0L
            }

            list.add(
                mapOf(
                    "packageName" to info.packageName,
                    "appName" to pm.getApplicationLabel(info).toString(),
                    "versionName" to (pkgInfo?.versionName ?: "1.0"),
                    "versionCode" to versionCode,
                    "isSystemApp" to isSystem,
                    "baseApkPath" to basePath,
                    "splitApkPaths" to splits,
                    "totalSizeBytes" to totalSize
                )
            )
        }
        return list
    }

    private fun loadIconPng(packageName: String): ByteArray? {
        val drawable = context.packageManager.getApplicationIcon(packageName)
        val bitmap = drawableToBitmap(drawable)
        val stream = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 90, stream)
        return stream.toByteArray()
    }

    private fun drawableToBitmap(drawable: Drawable): Bitmap {
        if (drawable is BitmapDrawable && drawable.bitmap != null) {
            return drawable.bitmap
        }
        val width = drawable.intrinsicWidth.coerceAtLeast(96)
        val height = drawable.intrinsicHeight.coerceAtLeast(96)
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        drawable.setBounds(0, 0, canvas.width, canvas.height)
        drawable.draw(canvas)
        return bitmap
    }

    private fun installPackageFile(file: File): Boolean {
        if (!file.exists()) return false

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !context.packageManager.canRequestPackageInstalls()
        ) {
            val permIntent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}")
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(permIntent)
            return false
        }

        if (file.name.lowercase().endsWith(".apks")) {
            return installSplitArchive(file)
        }

        val uri = FileProvider.getUriForFile(
            context,
            "${context.packageName}.fileprovider",
            file
        )
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
        return true
    }

    private fun installSplitArchive(archiveFile: File): Boolean {
        val installer = context.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        val sessionId = installer.createSession(params)
        val session = installer.openSession(sessionId)

        var committed = false
        try {
            var apkCount = 0
            ZipInputStream(archiveFile.inputStream().buffered()).use { zis ->
                var entry = zis.nextEntry
                while (entry != null) {
                    if (!entry.isDirectory && entry.name.lowercase().endsWith(".apk")) {
                        val safeName = File(entry.name).name
                        session.openWrite(safeName, 0, -1).use { out ->
                            zis.copyTo(out)
                            session.fsync(out)
                        }
                        apkCount++
                    }
                    zis.closeEntry()
                    entry = zis.nextEntry
                }
            }

            if (apkCount == 0) {
                return false
            }

            val callbackIntent = Intent(context, MainActivity::class.java).apply {
                action = "dev.movex.movex.INSTALL_COMPLETE"
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val pendingIntent = PendingIntent.getActivity(context, sessionId, callbackIntent, flags)
            session.commit(pendingIntent.intentSender)
            committed = true
            return true
        } finally {
            if (!committed) {
                try {
                    session.abandon()
                } catch (_: Exception) {}
            }
            session.close()
        }
    }

    private fun saveToPublicMediaStore(
        sourceFile: File,
        fileName: String,
        mimeType: String,
        category: String
    ): Boolean {
        if (!sourceFile.exists()) return false

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = context.contentResolver
            val (collection, relPath) = when (category) {
                "pictures" -> Pair(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    "${Environment.DIRECTORY_PICTURES}/Movex"
                )
                "videos" -> Pair(
                    MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
                    "${Environment.DIRECTORY_MOVIES}/Movex"
                )
                "audio" -> Pair(
                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                    "${Environment.DIRECTORY_MUSIC}/Movex"
                )
                else -> Pair(
                    MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                    "${Environment.DIRECTORY_DOWNLOADS}/Movex"
                )
            }

            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
                put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                put(MediaStore.MediaColumns.RELATIVE_PATH, relPath)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }

            val uri = resolver.insert(collection, values) ?: return false
            try {
                val stream = resolver.openOutputStream(uri)
                if (stream == null) {
                    resolver.delete(uri, null, null)
                    return false
                }
                stream.use { out ->
                    sourceFile.inputStream().use { input ->
                        input.copyTo(out, 256 * 1024)
                    }
                }
                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                return true
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
        } else {
            @Suppress("DEPRECATION")
            val targetDir = when (category) {
                "pictures" -> File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES),
                    "Movex"
                )
                "videos" -> File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES),
                    "Movex"
                )
                "audio" -> File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC),
                    "Movex"
                )
                else -> File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                    "Movex"
                )
            }
            if (!targetDir.exists()) targetDir.mkdirs()
            val target = File(targetDir, fileName)
            if (sourceFile.canonicalPath != target.canonicalPath) {
                sourceFile.copyTo(target, overwrite = true)
            }
            MediaScannerConnection.scanFile(
                context,
                arrayOf(target.absolutePath),
                arrayOf(mimeType),
                null
            )
            return true
        }
    }
}
