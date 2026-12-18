import os

gp = "android/app/build.gradle.kts"
gs = open(gp, "r", encoding="utf-8").read()
if "isCoreLibraryDesugaringEnabled" not in gs:
    gs = gs.replace("compileOptions {", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
    gs += '\ndependencies { coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4") }\n'
    open(gp, "w", encoding="utf-8").write(gs)

p = "android/app/src/main/AndroidManifest.xml"
s = open(p, "r", encoding="utf-8").read()
perms = "\n    ".join([
    '<uses-permission android:name="android.permission.INTERNET"/>',
    '<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>',
    '<uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>',
    '<uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE"/>',
    '<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE"/>',
    '<uses-permission android:name="android.permission.CAMERA"/>',
    '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>',
    '<uses-permission android:name="android.permission.VIBRATE"/>',
    '<uses-permission android:name="android.permission.WAKE_LOCK"/>',
    '<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>',
    '<uses-permission android:name="android.permission.FOREGROUND_SERVICE_DATA_SYNC"/>',
    '<uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS"/>',
    '<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>',
])
s = s.replace("<application", perms + '\n    <application android:usesCleartextTraffic="true"', 1)
intent_filter = """            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="p2pdirect" android:host="connect" />
            </intent-filter>
        </activity>
        <service
            android:name=".P2PKeepAliveService"
            android:enabled="true"
            android:exported="false"
            android:foregroundServiceType="dataSync" />
        <receiver
            android:name=".BootReceiver"
            android:enabled="true"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED" />
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />
            </intent-filter>
        </receiver>"""
s = s.replace("</activity>", intent_filter, 1)
open(p, "w", encoding="utf-8").write(s)

pkg_dir = "android/app/src/main/kotlin/io/github/alsawagh8/p2p_messenger"
os.makedirs(pkg_dir, exist_ok=True)

svc_code = """package io.github.alsawagh8.p2p_messenger

import android.app.*
import android.content.*
import android.net.wifi.WifiManager
import android.os.*

class P2PKeepAliveService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null
    private var wifiLock: WifiManager.WifiLock? = null
    private var multicastLock: WifiManager.MulticastLock? = null

    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel("p2p_bg", "P2P Direct Connection", NotificationManager.IMPORTANCE_MIN)
            ch.setShowBadge(false)
            getSystemService(NotificationManager::class.java)?.createNotificationChannel(ch)
        }
        val pi = PendingIntent.getActivity(this, 0, packageManager.getLaunchIntentForPackage(packageName), PendingIntent.FLAG_IMMUTABLE)
        val nb = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(this, "p2p_bg") else @Suppress("DEPRECATION") Notification.Builder(this)
        val notif = nb.setContentTitle("P2P Direct").setContentText("متصل لاستقبال الرسائل في الخلفية").setSmallIcon(android.R.drawable.stat_notify_chat).setContentIntent(pi).setOngoing(true).build()
        startForeground(9001, notif)
        try { wakeLock = (getSystemService(Context.POWER_SERVICE) as PowerManager).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "P2P::WL").apply { acquire() } } catch (_: Exception) {}
        try {
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            @Suppress("DEPRECATION")
            wifiLock = wm.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "P2P::Wifi").apply { acquire() }
            multicastLock = wm.createMulticastLock("P2P::Mcast").apply { setReferenceCounted(false); acquire() }
        } catch (_: Exception) {}
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int) = START_STICKY

    override fun onTaskRemoved(rootIntent: Intent?) {
        val restartIntent = Intent(applicationContext, P2PKeepAliveService::class.java)
        val pi = PendingIntent.getService(
            applicationContext, 1, restartIntent,
            PendingIntent.FLAG_ONE_SHOT or PendingIntent.FLAG_IMMUTABLE
        )
        val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.set(AlarmManager.ELAPSED_REALTIME, SystemClock.elapsedRealtime() + 1000, pi)
        super.onTaskRemoved(rootIntent)
    }
    override fun onDestroy() {
        try { wakeLock?.release(); wifiLock?.release(); multicastLock?.release() } catch (_: Exception) {}
        super.onDestroy()
    }
    override fun onBind(intent: Intent?): IBinder? = null
}
"""
open(f"{pkg_dir}/P2PKeepAliveService.kt", "w", encoding="utf-8").write(svc_code)

kt_code = """package io.github.alsawagh8.p2p_messenger

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private var initialLink: String? = null
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        try {
            val i = Intent(this, P2PKeepAliveService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) startForegroundService(i) else startService(i)
        } catch (_: Exception) {}
        initialLink = intent?.dataString
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "p2p_direct/deeplink")
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialLink" -> { result.success(initialLink); initialLink = null }
                "requestBatteryExemption" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val pm = getSystemService(POWER_SERVICE) as PowerManager
                            if (!pm.isIgnoringBatteryOptimizations(packageName)) {
                                startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")))
                            }
                        }
                    } catch (_: Exception) {}
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.dataString?.let { channel?.invokeMethod("onLink", it) }
    }
}
"""
open(f"{pkg_dir}/MainActivity.kt", "w", encoding="utf-8").write(kt_code)

boot_code = '''package io.github.alsawagh8.p2p_messenger

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val svc = Intent(context, P2PKeepAliveService::class.java)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(svc)
            } else {
                context.startService(svc)
            }
        } catch (_: Exception) {}
    }
}
'''
open(f"{pkg_dir}/BootReceiver.kt", "w", encoding="utf-8").write(boot_code)

pg_path = "android/app/proguard-rules.pro"
pg_rules = '''-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.mlkit.**
'''
open(pg_path, "w", encoding="utf-8").write(pg_rules)
gs2 = open(gp, "r", encoding="utf-8").read()
if "proguardFiles" not in gs2:
    gs2 = gs2.replace(
        'signingConfig = signingConfigs.getByName("release")',
        'signingConfig = signingConfigs.getByName("release")\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")'
    )
    open(gp, "w", encoding="utf-8").write(gs2)

print("✅ تم إعداد خدمة الخلفية المستمرة P2PKeepAliveService بنجاح!")
