import os, zlib, struct, math

root_gp = "android/build.gradle.kts"
rgs = open(root_gp, "r", encoding="utf-8").read()
if "compileSdkVersion(36)" not in rgs:
    sub_block = """subprojects {
    if (project.name != "app") {
        afterEvaluate {
            if (project.hasProperty("android")) {
                extensions.configure<com.android.build.gradle.BaseExtension>("android") {
                    compileSdkVersion(36)
                }
            }
        }
    }
}
"""
    rgs = sub_block + rgs
    open(root_gp, "w", encoding="utf-8").write(rgs)

gp = "android/app/build.gradle.kts"
gs = open(gp, "r", encoding="utf-8").read()
gs = gs.replace("versionCode = flutter.versionCode", "versionCode = 65")
gs = gs.replace("versionName = flutter.versionName", 'versionName = "3.7.0"')
if "isCoreLibraryDesugaringEnabled" not in gs:
    gs = gs.replace(
        "compileOptions {",
        "lint { checkReleaseBuilds = false; abortOnError = false }\n    compileOptions {\n        isCoreLibraryDesugaringEnabled = true",
        1,
    )
    gs += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n    implementation("androidx.work:work-runtime-ktx:2.9.1")\n}\n'
if "proguardFiles" not in gs:
    gs = gs.replace(
        'signingConfig = signingConfigs.getByName("release")',
        'signingConfig = signingConfigs.getByName("release")\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
    )
open(gp, "w", encoding="utf-8").write(gs)

p = "android/app/src/main/AndroidManifest.xml"
s = open(p, "r", encoding="utf-8").read()
if "xmlns:tools" not in s:
    s = s.replace("<manifest ", '<manifest xmlns:tools="http://android.com" ', 1)

perms = "\n    ".join([
    '<uses-permission android:name="android.permission.INTERNET"/>',
    '<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>',
    '<uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>',
    '<uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE"/>',
    '<uses-permission android:name="android.permission.WAKE_LOCK"/>',
    '<uses-feature android:name="android.hardware.camera" android:required="false"/>',
    '<uses-feature android:name="android.hardware.camera.autofocus" android:required="false"/>',
    '<uses-feature android:name="android.hardware.microphone" android:required="false"/>',
    '<uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT"/>',
    '<uses-permission android:name="android.permission.TURN_SCREEN_ON"/>',
    '<uses-permission android:name="android.permission.DISABLE_KEYGUARD"/>',
    '<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>',
    '<uses-permission android:name="android.permission.READ_MEDIA_IMAGES"/>',
    '<uses-permission android:name="android.permission.READ_MEDIA_VIDEO"/>',
    '<uses-permission android:name="android.permission.READ_MEDIA_VISUAL_USER_SELECTED"/>',
    '<uses-permission android:name="android.permission.CAMERA"/>',
    '<uses-permission android:name="android.permission.RECORD_AUDIO"/>',
    '<uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS"/>',
    '<uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>',
    '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>',
    '<uses-permission android:name="android.permission.VIBRATE"/>',
    '<uses-permission android:name="android.permission.WRITE_SETTINGS" tools:node="remove"/>',
    '<uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" tools:node="remove"/>',
])
s = s.replace(
    "<application",
    perms + '\n    <application android:allowBackup="false" android:fullBackupContent="false" android:usesCleartextTraffic="true"',
    1,
)
s = s.replace("<activity ", '<activity android:showWhenLocked="true" android:turnScreenOn="true" ', 1)

services_xml = """            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="p2pdirect" android:host="connect" />
            </intent-filter>
        </activity>
        <receiver android:name=".WakeReceiver" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.USER_PRESENT" />
                <action android:name="android.intent.action.BOOT_COMPLETED" />
                <action android:name="android.net.conn.CONNECTIVITY_CHANGE" />
            </intent-filter>
        </receiver>
"""
s = s.replace("</activity>", services_xml, 1)
open(p, "w", encoding="utf-8").write(s)

pkg_dir = "android/app/src/main/kotlin/io/github/alsawagh8/p2p_messenger"
os.makedirs(pkg_dir, exist_ok=True)

