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
gs = gs.replace("versionCode = flutter.versionCode", "versionCode = 21")
gs = gs.replace("versionName = flutter.versionName", 'versionName = "1.0.0"')
if "isCoreLibraryDesugaringEnabled" not in gs:
    gs = gs.replace("compileOptions {", "lint { checkReleaseBuilds = false; abortOnError = false }\n    compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
    gs += '\ndependencies { coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4") }\n'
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
    '<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>',
    '<uses-permission android:name="android.permission.WRITE_SETTINGS" tools:node="remove"/>',
    '<uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" tools:node="remove"/>',
])
s = s.replace("<application", perms + '\n    <application android:allowBackup="false" android:fullBackupContent="false" android:usesCleartextTraffic="true"', 1)
intent_filter = """            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="p2pdirect" android:host="connect" />
            </intent-filter>
        </activity>
        <service
            android:name=".P2PSyncJobService"
            android:permission="android.permission.BIND_JOB_SERVICE"
            android:exported="true" />
        <receiver
            android:name=".AppReadyReceiver"
            android:enabled="true"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />
                <action android:name="android.intent.action.BOOT_COMPLETED" />
            </intent-filter>
        </receiver>"""
s = s.replace("</activity>", intent_filter, 1)
open(p, "w", encoding="utf-8").write(s)

pkg_dir = "android/app/src/main/kotlin/io/github/alsawagh8/p2p_messenger"
os.makedirs(pkg_dir, exist_ok=True)

job_code = """package io.github.alsawagh8.p2p_messenger

import android.app.job.*
import android.content.*
import android.os.*
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor

class P2PSyncJobService : JobService() {
    companion object {
        private var sharedEngine: FlutterEngine? = null
        private var wakeThreadRunning = false

        fun deriveWakeTopic(nodeId: String): String {
            val bytes = "p2p_direct_wake_v1:$nodeId".toByteArray(Charsets.UTF_8)
            var h1: Long = 0x811c9dc5L
            var h2: Long = 0x1b873593L
            for (b in bytes) {
                val ub = b.toInt() and 0xff
                h1 = ((h1 xor ub.toLong()) * 0x01000193L) and 0xffffffffL
                h2 = ((h2 xor ((ub + 17).toLong())) * 0x85ebca6bL) and 0xffffffffL
            }
            return "p2pd_" + h1.toString(16).padStart(8, '0') + h2.toString(16).padStart(8, '0')
        }

        fun schedule(context: Context) {
            try {
                val js = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
                val info = JobInfo.Builder(7001, ComponentName(context, P2PSyncJobService::class.java))
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPersisted(true)
                    .setPeriodic(15 * 60 * 1000L)
                    .build()
                js.schedule(info)
            } catch (_: Exception) {}
        }

        fun ensureEngine(context: Context) {
            val appCtx = context.applicationContext
            startNativeWakeWatcher(appCtx)
            if (sharedEngine != null) return
            Handler(Looper.getMainLooper()).post {
                if (sharedEngine != null) return@post
                try {
                    val loader = FlutterInjector.instance().flutterLoader()
                    if (!loader.initialized()) {
                        loader.startInitialization(appCtx)
                    }
                    loader.ensureInitializationComplete(appCtx, null)
                    sharedEngine = FlutterEngine(appCtx).apply {
                        dartExecutor.executeDartEntrypoint(
                            DartExecutor.DartEntrypoint(
                                loader.findAppBundlePath(),
                                "p2pBackgroundServiceMain"
                            )
                        )
                    }
                } catch (_: Exception) {}
            }
        }

        fun startNativeWakeWatcher(appCtx: Context) {
            if (wakeThreadRunning) return
            wakeThreadRunning = true
            Thread {
                while (true) {
                    try {
                        val prefs = appCtx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        val nodeId = prefs.getString("flutter.my_node_id", "") ?: ""
                        if (nodeId.isEmpty()) {
                            Thread.sleep(3000)
                            continue
                        }
                        val topic = deriveWakeTopic(nodeId)
                        val url = java.net.URL("https://ntfy.sh")
                        val conn = (url.openConnection() as java.net.HttpURLConnection).apply {
                            connectTimeout = 10000
                            readTimeout = 75000
                            requestMethod = "GET"
                        }
                        val reader = java.io.BufferedReader(java.io.InputStreamReader(conn.inputStream))
                        var line: String?
                        while (reader.readLine().also { line = it } != null) {
                            if (org.json.JSONObject(line!!).optString("event") == "message") {
                                ensureEngine(appCtx)
                            }
                        }
                        reader.close()
                        conn.disconnect()
                    } catch (_: Exception) {
                        try { Thread.sleep(4000) } catch (_: Exception) {}
                    }
                }
            }.apply {
                isDaemon = true
                start()
            }
        }
    }

    override fun onStartJob(params: JobParameters?): Boolean {
        ensureEngine(this)
        Handler(Looper.getMainLooper()).postDelayed({
            jobFinished(params, false)
        }, 25000)
        return true
    }

    override fun onStopJob(params: JobParameters?): Boolean = true
}
"""
open(f"{pkg_dir}/P2PSyncJobService.kt", "w", encoding="utf-8").write(job_code)

