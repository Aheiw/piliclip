package com.example.pilinara

import android.app.Activity
import android.content.ClipData
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

object ClipStorage {
    fun save(context: Context, source: String, name: String, folder: String?): String {
        val input = File(source)
        require(input.isFile && input.length() > 0)
        require(listOfNotNull(name, folder).all { it.isNotBlank() && it != "." && it != ".." && it == File(it).name })
        val mime = when {
            name.endsWith(".mp3", ignoreCase = true) -> "audio/mpeg"
            name.endsWith(".m4a", ignoreCase = true) -> "audio/mp4"
            else -> "video/mp4"
        }
        val dir = "PiliClip" + (folder?.let { "/$it" } ?: "")
        val resolver = context.contentResolver
        if (Build.VERSION.SDK_INT >= 29) {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/$dir")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = checkNotNull(resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values))
            try {
                checkNotNull(resolver.openOutputStream(uri)).use { output ->
                    input.inputStream().use { it.copyTo(output) }
                }
                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                check(resolver.update(uri, values, null, null) == 1)
                return uri.toString()
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
        }
        @Suppress("DEPRECATION")
        val root = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), dir)
        check(root.isDirectory || root.mkdirs())
        var target = File(root, name)
        var index = 1
        while (!target.createNewFile()) {
            target = File(root, "${name.substringBeforeLast('.')} (${index++}).${input.extension}")
        }
        try {
            input.inputStream().use { src -> target.outputStream().use { src.copyTo(it) } }
        } catch (e: Exception) {
            target.delete()
            throw e
        }
        val scanned = CountDownLatch(1)
        var media: Uri? = null
        MediaScannerConnection.scanFile(context, arrayOf(target.path), arrayOf(mime)) { _, uri ->
            media = uri
            scanned.countDown()
        }
        scanned.await(10, TimeUnit.SECONDS)
        return media?.toString().orEmpty()
    }

    @Suppress("DEPRECATION")
    fun delete(context: Context, saved: String): Boolean {
        val uri = Uri.parse(saved)
        require(uri.scheme == "content" && uri.authority == MediaStore.AUTHORITY)
        require(uri.lastPathSegment?.toLongOrNull() != null)
        val resolver = context.contentResolver
        val modern = Build.VERSION.SDK_INT >= 29
        val column = if (modern) MediaStore.MediaColumns.RELATIVE_PATH else MediaStore.MediaColumns.DATA
        val downloads = Environment.DIRECTORY_DOWNLOADS
        val root = if (modern) "$downloads/PiliClip/" else
            "${Environment.getExternalStoragePublicDirectory(downloads)}/PiliClip/"
        checkNotNull(resolver.query(uri, arrayOf(column), null, null, null)).use {
            if (!it.moveToFirst()) return true
            require(it.getString(0).startsWith(root))
        }
        return resolver.delete(uri, null, null) == 1
    }

    private fun readableUri(activity: Activity, saved: String): Uri {
        val uri = Uri.parse(saved)
        require(uri.authority == MediaStore.AUTHORITY && uri.scheme == "content")
        checkNotNull(activity.contentResolver.openAssetFileDescriptor(uri, "r")).use { }
        return uri
    }

    fun open(activity: Activity, saved: String) {
        val uri = readableUri(activity, saved)
        activity.startActivity(Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, checkNotNull(activity.contentResolver.getType(uri)))
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        })
    }

    fun share(activity: Activity, saved: String) {
        val uri = readableUri(activity, saved)
        val send = Intent(Intent.ACTION_SEND).apply {
            type = checkNotNull(activity.contentResolver.getType(uri))
            putExtra(Intent.EXTRA_STREAM, uri)
            clipData = ClipData.newRawUri("PiliClip", uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        activity.startActivity(Intent.createChooser(send, null))
    }
}
