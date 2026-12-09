package com.rancakin.rancakin_mobile

import android.content.Context
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val TORCH_CHANNEL = "com.rancakin.wisgo/torch"
    }

    private var torchCameraId: String? = null
    private var isTorchOn: Boolean = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, TORCH_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAvailable" -> {
                        result.success(resolveTorchCameraId() != null)
                    }
                    "setTorch" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val ok = setTorchInternal(enabled)
                        result.success(ok)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun resolveTorchCameraId(): String? {
        if (torchCameraId != null) return torchCameraId
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
        return try {
            val manager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
            var fallbackId: String? = null
            for (id in manager.cameraIdList) {
                val chars = manager.getCameraCharacteristics(id)
                val hasFlash = chars.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
                if (!hasFlash) continue
                val facing = chars.get(CameraCharacteristics.LENS_FACING)
                if (facing == CameraCharacteristics.LENS_FACING_BACK) {
                    torchCameraId = id
                    return id
                }
                if (fallbackId == null) {
                    fallbackId = id
                }
            }
            torchCameraId = fallbackId
            fallbackId
        } catch (_: Exception) {
            null
        }
    }

    private fun setTorchInternal(enabled: Boolean): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        val camId = resolveTorchCameraId() ?: return false
        return try {
            val manager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
            manager.setTorchMode(camId, enabled)
            isTorchOn = enabled
            true
        } catch (_: Exception) {
            false
        }
    }

    override fun onDestroy() {
        if (isTorchOn) {
            setTorchInternal(false)
        }
        super.onDestroy()
    }
}
