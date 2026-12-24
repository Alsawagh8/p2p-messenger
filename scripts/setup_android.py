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
gs = gs.replace("versionCode = flutter.versionCode", "versionCode = 109")
gs = gs.replace("versionName = flutter.versionName", 'versionName = "4.2.6"')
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
gs += '\nandroid { packaging { jniLibs { useLegacyPackaging = true } } }\n'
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
    '<uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation"/>',
    '<uses-permission android:name="android.permission.BLUETOOTH_ADVERTISE"/>',
    '<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" android:maxSdkVersion="30"/>',
    '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>',
    '<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>',
    '<uses-permission android:name="android.permission.FOREGROUND_SERVICE_REMOTE_MESSAGING"/>',
    '<uses-permission android:name="android.permission.VIBRATE"/>',
    '<uses-permission android:name="android.permission.WRITE_SETTINGS" tools:node="remove"/>',
    '<uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS"/>',
])
s = s.replace(
    "<application",
    perms + '\n    <application android:allowBackup="false" android:fullBackupContent="false" android:usesCleartextTraffic="true"',
    1,
)
s = s.replace("<activity ", '<activity android:showWhenLocked="true" android:turnScreenOn="true" ', 1)
s = s.replace("</activity>", '''            <intent-filter>
                <action android:name="android.intent.action.SEND" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="*/*" />
            </intent-filter>
        </activity>
        <provider
            android:name="androidx.core.content.FileProvider"
            android:authorities="${applicationId}.fileprovider"
            android:exported="false"
            android:grantUriPermissions="true">
            <meta-data
                android:name="android.support.FILE_PROVIDER_PATHS"
                android:resource="@xml/file_paths" />
        </provider>''', 1)

services_xml = """            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="p2pdirect" android:host="connect" />
            </intent-filter>
        </activity>
        <service
            android:name=".DirectKeepAliveService"
            android:exported="false"
            android:foregroundServiceType="remoteMessaging" />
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

os.makedirs("android/app/src/main/res/xml", exist_ok=True)
open("android/app/src/main/res/xml/file_paths.xml", "w", encoding="utf-8").write("""<?xml version="1.0" encoding="utf-8"?>
<paths>
    <files-path name="my_files" path="." />
    <cache-path name="my_cache" path="." />
    <external-path name="external_files" path="." />
</paths>
""")

pkg_dir = "android/app/src/main/kotlin/io/github/alsawagh8/p2p_messenger"
os.makedirs(pkg_dir, exist_ok=True)

silent_worker_kt = """package io.github.alsawagh8.p2p_messenger

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock
import androidx.core.app.NotificationCompat
import java.io.File

object SilentSyncRunner {
    private var libLoaded = false
    init {
        try {
            System.loadLibrary("p2p_rust_core")
            libLoaded = true
        } catch (_: Throwable) { libLoaded = false }
    }

    @JvmStatic
    private external fun nativeSyncNow(secB64: String, inboxPath: String): Boolean

    fun runAsync(context: Context) {
        val appCtx = context.applicationContext
        Thread {
            if (!libLoaded) return@Thread
            var wl: PowerManager.WakeLock? = null
            try {
                val pm = appCtx.getSystemService(Context.POWER_SERVICE) as PowerManager
                wl = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Direct::WakeSync")
                wl.acquire(1500L)

                val prefs = appCtx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                val sec = prefs.getString("flutter.sec_key", "") ?: ""
                if (sec.isEmpty()) return@Thread

                val docsDir = File(appCtx.filesDir.parentFile, "app_flutter")
                val inboxDir = File(docsDir, "iroh_inbox")
                if (!inboxDir.exists()) inboxDir.mkdirs()

                val beforeNames = inboxDir.listFiles()?.map { it.name }?.toSet() ?: emptySet()
                nativeSyncNow(sec, inboxDir.absolutePath)
                val newFiles = (inboxDir.listFiles() ?: emptyArray()).filter { it.name !in beforeNames }
                var hasCallOffer = false
                var callerName = "Direct"
                var hasRealMsg = false
                for (f in newFiles) {
                    try {
                        val obj = org.json.JSONObject(f.readText())
                        val k = obj.optString("kind")
                        if (k == "CALL_OFFER" || k == "WAKE_KNOCK" || obj.optBoolean("callOffer", false)) {
                            hasCallOffer = true
                            callerName = obj.optString("fromName", "Direct")
                        } else if (k == "MSG" || k == "GRP_INVITE") {
                            hasRealMsg = true
                        }
                    } catch (_: Throwable) {}
                }
                if (hasCallOffer) {
                    showIncomingCallWake(appCtx, callerName)
                } else if (hasRealMsg) {
                    showWakeNotification(appCtx)
                }
            } catch (_: Throwable) {
            } finally {
                try { wl?.release() } catch (_: Throwable) {}
            }
        }.start()
    }

