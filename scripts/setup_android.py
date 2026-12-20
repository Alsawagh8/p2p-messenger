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
gs = gs.replace("versionCode = flutter.versionCode", "versionCode = 45")
gs = gs.replace("versionName = flutter.versionName", 'versionName = "2.0.5"')
if "isCoreLibraryDesugaringEnabled" not in gs:
    gs = gs.replace(
        "compileOptions {",
        "lint { checkReleaseBuilds = false; abortOnError = false }\n    compileOptions {\n        isCoreLibraryDesugaringEnabled = true",
        1,
    )
    gs += '\ndependencies { coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4") }\n'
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
    '<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>',
    '<uses-permission android:name="android.permission.FOREGROUND_SERVICE_REMOTE_MESSAGING"/>',
    '<uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT"/>',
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
        <service
            android:name=".P2PReceiverService"
            android:foregroundServiceType="remoteMessaging"
            android:enabled="true"
            android:exported="false" />
        <receiver
            android:name=".AppReadyReceiver"
            android:enabled="true"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />
                <action android:name="android.intent.action.BOOT_COMPLETED" />
            </intent-filter>
        </receiver>"""
s = s.replace("</activity>", services_xml, 1)
open(p, "w", encoding="utf-8").write(s)

pkg_dir = "android/app/src/main/kotlin/io/github/alsawagh8/p2p_messenger"
os.makedirs(pkg_dir, exist_ok=True)

service_kt = """package io.github.alsawagh8.p2p_messenger

import android.app.*
import android.content.*
import android.net.wifi.WifiManager
import android.os.*
import androidx.core.app.NotificationCompat
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor

class P2PReceiverService : Service() {
    companion object {
        private var bgEngine: FlutterEngine? = null
        private var wakeLock: PowerManager.WakeLock? = null
        private var wifiLock: WifiManager.WifiLock? = null

        fun start(context: Context) {
            try {
                val intent = Intent(context, P2PReceiverService::class.java)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Exception) {}
        }
    }

    override fun onCreate() {
        super.onCreate()
        createStealthChannel()
        val notif = NotificationCompat.Builder(this, "p2p_engine_stealth")
            .setSmallIcon(android.R.drawable.stat_notify_chat)
            .setContentTitle("")
            .setContentText("")
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .setVisibility(NotificationCompat.VISIBILITY_SECRET)
            .setSilent(true)
            .setOngoing(true)
            .build()
        startForeground(7701, notif)

        try {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "P2PDirect::EngineWake").apply {
                acquire()
            }
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            wifiLock = wm.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "P2PDirect::WifiWake").apply {
                acquire()
            }
        } catch (_: Exception) {}

        startBgFlutterIfNeeded()
    }

    private fun createStealthChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            try { nm.deleteNotificationChannel("p2p_silent_channel") } catch (_: Exception) {}
            val ch = NotificationChannel(
                "p2p_engine_stealth",
                "P2P Engine",
                NotificationManager.IMPORTANCE_MIN
            ).apply {
                setShowBadge(false)
                enableLights(false)
                enableVibration(false)
                setSound(null, null)
                lockscreenVisibility = Notification.VISIBILITY_SECRET
            }
            nm.createNotificationChannel(ch)
        }
    }

    private fun startBgFlutterIfNeeded() {
        if (bgEngine != null) return
        try {
            val appCtx = applicationContext
            val loader = FlutterInjector.instance().flutterLoader()
            if (!loader.initialized()) loader.startInitialization(appCtx)
            loader.ensureInitializationComplete(appCtx, null)
            bgEngine = FlutterEngine(appCtx).apply {
                dartExecutor.executeDartEntrypoint(
                    DartExecutor.DartEntrypoint(
                        loader.findAppBundlePath(),
                        "p2pBackgroundServiceMain"
                    )
                )
            }
        } catch (_: Exception) {}
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startBgFlutterIfNeeded()
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        try { wakeLock?.release() } catch (_: Exception) {}
        try { wifiLock?.release() } catch (_: Exception) {}
        super.onDestroy()
    }
}
"""
open(f"{pkg_dir}/P2PReceiverService.kt", "w", encoding="utf-8").write(service_kt)

recv_kt = """package io.github.alsawagh8.p2p_messenger

import android.content.*

class AppReadyReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        P2PReceiverService.start(context)
    }
}
"""
open(f"{pkg_dir}/AppReadyReceiver.kt", "w", encoding="utf-8").write(recv_kt)

main_kt = """package io.github.alsawagh8.p2p_messenger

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

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        P2PReceiverService.start(this)

        initialLink = intent?.dataString
        linkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "p2p_direct/deeplink")
        linkChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialLink" -> { result.success(initialLink); initialLink = null }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "p2p_direct/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startRingtone" -> {
                        try {
                            ringtone?.stop()
                            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                            ringtone = RingtoneManager.getRingtone(applicationContext, uri)
                            ringtone?.play()
                        } catch (_: Exception) {}
                        result.success(true)
                    }
                    "playDialTone" -> {
                        try {
                            if (toneGen == null) toneGen = android.media.ToneGenerator(android.media.AudioManager.STREAM_MUSIC, 100)
                            toneGen?.startTone(android.media.ToneGenerator.TONE_SUP_RINGTONE, 1100)
                        } catch (_: Exception) {}
                        result.success(true)
                    }
                    "stopRingtone" -> {
                        try { ringtone?.stop() } catch (_: Exception) {}
                        try { toneGen?.stopTone() } catch (_: Exception) {}
                        result.success(true)
                    }
                    "startVoiceStream" -> {
                        val speaker = call.argument<Boolean>("speaker") ?: true
                        startNativeAudio(flutterEngine, speaker)
                        result.success(true)
                    }
                    "setSpeaker" -> {
                        val speaker = call.argument<Boolean>("speaker") ?: false
                        applyAudioRoute(speaker)
                        result.success(true)
                    }
                    "pushVoiceChunk" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes != null) {
                            try { audioTrack?.write(bytes, 0, bytes.size) } catch (_: Exception) {}
                        }
                        result.success(true)
                    }
                    "stopVoiceStream" -> {
                        stopNativeAudio()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private var audioRecord: android.media.AudioRecord? = null
    private var audioTrack: android.media.AudioTrack? = null
    @Volatile private var voiceRunning = false

    private fun applyAudioRoute(speaker: Boolean) {
        try {
            val am = getSystemService(android.content.Context.AUDIO_SERVICE) as android.media.AudioManager
            am.mode = android.media.AudioManager.MODE_IN_COMMUNICATION
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
                val targetType = if (speaker) android.media.AudioDeviceInfo.TYPE_BUILTIN_SPEAKER else android.media.AudioDeviceInfo.TYPE_BUILTIN_EARPIECE
                val dev = am.availableCommunicationDevices.firstOrNull { it.type == targetType }
                if (dev != null) am.setCommunicationDevice(dev)
            } else {
                @Suppress("DEPRECATION")
                am.isSpeakerphoneOn = speaker
            }
        } catch (_: Exception) {}
    }

    private fun startNativeAudio(engine: FlutterEngine, speaker: Boolean) {
        stopNativeAudio()
        try {
            applyAudioRoute(speaker)
            val rate = 16000
            val minRec = android.media.AudioRecord.getMinBufferSize(rate, android.media.AudioFormat.CHANNEL_IN_MONO, android.media.AudioFormat.ENCODING_PCM_16BIT).coerceAtLeast(11200)
            val minPlay = android.media.AudioTrack.getMinBufferSize(rate, android.media.AudioFormat.CHANNEL_OUT_MONO, android.media.AudioFormat.ENCODING_PCM_16BIT).coerceAtLeast(11200)
            audioRecord = android.media.AudioRecord(android.media.MediaRecorder.AudioSource.MIC, rate, android.media.AudioFormat.CHANNEL_IN_MONO, android.media.AudioFormat.ENCODING_PCM_16BIT, minRec * 2)
            audioTrack = android.media.AudioTrack(
                android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_VOICE_COMMUNICATION).setContentType(android.media.AudioAttributes.CONTENT_TYPE_SPEECH).build(),
                android.media.AudioFormat.Builder().setSampleRate(rate).setChannelMask(android.media.AudioFormat.CHANNEL_OUT_MONO).setEncoding(android.media.AudioFormat.ENCODING_PCM_16BIT).build(),
                minPlay * 2, android.media.AudioTrack.MODE_STREAM, android.media.AudioManager.AUDIO_SESSION_ID_GENERATE
            )
            audioTrack?.setVolume(1.0f)
            audioTrack?.play()
            audioRecord?.startRecording()
            voiceRunning = true
            val ch = MethodChannel(engine.dartExecutor.binaryMessenger, "p2p_direct/native")
            Thread {
                val buf = ByteArray(11200)
                while (voiceRunning) {
                    var offset = 0
                    while (offset < buf.size && voiceRunning) {
                        val n = audioRecord?.read(buf, offset, buf.size - offset) ?: -1
                        if (n > 0) offset += n else break
                    }
                    if (offset > 0 && voiceRunning) {
                        val copy = buf.copyOf(offset)
                        runOnUiThread { if (voiceRunning) ch.invokeMethod("onMicChunk", copy) }
                    }
                }
            }.start()
        } catch (_: Exception) {}
    }

    private fun stopNativeAudio() {
        voiceRunning = false
        try { audioRecord?.stop(); audioRecord?.release() } catch (_: Exception) {}
        try { audioTrack?.stop(); audioTrack?.release() } catch (_: Exception) {}
        audioRecord = null
        audioTrack = null
        try {
            val am = getSystemService(android.content.Context.AUDIO_SERVICE) as android.media.AudioManager
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) am.clearCommunicationDevice()
            am.mode = android.media.AudioManager.MODE_NORMAL
        } catch (_: Exception) {}
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.dataString?.let { linkChannel?.invokeMethod("onLink", it) }
    }
}
"""
open(f"{pkg_dir}/MainActivity.kt", "w", encoding="utf-8").write(main_kt)

open("android/app/proguard-rules.pro", "w", encoding="utf-8").write("""-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.mlkit.**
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


