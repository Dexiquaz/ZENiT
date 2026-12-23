package com.zenit.app

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.ActivityInfo
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
	companion object {
		private const val ORIENTATION_CHANNEL = "zenit/orientation"
		private const val SETTINGS_CHANNEL = "zenit/settings"
		private const val METHOD_SET_AMBIENT_ROTATION_OVERRIDE = "setAmbientRotationOverride"
		private const val METHOD_CLEAR_AMBIENT_ROTATION_OVERRIDE = "clearAmbientRotationOverride"
		private const val METHOD_OPEN_NOTIFICATION_SETTINGS = "openNotificationSettings"
		private const val METHOD_OPEN_SUBSCRIPTION_MANAGEMENT = "openSubscriptionManagement"
	}

	override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
		super.configureFlutterEngine(flutterEngine)

		MethodChannel(
			flutterEngine.dartExecutor.binaryMessenger,
			ORIENTATION_CHANNEL,
		).setMethodCallHandler { call, result ->
			when (call.method) {
				METHOD_SET_AMBIENT_ROTATION_OVERRIDE -> {
					requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_FULL_SENSOR
					result.success(null)
				}
				METHOD_CLEAR_AMBIENT_ROTATION_OVERRIDE -> {
					requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
					result.success(null)
				}
				else -> result.notImplemented()
			}
		}

		MethodChannel(
			flutterEngine.dartExecutor.binaryMessenger,
			SETTINGS_CHANNEL,
		).setMethodCallHandler { call, result ->
			when (call.method) {
				METHOD_OPEN_NOTIFICATION_SETTINGS -> {
					val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
						Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
							putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
						}
					} else {
						Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
							data = Uri.fromParts("package", packageName, null)
						}
					}
					startActivity(intent)
					result.success(true)
				}
				METHOD_OPEN_SUBSCRIPTION_MANAGEMENT -> {
					val productId = call.argument<String>("productId") ?: "zenit_pro_monthly"
					val uri = Uri.parse(
						"https://play.google.com/store/account/subscriptions?sku=${Uri.encode(productId)}&package=$packageName",
					)
					val intent = Intent(Intent.ACTION_VIEW, uri)
					try {
						startActivity(intent)
						result.success(true)
					} catch (_: ActivityNotFoundException) {
						result.success(false)
					}
				}
				else -> result.notImplemented()
			}
		}
	}
}