    fun scheduleAlarm(context: Context) {
        try {
            val appCtx = context.applicationContext
            val am = appCtx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val i = Intent(appCtx, WakeReceiver::class.java)
            val pi = PendingIntent.getBroadcast(appCtx, 9105, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val triggerAt = SystemClock.elapsedRealtime() + 900000L
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                am.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, pi)
            } else {
                am.set(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, pi)
            }
        } catch (_: Throwable) {}
    }

    fun showIncomingCallWake(appCtx: Context, callerName: String) {
        try {
            val nm = appCtx.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
            val km = appCtx.getSystemService(Context.KEYGUARD_SERVICE) as android.app.KeyguardManager
            val pm = appCtx.getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
            val isLockedOrOff = km.isKeyguardLocked || !pm.isInteractive

            val launchIntent = appCtx.packageManager.getLaunchIntentForPackage(appCtx.packageName)?.apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            }
            if (isLockedOrOff) {
                nm.cancel(8810)
                if (launchIntent != null) appCtx.startActivity(launchIntent)
                return
            }

            val chId = "p2p_incoming_calls_v6"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val ch = NotificationChannel(chId, "Incoming Calls", NotificationManager.IMPORTANCE_HIGH)
                ch.lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                ch.enableVibration(true)
                ch.setBypassDnd(true)
                ch.setSound(null, null)
                nm.createNotificationChannel(ch)
            }

            val answerIntent = appCtx.packageManager.getLaunchIntentForPackage(appCtx.packageName)?.apply {
                data = android.net.Uri.parse("p2pdirect://call/answer")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            }
            val declineIntent = appCtx.packageManager.getLaunchIntentForPackage(appCtx.packageName)?.apply {
                data = android.net.Uri.parse("p2pdirect://call/decline")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            }

            val contentPi = PendingIntent.getActivity(appCtx, 8810, launchIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val answerPi = PendingIntent.getActivity(appCtx, 8811, answerIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val declinePi = PendingIntent.getActivity(appCtx, 8812, declineIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

            val caller = androidx.core.app.Person.Builder().setName(callerName).setImportant(true).build()
            val notif = NotificationCompat.Builder(appCtx, chId)
                .setSmallIcon(android.R.drawable.sym_call_incoming)
                .setContentTitle(callerName)
                .setContentText("مكالمة واردة • Incoming Call")
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setCategory(NotificationCompat.CATEGORY_CALL)
                .setStyle(NotificationCompat.CallStyle.forIncomingCall(caller, declinePi, answerPi))
                .setContentIntent(contentPi)
                .setOngoing(true)
                .setAutoCancel(true)
                .build()
            nm.notify(8810, notif)
        } catch (_: Throwable) {}
    }

    private fun showWakeNotification(appCtx: Context) {
        try {
            val nm = appCtx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val chId = "direct_bg_msg_v2"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val ch = NotificationChannel(chId, "Direct Messages", NotificationManager.IMPORTANCE_HIGH).apply {
                    enableVibration(true)
                    vibrationPattern = longArrayOf(0, 220, 120, 220)
                    lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                    setBypassDnd(true)
                }
                nm.createNotificationChannel(ch)
            }
            val launchIntent = appCtx.packageManager.getLaunchIntentForPackage(appCtx.packageName)?.apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            }
            val pi = PendingIntent.getActivity(appCtx, 9101, launchIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val notif = NotificationCompat.Builder(appCtx, chId)
                .setSmallIcon(android.R.drawable.stat_notify_chat)
                .setContentTitle("Direct")
                .setContentText("لديك رسالة واردة جديدة • New incoming message")
                .setPriority(NotificationCompat.PRIORITY_MAX)
                .setDefaults(android.app.Notification.DEFAULT_ALL)
                .setVisibility(android.app.Notification.VISIBILITY_PUBLIC)
                .setAutoCancel(true)
                .setContentIntent(pi)
                .build()
            nm.notify(9102, notif)
        } catch (_: Throwable) {}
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
        SilentSyncRunner.runAsync(context)
        SilentSyncRunner.scheduleAlarm(context)
    }
}
"""
open(f"{pkg_dir}/WakeReceiver.kt", "w", encoding="utf-8").write(wake_receiver_kt)

wake_receiver_kt = """package io.github.alsawagh8.p2p_messenger

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class WakeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        SilentSyncRunner.runAsync(context)
        SilentSyncRunner.scheduleAlarm(context)
    }
}
"""
open(f"{pkg_dir}/WakeReceiver.kt", "w", encoding="utf-8").write(wake_receiver_kt)

keep_alive_kt = """package io.github.alsawagh8.p2p_messenger

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat

class DirectKeepAliveService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val chId = "direct_live_channel"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val ch = NotificationChannel(chId, "Direct Connection", NotificationManager.IMPORTANCE_MIN)
            ch.setShowBadge(false)
            nm.createNotificationChannel(ch)
        }
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val pi = PendingIntent.getActivity(this, 9201, launchIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val notif = NotificationCompat.Builder(this, chId)
            .setSmallIcon(android.R.drawable.stat_notify_sync_noanim)
            .setContentTitle("Direct")
            .setContentText("متصل لاستقبال المكالمات والرسائل مباشرة")
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .setOngoing(true)
            .setContentIntent(pi)
            .build()
        startForeground(9201, notif)
        DirectWakeRadio.startListeners(applicationContext)
        return START_STICKY
    }
}

object DirectWakeRadio {
    private var started = false
    private val serviceUuid = android.os.ParcelUuid.fromString("0000d1ec-0000-1000-8000-00805f9b34fb")