import shutil
for old_v26 in ["android/app/src/main/res/mipmap-anydpi-v26", "android/app/src/main/res/drawable-v24"]:
    if os.path.exists(old_v26):
        shutil.rmtree(old_v26, ignore_errors=True)

def _build_hd_direct_icon(size=512):
    import math
    px = bytearray(size * size * 4)
    c = (size - 1) / 2.0
    r_outer = size * 0.46
    for y in range(size):
        dy = y - c
        for x in range(size):
            dx = x - c
            dist = math.hypot(dx, dy)
            idx = (y * size + x) * 4
            # Super-rounded squircle mask
            nx, ny = abs(dx) / r_outer, abs(dy) / r_outer
            sq = (nx**4 + ny**4) ** 0.25 if (nx > 0 or ny > 0) else 0.0
            if sq > 1.02:
                px[idx:idx+4] = b"\x00\x00\x00\x00"
                continue
            alpha = 255 if sq <= 0.99 else int(max(0, min(255, (1.02 - sq) / 0.03 * 255)))
            t = (x + y) / (2.0 * size)
            # Rich royal sapphire -> electric cyan-blue gradient
            r = int(15 + 22 * t)
            g = int(68 + 95 * t)
            b = int(198 + 52 * t)
            # Subtle inner highlight ring
            if 0.90 < sq <= 0.98:
                r = min(255, r + 28)
                g = min(255, g + 35)
                b = min(255, b + 20)
            # Crisp white interconnected Direct nodes & signal bolt symbol
            ux, uy = dx / size, dy / size
            # Two linked P2P circles + glowing bridge bar
            d_left = math.hypot(ux + 0.14, uy)
            d_right = math.hypot(ux - 0.14, uy)
            in_ring_l = 0.075 <= d_left <= 0.125
            in_ring_r = 0.075 <= d_right <= 0.125
            in_core_l = d_left <= 0.042
            in_core_r = d_right <= 0.042
            in_bridge = (-0.14 <= ux <= 0.14) and (-0.024 <= uy <= 0.024)
            if in_ring_l or in_ring_r or in_core_l or in_core_r or in_bridge:
                r, g, b = 255, 255, 255
            px[idx] = r; px[idx+1] = g; px[idx+2] = b; px[idx+3] = alpha
    return bytes(px)

hd_512 = _build_hd_direct_icon(512)
for folder in ["mipmap-mdpi", "mipmap-hdpi", "mipmap-xhdpi", "mipmap-xxhdpi", "mipmap-xxxhdpi"]:
    os.makedirs(f"android/app/src/main/res/{folder}", exist_ok=True)
    _save_png(f"android/app/src/main/res/{folder}/ic_launcher.png", 512, 512, hd_512)