recv_code = """package io.github.alsawagh8.p2p_messenger

import android.content.*

class AppReadyReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        P2PSyncJobService.schedule(context)
        P2PSyncJobService.ensureEngine(context)
    }
}
"""
open(f"{pkg_dir}/AppReadyReceiver.kt", "w", encoding="utf-8").write(recv_code)

kt_code = """package io.github.alsawagh8.p2p_messenger

import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private var initialLink: String? = null
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        try {
            stopService(Intent().setComponent(ComponentName(packageName, "$packageName.P2PKeepAliveService")))
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(9001)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                nm.deleteNotificationChannel("p2p_silent_channel")
            }
        } catch (_: Exception) {}

        P2PSyncJobService.schedule(this)
        P2PSyncJobService.startNativeWakeWatcher(applicationContext)
        initialLink = intent?.dataString
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "p2p_direct/deeplink")
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialLink" -> { result.success(initialLink); initialLink = null }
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

pg_path = "android/app/proguard-rules.pro"
pg_rules = """-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.mlkit.**
"""
open(pg_path, "w", encoding="utf-8").write(pg_rules)
gs2 = open(gp, "r", encoding="utf-8").read()
if "proguardFiles" not in gs2:
    gs2 = gs2.replace(
        'signingConfig = signingConfigs.getByName("release")',
        'signingConfig = signingConfigs.getByName("release")\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")'
    )
    open(gp, "w", encoding="utf-8").write(gs2)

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

def _render_app_icon(S):
    buf = bytearray(S * S * 4)
    sc = S / 512.0
    for y in range(S):
        for x in range(S):
            idx = (y * S + x) * 4
            if not _in_rr(x, y, 0, 0, S-1, S-1, int(110*sc)):
                buf[idx:idx+4] = b"\x00\x00\x00\x00"
                continue
            t = (x + y) / (2.0 * S)
            c = (int(24 + 18*t), int(56 + 48*t), int(148 + 90*t), 255)
            nx, ny = x / sc, y / sc
            dist = math.hypot(nx - 256, ny - 208)
            if ny < 185 and (90 <= dist <= 104 or 56 <= dist <= 70):
                c = (186, 230, 253, 255)
            if _in_rr(nx, ny, 82, 200, 254, 344, 48):
                c = (255, 255, 255, 255)
                if (nx - 168)**2 + (ny - 246)**2 <= 21**2 or ((nx - 168)**2 / 42**2 + (ny - 314)**2 / 34**2 <= 1.0 and ny <= 322):
                    c = (37, 99, 235, 255)
            if _in_rr(nx, ny, 258, 244, 430, 388, 48):
                c = (219, 234, 254, 255)
                if (nx - 344)**2 + (ny - 290)**2 <= 21**2 or ((nx - 344)**2 / 42**2 + (ny - 358)**2 / 34**2 <= 1.0 and ny <= 366):
                    c = (30, 58, 138, 255)
            buf[idx:idx+4] = bytes(c)
    return buf

for folder, sz in [("mipmap-mdpi", 48), ("mipmap-hdpi", 72), ("mipmap-xhdpi", 96), ("mipmap-xxhdpi", 144), ("mipmap-xxxhdpi", 192)]:
    px = _render_app_icon(sz)
    _save_png(f"android/app/src/main/res/{folder}/ic_launcher.png", sz, sz, px)
    _save_png(f"android/app/src/main/res/{folder}/ic_launcher_round.png", sz, sz, px)