    private fun tagFor(id: String): ByteArray {
        val md = java.security.MessageDigest.getInstance("SHA-256")
        return md.digest(id.toByteArray(Charsets.UTF_8)).copyOf(8)
    }

    @Synchronized
    fun startListeners(ctx: Context) {
        if (started) return
        started = true
        // 0. 45-second NAT Keep-Alive & Sync Loop so home Wi-Fi routers never drop UDP mapping after 15 mins
        Thread {
            while (true) {
                try {
                    Thread.sleep(90_000L)
                    SilentSyncRunner.runAsync(ctx.applicationContext)
                } catch (_: Throwable) {}
            }
        }.start()
        // 1. Wi-Fi UDP Broadcast/Multicast Listener (Port 45889)
        Thread {
            var mLock: android.net.wifi.WifiManager.MulticastLock? = null
            try {
                val wm = ctx.applicationContext.getSystemService(Context.WIFI_SERVICE) as? android.net.wifi.WifiManager
                mLock = wm?.createMulticastLock("direct_wake_mlock")?.apply {
                    setReferenceCounted(false)
                    acquire()
                }
                val sock = java.net.DatagramSocket(45889).apply {
                    reuseAddress = true
                    broadcast = true
                }
                val buf = ByteArray(256)
                while (true) {
                    val pkt = java.net.DatagramPacket(buf, buf.size)
                    sock.receive(pkt)
                    val msg = String(pkt.data, 0, pkt.length, Charsets.UTF_8)
                    if (msg.startsWith("DIRECT_WAKE:")) {
                        SilentSyncRunner.runAsync(ctx.applicationContext)
                    }
                }
            } catch (_: Throwable) {
                started = false
            } finally {
                try { mLock?.release() } catch (_: Throwable) {}
            }
        }.start()

        // 2. Low-Power BLE Wake Scanner
        try {
            val bm = ctx.getSystemService(Context.BLUETOOTH_SERVICE) as? android.bluetooth.BluetoothManager
            val scanner = bm?.adapter?.bluetoothLeScanner
            if (scanner != null) {
                val settings = android.bluetooth.le.ScanSettings.Builder()
                    .setScanMode(android.bluetooth.le.ScanSettings.SCAN_MODE_LOW_POWER)
                    .build()
                val filter = android.bluetooth.le.ScanFilter.Builder()
                    .setServiceUuid(serviceUuid)
                    .build()
                scanner.startScan(listOf(filter), settings, object : android.bluetooth.le.ScanCallback() {
                    override fun onScanResult(callbackType: Int, result: android.bluetooth.le.ScanResult?) {
                        SilentSyncRunner.runAsync(ctx.applicationContext)
                    }
                })
            }
        } catch (_: Throwable) {}
    }