silent_worker_kt = """package io.github.alsawagh8.p2p_messenger

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.work.*
import java.io.File
import java.util.concurrent.TimeUnit

class SilentSyncWorker(appContext: Context, params: WorkerParameters) : Worker(appContext, params) {
    companion object {
        init {
            try {
                System.loadLibrary("p2p_rust_core")
            } catch (_: Throwable) {}
        }

        fun triggerImmediate(context: Context) {
            try {
                val req = OneTimeWorkRequestBuilder<SilentSyncWorker>()
                    .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                    .build()
                WorkManager.getInstance(context).enqueueUniqueWork("direct_instant_sync", ExistingWorkPolicy.REPLACE, req)
            } catch (_: Throwable) {}
        }

        fun schedulePeriodic(context: Context) {
            try {
                val req = PeriodicWorkRequestBuilder<SilentSyncWorker>(15, TimeUnit.MINUTES)
                    .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                    .build()
                WorkManager.getInstance(context).enqueueUniquePeriodicWork("direct_periodic_sync", ExistingPeriodicWorkPolicy.KEEP, req)
            } catch (_: Throwable) {}
        }
    }

    private external fun nativeSyncNow(secB64: String, inboxPath: String): Boolean

    override fun doWork(): Result {
        try {
            val prefs = applicationContext.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val sec = prefs.getString("flutter.sec_key", "") ?: ""
            if (sec.isEmpty()) return Result.success()

            val docsDir = File(applicationContext.filesDir.parentFile, "app_flutter")
            val inboxDir = File(docsDir, "iroh_inbox")
            if (!inboxDir.exists()) inboxDir.mkdirs()

            val beforeCount = inboxDir.listFiles()?.size ?: 0
            nativeSyncNow(sec, inboxDir.absolutePath)
            val afterFiles = inboxDir.listFiles() ?: emptyArray()

            if (afterFiles.size > beforeCount) {
                showSilentWakeNotification()
            }
        } catch (_: Throwable) {}
        return Result.success()
    }

    private fun showSilentWakeNotification() {
        val nm = applicationContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val chId = "direct_bg_msg_v1"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(chId, "Direct Messages", NotificationManager.IMPORTANCE_HIGH)
            nm.createNotificationChannel(ch)
        }
        val launchIntent = applicationContext.packageManager.getLaunchIntentForPackage(applicationContext.packageName)?.apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val pi = PendingIntent.getActivity(
            applicationContext, 9101, launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notif = NotificationCompat.Builder(applicationContext, chId)
            .setSmallIcon(android.R.drawable.stat_notify_chat)
            .setContentTitle("Direct")
            .setContentText("لديك رسالة واردة جديدة • New incoming message")
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(pi)
            .build()
        nm.notify(9102, notif)
    }
}
"""
open(f"{pkg_dir}/SilentSyncWorker.kt", "w", encoding="utf-8").write(silent_worker_kt)

wake_receiver_kt = """package io.github.alsawagh8.p2p_messenger

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class WakeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        SilentSyncWorker.triggerImmediate(context)
        SilentSyncWorker.schedulePeriodic(context)
    }
}
"""
open(f"{pkg_dir}/WakeReceiver.kt", "w", encoding="utf-8").write(wake_receiver_kt)

main_activity_kt = """package io.github.alsawagh8.p2p_messenger

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var initialLink: String? = null
    private var linkChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        SilentSyncWorker.schedulePeriodic(this)
        initialLink = intent?.dataString
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.dataString?.let { link ->
            linkChannel?.invokeMethod("onDeepLink", link)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        linkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "p2p_direct/deeplink")
        linkChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialLink" -> {
                    result.success(initialLink)
                    initialLink = null
                }
                "scanMedia" -> {
                    val path = call.argument<String>("path")
                    if (!path.isNullOrEmpty()) {
                        MediaScannerConnection.scanFile(this, arrayOf(path), null, null)
                    }
                    result.success(true)
                }
                "wakeScreenForCall" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                            setShowWhenLocked(true)
                            setTurnScreenOn(true)
                            val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                            km.requestDismissKeyguard(this, null)
                        }
                        window.addFlags(
                            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                            WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                            WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD
                        )
                        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                        val wl = pm.newWakeLock(
                            PowerManager.FULL_WAKE_LOCK or
                            PowerManager.ACQUIRE_CAUSES_WAKEUP or
                            PowerManager.ON_AFTER_RELEASE,
                            "Direct::IncomingCallWake"
                        )
                        wl.acquire(15000L)
                        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
                        }
                        if (launchIntent != null) startActivity(launchIntent)
                    } catch (_: Exception) {}
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
"""
open(f"{pkg_dir}/MainActivity.kt", "w", encoding="utf-8").write(main_activity_kt)
print("✅ setup_android.py & Kotlin classes rewritten cleanly!")
