package com.example.pilinara

import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.view.WindowManager.LayoutParams
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private lateinit var methodChannel: MethodChannel

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "PiliNara")
        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "saveClip" -> {
                    val source = call.argument<String>("source")!!
                    val name = call.argument<String>("name")!!
                    val folder = call.argument<String>("folder")
                    Thread {
                        try {
                            val saved = ClipStorage.save(applicationContext, source, name, folder)
                            runOnUiThread { result.success(saved) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("save", e.message, null) }
                        }
                    }.start()
                }
                "deleteClip" -> {
                    val uri = call.argument<String>("uri")
                    Thread {
                        try {
                            val deleted = ClipStorage.delete(applicationContext, requireNotNull(uri))
                            runOnUiThread { result.success(deleted) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("delete", e.message, null) }
                        }
                    }.start()
                }
                "shareClip" -> {
                    try {
                        ClipStorage.share(this, call.argument<String>("uri")!!)
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("share", e.message, null)
                    }
                }
                "openClip" -> {
                    try {
                        ClipStorage.open(this, call.argument<String>("uri")!!)
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("open", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (AndroidHelper.isFoldable) {
            AndroidHelper.ToDart.onConfigurationChanged?.run()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes.layoutInDisplayCutoutMode =
                LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        AndroidHelper.ToDart.onUserLeaveHint?.run()
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration?
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        AndroidHelper.isPipMode = isInPictureInPictureMode
        methodChannel.invokeMethod("onPipChanged", isInPictureInPictureMode)
    }
}
