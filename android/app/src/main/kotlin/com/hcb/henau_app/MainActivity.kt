package com.hcb.henau_app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.hcb.henau_app.widget.ClassReminderReceiver
import com.hcb.henau_app.widget.ClassReminderScheduler
import com.hcb.henau_app.widget.ExamReminderScheduler
import com.hcb.henau_app.widget.TimetableWidgets

class MainActivity : FlutterActivity() {
    private val nativeChannel = "henau/native"
    private val secureStore by lazy { SecureStore(this) }
    private var pendingNotificationResult: MethodChannel.Result? = null
    private val notificationRequestCode = 7301

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ClassReminderReceiver.ensureChannel(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, nativeChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "abi" -> result.success(Build.SUPPORTED_ABIS.firstOrNull() ?: "")
                    "refreshWidgets" -> {
                        TimetableWidgets.updateAll(this)
                        result.success(null)
                    }
                    "openUrl" -> {
                        val url = call.argument<String>("url") ?: ""
                        result.success(openUrl(url))
                    }
                    "scheduleReminders" -> {
                        ClassReminderScheduler.schedule(this)
                        result.success(null)
                    }
                    "scheduleExamReminders" -> {
                        ExamReminderScheduler.schedule(this, call.argument<String>("json") ?: "[]")
                        result.success(null)
                    }
                    "notificationPermissionGranted" -> result.success(hasNotificationPermission())
                    "requestNotificationPermission" -> {
                        if (hasNotificationPermission()) {
                            result.success(true)
                        } else if (Build.VERSION.SDK_INT >= 33) {
                            pendingNotificationResult = result
                            requestPermissions(
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                notificationRequestCode,
                            )
                        } else {
                            result.success(true)
                        }
                    }
                    "secureWrite" -> {
                        val key = call.argument<String>("key") ?: ""
                        val value = call.argument<String>("value") ?: ""
                        if (key.isEmpty()) {
                            result.error("BAD_ARGUMENT", "key is empty", null)
                        } else {
                            result.success(secureStore.write(key, value))
                        }
                    }
                    "secureRead" -> {
                        val key = call.argument<String>("key") ?: ""
                        result.success(if (key.isEmpty()) null else secureStore.read(key))
                    }
                    "secureDelete" -> {
                        val key = call.argument<String>("key") ?: ""
                        if (key.isNotEmpty()) secureStore.delete(key)
                        result.success(null)
                    }
                    "secureStatus" -> result.success(secureStore.status())
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasNotificationPermission(): Boolean =
        Build.VERSION.SDK_INT < 33 ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == notificationRequestCode) {
            pendingNotificationResult?.success(
                grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            )
            pendingNotificationResult = null
        }
    }

    /** 打开微信/支付宝等外部支付页，兼容 Android 的 intent:// 链接。 */
    private fun openUrl(url: String): Boolean {
        if (url.isBlank()) return false
        return try {
            val intent = if (url.startsWith("intent://")) {
                Intent.parseUri(url, Intent.URI_INTENT_SCHEME)
            } else {
                Intent(Intent.ACTION_VIEW, Uri.parse(url))
            }
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }
}