    fun emitWakeBurst(ctx: Context, targetId: String, myId: String) {
        // 1. Wi-Fi UDP Subnet Broadcast Burst
        Thread {
            try {
                val payload = "DIRECT_WAKE:$targetId:$myId".toByteArray(Charsets.UTF_8)
                val sock = java.net.DatagramSocket().apply { broadcast = true }
                val targets = mutableSetOf("255.255.255.255", "224.0.0.251")
                val wm = ctx.applicationContext.getSystemService(Context.WIFI_SERVICE) as? android.net.wifi.WifiManager
                val ip = wm?.connectionInfo?.ipAddress ?: 0
                if (ip != 0) {
                    val bcast = (ip and 0x00FFFFFF) or (0xFF shl 24)
                    val addr = java.net.InetAddress.getByAddress(byteArrayOf(
                        (bcast and 0xFF).toByte(),
                        ((bcast shr 8) and 0xFF).toByte(),
                        ((bcast shr 16) and 0xFF).toByte(),
                        ((bcast shr 24) and 0xFF).toByte()
                    ))
                    targets.add(addr.hostAddress ?: "")
                }
                for (t in targets.filter { it.isNotEmpty() }) {
                    try {
                        sock.send(java.net.DatagramPacket(payload, payload.size, java.net.InetAddress.getByName(t), 45889))
                    } catch (_: Throwable) {}
                }
                sock.close()
            } catch (_: Throwable) {}
        }.start()

        // 2. Short 3-second BLE Wake Advertise Burst
        try {
            val bm = ctx.getSystemService(Context.BLUETOOTH_SERVICE) as? android.bluetooth.BluetoothManager
            val adv = bm?.adapter?.bluetoothLeAdvertiser
            if (adv != null) {
                val settings = android.bluetooth.le.AdvertiseSettings.Builder()
                    .setAdvertiseMode(android.bluetooth.le.AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
                    .setTxPowerLevel(android.bluetooth.le.AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
                    .setConnectable(false)
                    .setTimeout(3000)
                    .build()
                val data = android.bluetooth.le.AdvertiseData.Builder()
                    .setIncludeDeviceName(false)
                    .addServiceUuid(serviceUuid)
                    .addServiceData(serviceUuid, tagFor(targetId))
                    .build()
                adv.startAdvertising(settings, data, object : android.bluetooth.le.AdvertiseCallback() {})
            }
        } catch (_: Throwable) {}
    }
}
"""
open(f"{pkg_dir}/DirectKeepAliveService.kt", "w", encoding="utf-8").write(keep_alive_kt)

main_kt = """package io.github.alsawagh8.p2p_messenger

import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File

import android.content.Intent
import android.media.Ringtone
import android.media.RingtoneManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private var initialLink: String? = null
    private var linkChannel: MethodChannel? = null
    private var ringtone: Ringtone? = null
    private var toneGen: android.media.ToneGenerator? = null
    private var proximityLock: PowerManager.WakeLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        try {
            val cm = getSystemService(android.content.Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.N) {
                cm.registerDefaultNetworkCallback(object : android.net.ConnectivityManager.NetworkCallback() {
                    override fun onAvailable(network: android.net.Network) {
                        SilentSyncRunner.runAsync(applicationContext)
                    }
                    override fun onCapabilitiesChanged(network: android.net.Network, caps: android.net.NetworkCapabilities) {
                        SilentSyncRunner.runAsync(applicationContext)
                    }
                })
            }
        } catch (_: Throwable) {}
        try {
            val bm = getSystemService(android.content.Context.BLUETOOTH_SERVICE) as android.bluetooth.BluetoothManager
            val scanner = bm.adapter?.bluetoothLeScanner
            if (scanner != null) {
                val filter = android.bluetooth.le.ScanFilter.Builder()
                    .setManufacturerData(0x0D1E, "DWK".toByteArray())
                    .build()
                val settings = android.bluetooth.le.ScanSettings.Builder()
                    .setScanMode(android.bluetooth.le.ScanSettings.SCAN_MODE_LOW_POWER)
                    .build()
                var lastBleWake = 0L
                scanner.startScan(listOf(filter), settings, object : android.bluetooth.le.ScanCallback() {
                    override fun onScanResult(callbackType: Int, result: android.bluetooth.le.ScanResult?) {
                        val now = android.os.SystemClock.elapsedRealtime()
                        if (now - lastBleWake > 3000L) {
                            lastBleWake = now
                            SilentSyncRunner.runAsync(applicationContext)
                        }
                    }
                })
            }
        } catch (_: Throwable) {}
        Thread {
            try {
                val wm = applicationContext.getSystemService(android.content.Context.WIFI_SERVICE) as android.net.wifi.WifiManager
                val mLock = wm.createMulticastLock("Direct::WakeMulticast")
                mLock.setReferenceCounted(false)
                mLock.acquire()
                val ms = java.net.MulticastSocket(45888)
                ms.reuseAddress = true
                ms.joinGroup(java.net.InetAddress.getByName("239.255.77.88"))
                val buf = ByteArray(256)
                while (true) {
                    val pkt = java.net.DatagramPacket(buf, buf.size)
                    ms.receive(pkt)
                    val msg = String(pkt.data, 0, pkt.length)
                    if (msg.startsWith("DIRECT_WAKE|")) {
                        SilentSyncRunner.runAsync(applicationContext)
                    }
                }
            } catch (_: Throwable) {}
        }.apply { isDaemon = true; start() }
        SilentSyncRunner.scheduleAlarm(this)

        // Clean: no background service

        initialLink = intent?.dataString
        linkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "p2p_direct/deeplink")
        linkChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialLink" -> { result.success(initialLink); initialLink = null }
                "wakeScreenForCall" -> {
                    try {
                        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O_MR1) {
                            setShowWhenLocked(true)
                            setTurnScreenOn(true)
                        }
                        window.addFlags(
                            android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                            android.view.WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                            android.view.WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
                        )
                        val pm = getSystemService(android.content.Context.POWER_SERVICE) as android.os.PowerManager
                        val wl = pm.newWakeLock(
                            android.os.PowerManager.FULL_WAKE_LOCK or
                            android.os.PowerManager.ACQUIRE_CAUSES_WAKEUP or
                            android.os.PowerManager.ON_AFTER_RELEASE,
                            "Direct::IncomingCallWake"
                        )
                        wl.acquire(10000L)
                        val callerName = call.argument<String>("callerName") ?: "Direct"
                        val inApp = call.argument<Boolean>("inApp") ?: false
                        if (!inApp) {
                            SilentSyncRunner.showIncomingCallWake(this, callerName)
                        }
                    } catch (_: Exception) {}
                    result.success(true)
                }
                "vibratePulse" -> {
                    try {
                        val ms = (call.argument<Int>("ms") ?: 70).toLong()
                        val vib = getSystemService(android.content.Context.VIBRATOR_SERVICE) as android.os.Vibrator
                        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
                            vib.vibrate(android.os.VibrationEffect.createOneShot(ms, android.os.VibrationEffect.DEFAULT_AMPLITUDE))
                        } else {
                            @Suppress("DEPRECATION")
                            vib.vibrate(ms)
                        }
                    } catch (_: Exception) {}
                    result.success(true)
                }
                "startSystemRingtone" -> {
                    try {
                        if (ringtone == null) {
                            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                            ringtone = RingtoneManager.getRingtone(applicationContext, uri)
                            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.LOLLIPOP) {
                                ringtone?.audioAttributes = android.media.AudioAttributes.Builder()
                                    .setUsage(android.media.AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                                    .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                                    .build()
                            }
                        }
                        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.P) {
                            ringtone?.isLooping = true
                        }
                        if (ringtone?.isPlaying == false) ringtone?.play()
                    } catch (_: Exception) {}
                    result.success(true)
                }
                "stopSystemRingtone" -> {
                    try {
                        ringtone?.stop()
                        val vib = getSystemService(android.content.Context.VIBRATOR_SERVICE) as android.os.Vibrator
                        vib.cancel()
                        val nm = getSystemService(android.content.Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
                        nm.cancel(8810)
                    } catch (_: Exception) {}
                    result.success(true)
                }
                "clearLockScreenFlags" -> {
                    try {
                        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O_MR1) {
                            setShowWhenLocked(false)
                            setTurnScreenOn(false)
                        }
                        window.clearFlags(
                            android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                            android.view.WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                            android.view.WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                            android.view.WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD
                        )
                        val km = getSystemService(android.content.Context.KEYGUARD_SERVICE) as android.app.KeyguardManager
                        try { ringtone?.stop() } catch (_: Exception) {}
                        val nm = getSystemService(android.content.Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
                        nm.cancel(8810)
                        if (km.isKeyguardLocked) {
                            moveTaskToBack(true)
                        }
                    } catch (_: Exception) {}
                    result.success(true)
                }
                "scanMedia" -> {
                    val path = call.argument<String>("path")
                    if (!path.isNullOrEmpty()) {
                        android.media.MediaScannerConnection.scanFile(this, arrayOf(path), null, null)
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "p2p_direct/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "emitHardwareWakeBeacon" -> {
                        Thread {
                            try {
                                val bm = getSystemService(android.content.Context.BLUETOOTH_SERVICE) as android.bluetooth.BluetoothManager
                                val adv = bm.adapter?.bluetoothLeAdvertiser
                                if (adv != null) {
                                    val settings = android.bluetooth.le.AdvertiseSettings.Builder()
                                        .setAdvertiseMode(android.bluetooth.le.AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
                                        .setConnectable(false)
                                        .setTimeout(1200)
                                        .setTxPowerLevel(android.bluetooth.le.AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
                                        .build()
                                    val data = android.bluetooth.le.AdvertiseData.Builder()
                                        .setIncludeDeviceName(false)
                                        .addManufacturerData(0x0D1E, "DWK".toByteArray())
                                        .build()
                                    val cb = object : android.bluetooth.le.AdvertiseCallback() {}
                                    adv.startAdvertising(settings, data, cb)
                                    Thread.sleep(1300)
                                    adv.stopAdvertising(cb)
                                }
                            } catch (_: Throwable) {}
                        }.start()
                        result.success(true)
                    }
                    "isBatteryUnrestricted" -> {
                        try {
                            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                            result.success(if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) pm.isIgnoringBatteryOptimizations(packageName) else true)
                        } catch (_: Exception) { result.success(false) }
                    }
                    "openAppBatterySettings" -> {
                        try {
                            val i = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.parse("package:$packageName"))
                            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(i)
                        } catch (_: Exception) {}
                        result.success(true)
                    }
                    "openAppBatterySettings" -> {
                        try {
                            val i = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.parse("package:$packageName"))
                            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(i)
                        } catch (_: Exception) {}
                        result.success(true)
                    }
                    "canUseFullScreenIntent" -> {
                        try {
                            if (android.os.Build.VERSION.SDK_INT >= 34) {
                                val nm = getSystemService(android.content.Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
                                result.success(nm.canUseFullScreenIntent())
                            } else {
                                result.success(true)
                            }
                        } catch (_: Throwable) { result.success(true) }
                    }
                    "requestFullScreenIntent" -> {
                    try {
                        if (android.os.Build.VERSION.SDK_INT >= 34) {
                            val i = android.content.Intent(
                                android.provider.Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                                android.net.Uri.parse("package:" + packageName)
                            )
                            i.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(i)
                        }
                        result.success(true)
                    } catch (_: Throwable) { result.success(false) }
                }
                "requestUnrestrictedBattery" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                                val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                                if (!pm.isIgnoringBatteryOptimizations(packageName)) {
                                    startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply { data = Uri.parse("package:$packageName") })
                                }
                            }
                            result.success(true)
                        } catch (_: Exception) { result.success(false) }
                    }
                    "shareFile" -> {
                        try {
                            val f = File(call.argument<String>("path") ?: "")
                            if (f.exists()) {
                                val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", f)
                                val i = Intent(Intent.ACTION_SEND).apply { type = "image/png"; putExtra(Intent.EXTRA_STREAM, uri); clipData = android.content.ClipData.newRawUri("QR", uri); addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK) }
                                val chooser = Intent.createChooser(i, "Share QR").apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                                startActivity(chooser)
                            }
                            result.success(true)
                        } catch (_: Exception) { result.success(false) }
                    }
                    "openExternalUrl" -> {
                        try {
                            val url = call.argument<String>("url") ?: ""
                            if (url.isNotEmpty()) {
                                val i = Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url)).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                                startActivity(i)
                            }
                            result.success(true)
                        } catch (_: Exception) { result.success(false) }
                    }
                    "startSystemRingback" -> {
                        try {
                            toneGen?.stopTone()
                            toneGen?.release()
                            toneGen = android.media.ToneGenerator(android.media.AudioManager.STREAM_VOICE_CALL, 75)
                            toneGen?.startTone(android.media.ToneGenerator.TONE_SUP_RINGTONE)
                        } catch (_: Throwable) {}
                        result.success(true)
                    }
                    "stopSystemRingback" -> {
                        try {
                            toneGen?.stopTone()
                            toneGen?.release()
                            toneGen = null
                        } catch (_: Throwable) {}
                        result.success(true)
                    }
                    "cancelIncomingCallNotification" -> {
                        try {
                            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
                            nm.cancel(8810)
                            for (id in 8800..9300) {
                                nm.cancel(id)
                            }
                        } catch (_: Throwable) {}
                        result.success(true)
                    }
                    "setSystemCallAudioRoute" -> {
                        try {
                            val speaker = call.argument<Boolean>("speaker") ?: false
                            val am = getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
                            am.mode = android.media.AudioManager.MODE_IN_COMMUNICATION
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                val targetType = if (speaker) {
                                    android.media.AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
                                } else {
                                    android.media.AudioDeviceInfo.TYPE_BUILTIN_EARPIECE
                                }
                                val dev = am.availableCommunicationDevices.firstOrNull { it.type == targetType }
                                if (dev != null) {
                                    am.setCommunicationDevice(dev)
                                } else {
                                    @Suppress("DEPRECATION")
                                    am.isSpeakerphoneOn = speaker
                                }
                            } else {
                                @Suppress("DEPRECATION")
                                am.isSpeakerphoneOn = speaker
                            }
                            result.success(true)
                        } catch (_: Throwable) { result.success(false) }
                    }
                    "resetSystemCallAudioRoute" -> {
                        try {
                            val am = getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                am.clearCommunicationDevice()
                            }
                            @Suppress("DEPRECATION")
                            am.isSpeakerphoneOn = false
                            am.mode = android.media.AudioManager.MODE_NORMAL
                            result.success(true)
                        } catch (_: Throwable) { result.success(false) }
                    }
                    "setProximityWakeLock" -> {
                        try {
                            val enable = call.argument<Boolean>("enable") ?: false
                            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                            val tag = "Direct:ProximityLock"
                            val existing = proximityLock
                            if (enable) {
                                if (existing == null || !existing.isHeld) {
                                    val wl = pm.newWakeLock(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK, tag)
                                    wl.acquire(60 * 60 * 1000L)
                                    proximityLock = wl
                                }
                            } else {
                                if (existing != null && existing.isHeld) {
                                    existing.release()
                                }
                                proximityLock = null
                            }
                            result.success(true)
                        } catch (_: Throwable) { result.success(false) }
                    }
                    "triggerSmartWakeBeacon" -> {
                        try {
                            val targetId = call.argument<String>("targetId") ?: ""
                            val myId = call.argument<String>("myId") ?: ""
                            DirectWakeRadio.startListeners(applicationContext)
                            DirectWakeRadio.emitWakeBurst(applicationContext, targetId, myId)
                            result.success(true)
                        } catch (_: Throwable) { result.success(false) }
                    }
                    "playChatTone" -> {
                        val tType = call.argument<String>("type") ?: "send"
                        Thread {
                            try {
                                val sr = 44100
                                val notes = if (tType == "recv") {
                                    listOf(Triple(523.0, 0.07, 0.45), Triple(0.0, 0.02, 0.0), Triple(784.0, 0.09, 0.50))
                                } else {
                                    listOf(Triple(587.0, 0.065, 0.45))
                                }
                                val totalSamples = notes.sumOf { (sr * it.second).toInt() }
                                val pcm = ShortArray(totalSamples)
                                var pos = 0
                                for ((freq, dur, amp) in notes) {
                                    val n = (sr * dur).toInt()
                                    for (i in 0 until n) {
                                        if (freq > 0.0) {
                                            val env = Math.pow(Math.sin(Math.PI * i / n), 1.5)
                                            val v = amp * env * Math.sin(2.0 * Math.PI * freq * i / sr)
                                            pcm[pos] = (v * 32767.0).toInt().coerceIn(-32767, 32767).toShort()
                                        }
                                        pos++
                                    }
                                }
                                val track = android.media.AudioTrack.Builder()
                                    .setAudioAttributes(
                                        android.media.AudioAttributes.Builder()
                                            .setUsage(android.media.AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                                            .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                                            .build()
                                    )
                                    .setAudioFormat(
                                        android.media.AudioFormat.Builder()
                                            .setEncoding(android.media.AudioFormat.ENCODING_PCM_16BIT)
                                            .setSampleRate(sr)
                                            .setChannelMask(android.media.AudioFormat.CHANNEL_OUT_MONO)
                                            .build()
                                    )
                                    .setBufferSizeInBytes(pcm.size * 2)
                                    .setTransferMode(android.media.AudioTrack.MODE_STATIC)
                                    .build()
                                track.write(pcm, 0, pcm.size)
                                track.play()
                                Thread.sleep(260)
                                track.release()
                            } catch (_: Throwable) {}
                        }.start()
                        result.success(true)
                    }
                    "openFile" -> {
                        try {
                            val f = File(call.argument<String>("path") ?: "")
                            if (f.exists()) {
                                val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", f)
                                val ext = f.extension.lowercase()
                                val mime = android.webkit.MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "*/*"
                                val i = Intent(Intent.ACTION_VIEW).apply {
                                    setDataAndType(uri, mime)
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(Intent.createChooser(i, f.name).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) })
                            }
                            result.success(true)
                        } catch (_: Exception) { result.success(false) }
                    }
                    "showNativeMessageNotification" -> {
                        try {
                            val nid = call.argument<Int>("id") ?: 9901
                            val title = call.argument<String>("title") ?: "Direct"
                            val body = call.argument<String>("body") ?: ""
                            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
                            val chId = "direct_native_msg_v1"
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                val ch = android.app.NotificationChannel(chId, "Direct Messages", android.app.NotificationManager.IMPORTANCE_HIGH).apply {
                                    enableVibration(true)
                                    lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                                }
                                nm.createNotificationChannel(ch)
                            }
                            val launch = packageManager.getLaunchIntentForPackage(packageName)?.apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                            }
                            val pi = android.app.PendingIntent.getActivity(this, nid, launch, android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE)
                            val notif = androidx.core.app.NotificationCompat.Builder(this, chId)
                                .setSmallIcon(android.R.drawable.sym_action_chat)
                                .setContentTitle(title)
                                .setContentText(body)
                                .setPriority(androidx.core.app.NotificationCompat.PRIORITY_MAX)
                                .setCategory(androidx.core.app.NotificationCompat.CATEGORY_MESSAGE)
                                .setVisibility(androidx.core.app.NotificationCompat.VISIBILITY_PUBLIC)
                                .setDefaults(androidx.core.app.NotificationCompat.DEFAULT_ALL)
                                .setContentIntent(pi)
                                .setAutoCancel(true)
                                .build()
                            nm.notify(nid, notif)
                            result.success(true)
                        } catch (_: Exception) { result.success(false) }
                    }
                    else -> result.notImplemented()
                }
            }
        handleIncomingShareIntent(intent)
    }

    override fun dispatchKeyEvent(event: android.view.KeyEvent): Boolean {
        if (event.action == android.view.KeyEvent.ACTION_DOWN &&
            (event.keyCode == android.view.KeyEvent.KEYCODE_VOLUME_DOWN || event.keyCode == android.view.KeyEvent.KEYCODE_VOLUME_UP)) {
            if (ringtone?.isPlaying == true) {
                try {
                    ringtone?.stop()
                    val vib = getSystemService(android.content.Context.VIBRATOR_SERVICE) as android.os.Vibrator
                    vib.cancel()
                } catch (_: Exception) {}
                return true
            }
        }
        return super.dispatchKeyEvent(event)
    }

    private fun handleIncomingShareIntent(intent: Intent?) {
        if (intent?.action == Intent.ACTION_SEND) {
            val txt = intent.getStringExtra(Intent.EXTRA_TEXT) ?: ""
            val streamUri = if (android.os.Build.VERSION.SDK_INT >= 33) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, android.net.Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(Intent.EXTRA_STREAM)
            }
            var copiedPath = ""
            var fileName = ""
            if (streamUri != null) {
                try {
                    val mime = contentResolver.getType(streamUri) ?: "application/octet-stream"
                    val ext = android.webkit.MimeTypeMap.getSingleton().getExtensionFromMimeType(mime) ?: "bin"
                    fileName = "shared_${System.currentTimeMillis()}.$ext"
                    val outFile = java.io.File(cacheDir, fileName)
                    contentResolver.openInputStream(streamUri)?.use { inp ->
                        outFile.outputStream().use { out -> inp.copyTo(out) }
                    }
                    copiedPath = outFile.absolutePath
                } catch (_: Exception) {}
            }
            if (txt.isNotEmpty() || copiedPath.isNotEmpty()) {
                android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
                    linkChannel?.invokeMethod("onSharedPayload", mapOf("text" to txt, "path" to copiedPath, "name" to fileName))
                }, 900)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingShareIntent(intent)
        intent.dataString?.let { linkChannel?.invokeMethod("onLink", it) }
    }
}
"""
open(f"{pkg_dir}/MainActivity.kt", "w", encoding="utf-8").write(main_kt)

open("android/app/proguard-rules.pro", "w", encoding="utf-8").write("""-keep class io.github.alsawagh8.p2p_messenger.** { *; }
-keepclassmembers class io.github.alsawagh8.p2p_messenger.** { *; }
-keep class androidx.work.** { *; }
-keep class androidx.room.** { *; }
-keep class androidx.startup.** { *; }
-keep class * extends androidx.room.RoomDatabase { *; }
-keep class io.flutter.** { *; }
-keep class com.cloudwebrtc.** { *; }
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn io.flutter.**
-dontwarn androidx.work.**
-dontwarn androidx.room.**
""")

def _save_png(path, w, h, pixels):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw.extend(pixels[y * w * 4 : (y + 1) * w * 4])
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "wb").write(png)

def _in_rr(x, y, x0, y0, x1, y1, r):
    cx = max(x0 + r, min(x, x1 - r))
    cy = max(y0 + r, min(y, y1 - r))
    return (x - cx)**2 + (y - cy)**2 <= r*r

def _blend_white(bg, a):
    return (
        int(bg[0] * (1.0 - a) + 255 * a),
        int(bg[1] * (1.0 - a) + 255 * a),
        int(bg[2] * (1.0 - a) + 255 * a),
        255,
    )

def _render_app_icon(S):
    buf = bytearray(S * S * 4)
    sc = S / 512.0
    bg = (4, 120, 87, 255)
    for y in range(S):
        for x in range(S):
            idx = (y * S + x) * 4
            if not _in_rr(x, y, 0, 0, S-1, S-1, int(110*sc)):
                buf[idx:idx+4] = b"\x00\x00\x00\x00"
                continue
            c = bg
            nx, ny = x / sc, y / sc
            dist = math.hypot(nx - 256, ny - 208)
            if ny < 185 and (90 <= dist <= 104 or 56 <= dist <= 70):
                c = _blend_white(bg, 0.85)
            if _in_rr(nx, ny, 82, 200, 254, 344, 48):
                if (nx - 168)**2 + (ny - 246)**2 <= 21**2 or ((nx - 168)**2 / 42**2 + (ny - 314)**2 / 34**2 <= 1.0 and ny <= 322):
                    c = bg
                else:
                    c = _blend_white(bg, 0.90)
            if _in_rr(nx, ny, 258, 244, 430, 388, 48):
                if (nx - 344)**2 + (ny - 290)**2 <= 21**2 or ((nx - 344)**2 / 42**2 + (ny - 358)**2 / 34**2 <= 1.0 and ny <= 366):
                    c = bg
                else:
                    c = _blend_white(bg, 0.72)
            buf[idx:idx+4] = bytes(c)
    return buf

for folder, sz in [("mipmap-mdpi", 48), ("mipmap-hdpi", 72), ("mipmap-xhdpi", 96), ("mipmap-xxhdpi", 144), ("mipmap-xxxhdpi", 192)]:
    px = _render_app_icon(sz)
    _save_png(f"android/app/src/main/res/{folder}/ic_launcher.png", sz, sz, px)
    _save_png(f"android/app/src/main/res/{folder}/ic_launcher_round.png", sz, sz, px)


os.makedirs("android/app/src/main/res/mipmap-anydpi-v26", exist_ok=True)
os.makedirs("android/app/src/main/res/drawable", exist_ok=True)

open("android/app/src/main/res/drawable/ic_launcher_bg.xml", "w", encoding="utf-8").write('''<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://android.com"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path
        android:fillColor="#047857"
        android:pathData="M0,0h108v108h-108z" />
</vector>
''')

open("android/app/src/main/res/drawable/ic_launcher_fg.xml", "w", encoding="utf-8").write('''<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://android.com"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="512"
    android:viewportHeight="512">
    <group
        android:scaleX="0.68"
        android:scaleY="0.68"
        android:translateX="81.92"
        android:translateY="81.92">
        <!-- Upper Direct Wave Arcs -->
        <path
            android:strokeColor="#E6FFFFFF"
            android:strokeWidth="15"
            android:strokeLineCap="round"
            android:fillColor="#00000000"
            android:pathData="M188,142 A96,96 0 0,1 324,142" />
        <path
            android:strokeColor="#E6FFFFFF"
            android:strokeWidth="15"
            android:strokeLineCap="round"
            android:fillColor="#00000000"
            android:pathData="M212,166 A62,62 0 0,1 300,166" />
        <!-- Left User Bubble -->
        <path
            android:fillColor="#F2FFFFFF"
            android:pathData="M130,198 L206,198 A48,48 0 0,1 254,246 L254,296 A48,48 0 0,1 206,344 L130,344 A48,48 0 0,1 82,296 L82,246 A48,48 0 0,1 130,198 Z" />
        <path
            android:fillColor="#047857"
            android:pathData="M168,225 A21,21 0 1,1 167.9,225 Z" />
        <path
            android:fillColor="#047857"
            android:pathData="M126,314 A42,34 0 0,1 210,314 Z" />
        <!-- Right User Bubble -->
        <path
            android:fillColor="#CCFFFFFF"
            android:pathData="M306,242 L382,242 A48,48 0 0,1 430,290 L430,340 A48,48 0 0,1 382,388 L306,388 A48,48 0 0,1 258,340 L258,290 A48,48 0 0,1 306,242 Z" />
        <path
            android:fillColor="#047857"
            android:pathData="M344,269 A21,21 0 1,1 343.9,269 Z" />
        <path
            android:fillColor="#047857"
            android:pathData="M302,358 A42,34 0 0,1 386,358 Z" />
    </group>
</vector>
''')

adaptive_xml = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://android.com">
    <background android:drawable="@drawable/ic_launcher_bg" />
    <foreground android:drawable="@drawable/ic_launcher_fg" />
    <monochrome android:drawable="@drawable/ic_launcher_fg" />
</adaptive-icon>
'''
open("android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml", "w", encoding="utf-8").write(adaptive_xml)
open("android/app/src/main/res/mipmap-anydpi-v26/ic_launcher_round.xml", "w", encoding="utf-8").write(adaptive_xml)
