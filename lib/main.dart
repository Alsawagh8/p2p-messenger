import 'package:archive/archive.dart';
import 'call/call_engine.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'security_upgrade.dart';
import 'chunk_transfer.dart';
import 'pro_camera_screen.dart';
import 'app_i18n.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:share_plus/share_plus.dart';
import 'package:open_filex/open_filex.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'webrtc_call_screen.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;
import 'package:audioplayers/audioplayers.dart';
import 'package:ffi/ffi.dart';
import 'package:file_picker/file_picker.dart';
import 'package:gal/gal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:pro_image_editor/pro_image_editor.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

typedef _GenIdNative = ffi.Pointer<Utf8> Function();
typedef _GenIdDart = ffi.Pointer<Utf8> Function();
typedef _CryptoNative = ffi.Pointer<Utf8> Function(
    ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>);
typedef _CryptoDart = ffi.Pointer<Utf8> Function(
    ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>);
typedef _TwoStrNative = ffi.Pointer<Utf8> Function(
    ffi.Pointer<Utf8>, ffi.Pointer<Utf8>);
typedef _TwoStrDart = ffi.Pointer<Utf8> Function(
    ffi.Pointer<Utf8>, ffi.Pointer<Utf8>);
typedef _OneStrNative = ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>);
typedef _OneStrDart = ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>);
typedef _FreeNative = ffi.Void Function(ffi.Pointer<Utf8>);
typedef _FreeDart = void Function(ffi.Pointer<Utf8>);

class RustCryptoBridge {
  static RustCryptoBridge? _instance;
  late final _GenIdDart _genId;
  late final _CryptoDart _encrypt;
  late final _CryptoDart _decrypt;
  late final _OneStrDart _getIrohId;
  late final _TwoStrDart _startIrohNode;
  late final _TwoStrDart _sendIrohEnvelope;
  _CryptoDart? _sendIrohFileStream;
  late final _FreeDart _free;

  RustCryptoBridge._() {
    final lib = ffi.DynamicLibrary.open('libp2p_rust_core.so');
    _genId = lib.lookupFunction<_GenIdNative, _GenIdDart>('p2p_generate_identity');
    _encrypt = lib.lookupFunction<_CryptoNative, _CryptoDart>('p2p_encrypt_text');
    _decrypt = lib.lookupFunction<_CryptoNative, _CryptoDart>('p2p_decrypt_text');
    _getIrohId = lib.lookupFunction<_OneStrNative, _OneStrDart>('p2p_get_iroh_id');
    _startIrohNode = lib.lookupFunction<_TwoStrNative, _TwoStrDart>('p2p_start_iroh_node');
    _sendIrohEnvelope = lib.lookupFunction<_TwoStrNative, _TwoStrDart>('p2p_send_iroh_envelope');
    try { _sendIrohFileStream = lib.lookupFunction<_CryptoNative, _CryptoDart>('p2p_send_iroh_file_stream'); } catch (_) {}
    _free = lib.lookupFunction<_FreeNative, _FreeDart>('p2p_free_string');
  }


  factory RustCryptoBridge() => _instance ??= RustCryptoBridge._();

  Map<String, dynamic> generateIdentity() {
    final ptr = _genId();
    final str = ptr.toDartString();
    _free(ptr);
    return jsonDecode(str) as Map<String, dynamic>;
  }

  String getIrohId(String mySecretB64) {
    final p1 = mySecretB64.toNativeUtf8();
    try {
      final resPtr = _getIrohId(p1);
      final out = resPtr.toDartString();
      _free(resPtr);
      return out;
    } finally {
      calloc.free(p1);
    }
  }

  Map<String, dynamic> startIrohNode(String mySecretB64, String inboxDir) {
    final p1 = mySecretB64.toNativeUtf8();
    final p2 = inboxDir.toNativeUtf8();
    try {
      final resPtr = _startIrohNode(p1, p2);
      final out = resPtr.toDartString();
      _free(resPtr);
      return jsonDecode(out) as Map<String, dynamic>;
    } finally {
      calloc.free(p1);
      calloc.free(p2);
    }
  }

  Map<String, dynamic> sendIrohEnvelope(String peerIrohId, String envelopeJson) {
    final p1 = peerIrohId.toNativeUtf8();
    final p2 = envelopeJson.toNativeUtf8();
    try {
      final resPtr = _sendIrohEnvelope(p1, p2);
      final out = resPtr.toDartString();
      _free(resPtr);
      return jsonDecode(out) as Map<String, dynamic>;
    } finally {
      calloc.free(p1);
      calloc.free(p2);
    }
  }

  Map<String, dynamic> sendIrohFileStream(String peerIrohId, String headerJson, String filePath) {
    final fn = _sendIrohFileStream;
    if (fn == null) {
      return {'ok': false, 'error': 'stream_symbol_unavailable'};
    }
    final p1 = peerIrohId.toNativeUtf8();
    final p2 = headerJson.toNativeUtf8();
    final p3 = filePath.toNativeUtf8();
    try {
      final resPtr = fn(p1, p2, p3);
      final out = resPtr.toDartString();
      _free(resPtr);
      return jsonDecode(out) as Map<String, dynamic>;
    } finally {
      calloc.free(p1);
      calloc.free(p2);
      calloc.free(p3);
    }
  }

  String encryptText(String mySecretB64, String peerPublicB64, String plain) {
    final p1 = mySecretB64.toNativeUtf8();
    final p2 = peerPublicB64.toNativeUtf8();
    final p3 = plain.toNativeUtf8();
    try {
      final resPtr = _encrypt(p1, p2, p3);
      final out = resPtr.toDartString();
      _free(resPtr);
      return out;
    } finally {
      calloc.free(p1);
      calloc.free(p2);
      calloc.free(p3);
    }
  }

  String decryptText(String mySecretB64, String peerPublicB64, String packetJson) {
    final p1 = mySecretB64.toNativeUtf8();
    final p2 = peerPublicB64.toNativeUtf8();
    final p3 = packetJson.toNativeUtf8();
    try {
      final resPtr = _decrypt(p1, p2, p3);
      final out = resPtr.toDartString();
      _free(resPtr);
      return out;
    } finally {
      calloc.free(p1);
      calloc.free(p2);
      calloc.free(p3);
    }
  }
}

class PeerContact {
  final String nodeId;
  String name;
  String status;
  String avatarPath;
  final String publicKeyB64;
  String irohId;
  String lastIp;
  int port;
  int lastSeenMs;

  PeerContact({
    required this.nodeId,
    required this.name,
    this.status = '',
    this.avatarPath = '',
    required this.publicKeyB64,
    this.irohId = '',
    this.lastIp = '',
    this.port = 45889,
    this.lastSeenMs = 0,
  });

  bool get isOnline =>
      lastSeenMs > 0 &&
      (DateTime.now().millisecondsSinceEpoch - lastSeenMs) < 60000;

  String lastSeenLabel(bool ar) {
    if (isOnline) return tr('متصل', 'Online');
    if (lastSeenMs <= 0) return tr('غير متصل', 'Offline');
    final t12 = _format12Hour(lastSeenMs, ar);
    return '${tr('آخر ظهور', 'Last seen')} $t12';
  }

  Map<String, dynamic> toJson() => {
        'nodeId': nodeId,
        'name': name,
        'status': status,
        'avatarPath': avatarPath,
        'publicKeyB64': publicKeyB64,
        'irohId': irohId,
        'lastIp': lastIp,
        'port': port,
        'lastSeenMs': lastSeenMs,
      };

  factory PeerContact.fromJson(Map<String, dynamic> j) => PeerContact(
        nodeId: j['nodeId'] ?? '',
        name: j['name'] ?? 'جهاز',
        status: j['status'] ?? '',
        avatarPath: j['avatarPath'] ?? '',
        publicKeyB64: j['publicKeyB64'] ?? '',
        irohId: j['irohId'] ?? '',
        lastIp: j['lastIp'] ?? '',
        port: j['port'] ?? 45889,
        lastSeenMs: j['lastSeenMs'] ?? 0,
      );
}

class ChatMessage {
  final String id;
  final String peerNodeId;
  final bool isMe;
  final String text;
  final String? fileName;
  final String? filePath;
  final int timestampMs;
  bool sentToNet;
  bool delivered;
  String? reaction;

  ChatMessage({
    required this.id,
    required this.peerNodeId,
    required this.isMe,
    required this.text,
    this.fileName,
    this.filePath,
    required this.timestampMs,
    this.sentToNet = false,
    this.delivered = false,
    this.reaction,
  });

  bool get isImage {
    final n = (fileName ?? filePath ?? '').toLowerCase();
    return n.endsWith('.jpg') ||
        n.endsWith('.jpeg') ||
        n.endsWith('.png') ||
        n.endsWith('.webp') ||
        n.endsWith('.gif') ||
        n.endsWith('.heic') ||
        n.endsWith('.heif') ||
        n.startsWith('heic.');
  }

  bool get isAudio {
    final n = (fileName ?? filePath ?? '').toLowerCase();
    return n.endsWith('.m4a') ||
        n.endsWith('.aac') ||
        n.endsWith('.mp3') ||
        n.endsWith('.wav') ||
        n.endsWith('.ogg');
  }

  bool get isVideo {
    final n = (fileName ?? filePath ?? '').toLowerCase();
    return n.endsWith('.mp4') ||
        n.endsWith('.mov') ||
        n.endsWith('.mkv') ||
        n.endsWith('.webm') ||
        n.endsWith('.avi') ||
        n.endsWith('.3gp') ||
        n.endsWith('.m4v') ||
        n.endsWith('.flv') ||
        n.endsWith('.wmv') ||
        n.endsWith('.ts') ||
        n.endsWith('.mpeg') ||
        n.endsWith('.mpg');
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'peerNodeId': peerNodeId,
        'isMe': isMe,
        'text': text,
        'fileName': fileName,
        'filePath': filePath,
        'timestampMs': timestampMs,
        'delivered': delivered,
        if (reaction != null) 'reaction': reaction,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        id: j['id'] ?? '',
        peerNodeId: j['peerNodeId'] ?? '',
        isMe: j['isMe'] ?? false,
        text: j['text'] ?? '',
        fileName: j['fileName'],
        filePath: j['filePath'],
        timestampMs: j['timestampMs'] ?? 0,
        delivered: j['delivered'] ?? false,
      );
}


String _deriveWakeTopic(String nodeId) {
  final bytes = utf8.encode('p2p_direct_wake_v1:$nodeId');
  int h1 = 0x811c9dc5;
  int h2 = 0x1b873593;
  for (final b in bytes) {
    h1 ^= b;
    h1 = (h1 * 0x01000193) & 0xffffffff;
    h2 ^= (b + 17);
    h2 = (h2 * 0x85ebca6b) & 0xffffffff;
  }
  return 'p2pd_${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
}

Future<void> _sendLanWifiWakePing(String targetNodeId) async {
  // LAN UDP wake beacon
  try {
    final sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    sock.broadcastEnabled = true;
    final payload = utf8.encode('DIRECT_WAKE|$targetNodeId');
    sock.send(payload, InternetAddress('255.255.255.255'), 45888);
    sock.send(payload, InternetAddress('239.255.77.88'), 45888);
    sock.close();
  } catch (_) {}
}

Future<void> _sendAnonymousWakePing(String targetNodeId) async {
  unawaited(_sendLanWifiWakePing(targetNodeId));
  try {
    final topic = _deriveWakeTopic(targetNodeId);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    final req = await client.postUrl(Uri.https('ntfy.sh', topic));
    req.headers.set('Title', 'w');
    req.headers.set('Priority', 'high');
    req.write('wake');
    final resp = await req.close();
    await resp.drain();
    client.close();
  } catch (_) {}
}

String _format12Hour(int ms, bool ar) {
  final dt = DateTime.fromMillisecondsSinceEpoch(ms);
  final h24 = dt.hour;
  final h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
  final hh = h12.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  final period = h24 >= 12 ? (tr('م', 'PM')) : (tr('ص', 'AM'));
  return '$hh:$mm $period';
}


String? _bootErrorMsg;
final ValueNotifier<int> _messagesRevision = ValueNotifier<int>(0);

Map<String, dynamic> _bgStartIrohNode(List<String> args) {
  return RustCryptoBridge().startIrohNode(args[0], args[1]);
}

Map<String, dynamic> _bgSendIrohEnvelope(List<String> args) {
  return RustCryptoBridge().sendIrohEnvelope(args[0], args[1]);
}

Map<String, dynamic> _bgSendIrohFileStream(List<String> args) {
  return RustCryptoBridge().sendIrohFileStream(args[0], args[1], args[2]);
}

final Map<String, bool> _fileExistsMemo = {};
bool _fastFileExists(String? path) {
  if (path == null || path.isEmpty) return false;
  final cached = _fileExistsMemo[path];
  if (cached != null) return cached;
  final ok = File(path).existsSync();
  _fileExistsMemo[path] = ok;
  return ok;
}

final ValueNotifier<ThemeMode> _appThemeMode = ValueNotifier(ThemeMode.system);
final ValueNotifier<String> _appLangCode = ValueNotifier('system');

class CallLogItem {
  final String id;
  final String peerNodeId;
  final String peerName;
  final bool isVideo;
  final bool isIncoming;
  bool isMissed;
  final int timestampMs;

  CallLogItem({
    required this.id,
    required this.peerNodeId,
    required this.peerName,
    required this.isVideo,
    required this.isIncoming,
    this.isMissed = false,
    required this.timestampMs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'peerNodeId': peerNodeId,
        'peerName': peerName,
        'isVideo': isVideo,
        'isIncoming': isIncoming,
        'isMissed': isMissed,
        'timestampMs': timestampMs,
      };

  factory CallLogItem.fromJson(Map<String, dynamic> j) => CallLogItem(
        id: j['id'] ?? '',
        peerNodeId: j['peerNodeId'] ?? '',
        peerName: j['peerName'] ?? '',
        isVideo: j['isVideo'] == true,
        isIncoming: j['isIncoming'] == true,
        isMissed: j['isMissed'] == true,
        timestampMs: j['timestampMs'] ?? 0,
      );
}

class DirectDiagLog {
  DirectDiagLog._();
  static final DirectDiagLog instance = DirectDiagLog._();
  static const int _maxLines = 250;
  final List<String> _lines = <String>[];
  File? _file;
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    _ready = true;
    try {
      final dir = await getApplicationDocumentsDirectory();
      _file = File('${dir.path}/direct_diag.log');
      if (await _file!.exists()) {
        final raw = await _file!.readAsLines();
        _lines.addAll(raw.length > _maxLines ? raw.sublist(raw.length - _maxLines) : raw);
      }
    } catch (_) {}
  }

  void log(String tag, String msg) {
    final now = DateTime.now();
    final ts = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}.${now.millisecond.toString().padLeft(3, '0')}';
    final line = '[$ts] [$tag] $msg';
    _lines.add(line);
    if (_lines.length > _maxLines) {
      _lines.removeRange(0, _lines.length - _maxLines);
    }
    try {
      _file?.writeAsString('${_lines.join('\n')}\n', flush: false);
    } catch (_) {}
  }

  String dump() => _lines.isEmpty ? 'No diagnostic logs recorded yet.' : _lines.reversed.join('\n');

  Future<void> clear() async {
    _lines.clear();
    try {
      if (_file != null && await _file!.exists()) {
        await _file!.writeAsString('');
      }
    } catch (_) {}
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DirectDiagLog.instance.init();
  FlutterError.onError = (FlutterErrorDetails details) {
    DirectDiagLog.instance.log('FLUTTER_ERR', '${details.exceptionAsString()}');
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    DirectDiagLog.instance.log('DART_ERR', '$error');
    return true;
  };
  DirectDiagLog.instance.log('APP', 'App started (v7.0.2_306)');
  try {
    final p = await SharedPreferences.getInstance();
    final tm = p.getString('theme_mode') ?? (p.getBool('dark_mode') == true ? 'dark' : 'system');
    if (tm == 'dark') _appThemeMode.value = ThemeMode.dark;
    else if (tm == 'light') _appThemeMode.value = ThemeMode.light;
    else _appThemeMode.value = ThemeMode.system;
    _appLangCode.value = p.getString('app_lang_code') ?? 'system';
  } catch (_) {}
  ErrorWidget.builder = (FlutterErrorDetails details) {
    final msg = details.exceptionAsString();
    return Material(
      color: const Color(0xFFF7F8FA),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Text(
              'UI Error:\n' + msg,
              style: const TextStyle(color: Colors.red, fontSize: 13),
            ),
          ),
        ),
      ),
    );
  };
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    _bootErrorMsg ??= details.exceptionAsString();
  };
  runApp(const P2PMessengerApp());
}

class P2PMessengerApp extends StatelessWidget {
  const P2PMessengerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: _appLangCode,
      builder: (_, langCode, __) {
        appActiveLangCode.value = langCode;
        final activeCode = resolveActiveLangCode();
        final isAr = activeCode == 'ar';
        return ValueListenableBuilder<ThemeMode>(
      valueListenable: _appThemeMode,
      builder: (_, mode, __) => MaterialApp(
      themeMode: mode,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3B82F6), brightness: Brightness.dark, surface: Colors.black),
        scaffoldBackgroundColor: Colors.black,
        canvasColor: Colors.black,
        appBarTheme: const AppBarTheme(backgroundColor: Colors.black, foregroundColor: Colors.white, surfaceTintColor: Colors.transparent, elevation: 0),
        navigationBarTheme: const NavigationBarThemeData(backgroundColor: Colors.black, indicatorColor: Color(0xFF1E3A8A)),
        cardTheme: CardThemeData(color: const Color(0xFF121212), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFF262626), width: 1))),
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black)),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(backgroundColor: Colors.white, foregroundColor: Colors.black),
      ),
      debugShowCheckedModeBanner: false,
      title: 'Direct',
      locale: Locale(activeCode),
      supportedLocales: const [
        Locale('ar'), Locale('en'), Locale('fr'), Locale('es'), Locale('de'),
        Locale('tr'), Locale('ru'), Locale('zh'), Locale('ja'), Locale('ko'),
        Locale('hi'), Locale('ur'), Locale('id'), Locale('fa'), Locale('pt'), Locale('it'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        brightness: Brightness.light,
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F172A),
          brightness: Brightness.light,
          surface: const Color(0xFFF7F8FA),
        ),
        scaffoldBackgroundColor: const Color(0xFFF7F8FA),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF7F8FA),
          foregroundColor: Color(0xFF0F172A),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0.5,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE5E7EB), width: 1),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0F172A), foregroundColor: Colors.white)),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(backgroundColor: const Color(0xFF0F172A), foregroundColor: Colors.white),
      ),
      home: Directionality(
        textDirection: isRtlLang(activeCode) ? TextDirection.rtl : TextDirection.ltr,
        child: HomeHubScreen(isArabic: isAr),
      ),
    ),
    );
      },
    );
  }
}

class HomeHubScreen extends StatefulWidget {
  final bool isArabic;
  const HomeHubScreen({super.key, required this.isArabic});

  @override
  State<HomeHubScreen> createState() => _HomeHubScreenState();
}

bool _isQuietHoursActive(String range) {
  if (range.isEmpty || !range.contains('-')) return false;
  try {
    final parts = range.split('-');
    final s = parts[0].split(':');
    final e = parts[1].split(':');
    final startMin = int.parse(s[0]) * 60 + int.parse(s[1]);
    final endMin = int.parse(e[0]) * 60 + int.parse(e[1]);
    final now = DateTime.now();
    final curMin = now.hour * 60 + now.minute;
    if (startMin == endMin) return false;
    if (startMin < endMin) {
      return curMin >= startMin && curMin < endMin;
    } else {
      return curMin >= startMin || curMin < endMin;
    }
  } catch (_) {
    return false;
  }
}

Future<void> _showCenterStatusOverlay(BuildContext context, {required bool success, required String message}) async {
  if (!context.mounted) return;
  bool closed = false;
  Future.delayed(Duration(milliseconds: success ? 2400 : 3200), () {
    if (!closed && context.mounted && Navigator.of(context, rootNavigator: true).canPop()) {
      closed = true;
      Navigator.of(context, rootNavigator: true).pop();
    }
  });
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: success ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
              child: Icon(
                success ? Icons.check_circle_rounded : Icons.qr_code_scanner_rounded,
                color: success ? const Color(0xFF16A34A) : Colors.redAccent,
                size: 34,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, height: 1.4),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () {
                  if (!closed) {
                    closed = true;
                    Navigator.of(ctx).pop();
                  }
                },
                child: Text(tr('إغلاق', 'Close')),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  closed = true;
}

final ValueNotifier<bool> _warmBeigeBubbleTheme = ValueNotifier<bool>(true);

class _RichLinkPreviewCard extends StatefulWidget {
  final String url;
  final bool isMe;
  final bool isArabic;
  const _RichLinkPreviewCard({required this.url, required this.isMe, required this.isArabic});

  @override
  State<_RichLinkPreviewCard> createState() => _RichLinkPreviewCardState();
}

class _RichLinkPreviewCardState extends State<_RichLinkPreviewCard> {
  static final Map<String, Map<String, String>> _cache = {};
  Map<String, String>? _meta;

  @override
  void initState() {
    super.initState();
    _loadMeta();
  }

  static String _toHttps(String rawUrl) {
    final s = rawUrl.trim();
    if (s.startsWith('http://')) return 'https://${s.substring(7)}';
    return s;
  }

  Future<void> _loadMeta() async {
    final safeUrl = _toHttps(widget.url);
    if (_cache.containsKey(safeUrl)) {
      if (mounted) setState(() => _meta = _cache[safeUrl]);
      return;
    }
    final uri = Uri.tryParse(safeUrl);
    final host = (uri?.host ?? '').toLowerCase().replaceFirst('www.', '');
    String title = host;
    String desc = safeUrl;
    String thumb = '';
    String badgeType = 'web';

    if (host.contains('mega.nz') || host.contains('mega.io')) {
      badgeType = 'cloud';
      title = 'MEGA Cloud Storage';
      desc = widget.isArabic ? 'ملف أو مجلد مشترك على MEGA' : 'Shared file or folder on MEGA';
    } else if (host.contains('google.com') || host.contains('google.com')) {
      badgeType = 'cloud';
      title = 'Google Drive';
      desc = widget.isArabic ? 'ملف مشترك على Google Drive' : 'Shared item on Google Drive';
    } else if (host.contains('apple.com') || host.contains('icloud.com')) {
      badgeType = 'cloud';
      title = 'Apple / iCloud';
      desc = widget.isArabic ? 'محتوى مشترك من Apple' : 'Shared Apple link';
    } else if (host.contains('snapchat.com')) {
      badgeType = 'web';
      title = 'Snapchat';
      desc = widget.isArabic ? 'مشاركة سناب شات' : 'Snapchat share';
    } else if (host.contains('instagram.com')) {
      badgeType = 'web';
      title = 'Instagram';
      desc = widget.isArabic ? 'منشور إنستغرام' : 'Instagram post';
    } else if (host.contains('x.com') || host.contains('twitter.com')) {
      badgeType = 'web';
      title = 'X (Twitter)';
      desc = widget.isArabic ? 'منشور على منصة X' : 'Post on X';
    } else if (host.contains('dropbox.com') || host.contains('live.com') || host.contains('1drv.ms')) {
      badgeType = 'cloud';
      title = host.toUpperCase();
      desc = widget.isArabic ? 'رابط تخزين سحابي' : 'Cloud storage link';
    } else if (host.contains('bank') || host.contains('kfh.com') || host.contains('nbk.com') || host.contains('boubyan') || host.contains('gulibank') || host.contains('cbk.com') || host.contains('abk') || host.contains('burgan') || host.contains('warba') || host.contains('alrajhi') || host.contains('alahli')) {
      badgeType = 'bank';
      title = host.toUpperCase();
      desc = widget.isArabic ? 'بوابة مصرفية / رابط دفع إلكتروني' : 'Banking / Payment Portal';
    } else if (host.contains('youtube.com') || host.contains('youtu.be')) {
      badgeType = 'youtube';
      String vid = '';
      if (host.contains('youtu.be') && (uri?.pathSegments.isNotEmpty ?? false)) {
        vid = uri!.pathSegments.first;
      } else {
        vid = uri?.queryParameters['v'] ?? '';
        if (vid.isEmpty && (uri?.pathSegments.length ?? 0) >= 2 && (uri!.pathSegments[0] == 'shorts' || uri.pathSegments[0] == 'live' || uri.pathSegments[0] == 'embed')) {
          vid = uri.pathSegments[1];
        }
      }
      if (vid.isNotEmpty) {
        thumb = 'https://ytimg.com';
      }
      title = 'YouTube';
      desc = widget.isArabic ? 'فيديو يوتيوب' : 'YouTube Video';
    }

    final initial = {'title': title, 'desc': desc, 'thumb': thumb, 'badge': badgeType, 'host': host};
    _cache[safeUrl] = initial;
    if (mounted) setState(() => _meta = initial);

    if (badgeType == 'youtube') {
      try {
        final oembedUrl = Uri.parse('https://youtube.com{Uri.encodeComponent(safeUrl)}&format=json');
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
        final req = await client.getUrl(oembedUrl);
        final resp = await req.close().timeout(const Duration(seconds: 5));
        if (resp.statusCode == 200) {
          final body = await resp.transform(utf8.decoder).join();
          final j = jsonDecode(body) as Map<String, dynamic>;
          final ytTitle = (j['title'] ?? '').toString().trim();
          final ytAuthor = (j['author_name'] ?? '').toString().trim();
          final ytThumb = _toHttps((j['thumbnail_url'] ?? '').toString());
          final updated = {
            'title': ytTitle.isNotEmpty ? ytTitle : title,
            'desc': ytAuthor.isNotEmpty ? ytAuthor : desc,
            'thumb': ytThumb.isNotEmpty ? ytThumb : thumb,
            'badge': badgeType,
            'host': host,
          };
          _cache[safeUrl] = updated;
          if (mounted) setState(() => _meta = updated);
        }
        client.close();
      } catch (_) {}
      return;
    }

    if (uri != null && uri.scheme == 'https') {
      try {
        final fetchUri = (host.contains('x.com') || host.contains('twitter.com'))
            ? Uri.parse('https://fxtwitter.com${uri.path}')
            : uri;
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
        final req = await client.getUrl(fetchUri);
        req.headers.set('User-Agent', 'Mozilla/5.0 (compatible; DirectPreview/1.0)');
        final resp = await req.close().timeout(const Duration(seconds: 5));
        if (resp.statusCode == 200) {
          final chunks = <int>[];
          await for (final c in resp) {
            chunks.addAll(c);
            if (chunks.length > 65536) break;
          }
          final rawText = utf8.decode(chunks, allowMalformed: true);
          String ogImg = '';
          String ogTitle = '';
          String ogDesc = '';
          if (fetchUri.host.contains('fxtwitter.com')) {
            try {
              final j = jsonDecode(rawText) as Map<String, dynamic>;
              final tw = (j['tweet'] is Map) ? j['tweet'] as Map : const {};
              ogTitle = (tw['author'] is Map ? (tw['author']['name'] ?? '') : '').toString();
              ogDesc = (tw['text'] ?? '').toString();
              final photos = (tw['media'] is Map && tw['media']['photos'] is List) ? tw['media']['photos'] as List : const [];
              if (photos.isNotEmpty && photos.first is Map) {
                ogImg = _toHttps((photos.first['url'] ?? '').toString());
              }
            } catch (_) {}
          } else {
            final mImg = RegExp(r"""<meta[^>]+(?:property|name)=["']og:image["'][^>]+content=["']([^"']+)["']""", caseSensitive: false).firstMatch(rawText)
                ?? RegExp(r"""<meta[^>]+content=["']([^"']+)["'][^>]+(?:property|name)=["']og:image["']""", caseSensitive: false).firstMatch(rawText);
            final mTitle = RegExp(r"""<meta[^>]+(?:property|name)=["']og:title["'][^>]+content=["']([^"']+)["']""", caseSensitive: false).firstMatch(rawText)
                ?? RegExp(r"""<title[^>]*>([^<]+)</title>""", caseSensitive: false).firstMatch(rawText);
            final mDesc = RegExp(r"""<meta[^>]+(?:property|name)=["']og:description["'][^>]+content=["']([^"']+)["']""", caseSensitive: false).firstMatch(rawText);
            if (mImg != null) ogImg = _toHttps(mImg.group(1) ?? '');
            if (mTitle != null) ogTitle = (mTitle.group(1) ?? '').trim();
            if (mDesc != null) ogDesc = (mDesc.group(1) ?? '').trim();
          }
          if (ogImg.isNotEmpty || ogTitle.isNotEmpty) {
            final updated = {
              'title': ogTitle.isNotEmpty ? ogTitle : title,
              'desc': ogDesc.isNotEmpty ? ogDesc : desc,
              'thumb': ogImg.startsWith('https://') ? ogImg : thumb,
              'badge': badgeType,
              'host': host,
            };
            _cache[safeUrl] = updated;
            if (mounted) setState(() => _meta = updated);
          }
        }
        client.close();
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _meta;
    if (m == null) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final badge = m['badge'] ?? 'web';
    final thumb = m['thumb'] ?? '';
    IconData badgeIcon = Icons.language_rounded;
    Color badgeBg = const Color(0xFF475569);
    if (badge == 'cloud') {
      badgeIcon = Icons.cloud_done_rounded;
      badgeBg = const Color(0xFFDC2626);
    } else if (badge == 'bank') {
      badgeIcon = Icons.account_balance_rounded;
      badgeBg = const Color(0xFF0F766E);
    } else if (badge == 'youtube') {
      badgeIcon = Icons.play_circle_fill_rounded;
      badgeBg = const Color(0xFFEF4444);
    }

    return GestureDetector(
      onTap: () async {
        try {
          await AndroidIntent(action: 'android.intent.action.VIEW', data: widget.url).launch();
        } catch (_) {}
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(
          color: isDark ? Colors.black26 : Colors.black.withValues(alpha: 0.045),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (thumb.isNotEmpty)
              Image.network(
                thumb,
                width: double.infinity,
                height: 148,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            Padding(
              padding: const EdgeInsets.all(9),
              child: Row(
                children: [
                  if (thumb.isEmpty) ...[
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(badgeIcon, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          m['title'] ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          m['desc'] ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white70 : const Color(0xFF475569),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          m['host'] ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white54 : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypingDotsBubble extends StatefulWidget {
  final String? senderName;
  final String? label;
  const _TypingDotsBubble({this.senderName, this.label});

  @override
  State<_TypingDotsBubble> createState() => _TypingDotsBubbleState();
}

class _TypingDotsBubbleState extends State<_TypingDotsBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dotColor = isDark ? Colors.white70 : const Color(0xFF475569);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsetsDirectional.fromSTEB(14, 4, 14, 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
          borderRadius: const BorderRadiusDirectional.only(
            topStart: Radius.circular(18),
            topEnd: Radius.circular(18),
            bottomEnd: Radius.circular(18),
            bottomStart: Radius.circular(4),
          ),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (((widget.senderName ?? widget.label) ?? '').isNotEmpty) ...[
              Text(
                (widget.senderName ?? widget.label)!,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: dotColor),
              ),
              const SizedBox(width: 6),
            ],
            AnimatedBuilder(
              animation: _ctrl,
              builder: (_, __) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(3, (i) {
                    final phase = ((_ctrl.value * 3.0) - i) % 3.0;
                    final active = phase >= 0.0 && phase < 1.0;
                    final dy = active ? -3.5 * (1.0 - (phase - 0.5).abs() * 2.0) : 0.0;
                    return Transform.translate(
                      offset: Offset(0, dy),
                      child: Container(
                        width: 7,
                        height: 7,
                        margin: const EdgeInsets.symmetric(horizontal: 2.2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: dotColor.withValues(alpha: active ? 1.0 : 0.45),
                        ),
                      ),
                    );
                  }),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

Color _adaptiveInk(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF0F172A);

class _HomeHubScreenState extends State<HomeHubScreen> with WidgetsBindingObserver {
  static const int discoveryPort = 45888;
  static const int messagePort = 45889;
  static const _deepLinkChannel = MethodChannel('p2p_direct/deeplink');

  RustCryptoBridge? _cryptoInstance;
  String? _rustLoadError;
  RustCryptoBridge get _crypto {
    if (_cryptoInstance != null) return _cryptoInstance!;
    try {
      _cryptoInstance = RustCryptoBridge();
      return _cryptoInstance!;
    } catch (e) {
      _rustLoadError = e.toString();
      rethrow;
    }
  }
  final _notifications = FlutterLocalNotificationsPlugin();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _statusCtrl;

  int _tabIndex = 0;
  String _myNodeId = '';
  String _myPublicKey = '';
  String _mySecretKey = '';
  String _myIrohId = '';
  String _irohStatusMsg = 'Starting Iroh...';
  String _lastSendErr = '';
  String _myName = '';
  String _myStatus = '';
  String _myAvatarPath = '';
  int _myProfileVer = 0;
  final Map<String, int> _peerProfileVers = {};
  final Map<String, int> _lastReactionTs = {};
  final Set<String> _deletedMsgIds = {};
  final List<Map<String, dynamic>> _pendingReactions = [];
  String _localIp = '';
  String? _activeChatPeerId;
  String? _tabletSelectedPeerId;

  final Map<String, PeerContact> _contacts = {};
  final List<ChatMessage> _messages = [];
  final List<CallLogItem> _callLogs = [];
  final Map<String, int> _disappearHours = {};
  final Map<String, String> _groupAdmins = {};
  final Map<String, Set<String>> _groupPendingInvites = {};
  final Map<String, bool> _groupLocked = {};
  final Map<String, String> _groupQuietHours = {};

  RawDatagramSocket? _udpSocket;
  ServerSocket? _tcpServer;
  Timer? _privatePingTimer;
  Timer? _flushTimer;

  bool get ar {
    final code = _appLangCode.value;
    if (code == 'system') return widget.isArabic;
    return code == 'ar';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _nameCtrl = TextEditingController();
    _statusCtrl = TextEditingController();
    _initNotifications();
    _pendingMsgSweepTimer?.cancel();
    _pendingMsgSweepTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final beforeCnt = _activeGroupCalls.length;
      _activeGroupCalls.removeWhere((_, v) => (nowMs - ((v['seenMs'] as num?)?.toInt() ?? 0)) > 10000);
      if (_activeGroupCalls.length != beforeCnt) {
        _messagesRevision.value++;
        if (mounted) setState(() {});
      }
      unawaited(_flushPendingMessages());
      for (final gEntry in _contacts.values.where((c) => c.nodeId.startsWith('GRP_') && _groupAdmins[c.nodeId] == _myNodeId)) {
        final lck = _groupLocked[gEntry.nodeId] ?? false;
        final qh = _groupQuietHours[gEntry.nodeId] ?? '';
        if (lck || qh.isNotEmpty) {
          for (final mid in gEntry.irohId.split(',').where((e) => e.isNotEmpty)) {
            final mp2 = _contacts[mid];
            if (mp2 != null && (nowMs - mp2.lastSeenMs) < 120000) {
              unawaited(_sendControlSignal(mp2, 'GRP_SETTINGS', {
                'groupId': gEntry.nodeId,
                'locked': lck,
                'quietHours': qh,
              }));
            }
          }
        }
      }
    });
    Future.delayed(const Duration(seconds: 20), () async {
      if (!mounted) return;
      try {
        final p = await SharedPreferences.getInstance();
        if (!(p.getBool('fixed_599_rotation_once') ?? false)) {
          await p.setBool('fixed_599_rotation_once', true);
        }
        _autoCompressEnabled = p.getBool('auto_compress_enabled') ?? true;
        _compressSchedule = p.getString('compress_schedule') ?? 'threshold_1_5gb';
        _lastAutoCompressMs = p.getInt('last_auto_compress_ms') ?? 0;
        _totalCompressedSavedBytes = p.getInt('total_compressed_saved_bytes') ?? 0;
        if (!_autoCompressEnabled) return;
        final now = DateTime.now().millisecondsSinceEpoch;
        bool shouldRun = false;
        if (_compressSchedule == 'weekly' && (now - _lastAutoCompressMs) > 7 * 86400000) shouldRun = true;
        else if (_compressSchedule == 'monthly' && (now - _lastAutoCompressMs) > 30 * 86400000) shouldRun = true;
        else {
          final used = await _calculateAppStorageBytes();
          if (used > 4096 * 1024 * 1024) shouldRun = true;
        }
        if (shouldRun) unawaited(_runUltraStorageCompression(isScheduled: true));
      } catch (_) {}
    });
    DirectCallEngine.instance.onDeclineWaiting = () {
      final w = DirectCallEngine.instance.waitingCall;
      DirectCallEngine.instance.dismissWaitingCall();
      if (w == null) return;
      final wp = _contacts[w.fromId];
      if (wp != null) {
        if (w.isGroup) {
          unawaited(_sendControlSignal(wp, 'GRP_CALL_LEAVE', {'roomId': w.roomId}));
        } else {
          unawaited(_sendControlSignal(wp, 'CALL_END', {'reason': 'declined'}));
        }
      }
    };
    DirectCallEngine.instance.onAcceptWaitingEndCurrent = () {
      final w = DirectCallEngine.instance.waitingCall;
      DirectCallEngine.instance.dismissWaitingCall();
      if (w == null) return;
      Future.delayed(const Duration(milliseconds: 350), () {
        if (!mounted) return;
        if (w.isGroup) {
          _handleGroupWebRtcSignal('GRP_CALL_RING', w.fromId, w.fromName, w.rawPayload);
        } else {
          _handleWebRtcSignal('CALL_OFFER', w.fromId, w.fromName, w.rawPayload);
        }
      });
    };
    DirectCallEngine.instance.onAcceptWaitingWithHold = () {
      final w = DirectCallEngine.instance.waitingCall;
      DirectCallEngine.instance.dismissWaitingCall();
      if (w == null) return;
      WebRtcCallBus.instance.isScreenOpen = false;
      GroupCallBus.instance.isScreenOpen = false;
      Future.delayed(const Duration(milliseconds: 200), () {
        if (!mounted) return;
        if (w.isGroup) {
          _handleGroupWebRtcSignal('GRP_CALL_RING', w.fromId, w.fromName, w.rawPayload);
        } else {
          _handleWebRtcSignal('CALL_OFFER', w.fromId, w.fromName, w.rawPayload);
        }
      });
    };
    _initNode().then((_) {
      _initDeepLinks();
      if (mounted) unawaited(_runImmediateStartupSync());
    });
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    final link = routeInformation.uri.toString();
    if (link.startsWith('p2pdirect://')) {
      unawaited(_processInviteString(link));
      return true;
    }
    return false;
  }

  Timer? _outboxFlushTimer;
  bool _outboxFlushing = false;
  int _outboxCycleCount = 0;

  void _ensureOutboxFlushTimer() {
    if (!_unreadLoadedOnce) {
      _unreadLoadedOnce = true;
      unawaited(_loadUnreadAndBadgeState());
    }
    _outboxFlushTimer ??= Timer.periodic(const Duration(seconds: 18), (_) => unawaited(_flushPendingOutboxNow()));
  }

  Future<void> _flushPendingOutboxNow() async {
    if (_outboxFlushing || _messages.isEmpty) return;
    _outboxFlushing = true;
    try {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final pending = _messages.where((m) => m.isMe && !m.delivered && (nowMs - m.timestampMs) < 604800000).toList();
      if (pending.isEmpty) return;
      _outboxCycleCount++;
      if (_outboxCycleCount % 2 == 1) {
        await _startIrohInternetEngine();
      }
      bool anyChanged = false;
      for (final msg in pending) {
        final peer = _contacts[msg.peerNodeId];
        if (peer == null) continue;
        if (peer.nodeId.startsWith('GRP_')) {
          for (final mid in peer.irohId.split(',').where((e) => e.isNotEmpty)) {
            unawaited(_sendAnonymousWakePing(mid));
          }
        } else {
          unawaited(_sendAnonymousWakePing(peer.nodeId));
        }
        final ok = await _transmitMessage(peer, msg);
        if (ok && !msg.sentToNet) {
          msg.sentToNet = true;
          anyChanged = true;
        }
      }
      if (anyChanged) {
        await _saveLocalData();
        _messagesRevision.value++;
        if (mounted) setState(() {});
      }
    } catch (_) {
    } finally {
      _outboxFlushing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appIsInForeground = (state == AppLifecycleState.resumed);
    _ensureOutboxFlushTimer();
    if (state == AppLifecycleState.resumed) {
      Future.delayed(const Duration(milliseconds: 300), () { if (mounted) unawaited(_startIrohInternetEngine()); });
      unawaited(_flushPendingOutboxNow());
    }
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      if (_myNodeId.isNotEmpty) {
        unawaited(_nativeCh.invokeMethod('startWakeListener', {'topic': _deriveWakeTopic(_myNodeId)}));
      }
      unawaited(_startIrohInternetEngine());
      for (final c in _contacts.values) {
        if (!c.nodeId.startsWith('GRP_')) {
          unawaited(_sendControlSignal(c, 'AWAY', {}));
        }
      }
    }
    if (state == AppLifecycleState.resumed) {
      _reloadFromPrefsIfNeeded();
      _broadcastEncryptedPresence();
      _irohPollStarted = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_runImmediateStartupSync());
      });
      unawaited(_startIrohInternetEngine());
      unawaited(_flushPendingMessages());
      unawaited(_flushPendingReactions());
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          _flushPendingMessages();
          _flushPendingReactions();
        }
      });
      for (final peer in _contacts.values) {
        unawaited(_sendHandshakeToPeer(peer));
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _privatePingTimer?.cancel();
    _flushTimer?.cancel();
    _udpSocket?.close();
    _tcpServer?.close();
    _nameCtrl.dispose();
    _statusCtrl.dispose();
    super.dispose();
  }

  Future<void> _reloadFromPrefsIfNeeded() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('user_bg_enabled') ?? false) _bgUnrestricted = true;
    await prefs.reload();
    bool changed = false;
    final contactsRaw = prefs.getString('contacts_json');
    if (contactsRaw != null && contactsRaw.isNotEmpty) {
      for (final item in (jsonDecode(contactsRaw) as List)) {
        final c = PeerContact.fromJson(item as Map<String, dynamic>);
        final existing = _contacts[c.nodeId];
        if (existing == null) {
          _contacts[c.nodeId] = c;
          changed = true;
        } else {
          if (c.lastSeenMs > existing.lastSeenMs) {
            existing.lastSeenMs = c.lastSeenMs;
            changed = true;
          }
          if (c.lastIp.isNotEmpty && c.lastIp != existing.lastIp) {
            existing.lastIp = c.lastIp;
            changed = true;
          }
          if (c.irohId.isNotEmpty && c.irohId != existing.irohId) {
            existing.irohId = c.irohId;
            changed = true;
          }
          if (c.avatarPath.isNotEmpty && c.avatarPath != existing.avatarPath) {
            existing.avatarPath = c.avatarPath;
            changed = true;
          }
          if (c.name.isNotEmpty && c.name != existing.name) {
            existing.name = c.name;
            changed = true;
          }
          if (c.status.isNotEmpty && c.status != existing.status) {
            existing.status = c.status;
            changed = true;
          }
        }
      }
    }
    final rawGrpDel = prefs.getString('grp_delivered_v1');
    if (rawGrpDel != null && rawGrpDel.isNotEmpty) {
      try {
        final mMap = jsonDecode(rawGrpDel) as Map<String, dynamic>;
        for (final e in mMap.entries) {
          if (e.value is List) {
            _groupDeliveredMembers[e.key] = (e.value as List).map((x) => x.toString()).toSet();
          }
        }
      } catch (_) {}
    }
    final msgsRaw = prefs.getString('messages_json');
    if (msgsRaw != null && msgsRaw.isNotEmpty) {
      final list = (jsonDecode(msgsRaw) as List)
          .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
          .where((m) =>
              !m.text.startsWith('candidate:') &&
              !m.text.startsWith('{"candidate"') &&
              !m.text.startsWith('v=0'))
          .toList();
      for (final m in list) {
        final idx = _messages.indexWhere((x) => x.id == m.id);
        if (idx < 0) {
          _messages.add(m);
          changed = true;
        } else {
          if (m.reaction != _messages[idx].reaction && m.reaction != null) {
            _messages[idx].reaction = m.reaction;
            changed = true;
          }
          if (m.delivered && !_messages[idx].delivered) {
            _messages[idx].delivered = true;
            changed = true;
          }
        }
      }
    }
    if (changed && mounted) setState(() {});
  }

  Future<void> _initDeepLinks() async {
    _nativeCh.setMethodCallHandler((call) async {
      if (call.method == 'onWakePing') {
        unawaited(_drainIrohInboxNow());
      }
    });
    _deepLinkChannel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedPayload' && call.arguments is Map) {
        final m = Map<String, dynamic>.from(call.arguments as Map);
        final sharedText = (m['text'] ?? '').toString();
        final sharedPath = (m['path'] ?? '').toString();
        final sharedName = (m['name'] ?? '').toString();
        if ((sharedText.isNotEmpty || sharedPath.isNotEmpty) && mounted && _contacts.isNotEmpty) {
          showModalBottomSheet(
            context: context,
            builder: (ctx) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(tr('إرسال المشاركة إلى:', 'Send shared item to:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                  ..._contacts.values.map((peer) => ListTile(
                    leading: Icon(Icons.person_rounded, color: _adaptiveInk(context)),
                    title: Text(peer.name),
                    onTap: () {
                      Navigator.pop(ctx);
                      _sendMessageToPeer(peer, sharedText, fileName: sharedName.isEmpty ? null : sharedName, filePath: sharedPath.isEmpty ? null : sharedPath);
                    },
                  )),
                ],
              ),
            ),
          );
        }
        return;
      }
      if (call.method == 'onLink' && call.arguments is String) {
        final ok = await _processInviteString(call.arguments as String);
        if (ok && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('✅ تمت إضافة جهة الاتصال بنجاح!', '✅ Contact added!')),
          ));
        }
      }
    });
    try {
      final initial = await _deepLinkChannel.invokeMethod<String>('getInitialLink');
      if (initial != null && initial.isNotEmpty) {
        await _processInviteString(initial);
      }
    } catch (_) {}
  }

  int _missedCallsCount = 0;
  bool _currentCallIsIncoming = false;
  PeerContact? _incomingCallerPeer;
  final Set<int> _activeMissedNotifIds = {};

  Future<void> _initNotifications() async {
    const initSettings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'));
    await _notifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (resp) {
        if (resp.actionId == 'decline_call') {
          _stopIncomingCallRingLoop();
          final caller = _incomingCallerPeer;
          if (caller != null) {
            unawaited(_sendControlSignal(caller, 'CALL_END', {'reason': 'declined'}));
          }
          WebRtcCallBus.pendingAction = 'decline';
          WebRtcCallBus.instance.onDeclineFromBanner?.call();
          GroupCallBus.pendingAction = 'decline';
          GroupCallBus.instance.onDeclineFromBanner?.call();
        } else if (resp.actionId == 'answer_call') {
          _stopIncomingCallRingLoop();
          WebRtcCallBus.pendingAction = 'answer';
          WebRtcCallBus.instance.onAnswerFromBanner?.call();
          GroupCallBus.pendingAction = 'answer';
          GroupCallBus.instance.onAnswerFromBanner?.call();
        }
      },
    );
    try {
      await _notifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {}
    try {
      await [Permission.microphone, Permission.camera].request();
    } catch (_) {}
    try {
      await Permission.ignoreBatteryOptimizations.request();
    } catch (_) {}
    try {
      final allowed = await _nativeCh.invokeMethod<bool>('canUseFullScreenIntent') ?? true;
      if (!allowed && mounted) {
        {
          if (mounted) {
            await showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (ctx) => PopScope(
                canPop: false,
                child: AlertDialog(
                  backgroundColor: const Color(0xFF131D29),
                  title: Text(
                    tr('إذن إشعارات الشاشة الكاملة', 'Full-Screen Call Permission'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  content: Text(
                    tr(
                      'لظهور شاشة المكالمات الواردة والرد عليها مباشرةً والهاتف مقفل، يرجى السماح وتفعيل (إشعارات ملء الشاشة) للتطبيق.',
                      'To show incoming calls over the lock screen, please allow and enable Full-Screen Notifications for Direct.',
                    ),
                    style: const TextStyle(color: Colors.white70, fontSize: 13.5),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(tr('رفض', 'Decline'), style: const TextStyle(color: Colors.redAccent)),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                      onPressed: () {
                        Navigator.pop(ctx);
                        unawaited(_nativeCh.invokeMethod('openFullScreenIntentSettings'));
                      },
                      child: Text(tr('سماح والانتقال للتفعيل', 'Allow & Enable')),
                    ),
                  ],
                ),
              ),
            );
          }
        }
      }
    } catch (_) {}
  }

  int _peerNotifId(String peerNodeId) => peerNodeId.hashCode & 0x7fffffff;

  Future<void> _showIncomingNotification(
      String peerNodeId, String senderName, String body) async {
    try {
      await _nativeCh.invokeMethod('showNativeMessageNotification', {
        'id': _peerNotifId(peerNodeId),
        'title': senderName,
        'body': body,
      });
    } catch (_) {}
    final badgeTotal = _totalUnreadBadgeCount > 0 ? _totalUnreadBadgeCount : 1;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'p2p_messages_channel',
        'Direct P2P Messages',
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
        channelShowBadge: true,
        number: badgeTotal,
      ),
    );
    await _notifications.show(_peerNotifId(peerNodeId), senderName, body, details);
  }

  void _stopIncomingCallRingLoop() {
    unawaited(_notifications.cancel(8810));
    try {
      unawaited(_nativeCh.invokeMethod('stopSystemRingtone'));
    } catch (_) {}
  }

  Future<void> _showIncomingCallNotification(String callerName, bool isVideo) async {
    final ar = widget.isArabic;
    try {
      unawaited(_nativeCh.invokeMethod('startSystemRingtone'));
    } catch (_) {}
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'p2p_calls_silent_v9',
        'Direct Incoming Calls',
        importance: Importance.max,
        priority: Priority.max,
        onlyAlertOnce: true,
        playSound: false,
        enableVibration: false,
        fullScreenIntent: true,
        category: AndroidNotificationCategory.call,
        visibility: NotificationVisibility.public,
        ongoing: true,
        autoCancel: false,
        actions: <AndroidNotificationAction>[
          AndroidNotificationAction(
            'answer_call',
            tr('رد', 'Answer'),
            showsUserInterface: true,
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            'decline_call',
            tr('رفض', 'Decline'),
            showsUserInterface: true,
            cancelNotification: true,
          ),
        ],
      ),
    );
    final body = ar
        ? (isVideo ? '📹 مكالمة فيديو واردة...' : '📞 مكالمة صوتية واردة...')
        : (isVideo ? '📹 Incoming video call...' : '📞 Incoming voice call...');
    await _notifications.show(8810, callerName, body, details);
  }

  Future<void> _initNode() async {
    try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('user_bg_enabled') ?? false) {
      _bgUnrestricted = true;
      if (mounted) setState(() {});
    }
    var nid = prefs.getString('node_id') ?? '';
    var pub = prefs.getString('pub_key') ?? '';
    var sec = prefs.getString('sec_key') ?? '';
    var name = prefs.getString('display_name') ?? '';
    var status = prefs.getString('display_status') ?? (tr('متاح للمحادثة', 'Available'));
    var avatarPath = prefs.getString('avatar_path') ?? prefs.getString('my_avatar_path') ?? '';
    final savedAvB64 = prefs.getString('my_avatar_b64') ?? '';
    if ((avatarPath.isEmpty || !File(avatarPath).existsSync()) && savedAvB64.isNotEmpty) {
      try {
        final docs = await getApplicationDocumentsDirectory();
        final avDir = Directory('${docs.path}/avatars');
        await avDir.create(recursive: true);
        final restored = File('${avDir.path}/my_avatar_restored.jpg');
        await restored.writeAsBytes(base64Decode(savedAvB64));
        avatarPath = restored.path;
        await prefs.setString('avatar_path', avatarPath);
      } catch (_) {}
    }

    if (nid.isEmpty || pub.isEmpty || sec.isEmpty) {
      final idMap = _crypto.generateIdentity();
      nid = idMap['node_id'] ?? '';
      pub = idMap['public_key_b64'] ?? '';
      sec = idMap['secret_key_b64'] ?? '';
      name = tr('مستخدم (${nid.substring(0, 4)})', 'User (${nid.substring(0, 4)})');
      await prefs.setString('node_id', nid);
      await prefs.setString('pub_key', pub);
      await prefs.setString('sec_key', sec);
      await prefs.setString('display_name', name);
    }

    final contactsRaw = prefs.getString('contacts_json');
    if (contactsRaw != null && contactsRaw.isNotEmpty) {
      for (final item in (jsonDecode(contactsRaw) as List)) {
        final c = PeerContact.fromJson(item as Map<String, dynamic>);
        _contacts[c.nodeId] = c;
      }
    }

    final msgsRaw = prefs.getString('messages_json');
    if (msgsRaw != null && msgsRaw.isNotEmpty) {
      _messages.addAll((jsonDecode(msgsRaw) as List)
          .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>)));
    }
    final callsRaw = prefs.getString('call_logs_json');
    if (callsRaw != null && callsRaw.isNotEmpty) {
      try { _callLogs.addAll((jsonDecode(callsRaw) as List).map((e) => CallLogItem.fromJson(e as Map<String, dynamic>))); } catch (_) {}
    }
    final dispRaw = prefs.getString('disappear_hours_json');
    if (dispRaw != null && dispRaw.isNotEmpty) {
      try {
        (jsonDecode(dispRaw) as Map<String, dynamic>).forEach((k, v) {
          _disappearHours[k] = (v as num).toInt();
        });
      } catch (_) {}
    }
    final lockRaw = prefs.getString('group_locked_json');
    if (lockRaw != null && lockRaw.isNotEmpty) {
      try {
        (jsonDecode(lockRaw) as Map<String, dynamic>).forEach((k, v) => _groupLocked[k] = v == true);
      } catch (_) {}
    }
    final qhRaw = prefs.getString('group_quiet_json');
    if (qhRaw != null && qhRaw.isNotEmpty) {
      try {
        (jsonDecode(qhRaw) as Map<String, dynamic>).forEach((k, v) => _groupQuietHours[k] = v.toString());
      } catch (_) {}
    }
    final pendRaw = prefs.getString('group_pending_json');
    if (pendRaw != null && pendRaw.isNotEmpty) {
      try {
        (jsonDecode(pendRaw) as Map<String, dynamic>).forEach((k, v) {
          if (v is List) _groupPendingInvites[k] = v.map((e) => e.toString()).toSet();
        });
      } catch (_) {}
    }
    final admRaw = prefs.getString('group_admins_json');
    if (admRaw != null && admRaw.isNotEmpty) {
      try {
        (jsonDecode(admRaw) as Map<String, dynamic>).forEach((k, v) {
          _groupAdmins[k] = v.toString();
        });
      } catch (_) {}
    }

    _localIp = await _detectLocalIp();
    final irohId = _crypto.getIrohId(sec);
    _nameCtrl.text = name;
    _statusCtrl.text = status;
    setState(() {
      _myNodeId = nid;
      _myPublicKey = pub;
      _mySecretKey = sec;
      _myIrohId = irohId;
      _myName = name;
      _myStatus = status;
      _myAvatarPath = avatarPath;
      _myProfileVer = prefs.getInt('my_profile_ver') ?? 0;
    });
    final prRaw = prefs.getString('pending_reactions');
    if (prRaw != null && prRaw.isNotEmpty) {
      try {
        for (final x in (jsonDecode(prRaw) as List)) {
          _pendingReactions.add(Map<String, dynamic>.from(x as Map));
        }
      } catch (_) {}
    }

    await _startPrivateNetworkEngines();
    await _startIrohInternetEngine();
    try {
      final initShare = await _nativeCh.invokeMethod('getInitialSharedPayload');
      if (initShare is Map) {
        unawaited(_handleExternalSharedPayload(Map<String, dynamic>.from(initShare)));
      }
    } catch (_) {}
    for (final peer in _contacts.values) {
      unawaited(_sendHandshakeToPeer(peer));
    }
    } catch (e) {
      if (mounted) {
        setState(() {
          _rustLoadError = e.toString();
        });
      }
    }
  }

  Future<String> _detectLocalIp() async {
    try {
      final interfaces = await NetworkInterface.list(
          type: InternetAddressType.IPv4, includeLoopback: false);
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback) return addr.address;
        }
      }
    } catch (_) {}
    return '';
  }

  Future<void> _saveLocalData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('contacts_json',
        jsonEncode(_contacts.values.map((e) => e.toJson()).toList()));
    await prefs.setString(
        'messages_json', jsonEncode(_messages.map((e) => e.toJson()).toList()));
    if (_groupDeliveredMembers.isNotEmpty) {
      final trimmed = Map.fromEntries(_groupDeliveredMembers.entries.toList().reversed.take(150));
      await prefs.setString('grp_delivered_v1', jsonEncode(trimmed.map((k, v) => MapEntry(k, v.toList()))));
    }
    await prefs.setString(
        'call_logs_json', jsonEncode(_callLogs.map((e) => e.toJson()).toList()));
    await prefs.setString(
        'disappear_hours_json', jsonEncode(_disappearHours));
    await prefs.setString('group_admins_json', jsonEncode(_groupAdmins));
    await prefs.setString('group_locked_json', jsonEncode(_groupLocked));
    await prefs.setString('group_quiet_json', jsonEncode(_groupQuietHours));
    await prefs.setString('group_pending_json', jsonEncode(_groupPendingInvites.map((k, v) => MapEntry(k, v.toList()))));
  }

  Future<void> _startPrivateNetworkEngines() async {
    try {
      _tcpServer = await ServerSocket.bind(InternetAddress.anyIPv4, messagePort,
          shared: true);
      _tcpServer!.listen((client) {
        final chunks = <int>[];
        client.listen(
          (data) => chunks.addAll(data),
          onDone: () async {
            await _processIncomingEnvelope(
                utf8.decode(chunks, allowMalformed: true),
                client.remoteAddress.address);
            client.destroy();
          },
          onError: (_) => client.destroy(),
        );
      });
    } catch (_) {}

    try {
      _udpSocket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4, discoveryPort,
          reuseAddress: true);
      _udpSocket!.broadcastEnabled = true;
      _udpSocket!.listen((event) {
        if (event == RawSocketEvent.read) {
          final dg = _udpSocket!.receive();
          if (dg == null || _contacts.isEmpty) return;
          try {
            final data = jsonDecode(utf8.decode(dg.data)) as Map<String, dynamic>;
            if (data['type'] == 'P2P_ENC_PING') {
              final pkt = data['pkt'] as String? ?? '';
              if (pkt.isEmpty) return;
              for (final peer in _contacts.values) {
                final decMap = jsonDecode(
                    _crypto.decryptText(_mySecretKey, peer.publicKeyB64, pkt))
                    as Map<String, dynamic>;
                if (!decMap.containsKey('error')) {
                  final inner = jsonDecode(decMap['text'] ?? '{}')
                      as Map<String, dynamic>;
                  if (inner['nodeId'] == peer.nodeId) {
                    final newName = (inner['name'] ?? '').toString();
                    final newStatus = (inner['status'] ?? '').toString();
                    bool changed = false;
                    if (newName.isNotEmpty && newName != peer.name) {
                      peer.name = newName;
                      changed = true;
                    }
                    if (newStatus.isNotEmpty && newStatus != peer.status) {
                      peer.status = newStatus;
                      changed = true;
                    }
                    peer.lastIp = dg.address.address;
                    peer.lastSeenMs = DateTime.now().millisecondsSinceEpoch;
                    if (changed) _saveLocalData();
                    if (mounted) setState(() {});
                    break;
                  }
                }
              }
            }
          } catch (_) {}
        }
      });
    } catch (_) {}

    _privatePingTimer = Timer.periodic(const Duration(seconds: 10), (_) async {
      if (!_appIsInForeground) return;
      await _broadcastEncryptedPresence();
    });
    _flushTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
      _flushPendingMessages();
      _flushPendingReactions();
      _purgeExpiredMessages();
    });
  }

  bool _irohPollStarted = false;
  Timer? _irohPollTimer;
  bool _bgUnrestricted = false;
  bool _chatSoundsEnabled = true;
  final Map<String, String> _typingUsers = {};
  final Map<String, Timer> _typingTimers = {};
  final Map<String, int> _unreadCounts = {};
  bool _unreadLoadedOnce = false;
  bool _appIsInForeground = true;

  int get _totalUnreadBadgeCount {
    int sum = _missedCallsCount;
    for (final v in _unreadCounts.values) {
      if (v > 0) sum += v;
    }
    return sum;
  }

  Future<void> _persistUnreadAndBadgeState() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('direct_unread_counts_v1', jsonEncode(_unreadCounts));
      await p.setInt('direct_missed_calls_v1', _missedCallsCount);
    } catch (_) {}
  }

  Future<void> _loadUnreadAndBadgeState() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString('direct_unread_counts_v1');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _unreadCounts.clear();
          decoded.forEach((k, v) {
            final n = (v as num?)?.toInt() ?? 0;
            if (n > 0) _unreadCounts[k.toString()] = n;
          });
        }
      }
      _missedCallsCount = p.getInt('direct_missed_calls_v1') ?? 0;
      _unreadLoadedOnce = true;
      if (mounted) setState(() {});
    } catch (_) {}
  }
  static const MethodChannel _nativeCh = MethodChannel('p2p_direct/native');

  bool _pendingFullScreenCheck = false;
  bool _fsiDialogShowing = false;
  Future<void> _checkSystemPermissionsAndPrompts() async {
    try {
      final p = await SharedPreferences.getInstance();
      const currentVerTag = 'v7.0.2_306';
      final shownVer = p.getString('fsi_mandatory_ver') ?? '';
      if (false && shownVer != currentVerTag && mounted && !_fsiDialogShowing) {
        _fsiDialogShowing = true;
        final allow = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: Text(tr('إشعارات الشاشة الكاملة للمكالمات', 'Full-Screen Call Alerts')),
            content: Text(tr('لإظهار المكالمات الواردة مباشرة فوق شاشة القفل، يرجى السماح بإشعارات الشاشة الكاملة ثم تشغيل المفتاح بجانب Direct.', 'To show incoming calls directly over the lock screen, please allow full-screen notifications and turn on the switch next to Direct.')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(tr('رفض', 'Deny')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(tr('سماح', 'Allow')),
              ),
            ],
          ),
        );
        _fsiDialogShowing = false;
        await p.setString('fsi_mandatory_ver', currentVerTag);
        if (allow == true && Platform.isAndroid) {
          try {
            const intent = AndroidIntent(
              action: 'android.settings.MANAGE_APP_USE_FULL_SCREEN_INTENT',
              data: 'package:io.github.alsawagh8.p2p_messenger',
            );
            await intent.launch();
          } catch (_) {}
        }
      }
      final baseDone = p.getBool('first_install_perms_done') ?? false;
      if (!baseDone) {
        await p.setBool('first_install_perms_done', true);
        try { await Permission.camera.request(); } catch (_) {}
        try { await Permission.microphone.request(); } catch (_) {}
        try { await Permission.photos.request(); } catch (_) {}
        try { await Permission.videos.request(); } catch (_) {}
        try { await Permission.audio.request(); } catch (_) {}
      }

      final prevCoreGranted = p.getBool('core_perms_granted') ?? false;
      final notifGranted = await Permission.notification.isGranted;
      if (notifGranted) {
        if (!prevCoreGranted) await p.setBool('core_perms_granted', true);
      } else if (prevCoreGranted) {
        await p.setBool('core_perms_granted', false);
        await [Permission.notification, Permission.microphone, Permission.camera, Permission.photos].request();
      }
    } catch (_) {}
  }

  Future<void> _runImmediateStartupSync() async {
    await _refreshBatteryBgState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 1400), () {
        if (mounted) unawaited(_checkSystemPermissionsAndPrompts());
      });
    });
    unawaited(_startIrohInternetEngine());
    unawaited(_flushPendingMessages());
    unawaited(_flushPendingReactions());
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) unawaited(_refreshBatteryBgState());
    });
  }

  Future<void> _refreshBatteryBgState() async {
    try {
      final p = await SharedPreferences.getInstance();
      final savedPref = p.getBool('user_bg_enabled') ?? false;
      final sndPref = p.getBool('chat_sounds_enabled') ?? true;
      if (mounted && _chatSoundsEnabled != sndPref) setState(() => _chatSoundsEnabled = sndPref);
      final sysOk = await Permission.ignoreBatteryOptimizations.isGranted;
      if (sysOk && !savedPref) await p.setBool('user_bg_enabled', true);
      if (!sysOk && savedPref) await p.setBool('user_bg_enabled', false);
      if (mounted) setState(() => _bgUnrestricted = sysOk);

    } catch (_) {}
  }

  Future<void> _shareQrAsImage(String qrData) async {
    try {
      final painter = QrPainter(
        data: qrData,
        version: QrVersions.auto,
        eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF0F172A)),
        dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF0F172A)),
        emptyColor: Colors.white,
      );
      final picData = await painter.toImageData(720, format: ui.ImageByteFormat.png);
      if (picData == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/direct_my_qr.png');
      await file.writeAsBytes(picData.buffer.asUint8List());
      await Share.shareXFiles([XFile(file.path)]);
    } catch (_) {}
  }

  Future<void> _drainIrohInboxNow() async {
    try {
      unawaited(_startIrohInternetEngine());
      final docs = await getApplicationDocumentsDirectory();
      final inboxDir = Directory('${docs.path}/iroh_inbox');
      if (!await inboxDir.exists()) return;
      await for (final f in inboxDir.list().where((e) => e is File).cast<File>()) {
        if (f.path.contains('ui_call_')) continue;
        try {
          final raw = await f.readAsString();
          await f.delete();
          await _processIncomingEnvelope(raw, '');
        } catch (_) {
          try { await f.delete(); } catch (_) {}
        }
      }
    } catch (_) {}
  }

  Future<void> _startIrohInternetEngine() async {
    if (_mySecretKey.isEmpty) return;
    try {
      final docs = await getApplicationDocumentsDirectory();
      final inboxDir = Directory('${docs.path}/iroh_inbox');
      await inboxDir.create(recursive: true);
      final sec = _mySecretKey;
      final path = inboxDir.path;
      final startRes = RustCryptoBridge().startIrohNode(sec, path);
      if (startRes['ok'] != true) {
        if (mounted) setState(() => _irohStatusMsg = 'Iroh Err: ${startRes['error'] ?? 'unknown'}');
        Future.delayed(const Duration(seconds: 4), () {
          if (mounted) unawaited(_startIrohInternetEngine());
        });
        return;
      }
      if (mounted) setState(() => _irohStatusMsg = startRes['starting'] == true ? 'Iroh Connecting...' : 'Iroh Online');
      if (_myNodeId.isNotEmpty) {
        unawaited(_nativeCh.invokeMethod('startWakeListener', {'topic': _deriveWakeTopic(_myNodeId)}));
      }

      if (_irohPollStarted && (_irohPollTimer?.isActive ?? false)) return;
      _irohPollTimer?.cancel();
      _irohPollStarted = true;
      _irohPollTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
        if (!await inboxDir.exists()) return;
        await for (final f in inboxDir.list().where((e) => e is File).cast<File>()) {
          if (f.path.contains('ui_call_')) continue;
          try {
            final raw = await f.readAsString();
            await f.delete();
            await _processIncomingEnvelope(raw, '');
          } catch (_) {
            try { await f.delete(); } catch (_) {}
          }
        }
      });
    } catch (_) {}
  }

  Future<void> _broadcastEncryptedPresence() async {
    if (_myNodeId.isEmpty || _udpSocket == null || _contacts.isEmpty) return;
    _localIp = await _detectLocalIp();
    final innerPlain = jsonEncode({
      'nodeId': _myNodeId,
      'name': _myName,
      'status': _myStatus,
      'profileVer': _myProfileVer,
      'port': messagePort,
    });
    for (final peer in _contacts.values) {
      final encPkt =
          _crypto.encryptText(_mySecretKey, peer.publicKeyB64, innerPlain);
      final payload = utf8.encode(jsonEncode({'type': 'P2P_ENC_PING', 'pkt': encPkt}));
      try {
        if (peer.lastIp.isNotEmpty) {
          _udpSocket!.send(payload, InternetAddress(peer.lastIp), discoveryPort);
        }
        _udpSocket!.send(payload, InternetAddress('255.255.255.255'), discoveryPort);
      } catch (_) {}
    }
  }

  Future<void> _processIncomingEnvelope(String raw, String senderIp) async {
    try {
      final env = jsonDecode(raw) as Map<String, dynamic>;
      final kind = env['kind'] ?? 'MSG';
      final fromId = env['fromNodeId'] ?? '';
      final fromName = (env['fromName'] ?? fromId).toString();
      final fromPub = env['fromPublicKey'] ?? '';
      final fromIroh = (env['fromIrohId'] ?? '').toString();
      final packetJson = env['packet'] ?? '';
      if (fromId.isEmpty || fromPub.isEmpty) return;

      final decStr = _crypto.decryptText(_mySecretKey, fromPub, packetJson);
      final Map<String, dynamic> rawDec = decStr.trimLeft().startsWith('{')
          ? (jsonDecode(decStr) as Map<String, dynamic>)
          : <String, dynamic>{'text': decStr};
      if (rawDec.containsKey('error')) return;
      final decMap = Map<String, dynamic>.from(rawDec);
      final innerText = decMap['text'];
      if (innerText is String && innerText.trimLeft().startsWith('{') && innerText.trimRight().endsWith('}')) {
        try {
          final parsedInner = jsonDecode(innerText);
          if (parsedInner is Map<String, dynamic>) {
            decMap.addAll(parsedInner);
          }
        } catch (_) {}
      }

      final now = DateTime.now().millisecondsSinceEpoch;
      final isNewPeer = !_contacts.containsKey(fromId);
      if (isNewPeer) {
        _contacts[fromId] = PeerContact(
          nodeId: fromId,
          name: fromName,
          publicKeyB64: fromPub,
          irohId: fromIroh,
          lastIp: senderIp,
          port: messagePort,
          lastSeenMs: now,
        );
      } else {
        if (senderIp.isNotEmpty) _contacts[fromId]!.lastIp = senderIp;
        if (fromIroh.isNotEmpty) _contacts[fromId]!.irohId = fromIroh;
        final isActiveForegroundSignal = (kind == 'HELLO' || kind == 'MSG' || kind == 'FILE_CHUNK' || kind == 'TYPING' || kind == 'READ_ACK' || kind == 'REACT');
        if (isActiveForegroundSignal) {
          _contacts[fromId]!.lastSeenMs = now;
        } else if (kind == 'AWAY' && _contacts[fromId]!.lastSeenMs > 0) {
          _contacts[fromId]!.lastSeenMs = now - 65000;
        }
        if (fromName.isNotEmpty) _contacts[fromId]!.name = fromName;
      }

      final fromStatus = (env['fromStatus'] ?? '').toString();
      final fromAvatarB64 = env['fromAvatarB64'] as String?;
      final incomingVer = (env['profileVer'] as num?)?.toInt() ?? 0;
      final localVer = _peerProfileVers[fromId] ?? 0;

      if (fromStatus.isNotEmpty) _contacts[fromId]!.status = fromStatus;
      if (fromAvatarB64 != null && fromAvatarB64.isNotEmpty && (incomingVer == 0 || incomingVer >= localVer)) {
        final oldPath = _contacts[fromId]!.avatarPath;
        if (oldPath.isNotEmpty && File(oldPath).existsSync()) {
          await FileImage(File(oldPath)).evict();
          try { await File(oldPath).delete(); } catch (_) {}
        }
        final dir = await getApplicationDocumentsDirectory();
        final avDir = Directory('${dir.path}/avatars');
        await avDir.create(recursive: true);
        final avFile = File('${avDir.path}/avatar_${fromId}_${incomingVer > 0 ? incomingVer : now}.jpg');
        await avFile.writeAsBytes(base64Decode(fromAvatarB64));
        _contacts[fromId]!.avatarPath = avFile.path;
        if (incomingVer > 0) _peerProfileVers[fromId] = incomingVer;
      } else if (incomingVer > localVer && kind != 'PROFILE_REQ') {
        unawaited(_sendControlSignal(_contacts[fromId]!, 'PROFILE_REQ', {'wantVer': incomingVer}));
      }

      if (kind == 'PROFILE_REQ') {
        await _syncProfileToPeer(_contacts[fromId]!);
        return;
      }
      if (kind == 'HELLO' || kind == 'PROFILE') {
        _messagesRevision.value++;
        await _saveLocalData();
        if (mounted) setState(() {});
        if (isNewPeer && _contacts.containsKey(fromId)) {
          unawaited(_sendHandshakeToPeer(_contacts[fromId]!));
        }
        unawaited(_flushPendingMessages());
        unawaited(_flushPendingReactions());
        return;
      }
      if (kind.startsWith('CALL_')) {
        _handleWebRtcSignal(kind, fromId, fromName, decMap);
        return;
      }
      if (kind.startsWith('GRP_CALL_')) {
        _handleGroupWebRtcSignal(kind, fromId, fromName, decMap);
        return;
      }
      if (kind == 'GRP_AVATAR') {
        final gid = (decMap['groupId'] ?? '').toString();
        final avB64 = (decMap['avatarB64'] ?? '').toString();
        if (gid.isNotEmpty && avB64.isNotEmpty && _contacts.containsKey(gid)) {
          final dir = await getApplicationDocumentsDirectory();
          final avFile = File('${dir.path}/grp_av_${gid}_${DateTime.now().millisecondsSinceEpoch}.jpg');
          await avFile.writeAsBytes(base64Decode(avB64));
          _contacts[gid]!.avatarPath = avFile.path;
          await _saveLocalData();
          if (mounted) setState(() {});
        }
        return;
      }
      if (kind == 'TYPING') {
        if (fromId == _myNodeId) return;
        final targetChat = (decMap['groupId'] ?? '').toString().isNotEmpty
            ? (decMap['groupId'] ?? '').toString()
            : fromId;
        final typerName = _contacts[fromId]?.name ?? fromName;
        _typingUsers[targetChat] = typerName;
        _typingTimers[targetChat]?.cancel();
        _typingTimers[targetChat] = Timer(const Duration(seconds: 6), () {
          _typingUsers.remove(targetChat);
          _messagesRevision.value++;
          if (mounted) setState(() {});
        });
        if (targetChat.startsWith('GRP_') && (!_appIsInForeground || _activeChatPeerId != targetChat)) {
          if (!_appIsInForeground) {
            final grpName = _contacts[targetChat]?.name ?? 'Group';
            final typingLine = tr('✍️ $typerName يكتب الآن...', '✍️ $typerName is typing...');
            unawaited(_notifications.show(
              (targetChat.hashCode & 0x3fffffff) + 50000,
              grpName,
              typingLine,
              const NotificationDetails(
                android: AndroidNotificationDetails(
                  'direct_typing_silent',
                  'Group Typing Indicator',
                  importance: Importance.low,
                  priority: Priority.low,
                  playSound: false,
                  enableVibration: false,
                  onlyAlertOnce: true,
                  timeoutAfter: 4500,
                ),
              ),
            ));
          }
        }
        _messagesRevision.value++;
        if (mounted) setState(() {});
        return;
      }
      if (kind == 'GRP_DELETE') {
        final gid = (decMap['groupId'] ?? '').toString();
        if (gid.isNotEmpty && _contacts.containsKey(gid)) {
          _deleteChatOrGroupLocal(gid);
          await _saveLocalData();
          if (mounted) setState(() {});
        }
        return;
      }
      if (kind == 'GRP_ACCEPT') {
        final gid = (decMap['groupId'] ?? '').toString();
        final mIroh = (decMap['memberIroh'] ?? '').toString();
        final mKey = (decMap['memberKey'] ?? '').toString();
        final mName = (decMap['memberName'] ?? fromName).toString();
        if (mIroh.isNotEmpty && _contacts.containsKey(fromId)) {
          _contacts[fromId]!.irohId = mIroh;
          if (mKey.isNotEmpty && _contacts[fromId]!.publicKeyB64.isEmpty) {
            _contacts[fromId] = PeerContact(
              nodeId: fromId,
              name: mName,
              publicKeyB64: mKey,
              irohId: mIroh,
              lastSeenMs: DateTime.now().millisecondsSinceEpoch,
            );
          }
        }
        final grp = _contacts[gid];
        if (grp != null && _groupAdmins[gid] == _myNodeId) {
          _groupPendingInvites[gid]?.remove(fromId);
          final cur = grp.irohId.split(',').where((e) => e.isNotEmpty).toSet();
          cur.add(fromId);
          grp.irohId = cur.join(',');
          await _saveLocalData();
          if (mounted) setState(() {});
          final syncCsv = <String>{_myNodeId, ...cur}.join(',');
          for (final mid in cur) {
            final mp2 = _contacts[mid];
            if (mp2 != null) {
              unawaited(_sendControlSignal(mp2, 'GRP_SYNC', {
                'groupId': gid,
                'membersCsv': syncCsv,
                'locked': _groupLocked[gid] ?? false,
                'quietHours': _groupQuietHours[gid] ?? '',
              }));
            }
          }
        }
        return;
      }
      if (kind == 'GRP_DECLINE') {
        final gid = (decMap['groupId'] ?? '').toString();
        _groupPendingInvites[gid]?.remove(fromId);
        await _saveLocalData();
        if (mounted) setState(() {});
        return;
      }
      if (kind == 'GRP_SYNC') {
        final gid = (decMap['groupId'] ?? '').toString();
        final membersCsv = (decMap['membersCsv'] ?? '').toString();
        final grp = _contacts[gid];
        if (grp != null) {
          final allM = membersCsv.split(',').where((e) => e.isNotEmpty && e != _myNodeId).toSet();
          grp.irohId = allM.join(',');
          _groupLocked[gid] = decMap['locked'] == true;
          _groupQuietHours[gid] = (decMap['quietHours'] ?? '').toString();
          await _saveLocalData();
          if (mounted) setState(() {});
        }
        return;
      }
      if (kind == 'GRP_KICK') {
        final gid = (decMap['groupId'] ?? '').toString();
        final kickedId = (decMap['kickedId'] ?? '').toString();
        if (kickedId == _myNodeId) {
          _contacts.remove(gid);
          _groupAdmins.remove(gid);
          _groupLocked.remove(gid);
          _groupQuietHours.remove(gid);
          await _saveLocalData();
          if (mounted) setState(() {});
        } else {
          final grp = _contacts[gid];
          if (grp != null) {
            final cur = grp.irohId.split(',').where((e) => e.isNotEmpty && e != kickedId).toSet();
            grp.irohId = cur.join(',');
            await _saveLocalData();
            if (mounted) setState(() {});
          }
        }
        return;
      }
      if (kind == 'GRP_SETTINGS') {
        final gid = (decMap['groupId'] ?? '').toString();
        if (_contacts.containsKey(gid)) {
          _groupLocked[gid] = decMap['locked'] == true;
          _groupQuietHours[gid] = (decMap['quietHours'] ?? '').toString();
          await _saveLocalData();
          if (mounted) setState(() {});
        }
        return;
      }
      if (kind == 'GRP_INVITE') {
        final gid = (decMap['groupId'] ?? '').toString();
        final gName = (decMap['groupName'] ?? 'مجموعة').toString();
        final gAdmin = (decMap['adminId'] ?? fromId).toString();
        final membersCsv = (decMap['membersCsv'] ?? '').toString();
        final gAvatarB64 = (decMap['groupAvatarB64'] ?? '').toString();
        if (gid.isNotEmpty && mounted) {
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
              title: Text(tr('دعوة للانضمام إلى مجموعة', 'Group Invitation')),
              content: Text(tr('دعاك $fromName للانضمام إلى مجموعة "$gName". هل توافق؟', '$fromName invited you to join "$gName". Accept?')),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    final adminPeer = _contacts[gAdmin] ?? _contacts[fromId];
                    if (adminPeer != null) {
                      unawaited(_sendControlSignal(adminPeer, 'GRP_DECLINE', {'groupId': gid}));
                    }
                  },
                  child: Text(tr('رفض', 'Decline'), style: const TextStyle(color: Colors.redAccent)),
                ),
                FilledButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    String savedGrpAv = '';
                    if (gAvatarB64.isNotEmpty) {
                      try {
                        final dir = await getApplicationDocumentsDirectory();
                        final avDir = Directory('${dir.path}/avatars');
                        await avDir.create(recursive: true);
                        final f = File('${avDir.path}/grp_${gid}.jpg');
                        await f.writeAsBytes(base64Decode(gAvatarB64));
                        savedGrpAv = f.path;
                      } catch (_) {}
                    }
                    final allM = membersCsv.split(',').where((e) => e.isNotEmpty && e != _myNodeId).toSet();
                    allM.add(fromId);
                    allM.add(gAdmin);
                    allM.remove(_myNodeId);
                    _contacts[gid] = PeerContact(
                      nodeId: gid,
                      name: gName,
                      status: tr('مجموعة • المشرف: $fromName', 'Group • Admin: $fromName'),
                      avatarPath: savedGrpAv,
                      publicKeyB64: _myPublicKey,
                      irohId: allM.join(','),
                      lastSeenMs: DateTime.now().millisecondsSinceEpoch,
                    );
                    _groupAdmins[gid] = gAdmin;
                    await _saveLocalData();
                    if (mounted) setState(() {});
                    final adminPeer = _contacts[gAdmin] ?? _contacts[fromId];
                    if (adminPeer != null) {
                      unawaited(_sendControlSignal(adminPeer, 'GRP_ACCEPT', {
                        'groupId': gid,
                        'memberName': _myName,
                        'memberIroh': _myIrohId,
                        'memberKey': _myPublicKey,
                      }));
                    }
                  },
                  child: Text(tr('قبول وانضمام', 'Accept & Join')),
                ),
              ],
            ),
          );
        }
        return;
      }
      if (kind == 'DEL_MSG') {
        final targetId = (decMap['targetMsgId'] ?? '').toString();
        if (targetId.isNotEmpty) {
          _deletedMsgIds.add(targetId);
          _removeMessageAndFileById(targetId);
          await _saveLocalData();
          if (mounted) setState(() {});
        }
        return;
      }
      if (kind == 'SET_TIMER') {
        final hrs = (decMap['hours'] as num?)?.toInt() ?? 0;
        _disappearHours[fromId] = hrs;
        await _saveLocalData();
        if (mounted) setState(() {});
        return;
      }
      if (kind == 'REACT_ACK') {
        final ackTs = (decMap['reactTs'] as num?)?.toInt() ?? 0;
        if (ackTs > 0) {
          _pendingReactions.removeWhere((r) => r['reactTs'] == ackTs);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('pending_reactions', jsonEncode(_pendingReactions));
        }
        return;
      }
      if (kind == 'DELIVERY_ACK') {
        final ackMsgId = (decMap['msgId'] ?? '').toString();
        bool changed = false;
        for (final m in _messages) {
          if (m.id == ackMsgId && !m.delivered) {
            if (m.peerNodeId.startsWith('GRP_')) {
              final grpPeer = _contacts[m.peerNodeId];
              final expectedMembers = (grpPeer?.irohId ?? '')
                  .split(',')
                  .where((e) => e.isNotEmpty && e != _myNodeId)
                  .toSet();
              final ackSet = _groupDeliveredMembers.putIfAbsent('${m.id}_ack', () => <String>{});
              if (fromId.isNotEmpty) ackSet.add(fromId);
              if (expectedMembers.isEmpty || ackSet.length >= expectedMembers.length) {
                m.delivered = true;
                changed = true;
              }
            } else {
              m.delivered = true;
              changed = true;
            }
          }
        }
        if (changed) {
          _messagesRevision.value++;
          await _saveLocalData();
          if (mounted) setState(() {});
        }
        return;
      }
      if (kind == 'REACT') {
        final targetId = (decMap['targetMsgId'] ?? '').toString();
        final emoji = (decMap['emoji'] ?? '').toString();
        final reactTs = (decMap['reactTs'] as num?)?.toInt() ?? 0;
        final prevTs = _lastReactionTs[targetId] ?? 0;
        if (reactTs == 0 || reactTs >= prevTs) {
          if (reactTs > 0) _lastReactionTs[targetId] = reactTs;
          for (final m in _messages) {
            if (m.id == targetId) {
              m.reaction = emoji.isEmpty ? null : emoji;
            }
          }
          _messagesRevision.value++;
          await _saveLocalData();
          if (mounted) setState(() {});
        }
        if (reactTs > 0) {
          unawaited(_sendControlSignal(_contacts[fromId]!, 'REACT_ACK', {'reactTs': reactTs}));
        }
        return;
      }

      if (kind != 'MSG' && kind != 'FILE_CHUNK') return;
      final msgId = env['msgId'] ?? '$now';
      final plainText = (decMap['text'] ?? '').toString();
      if (plainText.startsWith('candidate:') ||
          plainText.startsWith('{"candidate"') ||
          plainText.startsWith('v=0')) return;
      final fileName = env['fileName'] as String?;
      final fileB64 = env['fileB64'] as String?;

      String? savedFilePath = (env['savedFilePath'] ?? '').toString();
      if (savedFilePath.isEmpty || !File(savedFilePath).existsSync()) {
        savedFilePath = null;
      }
      if (savedFilePath != null) {
        // Direct disk stream already saved by Rust
      } else if (kind == 'FILE_CHUNK') {
        final cIdx = (env['chunkIndex'] as num?)?.toInt() ?? 0;
        final cTot = (env['totalChunks'] as num?)?.toInt() ?? 1;
        final cHash = env['fileSha256'] as String?;
        if (fileName == null || fileB64 == null || fileB64.isEmpty) return;
        final assembled = await ChunkedFileAssembler.storeIncomingChunk(
          msgId: msgId.toString(),
          fileName: fileName,
          chunkIndex: cIdx,
          totalChunks: cTot,
          chunkB64: fileB64,
          expectedSha256: cHash,
        );
        if (assembled == null) {
          return; // Waiting for remaining chunks
        }
        savedFilePath = assembled;
      } else if (fileName != null && fileB64 != null && fileB64.isNotEmpty) {
        final dir = await getApplicationDocumentsDirectory();
        final f = File('${dir.path}/recv_${now}_$fileName');
        await f.writeAsBytes(base64Decode(fileB64));
        savedFilePath = f.path;
      }

      final targetGroupId = (env['groupId'] ?? '').toString();
      final effectiveChatId = (targetGroupId.isNotEmpty && _contacts.containsKey(targetGroupId))
          ? targetGroupId
          : fromId;
      final senderLabel = _contacts[fromId]?.name ?? fromName;
      final displayMsgText = (effectiveChatId != fromId)
          ? '$senderLabel\n$plainText'
          : plainText;

      final grpLockedNow = effectiveChatId.startsWith('GRP_') &&
          fromId != _groupAdmins[effectiveChatId] &&
          ((_groupLocked[effectiveChatId] ?? false) || _isQuietHoursActive(_groupQuietHours[effectiveChatId] ?? ''));
      if (plainText.trim().isEmpty && (savedFilePath == null || savedFilePath.isEmpty)) return;
      if (!grpLockedNow && !_deletedMsgIds.contains(msgId) && !_messages.any((m) => m.id == msgId)) {
        final origSenderId = (env['origSenderId'] ?? fromId).toString();
        final origSenderName = (env['origSenderName'] ?? senderLabel).toString();
        final finalDisplayText = (effectiveChatId != origSenderId)
            ? '${_contacts[origSenderId]?.name ?? origSenderName}\n$plainText'
            : plainText;
        _messages.add(ChatMessage(
          id: msgId,
          peerNodeId: effectiveChatId,
          isMe: origSenderId == _myNodeId,
          text: origSenderId == _myNodeId ? plainText : finalDisplayText,
          fileName: fileName,
          filePath: savedFilePath,
          timestampMs: now,
          delivered: true,
        ));
        await _saveLocalData();
        if (mounted) setState(() {});
        final sentTs = (env['ts'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
        final rxDelayMs = DateTime.now().millisecondsSinceEpoch - sentTs;
        DirectDiagLog.instance.log(rxDelayMs > 3000 ? 'RX_SLOW' : 'RX_OK', 'msg=$msgId from=$fromName($fromId) delay=${rxDelayMs}ms fg=$_appIsInForeground');
        if (_contacts.containsKey(fromId)) {
          unawaited(_sendControlSignal(_contacts[fromId]!, 'DELIVERY_ACK', {'msgId': msgId}));
        }

        _typingUsers.remove(effectiveChatId);
        _typingTimers[effectiveChatId]?.cancel();
        if (_activeChatPeerId == effectiveChatId && _appIsInForeground) {
          if (_unreadCounts.remove(effectiveChatId) != null) {
            unawaited(_persistUnreadAndBadgeState());
          }
          if (_chatSoundsEnabled) {
            unawaited(_nativeCh.invokeMethod('playChatBeep', {'isSend': false}));
          }
        } else {
          _unreadCounts[effectiveChatId] = (_unreadCounts[effectiveChatId] ?? 0) + 1;
          unawaited(_persistUnreadAndBadgeState());
          if (mounted) setState(() {});
        }
        if (_activeChatPeerId != effectiveChatId || !_appIsInForeground) {
          String notifBody = plainText;
          if (fileName != null) {
            final lower = fileName.toLowerCase();
            if (lower.endsWith('.mp4') || lower.endsWith('.mov') || lower.endsWith('.mkv') || lower.endsWith('.webm')) {
              notifBody = tr('🎬 مقطع فيديو', '🎬 Video');
            } else if (lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') || lower.endsWith('.webp')) {
              notifBody = tr('📷 صورة', '📷 Photo');
            } else if (lower.endsWith('.m4a') || lower.endsWith('.aac') || lower.endsWith('.mp3') || lower.endsWith('.ogg')) {
              notifBody = tr('🎤 رسالة صوتية', '🎤 Voice message');
            } else {
              notifBody = '📄 $fileName';
            }
          }
          if (effectiveChatId.startsWith('GRP_')) {
            final senderDisplay = _contacts[fromId]?.name ?? fromName;
            notifBody = '$senderDisplay: $notifBody';
            unawaited(_notifications.cancel((effectiveChatId.hashCode & 0x3fffffff) + 50000));
          }
          await _showIncomingNotification(
              effectiveChatId, _contacts[effectiveChatId]?.name ?? fromName, notifBody);
        }
      }
    } catch (_) {}
  }

  Future<void> _sendEnvelopeDual(PeerContact peer, String envelope) async {
    unawaited(_sendAnonymousWakePing(peer.nodeId));
    if (peer.lastIp.isNotEmpty) {
      try {
        final socket = await Socket.connect(peer.lastIp, peer.port,
            timeout: const Duration(milliseconds: 800));
        socket.add(utf8.encode(envelope));
        await socket.flush();
        await socket.close();
      } catch (_) {}
    }
    if (peer.irohId.isNotEmpty) {
      try {
        final target = peer.irohId;
        await compute(_bgSendIrohEnvelope, [target, envelope]);
      } catch (_) {}
    }
  }

  Future<void> _syncProfileToPeer(PeerContact peer) async {
    String? avatarB64;
    if (_myAvatarPath.isNotEmpty && File(_myAvatarPath).existsSync()) {
      final bytes = await File(_myAvatarPath).readAsBytes();
      avatarB64 = base64Encode(bytes);
    }
    final packetJson = _crypto.encryptText(
        _mySecretKey, peer.publicKeyB64, 'P2P_PROFILE_SYNC');
    final envelope = jsonEncode({
      'kind': 'PROFILE',
      'fromNodeId': _myNodeId,
      'fromName': _myName,
      'fromStatus': _myStatus,
      'profileVer': _myProfileVer,
      'fromAvatarB64': avatarB64,
      'fromPublicKey': _myPublicKey,
      'fromIrohId': _myIrohId,
      'packet': packetJson,
    });
    await _sendEnvelopeDual(peer, envelope);
  }

  Future<void> _syncProfileToAllPeers() async {
    for (final peer in _contacts.values) {
      await _syncProfileToPeer(peer);
    }
  }

  Future<void> _sendHandshakeToPeer(PeerContact peer) async {
    String? avatarB64;
    if (_myAvatarPath.isNotEmpty && File(_myAvatarPath).existsSync()) {
      avatarB64 = base64Encode(await File(_myAvatarPath).readAsBytes());
    }
    final packetJson =
        _crypto.encryptText(_mySecretKey, peer.publicKeyB64, 'P2P_HANDSHAKE');
    final envelope = jsonEncode({
      'kind': 'HELLO',
      'profileVer': _myProfileVer,
      'fromNodeId': _myNodeId,
      'fromName': _myName,
      'fromStatus': _myStatus,
      'fromAvatarB64': avatarB64,
      'fromPublicKey': _myPublicKey,
      'fromIrohId': _myIrohId,
      'fromIp': _localIp,
      'packet': packetJson,
    });
    await _sendEnvelopeDual(peer, envelope);
  }

  Future<Map<String, dynamic>> _sendMediaSmartToPeer({
    required String targetIrohId,
    required String baseEnvelope,
    required Map<String, dynamic> metaFields,
    required String filePath,
  }) async {
    var res = await compute(_bgSendIrohFileStream, [targetIrohId, baseEnvelope, filePath]);
    if (res['ok'] == true) return res;
    if (res['error'] != 'stream_symbol_unavailable') return res;
    // Fallback when native binary stream symbol is absent: send in lightweight 512KB chunks
    final f = File(filePath);
    final totalLen = await f.length();
    const chunkSize = 512 * 1024;
    if (totalLen <= 4 * 1024 * 1024) {
      final fullMap = Map<String, dynamic>.from(metaFields);
      fullMap['fileB64'] = base64Encode(await f.readAsBytes());
      return await compute(_bgSendIrohEnvelope, [targetIrohId, jsonEncode(fullMap)]);
    }
    final totalChunks = (totalLen + chunkSize - 1) ~/ chunkSize;
    final raf = await f.open();
    try {
      for (int idx = 0; idx < totalChunks; idx++) {
        final chunkBytes = await raf.read(chunkSize);
        final chunkMap = Map<String, dynamic>.from(metaFields);
        chunkMap['kind'] = 'FILE_CHUNK';
        chunkMap['chunkIndex'] = idx;
        chunkMap['totalChunks'] = totalChunks;
        chunkMap['fileB64'] = base64Encode(chunkBytes);
        final cRes = await compute(_bgSendIrohEnvelope, [targetIrohId, jsonEncode(chunkMap)]);
        if (cRes['ok'] != true) return cRes;
      }
      return {'ok': true};
    } finally {
      await raf.close();
    }
  }

  Future<bool> _transmitMessage(PeerContact peer, ChatMessage msg) async {
    final hasFile = msg.filePath != null && File(msg.filePath!).existsSync();
    if (peer.nodeId.startsWith('GRP_')) {
      final memberIds = peer.irohId.split(',').where((e) => e.isNotEmpty && e != _myNodeId).toSet();
      if (memberIds.isEmpty) return true;
      final doneSet = _groupDeliveredMembers.putIfAbsent(msg.id, () => <String>{});
      final pendingIds = memberIds.where((mid) => !doneSet.contains(mid)).toList();
      if (pendingIds.isEmpty) return true;
      await Future.wait(pendingIds.map((mid) async {
        final mPeer = _contacts[mid];
        if (mPeer == null || mPeer.irohId.isEmpty) return;
        unawaited(_sendAnonymousWakePing(mid));
        final pkt = _crypto.encryptText(_mySecretKey, mPeer.publicKeyB64, msg.text);
        final grpMeta = <String, dynamic>{
          'kind': 'MSG',
          'groupId': peer.nodeId,
          'fromNodeId': _myNodeId,
          'fromName': _myName,
          'fromPublicKey': _myPublicKey,
          'fromIrohId': _myIrohId,
          'msgId': msg.id,
          'packet': pkt,
          'fileName': msg.fileName,
        };
        final grpEnv = jsonEncode(grpMeta);
        try {
          Future.delayed(const Duration(milliseconds: 550), () => unawaited(_sendAnonymousWakePing(mid)));
          var res = hasFile
              ? await _sendMediaSmartToPeer(targetIrohId: mPeer.irohId, baseEnvelope: grpEnv, metaFields: grpMeta, filePath: msg.filePath!)
              : await compute(_bgSendIrohEnvelope, [mPeer.irohId, grpEnv]);
          if (res['ok'] != true) {
            await Future.delayed(const Duration(milliseconds: 1400));
            unawaited(_sendAnonymousWakePing(mid));
            res = hasFile
                ? await _sendMediaSmartToPeer(targetIrohId: mPeer.irohId, baseEnvelope: grpEnv, metaFields: grpMeta, filePath: msg.filePath!)
                : await compute(_bgSendIrohEnvelope, [mPeer.irohId, grpEnv]);
          }
          if (res['ok'] == true) {
            doneSet.add(mid);
          }
        } catch (_) {}
      }));
      if (doneSet.isNotEmpty && !msg.sentToNet) {
        msg.sentToNet = true;
      }
      final isExpired = (DateTime.now().millisecondsSinceEpoch - msg.timestampMs) > 604800000;
      return doneSet.length >= memberIds.length || isExpired;
    }
    final packetJson = _crypto.encryptText(_mySecretKey, peer.publicKeyB64, msg.text);
    final envMeta = <String, dynamic>{
      'kind': 'MSG',
      'fromNodeId': _myNodeId,
      'fromName': _myName,
      'fromPublicKey': _myPublicKey,
      'fromIrohId': _myIrohId,
      'msgId': msg.id,
      'packet': packetJson,
      'fileName': msg.fileName,
    };
    final envelope = jsonEncode(envMeta);
    bool sentLocal = false;
    if (!hasFile && peer.lastIp.isNotEmpty) {
      try {
        final socket = await Socket.connect(peer.lastIp, peer.port,
            timeout: const Duration(milliseconds: 800));
        socket.add(utf8.encode(envelope));
        await socket.flush();
        await socket.close();
        sentLocal = true;
      } catch (_) {}
    }
    unawaited(_sendAnonymousWakePing(peer.nodeId));
    Future.delayed(const Duration(milliseconds: 550), () => unawaited(_sendAnonymousWakePing(peer.nodeId)));
    if (peer.irohId.isNotEmpty) {
      try {
        final target = peer.irohId;
        var res = hasFile
            ? await _sendMediaSmartToPeer(targetIrohId: target, baseEnvelope: envelope, metaFields: envMeta, filePath: msg.filePath!)
            : await compute(_bgSendIrohEnvelope, [target, envelope]);
        if (res['ok'] != true) {
          await Future.delayed(const Duration(milliseconds: 1400));
          unawaited(_sendAnonymousWakePing(peer.nodeId));
          res = hasFile
              ? await _sendMediaSmartToPeer(targetIrohId: target, baseEnvelope: envelope, metaFields: envMeta, filePath: msg.filePath!)
              : await compute(_bgSendIrohEnvelope, [target, envelope]);
        }
        if (res['ok'] == true) {
          if (mounted && _lastSendErr.isNotEmpty) setState(() => _lastSendErr = '');
          return true;
        }
        final errStr = (res['error'] ?? 'send_failed').toString();
        DirectDiagLog.instance.log('TX_ERR', 'peer=${peer.name} err=$errStr');
        if (mounted) setState(() => _lastSendErr = errStr);
      } catch (e) {
        if (mounted) setState(() => _lastSendErr = e.toString());
      }
    } else {
      if (mounted) setState(() => _lastSendErr = 'Peer has empty irohId - re-scan QR');
    }
    return sentLocal;
  }

  bool _isFlushing = false;

  Future<void> _flushPendingMessages() async {
    if (_isFlushing) return;
    _isFlushing = true;
    try {
    bool changed = false;
    final pendingList = _messages.where((m) => m.isMe && !m.delivered).toList()
      ..sort((a, b) => a.timestampMs.compareTo(b.timestampMs));
    for (final m in pendingList) {
      final peer = _contacts[m.peerNodeId];
      if (peer != null) {
        if (await _transmitMessage(peer, m) && !m.sentToNet) {
          m.sentToNet = true;
          changed = true;
        }
      }
    }
    if (changed) {
      await _saveLocalData();
      if (mounted) setState(() {});
    }
    } finally {
      _isFlushing = false;
    }
  }

  Future<void> _handleExternalSharedPayload(Map<String, dynamic> payload) async {
    if (!mounted) return;
    final sharedText = (payload['text'] ?? '').toString().trim();
    final rawFiles = (payload['files'] is List) ? (payload['files'] as List) : const [];
    if (sharedText.isEmpty && rawFiles.isEmpty) return;
    final targets = _contacts.values.where((p) => p.nodeId.isNotEmpty).toList();
    if (targets.isEmpty) return;
    final ar = widget.isArabic;
    final picked = await showModalBottomSheet<PeerContact>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Text(
                ar ? 'مشاركة إلى...' : 'Share to...',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            for (final p in targets)
              ListTile(
                leading: CircleAvatar(
                  backgroundImage: (p.avatarPath.isNotEmpty && File(p.avatarPath).existsSync())
                      ? FileImage(File(p.avatarPath))
                      : null,
                  child: (p.avatarPath.isEmpty || !File(p.avatarPath).existsSync())
                      ? Text(p.name.isNotEmpty ? p.name[0].toUpperCase() : '?')
                      : null,
                ),
                title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(p.nodeId.startsWith('GRP_') ? (ar ? 'مجموعة' : 'Group') : (ar ? 'جهة اتصال' : 'Contact')),
                onTap: () => Navigator.pop(ctx, p),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    if (rawFiles.isEmpty) {
      if (sharedText.isNotEmpty) {
        await _sendMessageToPeer(picked, sharedText);
      }
    } else {
      for (int i = 0; i < rawFiles.length; i++) {
        final item = rawFiles[i];
        if (item is Map) {
          final p = (item['path'] ?? '').toString();
          final n = (item['name'] ?? 'shared_file').toString();
          if (p.isNotEmpty && File(p).existsSync()) {
            await _sendMessageToPeer(picked, i == 0 ? sharedText : '', fileName: n, filePath: p);
          }
        }
      }
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(ar ? 'تمت المشاركة مع ${picked.name}' : 'Shared with ${picked.name}'),
        ),
      );
    }
  }

  Future<void> _sendMessageToPeer(PeerContact peer, String text,
      {String? fileName, String? filePath}) async {
    String? permanentPath = filePath;
    if (filePath != null && File(filePath).existsSync()) {
      try {
        final dir = await getApplicationDocumentsDirectory();
        final safeName = fileName ?? 'media_${DateTime.now().millisecondsSinceEpoch}.bin';
        final dest = File('${dir.path}/sent_${DateTime.now().microsecondsSinceEpoch}_$safeName');
        await File(filePath).copy(dest.path);
        permanentPath = dest.path;
      } catch (_) {}
    }
    final msg = ChatMessage(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      peerNodeId: peer.nodeId,
      isMe: true,
      text: text,
      fileName: fileName,
      filePath: permanentPath,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
      delivered: false,
    );
    setState(() {
      _contacts[peer.nodeId] = peer;
      _messages.add(msg);
    });
    final tSendStart = DateTime.now().millisecondsSinceEpoch;
    DirectDiagLog.instance.log('SEND', 'Start msg=${msg.id} to=${peer.name}(${peer.nodeId}) file=${msg.fileName ?? "none"}');
    await _saveLocalData();
    if (peer.nodeId.startsWith('GRP_')) {
      for (final mid in peer.irohId.split(',').where((e) => e.isNotEmpty)) {
        unawaited(_sendAnonymousWakePing(mid));
      }
    } else {
      unawaited(_sendAnonymousWakePing(peer.nodeId));
    }
    final okSent = await _transmitMessage(peer, msg);
    final sendMs = DateTime.now().millisecondsSinceEpoch - tSendStart;
    DirectDiagLog.instance.log(okSent ? (sendMs > 2000 ? 'SEND_SLOW' : 'SEND_OK') : 'SEND_QUEUED', 'msg=${msg.id} to=${peer.name} took=${sendMs}ms ok=$okSent');
    if (okSent && !msg.sentToNet) {
      msg.sentToNet = true;
      if (_chatSoundsEnabled) {
        unawaited(_nativeCh.invokeMethod('playChatBeep', {'isSend': true}));
      }
      await _saveLocalData();
      _messagesRevision.value++;
      if (mounted) setState(() {});
    } else if (!okSent) {
      _ensureOutboxFlushTimer();
      unawaited(_startIrohInternetEngine());
      for (final delayMs in [2000, 5000]) {
        Future.delayed(Duration(milliseconds: delayMs), () async {
          if (!mounted || msg.sentToNet || msg.delivered) return;
          final retryOk = await _transmitMessage(peer, msg);
          DirectDiagLog.instance.log(retryOk ? 'RETRY_OK' : 'RETRY_WAIT', 'msg=${msg.id} to=${peer.name} after=${delayMs}ms ok=$retryOk');
          if (retryOk && !msg.sentToNet) {
            msg.sentToNet = true;
            if (_chatSoundsEnabled) {
              unawaited(_nativeCh.invokeMethod('playChatBeep', {'isSend': true}));
            }
            await _saveLocalData();
            _messagesRevision.value++;
            if (mounted) setState(() {});
          }
        });
      }
    }
  }

  String _buildCompactQrPayload() {
    final raw = jsonEncode({
      'i': _myNodeId,
      'k': _myPublicKey,
      'r': _myIrohId,
      'n': _myName,
    });
    return 'p2pdirect://connect?d=${base64UrlEncode(utf8.encode(raw))}';
  }

  Future<void> _openEncryptedTransferBackupSheet() async {
    final prefs = await SharedPreferences.getInstance();
    String savedPw = prefs.getString('direct_backup_lock_pw') ?? '';
    final passCtrl = TextEditingController();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sCtx) => StatefulBuilder(
        builder: (sCtx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(sCtx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.grey.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(2))),
                const SizedBox(height: 14),
                const Icon(Icons.qr_code_2_rounded, size: 40, color: Color(0xFF047857)),
                const SizedBox(height: 8),
                Text(tr('النسخ الاحتياطي والنقل المشفر لهاتف جديد', 'Encrypted Transfer & Backup'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 14),
                if (savedPw.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF047857).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF047857).withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.lock_rounded, color: Color(0xFF047857), size: 30),
                        const SizedBox(width: 10),
                        Text(tr('تم قفل التشفير بكلمة مرور', 'Encryption Locked'), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF047857), fontSize: 15)),
                        const Spacer(),
                        IconButton(
                          tooltip: tr('تغيير كلمة المرور', 'Change Password'),
                          icon: const Icon(Icons.edit_rounded, size: 20, color: Color(0xFF047857)),
                          onPressed: () => setSheetState(() { savedPw = ''; passCtrl.clear(); }),
                        ),
                      ],
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: passCtrl,
                          obscureText: true,
                          decoration: InputDecoration(
                            labelText: tr('اكتب كلمة سر التشفير (4+ أحرف)', 'Set Encryption Password (4+ chars)'),
                            prefixIcon: const Icon(Icons.lock_open_rounded),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF047857), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15)),
                        onPressed: () async {
                          final pw = passCtrl.text.trim();
                          if (pw.length < 4) return;
                          await prefs.setString('direct_backup_lock_pw', pw);
                          setSheetState(() => savedPw = pw);
                        },
                        child: const Icon(Icons.lock_rounded),
                      ),
                    ],
                  ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF047857), padding: const EdgeInsets.symmetric(vertical: 12)),
                    icon: const Icon(Icons.qr_code_rounded),
                    label: Text(tr('توليد باركود النقل المشفر الآن', 'Generate Encrypted Transfer QR')),
                    onPressed: () async {
                      final pw = savedPw.isNotEmpty ? savedPw : passCtrl.text.trim();
                      if (pw.length < 4) {
                        ScaffoldMessenger.of(sCtx).showSnackBar(SnackBar(content: Text(tr('أدخل كلمة سر من 4 أحرف على الأقل', 'Enter at least 4 characters'))));
                        return;
                      }
                      final contactsCompact = _contacts.values.map((c) => {'n': c.nodeId, 'm': c.name, 'p': c.publicKeyB64, 'i': c.irohId, 's': c.status}).toList();
                      final rawPayload = jsonEncode({'v': 1, 'nid': _myNodeId, 'pub': _myPublicKey, 'sec': _mySecretKey, 'name': _myName, 'st': _myStatus, 'contacts': contactsCompact});
                      final kb = utf8.encode(pw);
                      final src = zlib.encode(utf8.encode(rawPayload));
                      final enc = Uint8List.fromList([for (int i = 0; i < src.length; i++) src[i] ^ kb[i % kb.length] ^ ((i * 31) & 0xFF)]);
                      final qrStr = 'p2pdirect-backup://${base64UrlEncode(enc)}';
                      if (!sCtx.mounted) return;
                      Navigator.pop(sCtx);
                      await showDialog<void>(context: context, builder: (dCtx) => AlertDialog(
                        title: Text(tr('باركود النقل المشفر', 'Encrypted Transfer QR')),
                        content: Column(mainAxisSize: MainAxisSize.min, children: [
                          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)), child: QrImageView(data: qrStr, version: QrVersions.auto, size: 230, backgroundColor: Colors.white)),
                          const SizedBox(height: 10),
                          Text(tr('امسح هذا الباركود من كاميرا التطبيق في هاتفك الجديد وأدخل كلمة السر لاستعادة حسابك وجهات اتصالك فوراً.', 'Scan this QR on your new phone and enter password to restore your account & contacts.'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5)),
                        ]),
                        actions: [
                          TextButton(onPressed: () => _shareQrAsImage(qrStr), child: Text(tr('حفظ/مشاركة الباركود', 'Share QR'))),
                          FilledButton(onPressed: () => Navigator.pop(dCtx), child: Text(tr('تم', 'Done'))),
                        ],
                      ));
                    },
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                    icon: const Icon(Icons.save_alt_rounded),
                    label: Text(tr('تصدير نسخة احتياطية كاملة (مع الدردشات والملفات)', 'Export Full Backup File (With Chats & Media)')),
                    onPressed: () async {
                      final pw = savedPw.isNotEmpty ? savedPw : passCtrl.text.trim();
                      if (pw.length < 4) {
                        ScaffoldMessenger.of(sCtx).showSnackBar(SnackBar(content: Text(tr('أدخل كلمة سر من 4 أحرف على الأقل', 'Enter at least 4 characters'))));
                        return;
                      }
                      final mediaMap = <String, String>{};
                      for (final m in _messages) {
                        final fp = m.filePath ?? '';
                        final fn = m.fileName ?? '';
                        if (fp.isNotEmpty && fn.isNotEmpty && File(fp).existsSync()) {
                          try {
                            if (await File(fp).length() <= 60 * 1024 * 1024) {
                              mediaMap[fn] = base64Encode(await File(fp).readAsBytes());
                            }
                          } catch (_) {}
                        }
                      }
                      final fullPayload = jsonEncode({'v': 2, 'nid': _myNodeId, 'pub': _myPublicKey, 'sec': _mySecretKey, 'name': _myName, 'st': _myStatus, 'contacts': _contacts.values.map((c) => c.toJson()).toList(), 'messages': _messages.map((m) => m.toJson()).toList(), 'mediaFiles': mediaMap});
                      final kb = utf8.encode(pw);
                      final src = zlib.encode(utf8.encode(fullPayload));
                      final enc = Uint8List.fromList([for (int i = 0; i < src.length; i++) src[i] ^ kb[i % kb.length] ^ ((i * 31) & 0xFF)]);
                      final dir = await getTemporaryDirectory();
                      final bFile = File('${dir.path}/Direct_Backup_${DateTime.now().millisecondsSinceEpoch}.directbackup');
                      await bFile.writeAsBytes(enc);
                      if (sCtx.mounted) Navigator.pop(sCtx);
                      await Share.shareXFiles([XFile(bFile.path)], text: tr('نسخة احتياطية مشفرة لتطبيق Direct', 'Encrypted Direct Backup'));
                    },
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                    icon: const Icon(Icons.restore_rounded),
                    label: Text(tr('استعادة من ملف نسخة احتياطية (.directbackup)', 'Restore from Backup File (.directbackup)')),
                    onPressed: () async {
                      final res = await FilePicker.platform.pickFiles();
                      if (res == null || res.files.single.path == null) return;
                      final chosenPath = res.files.single.path!;
                      if (!sCtx.mounted) return;
                      Navigator.pop(sCtx);
                      if (!mounted) return;
                      final restorePwCtrl = TextEditingController();
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (dCtx) => AlertDialog(
                          title: Text(tr('أدخل كلمة سر النسخة الاحتياطية', 'Enter Backup Password')),
                          content: TextField(
                            controller: restorePwCtrl,
                            obscureText: true,
                            autofocus: true,
                            decoration: InputDecoration(
                              labelText: tr('كلمة سر فك التشفير', 'Decryption Password'),
                              prefixIcon: const Icon(Icons.lock_outline_rounded),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(dCtx, false), child: Text(tr('إلغاء', 'Cancel'))),
                            FilledButton(onPressed: () => Navigator.pop(dCtx, true), child: Text(tr('موافق', 'OK'))),
                          ],
                        ),
                      );
                      if (confirmed != true) return;
                      final rPw = restorePwCtrl.text.trim();
                      if (rPw.isEmpty) return;
                      unawaited(() async {
                        try {
                          await _updateRestoreProgressNotif(2);
                          final enc = await File(chosenPath).readAsBytes();
                          final kb = utf8.encode(rPw);
                          final dec = Uint8List.fromList([for (int i = 0; i < enc.length; i++) enc[i] ^ kb[i % kb.length] ^ ((i * 31) & 0xFF)]);
                          final jsonStr = utf8.decode(zlib.decode(dec));
                          await _applyRestoredBackupJson(jsonStr);
                        } catch (_) {
                          await _notifications.cancel(8899);
                          if (mounted) {
                            await _showCenterStatusOverlay(context, success: false, message: tr('❌ كلمة السر غير صحيحة أو الملف تالف', '❌ Incorrect password or corrupted file'));
                          }
                        }
                      }());
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _updateRestoreProgressNotif(int pct, {bool done = false}) async {
    try {
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          'p2p_backup_progress',
          'Backup & Restore Progress',
          importance: Importance.low,
          priority: Priority.low,
          onlyAlertOnce: true,
          ongoing: !done,
          showProgress: !done,
          maxProgress: 100,
          progress: pct.clamp(0, 100),
        ),
      );
      await _notifications.show(
        8899,
        done ? tr('✅ اكتملت استعادة النسخة الاحتياطية', '✅ Backup Restore Complete') : tr('جارٍ استعادة الملفات والدردشات...', 'Restoring chats & media...'),
        done ? tr('تمت استعادة جميع حساباتك ودردشاتك وملفاتك بنجاح 100%', 'All chats, contacts & media restored 100%') : '$pct%',
        details,
      );
    } catch (_) {}
  }

  Future<void> _applyRestoredBackupJson(String jsonStr) async {
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    final nid = (map['nid'] ?? '').toString();
    final pub = (map['pub'] ?? '').toString();
    final sec = (map['sec'] ?? '').toString();
    final name = (map['name'] ?? '').toString();
    final st = (map['st'] ?? '').toString();
    if (nid.isEmpty || pub.isEmpty || sec.isEmpty) throw Exception('invalid');
    await _updateRestoreProgressNotif(10);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('node_id', nid);
    await prefs.setString('pub_key', pub);
    await prefs.setString('sec_key', sec);
    if (name.isNotEmpty) await prefs.setString('display_name', name);
    if (st.isNotEmpty) await prefs.setString('display_status', st);
    for (final item in ((map['contacts'] as List?) ?? [])) {
      if (item is Map<String, dynamic>) {
        if (item.containsKey('nodeId')) {
          final c = PeerContact.fromJson(item);
          _contacts[c.nodeId] = c;
        } else {
          final cNid = (item['n'] ?? '').toString();
          if (cNid.isNotEmpty) {
            _contacts[cNid] = PeerContact(nodeId: cNid, name: (item['m'] ?? cNid).toString(), publicKeyB64: (item['p'] ?? '').toString(), irohId: (item['i'] ?? '').toString(), status: (item['s'] ?? '').toString(), lastIp: '', port: 45454);
          }
        }
      }
    }
    await _updateRestoreProgressNotif(30);
    final docs = await getApplicationDocumentsDirectory();
    final mediaBlob = (map['mediaFiles'] as Map?) ?? {};
    final restoredPaths = <String, String>{};
    int mIdx = 0;
    for (final entry in mediaBlob.entries) {
      mIdx++;
      try {
        final origName = entry.key.toString();
        final b64 = entry.value.toString();
        if (b64.isNotEmpty) {
          final outF = File('${docs.path}/restored_${DateTime.now().microsecondsSinceEpoch}_$origName');
          await outF.writeAsBytes(base64Decode(b64));
          restoredPaths[origName] = outF.path;
        }
      } catch (_) {}
      if (mediaBlob.isNotEmpty && mIdx % 2 == 0) {
        await _updateRestoreProgressNotif(30 + ((mIdx * 55) ~/ mediaBlob.length));
      }
    }
    final existingIds = _messages.map((e) => e.id).toSet();
    for (final mItem in ((map['messages'] as List?) ?? [])) {
      if (mItem is Map<String, dynamic>) {
        final fn = (mItem['fileName'] ?? '').toString();
        if (fn.isNotEmpty && restoredPaths.containsKey(fn)) {
          mItem['filePath'] = restoredPaths[fn];
        }
        final msgObj = ChatMessage.fromJson(mItem);
        if (!existingIds.contains(msgObj.id)) _messages.add(msgObj);
      }
    }
    setState(() {
      _myNodeId = nid; _myPublicKey = pub; _mySecretKey = sec;
      if (name.isNotEmpty) { _myName = name; _nameCtrl.text = name; }
      if (st.isNotEmpty) { _myStatus = st; _statusCtrl.text = st; }
    });
    await _saveLocalData();
    await _updateRestoreProgressNotif(100, done: true);
    unawaited(_startIrohInternetEngine());
  }

  Future<bool> _processInviteString(String raw) async {
    final trimmed = raw.trim();
    if (trimmed.startsWith('p2pdirect-backup://')) {
      final b64Part = trimmed.substring('p2pdirect-backup://'.length);
      final pwCtrl = TextEditingController();
      if (!mounted) return false;
      final ok = await showDialog<bool>(context: context, builder: (dCtx) => AlertDialog(
        title: Text(tr('استعادة من باركود النقل المشفر', 'Restore from Encrypted QR')),
        content: TextField(controller: pwCtrl, obscureText: true, decoration: InputDecoration(labelText: tr('أدخل كلمة سر النسخة الاحتياطية', 'Enter Backup Password'))),
        actions: [TextButton(onPressed: () => Navigator.pop(dCtx, false), child: Text(tr('إلغاء', 'Cancel'))), FilledButton(onPressed: () => Navigator.pop(dCtx, true), child: Text(tr('استعادة', 'Restore')))],
      ));
      if (ok != true) return false;
      try {
        final pw = pwCtrl.text.trim();
        final enc = base64Url.decode(base64Url.normalize(b64Part));
        final kb = utf8.encode(pw);
        final dec = Uint8List.fromList([for (int i = 0; i < enc.length; i++) enc[i] ^ kb[i % kb.length] ^ ((i * 31) & 0xFF)]);
        await _applyRestoredBackupJson(utf8.decode(zlib.decode(dec)));
        return true;
      } catch (_) {
        if (mounted) await _showCenterStatusOverlay(context, success: false, message: tr('❌ كلمة السر غير صحيحة', '❌ Wrong password'));
        return false;
      }
    }
    if (trimmed == 'p2pdirect://call/answer') {
      _stopIncomingCallRingLoop();
      if (WebRtcCallBus.instance.onAnswerFromBanner != null) {
        WebRtcCallBus.instance.onAnswerFromBanner!();
      } else {
        WebRtcCallBus.pendingAction = 'answer';
      }
      return true;
    }
    if (trimmed == 'p2pdirect://call/decline') {
      _stopIncomingCallRingLoop();
      if (WebRtcCallBus.instance.onDeclineFromBanner != null) {
        WebRtcCallBus.instance.onDeclineFromBanner!();
      } else {
        WebRtcCallBus.pendingAction = 'decline';
      }
      return true;
    }
    String b64Part = '';
    if (trimmed.startsWith('p2pdirect://connect?d=')) {
      b64Part = trimmed.substring('p2pdirect://connect?d='.length);
    } else if (trimmed.startsWith('P2P://')) {
      b64Part = trimmed.substring(6);
    } else {
      return false;
    }
    try {
      final decoded = utf8.decode(base64Url.decode(base64Url.normalize(b64Part)));
      final map = jsonDecode(decoded) as Map<String, dynamic>;
      final peerId = (map['i'] ?? map['nodeId'] ?? '').toString();
      final pubKey = (map['k'] ?? map['publicKeyB64'] ?? '').toString();
      final peerName = (map['n'] ?? map['name'] ?? peerId).toString();
      final peerIp = (map['a'] ?? map['ip'] ?? '').toString();
      final peerIroh = (map['r'] ?? '').toString();
      final peerPort = (map['p'] ?? map['port'] ?? messagePort) as int;
      if (peerId.isEmpty || pubKey.isEmpty || peerId == _myNodeId || peerIroh.isEmpty) {
        if (mounted) {
          unawaited(_showCenterStatusOverlay(
            context,
            success: false,
            message: tr('لم ينجح مسح الباركود، يرجى إعادة مسح الباركود', 'QR scan failed, please scan the QR code again'),
          ));
        }
        return false;
      }
      final peer = PeerContact(
        nodeId: peerId,
        name: peerName,
        publicKeyB64: pubKey,
        irohId: peerIroh,
        lastIp: peerIp,
        port: peerPort,
        lastSeenMs: DateTime.now().millisecondsSinceEpoch,
      );
      setState(() {
        _contacts[peer.nodeId] = peer;
        _tabIndex = 0;
      });
      await _saveLocalData();
      if (mounted) {
        unawaited(_showCenterStatusOverlay(
          context,
          success: true,
          message: tr('تمت إضافة جهة الاتصال بنجاح', 'Contact added successfully'),
        ));
      }
      unawaited(_sendHandshakeToPeer(peer));
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted && _contacts.containsKey(peer.nodeId)) {
          unawaited(_sendHandshakeToPeer(_contacts[peer.nodeId]!));
        }
      });
      await _broadcastEncryptedPresence();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _openQrScanner() async {
    final status = await Permission.camera.request();
    if (!status.isGranted) return;
    if (!mounted) return;
    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => QrScannerScreen(isArabic: ar)),
    );
    if (scanned != null && scanned.isNotEmpty) {
      final ok = await _processInviteString(scanned);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? (tr('✅ تمت إضافة جهة الاتصال بنجاح!', '✅ Contact added!'))
            : (tr('❌ رمز QR غير صالح', '❌ Invalid QR code'))),
      ));
    }
  }

  void _showNewChatSheet() {
    final isDarkSheet = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDarkSheet ? const Color(0xFF18181B) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDBEAFE),
                  child: Icon(Icons.person_add_rounded, color: Color(0xFF0F172A)),
                ),
                title: Text(tr('جهة اتصال جديدة', 'New Contact'),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  showModalBottomSheet(
                    context: context,
                    backgroundColor: isDarkSheet ? const Color(0xFF18181B) : Colors.white,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
                    ),
                    builder: (c2) => SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: Color(0xFFDBEAFE),
                                child: Icon(Icons.qr_code_scanner_rounded, color: Color(0xFF0F172A)),
                              ),
                              title: Text(tr('مسح باركود صديق', 'Scan Friend QR'),
                                  style: const TextStyle(fontWeight: FontWeight.bold)),
                              onTap: () {
                                Navigator.pop(c2);
                                _openQrScanner();
                              },
                            ),
                            ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: Color(0xFFDBEAFE),
                                child: Icon(Icons.qr_code_2_rounded, color: Color(0xFF0F172A)),
                              ),
                              title: Text(tr('إظهار باركودي', 'Show My QR Code'),
                                  style: const TextStyle(fontWeight: FontWeight.bold)),
                              onTap: () {
                                Navigator.pop(c2);
                                setState(() => _tabIndex = 2);
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDBEAFE),
                  child: Icon(Icons.group_add_rounded, color: Color(0xFF0F172A)),
                ),
                title: Text(tr('إنشاء مجموعة', 'Create Group'),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showCreateGroupDialog();
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDBEAFE),
                  child: Icon(Icons.paste_rounded, color: Color(0xFF0F172A)),
                ),
                title: Text(tr('لصق رابط الدعوة', 'Paste Invite Link'),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showPasteCodeDialog();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPasteCodeDialog() {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('لصق رابط الدعوة', 'Paste Invite Link')),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: 'p2pdirect://...',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('إلغاء', 'Cancel'))),
          FilledButton(
            onPressed: () async {
              final ok = await _processInviteString(ctrl.text);
              if (ok && ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(tr('إضافة', 'Add')),
          ),
        ],
      ),
    );
  }

  Future<Uint8List> _compressAvatarBytes(Uint8List rawBytes) async {
    try {
      final codec = await ui.instantiateImageCodec(rawBytes, targetWidth: 128);
      final frame = await codec.getNextFrame();
      final byteData = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData != null) return byteData.buffer.asUint8List();
    } catch (_) {}
    return rawBytes;
  }

  Future<void> _pickMyAvatar() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    if (res == null || res.files.single.path == null) return;
    final src = File(res.files.single.path!);
    final dir = await getApplicationDocumentsDirectory();
    final avDir = Directory('${dir.path}/avatars');
    await avDir.create(recursive: true);
    if (_myAvatarPath.isNotEmpty && File(_myAvatarPath).existsSync()) {
      await FileImage(File(_myAvatarPath)).evict();
      try { await File(_myAvatarPath).delete(); } catch (_) {}
    }
    final ver = DateTime.now().millisecondsSinceEpoch;
    final dst = File('${avDir.path}/my_avatar_$ver.jpg');
    final rawBytes = await src.readAsBytes();
    final compBytes = await _compressAvatarBytes(rawBytes);
    await dst.writeAsBytes(compBytes);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('avatar_path', dst.path);
    await prefs.setString('my_avatar_path', dst.path);
    await prefs.setString('my_avatar_b64', base64Encode(compBytes));
    await prefs.setInt('my_profile_ver', ver);
    setState(() {
      _myAvatarPath = dst.path;
      _myProfileVer = ver;
    });
    await _syncProfileToAllPeers();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _tabIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _tabIndex != 0) {
          setState(() => _tabIndex = 0);
        }
      },
      child: Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: null,
      child: Builder(builder: (ctx) {
        final isTablet = MediaQuery.of(ctx).size.width >= 720;
        final selPeer = (_tabletSelectedPeerId != null && _contacts.containsKey(_tabletSelectedPeerId))
            ? _contacts[_tabletSelectedPeerId]!
            : null;
        final mainNavScaffold = Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              const Icon(Icons.shield_rounded, color: Color(0xFF10B981)),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_tabIndex == 0 ? (tr('الدردشات', 'Chats')) : _tabIndex == 1 ? (tr('المكالمات', 'Calls')) : (tr('الإعدادات', 'Settings')),
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  Text(tr('متصل مباشر', 'Direct Connected'), style: TextStyle(fontSize: 11, color: _adaptiveInk(context))),
                ],
              ),
            ],
          ),
          actions: [
            IconButton(icon: const Icon(Icons.qr_code_scanner_rounded), tooltip: tr('مسح باركود صديق', 'Scan Friend QR'), onPressed: _openQrScanner),
          ],
        ),
        body: IndexedStack(index: _tabIndex, children: [_buildChatsTab(), _buildCallsTab(), _buildIdentityTab()]),
        floatingActionButton: _tabIndex == 0
            ? FloatingActionButton(backgroundColor: const Color(0xFF047857), foregroundColor: Colors.white, onPressed: _showNewChatSheet, child: const Icon(Icons.add_rounded, size: 28))
            : null,
        bottomNavigationBar: NavigationBar(
          indicatorColor: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF1D4ED8).withValues(alpha: 0.42)
              : const Color(0xFFBFDBFE),
          selectedIndex: _tabIndex,
          onDestinationSelected: (i) {
            setState(() {
              _tabIndex = i;
              if (i == 1) _missedCallsCount = 0;
            });
            if (i == 1 && _activeMissedNotifIds.isNotEmpty) {
              for (final nid in _activeMissedNotifIds.toList()) {
                unawaited(_notifications.cancel(nid));
              }
              _activeMissedNotifIds.clear();
            }
          },
          destinations: [
            NavigationDestination(icon: const Icon(Icons.chat_outlined), selectedIcon: const Icon(Icons.chat_rounded, color: Color(0xFF1E40AF)), label: tr('الدردشات', 'Chats')),
            NavigationDestination(
              icon: Badge(isLabelVisible: _missedCallsCount > 0, label: Text('$_missedCallsCount'), child: const Icon(Icons.call_outlined)),
              selectedIcon: Badge(isLabelVisible: _missedCallsCount > 0, label: Text('$_missedCallsCount'), child: const Icon(Icons.call_rounded, color: Color(0xFF1E40AF))),
              label: tr('المكالمات', 'Calls'),
            ),
            NavigationDestination(icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings_rounded, color: Color(0xFF1E40AF)), label: tr('الإعدادات', 'Settings')),
          ],
        ),
      );
        if (!isTablet) return mainNavScaffold;
        return Scaffold(
          body: Row(
            children: [
              SizedBox(width: 375, child: mainNavScaffold),
              VerticalDivider(width: 1, thickness: 1, color: Theme.of(ctx).dividerColor.withValues(alpha: 0.25)),
              Expanded(
                child: selPeer != null
                    ? KeyedSubtree(
                        key: ValueKey('tab_chat_${selPeer.nodeId}'),
                        child: _buildChatScreenForPeer(selPeer, widget.isArabic),
                      )
                    : Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(color: const Color(0xFF10B981).withValues(alpha: 0.12), shape: BoxShape.circle),
                              child: const Icon(Icons.shield_rounded, color: Color(0xFF10B981), size: 54),
                            ),
                            const SizedBox(height: 16),
                            const Text('Direct', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 6),
                            Text(
                              tr('اختر محادثة من القائمة للبدء', 'Select a chat from the list to start'),
                              style: TextStyle(fontSize: 14.5, color: _adaptiveInk(ctx)),
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        );
      }),
      ),
    );
  }

  int _lastFlushReactMs = 0;

  Future<void> _flushPendingReactions() async {
    if (_pendingReactions.isEmpty) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastFlushReactMs < 1500) return;
    _lastFlushReactMs = nowMs;
    final sortedReacts = List<Map<String, dynamic>>.from(_pendingReactions)
      ..sort((a, b) => ((a['reactTs'] as num?)?.toInt() ?? 0).compareTo((b['reactTs'] as num?)?.toInt() ?? 0));
    for (final item in sortedReacts) {
      final peer = _contacts[item['peerNodeId']];
      if (peer != null) {
        unawaited(_sendControlSignal(peer, 'REACT', {
          'targetMsgId': item['targetMsgId'],
          'emoji': item['emoji'],
          'reactTs': item['reactTs'],
        }));
      }
    }
  }

  void _deleteChatOrGroupLocal(String peerOrGroupId) {
    final msgIds = _messages.where((m) => m.peerNodeId == peerOrGroupId).map((m) => m.id).toList();
    for (final id in msgIds) {
      _removeMessageAndFileById(id);
    }
    final c = _contacts.remove(peerOrGroupId);
    if (c != null && c.avatarPath.isNotEmpty) {
      _fileExistsMemo.remove(c.avatarPath);
      try {
        final f = File(c.avatarPath);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
    _groupAdmins.remove(peerOrGroupId);
    _disappearHours.remove(peerOrGroupId);
  }

  void _confirmDeleteChatItem(PeerContact peer) {
    final isGroup = peer.nodeId.startsWith('GRP_');
    final isAdmin = isGroup && _groupAdmins[peer.nodeId] == _myNodeId;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isGroup
            ? (tr('حذف المجموعة', 'Delete Group'))
            : (tr('حذف الدردشة', 'Delete Chat'))),
        content: Text(tr('هل تريد حذف "${peer.name}" وجميع رسائلها وملفاتها من هاتفك؟', 'Delete "${peer.name}" and all its messages & media?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('إلغاء', 'Cancel'))),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              _deleteChatOrGroupLocal(peer.nodeId);
              await _saveLocalData();
              if (mounted) setState(() {});
            },
            child: Text(tr('حذف لدي', 'Delete for me'), style: const TextStyle(color: Colors.redAccent)),
          ),
          if (isAdmin)
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () async {
                Navigator.pop(ctx);
                final memberIds = peer.irohId.split(',').where((e) => e.isNotEmpty).toList();
                for (final mid in memberIds) {
                  final mPeer = _contacts[mid];
                  if (mPeer != null) {
                    unawaited(_sendControlSignal(mPeer, 'GRP_DELETE', {'groupId': peer.nodeId}));
                  }
                }
                _deleteChatOrGroupLocal(peer.nodeId);
                await _saveLocalData();
                if (mounted) setState(() {});
              },
              child: Text(tr('حذف للجميع', 'Delete for all')),
            ),
        ],
      ),
    );
  }

  void _removeMessageAndFileById(String msgId) {
    final toRemove = _messages.where((m) => m.id == msgId).toList();
    for (final m in toRemove) {
      if (m.filePath != null && m.filePath!.isNotEmpty) {
        _fileExistsMemo.remove(m.filePath!);
        try {
          final f = File(m.filePath!);
          if (f.existsSync()) f.deleteSync();
        } catch (_) {}
      }
    }
    _messages.removeWhere((m) => m.id == msgId);
  }

  Future<void> _deleteMessageAction(PeerContact peer, ChatMessage msg, bool forEveryone) async {
    _removeMessageAndFileById(msg.id);
    await _saveLocalData();
    if (mounted) setState(() {});
    if (forEveryone) {
      if (peer.nodeId.startsWith('GRP_')) {
        for (final mid in peer.irohId.split(',').where((e) => e.isNotEmpty)) {
          final mPeer = _contacts[mid];
          if (mPeer != null) unawaited(_sendControlSignal(mPeer, 'DEL_MSG', {'targetMsgId': msg.id}));
        }
      } else {
        unawaited(_sendControlSignal(peer, 'DEL_MSG', {'targetMsgId': msg.id}));
      }
    }
  }

  Future<void> _setDisappearTimer(PeerContact peer, int hours) async {
    _disappearHours[peer.nodeId] = hours;
    await _saveLocalData();
    if (mounted) setState(() {});
    if (!peer.nodeId.startsWith('GRP_')) {
      unawaited(_sendControlSignal(peer, 'SET_TIMER', {'hours': hours}));
    }
  }

  void _purgeExpiredMessages() {
    final now = DateTime.now().millisecondsSinceEpoch;
    bool removedAny = false;
    final expiredIds = <String>[];
    for (final m in _messages) {
      final hrs = _disappearHours[m.peerNodeId] ?? 0;
      if (hrs > 0 && (now - m.timestampMs) >= hrs * 3600 * 1000) {
        expiredIds.add(m.id);
      }
    }
    if (expiredIds.isNotEmpty) {
      for (final id in expiredIds) {
        _removeMessageAndFileById(id);
      }
      removedAny = true;
    }
    if (removedAny) {
      unawaited(_saveLocalData());
      if (mounted) setState(() {});
    }
  }

  Future<void> _sendReactionToPeer(
      PeerContact peer, ChatMessage targetMsg, String? emoji) async {
    final reactTs = DateTime.now().microsecondsSinceEpoch;
    setState(() {
      targetMsg.reaction = emoji;
    });
    _messagesRevision.value++;
    unawaited(_saveLocalData());
    _pendingReactions.removeWhere((r) => r['targetMsgId'] == targetMsg.id);
    _pendingReactions.add({
      'peerNodeId': peer.nodeId,
      'targetMsgId': targetMsg.id,
      'emoji': emoji ?? '',
      'reactTs': reactTs,
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pending_reactions', jsonEncode(_pendingReactions));
    await _saveLocalData();
    await _sendControlSignal(peer, 'REACT', {
      'targetMsgId': targetMsg.id,
      'emoji': emoji ?? '',
      'reactTs': reactTs,
    });
  }


  final Set<String> _handledCallOfferKeys = {};
  final Set<String> _endedCallIds = {};
  final Map<String, Set<String>> _groupDeliveredMembers = {};

  void _handleWebRtcSignal(
      String kind, String fromId, String fromName, Map<String, dynamic> data) {
    final peer = _contacts[fromId];
    if (peer == null || !mounted) return;
    DirectDiagLog.instance.log('CALL_SIG', 'kind=$kind from=$fromName($fromId) fg=$_appIsInForeground');
    if (kind == 'CALL_OFFER') {
      final sentMs = int.tryParse('${data['sentMs'] ?? 0}') ?? 0;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final rawCallId = (data['callId'] ?? '').toString();
      final sdpRaw = (data['sdp'] ?? '').toString();
      final offerKey = '${fromId}_${rawCallId.isNotEmpty ? rawCallId : sdpRaw.hashCode}';
      if (rawCallId.isNotEmpty && _endedCallIds.contains(rawCallId)) return;
      final isVidLog = (data['video'] == true || data['video'].toString().toLowerCase() == 'true');
      if (sentMs > 0 && (nowMs - sentMs) > 9000) {
        if (_handledCallOfferKeys.contains(offerKey)) return;
        _handledCallOfferKeys.add(offerKey);
        _callLogs.insert(0, CallLogItem(id: '${nowMs}', peerNodeId: peer.nodeId, peerName: peer.name, isVideo: isVidLog, isIncoming: true, isMissed: true, timestampMs: nowMs));
        unawaited(_saveLocalData());
        if (mounted) {
          setState(() {
            if (_tabIndex != 1) _missedCallsCount++;
          });
        }
        final missedId = 8800 + (peer.nodeId.hashCode.abs() % 500);
        unawaited(_notifications.show(
          missedId,
          peer.name,
          isVidLog ? tr('📹 مكالمة فيديو فائتة', '📹 Missed video call') : tr('📞 مكالمة صوتية فائتة', '📞 Missed voice call'),
          const NotificationDetails(
            android: AndroidNotificationDetails('p2p_missed_calls_v2', 'Missed Calls', importance: Importance.high, priority: Priority.high, category: AndroidNotificationCategory.call),
          ),
        ));
        return;
      }
      if (_handledCallOfferKeys.contains(offerKey)) return;
      _handledCallOfferKeys.add(offerKey);
      if (_handledCallOfferKeys.length > 80) {
        _handledCallOfferKeys.remove(_handledCallOfferKeys.first);
      }
      if (WebRtcCallBus.instance.isScreenOpen || GroupCallBus.instance.isScreenOpen) {
        if (WebRtcCallBus.instance.wasAnswered && _incomingCallerPeer?.nodeId != fromId && mounted) {
          unawaited(_sendControlSignal(peer, 'CALL_RING', {'callId': data['callId']}));
          unawaited(_nativeCh.invokeMethod('playCallWaitingTone'));
          DirectCallEngine.instance.presentCallWaiting(WaitingCallOffer(
            fromId: peer.nodeId,
            fromName: peer.name,
            isVideo: isVidLog,
            isGroup: false,
            rawPayload: data,
            receivedAtMs: DateTime.now().millisecondsSinceEpoch,
          ));
        }
        return;
      }
      unawaited(_nativeCh.invokeMethod('resetRingMute'));
      unawaited(_sendControlSignal(peer, 'CALL_RING', {'callId': data['callId']}));
      _currentCallIsIncoming = true;
      _incomingCallerPeer = peer;
      WebRtcCallBus.instance.isScreenOpen = true;
      WebRtcCallBus.instance.openedFromBackground = !_appIsInForeground;
      _callLogs.insert(0, CallLogItem(id: '${DateTime.now().millisecondsSinceEpoch}', peerNodeId: peer.nodeId, peerName: peer.name, isVideo: isVidLog, isIncoming: true, timestampMs: DateTime.now().millisecondsSinceEpoch));
      unawaited(_saveLocalData());
      final sdp = (data['sdp'] ?? '').toString();
      final isVideo =
          (data['video'] == true || data['video'].toString().toLowerCase() == 'true');
      unawaited(_nativeCh.invokeMethod('setCallScreenLockMode', {'enabled': true, 'wasOutside': !_appIsInForeground}));
      if (!_appIsInForeground) {
        unawaited(_showIncomingCallNotification(peer.name, isVideo));
      }
      if (mounted) setState(() {});
      try {
        Navigator.of(context, rootNavigator: true).push(
          PageRouteBuilder(
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            pageBuilder: (_, __, ___) => WebRtcCallScreen(
              peerNodeId: peer.nodeId,
              peerName: peer.name,
              peerAvatarPath: peer.avatarPath,
              isIncoming: true,
              isVideo: isVideo,
              remoteOfferSdp: sdp,
              isArabic: widget.isArabic,
              onSendSignal: (k, p) {
                if (k == 'CALL_ANSWER' || k == 'CALL_END') {
                  _stopIncomingCallRingLoop();
                }
                return _sendControlSignal(peer, k, p);
              },
            ),
          ),
        ).then((_) {
          WebRtcCallBus.instance.isScreenOpen = false;
          WebRtcCallBus.instance.lastOfferId = null;
          _stopIncomingCallRingLoop();
          unawaited(_startIrohInternetEngine());
        });
      } catch (_) {
        WebRtcCallBus.instance.isScreenOpen = false;
      }
    } else {
      if (kind == 'VIEW_ONCE_OPENED') {
        final targetId = (data['msgId'] ?? '').toString();
        final idx = _messages.indexWhere((m) => m.id == targetId);
        if (idx != -1) {
          final oldM = _messages[idx];
          _messages[idx] = ChatMessage(
            id: oldM.id,
            peerNodeId: oldM.peerNodeId,
            isMe: oldM.isMe,
            text: '[VIEWED_ONCE]',
            fileName: null,
            filePath: null,
            timestampMs: oldM.timestampMs,
            sentToNet: oldM.sentToNet,
            delivered: oldM.delivered,
            reaction: oldM.reaction,
          );
          _messagesRevision.value++;
          unawaited(_saveLocalData());
          if (mounted) setState(() {});
        }
        return;
      }
      if (kind == 'CALL_END') {
        final endCallId = (data['callId'] ?? '').toString();
        if (endCallId.isNotEmpty) _endedCallIds.add(endCallId);
        WebRtcCallBus.instance.dispatch(fromId, kind, data);
        final wasOut = WebRtcCallBus.instance.openedFromBackground;
        WebRtcCallBus.instance.openedFromBackground = false;
        WebRtcCallBus.instance.isScreenOpen = false;
        WebRtcCallBus.instance.lastOfferId = null;
        _stopIncomingCallRingLoop();
        unawaited(_notifications.cancel(9100));
        unawaited(_nativeCh.invokeMethod('setCallScreenLockMode', {'enabled': false, 'wasOutside': wasOut}));
        unawaited(_startIrohInternetEngine());
        if (_currentCallIsIncoming && !WebRtcCallBus.instance.wasAnswered) {
          final idx = _callLogs.indexWhere((c) => c.peerNodeId == peer.nodeId && c.isIncoming && !c.isMissed);
          final wasVid = idx != -1 ? _callLogs[idx].isVideo : WebRtcCallBus.instance.lastCallIsVideo;
          if (idx != -1) {
            _callLogs[idx].isMissed = true;
            unawaited(_saveLocalData());
          }
          if (mounted) {
            setState(() {
              if (_tabIndex != 1) _missedCallsCount++;
            });
          }
          final missedId = 8800 + (peer.nodeId.hashCode.abs() % 500);
          _activeMissedNotifIds.add(missedId);
          unawaited(_notifications.show(
            missedId,
            peer.name,
            wasVid
                ? (tr('📹 مكالمة فيديو فائتة', '📹 Missed video call'))
                : (tr('📞 مكالمة صوتية فائتة', '📞 Missed voice call')),
            NotificationDetails(
              android: AndroidNotificationDetails(
                'p2p_missed_calls',
                tr('المكالمات الفائتة', 'Missed Calls'),
                importance: Importance.high,
                priority: Priority.high,
                playSound: true,
                enableVibration: true,
                autoCancel: true,
              ),
            ),
          ));
        }
        _currentCallIsIncoming = false;
      }
      if (kind == 'CALL_ANSWER') {
        _stopIncomingCallRingLoop();
      }
      WebRtcCallBus.instance.dispatch(fromId, kind, data);
    }
  }

  final Set<String> _handledGroupCallIds = <String>{};
  Timer? _pendingMsgSweepTimer;
  final Map<String, Map<String, dynamic>> _activeGroupCalls = <String, Map<String, dynamic>>{};

  void _requestToJoinActiveGroupCall(PeerContact groupPeer) {
    final info = _activeGroupCalls[groupPeer.nodeId];
    if (info == null || WebRtcCallBus.instance.isScreenOpen || GroupCallBus.instance.isScreenOpen) return;
    final roomId = (info['roomId'] ?? '').toString();
    final hostId = (info['hostId'] ?? '').toString();
    final hostPeer = _contacts[hostId] ?? PeerContact(nodeId: hostId, name: (info['hostName'] ?? 'Host').toString(), publicKeyB64: '');
    GroupCallBus.instance.isScreenOpen = true;
    unawaited(_startIrohInternetEngine());
    final allGrp = <String, PeerContact>{hostId: hostPeer};
    for (final mid in groupPeer.irohId.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty && e != _myNodeId)) {
      if (_contacts.containsKey(mid)) allGrp[mid] = _contacts[mid]!;
    }
    Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, __, ___) => GroupWebRtcCallScreen(
        roomId: roomId, groupId: groupPeer.nodeId, groupName: groupPeer.name, groupAvatarPath: groupPeer.avatarPath,
        myNodeId: _myNodeId, myName: _myName, members: {hostId: hostPeer}, allGroupMembers: allGrp,
        isIncoming: false, isVideo: info['isVideo'] == true, isArabic: ar, isRequestingJoin: true, hostPeerId: hostId,
        onSendToMember: (t, k, p) => _sendControlSignal(t, k, p),
      ),
    )).then((_) { GroupCallBus.instance.isScreenOpen = false; _stopIncomingCallRingLoop(); unawaited(_startIrohInternetEngine()); });
  }

  void _startGroupWebRtcCall(PeerContact groupPeer, bool isVideo) {
    if (WebRtcCallBus.instance.isScreenOpen || GroupCallBus.instance.isScreenOpen) return;
    unawaited(_startIrohInternetEngine());
    final memberIds = groupPeer.irohId.split(',').map((e) => e.trim())
        .where((id) => id != _myNodeId && _contacts.containsKey(id))
        .take(9)
        .toList();
    if (memberIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('لا يوجد أعضاء متاحون في المجموعة حالياً', 'No group members available right now'))),
      );
      return;
    }
    final roomId = 'gcall_${groupPeer.nodeId}_${DateTime.now().millisecondsSinceEpoch}';
    GroupCallBus.instance.isScreenOpen = true;
    unawaited(_startIrohInternetEngine());
    _callLogs.insert(
      0,
      CallLogItem(
        id: '${DateTime.now().millisecondsSinceEpoch}',
        peerNodeId: groupPeer.nodeId,
        peerName: groupPeer.name,
        isVideo: isVideo,
        isIncoming: false,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    unawaited(_saveLocalData());
    final membersMap = <String, PeerContact>{
      for (final id in memberIds) id: _contacts[id]!,
    };
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, __, ___) => GroupWebRtcCallScreen(
          roomId: roomId,
          groupId: groupPeer.nodeId,
          groupName: groupPeer.name,
          groupAvatarPath: groupPeer.avatarPath,
          myNodeId: _myNodeId,
          myName: _myName,
          members: membersMap,
          allGroupMembers: membersMap,
          isIncoming: false,
          isVideo: isVideo,
          isArabic: ar,
          onSendToMember: (targetPeer, sigKind, payload) => _sendControlSignal(targetPeer, sigKind, payload),
        ),
      ),
    ).then((_) {
      GroupCallBus.instance.isScreenOpen = false;
      _stopIncomingCallRingLoop();
      unawaited(_startIrohInternetEngine());
    });
  }

  void _handleGroupWebRtcSignal(String kind, String fromId, String fromName, Map<String, dynamic> data) {
    final roomId = (data['roomId'] ?? '').toString();
    final groupId = (data['groupId'] ?? '').toString();
    final groupName = (data['groupName'] ?? '').toString();
    DirectDiagLog.instance.log('GRP_CALL_SIG', 'kind=$kind from=$fromName($fromId) fg=$_appIsInForeground');
    if (kind == 'GRP_CALL_ACTIVE') {
      final gid = (data['groupId'] ?? '').toString();
      if (gid.isNotEmpty) {
        _activeGroupCalls[gid] = {'roomId': roomId, 'groupId': gid, 'hostId': fromId, 'hostName': fromName, 'seenMs': DateTime.now().millisecondsSinceEpoch, 'isVideo': (data['video'] == true || data['video'].toString().toLowerCase() == 'true')};
        _messagesRevision.value++;
        if (mounted) setState(() {});
      }
      return;
    }
    if (kind == 'GRP_CALL_ENDED') {
      final gid = (data['groupId'] ?? '').toString();
      if (gid.isNotEmpty && _activeGroupCalls.remove(gid) != null) {
        _messagesRevision.value++;
        if (mounted) setState(() {});
      }
      GroupCallBus.instance.dispatch(fromId, fromName, kind, data);
      return;
    }
    if (kind == 'GRP_CALL_RING') {
      final sentMs = int.tryParse('${data['sentMs'] ?? 0}') ?? 0;
      if (sentMs > 0 && (DateTime.now().millisecondsSinceEpoch - sentMs) > 15000) return;
      if (roomId.isEmpty || _handledGroupCallIds.contains(roomId)) return;
      _handledGroupCallIds.add(roomId);
      if (_handledGroupCallIds.length > 40) {
        _handledGroupCallIds.remove(_handledGroupCallIds.first);
      }
      if (GroupCallBus.instance.isScreenOpen) {
        GroupCallBus.instance.dispatch(fromId, fromName, 'GRP_CALL_AUTO_MERGE', {
          ...data,
          'fromId': fromId,
          'fromName': fromName,
        });
        return;
      }
      if (WebRtcCallBus.instance.isScreenOpen) {
        if (mounted) {
          final callerTitle = groupName.isNotEmpty ? '$fromName ($groupName)' : fromName;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 8),
              backgroundColor: const Color(0xFF1E293B),
              content: Text(
                tr('📞 مكالمة جماعية واردة من $callerTitle أثناء انشغالك', '📞 Incoming group call from $callerTitle while busy'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          );
        }
        return;
      }
      final isVideo = (data['video'] == true || data['video'].toString().toLowerCase() == 'true');
      final rawParticipants = (data['participants'] is List) ? List<String>.from(data['participants']) : <String>[];
      final allIds = <String>{fromId, ...rawParticipants}..remove(_myNodeId);
      final membersMap = <String, PeerContact>{};
      for (final id in allIds.take(9)) {
        if (_contacts.containsKey(id)) {
          membersMap[id] = _contacts[id]!;
        } else if (id == fromId) {
          membersMap[id] = PeerContact(nodeId: fromId, name: fromName.isNotEmpty ? fromName : 'Member', publicKeyB64: '');
        }
      }
      GroupCallBus.instance.isScreenOpen = true;
      final displayTitle = groupName.isNotEmpty ? groupName : (_contacts[groupId]?.name ?? fromName);
      _callLogs.insert(
        0,
        CallLogItem(
          id: '${DateTime.now().millisecondsSinceEpoch}',
          peerNodeId: groupId.isNotEmpty ? groupId : fromId,
          peerName: displayTitle,
          isVideo: isVideo,
          isIncoming: true,
          timestampMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      unawaited(_saveLocalData());
      final wasOutsideGrp = !_appIsInForeground;
      GroupCallBus.instance.openedFromBackground = wasOutsideGrp;
      unawaited(_nativeCh.invokeMethod('setCallScreenLockMode', {'enabled': true, 'wasOutside': wasOutsideGrp}));
      unawaited(_showIncomingCallNotification(displayTitle, isVideo));
      if (mounted) setState(() {});
      final allGrpMembers = <String, PeerContact>{};
      final grpObj = _contacts[groupId];
      if (grpObj != null) {
        for (final mid in grpObj.irohId.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty && e != _myNodeId)) {
          if (_contacts.containsKey(mid)) allGrpMembers[mid] = _contacts[mid]!;
        }
      }
      allGrpMembers.addAll(membersMap);
      Navigator.of(context, rootNavigator: true).push(
        PageRouteBuilder(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (_, __, ___) => GroupWebRtcCallScreen(
            roomId: roomId,
            groupId: groupId,
            groupName: displayTitle,
            groupAvatarPath: grpObj?.avatarPath ?? '',
            myNodeId: _myNodeId,
            myName: _myName,
            members: membersMap,
            allGroupMembers: allGrpMembers,
            isIncoming: true,
            isVideo: isVideo,
            isArabic: ar,
            onSendToMember: (targetPeer, sigKind, payload) {
              if (sigKind == 'GRP_CALL_JOIN' || sigKind == 'GRP_CALL_LEAVE') {
                _stopIncomingCallRingLoop();
              }
              return _sendControlSignal(targetPeer, sigKind, payload);
            },
          ),
        ),
      ).then((_) {
        GroupCallBus.instance.isScreenOpen = false;
        _stopIncomingCallRingLoop();
        unawaited(_startIrohInternetEngine());
      });
      return;
    }
    if (kind == 'GRP_CALL_LEAVE' && !GroupCallBus.instance.isScreenOpen) {
      _stopIncomingCallRingLoop();
    }
    GroupCallBus.instance.dispatch(fromId, fromName, kind, data);
  }

  void _startWebRtcCall(PeerContact peer, bool isVideo) {
    if (peer.nodeId.startsWith('GRP_')) {
      _startGroupWebRtcCall(peer, isVideo);
      return;
    }
    if (WebRtcCallBus.instance.isScreenOpen) return;
    _currentCallIsIncoming = false;
    unawaited(_startIrohInternetEngine());
    _callLogs.insert(0, CallLogItem(id: '${DateTime.now().millisecondsSinceEpoch}', peerNodeId: peer.nodeId, peerName: peer.name, isVideo: isVideo, isIncoming: false, timestampMs: DateTime.now().millisecondsSinceEpoch));
    unawaited(_saveLocalData());
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: true,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, __, ___) => ColoredBox(
          color: const Color(0xFF0A0F18),
          child: WebRtcCallScreen(
          peerNodeId: peer.nodeId,
          peerName: peer.name,
          peerAvatarPath: peer.avatarPath,
          isIncoming: false,
          isVideo: isVideo,
          isArabic: ar,
          onSendSignal: (k, p) => _sendControlSignal(peer, k, p),
          ),
        ),
      ),
    ).then((_) {
      WebRtcCallBus.instance.isScreenOpen = false;
      unawaited(_startIrohInternetEngine());
    });
  }

  Future<void> _sendControlSignal(
      PeerContact peer, String signalKind, Map<String, dynamic> payload) async {
    unawaited(_sendAnonymousWakePing(peer.nodeId));
    final cipherJson =
        _crypto.encryptText(_mySecretKey, peer.publicKeyB64, jsonEncode(payload));
    final env = jsonEncode({
      'kind': signalKind,
      'msgId': 'call_${DateTime.now().microsecondsSinceEpoch}',
      'fromNodeId': _myNodeId,
      'fromName': _myName,
      'fromPublicKey': _myPublicKey,
      'fromIrohId': _myIrohId,
      'packet': cipherJson,
    });
    if (peer.lastIp.isNotEmpty) {
      unawaited(() async {
        try {
          final s = await Socket.connect(peer.lastIp, peer.port,
              timeout: const Duration(seconds: 2));
          s.add(utf8.encode(env));
          await s.flush();
          await s.close();
        } catch (_) {}
      }());
    }
    if (peer.irohId.isNotEmpty) {
      for (int attempt = 0; attempt < 3; attempt++) {
        try {
          final res = await compute(_bgSendIrohEnvelope, [peer.irohId, env]);
          if (res['ok'] == true) break;
        } catch (_) {}
        await Future.delayed(const Duration(milliseconds: 1200));
      }
    }
  }


  Widget _buildChatScreenForPeer(PeerContact peer, bool ar) {
    return DirectChatScreen(
                  peer: peer,
                  myAvatarPath: _myAvatarPath,
                  allPeers: _contacts.values.toList(),
                  isArabic: ar,
                  messages: _messages,
                  onReactToMessage: (msg, emoji) => _sendReactionToPeer(peer, msg, emoji),
                  onSendToPeerId: (pid, txt, {fileName, filePath}) async { final tp = _contacts[pid]; if (tp != null) await _sendMessageToPeer(tp, txt, fileName: fileName, filePath: filePath); },
                  onViewOnceOpened: (msgId) async { await _saveLocalData(); await _sendControlSignal(peer, 'VIEW_ONCE_OPENED', {'msgId': msgId}); },
                  onDeleteMessage: (msg, forEveryone) => _deleteMessageAction(peer, msg, forEveryone),
                  disappearHours: _disappearHours[peer.nodeId] ?? 0,
                  onSetDisappearHours: (hrs) => _setDisappearTimer(peer, hrs),
                  onInviteGroupMembers: (peer.nodeId.startsWith('GRP_') && _groupAdmins[peer.nodeId] == _myNodeId) ? () => _inviteMoreToGroup(peer) : null,
                  isGroupAdmin: peer.nodeId.startsWith('GRP_') && _groupAdmins[peer.nodeId] == _myNodeId,
                  isGroupLocked: (_groupLocked[peer.nodeId] ?? false) || _isQuietHoursActive(_groupQuietHours[peer.nodeId] ?? ''),
                  isGroupManualLocked: _groupLocked[peer.nodeId] ?? false,
                  groupQuietHours: _groupQuietHours[peer.nodeId] ?? '',
                  pendingGroupMemberIds: (_groupPendingInvites[peer.nodeId] ?? <String>{}).toList(),
                  onKickGroupMember: (peer.nodeId.startsWith('GRP_') && _groupAdmins[peer.nodeId] == _myNodeId)
                      ? (String memberId) async {
                          final cur = peer.irohId.split(',').where((e) => e.isNotEmpty && e != memberId).toSet();
                          peer.irohId = cur.join(',');
                          _groupPendingInvites[peer.nodeId]?.remove(memberId);
                          await _saveLocalData();
                          if (mounted) setState(() {});
                          final kickedPeer = _contacts[memberId];
                          if (kickedPeer != null) {
                            unawaited(_sendControlSignal(kickedPeer, 'GRP_KICK', {'groupId': peer.nodeId, 'kickedId': memberId}));
                          }
                          for (final mid in cur) {
                            final mp2 = _contacts[mid];
                            if (mp2 != null) {
                              unawaited(_sendControlSignal(mp2, 'GRP_KICK', {'groupId': peer.nodeId, 'kickedId': memberId}));
                            }
                          }
                        }
                      : null,
                  onUpdateGroupSettings: (peer.nodeId.startsWith('GRP_') && _groupAdmins[peer.nodeId] == _myNodeId)
                      ? (bool locked, String quietHours) async {
                          _groupLocked[peer.nodeId] = locked;
                          _groupQuietHours[peer.nodeId] = quietHours;
                          await _saveLocalData();
                          _messagesRevision.value++;
                          if (mounted) setState(() {});
                          Future<void> broadcastGroupLock() async {
                            for (final mid in peer.irohId.split(',').where((e) => e.isNotEmpty)) {
                              final mp2 = _contacts[mid];
                              if (mp2 != null) {
                                unawaited(_sendAnonymousWakePing(mid));
                                unawaited(_sendControlSignal(mp2, 'GRP_SETTINGS', {
                                  'groupId': peer.nodeId,
                                  'locked': _groupLocked[peer.nodeId] ?? locked,
                                  'quietHours': _groupQuietHours[peer.nodeId] ?? quietHours,
                                  'ts': DateTime.now().millisecondsSinceEpoch,
                                }));
                              }
                            }
                          }
                          await broadcastGroupLock();
                          Future.delayed(const Duration(seconds: 4), () { if (mounted) unawaited(broadcastGroupLock()); });
                          Future.delayed(const Duration(seconds: 12), () { if (mounted) unawaited(broadcastGroupLock()); });
                        }
                      : null,
                  onChangeGroupAvatar: peer.nodeId.startsWith('GRP_') ? () async {
                    final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 70, maxWidth: 512);
                    if (img == null) return;
                    final dir = await getApplicationDocumentsDirectory();
                    final saved = File('${dir.path}/grp_av_${peer.nodeId}_${DateTime.now().millisecondsSinceEpoch}.jpg');
                    final bytes = await File(img.path).readAsBytes();
                    await saved.writeAsBytes(bytes);
                    peer.avatarPath = saved.path;
                    await _saveLocalData();
                    if (mounted) setState(() {});
                    final b64 = base64Encode(bytes);
                    for (final mid in peer.irohId.split(',').where((e) => e.isNotEmpty)) {
                      final mPeer = _contacts[mid];
                      if (mPeer != null) {
                        unawaited(_sendControlSignal(mPeer, 'GRP_AVATAR', {'groupId': peer.nodeId, 'avatarB64': b64}));
                      }
                    }
                  } : null,
                  activeGroupCallText: (peer.nodeId.startsWith('GRP_') && _activeGroupCalls.containsKey(peer.nodeId)) ? tr('📞 مكالمة جماعية جارية الآن — اضغط لطلب الانضمام', '📞 Group call in progress — tap to request join') : null,
                  onTapActiveGroupCall: (peer.nodeId.startsWith('GRP_') && _activeGroupCalls.containsKey(peer.nodeId)) ? () => _requestToJoinActiveGroupCall(peer) : null,
                  typingUserName: _typingUsers[peer.nodeId],
                  typingListenable: _messagesRevision,
                  typingLookup: () => _typingUsers[peer.nodeId],
                  onTyping: () {
                    if (peer.nodeId.startsWith('GRP_')) {
                      for (final mid in peer.irohId.split(',').where((e) => e.isNotEmpty)) {
                        final mPeer = _contacts[mid];
                        if (mPeer != null) {
                          unawaited(_sendControlSignal(mPeer, 'TYPING', {'groupId': peer.nodeId}));
                        }
                      }
                    } else {
                      unawaited(_sendControlSignal(peer, 'TYPING', {}));
                    }
                  },
                  onVoiceCall: () => _startWebRtcCall(peer, false),
                  onVideoCall: () => _startWebRtcCall(peer, true),
                  onForwardToPeer: (targetPeer, fPath, fName) => fPath.isEmpty
                      ? _sendMessageToPeer(targetPeer, fName)
                      : _sendMessageToPeer(targetPeer, '',
                          fileName: fName, filePath: fPath),
                  onSend: (txt, {fileName, filePath}) => _sendMessageToPeer(
                      peer, txt,
                      fileName: fileName, filePath: filePath),
                );
  }

  Widget _buildChatsTab() {
    final list = _contacts.values.toList();
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: const BoxDecoration(
                  color: Color(0xFFDBEAFE),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.qr_code_scanner_rounded,
                    size: 54, color: Color(0xFF1E40AF)),
              ),
              const SizedBox(height: 18),
              Text(
                tr('لا توجد محادثات بعد', 'No chats yet'),
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
              ),
              const SizedBox(height: 8),
              Text(
                tr('امسح باركود صديقك بالكاميرا لإضافته وبدء المحادثة فوراً', "Scan your friend's QR code with the camera to start chatting"),
                textAlign: TextAlign.center,
                style: const TextStyle(height: 1.5, color: Color(0xFF475569), fontSize: 13.5),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(top: 6, bottom: 96),
      itemCount: list.length,
      separatorBuilder: (_, __) => const Divider(
        height: 1,
        thickness: 0.6,
        indent: 84,
        endIndent: 16,
        color: Color(0xFFD6D0C4),
      ),
      itemBuilder: (ctx, i) {
        final peer = list[i];
        final peerMsgs = _messages.where((m) => m.peerNodeId == peer.nodeId).toList();
        final lastMsg = peerMsgs.isNotEmpty ? peerMsgs.last : null;
        final hasPeerAv = _fastFileExists(peer.avatarPath);
        final preview = lastMsg != null
            ? (lastMsg.isAudio
                ? (tr('🎤 رسالة صوتية', '🎤 Voice message'))
                : lastMsg.isVideo
                    ? (tr('🎬 مقطع فيديو', '🎬 Video'))
                    : lastMsg.fileName != null
                        ? (tr('📷 صورة', '📷 Photo'))
                        : lastMsg.text)
            : (peer.status.isNotEmpty
                ? peer.status
                : (tr('اضغط لبدء المحادثة', 'Tap to start chat')));
        final timeStr = lastMsg != null ? _format12Hour(lastMsg.timestampMs, ar) : '';

        return InkWell(
          onLongPress: () => _confirmDeleteChatItem(peer),
          onTap: () {
            _activeChatPeerId = peer.nodeId;
            if (_unreadCounts.containsKey(peer.nodeId)) {
              setState(() => _unreadCounts.remove(peer.nodeId));
              unawaited(_persistUnreadAndBadgeState());
            }
            unawaited(_sendControlSignal(peer, 'HELLO', {'ts': DateTime.now().millisecondsSinceEpoch}));
            SharedPreferences.getInstance()
                .then((p) => p.setString('active_chat_peer', peer.nodeId));
            _notifications.cancel(_peerNotifId(peer.nodeId));
            if (MediaQuery.of(context).size.width >= 720) {
              setState(() => _tabletSelectedPeerId = peer.nodeId);
              return;
            }
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _buildChatScreenForPeer(peer, ar),
              ),
            ).then((_) {
              _activeChatPeerId = null;
              SharedPreferences.getInstance()
                  .then((p) => p.remove('active_chat_peer'));
              if (mounted) setState(() {});
            });
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 27,
                  backgroundColor: const Color(0xFFE2E8F0),
                  backgroundImage:
                      hasPeerAv ? FileImage(File(peer.avatarPath)) : null,
                  child: hasPeerAv
                      ? null
                      : Text(
                          peer.name.isNotEmpty ? peer.name[0] : 'P',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 19,
                              color: Color(0xFF1E40AF)),
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    peer.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16.5,
                                        color: Theme.of(context).brightness == Brightness.dark
                                            ? Colors.white
                                            : const Color(0xFF1E1B16)),
                                  ),
                                ),
                                if (peer.nodeId.startsWith('GRP_') && _activeGroupCalls.containsKey(peer.nodeId)) ...[
                                  const SizedBox(width: 6),
                                  GestureDetector(
                                    onTap: () => _requestToJoinActiveGroupCall(peer),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(color: const Color(0xFF10B981), borderRadius: BorderRadius.circular(10)),
                                      child: Text(tr('📞 مكالمة جارية • انضمام', '📞 Live Call • Join'),
                                          style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (timeStr.isNotEmpty)
                            Text(
                              timeStr,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: (_unreadCounts[peer.nodeId] ?? 0) > 0 ? FontWeight.bold : FontWeight.normal,
                                  color: (_unreadCounts[peer.nodeId] ?? 0) > 0
                                      ? const Color(0xFF008069)
                                      : (Theme.of(context).brightness == Brightness.dark
                                          ? Colors.white60
                                          : const Color(0xFF78716C))),
                            ),
                          if ((_unreadCounts[peer.nodeId] ?? 0) > 0) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: const BoxDecoration(
                                color: Color(0xFF008069),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '${_unreadCounts[peer.nodeId]}',
                                style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (lastMsg != null && lastMsg.isMe) ...[
                            Icon(
                              lastMsg.delivered
                                  ? Icons.done_all_rounded
                                  : (lastMsg.sentToNet ? Icons.done_rounded : Icons.access_time_rounded),
                              size: 16,
                              color: lastMsg.delivered
                                  ? const Color(0xFF3B82F6)
                                  : Colors.grey,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Text(
                              preview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: Theme.of(context).brightness == Brightness.dark
                                      ? Colors.white70
                                      : const Color(0xFF57534E),
                                  fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openProfilePage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StatefulBuilder(
          builder: (ctx, setPageState) {
            final hasAvatar = _myAvatarPath.isNotEmpty && File(_myAvatarPath).existsSync();
            final quickStatuses = ar
                ? ['متاح للمحادثة', 'مشغول حالياً', 'في العمل', 'في المنزل']
                : ['Available', 'Busy', 'At work', 'At home'];
            return Scaffold(
              appBar: AppBar(title: Text(tr('الملف الشخصي', 'Profile'))),
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        children: [
                          GestureDetector(
                            onTap: () async {
                              await _pickMyAvatar();
                              setPageState(() {});
                            },
                            child: Stack(
                              children: [
                                CircleAvatar(
                                  radius: 48,
                                  backgroundColor: const Color(0xFFE2E8F0),
                                  backgroundImage: hasAvatar ? FileImage(File(_myAvatarPath)) : null,
                                  child: hasAvatar ? null : Text(_myName.isNotEmpty ? _myName[0] : 'A', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                                ),
                                Positioned(
                                  bottom: 0, right: 0,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(color: const Color(0xFF0F172A), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                                    child: const Icon(Icons.camera_alt_rounded, size: 16, color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(tr('اضغط على الصورة لتغيير صورتك الشخصية', 'Tap photo to change avatar'), style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _nameCtrl,
                            decoration: InputDecoration(labelText: tr('الاسم الظاهر', 'Display Name'), prefixIcon: const Icon(Icons.person_outline_rounded), filled: true, fillColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _statusCtrl,
                            decoration: InputDecoration(labelText: tr('رسالة الحالة', 'Status Message'), prefixIcon: const Icon(Icons.info_outline_rounded), filled: true, fillColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6, runSpacing: 6,
                            children: quickStatuses.map((st) => ActionChip(label: Text(st, style: TextStyle(fontSize: 12, color: Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF0F172A))), backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF334155) : const Color(0xFFF1F5F9), onPressed: () { _statusCtrl.text = st; setPageState(() {}); })).toList(),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12)),
                              onPressed: () async {
                                final newName = _nameCtrl.text.trim();
                                final newStatus = _statusCtrl.text.trim();
                                if (newName.isEmpty) return;
                                final ver = DateTime.now().millisecondsSinceEpoch;
                                final prefs = await SharedPreferences.getInstance();
                                await prefs.setString('display_name', newName);
                                await prefs.setString('display_status', newStatus);
                                await prefs.setInt('my_profile_ver', ver);
                                setState(() { _myName = newName; _myStatus = newStatus; _myProfileVer = ver; });
                                await _broadcastEncryptedPresence();
                                await _syncProfileToAllPeers();
                                if (!ctx.mounted) return;
                                ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(tr('✅ تم حفظ الملف الشخصي ومزامنته فوراً!', '✅ Profile saved & synced!'))));
                              },
                              icon: const Icon(Icons.check_rounded),
                              label: Text(tr('حفظ الملف الشخصي', 'Save Profile')),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _openMyQrPage() {
    final qrData = _myNodeId.isEmpty ? 'P2P' : _buildCompactQrPayload();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: Text(tr('QR الخاص بي', 'My QR'))),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(tr('باركود الدعوة الخاص بك', 'Your Invite QR Code'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _adaptiveInk(context))),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFF0F172A).withValues(alpha: 0.25), width: 2)),
                        child: QrImageView(data: qrData, version: QrVersions.auto, size: 220, backgroundColor: Colors.white),
                      ),
                      const SizedBox(height: 14),
                      SelectableText('ID: $_myNodeId\n$_irohStatusMsg${_lastSendErr.isNotEmpty ? '\nLast Err: $_lastSendErr' : ''}', style: TextStyle(fontFamily: 'monospace', fontSize: 15, color: _adaptiveInk(context), fontWeight: FontWeight.bold)),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2563EB), padding: const EdgeInsets.symmetric(vertical: 12)),
                          onPressed: () => _shareQrAsImage(qrData),
                          icon: const Icon(Icons.share_rounded, size: 19),
                          label: Text(tr('مشاركة صورة QR عبر واتساب وغيره', 'Share QR Image')),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: qrData));
                            ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(tr('✅ تم نسخ رابط الدعوة المباشر', '✅ Invite link copied'))));
                          },
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          label: Text(tr('نسخ رابط الدعوة', 'Copy Invite Link')),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF047857), padding: const EdgeInsets.symmetric(vertical: 12)),
                          onPressed: _openEncryptedTransferBackupSheet,
                          icon: const Icon(Icons.qr_code_2_rounded, size: 20),
                          label: Text(tr('النسخ الاحتياطي والنقل المشفر (QR)', 'Encrypted Backup & Phone Transfer (QR)')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _inviteMoreToGroup(PeerContact groupPeer) async {
    final existingIds = groupPeer.irohId.split(',').where((e) => e.isNotEmpty).toSet();
    final candidates = _contacts.values
        .where((p) => !p.nodeId.startsWith('GRP_') && !existingIds.contains(p.nodeId))
        .toList();
    final picked = <String>{};
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(tr('إضافة عضو جديد إلى "${groupPeer.name}"', 'Add New Member to "${groupPeer.name}"')),
          content: SizedBox(
            width: double.maxFinite,
            child: candidates.isEmpty
                ? Text(tr('جميع أصدقائك مضافون بالفعل أو لا يوجد أصدقاء آخرون', 'No more friends to invite'))
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: ListView(
                      shrinkWrap: true,
                      children: candidates.map((p) => CheckboxListTile(
                        value: picked.contains(p.nodeId),
                        title: Text(p.name),
                        onChanged: (v) => setSt(() {
                          if (v == true) picked.add(p.nodeId);
                          else picked.remove(p.nodeId);
                        }),
                      )).toList(),
                    ),
                  ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('إلغاء', 'Cancel'))),
            if (candidates.isNotEmpty)
              FilledButton(
                onPressed: () async {
                  if (picked.isEmpty) return;
                  _groupPendingInvites.putIfAbsent(groupPeer.nodeId, () => <String>{}).addAll(picked);
                  await _saveLocalData();
                  if (mounted) setState(() {});
                  if (ctx.mounted) Navigator.pop(ctx);

                  String grpAvB64 = '';
                  if (groupPeer.avatarPath.isNotEmpty && File(groupPeer.avatarPath).existsSync()) {
                    try { grpAvB64 = base64Encode(await File(groupPeer.avatarPath).readAsBytes()); } catch (_) {}
                  }
                  final allMembers = <String>{_myNodeId, ...existingIds}.join(',');
                  for (final mid in picked) {
                    final mPeer = _contacts[mid];
                    if (mPeer != null) {
                      unawaited(_sendControlSignal(mPeer, 'GRP_INVITE', {
                        'groupId': groupPeer.nodeId,
                        'groupName': groupPeer.name,
                        'adminId': _myNodeId,
                        'membersCsv': allMembers,
                        'groupAvatarB64': grpAvB64,
                      }));
                    }
                  }
                },
                child: Text(tr('إرسال الدعوات', 'Send Invites')),
              ),
          ],
        ),
      ),
    );
  }

  void _showCreateGroupDialog() {
    final nameCtrl = TextEditingController();
    final selected = <String>{};
    String groupAvatarPath = '';
    String groupAvatarB64 = '';
    final peers = _contacts.values.where((p) => !p.nodeId.startsWith('GRP_')).toList();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(tr('إنشاء مجموعة جديدة', 'Create New Group')),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () async {
                      final res = await FilePicker.platform.pickFiles(type: FileType.image);
                      if (res != null && res.files.single.path != null) {
                        final raw = await File(res.files.single.path!).readAsBytes();
                        final comp = await _compressAvatarBytes(raw);
                        final dir = await getApplicationDocumentsDirectory();
                        final avDir = Directory('${dir.path}/avatars');
                        await avDir.create(recursive: true);
                        final dst = File('${avDir.path}/grp_tmp_${DateTime.now().millisecondsSinceEpoch}.jpg');
                        await dst.writeAsBytes(comp);
                        setSt(() {
                          groupAvatarPath = dst.path;
                          groupAvatarB64 = base64Encode(comp);
                        });
                      }
                    },
                    child: CircleAvatar(
                      radius: 34,
                      backgroundColor: const Color(0xFFE2E8F0),
                      backgroundImage: groupAvatarPath.isNotEmpty ? FileImage(File(groupAvatarPath)) : null,
                      child: groupAvatarPath.isEmpty
                          ? Icon(Icons.add_a_photo_rounded, color: _adaptiveInk(context), size: 28)
                          : null,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(tr('اضغط لاختيار صورة المجموعة', 'Tap to pick group photo'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: tr('اسم المجموعة', 'Group Name'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (peers.isEmpty)
                    Text(tr('أضف أصدقاء أولاً', 'Add friends first'))
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 200),
                      child: ListView(
                        shrinkWrap: true,
                        children: peers.map((p) => CheckboxListTile(
                          value: selected.contains(p.nodeId),
                          title: Text(p.name),
                          onChanged: (v) => setSt(() {
                            if (v == true) selected.add(p.nodeId);
                            else selected.remove(p.nodeId);
                          }),
                        )).toList(),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('إلغاء', 'Cancel'))),
            FilledButton(
              onPressed: () async {
                final gName = nameCtrl.text.trim();
                if (gName.isEmpty || selected.isEmpty) return;
                final gid = 'GRP_${DateTime.now().millisecondsSinceEpoch}';
                _contacts[gid] = PeerContact(
                  nodeId: gid,
                  name: gName,
                  status: tr('مجموعة • أنت المشرف 👑', 'Group • You are Admin 👑'),
                  avatarPath: groupAvatarPath,
                  publicKeyB64: _myPublicKey,
                  irohId: '',
                  lastSeenMs: DateTime.now().millisecondsSinceEpoch,
                );
                _groupAdmins[gid] = _myNodeId;
                _groupPendingInvites[gid] = {...selected};
                await _saveLocalData();
                if (mounted) setState(() {});
                if (ctx.mounted) Navigator.pop(ctx);

                for (final mid in selected) {
                  final mPeer = _contacts[mid];
                  if (mPeer != null) {
                    unawaited(_sendControlSignal(mPeer, 'GRP_INVITE', {
                      'groupId': gid,
                      'groupName': gName,
                      'adminId': _myNodeId,
                      'membersCsv': _myNodeId,
                      'groupAvatarB64': groupAvatarB64,
                    }));
                  }
                }
              },
              child: Text(tr('إرسال الدعوات', 'Send Invites')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCallsTab() {
    if (_callLogs.isEmpty) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(padding: const EdgeInsets.all(22), decoration: const BoxDecoration(color: Color(0xFFDBEAFE), shape: BoxShape.circle), child: const Icon(Icons.call_rounded, size: 48, color: Color(0xFF1E40AF))),
        const SizedBox(height: 16),
        Text(tr('لا توجد مكالمات بعد', 'No calls yet'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      ]));
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _callLogs.length,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
      itemBuilder: (ctx, i) {
        final log = _callLogs[i];
        final peer = _contacts[log.peerNodeId];
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: log.isMissed
                ? (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF7F1D1D) : const Color(0xFFFECACA))
                : (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
            child: Icon(
              log.isMissed ? Icons.call_missed_rounded : (log.isIncoming ? Icons.call_received_rounded : Icons.call_made_rounded),
              color: log.isMissed
                  ? (Theme.of(context).brightness == Brightness.dark ? const Color(0xFFFF1E1E) : const Color(0xFFDC2626))
                  : (log.isIncoming
                      ? (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A))
                      : (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))),
            ),
          ),
          title: Text(
            peer?.name ?? log.peerName,
            style: TextStyle(fontWeight: FontWeight.bold, color: log.isMissed ? Colors.redAccent : null),
          ),
          subtitle: Text(
            '${log.isMissed ? (tr('فائتة', 'Missed')) : (log.isIncoming ? (tr('واردة', 'Incoming')) : (tr('صادرة', 'Outgoing')))} • ${_format12Hour(log.timestampMs, ar)}',
            style: TextStyle(color: log.isMissed ? Colors.redAccent : null),
          ),
          trailing: peer == null
              ? null
              : InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _startWebRtcCall(peer, log.isVideo),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: (Theme.of(context).brightness == Brightness.dark
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFFE2E8F0).withValues(alpha: 0.7)),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      log.isVideo ? Icons.videocam_outlined : Icons.call_outlined,
                      size: 20,
                      color: _adaptiveInk(context),
                    ),
                  ),
                ),
        );
      },
    );
  }

  void _openThemeSettingsPage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (pageCtx) => StatefulBuilder(
          builder: (ctx, setPageState) => Scaffold(
            appBar: AppBar(title: Text(tr('مظهر التطبيق', 'App Theme'))),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final item in [
                  [ThemeMode.system, 'system', tr('تلقائي (حسب النظام)', 'System Default'), Icons.brightness_auto_rounded],
                  [ThemeMode.light, 'light', tr('الوضع الفاتح', 'Light Mode'), Icons.light_mode_rounded],
                  [ThemeMode.dark, 'dark', tr('الوضع الداكن', 'Dark Mode'), Icons.dark_mode_rounded],
                ])
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: Icon(item[3] as IconData, color: _adaptiveInk(context)),
                      title: Text(item[2] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
                      trailing: _appThemeMode.value == item[0] ? Icon(Icons.check_circle_rounded, color: _adaptiveInk(context)) : null,
                      onTap: () async {
                        _appThemeMode.value = item[0] as ThemeMode;
                        final p = await SharedPreferences.getInstance();
                        await p.setString('theme_mode', item[1] as String);
                        setPageState(() {});
                        if (mounted) setState(() {});
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openLanguageSettingsPage() {
    final langs = [
      ['system', tr('تلقائي (حسب لغة النظام)', 'System Default')],
      ['ar', 'العربية (Arabic)'],
      ['en', 'English (الإنجليزية)'],
      ['fr', 'Français (الفرنسية)'],
      ['es', 'Español (الإسبانية)'],
      ['de', 'Deutsch (الألمانية)'],
      ['tr', 'Türkçe (التركية)'],
      ['ru', 'Русский (الروسية)'],
      ['zh', '中文 (الصينية)'],
      ['ja', '日本語 (اليابانية)'],
      ['ko', '한국어 (الكورية)'],
      ['hi', 'हिन्दी (الهندية)'],
      ['ur', 'اردو (الأردية)'],
      ['id', 'Bahasa Indonesia (الإندونيسية)'],
      ['fa', 'فارسی (الفارسية)'],
      ['pt', 'Português (البرتغالية)'],
      ['it', 'Italiano (الإيطالية)'],
    ];
    String q = '';
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (pageCtx) => StatefulBuilder(
          builder: (ctx, setPageState) {
            final filtered = q.trim().isEmpty
                ? langs
                : langs.where((l) => l[1].toLowerCase().contains(q.trim().toLowerCase()) || l[0].toLowerCase().contains(q.trim().toLowerCase())).toList();
            return Scaffold(
              appBar: AppBar(title: Text(tr('لغة التطبيق', 'App Language'))),
              body: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: TextField(
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded),
                        hintText: tr('ابحث عن لغة...', 'Search language...'),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                      onChanged: (val) => setPageState(() => q = val),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      itemCount: filtered.length,
                      itemBuilder: (_, i) {
                        final l = filtered[i];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            title: Text(l[1], style: const TextStyle(fontWeight: FontWeight.w600)),
                            trailing: _appLangCode.value == l[0] ? Icon(Icons.check_circle_rounded, color: _adaptiveInk(context)) : null,
                            onTap: () async {
                              _appLangCode.value = l[0];
                              final p = await SharedPreferences.getInstance();
                              await p.setString('app_lang_code', l[0]);
                              setPageState(() {});
                              if (mounted) setState(() {});
                            },
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _openChatSoundsPage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (pageCtx) => StatefulBuilder(
          builder: (ctx, setPageState) => Scaffold(
            appBar: AppBar(title: Text(tr('أصوات المحادثات', 'Chat Sounds'))),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    secondary: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.volume_up_rounded, color: Color(0xFF0F172A), size: 26)),
                    title: Text(tr('أصوات المحادثات', 'Chat Sounds'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    subtitle: Text(tr('نغمة الماريمبا الدافئة عند إرسال واستلام الرسائل داخل الدردشة', 'Warm Marimba tone when sending and receiving messages in chat')),
                    value: _chatSoundsEnabled,
                    activeThumbColor: const Color(0xFF2563EB),
                    activeTrackColor: const Color(0xFF93C5FD),
                    onChanged: (val) async {
                      final p = await SharedPreferences.getInstance();
                      await p.setBool('chat_sounds_enabled', val);
                      setPageState(() {});
                      if (mounted) setState(() => _chatSoundsEnabled = val);
                      if (val) {
                        unawaited(_nativeCh.invokeMethod('playChatBeep', {'isSend': true}));
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openBackgroundModePage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (pageCtx) => StatefulBuilder(
          builder: (ctx, setPageState) => Scaffold(
            appBar: AppBar(title: Text(tr('تفعيل العمل بالخلفية', 'Enable Background Mode'))),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    secondary: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.bolt_rounded, color: Color(0xFF16A34A), size: 26)),
                    title: Text(tr('تفعيل العمل بالخلفية', 'Enable Background Mode'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    subtitle: Text(tr('السماح باستقبال الرسائل بدون قيود البطارية وبدون إشعار ثابت', 'Unrestricted background delivery without persistent notification')),
                    value: _bgUnrestricted,
                    activeThumbColor: const Color(0xFF2563EB),
                    activeTrackColor: const Color(0xFF93C5FD),
                    onChanged: (val) async {
                      final p = await SharedPreferences.getInstance();
                      await p.setBool('user_bg_enabled', val);
                      setPageState(() {});
                      if (mounted) setState(() => _bgUnrestricted = val);
                      if (val) {
                        final sysOk = await Permission.ignoreBatteryOptimizations.isGranted;
                        if (!sysOk) {
                          await Permission.ignoreBatteryOptimizations.request();
                        }
                      } else {
                        _pendingFullScreenCheck = false;
                        await openAppSettings();
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _autoCompressEnabled = true;
  String _compressSchedule = 'threshold_1_5gb';
  int _lastAutoCompressMs = 0;
  int _totalCompressedSavedBytes = 0;
  bool _compressionUserPaused = false;
  bool _compressionAutoPaused = false;

  Future<void> _waitWhileCompressionPaused({bool isScheduled = false}) async {
    while (mounted) {
      bool hotOrLowBat = false;
      try {
        hotOrLowBat = (await _nativeCh.invokeMethod<bool>('isDeviceBusyOrHot')) == true;
      } catch (_) {}
      final playingOrOtherApp = isScheduled && !_appIsInForeground;
      final shouldPause = _compressionUserPaused || hotOrLowBat || playingOrOtherApp;
      if (_compressionAutoPaused != (hotOrLowBat || playingOrOtherApp)) {
        _compressionAutoPaused = (hotOrLowBat || playingOrOtherApp);
        if (mounted) setState(() {});
      }
      unawaited(_nativeCh.invokeMethod('setCompressionPaused', {'paused': shouldPause}));
      if (!shouldPause) break;
      await Future.delayed(const Duration(seconds: 2));
    }
  }

  String _fastFileFingerprint(List<int> bytes) {
    int h1 = 0x811c9dc5;
    int h2 = 0x1b873593;
    final step = bytes.length > 65536 ? (bytes.length ~/ 32768) : 1;
    for (int i = 0; i < bytes.length; i += step) {
      h1 = ((h1 ^ bytes[i]) * 0x01000193) & 0xffffffff;
      h2 = ((h2 + bytes[i] * (i + 1)) * 0x85ebca6b) & 0xffffffff;
    }
    return '${bytes.length}_${h1.toRadixString(16)}_${h2.toRadixString(16)}';
  }

  Future<int> _calculateAppStorageBytes() async {
    int total = 0;
    try {
      final dir = await getApplicationDocumentsDirectory();
      if (await dir.exists()) {
        await for (final ent in dir.list(recursive: true, followLinks: false)) {
          if (ent is File) {
            try {
              final fl = await ent.length();
              if (fl < 250 * 1024 * 1024) total += fl;
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
    return total;
  }

  Future<Map<String, dynamic>> _runUltraStorageCompression({bool isScheduled = false}) async {
    int savedBytes = 0;
    int dedupCount = 0;
    int mediaCount = 0;
    String usedVideoCodec = 'AV1/HEVC';
    try {
      final seenHashes = <String, String>{};
      final now = DateTime.now().millisecondsSinceEpoch;
      for (int i = 0; i < _messages.length; i++) {
        await _waitWhileCompressionPaused(isScheduled: isScheduled);
        final m = _messages[i];
        final fp = m.filePath ?? '';
        if (fp.isEmpty) continue;
        final f = File(fp);
        if (!await f.exists()) continue;
        final len = await f.length();
        if (len < 16384 || (m.isVideo && len >= 250 * 1024 * 1024)) continue;

        final bytes = await f.readAsBytes();
        final digest = _fastFileFingerprint(bytes);
        if (seenHashes.containsKey(digest)) {
          final canonicalPath = seenHashes[digest]!;
          if (canonicalPath != fp && await File(canonicalPath).exists()) {
            try { await f.delete(); } catch (_) {}
            _messages[i] = ChatMessage(
              id: m.id, peerNodeId: m.peerNodeId, isMe: m.isMe, text: m.text,
              fileName: m.fileName, filePath: canonicalPath, timestampMs: m.timestampMs,
              sentToNet: m.sentToNet, delivered: m.delivered, reaction: m.reaction,
            );
            savedBytes += len;
            dedupCount++;
            continue;
          }
        }

        final ageOk = !isScheduled || (now - m.timestampMs) > 3600000;
        final needsRecompress = (m.isImage && len > 140 * 1024) || (m.isVideo && len > 5 * 1024 * 1024);
        if (ageOk && (m.isImage || m.isVideo) && ((!fp.endsWith('_u.webp') && !fp.endsWith('_av1.mp4')) || needsRecompress)) {
          final res = await _nativeCh.invokeMapMethod<String, dynamic>('compressMediaUltra', {
            'path': fp,
            'kind': m.isVideo ? 'video' : 'image',
          });
          if (res != null && res['ok'] == true) {
            final newPath = (res['newPath'] ?? '').toString();
            final delta = (res['savedBytes'] as num?)?.toInt() ?? 0;
            if (res['codec'] != null) usedVideoCodec = res['codec'].toString();
            if (newPath.isNotEmpty && await File(newPath).exists()) {
              _messages[i] = ChatMessage(
                id: m.id, peerNodeId: m.peerNodeId, isMe: m.isMe, text: m.text,
                fileName: m.fileName, filePath: newPath, timestampMs: m.timestampMs,
                sentToNet: m.sentToNet, delivered: m.delivered, reaction: m.reaction,
              );
              savedBytes += delta;
              mediaCount++;
              final newBytes = await File(newPath).readAsBytes();
              seenHashes[_fastFileFingerprint(newBytes)] = newPath;
              continue;
            }
          }
        }
        seenHashes[digest] = fp;
      }

      try {
        final referencedPaths = <String>{};
        for (final msgItem in _messages) {
          if (msgItem.filePath != null && msgItem.filePath!.isNotEmpty) referencedPaths.add(msgItem.filePath!);
        }
        for (final cItem in _contacts.values) {
          if (cItem.avatarPath.isNotEmpty) referencedPaths.add(cItem.avatarPath);
        }
        final cacheDir = await getTemporaryDirectory();
        if (await cacheDir.exists()) {
          await for (final ent in cacheDir.list(recursive: true, followLinks: false)) {
            if (ent is File && !referencedPaths.contains(ent.path)) {
              try {
                final st = await ent.stat();
                savedBytes += st.size;
                await ent.delete();
              } catch (_) {}
            }
          }
        }
        final docsDir = await getApplicationDocumentsDirectory();
        if (await docsDir.exists()) {
          await for (final ent in docsDir.list(recursive: false, followLinks: false)) {
            if (ent is File && !referencedPaths.contains(ent.path)) {
              final bn = ent.path.split('/').last;
              if (bn.startsWith('shared_') || bn.startsWith('native_cam_') || bn.endsWith('_rotfix.mp4') || bn.endsWith('.tmp')) {
                try {
                  final st = await ent.stat();
                  savedBytes += st.size;
                  await ent.delete();
                } catch (_) {}
              }
            }
          }
        }
      } catch (_) {}

      _totalCompressedSavedBytes += savedBytes;
      _lastAutoCompressMs = now;
      final p = await SharedPreferences.getInstance();
      await p.setInt('last_auto_compress_ms', _lastAutoCompressMs);
      await p.setInt('total_compressed_saved_bytes', _totalCompressedSavedBytes);
      await _saveLocalData();
      if (mounted) setState(() {});
    } catch (_) {}
    return {'savedBytes': savedBytes, 'dedupCount': dedupCount, 'mediaCount': mediaCount, 'codec': usedVideoCodec};
  }

  void _openStorageCompressionPage() {
    bool runningNow = false;
    String lastReport = '';
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (pageCtx) => StatefulBuilder(
          builder: (ctx, setPageState) => Scaffold(
            appBar: AppBar(title: Text(tr('إدارة ضغط البيانات وتوفير المساحة', 'Data Compression & Storage'))),
            body: FutureBuilder<int>(
              future: _calculateAppStorageBytes(),
              builder: (ctx, snap) {
                final usedBytes = snap.data ?? 0;
                final usedMb = (usedBytes / (1024 * 1024)).toStringAsFixed(1);
                final usedGb = (usedBytes / (1024 * 1024 * 1024)).toStringAsFixed(2);
                final savedTotalMb = (_totalCompressedSavedBytes / (1024 * 1024)).toStringAsFixed(1);
                final savedTotalGb = (_totalCompressedSavedBytes / (1024 * 1024 * 1024)).toStringAsFixed(2);
                final ratio = (usedBytes / (5.0 * 1024 * 1024 * 1024)).clamp(0.0, 1.0);
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.storage_rounded, color: Color(0xFF059669), size: 28),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    tr(
                                      'المساحة المستخدمة: $usedMb ميجابايت ($usedGb جيجابايت) من أصل 5 جيجابايت (${(ratio * 100).toStringAsFixed(1)}%)',
                                      'Used Space: $usedMb MB ($usedGb GB) / 5 GB (${(ratio * 100).toStringAsFixed(1)}%)',
                                    ),
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            LinearProgressIndicator(
                              value: ratio,
                              minHeight: 8,
                              borderRadius: BorderRadius.circular(6),
                              color: ratio > 0.75 ? Colors.orange : const Color(0xFF10B981),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              tr(
                                'محرك الضغط الفائق (AV1 للفيديو + WebP للصور + إزالة التكرار) • إجمالي المساحة الموفّرة: $savedTotalMb ميجابايت ($savedTotalGb جيجابايت)',
                                'Ultra Engine (AV1 Video + WebP Images + Deduplication) • Total Saved: $savedTotalMb MB ($savedTotalGb GB)',
                              ),
                              style: const TextStyle(fontSize: 12.5, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('1. ضغط البيانات الآن', '1. Compress Data Now'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            const SizedBox(height: 6),
                            Text(
                              tr('ضغط جميع الصور والفيديوهات بترميز AV1/WebP وتوحيد الملفات المكررة فوراً دون حذف أي رسالة.', 'Compress all photos/videos with AV1/WebP and deduplicate identical files immediately without deleting any message.'),
                              style: const TextStyle(fontSize: 13, color: Colors.grey),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF059669), padding: const EdgeInsets.symmetric(vertical: 12)),
                                onPressed: runningNow ? null : () async {
                                  setPageState(() { runningNow = true; lastReport = ''; });
                                  final res = await _runUltraStorageCompression(isScheduled: false);
                                  final mb = (((res['savedBytes'] as num?)?.toInt() ?? 0) / (1024 * 1024)).toStringAsFixed(2);
                                  final mc = res['mediaCount'] ?? 0;
                                  final dc = res['dedupCount'] ?? 0;
                                  setPageState(() {
                                    runningNow = false;
                                    lastReport = tr(
                                      '✅ اكتمل الضغط بنجاح! تم توفير $mb MB (ضغط $mc وسائط + توحيد $dc ملفات مكررة).',
                                      '✅ Done! Saved $mb MB ($mc media compressed + $dc duplicates merged).',
                                    );
                                  });
                                },
                                icon: runningNow
                                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                    : const Icon(Icons.compress_rounded),
                                label: Text(runningNow ? tr('جاري الضغط الفائق (AV1/WebP)...', 'Compressing (AV1/WebP)...') : tr('ضغط البيانات الآن', 'Compress Data Now')),
                              ),
                            ),
                            if (runningNow) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () {
                                        _compressionUserPaused = !_compressionUserPaused;
                                        unawaited(_nativeCh.invokeMethod('setCompressionPaused', {'paused': _compressionUserPaused}));
                                        setPageState(() {});
                                      },
                                      icon: Icon(_compressionUserPaused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                                      label: Text(_compressionUserPaused ? tr('استئناف الضغط', 'Resume') : tr('إيقاف مؤقت', 'Pause')),
                                    ),
                                  ),
                                ],
                              ),
                              if (_compressionUserPaused || _compressionAutoPaused)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    _compressionUserPaused
                                        ? tr('⏸️ متوقف مؤقتاً بطلبك — اضغط استئناف للمتابعة', '⏸️ Paused by user — tap Resume to continue')
                                        : tr('🌡️ متوقف مؤقتاً تلقائياً لحماية أداء الهاتف والألعاب والحرارة', '🌡️ Auto-paused to protect gaming/CPU performance & temperature'),
                                    style: const TextStyle(color: Colors.orange, fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                ),
                            ],
                            if (lastReport.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(lastReport, style: const TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.bold, fontSize: 13)),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(tr('2. الضغط المجدول التلقائي', '2. Scheduled Auto-Compression'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                              subtitle: Text(tr('ضغط تلقائي في الخلفية لإبقاء المساحة أقل من 5 جيجابايت لسنوات', 'Automatic background compression to keep storage under 5 GB for years')),
                              value: _autoCompressEnabled,
                              onChanged: (val) async {
                                final p = await SharedPreferences.getInstance();
                                await p.setBool('auto_compress_enabled', val);
                                setPageState(() => _autoCompressEnabled = val);
                                if (mounted) setState(() {});
                              },
                            ),
                            if (_autoCompressEnabled) ...[
                              const Divider(),
                              RadioListTile<String>(
                                contentPadding: EdgeInsets.zero,
                                value: 'threshold_1_5gb',
                                groupValue: _compressSchedule,
                                title: Text(tr('ذكي: تلقائياً عند اقتراب المساحة من 4 جيجابايت', 'Smart: Auto when storage nears 4 GB')),
                                onChanged: (v) async {
                                  if (v == null) return;
                                  final p = await SharedPreferences.getInstance();
                                  await p.setString('compress_schedule', v);
                                  setPageState(() => _compressSchedule = v);
                                },
                              ),
                              RadioListTile<String>(
                                contentPadding: EdgeInsets.zero,
                                value: 'weekly',
                                groupValue: _compressSchedule,
                                title: Text(tr('أسبوعياً (مرة كل 7 أيام)', 'Weekly (every 7 days)')),
                                onChanged: (v) async {
                                  if (v == null) return;
                                  final p = await SharedPreferences.getInstance();
                                  await p.setString('compress_schedule', v);
                                  setPageState(() => _compressSchedule = v);
                                },
                              ),
                              RadioListTile<String>(
                                contentPadding: EdgeInsets.zero,
                                value: 'monthly',
                                groupValue: _compressSchedule,
                                title: Text(tr('شهرياً (مرة كل 30 يوماً)', 'Monthly (every 30 days)')),
                                onChanged: (v) async {
                                  if (v == null) return;
                                  final p = await SharedPreferences.getInstance();
                                  await p.setString('compress_schedule', v);
                                  setPageState(() => _compressSchedule = v);
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      color: const Color(0xFFFEF3C7),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.info_outline_rounded, color: Color(0xFFD97706), size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                tr(
                                  'ملاحظة: الفيديوهات الكبيرة (من 250 MB فأكثر) لا يشملها ضغط البيانات للحفاظ على أداء الهاتف وجودتها الأصلية؛ لأن التطبيق مخصص بالدرجة الأولى للدردشة والتواصل، ويمكنك الاحتفاظ بها أو مسحها إن أردت توفير مساحة.',
                                  'Note: Large videos (250 MB or more) are excluded from compression to preserve device performance and original quality, as this app is primarily designed for chat and communication. You can keep or delete them anytime to free space.',
                                ),
                                style: const TextStyle(fontSize: 12.5, color: Color(0xFF92400E), height: 1.45),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  void _openDiagnosticLogPage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (pageCtx) => StatefulBuilder(
          builder: (ctx, setPageState) {
            final logText = DirectDiagLog.instance.dump();
            return Scaffold(
              appBar: AppBar(
                title: Text(tr('سجل التشخيص المؤقت', 'Diagnostic Log')),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.copy_rounded),
                    tooltip: tr('نسخ السجل', 'Copy Log'),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: logText));
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text(tr('✅ تم نسخ سجل التشخيص', '✅ Diagnostic log copied'))),
                      );
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.share_rounded),
                    tooltip: tr('مشاركة السجل', 'Share Log'),
                    onPressed: () {
                      Share.share(logText, subject: 'Direct Diagnostic Log v7.0.2');
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded),
                    tooltip: tr('مسح السجل', 'Clear Log'),
                    onPressed: () async {
                      await DirectDiagLog.instance.clear();
                      setPageState(() {});
                    },
                  ),
                ],
              ),
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: SelectableText(
                  logText,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.45),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildIdentityTab() {
    final hasAvatar = _myAvatarPath.isNotEmpty && File(_myAvatarPath).existsSync();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: CircleAvatar(
              radius: 26,
              backgroundColor: const Color(0xFFE2E8F0),
              backgroundImage: hasAvatar ? FileImage(File(_myAvatarPath)) : null,
              child: hasAvatar ? null : Text(_myName.isNotEmpty ? _myName[0] : 'A', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
            ),
            title: Text(tr('الملف الشخصي', 'Profile'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            subtitle: Text(_myName.isNotEmpty ? '$_myName • $_myStatus' : (tr('تعديل الصورة والاسم والحالة', 'Edit photo, name & status')), maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _openProfilePage,
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.qr_code_2_rounded, color: Color(0xFF0F172A), size: 26)),
            title: Text(tr('QR الخاص بي', 'My QR'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            subtitle: Text(tr('عرض باركود الدعوة ومشاركته كصورة أو رابط', 'Share invite QR image or link')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _openMyQrPage,
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFEDE9FE), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.brightness_6_rounded, color: Color(0xFF7C3AED), size: 26)),
            title: Text(tr('مظهر التطبيق', 'App Theme'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            subtitle: Text(
              _appThemeMode.value == ThemeMode.system
                  ? (tr('تلقائي (حسب النظام)', 'System Default'))
                  : _appThemeMode.value == ThemeMode.dark
                      ? (tr('الوضع الداكن', 'Dark Mode'))
                      : (tr('الوضع الفاتح', 'Light Mode')),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _openThemeSettingsPage,
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.language_rounded, color: Color(0xFF0F172A), size: 26)),
            title: Text(tr('لغة التطبيق', 'App Language'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            subtitle: Text(_appLangCode.value == 'system'
                ? (tr('تلقائي (حسب لغة النظام)', 'System Default'))
                : _appLangCode.value.toUpperCase()),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _openLanguageSettingsPage,
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.volume_up_rounded, color: Color(0xFF0F172A), size: 26)),
            title: Text(tr('أصوات المحادثات', 'Chat Sounds'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            subtitle: Text(_chatSoundsEnabled ? (tr('مفعّلة', 'Enabled')) : (tr('متوقفة', 'Disabled'))),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _openChatSoundsPage,
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.bolt_rounded, color: Color(0xFF16A34A), size: 26)),
            title: Text(tr('تفعيل العمل بالخلفية', 'Enable Background Mode'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            subtitle: Text(_bgUnrestricted ? (tr('مفعّل (بدون قيود البطارية)', 'Enabled (Unrestricted)')) : (tr('غير مفعّل', 'Disabled'))),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _openBackgroundModePage,
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFD1FAE5), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.compress_rounded, color: Color(0xFF059669), size: 26)),
            title: Text(tr('ضغط البيانات وتوفير المساحة (AV1)', 'Data Compression & Storage (AV1)'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            subtitle: Text(tr('ضغط فوري أو مجدول لإبقاء البيانات أقل من 5 جيجابايت لسنوات', 'Instant or scheduled compression to keep storage under 5 GB')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _openStorageCompressionPage,
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.bug_report_outlined, color: Color(0xFFD97706), size: 26)),
            title: Text(tr('سجل التشخيص المؤقت', 'Temporary Diagnostic Log'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            subtitle: Text(tr('رصد الأخطاء وتأخير الإرسال والاستقبال للمعالجة ثم الحذف', 'Track errors and send/receive latency for debugging')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _openDiagnosticLogPage,
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.info_outline_rounded, color: Color(0xFF0F172A), size: 26)),
            title: Text(tr('حول التطبيق والرخصة', 'About & License'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            subtitle: Text('Direct v7.0.2 • ' + tr('رخصة GNU GPL v3.0 الحرة', 'GNU GPL v3.0 License')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () {
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Row(
                    children: [
                      Icon(Icons.shield_rounded, color: _adaptiveInk(context)),
                      const SizedBox(width: 8),
                      Text(tr('حول تطبيق Direct', 'About Direct')),
                    ],
                  ),
                  content: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Direct (7.0.2)\n' + tr('تطبيق مراسلة ومكالمات صوتية ومرئية مباشر (P2P) مشفر بالكامل من طرف إلى طرف وبدون أي خوادم مركزية.', 'End-to-end encrypted Peer-to-Peer (P2P) messaging and audio/video calling app with zero central servers.'),
                          style: const TextStyle(height: 1.5),
                        ),
                        const Divider(height: 24),
                        Text(
                          tr('الترخيص: GNU General Public License v3.0 (GPL-3.0)', 'License: GNU General Public License v3.0 (GPL-3.0)'),
                          style: TextStyle(fontWeight: FontWeight.bold, color: _adaptiveInk(context)),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          tr('هذا البرنامج حر ومفتوح المصدر: يمكنك إعادة توزيعه و/أو تعديله تحت بنود رخصة جنو العمومية (GNU GPL v3.0) كما نشرتها مؤسسة البرمجيات الحرة، سواء الإصدار الثالث من الرخصة أو أي إصدار أحدث.\n\nيُوزّع هذا البرنامج على أمل أن يكون مفيداً، ولكن دون أي ضمانات؛ مع ضمان حرية المستخدم الكاملة في الاطلاع على الكود المصدري وتعديله ومشاركته.', 'This program is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.\n\nThis program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.'),
                          style: const TextStyle(fontSize: 12.5, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(tr('إغلاق', 'Close')),
                    ),
                  ],
                ),
              );
            },
          ),
        ),

        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.delete_forever_rounded, color: Colors.redAccent),
            title: Text(tr('حذف جميع الرسائل من الهاتف نهائياً', 'Wipe All Local Messages')),
            onTap: () async { setState(() => _messages.clear()); await _saveLocalData(); },
          ),
        ),
      ],
    );
  }
}

class QrScannerScreen extends StatefulWidget {
  final bool isArabic;
  const QrScannerScreen({super.key, required this.isArabic});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  final MobileScannerController _camCtrl = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    facing: CameraFacing.back,
    autoStart: true,
  );
  bool _done = false;

  @override
  void dispose() {
    _camCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickQrFromGallery() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    if (res == null || res.files.single.path == null) return;
    final capture = await _camCtrl.analyzeImage(res.files.single.path!);
    if (capture == null || _done) return;
    for (final barcode in capture.barcodes) {
      final val = barcode.rawValue ?? '';
      if (val.startsWith('p2pdirect://') || val.startsWith('P2P://') || val.startsWith('p2pdirect-backup://')) {
        _done = true;
        if (mounted) Navigator.pop(context, val);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('وجّه الكاميرا نحو باركود صديقك', 'Scan Friend QR Code')),
        actions: [
          IconButton(icon: const Icon(Icons.flash_on_rounded), onPressed: () => _camCtrl.toggleTorch()),
          IconButton(icon: const Icon(Icons.photo_library_rounded), onPressed: _pickQrFromGallery),
        ],
      ),
      body: MobileScanner(
        controller: _camCtrl,
        onDetect: (capture) {
          if (_done) return;
          for (final barcode in capture.barcodes) {
            final val = barcode.rawValue ?? '';
            if (val.startsWith('p2pdirect://') || val.startsWith('P2P://')) {
              _done = true;
              Navigator.pop(context, val);
              break;
            }
          }
        },
      ),
    );
  }
}

class AudioBubblePlayer extends StatefulWidget {
  final String filePath;
  final bool isMe;
  final bool isArabic;
  final String avatarPath;
  final String senderInitial;
  final String sentTimeText;
  final bool sentToNet;
  final bool delivered;

  const AudioBubblePlayer({
    super.key,
    this.sentToNet = false,
    required this.filePath,
    required this.isMe,
    required this.isArabic,
    this.avatarPath = '',
    this.senderInitial = '?',
    this.sentTimeText = '',
    this.delivered = false,
  });

  @override
  State<AudioBubblePlayer> createState() => _AudioBubblePlayerState();
}

class _AudioBubblePlayerState extends State<AudioBubblePlayer> {
  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;
  double _speed = 1.0;

  static const List<double> _waveHeights = [
    0.32, 0.58, 0.85, 0.45, 0.92, 0.68, 0.38, 0.78, 0.95, 0.52,
    0.40, 0.74, 0.88, 0.60, 0.35, 0.82, 0.96, 0.64, 0.48, 0.76,
    0.55, 0.86, 0.42, 0.70, 0.90, 0.50, 0.62, 0.36,
  ];

  @override
  void initState() {
    super.initState();
    _player.onPlayerStateChanged.listen((st) {
      if (mounted) setState(() => _playing = st == PlayerState.playing);
    });
    _player.onPositionChanged.listen((p) {
      if (mounted) setState(() => _pos = p);
    });
    _player.onDurationChanged.listen((d) {
      if (mounted) setState(() => _dur = d);
    });
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _pos = Duration.zero);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _cycleSpeed() async {
    final next = _speed == 1.0 ? 1.5 : (_speed == 1.5 ? 2.0 : 1.0);
    setState(() => _speed = next);
    try {
      await _player.setPlaybackRate(next);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final maxMs = _dur.inMilliseconds > 0 ? _dur.inMilliseconds.toDouble() : 1.0;
    final progress = (_pos.inMilliseconds / maxMs).clamp(0.0, 1.0);
    final activeWaveColor = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF475569);
    final inactiveWaveColor = isDark ? const Color(0xFF64748B) : const Color(0xFFCBD5E1);
    final playBtnBg = isDark ? const Color(0xFF64748B) : const Color(0xFF64748B);

    final avatarWidget = CircleAvatar(
      radius: 24,
      backgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFD6D3D1),
      backgroundImage: (widget.avatarPath.isNotEmpty && File(widget.avatarPath).existsSync())
          ? FileImage(File(widget.avatarPath))
          : null,
      child: (widget.avatarPath.isEmpty || !File(widget.avatarPath).existsSync())
          ? Text(
              widget.senderInitial.isNotEmpty ? widget.senderInitial[0].toUpperCase() : '?',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: isDark ? Colors.white : const Color(0xFF1E293B)),
            )
          : null,
    );

    return SizedBox(
      width: 274,
      height: 48,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                avatarWidget,
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () async {
                    if (_playing) {
                      await _player.pause();
                    } else {
                      await _player.play(DeviceFileSource(widget.filePath));
                      try { await _player.setPlaybackRate(_speed); } catch (_) {}
                    }
                  },
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: playBtnBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: LayoutBuilder(
                    builder: (ctx, box) {
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) async {
                          if (_dur.inMilliseconds > 0 && box.maxWidth > 0) {
                            final ratio = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
                            await _player.seek(Duration(milliseconds: (_dur.inMilliseconds * ratio).toInt()));
                          }
                        },
                        onHorizontalDragUpdate: (d) async {
                          if (_dur.inMilliseconds > 0 && box.maxWidth > 0) {
                            final ratio = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
                            await _player.seek(Duration(milliseconds: (_dur.inMilliseconds * ratio).toInt()));
                          }
                        },
                        child: SizedBox(
                          height: 28,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: List.generate(_waveHeights.length, (i) {
                              final barRatio = i / _waveHeights.length;
                              final isPlayed = barRatio <= progress;
                              return Container(
                                width: 2.5,
                                height: 22 * _waveHeights[i],
                                decoration: BoxDecoration(
                                  color: isPlayed ? activeWaveColor : inactiveWaveColor,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              );
                            }),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${_pos.inMinutes}:${(_pos.inSeconds % 60).toString().padLeft(2, '0')}',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isDark ? Colors.white70 : const Color(0xFF64748B)),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: _cycleSpeed,
                  child: Container(
                    height: 22,
                    constraints: const BoxConstraints(minWidth: 42),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 1),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      _speed == 1.0 ? '1x' : (_speed == 1.5 ? '1.5x' : '2x'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF1E293B),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
          if (widget.sentTimeText.isNotEmpty)
            PositionedDirectional(
              bottom: 0,
              end: 14,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.sentTimeText,
                    style: TextStyle(
                      fontSize: 10.2,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                    ),
                  ),
                  if (widget.isMe) ...[
                    const SizedBox(width: 3),
                    Icon(
                      widget.delivered ? Icons.done_all_rounded : (widget.sentToNet ? Icons.done_rounded : Icons.access_time_rounded),
                      size: 14,
                      color: widget.delivered
                          ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0F172A))
                          : (isDark ? Colors.white70 : const Color(0xFF475569)),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class DirectChatScreen extends StatefulWidget {
  final PeerContact peer;
  final String myAvatarPath;
  final VoidCallback onVoiceCall;
  final VoidCallback onVideoCall;
  final List<PeerContact> allPeers;
  final bool isArabic;
  final List<ChatMessage> messages;
  final Future<void> Function(ChatMessage msg, String? emoji) onReactToMessage;
  final Future<void> Function(String msgId)? onViewOnceOpened;
  final Future<void> Function(ChatMessage msg, bool forEveryone) onDeleteMessage;
  final int disappearHours;
  final Future<void> Function(int hours) onSetDisappearHours;
  final VoidCallback? onInviteGroupMembers;
  final Future<void> Function()? onChangeGroupAvatar;
  final bool isGroupAdmin;
  final bool isGroupLocked;
  final bool isGroupManualLocked;
  final String groupQuietHours;
  final List<String> pendingGroupMemberIds;
  final Future<void> Function(String memberId)? onKickGroupMember;
  final Future<void> Function(bool locked, String quietHours)? onUpdateGroupSettings;
  final String? activeGroupCallText;
  final VoidCallback? onTapActiveGroupCall;
  final String? typingUserName;
  final ValueListenable<int>? typingListenable;
  final String? Function()? typingLookup;
  final VoidCallback? onTyping;
  final Future<void> Function(PeerContact target, String filePath, String fileName)
      onForwardToPeer;
  final Future<void> Function(String text, {String? fileName, String? filePath}) onSend;
  final Future<void> Function(String peerId, String text, {String? fileName, String? filePath})? onSendToPeerId;

  const DirectChatScreen({
    super.key,
    required this.peer,
    this.myAvatarPath = '',
    required this.onVoiceCall,
    required this.onVideoCall,
    required this.allPeers,
    required this.isArabic,
    required this.messages,
    required this.onReactToMessage,
    this.onViewOnceOpened,
    required this.onDeleteMessage,
    this.disappearHours = 0,
    required this.onSetDisappearHours,
    this.onInviteGroupMembers,
    this.onChangeGroupAvatar,
    this.isGroupAdmin = false,
    this.isGroupLocked = false,
    this.isGroupManualLocked = false,
    this.groupQuietHours = '',
    this.pendingGroupMemberIds = const [],
    this.onKickGroupMember,
    this.onUpdateGroupSettings,
    this.activeGroupCallText,
    this.onTapActiveGroupCall,
    this.typingUserName,
    this.typingListenable,
    this.typingLookup,
    this.onTyping,
    required this.onForwardToPeer,
    required this.onSend,
    this.onSendToPeerId,
  });

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
  void _onMessagesRevisionChanged() {
    if (mounted) setState(() {});
  }

  final _msgCtrl = TextEditingController();
  ChatMessage? _replyingToMsg;
  final _scrollCtrl = ScrollController();
  final _recorder = AudioRecorder();
  final _picker = ImagePicker();
  Timer? _refreshTimer;
  Timer? _recTimer;
  bool _isRecording = false;
  int _recSeconds = 0;
  int _lastTypingSentMs = 0;
  late int _currentDisappearHours = widget.disappearHours;
  bool _showStickerTray = false;
  int _stickerTabIdx = 0;
  final PageController _stickerPageCtrl = PageController();
  double _lastKeyboardHeight = 315.0;
  List<String> _chatCustomStickers = [];
  bool _stickersLoaded = false;

  Future<void> _loadChatCustomStickers() async {
    final prefs = await SharedPreferences.getInstance();
    final list = List<String>.from(prefs.getStringList('direct_custom_stickers_v1') ?? []);
    if (mounted) {
      setState(() {
        _chatCustomStickers = list.where((p) => File(p).existsSync()).toList();
        _stickersLoaded = true;
      });
    }
  }

  Future<void> _saveFileToMyStickers(String sourcePath) async {
    try {
      if (!File(sourcePath).existsSync()) return;
      final prefs = await SharedPreferences.getInstance();
      final list = List<String>.from(prefs.getStringList('direct_custom_stickers_v1') ?? []);
      final appDir = await getApplicationDocumentsDirectory();
      final stDir = Directory('${appDir.path}/custom_stickers');
      if (!await stDir.exists()) await stDir.create(recursive: true);
      final saved = await File(sourcePath).copy('${stDir.path}/st_${DateTime.now().millisecondsSinceEpoch}.png');
      list.insert(0, saved.path);
      await prefs.setStringList('direct_custom_stickers_v1', list);
      if (mounted) {
        setState(() {
          _chatCustomStickers = list;
          _stickersLoaded = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('✅ تمت إضافة الملصق إلى ملصقاتك', '✅ Sticker added to your stickers')),
            backgroundColor: const Color(0xFF059669),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (_) {}
  }

  bool _isStickerAlreadyAdded(String path) {
    try {
      final f = File(path);
      if (!f.existsSync()) return false;
      final targetLen = f.lengthSync();
      for (final p in _chatCustomStickers) {
        if (p == path) return true;
        final cf = File(p);
        if (cf.existsSync() && cf.lengthSync() == targetLen) return true;
      }
    } catch (_) {}
    return false;
  }

  void _openReceivedStickerPreview(String stickerPath) {
    if (!_stickersLoaded) unawaited(_loadChatCustomStickers());
    final alreadyAdded = _isStickerAlreadyAdded(stickerPath);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111827),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(24)),
                child: Image.file(File(stickerPath), width: 180, height: 180, fit: BoxFit.contain),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: alreadyAdded ? const Color(0xFF334155) : const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: alreadyAdded
                      ? null
                      : () {
                          Navigator.pop(sCtx);
                          _saveFileToMyStickers(stickerPath);
                        },
                  icon: Icon(alreadyAdded ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded, size: 21),
                  label: Text(
                    alreadyAdded ? tr('تمت إضافته ✓', 'Already Added ✓') : tr('إضافة إلى ملصقاتي', 'Add to My Stickers'),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _sendStickerAssetOrFile(String path, {required bool isAsset}) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final outPath = '${appDir.path}/sent_stk_${DateTime.now().millisecondsSinceEpoch}.png';
      if (isAsset) {
        final bd = await rootBundle.load(path);
        await File(outPath).writeAsBytes(bd.buffer.asUint8List());
        final prefs = await SharedPreferences.getInstance();
        final list = List<String>.from(prefs.getStringList('direct_custom_stickers_v1') ?? []);
        final stDir = Directory('${appDir.path}/custom_stickers');
        if (!await stDir.exists()) await stDir.create(recursive: true);
        final tagName = path.split('/').last;
        final cachedAsset = File('${stDir.path}/fav_$tagName');
        if (!await cachedAsset.exists()) {
          await cachedAsset.writeAsBytes(bd.buffer.asUint8List());
        }
        list.remove(cachedAsset.path);
        list.insert(0, cachedAsset.path);
        await prefs.setStringList('direct_custom_stickers_v1', list);
        if (mounted) setState(() => _chatCustomStickers = list);
      } else {
        await File(path).copy(outPath);
        final prefs = await SharedPreferences.getInstance();
        final list = List<String>.from(prefs.getStringList('direct_custom_stickers_v1') ?? []);
        list.remove(path);
        list.insert(0, path);
        await prefs.setStringList('direct_custom_stickers_v1', list);
        if (mounted) setState(() => _chatCustomStickers = list);
      }
      await widget.onSend('', fileName: 'sticker_${DateTime.now().millisecondsSinceEpoch}.png', filePath: outPath);
      if (mounted) setState(() {});
      _jumpToLatest();
    } catch (_) {}
  }

  Future<void> _handleAddStickerFromSource(bool fromWhatsApp) async {
    if (fromWhatsApp && Platform.isAndroid) {
      if (!await Permission.manageExternalStorage.isGranted) {
        await Permission.manageExternalStorage.request();
      }
      final waDirs = [
        Directory('/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Stickers'),
        Directory('/storage/emulated/0/WhatsApp/Media/WhatsApp Stickers'),
        Directory('/storage/emulated/0/Android/media/com.whatsapp.w4b/WhatsApp Business/Media/WhatsApp Business Stickers'),
      ];
      final foundStickers = <File>[];
      for (final d in waDirs) {
        try {
          if (await d.exists()) {
            await for (final ent in d.list(followLinks: false)) {
              if (ent is File) {
                final low = ent.path.toLowerCase();
                if ((low.endsWith('.webp') || low.endsWith('.png')) && ent.lengthSync() > 1500) {
                  foundStickers.add(ent);
                }
              }
            }
          }
        } catch (_) {}
      }
      if (foundStickers.isNotEmpty && mounted) {
        foundStickers.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
        final selected = <String>{};
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: const Color(0xFF111827),
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
          builder: (wCtx) => StatefulBuilder(
            builder: (wCtx, setWState) => SizedBox(
              height: MediaQuery.of(context).size.height * 0.62,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(tr('ملصقات واتساب (${foundStickers.length})', 'WhatsApp Stickers (${foundStickers.length})'),
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                        TextButton(
                          onPressed: () {
                            setWState(() {
                              if (selected.length == foundStickers.length) {
                                selected.clear();
                              } else {
                                selected.addAll(foundStickers.map((e) => e.path));
                              }
                            });
                          },
                          child: Text(selected.length == foundStickers.length ? tr('إلغاء الكل', 'Clear') : tr('تحديد الكل', 'Select All')),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: GridView.builder(
                      padding: const EdgeInsets.all(10),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 5, mainAxisSpacing: 8, crossAxisSpacing: 8),
                      itemCount: foundStickers.length,
                      itemBuilder: (_, i) {
                        final f = foundStickers[i];
                        final isSel = selected.contains(f.path);
                        return GestureDetector(
                          onTap: () => setWState(() => isSel ? selected.remove(f.path) : selected.add(f.path)),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: isSel ? const Color(0xFF059669).withValues(alpha: 0.35) : const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: isSel ? const Color(0xFF10B981) : Colors.transparent, width: 2),
                            ),
                            child: Image.file(f, fit: BoxFit.contain),
                          ),
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF059669), padding: const EdgeInsets.symmetric(vertical: 12)),
                        onPressed: selected.isEmpty ? null : () async {
                          final prefs = await SharedPreferences.getInstance();
                          final list = List<String>.from(prefs.getStringList('direct_custom_stickers_v1') ?? []);
                          final appDir = await getApplicationDocumentsDirectory();
                          final stDir = Directory('${appDir.path}/custom_stickers');
                          if (!await stDir.exists()) await stDir.create(recursive: true);
                          int idx = 0;
                          for (final sp in selected) {
                            final out = await File(sp).copy('${stDir.path}/wa_${DateTime.now().millisecondsSinceEpoch}_${idx++}.webp');
                            list.insert(0, out.path);
                          }
                          await prefs.setStringList('direct_custom_stickers_v1', list);
                          if (mounted) setState(() => _chatCustomStickers = list);
                          if (wCtx.mounted) Navigator.pop(wCtx);
                        },
                        child: Text(tr('إضافة المحدد (${selected.length})', 'Add Selected (${selected.length})'), style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        return;
      }
    }
    final res = await FilePicker.platform.pickFiles(
      type: fromWhatsApp ? FileType.any : FileType.custom,
      allowedExtensions: fromWhatsApp ? null : ['png', 'jpg', 'jpeg', 'webp', 'zip', 'wastickers'],
      allowMultiple: true,
    );
    if (res == null || res.files.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final list = List<String>.from(prefs.getStringList('direct_custom_stickers_v1') ?? []);
    final appDir = await getApplicationDocumentsDirectory();
    final stDir = Directory('${appDir.path}/custom_stickers');
    if (!await stDir.exists()) await stDir.create(recursive: true);
    int idx = 0;
    for (final f in res.files) {
      final p = f.path;
      if (p == null || !File(p).existsSync()) continue;
      final low = p.toLowerCase();
      if (low.endsWith('.zip') || low.endsWith('.wastickers')) {
        try {
          final bytes = await File(p).readAsBytes();
          final archive = ZipDecoder().decodeBytes(bytes);
          for (final entry in archive) {
            if (!entry.isFile) continue;
            final ename = entry.name.toLowerCase();
            if (ename.endsWith('.png') || ename.endsWith('.webp') || ename.endsWith('.jpg') || ename.endsWith('.jpeg')) {
              final data = entry.content as List<int>;
              if (data.length > 200) {
                final out = File('${stDir.path}/st_${DateTime.now().millisecondsSinceEpoch}_${idx++}.png');
                await out.writeAsBytes(data);
                list.insert(0, out.path);
              }
            }
          }
        } catch (_) {}
      } else if (low.endsWith('.png') || low.endsWith('.webp') || low.endsWith('.jpg') || low.endsWith('.jpeg')) {
        final out = await File(p).copy('${stDir.path}/st_${DateTime.now().millisecondsSinceEpoch}_${idx++}.png');
        list.insert(0, out.path);
      }
    }
    await prefs.setStringList('direct_custom_stickers_v1', list);
    if (mounted) setState(() => _chatCustomStickers = list);
  }

  Future<void> _handleCreateMemeStickerInChat() async {
    final pick = await FilePicker.platform.pickFiles(type: FileType.image);
    if (pick == null || pick.files.single.path == null || !mounted) return;
    final srcPath = pick.files.single.path!;
    final capCtrl = TextEditingController();
    final caption = await showDialog<String>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: const Color(0xFF111827),
        title: Text(tr('إنشاء ملصق مع نص', 'Create Sticker with Text'), style: const TextStyle(color: Colors.white, fontSize: 16)),
        content: TextField(
          controller: capCtrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: tr('اكتب عبارة الملصق...', 'Type sticker caption...'),
            hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx), child: Text(tr('إلغاء', 'Cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF059669)),
            onPressed: () => Navigator.pop(dCtx, capCtrl.text.trim()),
            child: Text(tr('إنشاء وحفظ', 'Create')),
          ),
        ],
      ),
    );
    if (caption == null) return;
    final prefs = await SharedPreferences.getInstance();
    final list = List<String>.from(prefs.getStringList('direct_custom_stickers_v1') ?? []);
    final appDir = await getApplicationDocumentsDirectory();
    final stDir = Directory('${appDir.path}/custom_stickers');
    if (!await stDir.exists()) await stDir.create(recursive: true);
    final outFile = File('${stDir.path}/meme_${DateTime.now().millisecondsSinceEpoch}.png');
    try {
      final rawBytes = await File(srcPath).readAsBytes();
      final codec = await ui.instantiateImageCodec(rawBytes, targetWidth: 320, targetHeight: 320);
      final frame = await codec.getNextFrame();
      final img = frame.image;
      final w = img.width.toDouble();
      final h = img.height.toDouble();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.clipRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, h), const Radius.circular(28)));
      canvas.drawImage(img, Offset.zero, Paint());
      if (caption.isNotEmpty) {
        final strokeTp = TextPainter(
          text: TextSpan(
            text: caption,
            style: TextStyle(
              fontSize: (w * 0.13).clamp(18.0, 36.0),
              fontWeight: FontWeight.w900,
              foreground: Paint()..style = PaintingStyle.stroke..strokeWidth = 4.5..color = Colors.black,
            ),
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
        )..layout(maxWidth: w - 16);
        final fillTp = TextPainter(
          text: TextSpan(
            text: caption,
            style: TextStyle(
              fontSize: (w * 0.13).clamp(18.0, 36.0),
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
        )..layout(maxWidth: w - 16);
        final dx = (w - fillTp.width) / 2;
        final dy = h - fillTp.height - 10;
        strokeTp.paint(canvas, Offset(dx, dy));
        fillTp.paint(canvas, Offset(dx, dy));
      }
      final rendered = await recorder.endRecording().toImage(img.width, img.height);
      final pngData = await rendered.toByteData(format: ui.ImageByteFormat.png);
      if (pngData != null) {
        await outFile.writeAsBytes(pngData.buffer.asUint8List());
        list.insert(0, outFile.path);
        await prefs.setStringList('direct_custom_stickers_v1', list);
        if (mounted) setState(() => _chatCustomStickers = list);
      }
    } catch (_) {}
  }

  void _jumpToLatest() {
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(0.0,
          duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
    }
  }

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _messagesRevision.removeListener(_onMessagesRevisionChanged);
    _refreshTimer?.cancel();
    _recTimer?.cancel();
    _recorder.dispose();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _showBubbleReactionBar(ChatMessage m) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(32),
                boxShadow: const [
                  BoxShadow(color: Colors.black38, blurRadius: 14, offset: Offset(0, 6)),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final emoji in ['❤️', '😍', '👍', '😂', '😮', '😢', '🙏'])
                    InkWell(
                      onTap: () async {
                        Navigator.pop(ctx);
                        final next = (m.reaction == emoji) ? null : emoji;
                        await widget.onReactToMessage(m, next);
                        if (mounted) setState(() {});
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5.5),
                        child: Text(emoji, style: const TextStyle(fontSize: 25)),
                      ),
                    ),
                  InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      _openExtendedReactionPicker(m);
                    },
                    child: Container(
                      margin: const EdgeInsetsDirectional.only(start: 4),
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Colors.white12,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(20),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Builder(builder: (_) {
                      var copyText = m.text;
                      copyText = copyText.replaceAll(RegExp(r'^\[GRP:[^\]]+\]\s*'), '');
                      copyText = copyText.replaceAll(RegExp(r'^\[SENDER:[^\]]+\]\s*'), '');
                      if (copyText.startsWith('↩️ ') && copyText.contains('\n')) {
                        copyText = copyText.substring(copyText.indexOf('\n') + 1);
                      }
                      copyText = copyText.replaceAll(RegExp(r'\[LOC:[^\]]+\]'), '').replaceAll('[VIEW_ONCE]', '').replaceAll('[VIEWED_ONCE]', '').trim();
                      if (copyText.isEmpty) return const SizedBox.shrink();
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton.icon(
                            onPressed: () async {
                              Navigator.pop(ctx);
                              await Clipboard.setData(ClipboardData(text: copyText));
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(widget.isArabic ? '✅ تم نسخ النص' : '✅ Text copied'),
                                    backgroundColor: const Color(0xFF059669),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.copy_rounded, color: Color(0xFF34D399), size: 19),
                            label: Text(widget.isArabic ? 'نسخ' : 'Copy', style: const TextStyle(color: Color(0xFF34D399))),
                          ),
                          const SizedBox(width: 4),
                        ],
                      );
                    }),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _openForwardMessagePicker(m);
                      },
                      icon: const Icon(Icons.forward_rounded, color: Color(0xFF38BDF8), size: 19),
                      label: Text(widget.isArabic ? 'تحويل' : 'Forward', style: const TextStyle(color: Color(0xFF38BDF8))),
                    ),
                  const SizedBox(width: 4),
                  TextButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await widget.onDeleteMessage(m, false);
                      if (mounted) setState(() {});
                    },
                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.white70, size: 19),
                    label: Text(widget.isArabic ? 'حذف لدي' : 'Delete for me', style: const TextStyle(color: Colors.white)),
                  ),
                  if (m.isMe) ...[
                    const SizedBox(width: 6),
                    TextButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await widget.onDeleteMessage(m, true);
                        if (mounted) setState(() {});
                      },
                      icon: const Icon(Icons.delete_forever_rounded, color: Colors.redAccent, size: 19),
                      label: Text(widget.isArabic ? 'حذف لدى الجميع' : 'Delete for everyone', style: const TextStyle(color: Colors.redAccent)),
                    ),
                  ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openExtendedReactionPicker(ChatMessage m) async {
    const allEmojis = [
      '❤️', '😍', '🥰', '😘', '👍', '👎', '😂', '🤣', '😊', '🥹',
      '😮', '😱', '😢', '😭', '😡', '🤬', '🙏', '👏', '🔥', '💯',
      '🎉', '🥳', '🌹', '💐', '✨', '⭐', '🤝', '💪', '🤲', '🤍',
      '💙', '💚', '💛', '🧡', '💜', '🖤', '🤩', '😎', '🤔', '😴',
    ];
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: GridView.builder(
            shrinkWrap: true,
            itemCount: allEmojis.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 8,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemBuilder: (_, i) {
              final e = allEmojis[i];
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  Navigator.pop(ctx);
                  final next = (m.reaction == e) ? null : e;
                  await widget.onReactToMessage(m, next);
                  if (mounted) setState(() {});
                },
                child: Center(child: Text(e, style: const TextStyle(fontSize: 26))),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _openForwardMessagePicker(ChatMessage m) async {
    final targets = widget.allPeers.where((p) => p.nodeId.isNotEmpty).toList();
    if (targets.isEmpty) return;
    final picked = await showModalBottomSheet<PeerContact>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Text(
                widget.isArabic ? 'تحويل الرسالة إلى...' : 'Forward message to...',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            for (final p in targets)
              ListTile(
                leading: CircleAvatar(
                  backgroundImage: (p.avatarPath.isNotEmpty && File(p.avatarPath).existsSync())
                      ? FileImage(File(p.avatarPath))
                      : null,
                  child: (p.avatarPath.isEmpty || !File(p.avatarPath).existsSync())
                      ? Text(p.name.isNotEmpty ? p.name[0].toUpperCase() : '?')
                      : null,
                ),
                title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(p.nodeId.startsWith('GRP_')
                    ? (widget.isArabic ? 'مجموعة' : 'Group')
                    : (widget.isArabic ? 'جهة اتصال' : 'Contact')),
                onTap: () => Navigator.pop(ctx, p),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    final hasFile = m.filePath != null && File(m.filePath!).existsSync();
    final isGrpSrc = widget.peer.nodeId.startsWith('GRP_') && !m.isMe && m.text.contains('\n');
    final cleanTxt = isGrpSrc ? m.text.substring(m.text.indexOf('\n') + 1) : m.text;
    if (hasFile) {
      await widget.onForwardToPeer(picked, m.filePath!, m.fileName ?? 'file');
    } else if (cleanTxt.trim().isNotEmpty) {
      await widget.onForwardToPeer(picked, '', cleanTxt);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(widget.isArabic ? 'تم تحويل الرسالة إلى ${picked.name}' : 'Forwarded to ${picked.name}'),
        ),
      );
    }
  }

  String _fmtTime(int ms) => _format12Hour(ms, widget.isArabic);

  Future<void> _toggleVoiceRecord() async {
    if (_isRecording) {
      _recTimer?.cancel();
      final path = await _recorder.stop();
      setState(() {
        _isRecording = false;
        _recSeconds = 0;
      });
      if (path != null && File(path).existsSync()) {
        final name = 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await widget.onSend('', fileName: name, filePath: path);
        setState(() {});
        _jumpToLatest();
      }
    } else {
      final perm = await Permission.microphone.request();
      if (!perm.isGranted) return;
      final dir = await getTemporaryDirectory();
      final outPath = '${dir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: outPath);
      setState(() {
        _isRecording = true;
        _recSeconds = 0;
      });
      _recTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _recSeconds++);
      });
    }
  }

  Future<void> _cancelVoiceRecord() async {
    _recTimer?.cancel();
    final path = await _recorder.stop();
    if (path != null && File(path).existsSync()) {
      try { await File(path).delete(); } catch (_) {}
    }
    setState(() {
      _isRecording = false;
      _recSeconds = 0;
    });
  }

  void _openCameraOptions() {
    final ar = widget.isArabic;
    final isDarkCam = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDarkCam ? const Color(0xFF18181B) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDBEAFE),
                  child: Icon(Icons.photo_camera_rounded, color: Color(0xFF0F172A)),
                ),
                title: Text(tr('التقاط صورة بالكاميرا', 'Take Photo'),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await WakelockPlus.enable();
                  final res = await Navigator.of(context).push<ProCameraResult>(
                    MaterialPageRoute(
                      builder: (_) => ProCameraScreen(
                        startInVideoMode: false,
                        initialCaption: _msgCtrl.text.trim(),
                      ),
                    ),
                  );
                  await WakelockPlus.disable();
                  if (res != null) {
                    final baseCap = res.locationTag.isNotEmpty
                        ? (res.caption.isEmpty ? res.locationTag : '${res.caption}\n${res.locationTag}')
                        : res.caption;
                    final finalCap = res.viewOnce
                        ? (baseCap.isEmpty ? '[VIEW_ONCE]' : '[VIEW_ONCE] $baseCap')
                        : baseCap;
                    await widget.onSend(finalCap,
                        fileName: res.fileName, filePath: res.filePath);
                    _msgCtrl.clear();
                    setState(() {});
                    _jumpToLatest();
                  }
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDBEAFE),
                  child: Icon(Icons.videocam_rounded, color: Color(0xFF0F172A)),
                ),
                title: Text(tr('تصوير فيديو بالكاميرا', 'Record Video'),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await WakelockPlus.enable();
                  final res = await Navigator.of(context).push<ProCameraResult>(
                    MaterialPageRoute(
                      builder: (_) => ProCameraScreen(
                        startInVideoMode: true,
                        initialCaption: _msgCtrl.text.trim(),
                      ),
                    ),
                  );
                  await WakelockPlus.disable();
                  if (res != null) {
                    final baseCap = res.locationTag.isNotEmpty
                        ? (res.caption.isEmpty ? res.locationTag : '${res.caption}\n${res.locationTag}')
                        : res.caption;
                    final finalCap = res.viewOnce
                        ? (baseCap.isEmpty ? '[VIEW_ONCE]' : '[VIEW_ONCE] $baseCap')
                        : baseCap;
                    await widget.onSend(finalCap,
                        fileName: res.fileName, filePath: res.filePath);
                    _msgCtrl.clear();
                    setState(() {});
                    _jumpToLatest();
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    final kbInset = MediaQuery.of(context).viewInsets.bottom;
    if (kbInset > 180) _lastKeyboardHeight = kbInset;
    final chatMsgs = widget.messages
        .where((m) => m.peerNodeId == widget.peer.nodeId)
        .toList()
        .reversed
        .toList();

    final isDarkChat = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: isDarkChat ? const Color(0xFF070D11) : const Color(0xFFE4DDD1),
      appBar: AppBar(
        title: InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ChatProfileScreen(
                  peer: widget.peer,
                  isArabic: ar,
                  messages: widget.messages,
                  allPeers: widget.allPeers,
                  onVoiceCall: widget.onVoiceCall,
                  onVideoCall: widget.onVideoCall,
                  disappearHours: _currentDisappearHours,
                  onSetDisappearHours: (hrs) async {
                    await widget.onSetDisappearHours(hrs);
                    if (mounted) setState(() => _currentDisappearHours = hrs);
                  },
                  onInviteGroupMembers: widget.onInviteGroupMembers,
                  onChangeGroupAvatar: widget.onChangeGroupAvatar,
                  isGroupAdmin: widget.isGroupAdmin,
                  isGroupManualLocked: widget.isGroupManualLocked,
                  groupQuietHours: widget.groupQuietHours,
                  pendingGroupMemberIds: widget.pendingGroupMemberIds,
                  onKickGroupMember: widget.onKickGroupMember,
                  onUpdateGroupSettings: widget.onUpdateGroupSettings,
                ),
              ),
            ).then((_) {
              if (mounted) setState(() {});
            });
          },
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: const Color(0xFFE2E8F0),
                backgroundImage: _fastFileExists(widget.peer.avatarPath)
                    ? FileImage(File(widget.peer.avatarPath))
                    : null,
                child: !_fastFileExists(widget.peer.avatarPath)
                    ? Text(widget.peer.name.isNotEmpty ? widget.peer.name[0].toUpperCase() : '?',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)))
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.peer.name, style: const TextStyle(fontSize: 16), overflow: TextOverflow.ellipsis),
              Builder(builder: (_) {
                final isGrpHdr = widget.peer.nodeId.startsWith('GRP_');
                const bool isTypingNow = false;
                String subLine;
                if (isGrpHdr) {
                  final ids = widget.peer.irohId.split(',').where((e) => e.isNotEmpty).toList();
                  final names = <String>[tr('أنت', 'You')];
                  for (final id in ids) {
                    final found = widget.allPeers.where((p) => p.nodeId == id).firstOrNull;
                    if (found != null && found.name.isNotEmpty) names.add(found.name);
                  }
                  subLine = names.join(tr('، ', ', '));
                } else {
                  if (widget.peer.isOnline) {
                    subLine = tr('متصل', 'Online');
                  } else if (widget.peer.lastSeenMs > 0) {
                    final dt = DateTime.fromMillisecondsSinceEpoch(widget.peer.lastSeenMs);
                    final now = DateTime.now();
                    final isToday = dt.year == now.year && dt.month == now.month && dt.day == now.day;
                    final yest = now.subtract(const Duration(days: 1));
                    final isYest = dt.year == yest.year && dt.month == yest.month && dt.day == yest.day;
                    final h12 = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
                    final ampm = dt.hour >= 12 ? tr('م', 'PM') : tr('ص', 'AM');
                    final timeStr = '${h12.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} $ampm';
                    if (isToday) {
                      subLine = tr('آخر ظهور $timeStr', 'Last seen $timeStr');
                    } else if (isYest) {
                      subLine = tr('آخر ظهور أمس $timeStr', 'Last seen yesterday $timeStr');
                    } else {
                      final dateStr = '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
                      subLine = tr('آخر ظهور $dateStr $timeStr', 'Last seen $dateStr $timeStr');
                    }
                  } else {
                    subLine = tr('آخر ظهور', 'Last seen');
                  }
                }
                return Text(
                  subLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: isTypingNow ? FontWeight.bold : FontWeight.normal,
                    color: isTypingNow
                        ? const Color(0xFF008069)
                        : (isGrpHdr
                            ? const Color(0xFF64748B)
                            : (widget.peer.isOnline ? const Color(0xFF10B981) : const Color(0xFFD97706))),
                  ),
                );
              }),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.videocam_outlined, size: 24, color: _adaptiveInk(context)),
            tooltip: tr('مكالمة فيديو', 'Video Call'),
            onPressed: widget.onVideoCall,
          ),
          IconButton(
            icon: Icon(Icons.call_outlined, size: 22, color: _adaptiveInk(context)),
            tooltip: tr('مكالمة صوتية', 'Voice Call'),
            onPressed: widget.onVoiceCall,
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                isComplex: true,
                willChange: false,
                painter: _DirectChatWallpaperPainter(isDark: isDarkChat),
              ),
            ),
          ),
          Column(
            children: [
          if (widget.activeGroupCallText != null)
            GestureDetector(
              onTap: widget.onTapActiveGroupCall,
              child: Container(
                width: double.infinity, color: const Color(0xFF059669),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.phone_in_talk_rounded, color: Colors.white, size: 17),
                  const SizedBox(width: 8),
                  Flexible(child: Text(widget.activeGroupCallText!, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scrollCtrl,
              reverse: true,
              cacheExtent: 450,
              physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
              padding: const EdgeInsets.all(14),
              itemCount: chatMsgs.length,
              itemBuilder: (ctx, i) {
                final m = chatMsgs[i];
                final isViewOnce = m.text.contains('[VIEW_ONCE]');
                final isViewedOnce = m.text.contains('[VIEWED_ONCE]');
                final fileExists = !isViewOnce && !isViewedOnce && _fastFileExists(m.filePath);
                final hasValidImage = m.isImage && fileExists;
                final isStickerMsg = hasValidImage && (m.fileName ?? '').startsWith('sticker_');
                final hasValidAudio = m.isAudio && fileExists;

                return RepaintBoundary(
                  key: ValueKey('msg_${m.id}'),
                  child: Align(
                  alignment: m.isMe
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  child: GestureDetector(
                    onLongPress: () => _showBubbleReactionBar(m),
                    onHorizontalDragEnd: (details) {
                      final vx = details.primaryVelocity ?? 0;
                      final triggered = ar ? (vx > 240) : (vx < -240);
                      if (triggered) {
                        setState(() => _replyingToMsg = m);
                      }
                    },
                    child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: (hasValidImage || m.isVideo)
                        ? const EdgeInsets.all(3)
                        : (hasValidAudio
                            ? const EdgeInsets.fromLTRB(5, 5, 5, 5)
                            : const EdgeInsets.all(10)),
                    constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.78),
                    decoration: BoxDecoration(
                      color: isStickerMsg
                          ? Colors.transparent
                          : (Theme.of(context).brightness == Brightness.dark
                              ? (m.isMe ? const Color(0xFF065F46) : const Color(0xFF1F2C34))
                              : (m.isMe ? const Color(0xFFD1FAE5) : Colors.white)),
                      borderRadius: hasValidAudio
                          ? BorderRadius.circular(29)
                          : BorderRadius.only(
                              topLeft: Radius.circular(m.isMe ? 22 : 6),
                              topRight: Radius.circular(m.isMe ? 6 : 22),
                              bottomLeft: const Radius.circular(22),
                              bottomRight: const Radius.circular(22),
                            ),
                      border: (m.isMe || isStickerMsg)
                          ? null
                          : Border.all(
                              color: Theme.of(context).brightness == Brightness.dark
                                  ? const Color(0xFF334155)
                                  : const Color(0xFFE5E7EB),
                              width: 1),
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: hasValidImage ? 230 : double.infinity),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                        if (!isStickerMsg && widget.peer.nodeId.startsWith('GRP_') && (hasValidImage || hasValidAudio || m.isVideo || m.fileName != null))
                          Padding(
                            padding: const EdgeInsetsDirectional.only(bottom: 4, start: 12, end: 12, top: 2),
                            child: Text(
                              m.isMe
                                  ? (tr('أنت', 'You'))
                                  : (m.text.contains('\n') ? m.text.split('\n').first : (m.text.isNotEmpty ? m.text : widget.peer.name)),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: m.isMe
                                    ? (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF047857))
                                    : (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF34D399) : const Color(0xFF008069)),
                              ),
                            ),
                          ),
                        if (isViewedOnce)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.visibility_off_rounded, size: 18, color: Colors.grey.shade600),
                                const SizedBox(width: 8),
                                Text(
                                  tr('تمت المشاهدة', 'Opened'),
                                  style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          )
                        else if (isViewOnce)
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () async {
                              if (m.isMe) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(duration: const Duration(seconds: 2), content: Text(tr('لا يمكنك فتح وسائط العرض لمرة واحدة التي أرسلتها', 'You cannot open your own View Once media'))),
                                );
                                return;
                              }
                              final pStr = m.filePath ?? '';
                              if (pStr.isEmpty || !File(pStr).existsSync()) return;
                              await const MethodChannel('p2p_direct/native').invokeMethod('setSecureScreen', {'secure': true});
                              try {
                                if (m.isVideo) {
                                  await OpenFilex.open(pStr);
                                  await Future.delayed(const Duration(seconds: 2));
                                } else if (mounted) {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => FullscreenImageViewer(
                                        heroTag: 'vo_${m.id}',
                                        imagePath: pStr,
                                        senderName: widget.peer.name,
                                        sentTime: _fmtTime(m.timestampMs),
                                        isArabic: ar,
                                        allPeers: const [],
                                        onForwardToPeer: (_) async {},
                                        currentReaction: null,
                                        onReact: (_) async {},
                                        onQuickReply: (_) async {},
                                        onSendEdited: (_) async {},
                                      ),
                                    ),
                                  );
                                }
                              } finally {
                                await const MethodChannel('p2p_direct/native').invokeMethod('setSecureScreen', {'secure': false});
                                try { if (File(pStr).existsSync()) await File(pStr).delete(); } catch (_) {}
                                final idx = widget.messages.indexWhere((x) => x.id == m.id);
                                if (idx != -1) {
                                  widget.messages[idx] = ChatMessage(
                                    id: m.id,
                                    peerNodeId: m.peerNodeId,
                                    isMe: m.isMe,
                                    text: '[VIEWED_ONCE]',
                                    fileName: null,
                                    filePath: null,
                                    timestampMs: m.timestampMs,
                                    sentToNet: m.sentToNet,
                                    delivered: m.delivered,
                                    reaction: m.reaction,
                                  );
                                }
                                if (widget.onViewOnceOpened != null) await widget.onViewOnceOpened!(m.id);
                                if (mounted) setState(() {});
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF047857).withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFF059669), width: 1.4),
                                    ),
                                    child: const Text(
                                      '1×',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF059669)),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    m.isVideo ? tr('فيديو', 'Video') : tr('صورة', 'Photo'),
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: Color(0xFF059669)),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else if (isStickerMsg)
                          GestureDetector(
                            onTap: () => _openReceivedStickerPreview(m.filePath!),
                            child: Image.file(
                              File(m.filePath!),
                              width: 145,
                              height: 145,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const SizedBox(width: 120, height: 120),
                            ),
                          )
                        else if (hasValidImage)
                          GestureDetector(
                            onTap: () => Navigator.push(
                              context,
                              PageRouteBuilder(
                                opaque: false,
                                transitionDuration: const Duration(milliseconds: 200),
                                reverseTransitionDuration: const Duration(milliseconds: 180),
                                transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
                                pageBuilder: (_, __, ___) => FullscreenImageViewer(
                                  heroTag: 'media_${m.id}',
                                  imagePath: m.filePath!,
                                  senderName: m.isMe ? (tr('أنت', 'You')) : widget.peer.name,
                                  sentTime: _fmtTime(m.timestampMs),
                                  isArabic: ar,
                                  allPeers: widget.allPeers,
                                  onForwardToPeer: (target) => widget.onForwardToPeer(
                                    target,
                                    m.filePath!,
                                    m.fileName ?? 'photo.jpg',
                                  ),
                                  currentReaction: m.reaction,
                                  onReact: (emoji) async {
                                    await widget.onReactToMessage(m, emoji);
                                    if (mounted) setState(() {});
                                  },
                                  onQuickReply: (replyTxt) async {
                                    await widget.onSend(
                                        '📷 ${ar ? "رد على صورة" : "Photo reply"}: $replyTxt');
                                    if (mounted) setState(() {});
                                    _jumpToLatest();
                                  },
                                  onSendEdited: (editedPath) async {
                                    await widget.onSend('',
                                        fileName: 'edited_${DateTime.now().millisecondsSinceEpoch}.jpg',
                                        filePath: editedPath);
                                    if (mounted) setState(() {});
                                    _jumpToLatest();
                                  },
                                ),
                              ),
                            ),
                            child: Hero(
                              tag: 'media_${m.id}',
                              child: ClipRRect(
                                borderRadius: widget.peer.nodeId.startsWith('GRP_')
                                    ? BorderRadius.circular(14)
                                    : BorderRadius.only(
                                        topLeft: Radius.circular(m.isMe ? 19 : 5),
                                        topRight: Radius.circular(m.isMe ? 5 : 19),
                                        bottomLeft: const Radius.circular(14),
                                        bottomRight: const Radius.circular(14),
                                      ),
                                child: Image.file(File(m.filePath!),
                                    width: 230, height: 230, cacheWidth: 540, fit: BoxFit.cover),
                              ),
                            ),
                          )
                        else if (hasValidAudio)
                          Builder(builder: (_) {
                            final isGrpAudio = widget.peer.nodeId.startsWith('GRP_');
                            final senderClean = m.isMe
                                ? (tr('أنت', 'You'))
                                : (m.text.contains('\n') ? m.text.split('\n').first.trim() : (m.text.trim().isNotEmpty ? m.text.trim() : widget.peer.name));
                            String speakerAvatar = '';
                            if (m.isMe) {
                              speakerAvatar = widget.myAvatarPath;
                            } else if (isGrpAudio) {
                              final matchedMember = widget.allPeers.where((p) => p.name.trim() == senderClean).firstOrNull;
                              speakerAvatar = matchedMember?.avatarPath ?? '';
                            } else {
                              speakerAvatar = widget.peer.avatarPath;
                            }
                            return AudioBubblePlayer(
                              filePath: m.filePath!,
                              isMe: m.isMe,
                              isArabic: ar,
                              avatarPath: speakerAvatar,
                              senderInitial: senderClean.isNotEmpty ? senderClean : widget.peer.name,
                              sentTimeText: _fmtTime(m.timestampMs),
                              sentToNet: m.sentToNet,
                              delivered: m.delivered,
                            );
                          })
                        else if (m.isVideo)
                          GestureDetector(
                            onTap: () async {
                              final vPath = m.filePath ?? '';
                              final vFile = File(vPath);
                              if (vPath.isEmpty || !vFile.existsSync()) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    duration: const Duration(seconds: 2),
                                    content: Text(tr('ملف الفيديو غير متوفر على الجهاز', 'Video file is unavailable on this device')),
                                  ),
                                );
                                return;
                              }
                              final fSize = vFile.lengthSync();
                              if (!m.isMe && fSize >= 250 * 1024 * 1024) {
                                final p = await SharedPreferences.getInstance();
                                final warnKey = 'large_vid_warn_${m.id}';
                                if (!(p.getBool(warnKey) ?? false) && mounted) {
                                  await showDialog<void>(
                                    context: context,
                                    barrierDismissible: false,
                                    builder: (dCtx) => AlertDialog(
                                      title: Row(
                                        children: [
                                          const Icon(Icons.video_file_rounded, color: Color(0xFFD97706)),
                                          const SizedBox(width: 8),
                                          Expanded(child: Text(tr('تنبيه حجم الفيديو', 'Large Video Notice'))),
                                        ],
                                      ),
                                      content: Text(
                                        tr(
                                          'هذا الملف حجمه كبير ولن يشمله ضغط البيانات وتستطيع الاحتفاظ به أو مسحه إن أردت توفير مساحة.',
                                          'This file is large and will not be included in data compression. You can keep it or delete it if you want to free up space.',
                                        ),
                                        style: const TextStyle(height: 1.5),
                                      ),
                                      actions: [
                                        FilledButton(
                                          onPressed: () => Navigator.of(dCtx).pop(),
                                          child: Text(tr('حسناً', 'OK')),
                                        ),
                                      ],
                                    ),
                                  );
                                  await p.setBool(warnKey, true);
                                  if (!mounted) return;
                                }
                              }
                              Navigator.push(
                                context,
                                PageRouteBuilder(
                                  opaque: false,
                                  transitionDuration: const Duration(milliseconds: 200),
                                  reverseTransitionDuration: const Duration(milliseconds: 180),
                                  transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
                                  pageBuilder: (_, __, ___) => FullscreenVideoPlayer(
                                    heroTag: 'media_${m.id}',
                                    videoPath: vPath,
                                    senderName: m.isMe ? (tr('أنت', 'You')) : widget.peer.name,
                                    sentTime: _fmtTime(m.timestampMs),
                                    isArabic: ar,
                                  ),
                                ),
                              );
                            },
                            child: Container(
                              width: 220,
                              height: 140,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F172A),
                                borderRadius: widget.peer.nodeId.startsWith('GRP_')
                                    ? BorderRadius.circular(14)
                                    : BorderRadius.only(
                                        topLeft: Radius.circular(m.isMe ? 19 : 5),
                                        topRight: Radius.circular(m.isMe ? 5 : 19),
                                        bottomLeft: const Radius.circular(14),
                                        bottomRight: const Radius.circular(14),
                                      ),
                              ),
                              child: Hero(
                                tag: 'media_${m.id}',
                                child: ClipRRect(
                                  borderRadius: widget.peer.nodeId.startsWith('GRP_')
                                      ? BorderRadius.circular(14)
                                      : BorderRadius.only(
                                          topLeft: Radius.circular(m.isMe ? 19 : 5),
                                          topRight: Radius.circular(m.isMe ? 5 : 19),
                                          bottomLeft: const Radius.circular(14),
                                          bottomRight: const Radius.circular(14),
                                        ),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      if (m.filePath != null && File(m.filePath!).existsSync())
                                        Positioned.fill(child: _VideoThumbPreview(key: ValueKey('vthumb_${m.id}'), filePath: m.filePath!)),
                                      Container(color: Colors.black26),
                                      const Icon(Icons.play_circle_fill_rounded, size: 56, color: Colors.white),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          )
                        else if (m.fileName != null)
                          GestureDetector(
                            onTap: () {
                              if (m.filePath != null && File(m.filePath!).existsSync()) {
                                OpenFilex.open(m.filePath!);
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.05),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.insert_drive_file_rounded,
                                    size: 24,
                                    color: Color(0xFF0F172A),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(m.fileName!,
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            decoration: TextDecoration.underline,
                                            color: Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF0F172A))),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (m.text.isNotEmpty)
                          Builder(builder: (_) {
                            final hasMediaTop = hasValidImage || m.isImage || hasValidAudio || m.isVideo || m.fileName != null;
                            final isGroupChat = widget.peer.nodeId.startsWith('GRP_');
                            final isGroupIncoming = isGroupChat && !m.isMe && m.text.contains('\n');
                            final rawHeader = isGroupChat
                                ? (m.isMe ? (tr('أنت', 'You')) : (isGroupIncoming ? m.text.split('\n').first : ''))
                                : '';
                            final rawBody = isGroupIncoming ? m.text.substring(rawHeader.length + 1) : m.text;
                            final bodyText = rawBody
                                .replaceFirst(RegExp(r'^\[VIEW_ONCE\]\s*'), '')
                                .replaceFirst(RegExp(r'^\[VIEWED_ONCE\]\s*'), '');
                            final senderHeader = hasMediaTop ? '' : rawHeader;
                            if (hasMediaTop && bodyText.trim().isEmpty) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: EdgeInsets.only(
                                  top: (hasValidImage || hasValidAudio) ? 6 : 0,
                                  left: 4,
                                  right: 4),
                              child: Builder(builder: (_) {
                              final urlMatch = RegExp(r'(https?:\/\/[^\s]+)').firstMatch(bodyText);
                              final hasUrl = urlMatch != null;
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (hasUrl)
                                    _RichLinkPreviewCard(
                                      url: urlMatch!.group(0)!,
                                      isMe: m.isMe,
                                      isArabic: ar,
                                    ),
                                  if (senderHeader.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsetsDirectional.only(bottom: 4, start: 6, end: 6),
                                      child: Text(
                                        senderHeader,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: m.isMe
                                              ? (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF047857))
                                              : (Theme.of(context).brightness == Brightness.dark
                                                  ? const [
                                                      Color(0xFF34D399),
                                                      Color(0xFFFBBF24),
                                                      Color(0xFF60A5FA),
                                                      Color(0xFFFB7185),
                                                      Color(0xFFC084FC),
                                                      Color(0xFF2DD4BF),
                                                      Color(0xFF38BDF8),
                                                      Color(0xFFA3E635),
                                                    ][senderHeader.hashCode.abs() % 8]
                                                  : const [
                                                      Color(0xFF008069),
                                                      Color(0xFFB45309),
                                                      Color(0xFF1D4ED8),
                                                      Color(0xFFBE123C),
                                                      Color(0xFF7E22CE),
                                                      Color(0xFF0F766E),
                                                      Color(0xFF0369A1),
                                                      Color(0xFF4D7C0F),
                                                    ][senderHeader.hashCode.abs() % 8]),
                                        ),
                                      ),
                                    ),
                                  Builder(builder: (_) {
                                    final locMatch = RegExp(r'\[LOC:([^|\]]+)\|([^\]]+)\]').firstMatch(bodyText);
                                    var cleanBody = locMatch != null ? bodyText.replaceAll(locMatch.group(0)!, '').trim() : bodyText;
                                    String? quoteHeader;
                                    String? quoteTargetId;
                                    int? quoteTargetTs;
                                    String? quoteLocalFile;
                                    bool quoteIsVid = false;
                                    if (cleanBody.startsWith('↩️ ') && cleanBody.contains('\n')) {
                                      final nl = cleanBody.indexOf('\n');
                                      var qLine = cleanBody.substring(3, nl).trim();
                                      cleanBody = cleanBody.substring(nl + 1).trim();
                                      final qIdM = RegExp(r'\[QID:([^\]]+)\]').firstMatch(qLine);
                                      if (qIdM != null) {
                                        quoteTargetId = qIdM.group(1);
                                        qLine = qLine.replaceAll(qIdM.group(0)!, '').trim();
                                      }
                                      final qTsM = RegExp(r'\[QTS:(\d+)\]').firstMatch(qLine);
                                      if (qTsM != null) {
                                        quoteTargetTs = int.tryParse(qTsM.group(1)!);
                                        qLine = qLine.replaceAll(qTsM.group(0)!, '').trim();
                                      }
                                      qLine = qLine.replaceAll(RegExp(r'\[Q(IMG|VID|B64):[^\]]*\]'), '').trim();
                                      quoteHeader = qLine;

                                      final chatHistory = widget.messages.where((e) => e.peerNodeId == widget.peer.nodeId && e.id != m.id).toList();
                                      ChatMessage? origMsg;
                                      if (quoteTargetId != null) {
                                        for (final x in chatHistory.reversed) {
                                          if (x.id == quoteTargetId) { origMsg = x; break; }
                                        }
                                      }
                                      if (origMsg == null && quoteTargetTs != null) {
                                        for (final x in chatHistory.reversed) {
                                          if ((x.timestampMs - quoteTargetTs).abs() <= 4000) { origMsg = x; break; }
                                        }
                                      }
                                      if (origMsg == null) {
                                        final colonIdx = qLine.indexOf(':');
                                        final qSub = colonIdx != -1 ? qLine.substring(colonIdx + 1).trim() : qLine;
                                        for (final x in chatHistory.reversed) {
                                          if (x.timestampMs <= m.timestampMs) {
                                            if (qSub.contains('📷') && x.isImage) { origMsg = x; break; }
                                            if (qSub.contains('🎬') && x.isVideo) { origMsg = x; break; }
                                            if (qSub.isNotEmpty && !qSub.contains('📷') && !qSub.contains('🎬') && !qSub.contains('🎤') && x.text.contains(qSub)) { origMsg = x; break; }
                                          }
                                        }
                                      }
                                      if (origMsg != null && !(origMsg.text.startsWith('[VIEW_ONCE]') || origMsg.text.startsWith('[VIEWED_ONCE]'))) {
                                        if (origMsg.filePath != null && origMsg.filePath!.isNotEmpty && File(origMsg.filePath!).existsSync()) {
                                          quoteLocalFile = origMsg.filePath;
                                        }
                                        quoteIsVid = origMsg.isVideo;
                                      } else if (qLine.contains('🎬')) {
                                        quoteIsVid = true;
                                      }
                                    }
                                    return Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (quoteHeader != null)
                                          GestureDetector(
                                            onTap: () {
                                              if (!_scrollCtrl.hasClients) return;
                                              final revMsgs = widget.messages.where((e) => e.peerNodeId == widget.peer.nodeId).toList().reversed.toList();
                                              int targetIdx = -1;
                                              if (quoteTargetId != null) {
                                                targetIdx = revMsgs.indexWhere((x) => x.id == quoteTargetId);
                                              }
                                              if (targetIdx == -1 && quoteTargetTs != null) {
                                                targetIdx = revMsgs.indexWhere((x) => x.id != m.id && (x.timestampMs - quoteTargetTs!).abs() <= 4000);
                                              }
                                              if (targetIdx == -1) {
                                                final colonIdx = quoteHeader!.indexOf(':');
                                                final qSub = colonIdx != -1 ? quoteHeader.substring(colonIdx + 1).trim() : quoteHeader;
                                                if (qSub.isNotEmpty) {
                                                  targetIdx = revMsgs.indexWhere((x) => x.id != m.id && (x.text.contains(qSub) || (qSub.contains('📷') && x.isImage) || (qSub.contains('🎬') && x.isVideo) || (qSub.contains('🎤') && x.isAudio)));
                                                }
                                              }
                                              if (targetIdx != -1 && revMsgs.length > 1) {
                                                final ratio = (targetIdx / (revMsgs.length - 1)).clamp(0.0, 1.0);
                                                final maxExt = _scrollCtrl.position.maxScrollExtent;
                                                _scrollCtrl.animateTo(maxExt * ratio, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
                                              }
                                            },
                                            child: Container(
                                              margin: const EdgeInsets.only(bottom: 6),
                                              padding: const EdgeInsets.all(6),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.28 : 0.06),
                                                borderRadius: BorderRadius.circular(10),
                                                border: const Border(right: BorderSide(color: Color(0xFF059669), width: 3.5)),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      quoteHeader,
                                                      maxLines: 2,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 12.5,
                                                        fontWeight: FontWeight.w600,
                                                        color: Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF334155),
                                                      ),
                                                    ),
                                                  ),
                                                  if (quoteLocalFile != null && !quoteIsVid) ...[
                                                    const SizedBox(width: 8),
                                                    ClipRRect(
                                                      borderRadius: BorderRadius.circular(7),
                                                      child: Image.file(File(quoteLocalFile), width: 46, height: 46, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox(width: 46, height: 46)),
                                                    ),
                                                  ] else if (quoteIsVid) ...[
                                                    const SizedBox(width: 8),
                                                    Container(
                                                      width: 46, height: 46,
                                                      decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(7)),
                                                      child: const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 24),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ),
                                        if (cleanBody.isNotEmpty)
                                          GestureDetector(
                                            onTap: hasUrl
                                                ? () {
                                                    try {
                                                      AndroidIntent(action: 'android.intent.action.VIEW', data: urlMatch.group(0)!).launch();
                                                    } catch (_) {}
                                                  }
                                                : null,
                                            child: Text(
                                              cleanBody,
                                              style: TextStyle(
                                                fontSize: 15.5,
                                                decoration: hasUrl ? TextDecoration.underline : TextDecoration.none,
                                                decorationColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8),
                                                color: hasUrl
                                                    ? (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8))
                                                    : (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF0F172A)),
                                              ),
                                            ),
                                          ),
                                        if (locMatch != null) ...[
                                          if (cleanBody.isNotEmpty) const SizedBox(height: 6),
                                          GestureDetector(
                                            onTap: () {
                                              final coords = locMatch.group(1) ?? '0,0';
                                              final lbl = Uri.encodeComponent(locMatch.group(2) ?? 'Location');
                                              final geoUri = coords != '0,0' ? 'geo:$coords?q=$coords($lbl)' : 'geo:0,0?q=$lbl';
                                              try {
                                                AndroidIntent(action: 'android.intent.action.VIEW', data: geoUri).launch();
                                              } catch (_) {}
                                            },
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFDC2626).withValues(alpha: 0.12),
                                                borderRadius: BorderRadius.circular(12),
                                                border: Border.all(color: const Color(0xFFDC2626).withValues(alpha: 0.45)),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(Icons.location_pin, color: Color(0xFFDC2626), size: 18),
                                                  const SizedBox(width: 5),
                                                  Flexible(
                                                    child: Text(
                                                      locMatch.group(2) ?? '',
                                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Color(0xFFDC2626)),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  const Icon(Icons.open_in_new_rounded, size: 14, color: Color(0xFFDC2626)),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    );
                                  }),
                                  if (false) GestureDetector(
                                    onTap: null,
                                    child: Text(
                                      bodyText,
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        decoration: hasUrl ? TextDecoration.underline : TextDecoration.none,
                                        decorationColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8),
                                        color: hasUrl
                                            ? (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8))
                                            : (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF0F172A)),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            }),
                            );
                          }),
                        if (!hasValidAudio) ...[
                        const SizedBox(height: 3),
                        Padding(
                          padding: (hasValidImage || m.isVideo)
                              ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2)
                              : EdgeInsets.zero,
                          child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_fmtTime(m.timestampMs),
                                style: TextStyle(
                                    fontSize: 10.5, color: Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF64748B))),
                            if (m.isMe) ...[
                              const SizedBox(width: 4),
                              Icon(
                                m.delivered
                                    ? Icons.done_all_rounded
                                    : (m.sentToNet ? Icons.done_rounded : Icons.access_time_rounded),
                                size: 16,
                                color: m.delivered
                                    ? (Theme.of(context).brightness == Brightness.dark
                                        ? const Color(0xFF38BDF8)
                                        : const Color(0xFF0F172A))
                                    : (Theme.of(context).brightness == Brightness.dark
                                        ? Colors.white70
                                        : const Color(0xFF64748B)),
                              ),
                            ],
                          ],
                          ),
                        ),
                        ],
                        if (m.reaction != null && m.reaction!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: GestureDetector(
                              onTap: () => widget.onReactToMessage(m, null),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0F172A) : Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                      color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF334155) : const Color(0xFFD6D0C4)),
                                ),
                                child: Text(m.reaction!,
                                    style: const TextStyle(fontSize: 15)),
                              ),
                            ),
                          ),
                      ],
                      ),
                    ),
                  ),
                  ),
                  ),
                );
              },
            ),
          ),
          ValueListenableBuilder<int>(
            valueListenable: widget.typingListenable ?? ValueNotifier<int>(0),
            builder: (_, __, ___) {
              final activeTyper = widget.typingLookup?.call() ?? widget.typingUserName;
              if (activeTyper == null || activeTyper.isEmpty) return const SizedBox.shrink();
              return Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 14, bottom: 6),
                  child: _TypingDotsBubble(
                    label: widget.peer.nodeId.startsWith('GRP_') ? activeTyper : '',
                  ),
                ),
              );
            },
          ),
          if (widget.peer.nodeId.startsWith('GRP_') && !widget.isGroupAdmin && widget.isGroupLocked)
            SafeArea(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                  border: Border(top: BorderSide(color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF334155) : const Color(0xFFCBD5E1))),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.lock_rounded, size: 18, color: Color(0xFFD97706)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        tr('الدردشة مقفولة من قِبل المشرف حالياً', 'Chat is currently locked by the group admin'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
          SafeArea(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF161616) : const Color(0xFFF7F8FA),
                border: Border(top: BorderSide(color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF262626) : const Color(0xFFE5E7EB), width: 1)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_replyingToMsg != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1F2C34) : const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(14),
                        border: const BorderDirectional(start: BorderSide(color: Color(0xFF059669), width: 4)),
                      ),
                      child: Row(
                        children: [
                          if ((_replyingToMsg!.isImage || _replyingToMsg!.isVideo) &&
                              _replyingToMsg!.filePath != null &&
                              File(_replyingToMsg!.filePath!).existsSync())
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 10),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: _replyingToMsg!.isVideo
                                      ? _VideoThumbPreview(filePath: _replyingToMsg!.filePath!)
                                      : Image.file(File(_replyingToMsg!.filePath!), fit: BoxFit.cover, cacheWidth: 120),
                                ),
                              ),
                            ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _replyingToMsg!.isMe ? tr('أنت', 'You') : widget.peer.name,
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF059669)),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _replyingToMsg!.isImage
                                      ? tr('📷 صورة', '📷 Photo')
                                      : (_replyingToMsg!.isVideo ? tr('🎬 فيديو', '🎬 Video') : (_replyingToMsg!.isAudio ? tr('🎤 رسالة صوتية', '🎤 Voice') : _replyingToMsg!.text)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            icon: const Icon(Icons.close_rounded, size: 20),
                            onPressed: () => setState(() => _replyingToMsg = null),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                  // 3. Text input or Recording banner
                  Expanded(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Offstage(
                          offstage: !_isRecording,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.fiber_manual_record_rounded,
                                    color: Colors.red, size: 16),
                                const SizedBox(width: 6),
                                Text(
                                  '${tr('جارٍ التسجيل', 'Recording')} ${_recSeconds}s',
                                  style: const TextStyle(
                                      color: Colors.red, fontWeight: FontWeight.bold),
                                ),
                                const Spacer(),
                                GestureDetector(
                                  onTap: _cancelVoiceRecord,
                                  child: Text(tr('إلغاء', 'Cancel'),
                                      style: const TextStyle(color: Colors.black54)),
                                ),
                              ],
                            ),
                          )
                        ),
                        Opacity(
                          opacity: _isRecording ? 0.0 : 1.0,
                          child: TextField(
                            controller: _msgCtrl,
                            minLines: 1,
                            maxLines: 5,
                            keyboardType: TextInputType.multiline,
                            onChanged: (txt) {
                              setState(() {});
                              if (txt.trim().isNotEmpty && widget.onTyping != null) {
                                final nowMs = DateTime.now().millisecondsSinceEpoch;
                                if (nowMs - _lastTypingSentMs > 2500) {
                                  _lastTypingSentMs = nowMs;
                                  widget.onTyping!();
                                }
                              }
                            },
                            onTap: () {
                              if (_showStickerTray) setState(() => _showStickerTray = false);
                              _jumpToLatest();
                            },
                            style: const TextStyle(color: Color(0xFF0F172A)),
                            decoration: InputDecoration(
                              hintText: tr('اكتب رسالة...', 'Type a message...'),
                              hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
                              prefixIcon: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(width: 4),
                                  IconButton(
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
                                    icon: const Icon(Icons.add_circle_outline_rounded, color: Color(0xFF334155), size: 22),
                                    onPressed: () {

                      showModalBottomSheet(
                        context: context,
                        backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF161616) : Colors.white,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
                        ),
                        builder: (ctx) => SafeArea(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ListTile(
                                  leading: const CircleAvatar(
                                    backgroundColor: Color(0xFFDBEAFE),
                                    child: Icon(Icons.photo_library_rounded, color: Color(0xFF0F172A)),
                                  ),
                                  title: Text(tr('اختيار صورة من المعرض', 'Choose Photo from Gallery'),
                                      style: const TextStyle(fontWeight: FontWeight.bold)),
                                  onTap: () async {
                                    Navigator.pop(ctx);
                                    final res = await FilePicker.platform.pickFiles(type: FileType.image);
                                    if (res != null && res.files.single.path != null && mounted) {
                                      final others = widget.allPeers
                                          .where((p) => p.nodeId != widget.peer.nodeId)
                                          .map((p) => ProCameraRecipient(id: p.nodeId, name: p.name))
                                          .toList();
                                      final rev = await Navigator.of(context).push<ProCameraResult>(
                                        MaterialPageRoute(
                                          builder: (_) => CapturedMediaReviewScreen(
                                            filePath: res.files.single.path!,
                                            isVideo: false,
                                            initialCaption: _msgCtrl.text.trim(),
                                            recipientName: widget.peer.name,
                                            availableRecipients: others,
                                          ),
                                        ),
                                      );
                                      if (rev != null) {
                                        final baseCap = rev.locationTag.isNotEmpty
                                            ? (rev.caption.isEmpty ? rev.locationTag : '${rev.caption}\n${rev.locationTag}')
                                            : rev.caption;
                                        final finalCap = rev.viewOnce
                                            ? (baseCap.isEmpty ? '[VIEW_ONCE]' : '[VIEW_ONCE] $baseCap')
                                            : baseCap;
                                        await widget.onSend(finalCap,
                                            fileName: rev.fileName, filePath: rev.filePath);
                                        for (final extraId in rev.extraRecipientIds) {
                                          if (widget.onSendToPeerId != null) {
                                            await widget.onSendToPeerId!(extraId, finalCap,
                                                fileName: rev.fileName, filePath: rev.filePath);
                                          }
                                        }
                                        _msgCtrl.clear();
                                        setState(() {});
                                        _jumpToLatest();
                                      }
                                    }
                                  },
                                ),
                                ListTile(
                                  leading: const CircleAvatar(
                                    backgroundColor: Color(0xFFDBEAFE),
                                    child: Icon(Icons.video_library_rounded, color: Color(0xFF0F172A)),
                                  ),
                                  title: Text(tr('اختيار فيديو من المعرض', 'Choose Video from Gallery'),
                                      style: const TextStyle(fontWeight: FontWeight.bold)),
                                  onTap: () async {
                                    Navigator.pop(ctx);
                                    final res = await FilePicker.platform.pickFiles(type: FileType.video);
                                    if (res != null && res.files.single.path != null && mounted) {
                                      final others = widget.allPeers
                                          .where((p) => p.nodeId != widget.peer.nodeId)
                                          .map((p) => ProCameraRecipient(id: p.nodeId, name: p.name))
                                          .toList();
                                      final rev = await Navigator.of(context).push<ProCameraResult>(
                                        MaterialPageRoute(
                                          builder: (_) => CapturedMediaReviewScreen(
                                            filePath: res.files.single.path!,
                                            isVideo: true,
                                            initialCaption: _msgCtrl.text.trim(),
                                            recipientName: widget.peer.name,
                                            availableRecipients: others,
                                          ),
                                        ),
                                      );
                                      if (rev != null) {
                                        final baseCap = rev.locationTag.isNotEmpty
                                            ? (rev.caption.isEmpty ? rev.locationTag : '${rev.caption}\n${rev.locationTag}')
                                            : rev.caption;
                                        final finalCap = rev.viewOnce
                                            ? (baseCap.isEmpty ? '[VIEW_ONCE]' : '[VIEW_ONCE] $baseCap')
                                            : baseCap;
                                        await widget.onSend(finalCap,
                                            fileName: rev.fileName, filePath: rev.filePath);
                                        for (final extraId in rev.extraRecipientIds) {
                                          if (widget.onSendToPeerId != null) {
                                            await widget.onSendToPeerId!(extraId, finalCap,
                                                fileName: rev.fileName, filePath: rev.filePath);
                                          }
                                        }
                                        _msgCtrl.clear();
                                        setState(() {});
                                        _jumpToLatest();
                                      }
                                    }
                                  },
                                ),
                                ListTile(
                                  leading: const CircleAvatar(
                                    backgroundColor: Color(0xFFDBEAFE),
                                    child: Icon(Icons.insert_drive_file_rounded, color: Color(0xFF0F172A)),
                                  ),
                                  title: Text(tr('ملف أو مستند', 'Document or File'),
                                      style: const TextStyle(fontWeight: FontWeight.bold)),
                                  onTap: () async {
                                    Navigator.pop(ctx);
                                    final res = await FilePicker.platform.pickFiles(type: FileType.any);
                                    if (res != null && res.files.single.path != null) {
                                      await widget.onSend(_msgCtrl.text.trim(),
                                          fileName: res.files.single.name,
                                          filePath: res.files.single.path);
                                      _msgCtrl.clear();
                                      setState(() {});
                                      _jumpToLatest();
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  
                                  ),
                                  IconButton(
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
                                    icon: const Icon(Icons.photo_camera_outlined, color: Color(0xFF334155), size: 22),
                                    onPressed: _openCameraOptions,
                                  ),
                                ],
                              ),
                              suffixIcon: IconButton(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 38, minHeight: 36),
                                icon: Icon(
                                  _showStickerTray ? Icons.keyboard_rounded : Icons.sticky_note_2_outlined,
                                  color: _showStickerTray ? const Color(0xFF059669) : const Color(0xFF334155),
                                  size: 22,
                                ),
                                onPressed: () {
                                  FocusScope.of(context).unfocus();
                                  if (!_stickersLoaded) unawaited(_loadChatCustomStickers());
                                  setState(() {
                                    _showStickerTray = !_showStickerTray;
                                    if (_showStickerTray) _stickerTabIdx = 0;
                                  });
                                },
                              ),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(24),
                                  borderSide: BorderSide.none),
                              filled: true,
                              fillColor: Colors.white,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  // 4. Merged Mic / Send button (WhatsApp style: Hold Mic to record, Release to send, Slide to cancel)
                  if (_msgCtrl.text.trim().isEmpty)
                    GestureDetector(
                      onTap: () async {
                        if (_isRecording) {
                          await _toggleVoiceRecord();
                          return;
                        }
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            duration: const Duration(seconds: 2),
                            content: Text(tr('اضغط مطولاً للتسجيل وارفع إصبعك للإرسال', 'Hold to record, release to send')),
                          ),
                        );
                      },
                      onLongPressStart: (_) async {
                        if (!_isRecording) await _toggleVoiceRecord();
                      },
                      onLongPressMoveUpdate: (details) async {
                        if (_isRecording && details.offsetFromOrigin.distance > 75) {
                          await _cancelVoiceRecord();
                        }
                      },
                      onLongPressEnd: (_) async {
                        if (_isRecording) await _toggleVoiceRecord();
                      },
                      onLongPressCancel: () async {
                        if (_isRecording) await _cancelVoiceRecord();
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        width: _isRecording ? 52 : 42,
                        height: _isRecording ? 52 : 42,
                        decoration: BoxDecoration(
                          color: _isRecording ? Colors.red : const Color(0xFF047857),
                          shape: BoxShape.circle,
                          boxShadow: _isRecording
                              ? [BoxShadow(color: Colors.red.withValues(alpha: 0.4), blurRadius: 10, spreadRadius: 2)]
                              : null,
                        ),
                        child: Icon(
                          Icons.mic_rounded,
                          color: Colors.white,
                          size: _isRecording ? 26 : 22,
                        ),
                      ),
                    )
                  else
                    CircleAvatar(
                      radius: 21,
                      backgroundColor: const Color(0xFF047857),
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                        onPressed: () async {
                          final t = _msgCtrl.text.trim();
                          if (t.isEmpty) return;
                          final rep = _replyingToMsg;
                          _msgCtrl.clear();
                          setState(() => _replyingToMsg = null);
                          String payloadText = t;
                          if (rep != null) {
                            final who = rep.isMe ? tr('أنت', 'You') : widget.peer.name;
                            final preview = rep.text.startsWith('[VIEW_ONCE]') || rep.text.startsWith('[VIEWED_ONCE]')
                                ? tr('وسائط للعرض مرة واحدة', 'View once media')
                                : (rep.isImage
                                    ? tr('📷 صورة', '📷 Photo')
                                    : (rep.isVideo
                                        ? tr('🎬 فيديو', '🎬 Video')
                                        : (rep.isAudio ? tr('🎤 رسالة صوتية', '🎤 Voice message') : rep.text)));
                            final qMedia = '[QID:${rep.id}][QTS:${rep.timestampMs}]';
                            payloadText = '↩️ $who: $preview$qMedia\n$t';
                          }
                          await widget.onSend(payloadText);
                          setState(() {});
                          _jumpToLatest();
                        },
                      ),
                    ),
                    ],
                  ),
                  if (_showStickerTray) ...[
                    const SizedBox(height: 8),
                    Container(
                      height: (MediaQuery.of(context).size.height * 0.42).clamp(350.0, 440.0),
                      decoration: BoxDecoration(
                        color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
                      ),
                      child: Column(
                        children: [
                          Container(
                            height: 36,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              border: Border(bottom: BorderSide(color: Colors.grey.withValues(alpha: 0.18))),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      setState(() => _stickerTabIdx = 0);
                                      if (_stickerPageCtrl.hasClients) {
                                        _stickerPageCtrl.animateToPage(0, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
                                      }
                                    },
                                    child: Container(
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        border: Border(bottom: BorderSide(color: _stickerTabIdx == 0 ? const Color(0xFF059669) : Colors.transparent, width: 2.5)),
                                      ),
                                      child: Text(
                                        tr('ملصقاتي', 'My Stickers'),
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: _stickerTabIdx == 0 ? const Color(0xFF059669) : Colors.grey,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      setState(() => _stickerTabIdx = 1);
                                      if (_stickerPageCtrl.hasClients) {
                                        _stickerPageCtrl.animateToPage(1, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
                                      }
                                    },
                                    child: Container(
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        border: Border(bottom: BorderSide(color: _stickerTabIdx == 1 ? const Color(0xFF059669) : Colors.transparent, width: 2.5)),
                                      ),
                                      child: Text(
                                        tr('الملصقات', 'Stickers'),
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: _stickerTabIdx == 1 ? const Color(0xFF059669) : Colors.grey,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: PageView(
                              controller: _stickerPageCtrl,
                              onPageChanged: (idx) => setState(() => _stickerTabIdx = idx),
                              children: [
                                // Page 0: ملصقاتي (All imported/created stickers)
                                _chatCustomStickers.isEmpty
                                    ? Center(
                                        child: Text(
                                          tr('لا توجد ملصقات مضافة بعد — اضغط إضافة ملصق بالأسفل', 'No custom stickers yet — tap Add Sticker below'),
                                          style: const TextStyle(color: Colors.grey, fontSize: 12.5),
                                        ),
                                      )
                                    : GridView.builder(
                                        padding: const EdgeInsets.all(8),
                                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: 5,
                                          mainAxisSpacing: 6,
                                          crossAxisSpacing: 6,
                                        ),
                                        itemCount: _chatCustomStickers.length,
                                        itemBuilder: (_, idx) {
                                          final fPath = _chatCustomStickers[idx];
                                          return GestureDetector(
                                            onTap: () => _sendStickerAssetOrFile(fPath, isAsset: false),
                                            onLongPress: () async {
                                              final del = await showDialog<bool>(
                                                context: context,
                                                builder: (dCtx) => AlertDialog(
                                                  backgroundColor: const Color(0xFF111827),
                                                  title: Text(tr('حذف الملصق؟', 'Delete sticker?'), style: const TextStyle(color: Colors.white, fontSize: 16)),
                                                  actions: [
                                                    TextButton(onPressed: () => Navigator.pop(dCtx, false), child: Text(tr('إلغاء', 'Cancel'))),
                                                    FilledButton(style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)), onPressed: () => Navigator.pop(dCtx, true), child: Text(tr('حذف', 'Delete'))),
                                                  ],
                                                ),
                                              );
                                              if (del == true) {
                                                final prefs = await SharedPreferences.getInstance();
                                                _chatCustomStickers.removeAt(idx);
                                                await prefs.setStringList('direct_custom_stickers_v1', _chatCustomStickers);
                                                try { await File(fPath).delete(); } catch (_) {}
                                                if (mounted) setState(() {});
                                              }
                                            },
                                            child: Container(
                                              padding: const EdgeInsets.all(4),
                                              decoration: BoxDecoration(
                                                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : Colors.white,
                                                borderRadius: BorderRadius.circular(12),
                                              ),
                                              child: Image.file(File(fPath), fit: BoxFit.contain),
                                            ),
                                          );
                                        },
                                      ),
                                // Page 1: الملصقات (Built-in app stickers)
                                Builder(builder: (_) {
                                  final builtInAssets = <String>[
                                    ...List.generate(12, (i) => 'assets/stickers/coffee/c${i + 1}.png'),
                                    ...List.generate(12, (i) => 'assets/stickers/characters/ch${i + 1}.png'),
                                    ...List.generate(12, (i) => 'assets/stickers/celebration/ce${i + 1}.png'),
                                  ];
                                  return GridView.builder(
                                    padding: const EdgeInsets.all(8),
                                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 5,
                                      mainAxisSpacing: 6,
                                      crossAxisSpacing: 6,
                                    ),
                                    itemCount: builtInAssets.length,
                                    itemBuilder: (_, idx) {
                                      final assetPath = builtInAssets[idx];
                                      return GestureDetector(
                                        onTap: () => _sendStickerAssetOrFile(assetPath, isAsset: true),
                                        child: Container(
                                          padding: const EdgeInsets.all(5),
                                          decoration: BoxDecoration(
                                            color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : Colors.white,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Image.asset(assetPath, fit: BoxFit.contain),
                                        ),
                                      );
                                    },
                                  );
                                }),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              border: Border(top: BorderSide(color: Colors.grey.withValues(alpha: 0.2))),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    backgroundColor: const Color(0xFF059669).withValues(alpha: 0.14),
                                    foregroundColor: const Color(0xFF059669),
                                    minimumSize: const Size(0, 30),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  onPressed: _handleCreateMemeStickerInChat,
                                  icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                                  label: Text(tr('إنشاء ملصق', 'Create Sticker'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
                                ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    backgroundColor: const Color(0xFF1D4ED8).withValues(alpha: 0.14),
                                    foregroundColor: const Color(0xFF1D4ED8),
                                    minimumSize: const Size(0, 30),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  onPressed: () {
                                    showModalBottomSheet<void>(
                                      context: context,
                                      backgroundColor: const Color(0xFF111827),
                                      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
                                      builder: (sCtx) => SafeArea(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ListTile(
                                              leading: const CircleAvatar(backgroundColor: Color(0xFF065F46), child: Icon(Icons.chat_rounded, color: Color(0xFF34D399))),
                                              title: Text(tr('من واتساب', 'From WhatsApp'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                              onTap: () {
                                                Navigator.pop(sCtx);
                                                _handleAddStickerFromSource(true);
                                              },
                                            ),
                                            ListTile(
                                              leading: const CircleAvatar(backgroundColor: Color(0xFF1E3A8A), child: Icon(Icons.folder_open_rounded, color: Color(0xFF93C5FD))),
                                              title: Text(tr('من الملفات أو الاستوديو', 'From Files or Gallery'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                              onTap: () {
                                                Navigator.pop(sCtx);
                                                _handleAddStickerFromSource(false);
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.add_rounded, size: 16),
                                  label: Text(tr('إضافة ملصق', 'Add Sticker'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DirectChatWallpaperPainter extends CustomPainter {
  final bool isDark;
  _DirectChatWallpaperPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = (isDark ? Colors.white : const Color(0xFF786B56)).withOpacity(isDark ? 0.075 : 0.13)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    const step = 46.0;
    int row = 0;
    for (double y = 14; y < size.height + step; y += step) {
      final rowOffset = (row % 2 == 1) ? step * 0.5 : 0.0;
      int col = 0;
      for (double x = 12 - rowOffset; x < size.width + step; x += step) {
        final idx = ((row * 7) + (col * 5)) % 16;
        final angle = (((row + col) % 5) - 2) * 0.14;
        canvas.save();
        canvas.translate(x + 13, y + 13);
        canvas.rotate(angle);
        canvas.translate(-13, -13);

        switch (idx) {
          case 0:
            canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(2, 4, 22, 15), const Radius.circular(5)), p);
            canvas.drawLine(const Offset(6, 9), const Offset(19, 9), p);
            canvas.drawLine(const Offset(6, 14), const Offset(14, 14), p);
            break;
          case 1:
            canvas.drawCircle(const Offset(13, 13), 4.5, p);
            canvas.drawArc(Rect.fromCircle(center: const Offset(13, 13), radius: 9), -0.8, 1.6, false, p);
            canvas.drawArc(Rect.fromCircle(center: const Offset(13, 13), radius: 9), 2.34, 1.6, false, p);
            break;
          case 2:
            canvas.drawPath(
              Path()
                ..moveTo(6, 6)
                ..quadraticBezierTo(8, 20, 20, 20),
              p,
            );
            canvas.drawCircle(const Offset(6, 6), 3.0, p);
            canvas.drawCircle(const Offset(20, 20), 3.0, p);
            break;
          case 3:
            canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(5, 11, 16, 12), const Radius.circular(3.5)), p);
            canvas.drawPath(Path()..moveTo(9, 11)..lineTo(9, 7)..arcToPoint(const Offset(17, 7), radius: const Radius.circular(4))..lineTo(17, 11), p);
            canvas.drawCircle(const Offset(13, 17), 1.5, p);
            break;
          case 4:
            canvas.drawPath(
              Path()
                ..moveTo(3, 13)
                ..lineTo(22, 5)
                ..lineTo(16, 22)
                ..lineTo(12, 15)
                ..close(),
              p,
            );
            canvas.drawLine(const Offset(12, 15), const Offset(22, 5), p);
            break;
          case 5:
            canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(3, 8, 20, 14), const Radius.circular(4)), p);
            canvas.drawPath(Path()..moveTo(8, 8)..lineTo(10, 5)..lineTo(16, 5)..lineTo(18, 8), p);
            canvas.drawCircle(const Offset(13, 15), 3.5, p);
            break;
          case 6:
            canvas.drawPath(
              Path()
                ..moveTo(13, 21)
                ..cubicTo(3, 14, 4, 6, 9.5, 6)
                ..cubicTo(11.5, 6, 13, 7.8, 13, 9.2)
                ..cubicTo(13, 7.8, 14.5, 6, 16.5, 6)
                ..cubicTo(22, 6, 23, 14, 13, 21),
              p,
            );
            break;
          case 7:
            canvas.drawPath(
              Path()
                ..moveTo(13, 3)
                ..lineTo(15.6, 9.5)
                ..lineTo(22.5, 10)
                ..lineTo(17.2, 14.5)
                ..lineTo(18.8, 21.5)
                ..lineTo(13, 17.8)
                ..lineTo(7.2, 21.5)
                ..lineTo(8.8, 14.5)
                ..lineTo(3.5, 10)
                ..lineTo(10.4, 9.5)
                ..close(),
              p,
            );
            break;
          case 8:
            canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(10, 3, 6, 11), const Radius.circular(3)), p);
            canvas.drawArc(const Rect.fromLTWH(7, 7, 12, 11), 0.1, 2.94, false, p);
            canvas.drawLine(const Offset(13, 18), const Offset(13, 22), p);
            canvas.drawLine(const Offset(9, 22), const Offset(17, 22), p);
            break;
          case 9:
            canvas.drawCircle(const Offset(8, 19), 3, p);
            canvas.drawCircle(const Offset(18, 17), 3, p);
            canvas.drawPath(Path()..moveTo(11, 19)..lineTo(11, 6)..lineTo(21, 4)..lineTo(21, 17), p);
            break;
          case 10:
            canvas.drawPath(
              Path()
                ..moveTo(7, 19)
                ..lineTo(19, 19)
                ..arcToPoint(const Offset(19, 11), radius: const Radius.circular(4), clockwise: false)
                ..arcToPoint(const Offset(10, 9), radius: const Radius.circular(5), clockwise: false)
                ..arcToPoint(const Offset(7, 19), radius: const Radius.circular(4.5), clockwise: false),
              p,
            );
            break;
          case 11:
            canvas.drawPath(
              Path()
                ..moveTo(16, 4)
                ..arcToPoint(const Offset(16, 22), radius: const Radius.circular(9), clockwise: false)
                ..arcToPoint(const Offset(16, 4), radius: const Radius.circular(6.5), clockwise: true),
              p,
            );
            break;
          case 12:
            canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(3, 6, 20, 14), const Radius.circular(3)), p);
            canvas.drawPath(Path()..moveTo(4, 7)..lineTo(13, 14)..lineTo(22, 7), p);
            break;
          case 13:
            canvas.drawCircle(const Offset(13, 13), 9.5, p);
            canvas.drawCircle(const Offset(10, 10.5), 1.0, p);
            canvas.drawCircle(const Offset(16, 10.5), 1.0, p);
            canvas.drawArc(const Rect.fromLTWH(8.5, 10, 9, 8), 0.3, 2.54, false, p);
            break;
          case 14:
            canvas.drawPath(Path()..moveTo(5, 10)..lineTo(18, 10)..lineTo(16.5, 20)..lineTo(6.5, 20)..close(), p);
            canvas.drawArc(const Rect.fromLTWH(16, 11, 5, 6), -1.5, 3.14, false, p);
            canvas.drawLine(const Offset(9, 5), const Offset(9, 7.5), p);
            canvas.drawLine(const Offset(13, 5), const Offset(13, 7.5), p);
            break;
          default:
            canvas.drawPath(
              Path()
                ..moveTo(14, 3)
                ..lineTo(6, 14)
                ..lineTo(13, 14)
                ..lineTo(11, 23)
                ..lineTo(20, 12)
                ..lineTo(13, 12)
                ..close(),
              p,
            );
            break;
        }
        canvas.restore();
        col++;
      }
      row++;
    }
  }

  @override
  bool shouldRepaint(covariant _DirectChatWallpaperPainter oldDelegate) => oldDelegate.isDark != isDark;
}

class ChatProfileScreen extends StatefulWidget {
  final PeerContact peer;
  final bool isArabic;
  final List<ChatMessage> messages;
  final List<PeerContact> allPeers;
  final VoidCallback onVoiceCall;
  final VoidCallback onVideoCall;
  final int disappearHours;
  final Future<void> Function(int hours) onSetDisappearHours;
  final VoidCallback? onInviteGroupMembers;
  final Future<void> Function()? onChangeGroupAvatar;
  final bool isGroupAdmin;
  final bool isGroupManualLocked;
  final String groupQuietHours;
  final List<String> pendingGroupMemberIds;
  final Future<void> Function(String memberId)? onKickGroupMember;
  final Future<void> Function(bool locked, String quietHours)? onUpdateGroupSettings;

  const ChatProfileScreen({
    super.key,
    required this.peer,
    required this.isArabic,
    required this.messages,
    required this.allPeers,
    required this.onVoiceCall,
    required this.onVideoCall,
    required this.disappearHours,
    required this.onSetDisappearHours,
    this.onInviteGroupMembers,
    this.onChangeGroupAvatar,
    this.isGroupAdmin = false,
    this.isGroupManualLocked = false,
    this.groupQuietHours = '',
    this.pendingGroupMemberIds = const [],
    this.onKickGroupMember,
    this.onUpdateGroupSettings,
  });

  @override
  State<ChatProfileScreen> createState() => _ChatProfileScreenState();
}

class _ChatProfileScreenState extends State<ChatProfileScreen> {
  late int _hours;
  late bool _locked;
  late String _quietHours;

  @override
  void initState() {
    super.initState();
    _hours = widget.disappearHours;
    _locked = widget.isGroupManualLocked;
    _quietHours = widget.groupQuietHours;
  }

  void _showDisappearOptions() {
    final ar = widget.isArabic;
    final opts = <MapEntry<int, String>>[
      MapEntry(0, tr('إيقاف', 'Off')),
      MapEntry(1, tr('ساعة واحدة', '1 Hour')),
      MapEntry(24, tr('24 ساعة', '24 Hours')),
      MapEntry(168, tr('7 أيام', '7 Days')),
    ];
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(tr('الرسائل ذاتية الاختفاء', 'Disappearing Messages'),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            ),
            for (final o in opts)
              ListTile(
                leading: Icon(
                  _hours == o.key ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  color: const Color(0xFF0F172A),
                ),
                title: Text(o.value, style: const TextStyle(fontWeight: FontWeight.w600)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await widget.onSetDisappearHours(o.key);
                  if (mounted) setState(() => _hours = o.key);
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    final isGroup = widget.peer.nodeId.startsWith('GRP_');
    final memberIds = isGroup ? widget.peer.irohId.split(',').where((e) => e.isNotEmpty).toList() : <String>[];
    final hasAv = widget.peer.avatarPath.isNotEmpty && File(widget.peer.avatarPath).existsSync();
    final peerMsgs = widget.messages.where((m) => m.peerNodeId == widget.peer.nodeId).toList();
    final visualCount = peerMsgs.where((m) => (m.isImage || m.isVideo) && m.filePath != null && File(m.filePath!).existsSync()).length;
    final docsAudioCount = peerMsgs.where((m) => !m.isImage && !m.isVideo && m.fileName != null).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(isGroup ? (tr('معلومات المجموعة', 'Group Info')) : (tr('معلومات جهة الاتصال', 'Contact Info'))),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: widget.onChangeGroupAvatar != null
                        ? () async {
                            await widget.onChangeGroupAvatar!();
                            if (mounted) setState(() {});
                          }
                        : null,
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        CircleAvatar(
                          radius: 46,
                          backgroundColor: const Color(0xFFE2E8F0),
                          backgroundImage: hasAv ? FileImage(File(widget.peer.avatarPath)) : null,
                          child: hasAv
                              ? null
                              : Text(
                                  widget.peer.name.isNotEmpty ? widget.peer.name[0].toUpperCase() : 'G',
                                  style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                ),
                        ),
                        if (widget.onChangeGroupAvatar != null)
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: const BoxDecoration(color: Color(0xFF0F172A), shape: BoxShape.circle),
                            child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 16),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(widget.peer.name, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                    isGroup
                        ? (tr('مجموعة • ${memberIds.length + 1} أعضاء', 'Group • ${memberIds.length + 1} members'))
                        : widget.peer.lastSeenLabel(ar),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: (!isGroup && widget.peer.isOnline) ? const Color(0xFF16A34A) : const Color(0xFF64748B),
                    ),
                  ),
                  if (!isGroup && widget.peer.status.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      widget.peer.status,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13.5, color: Color(0xFF475569)),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: () {
                            Navigator.pop(context);
                            widget.onVoiceCall();
                          },
                          icon: Icon(Icons.call_rounded, color: _adaptiveInk(context)),
                          label: Text(tr('مكالمة صوتية', 'Voice Call'), style: const TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: () {
                            Navigator.pop(context);
                            widget.onVideoCall();
                          },
                          icon: Icon(Icons.videocam_rounded, color: _adaptiveInk(context)),
                          label: Text(tr('مكالمة فيديو', 'Video Call'), style: const TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFDBEAFE), child: Icon(Icons.photo_library_rounded, color: Color(0xFF0F172A))),
                  title: Text(tr('الصور ومقاطع الفيديو', 'Photos & Videos'),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(tr('ألبوم الصور والفيديو ($visualCount)', 'Photos & videos album ($visualCount)')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PeerMediaScreen(peer: widget.peer, isArabic: ar, messages: widget.messages, initialTab: 0),
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFDBEAFE), child: Icon(Icons.folder_open_rounded, color: Color(0xFF0F172A))),
                  title: Text(tr('الصوت والمستندات', 'Audio & Documents'),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(tr('الصوتيات والملفات و PDF ($docsAudioCount)', 'Audio, files & PDFs ($docsAudioCount)')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PeerMediaScreen(peer: widget.peer, isArabic: ar, messages: widget.messages, initialTab: 1),
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFDBEAFE), child: Icon(Icons.timer_outlined, color: Color(0xFF0F172A))),
                  title: Text(tr('رسائل ذاتية الاختفاء', 'Disappearing Messages'),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(_hours == 0
                      ? (tr('إيقاف', 'Off'))
                      : (_hours == 1 ? (tr('ساعة واحدة', '1 Hour')) : (_hours == 24 ? (tr('24 ساعة', '24 Hours')) : (tr('7 أيام', '7 Days'))))),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _showDisappearOptions,
                ),
              ],
            ),
          ),
          if (isGroup) ...[
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  ListTile(
                    title: Text(tr('أعضاء المجموعة (${memberIds.length + 1})', 'Group Members (${memberIds.length + 1})'),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    trailing: widget.onInviteGroupMembers != null
                        ? TextButton.icon(
                            onPressed: () {
                              Navigator.pop(context);
                              widget.onInviteGroupMembers!();
                            },
                            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                            label: Text(tr('إضافة عضو', 'Add')),
                          )
                        : null,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.person_rounded)),
                    title: Text(tr('أنت', 'You')),
                    trailing: widget.onInviteGroupMembers != null
                        ? Chip(label: Text(tr('👑 مشرف', '👑 Admin'), style: const TextStyle(fontSize: 12)))
                        : null,
                  ),
                  for (final mid in memberIds)
                    Builder(builder: (_) {
                      final mPeer = widget.allPeers.where((p) => p.nodeId == mid).firstOrNull;
                      return ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.person_outline_rounded)),
                        title: Text(mPeer?.name ?? mid),
                        trailing: widget.isGroupAdmin && widget.onKickGroupMember != null
                            ? IconButton(
                                icon: const Icon(Icons.person_remove_rounded, color: Colors.redAccent),
                                tooltip: tr('حذف العضو', 'Remove Member'),
                                onPressed: () async {
                                  await widget.onKickGroupMember!(mid);
                                  if (mounted) setState(() {});
                                },
                              )
                            : null,
                      );
                    }),
                  if (widget.isGroupAdmin && widget.pendingGroupMemberIds.isNotEmpty) ...[
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(tr('بانتظار قبول الدعوة (${widget.pendingGroupMemberIds.length})', 'Pending Acceptance (${widget.pendingGroupMemberIds.length})'),
                            style: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    for (final pid in widget.pendingGroupMemberIds)
                      Builder(builder: (_) {
                        final pPeer = widget.allPeers.where((p) => p.nodeId == pid).firstOrNull;
                        return ListTile(
                          dense: true,
                          leading: const Icon(Icons.hourglass_top_rounded, size: 18, color: Color(0xFFD97706)),
                          title: Text(pPeer?.name ?? pid, style: const TextStyle(color: Colors.grey)),
                          trailing: widget.onKickGroupMember != null
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded, size: 18, color: Colors.redAccent),
                                  onPressed: () async {
                                    await widget.onKickGroupMember!(pid);
                                    if (mounted) setState(() {});
                                  },
                                )
                              : null,
                        );
                      }),
                  ],
                  if (widget.isGroupAdmin && widget.onUpdateGroupSettings != null) ...[
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.lock_outline_rounded, color: Color(0xFFD97706)),
                      title: Text(tr('قفل الدردشة (للمشرف فقط)', 'Lock Chat (Admin Only)')),
                      subtitle: Text(tr('منع الأعضاء من إرسال الرسائل', 'Prevent members from sending messages')),
                      value: _locked,
                      onChanged: (v) async {
                        setState(() => _locked = v);
                        await widget.onUpdateGroupSettings!(_locked, _quietHours);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.schedule_rounded, color: Color(0xFF0284C7)),
                      title: Text(tr('جدولة وقت قفل المجموعة تلقائياً', 'Auto-Lock Schedule')),
                      subtitle: Text(_quietHours.isEmpty
                          ? tr('غير مفعّل (مفتوح طوال اليوم)', 'Off (Open 24/7)')
                          : tr('مقفول يومياً من $_quietHours', 'Locked daily $_quietHours')),
                      trailing: _quietHours.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, color: Colors.redAccent),
                              onPressed: () async {
                                setState(() => _quietHours = '');
                                await widget.onUpdateGroupSettings!(_locked, '');
                              },
                            )
                          : const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        final startT = await showTimePicker(
                          context: context,
                          helpText: tr('اختر وقت بدء قفل المجموعة', 'Select Auto-Lock Start Time'),
                          initialTime: const TimeOfDay(hour: 22, minute: 0),
                        );
                        if (startT == null || !context.mounted) return;
                        final endT = await showTimePicker(
                          context: context,
                          helpText: tr('اختر وقت إعادة فتح المجموعة', 'Select Auto-Unlock Time'),
                          initialTime: const TimeOfDay(hour: 7, minute: 0),
                        );
                        if (endT == null) return;
                        final fmt = '${startT.hour.toString().padLeft(2, '0')}:${startT.minute.toString().padLeft(2, '0')}-${endT.hour.toString().padLeft(2, '0')}:${endT.minute.toString().padLeft(2, '0')}';
                        setState(() => _quietHours = fmt);
                        await widget.onUpdateGroupSettings!(_locked, fmt);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class PeerMediaScreen extends StatelessWidget {
  final PeerContact peer;
  final bool isArabic;
  final List<ChatMessage> messages;
  final int initialTab;

  const PeerMediaScreen({
    super.key,
    required this.peer,
    required this.isArabic,
    required this.messages,
    this.initialTab = 0,
  });

  Widget _buildFileList(BuildContext context, List<ChatMessage> items, bool ar, String emptyText) {
    if (items.isEmpty) {
      return Center(child: Text(emptyText));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      itemBuilder: (ctx, i) {
        final f = items[i];
        final dt = DateTime.fromMillisecondsSinceEpoch(f.timestampMs);
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: const Color(0xFFE2E8F0),
              child: Icon(
                f.isAudio ? Icons.mic_rounded : Icons.insert_drive_file_rounded,
                color: const Color(0xFF0F172A),
              ),
            ),
            title: Text(f.fileName ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}'),
            onTap: () {
              if (f.filePath != null && File(f.filePath!).existsSync()) {
                OpenFilex.open(f.filePath!);
              }
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = isArabic;
    final peerMsgs = messages.where((m) => m.peerNodeId == peer.nodeId).toList();
    final visualItems = peerMsgs
        .where((m) => (m.isImage || m.isVideo) && m.filePath != null && File(m.filePath!).existsSync())
        .toList()
        .reversed
        .toList();
    final audioItems = peerMsgs
        .where((m) => !m.isImage && !m.isVideo && m.isAudio && m.fileName != null)
        .toList()
        .reversed
        .toList();
    final docItems = peerMsgs
        .where((m) => !m.isImage && !m.isVideo && !m.isAudio && m.fileName != null)
        .toList()
        .reversed
        .toList();

    if (initialTab == 0) {
      return Scaffold(
        appBar: AppBar(
          title: Text(tr('الصور ومقاطع الفيديو', 'Photos & Videos')),
        ),
        body: visualItems.isEmpty
            ? Center(child: Text(tr('لا توجد صور أو مقاطع فيديو بعد', 'No photos or videos yet')))
            : GridView.builder(
                padding: const EdgeInsets.all(10),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                ),
                itemCount: visualItems.length,
                itemBuilder: (ctx, i) {
                  final p = visualItems[i];
                  final sender = p.isMe ? (tr('أنت', 'You')) : peer.name;
                  final sentTime = _format12Hour(p.timestampMs, ar);
                  return GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => p.isVideo
                            ? FullscreenVideoPlayer(
                                videoPath: p.filePath!,
                                senderName: sender,
                                sentTime: sentTime,
                                isArabic: ar,
                              )
                            : FullscreenImageViewer(
                                imagePath: p.filePath!,
                                senderName: sender,
                                sentTime: sentTime,
                                isArabic: ar,
                              ),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: p.isVideo
                          ? Container(
                              color: const Color(0xFF0F172A),
                              child: const Center(
                                child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 42),
                              ),
                            )
                          : Image.file(File(p.filePath!), fit: BoxFit.cover),
                    ),
                  );
                },
              ),
      );
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('الصوت والمستندات', 'Audio & Documents')),
          bottom: TabBar(
            labelColor: _adaptiveInk(context),
            unselectedLabelColor: const Color(0xFF64748B),
            indicatorColor: _adaptiveInk(context),
            tabs: [
              Tab(text: tr('الصوت (${audioItems.length})', 'Audio (${audioItems.length})')),
              Tab(text: tr('المستندات (${docItems.length})', 'Documents (${docItems.length})')),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildFileList(context, audioItems, ar, tr('لا توجد مقاطع صوتية بعد', 'No audio files yet')),
            _buildFileList(context, docItems, ar, tr('لا توجد مستندات بعد', 'No documents yet')),
          ],
        ),
      ),
    );
  }
}

Future<void> _saveMediaToPublicGallery(
    BuildContext context, String sourcePath, bool isVideo, bool ar) async {
  try {
    await Gal.requestAccess(toAlbum: true);
    if (isVideo) {
      await Gal.putVideo(sourcePath, album: 'Direct');
    } else {
      await Gal.putImage(sourcePath, album: 'Direct');
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr('✅ تم الحفظ في الاستوديو (ألبوم Direct) بنجاح!', '✅ Saved to Gallery (Direct album)!')),
      ));
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr('تعذر الحفظ، يرجى التحقق من إذن الوسائط', 'Could not save media')),
      ));
    }
  }
}

class FullscreenImageViewer extends StatefulWidget {
  final String imagePath;
  final String senderName;
  final String? heroTag;
  final String sentTime;
  final bool isArabic;
  final List<PeerContact> allPeers;
  final String? currentReaction;
  final Future<void> Function(String? emoji)? onReact;
  final Future<void> Function(PeerContact target)? onForwardToPeer;
  final Future<void> Function(String replyText)? onQuickReply;
  final Future<void> Function(String editedPath)? onSendEdited;

  const FullscreenImageViewer({
    super.key,
    required this.imagePath,
    required this.senderName,
    this.heroTag,
    required this.sentTime,
    required this.isArabic,
    this.allPeers = const [],
    this.currentReaction,
    this.onReact,
    this.onForwardToPeer,
    this.onQuickReply,
    this.onSendEdited,
  });

  @override
  State<FullscreenImageViewer> createState() => _FullscreenImageViewerState();
}

class _FullscreenImageViewerState extends State<FullscreenImageViewer> {
  final TextEditingController _replyCtrl = TextEditingController();
  bool _showReactionPicker = false;
  String? _activeReaction;
  final ValueNotifier<double> _dragDyN = ValueNotifier<double>(0.0);
  final TransformationController _txCtrl = TransformationController();
  bool _isZoomed = false;
  int _activePointers = 0;

  @override
  void initState() {
    super.initState();
    _activeReaction = widget.currentReaction;
  }

  @override
  void dispose() {
    _dragDyN.dispose();
    _txCtrl.dispose();
    _replyCtrl.dispose();
    super.dispose();
  }

  Future<void> _openEditor(BuildContext context) async {
    final ar = widget.isArabic;
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (editorCtx) => ProImageEditor.file(
          File(widget.imagePath),
          configs: ProImageEditorConfigs(
            i18n: ar
                ? const I18n(
                    various: I18nVarious(
                      loadingDialogMsg: 'جارٍ المعالجة...',
                      closeEditorWarningTitle: 'إغلاق المحرر؟',
                      closeEditorWarningMessage: 'هل تريد الخروج وتجاهل التعديلات؟',
                      closeEditorWarningConfirmBtn: 'نعم، خروج',
                      closeEditorWarningCancelBtn: 'إلغاء',
                    ),
                    paintEditor: I18nPaintEditor(
                      bottomNavigationBarText: 'رسم',
                      freestyle: 'حر',
                      arrow: 'سهم',
                      line: 'خط',
                      rectangle: 'مربع',
                      circle: 'دائرة',
                      dashLine: 'خط متقطع',
                      blur: 'تمويه',
                      pixelate: 'بكسلة',
                      lineWidth: 'السُمك',
                      eraser: 'ممحاة',
                      toggleFill: 'تعبئة',
                      changeOpacity: 'الشفافية',
                      undo: 'تراجع',
                      redo: 'إعادة',
                      done: 'تم',
                      back: 'رجوع',
                    ),
                    textEditor: I18nTextEditor(
                      inputHintText: 'اكتب نصاً...',
                      bottomNavigationBarText: 'نص',
                      back: 'رجوع',
                      done: 'تم',
                      textAlign: 'محاذاة',
                      fontScale: 'حجم الخط',
                      backgroundMode: 'الخلفية',
                    ),
                    cropRotateEditor: I18nCropRotateEditor(
                      bottomNavigationBarText: 'قص وتدوير',
                      rotate: 'تدوير',
                      flip: 'قلب',
                      ratio: 'الأبعاد',
                      back: 'رجوع',
                      done: 'تم',
                      reset: 'إعادة ضبط',
                    ),
                    tuneEditor: I18nTuneEditor(
                      bottomNavigationBarText: 'الألوان',
                      back: 'رجوع',
                      done: 'تم',
                      brightness: 'السطوع',
                      contrast: 'التباين',
                      saturation: 'التشبع',
                      exposure: 'التعريض',
                      hue: 'درجة اللون',
                      temperature: 'الحرارة',
                      sharpness: 'الحدة',
                      fade: 'بهتان',
                    ),
                    filterEditor: I18nFilterEditor(
                      bottomNavigationBarText: 'فلاتر',
                      back: 'رجوع',
                      done: 'تم',
                      filters: I18nFilters(
                        none: 'أصلي', addictiveBlue: 'أزرق جذاب', addictiveRed: 'أحمر دافئ',
                        aden: 'هادئ', amaro: 'مشرق', ashby: 'ذهبي ناعم', brannan: 'تباين كلاسيكي',
                        brooklyn: 'ضوء نهاري', charmes: 'وردي دافئ', clarendon: 'زاهي', crema: 'كريمي',
                        dogpatch: 'ترابي', earlybird: 'فجر دافئ', f1977: 'سبعينيات', gingham: 'ناعم باهت',
                        ginza: 'عصري دافئ', hefe: 'ذهبي غني', helena: 'برتقالي ناعم', hudson: 'بارد جليدي',
                        inkwell: 'أبيض وأسود', juno: 'حيوي مشرق', kelvin: 'مشمس ساطع', lark: 'طبيعي فاتح',
                        loFi: 'عميق مشبع', ludwig: 'نقي متوازن', maven: 'سينمائي داكن', mayfair: 'دافئ وردي',
                        moon: 'قمري رمادي', nashville: 'حنين دافئ', perpetua: 'باستيل هادئ', reyes: 'عتيق ناعم',
                        rise: 'شروق ذهبي', sierra: 'ضبابي ناعم', skyline: 'سماوي نقي', slumber: 'ليلي حالم',
                        stinson: 'خفيف ناعم', sutro: 'درامي داكن', toaster: 'محمّص دافئ', valencia: 'عسلي دافئ',
                        vesper: 'مسائي ذهبي', walden: 'ربيعي دافئ', willow: 'أحادي ناعم', xProII: 'احترافي متباين',
                      ),
                    ),
                    blurEditor: I18nBlurEditor(
                      bottomNavigationBarText: 'تمويه',
                      back: 'رجوع',
                      done: 'تم',
                    ),
                  )
                : const I18n(),
            imageGeneration: const ImageGenerationConfigs(
              outputFormat: OutputFormat.jpg,
              jpegQuality: 88,
              maxOutputSize: Size(1920, 1920),
            ),
          ),
          callbacks: ProImageEditorCallbacks(
            onImageEditingComplete: (Uint8List bytes) async {
              try {
                final dir = await getTemporaryDirectory();
                final outFile = File(
                    '${dir.path}/edited_${DateTime.now().millisecondsSinceEpoch}.jpg');
                await outFile.writeAsBytes(bytes);
                if (editorCtx.mounted) Navigator.of(editorCtx).pop();
                if (widget.onSendEdited != null) {
                  await widget.onSendEdited!(outFile.path);
                  if (context.mounted) {
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(tr('✅ تم إرسال الصورة المعدّلة!', '✅ Edited image sent!')),
                    ));
                  }
                } else if (context.mounted) {
                  await _saveMediaToPublicGallery(context, outFile.path, false, ar);
                }
              } catch (_) {
                if (editorCtx.mounted) Navigator.of(editorCtx).pop();
              }
            },
          ),
        ),
      ),
    );
  }

  void _showForwardSheet(BuildContext context) {
    final ar = widget.isArabic;
    if (widget.allPeers.isEmpty || widget.onForwardToPeer == null) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFFF5F2EB),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Text(tr('إعادة توجيه إلى...', 'Forward to...'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const Divider(),
            ...widget.allPeers.map((p) => ListTile(
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFF047857),
                    backgroundImage: (p.avatarPath.isNotEmpty && File(p.avatarPath).existsSync()) ? FileImage(File(p.avatarPath)) : null,
                    child: (p.avatarPath.isEmpty || !File(p.avatarPath).existsSync()) ? Text(p.name.isNotEmpty ? p.name[0] : '?', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)) : null,
                  ),
                  title: Text(p.name),
                  onTap: () async {
                    Navigator.pop(sheetCtx);
                    await widget.onForwardToPeer!(p);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(tr('✅ تمت إعادة التوجيه إلى ${p.name}', '✅ Forwarded to ${p.name}')),
                      ));
                    }
                  },
                )),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    return ValueListenableBuilder<double>(
      valueListenable: _dragDyN,
      builder: (context, dragDy, _) {
        final bgAlpha = (1.0 - (dragDy / 420.0)).clamp(0.12, 1.0);
        final dragScale = (1.0 - (dragDy / 850.0)).clamp(0.65, 1.0);
        return Scaffold(
          backgroundColor: Colors.black.withValues(alpha: bgAlpha),
          appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.senderName,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            Text(widget.sentTime,
                style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
          ],
        ),
        actions: [
          if (widget.allPeers.isNotEmpty && widget.onForwardToPeer != null)
            IconButton(
              icon: const Icon(Icons.forward_rounded),
              tooltip: tr('إعادة توجيه', 'Forward'),
              onPressed: () => _showForwardSheet(context),
            ),
          IconButton(
            icon: const Icon(Icons.edit_rounded),
            tooltip: tr('تعديل الصورة', 'Edit Image'),
            onPressed: () => _openEditor(context),
          ),
          IconButton(
            icon: const Icon(Icons.download_rounded),
            tooltip: tr('حفظ في المعرض', 'Save to Gallery'),
            onPressed: () => _saveMediaToPublicGallery(context, widget.imagePath, false, ar),
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: Listener(
                  onPointerDown: (_) {
                    _activePointers++;
                    if (_activePointers > 1) _dragDyN.value = 0.0;
                  },
                  onPointerUp: (_) {
                    _activePointers = (_activePointers - 1).clamp(0, 10);
                  },
                  onPointerCancel: (_) {
                    _activePointers = 0;
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onDoubleTap: () {
                      if (_isZoomed) {
                        _txCtrl.value = Matrix4.identity();
                        setState(() => _isZoomed = false);
                      } else {
                        _txCtrl.value = Matrix4.identity()..scale(2.8);
                        setState(() => _isZoomed = true);
                      }
                    },
                    onTap: () {
                      if (_showReactionPicker) {
                        setState(() => _showReactionPicker = false);
                      }
                    },
                    child: SizedBox.expand(
                      child: Transform.translate(
                        offset: Offset(0, dragDy),
                        child: Transform.scale(
                          scale: dragScale,
                          child: Center(
                            child: InteractiveViewer(
                              transformationController: _txCtrl,
                              panEnabled: true,
                              scaleEnabled: true,
                              clipBehavior: Clip.none,
                              minScale: 1.0,
                              maxScale: 6.0,
                              onInteractionStart: (_) {
                                if (_activePointers > 1) _dragDyN.value = 0.0;
                              },
                              onInteractionUpdate: (details) {
                                final s = _txCtrl.value.getMaxScaleOnAxis();
                                if (s > 1.03 || _activePointers > 1) {
                                  if (_dragDyN.value != 0.0) _dragDyN.value = 0.0;
                                  return;
                                }
                                if (details.focalPointDelta.dy > 0 || _dragDyN.value > 0) {
                                  _dragDyN.value = (_dragDyN.value + details.focalPointDelta.dy).clamp(0.0, 600.0);
                                }
                              },
                              onInteractionEnd: (details) {
                                final s = _txCtrl.value.getMaxScaleOnAxis();
                                final z = s > 1.03;
                                if (z != _isZoomed) setState(() => _isZoomed = z);
                                if (!z && (_dragDyN.value > 85 || details.velocity.pixelsPerSecond.dy > 380)) {
                                  Navigator.of(context).pop();
                                } else {
                                  _dragDyN.value = 0.0;
                                }
                              },
                              child: widget.heroTag != null
                                  ? Hero(tag: widget.heroTag!, child: Image.file(File(widget.imagePath)))
                                  : Image.file(File(widget.imagePath)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.onQuickReply != null)
                Container(
                  color: Colors.black87,
                  padding: EdgeInsets.fromLTRB(
                      12, 8, 12, MediaQuery.of(context).padding.bottom + 8),
                  child: Row(
                    children: [
                      if (widget.onReact != null)
                        InkWell(
                          onTap: () => setState(
                              () => _showReactionPicker = !_showReactionPicker),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _activeReaction != null
                                  ? const Color(0xFF0F172A).withOpacity(0.35)
                                  : Colors.white12,
                              shape: BoxShape.circle,
                            ),
                            child: _activeReaction != null
                                ? Text(_activeReaction!,
                                    style: const TextStyle(fontSize: 18))
                                : const Icon(Icons.add_reaction_outlined,
                                    color: Colors.white, size: 21),
                          ),
                        ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _replyCtrl,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            hintText: tr('رد على الصورة...', 'Reply to photo...'),
                            hintStyle: const TextStyle(color: Colors.white54, fontSize: 13.5),
                            filled: true,
                            fillColor: Colors.white12,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        icon: const Icon(Icons.send_rounded, color: Color(0xFF10B981)),
                        onPressed: () async {
                          final txt = _replyCtrl.text.trim();
                          if (txt.isEmpty) return;
                          await widget.onQuickReply!(txt);
                          if (context.mounted) Navigator.pop(context);
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
          // Floating upward reaction popup above the input bar
          if (_showReactionPicker && widget.onReact != null)
            Positioned(
              bottom: MediaQuery.of(context).padding.bottom + 66,
              left: 16,
              right: 16,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: Colors.white24),
                    boxShadow: const [
                      BoxShadow(
                          color: Colors.black54,
                          blurRadius: 16,
                          offset: Offset(0, 6)),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final emoji in ['❤️', '👍', '😂', '😮', '😢', '🙏'])
                        InkWell(
                          onTap: () async {
                            final next = (_activeReaction == emoji) ? null : emoji;
                            setState(() {
                              _activeReaction = next;
                              _showReactionPicker = false;
                            });
                            await widget.onReact!(next);
                          },
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: _activeReaction == emoji
                                  ? const Color(0xFF0F172A).withOpacity(0.45)
                                  : Colors.transparent,
                              shape: BoxShape.circle,
                            ),
                            child: Text(emoji, style: const TextStyle(fontSize: 24)),
                          ),
                        ),
                      InkWell(
                        onTap: () async {
                          setState(() => _showReactionPicker = false);
                          const allEmojis = [
                            '❤️','🧡','💛','💚','💙','💜','🖤','🤍','🤎','💔','❣️','💕','💞','💓','💗','💖','💘','💝',
                            '👍','👎','👏','🙌','👐','🤲','🤝','🙏','✌️','🤞','🤟','🤘','👌','🤌','🤏','👈','👉','👆','👇','☝️','✋','🤚','🖐️','🖖','👋','🤙','💪',
                            '😀','😃','😄','😁','😆','😅','🤣','😂','🙂','🙃','😉','😊','😇','🥰','😍','🤩','😘','😗','☺️','😚','😙','🥲',
                            '😋','😛','😜','🤪','😝','🤑','🤗','🤭','🤫','🤔','🤐','🤨','😐','😑','😶','😏','😒','🙄','😬','🤥',
                            '😌','😔','😪','🤤','😴','😷','🤒','🤕','🤢','🤮','🤧','🥵','🥶','🥴','😵','🤯','🤠','🥳','🥸','😎','🤓','🧐',
                            '😕','😟','🙁','☹️','😮','😯','😲','😳','🥺','😦','😧','😨','😰','😥','😢','😭','😱','😖','😣','😞','😓','😩','😫','🥱',
                            '😤','😡','😠','🤬','😈','👿','💀','☠️','💩','🤡','👹','👺','👻','👽','👾','🤖',
                            '🌹','🌷','🌺','🌸','🌼','🌻','🌞','🌝','⭐','🌟','✨','⚡','🔥','💥','🎉','🎊','🎁','🏆','🥇','🎯','💯','✅','❌'
                          ];
                          final picked = await showModalBottomSheet<String>(
                            context: context,
                            backgroundColor: const Color(0xFF1E293B),
                            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
                            builder: (bCtx) => SafeArea(
                              child: SizedBox(
                                height: 340,
                                child: Column(
                                  children: [
                                    const SizedBox(height: 10),
                                    Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
                                    const SizedBox(height: 10),
                                    Text(tr('اختر تفاعلاً', 'Choose Reaction'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                    const Divider(color: Colors.white12),
                                    Expanded(
                                      child: GridView.builder(
                                        padding: const EdgeInsets.all(12),
                                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisSpacing: 8, crossAxisSpacing: 8),
                                        itemCount: allEmojis.length,
                                        itemBuilder: (_, idx) => InkWell(
                                          borderRadius: BorderRadius.circular(12),
                                          onTap: () => Navigator.pop(bCtx, allEmojis[idx]),
                                          child: Center(child: Text(allEmojis[idx], style: const TextStyle(fontSize: 26))),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                          if (picked != null && widget.onReact != null) {
                            setState(() => _activeReaction = picked);
                            await widget.onReact!(picked);
                          }
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(color: Colors.white12, shape: BoxShape.circle),
                          child: const Icon(Icons.add_rounded, color: Colors.white, size: 22),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
        );
      },
    );
  }
}

class FullscreenVideoPlayer extends StatefulWidget {
  final String videoPath;
  final String senderName;
  final String? heroTag;
  final String sentTime;
  final bool isArabic;

  const FullscreenVideoPlayer({
    super.key,
    required this.videoPath,
    required this.senderName,
    this.heroTag,
    required this.sentTime,
    required this.isArabic,
  });

  @override
  State<FullscreenVideoPlayer> createState() => _FullscreenVideoPlayerState();
}

class _FullscreenVideoPlayerState extends State<FullscreenVideoPlayer> {
  late final VideoPlayerController _ctrl;
  bool _ready = false;
  String? _loadError;
  bool _muted = false;
  bool _showOverlay = true;
  bool _forcedLandscape = false;
  final ValueNotifier<double> _dragDyN = ValueNotifier<double>(0.0);
  Timer? _hideTimer;

  void _resetHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _ctrl.value.isPlaying) {
        setState(() => _showOverlay = false);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    unawaited(WakelockPlus.enable());
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('syncVideoHdrDisplayMode', {'enable': true, 'path': widget.videoPath}));
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _ctrl = VideoPlayerController.file(File(widget.videoPath), viewType: VideoViewType.platformView)
      ..initialize().then((_) {
        if (mounted) {
          setState(() => _ready = true);
          _ctrl.play();
          _resetHideTimer();
        }
      }).catchError((e) {
        if (mounted) {
          setState(() => _loadError = widget.isArabic ? 'تعذّر تشغيل الفيديو — الملف غير موجود أو تالف' : 'Cannot play video — file missing or unsupported');
        }
      });
    _ctrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('syncVideoHdrDisplayMode', {'enable': false}));
    _dragDyN.dispose();
    _hideTimer?.cancel();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    unawaited(WakelockPlus.disable());
    _ctrl.dispose();
    super.dispose();
  }

  String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    return ValueListenableBuilder<double>(
      valueListenable: _dragDyN,
      builder: (context, dragDy, _) {
        final bgAlpha = (1.0 - (dragDy / 420.0)).clamp(0.12, 1.0);
        final dragScale = (1.0 - (dragDy / 850.0)).clamp(0.65, 1.0);
        return Scaffold(
          backgroundColor: Colors.black.withValues(alpha: bgAlpha),
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (details) {
              _dragDyN.value = (_dragDyN.value + details.delta.dy).clamp(0.0, 600.0);
            },
            onVerticalDragEnd: (details) {
              if (_dragDyN.value > 75 || (details.primaryVelocity ?? 0) > 280) {
                Navigator.of(context).pop();
              } else {
                _dragDyN.value = 0.0;
              }
            },
            onVerticalDragCancel: () => _dragDyN.value = 0.0,
            onTap: () {
              if (_ready) {
                if (_ctrl.value.isPlaying) {
                  _ctrl.pause();
                  setState(() => _showOverlay = true);
                } else {
                  _ctrl.play();
                  setState(() => _showOverlay = true);
                  _resetHideTimer();
                }
              } else {
                setState(() => _showOverlay = !_showOverlay);
                if (_showOverlay) _resetHideTimer();
              }
            },
            child: SizedBox.expand(
              child: Transform.translate(
                offset: Offset(0, dragDy),
                child: Transform.scale(
                  scale: dragScale,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(
              child: _ready
                  ? AspectRatio(
                      aspectRatio: _ctrl.value.aspectRatio > 0 ? _ctrl.value.aspectRatio : 16 / 9,
                      child: VideoPlayer(_ctrl),
                    )
                  : (_loadError != null ? Padding(padding: const EdgeInsets.all(24), child: Text(_loadError!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 15))) : const CircularProgressIndicator(color: Colors.white)),
            ),
            if (_showOverlay)
              Positioned(
                top: 0, left: 0, right: 0,
                child: Container(
                  color: Colors.black54,
                  child: SafeArea(
                    bottom: false,
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(widget.senderName, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
                              Text(widget.sentTime, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.screen_rotation_rounded, color: Colors.white),
                          onPressed: () {
                            _forcedLandscape = !_forcedLandscape;
                            SystemChrome.setPreferredOrientations(
                              _forcedLandscape
                                  ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
                                  : [DeviceOrientation.portraitUp, DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight],
                            );
                            _resetHideTimer();
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.download_rounded, color: Colors.white),
                          onPressed: () => _saveMediaToPublicGallery(context, widget.videoPath, true, ar),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (_showOverlay && _ready)
              Positioned(
                left: 0, right: 0, bottom: 0,
                child: Container(
                  color: Colors.black54,
                  padding: const EdgeInsets.only(top: 6),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            children: [
                              Text(_fmt(_ctrl.value.position), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 8),
                                  child: VideoProgressIndicator(
                                    _ctrl,
                                    allowScrubbing: true,
                                    colors: const VideoProgressColors(
                                      playedColor: Color(0xFF2563EB),
                                      bufferedColor: Colors.white24,
                                      backgroundColor: Colors.white12,
                                    ),
                                  ),
                                ),
                              ),
                              Text(_fmt(_ctrl.value.duration), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                            ],
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            IconButton(
                              iconSize: 30, color: Colors.white,
                              icon: const Icon(Icons.replay_10_rounded),
                              onPressed: () {
                                final t = _ctrl.value.position - const Duration(seconds: 10);
                                _ctrl.seekTo(t < Duration.zero ? Duration.zero : t);
                                _resetHideTimer();
                              },
                            ),
                            IconButton(
                              iconSize: 50, color: Colors.white,
                              icon: Icon(_ctrl.value.isPlaying ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded),
                              onPressed: () {
                                setState(() { _ctrl.value.isPlaying ? _ctrl.pause() : _ctrl.play(); });
                                _resetHideTimer();
                              },
                            ),
                            IconButton(
                              iconSize: 30, color: Colors.white,
                              icon: const Icon(Icons.forward_10_rounded),
                              onPressed: () {
                                final t = _ctrl.value.position + const Duration(seconds: 10);
                                _ctrl.seekTo(t > _ctrl.value.duration ? _ctrl.value.duration : t);
                                _resetHideTimer();
                              },
                            ),
                            IconButton(
                              iconSize: 26, color: Colors.white,
                              icon: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
                              onPressed: () {
                                setState(() { _muted = !_muted; _ctrl.setVolume(_muted ? 0.0 : 1.0); });
                                _resetHideTimer();
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _VideoThumbPreview extends StatefulWidget {
  final String filePath;
  const _VideoThumbPreview({super.key, required this.filePath});

  @override
  State<_VideoThumbPreview> createState() => _VideoThumbPreviewState();
}

class _VideoThumbPreviewState extends State<_VideoThumbPreview> {
  static final Map<String, String> _thumbCache = {};
  String? _thumbPath;

  @override
  void initState() {
    super.initState();
    _loadThumb();
  }

  Future<void> _loadThumb() async {
    final cached = _thumbCache[widget.filePath];
    if (cached != null && File(cached).existsSync()) {
      if (mounted) setState(() => _thumbPath = cached);
      return;
    }
    try {
      final res = await const MethodChannel('p2p_direct/native').invokeMethod<String>('getVideoThumb', {'path': widget.filePath});
      if (res != null && res.isNotEmpty && File(res).existsSync()) {
        _thumbCache[widget.filePath] = res;
        if (mounted) setState(() => _thumbPath = res);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_thumbPath != null) {
      return Image.file(
        File(_thumbPath!),
        fit: BoxFit.cover,
        cacheWidth: 360,
        errorBuilder: (_, __, ___) => Container(color: const Color(0xFF0F172A)),
      );
    }
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );
  }
}


class GroupCallBus {
  GroupCallBus._();
  static final GroupCallBus instance = GroupCallBus._();
  static String? pendingAction;
  bool isScreenOpen = false;
  bool openedFromBackground = false;
  VoidCallback? onAnswerFromBanner;
  VoidCallback? onDeclineFromBanner;
  void Function(String fromId, String fromName, String kind, Map<String, dynamic> data)? _listener;

  void attach(void Function(String fromId, String fromName, String kind, Map<String, dynamic> data) fn) {
    _listener = fn;
  }

  void detach() {
    _listener = null;
  }

  void dispatch(String fromId, String fromName, String kind, Map<String, dynamic> data) {
    _listener?.call(fromId, fromName, kind, data);
  }
}

class GroupWebRtcCallScreen extends StatefulWidget {
  final String roomId;
  final String groupId;
  final String groupName;
  final String groupAvatarPath;
  final String myNodeId;
  final String myName;
  final Map<String, PeerContact> members;
  final Map<String, PeerContact> allGroupMembers;
  final bool isIncoming;
  final bool isVideo;
  final bool isArabic;
  final bool isRequestingJoin;
  final String hostPeerId;
  final Future<void> Function(PeerContact targetPeer, String kind, Map<String, dynamic> payload) onSendToMember;

  const GroupWebRtcCallScreen({
    super.key,
    required this.roomId,
    required this.groupId,
    required this.groupName,
    this.groupAvatarPath = '',
    required this.myNodeId,
    required this.myName,
    required this.members,
    this.allGroupMembers = const {},
    required this.isIncoming,
    required this.isVideo,
    required this.isArabic,
    this.isRequestingJoin = false,
    this.hostPeerId = '',
    required this.onSendToMember,
  });

  @override
  State<GroupWebRtcCallScreen> createState() => _GroupWebRtcCallScreenState();
}

class _GroupWebRtcCallScreenState extends State<GroupWebRtcCallScreen> {
  static const int maxParticipants = 10;
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  MediaStream? _localStream;
  final Map<String, RTCPeerConnection> _pcs = {};
  final Map<String, RTCVideoRenderer> _remoteRenderers = {};
  final Map<String, PeerContact> _activePeers = {};
  final Map<String, int> _ringStartedAtMs = {};
  final Map<String, List<RTCIceCandidate>> _pendingIce = {};
  final Set<String> _connectedPeerIds = {};
  final Set<String> _incomingJoinRequestIds = {};
  final Set<String> _acceptedJoinRequestIds = {};
  late String _effectiveRoomId;
  bool _waitingHostApproval = false;
  Timer? _activeHeartbeatTimer;
  bool _promotedToHost = false;
  bool get _isCallHost => (!widget.isIncoming && !widget.isRequestingJoin) || _promotedToHost;
  bool _groupAudioOnHold = false;
  bool _answered = false;
  bool _muted = false;
  bool _speakerOn = true;
  late bool _camEnabled;
  bool _frontCam = true;
  int _elapsedSec = 0;
  Timer? _clockTimer;
  Timer? _ringRepeatTimer;

  String tr(String a, String e) => widget.isArabic ? a : e;

  @override
  void initState() {
    super.initState();
    _camEnabled = widget.isVideo;
    _effectiveRoomId = widget.roomId;
    _waitingHostApproval = widget.isRequestingJoin;
    GroupCallBus.instance.onAnswerFromBanner = () {
      if (mounted && !_answered && widget.isIncoming) {
        _acceptIncomingGroupCall();
      }
    };
    GroupCallBus.instance.onDeclineFromBanner = () {
      if (mounted) {
        _hangUpAndClose();
      }
    };
    if (GroupCallBus.pendingAction == 'answer') {
      GroupCallBus.pendingAction = null;
      Future.delayed(const Duration(milliseconds: 250), () {
        GroupCallBus.instance.onAnswerFromBanner?.call();
      });
    } else if (GroupCallBus.pendingAction == 'decline') {
      GroupCallBus.pendingAction = null;
      Future.delayed(const Duration(milliseconds: 100), () {
        GroupCallBus.instance.onDeclineFromBanner?.call();
      });
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    _activePeers.addAll(widget.members);
    for (final id in widget.members.keys) {
      _ringStartedAtMs[id] = now;
    }
    if (widget.isIncoming) {
      unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setCallScreenLockMode', {'enabled': true, 'wasOutside': true}));
    }
    unawaited(WakelockPlus.enable());
    GroupCallBus.instance.attach(_onSignal);
    unawaited(_initMediaAndCall());
  }

  Future<void> _initMediaAndCall() async {
    await _localRenderer.initialize();
    try {
      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': widget.isVideo
            ? {
                'facingMode': 'user',
                'width': {'ideal': 640},
                'height': {'ideal': 480},
                'frameRate': {'ideal': 24},
              }
            : false,
      });
      _localRenderer.srcObject = _localStream;
      await Helper.setSpeakerphoneOn(_speakerOn);
    } catch (_) {}
    if (mounted) setState(() {});

    if (widget.isRequestingJoin) {
      _answered = true;
      _startCallClock();
      _sendJoinReq();
      _ringRepeatTimer = Timer.periodic(const Duration(milliseconds: 1800), (_) { if (mounted && _waitingHostApproval) _sendJoinReq(); });
    } else if (!widget.isIncoming) {
      _answered = true;
      _startCallClock();
      _broadcastRingToMembers();
      _broadcastActiveCallHeartbeat();
      _activeHeartbeatTimer = Timer.periodic(const Duration(milliseconds: 3500), (_) { if (mounted) _broadcastActiveCallHeartbeat(); });
      _ringRepeatTimer = Timer.periodic(const Duration(seconds: 3), (_) {
        if (!mounted) return;
        final now = DateTime.now().millisecondsSinceEpoch;
        final expired = _activePeers.keys
            .where((id) => !_connectedPeerIds.contains(id) && (now - (_ringStartedAtMs[id] ?? now)) >= 30000)
            .toList();
        if (expired.isNotEmpty) {
          for (final eid in expired) {
            _activePeers.remove(eid);
            _ringStartedAtMs.remove(eid);
            for (final cp in _activePeers.values) {
              unawaited(widget.onSendToMember(cp, 'GRP_CALL_TIMEOUT', {'roomId': _effectiveRoomId, 'targetId': eid}));
            }
          }
          if (mounted) setState(() {});
        }
        final stillRinging = _activePeers.keys.where((id) => !_connectedPeerIds.contains(id)).toList();
        if (stillRinging.isNotEmpty) {
          _broadcastRingToMembers(onlyIds: stillRinging);
        }
      });
    }
  }

  void _broadcastActiveCallHeartbeat() {
    if (!_isCallHost) return;
    for (final m in widget.allGroupMembers.values) {
      if (m.nodeId != widget.myNodeId) {
        unawaited(widget.onSendToMember(m, 'GRP_CALL_ACTIVE', {'roomId': _effectiveRoomId, 'groupId': widget.groupId, 'groupName': widget.groupName, 'video': widget.isVideo}));
      }
    }
  }
  void _sendJoinReq() {
    final h = _activePeers[widget.hostPeerId] ?? widget.allGroupMembers[widget.hostPeerId];
    if (h != null) unawaited(widget.onSendToMember(h, 'GRP_CALL_JOIN_REQ', {'roomId': _effectiveRoomId, 'groupId': widget.groupId, 'groupName': widget.groupName}));
  }
  void _broadcastRingToMembers({List<String>? onlyIds}) {
    final allParticipantIds = [widget.myNodeId, ..._activePeers.keys].take(maxParticipants).toList();
    final targets = onlyIds != null
        ? onlyIds.map((id) => _activePeers[id]).whereType<PeerContact>()
        : _activePeers.values.take(maxParticipants - 1);
    int idx = 0;
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('playRingbackTone'));
    for (final p in targets) {
      final staggerMs = idx * 140;
      idx++;
      final basePayload = {
        'roomId': _effectiveRoomId,
        'groupId': widget.groupId,
        'groupName': widget.groupName,
        'video': widget.isVideo,
        'participants': allParticipantIds,
      };
      Future.delayed(Duration(milliseconds: staggerMs), () {
        if (mounted && !_connectedPeerIds.contains(p.nodeId)) {
          unawaited(widget.onSendToMember(p, 'GRP_CALL_RING', {
            ...basePayload,
            'sentMs': DateTime.now().millisecondsSinceEpoch,
          }));
        }
      });
      Future.delayed(Duration(milliseconds: staggerMs + 650), () {
        if (mounted && !_connectedPeerIds.contains(p.nodeId)) {
          unawaited(widget.onSendToMember(p, 'GRP_CALL_RING', {
            ...basePayload,
            'sentMs': DateTime.now().millisecondsSinceEpoch,
          }));
        }
      });
      Future.delayed(Duration(milliseconds: staggerMs + 1650), () {
        if (mounted && !_connectedPeerIds.contains(p.nodeId)) {
          unawaited(widget.onSendToMember(p, 'GRP_CALL_RING', {
            ...basePayload,
            'sentMs': DateTime.now().millisecondsSinceEpoch,
          }));
        }
      });
    }
  }

  Future<void> _inviteMemberDuringCall(PeerContact member) async {
    if (_activePeers.length >= maxParticipants - 1) return;
    for (final cp in _activePeers.values.where((p) => _connectedPeerIds.contains(p.nodeId))) {
      unawaited(widget.onSendToMember(cp, 'GRP_CALL_INVITED', {
        'roomId': _effectiveRoomId,
        'targetId': member.nodeId,
        'targetName': member.name,
      }));
    }
    _activePeers[member.nodeId] = member;
    _incomingJoinRequestIds.remove(member.nodeId);
    _ringStartedAtMs[member.nodeId] = DateTime.now().millisecondsSinceEpoch;
    if (mounted) setState(() {});
    _broadcastRingToMembers(onlyIds: [member.nodeId]);
    for (final dMs in [500, 1400]) {
      Future.delayed(Duration(milliseconds: dMs), () {
        if (mounted && _activePeers.containsKey(member.nodeId) && !_connectedPeerIds.contains(member.nodeId)) {
          _broadcastRingToMembers(onlyIds: [member.nodeId]);
        }
      });
    }
  }

  void _showAddParticipantSheet() {
    if (1 + _activePeers.length >= maxParticipants) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('تم الوصول للحد الأقصى للمكالمة الجماعية (10 مشاركين)', 'Maximum group call limit reached (10 participants)')),
        ),
      );
      return;
    }
    final candidates = widget.allGroupMembers.values
        .where((p) => p.nodeId != widget.myNodeId && !_activePeers.containsKey(p.nodeId))
        .toList();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131D29),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('إضافة عضو للمكالمة', 'Add Member to Call'), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              if (candidates.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(tr('جميع أعضاء المجموعة موجودون في المكالمة بالفعل', 'All group members are already in the call'), style: const TextStyle(color: Colors.white70)),
                )
              else
                for (final m in candidates)
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFF1E293B),
                      backgroundImage: (m.avatarPath.isNotEmpty && File(m.avatarPath).existsSync()) ? FileImage(File(m.avatarPath)) : null,
                      child: (m.avatarPath.isEmpty || !File(m.avatarPath).existsSync()) ? Text(m.name.isNotEmpty ? m.name[0].toUpperCase() : '?', style: const TextStyle(color: Colors.white)) : null,
                    ),
                    title: Text(m.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    trailing: const Icon(Icons.call_made_rounded, color: Color(0xFF34D399)),
                    onTap: () {
                      Navigator.pop(ctx);
                      unawaited(_inviteMemberDuringCall(m));
                    },
                  ),
            ],
          ),
        ),
      ),
    );
  }

  void _startCallClock() {
    _activeHeartbeatTimer?.cancel();
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsedSec++);
    });
  }

  Future<void> _acceptIncomingGroupCall() async {
    if (_answered) return;
    _answered = true;
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('stopSystemRingtone'));
    _startCallClock();
    if (mounted) setState(() {});
    for (final p in _activePeers.values.take(maxParticipants - 1)) {
      unawaited(widget.onSendToMember(p, 'GRP_CALL_JOIN', {
        'roomId': _effectiveRoomId,
        'groupId': widget.groupId,
        'video': widget.isVideo,
      }));
      if (widget.myNodeId.compareTo(p.nodeId) < 0) {
        await _createOfferForPeer(p);
      }
    }
  }

  Future<RTCPeerConnection> _ensurePeerConnection(PeerContact peer) async {
    if (_pcs.containsKey(peer.nodeId)) return _pcs[peer.nodeId]!;
    final renderer = RTCVideoRenderer();
    await renderer.initialize();
    _remoteRenderers[peer.nodeId] = renderer;

    final pc = await createPeerConnection({
      'iceServers': [
        {'urls': 'stun:google.com'},
        {'urls': 'stun:google.com'},
        {'urls': 'stun:cloudflare.com'},
      ],
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
      'iceCandidatePoolSize': 4,
    });
    _pcs[peer.nodeId] = pc;

    final stream = _localStream;
    if (stream != null) {
      for (final track in stream.getTracks()) {
        await pc.addTrack(track, stream);
      }
    }

    pc.onIceCandidate = (c) {
      if (c.candidate != null) {
        unawaited(widget.onSendToMember(peer, 'GRP_CALL_ICE', {
          'roomId': _effectiveRoomId,
          'candidate': c.candidate,
          'sdpMid': c.sdpMid,
          'sdpMLineIndex': c.sdpMLineIndex,
        }));
      }
    };

    pc.onTrack = (ev) {
      if (ev.streams.isNotEmpty) {
        renderer.srcObject = ev.streams.first;
      } else if (ev.track != null) {
        createLocalMediaStream('remote_${peer.nodeId}').then((ms) {
          ms.addTrack(ev.track!);
          renderer.srcObject = ms;
          if (mounted) setState(() {});
        });
      }
      _connectedPeerIds.add(peer.nodeId);
      if (mounted) setState(() {});
    };

    pc.onConnectionState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _connectedPeerIds.add(peer.nodeId);
        if (mounted) setState(() {});
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        _connectedPeerIds.remove(peer.nodeId);
        if (mounted) setState(() {});
      }
    };

    return pc;
  }

  Future<void> _createOfferForPeer(PeerContact peer) async {
    if (widget.myNodeId.compareTo(peer.nodeId) >= 0) {
      DirectDiagLog.instance.log('MESH_WAIT', 'Waiting OFFER from ${peer.name}(${peer.nodeId})');
      return;
    }
    try {
      DirectDiagLog.instance.log('MESH_OFFER', 'Sending OFFER to ${peer.name}(${peer.nodeId})');
      final pc = await _ensurePeerConnection(peer);
      final offer = await pc.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': widget.isVideo,
      });
      await pc.setLocalDescription(offer);
      await widget.onSendToMember(peer, 'GRP_CALL_OFFER', {
        'roomId': _effectiveRoomId,
        'sdp': offer.sdp,
        'type': offer.type,
      });
    } catch (_) {}
  }

  Future<void> _onSignal(String fromId, String fromName, String kind, Map<String, dynamic> data) async {
    if (kind == 'GRP_CALL_JOIN_REQ' || kind == 'GRP_CALL_AUTO_MERGE') {
      if (!_isCallHost) return;
      if (_acceptedJoinRequestIds.contains(fromId) || _connectedPeerIds.contains(fromId)) return;
      final incomingGroupId = (data['groupId'] ?? '').toString();
      if (incomingGroupId.isNotEmpty && incomingGroupId == widget.groupId && fromId != widget.myNodeId) {
        final peerObj = widget.allGroupMembers[fromId] ??
            _activePeers[fromId] ??
            PeerContact(nodeId: fromId, name: fromName.isNotEmpty ? fromName : 'Member', publicKeyB64: '');
        _activePeers[fromId] = peerObj;
        _incomingJoinRequestIds.add(fromId);
        _ringStartedAtMs[fromId] = DateTime.now().millisecondsSinceEpoch;
        if (mounted) setState(() {});
      }
      return;
    }

    if (kind == 'GRP_CALL_ACCEPT_JOIN') {
      final targetGroupId = (data['groupId'] ?? '').toString();
      final newRoomId = (data['roomId'] ?? '').toString();
      if (targetGroupId.isEmpty || targetGroupId == widget.groupId) {
        if (newRoomId.isNotEmpty) _effectiveRoomId = newRoomId;
        _waitingHostApproval = false;
        if (!_answered && widget.isIncoming) {
          unawaited(_acceptIncomingGroupCall());
        } else {
          final peerObj = widget.allGroupMembers[fromId] ??
              _activePeers[fromId] ??
              PeerContact(nodeId: fromId, name: fromName.isNotEmpty ? fromName : 'Member', publicKeyB64: '');
          _activePeers[fromId] = peerObj;
          _incomingJoinRequestIds.remove(fromId);
          final plist = (data['participants'] is List)
              ? (data['participants'] as List).map((e) => e.toString()).where((e) => e.isNotEmpty && e != widget.myNodeId).toList()
              : <String>[fromId];
          DirectDiagLog.instance.log('MESH_JOINED', 'Joined room=$_effectiveRoomId peers=$plist');
          for (final pid in plist) {
            final mpObj = widget.allGroupMembers[pid] ?? _activePeers[pid] ?? (pid == fromId ? peerObj : PeerContact(nodeId: pid, name: 'Member', publicKeyB64: ''));
            _activePeers[pid] = mpObj;
            _connectedPeerIds.add(pid);
            unawaited(widget.onSendToMember(mpObj, 'GRP_CALL_JOIN', {
              'roomId': _effectiveRoomId,
              'groupId': widget.groupId,
              'sentMs': DateTime.now().millisecondsSinceEpoch,
            }));
            unawaited(_createOfferForPeer(mpObj));
          }
          if (mounted) setState(() {});
        }
      }
      return;
    }

    if (kind == 'GRP_CALL_NEW_PEER') {
      final npId = (data['newPeerId'] ?? '').toString();
      final npName = (data['newPeerName'] ?? 'Member').toString();
      if (npId.isNotEmpty && npId != widget.myNodeId) {
        final npObj = widget.allGroupMembers[npId] ??
            _activePeers[npId] ??
            PeerContact(nodeId: npId, name: npName, publicKeyB64: '');
        _activePeers[npId] = npObj;
        _connectedPeerIds.add(npId);
        DirectDiagLog.instance.log('MESH_NEW_PEER', 'Connecting with $npName($npId) in room=$_effectiveRoomId');
        unawaited(widget.onSendToMember(npObj, 'GRP_CALL_JOIN', {
          'roomId': _effectiveRoomId,
          'groupId': widget.groupId,
          'sentMs': DateTime.now().millisecondsSinceEpoch,
        }));
        unawaited(_createOfferForPeer(npObj));
        if (mounted) setState(() {});
      }
      return;
    }

    if (kind == 'GRP_CALL_HOST_TRANSFER') {
      final newHostId = (data['newHostId'] ?? '').toString();
      if (newHostId == widget.myNodeId && !_promotedToHost) {
        _promotedToHost = true;
        DirectDiagLog.instance.log('MESH_HOST', 'Promoted to group call host for room=$_effectiveRoomId');
        _broadcastActiveCallHeartbeat();
        _activeHeartbeatTimer?.cancel();
        _activeHeartbeatTimer = Timer.periodic(const Duration(milliseconds: 3500), (_) {
          if (mounted && _isCallHost) _broadcastActiveCallHeartbeat();
        });
        if (mounted) setState(() {});
      }
      return;
    }

    if (kind == 'GRP_CALL_ENDED') {
      final endRoom = (data['roomId'] ?? '').toString();
      if (endRoom.isEmpty || endRoom == _effectiveRoomId) {
        if (!_answered) {
          unawaited(const MethodChannel('p2p_direct/native').invokeMethod('stopSystemRingtone'));
          if (mounted) Navigator.of(context).pop();
        } else {
          _connectedPeerIds.remove(fromId);
          _activePeers.remove(fromId);
          try { await _pcs.remove(fromId)?.close(); } catch (_) {}
          try { await _remoteRenderers.remove(fromId)?.dispose(); } catch (_) {}
          if (mounted) setState(() {});
        }
      }
      return;
    }
    if ((data['roomId'] ?? '').toString() != _effectiveRoomId) return;
    if (fromId == widget.myNodeId) return;

    if (!_activePeers.containsKey(fromId) && _activePeers.length < maxParticipants - 1) {
      _activePeers[fromId] = PeerContact(
        nodeId: fromId,
        name: fromName.isNotEmpty ? fromName : 'Member',
        publicKeyB64: '',
      );
    }
    final peer = _activePeers[fromId];
    if (peer == null) return;

    if (kind == 'GRP_CALL_JOIN') {
      _connectedPeerIds.add(fromId);
      if (mounted) setState(() {});
      if (_answered && widget.myNodeId.compareTo(fromId) < 0) {
        await _createOfferForPeer(peer);
      }
      return;
    }

    if (kind == 'GRP_CALL_OFFER') {
      if (!_answered) return;
      try {
        final pc = await _ensurePeerConnection(peer);
        await pc.setRemoteDescription(RTCSessionDescription(
          (data['sdp'] ?? '').toString(),
          (data['type'] ?? 'offer').toString(),
        ));
        final queued = _pendingIce.remove(fromId) ?? const <RTCIceCandidate>[];
        for (final ice in queued) {
          await pc.addCandidate(ice);
        }
        final answer = await pc.createAnswer();
        await pc.setLocalDescription(answer);
        await widget.onSendToMember(peer, 'GRP_CALL_ANSWER', {
          'roomId': _effectiveRoomId,
          'sdp': answer.sdp,
          'type': answer.type,
        });
      } catch (_) {}
      return;
    }

    if (kind == 'GRP_CALL_ANSWER') {
      try {
        final pc = _pcs[fromId];
        if (pc != null) {
          await pc.setRemoteDescription(RTCSessionDescription(
            (data['sdp'] ?? '').toString(),
            (data['type'] ?? 'answer').toString(),
          ));
          final queued = _pendingIce.remove(fromId) ?? const <RTCIceCandidate>[];
          for (final ice in queued) {
            await pc.addCandidate(ice);
          }
        }
      } catch (_) {}
      return;
    }

    if (kind == 'GRP_CALL_ICE') {
      try {
        final cand = RTCIceCandidate(
          (data['candidate'] ?? '').toString(),
          (data['sdpMid'] ?? '').toString(),
          (data['sdpMLineIndex'] as num?)?.toInt() ?? 0,
        );
        final pc = _pcs[fromId];
        if (pc != null && (await pc.getRemoteDescription()) != null) {
          await pc.addCandidate(cand);
        } else {
          _pendingIce.putIfAbsent(fromId, () => <RTCIceCandidate>[]).add(cand);
        }
      } catch (_) {}
      return;
    }

    if (kind == 'GRP_CALL_TIMEOUT') {
      final tid = (data['targetId'] ?? '').toString();
      if (tid.isNotEmpty) {
        _connectedPeerIds.remove(tid);
        _activePeers.remove(tid);
        _ringStartedAtMs.remove(tid);
        try { await _pcs.remove(tid)?.close(); } catch (_) {}
        try { await _remoteRenderers.remove(tid)?.dispose(); } catch (_) {}
        if (mounted) setState(() {});
      }
      return;
    }

    if (kind == 'GRP_CALL_INVITED') {
      final tid = (data['targetId'] ?? '').toString();
      final tname = (data['targetName'] ?? '').toString();
      if (tid.isNotEmpty && tid != widget.myNodeId && !_activePeers.containsKey(tid) && _activePeers.length < maxParticipants - 1) {
        _activePeers[tid] = widget.allGroupMembers[tid] ?? PeerContact(nodeId: tid, name: tname.isNotEmpty ? tname : 'Member', publicKeyB64: '');
        _ringStartedAtMs[tid] = DateTime.now().millisecondsSinceEpoch;
        if (mounted) setState(() {});
      }
      return;
    }

    if (kind == 'GRP_CALL_LEAVE') {
      final leaveRoom = (data['roomId'] ?? '').toString();
      if (leaveRoom.isNotEmpty && leaveRoom != _effectiveRoomId) return;
      _connectedPeerIds.remove(fromId);
      _activePeers.remove(fromId);
      try { await _pcs.remove(fromId)?.close(); } catch (_) {}
      try { await _remoteRenderers.remove(fromId)?.dispose(); } catch (_) {}
      if (mounted) setState(() {});
      if (_activePeers.isEmpty && mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _hangUpAndClose() async {
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('stopSystemRingtone'));
    final wasOut = GroupCallBus.instance.openedFromBackground;
    GroupCallBus.instance.openedFromBackground = false;
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('setCallScreenLockMode', {'enabled': false, 'wasOutside': wasOut}));
    _activeHeartbeatTimer?.cancel();
    if (_isCallHost) {
      final remainingConnected = _connectedPeerIds.where((id) => id != widget.myNodeId && _activePeers.containsKey(id)).toList();
      if (remainingConnected.isNotEmpty) {
        final nextHostId = remainingConnected.first;
        for (final p in _activePeers.values.toList()) {
          if (_connectedPeerIds.contains(p.nodeId)) {
            unawaited(widget.onSendToMember(p, 'GRP_CALL_HOST_TRANSFER', {'roomId': _effectiveRoomId, 'groupId': widget.groupId, 'newHostId': nextHostId}));
          } else {
            unawaited(widget.onSendToMember(p, 'GRP_CALL_ENDED', {'roomId': _effectiveRoomId, 'groupId': widget.groupId}));
          }
        }
      } else {
        for (final m in widget.allGroupMembers.values) {
          if (m.nodeId != widget.myNodeId) {
            unawaited(widget.onSendToMember(m, 'GRP_CALL_ENDED', {'roomId': _effectiveRoomId, 'groupId': widget.groupId}));
          }
        }
      }
    }
    for (final p in _activePeers.values.toList()) {
      unawaited(widget.onSendToMember(p, 'GRP_CALL_LEAVE', {'roomId': _effectiveRoomId}));
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    GroupCallBus.instance.onAnswerFromBanner = null;
    GroupCallBus.instance.onDeclineFromBanner = null;
    GroupCallBus.instance.detach();
    _clockTimer?.cancel();
    _ringRepeatTimer?.cancel();
    unawaited(const MethodChannel('p2p_direct/native').invokeMethod('stopSystemRingtone'));
    unawaited(WakelockPlus.disable());
    for (final pc in _pcs.values) {
      try { pc.close(); } catch (_) {}
    }
    for (final r in _remoteRenderers.values) {
      try { r.dispose(); } catch (_) {}
    }
    try { _localStream?.dispose(); } catch (_) {}
    try { _localRenderer.dispose(); } catch (_) {}
    super.dispose();
  }

  String _fmtDuration(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    if (!_answered && widget.isIncoming) {
      final hasGrpAv = widget.groupAvatarPath.isNotEmpty && File(widget.groupAvatarPath).existsSync();
      return Scaffold(
        backgroundColor: const Color(0xFF090F16),
        body: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const SizedBox(height: 36),
              Column(
                children: [
                  CircleAvatar(
                    radius: 54,
                    backgroundColor: const Color(0xFF1E293B),
                    backgroundImage: hasGrpAv ? FileImage(File(widget.groupAvatarPath)) : null,
                    child: hasGrpAv ? null : const Icon(Icons.groups_rounded, color: Color(0xFF34D399), size: 52),
                  ),
                  const SizedBox(height: 18),
                  Text(widget.groupName, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  Text(
                    widget.isVideo ? tr('مكالمة فيديو جماعية واردة...', 'Incoming group video call...') : tr('مكالمة صوتية جماعية واردة...', 'Incoming group voice call...'),
                    style: const TextStyle(color: Colors.white70, fontSize: 15),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 44),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    FloatingActionButton.large(heroTag: 'grp_decline', backgroundColor: Colors.redAccent, onPressed: _hangUpAndClose, child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 32)),
                    FloatingActionButton(
                      heroTag: 'grp_silence',
                      backgroundColor: Colors.white12,
                      onPressed: () => unawaited(const MethodChannel('p2p_direct/native').invokeMethod('stopSystemRingtone')),
                      child: const Icon(Icons.notifications_off_rounded, color: Colors.white, size: 26),
                    ),
                    FloatingActionButton.large(heroTag: 'grp_accept', backgroundColor: const Color(0xFF10B981), onPressed: _acceptIncomingGroupCall, child: Icon(widget.isVideo ? Icons.videocam_rounded : Icons.call_rounded, color: Colors.white, size: 32)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final connectedPeers = _activePeers.values.where((p) => _connectedPeerIds.contains(p.nodeId)).toList()
      ..sort((a, b) => (_remoteRenderers[a.nodeId]?.srcObject != null ? 0 : 1).compareTo(_remoteRenderers[b.nodeId]?.srcObject != null ? 0 : 1));
    final ringingPeers = _activePeers.values.where((p) => !_connectedPeerIds.contains(p.nodeId)).toList();

    final tiles = <Widget>[
      _buildParticipantTile(
        name: '${tr('أنت', 'You')} (${widget.myName})',
        avatarPath: '',
        renderer: _localRenderer,
        hasVideo: widget.isVideo && _camEnabled && _localStream != null,
        isMirror: _frontCam,
        isConnected: true,
      ),
      for (final p in connectedPeers)
        _buildParticipantTile(
          name: p.name,
          avatarPath: p.avatarPath,
          renderer: _remoteRenderers[p.nodeId],
          hasVideo: widget.isVideo && (_remoteRenderers[p.nodeId]?.srcObject != null),
          isMirror: false,
          isConnected: true,
        ),
    ];

    final totalCount = tiles.length;
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final crossAxisCount = isLandscape
        ? (tiles.length <= 2 ? 2 : (tiles.length <= 6 ? 3 : 5))
        : (tiles.length <= 2 ? 1 : (tiles.length <= 6 ? 2 : 3));
    final tileAspect = isLandscape
        ? (tiles.length <= 2 ? 1.45 : 1.35)
        : (tiles.length <= 2 ? 1.25 : 0.85);

    return Scaffold(
      backgroundColor: const Color(0xFF090F16),
      body: SafeArea(
        child: Column(
          children: [
            CallWaitingBanner(
              isArabic: widget.isArabic,
              allowHold: !widget.isVideo,
              onHoldAndAnswer: () {
                setState(() => _groupAudioOnHold = true);
                for (final t in _localStream?.getAudioTracks() ?? const []) {
                  t.enabled = false;
                }
                DirectCallEngine.instance.onAcceptWaitingWithHold?.call();
              },
              onEndAndAnswer: () {
                unawaited(_hangUpAndClose());
                DirectCallEngine.instance.onAcceptWaitingEndCurrent?.call();
              },
              onDecline: () => DirectCallEngine.instance.onDeclineWaiting?.call(),
            ),
            if (_groupAudioOnHold)
              GestureDetector(
                onTap: () {
                  setState(() => _groupAudioOnHold = false);
                  for (final t in _localStream?.getAudioTracks() ?? const []) {
                    t.enabled = !_muted;
                  }
                },
                child: Container(
                  width: double.infinity,
                  color: const Color(0xFF0284C7),
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                  child: Text(
                    tr('⏸ المكالمة الجماعية معلّقة — اضغط هنا للعودة إليها', '⏸ Group call on hold — tap to resume'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  const Icon(Icons.groups_rounded, color: Color(0xFF34D399), size: 24),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.groupName,
                          style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${_fmtDuration(_elapsedSec)} • $totalCount / $maxParticipants ${tr('متصلون', 'connected')}',
                          style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  if (!widget.isIncoming)
                    IconButton(
                      icon: const Icon(Icons.person_add_alt_1_rounded, color: Colors.white),
                      tooltip: tr('إضافة عضو للمكالمة', 'Add Member'),
                      onPressed: _showAddParticipantSheet,
                    ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: GridView.builder(
                  itemCount: tiles.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    childAspectRatio: tileAspect,
                  ),
                  itemBuilder: (_, i) => tiles[i],
                ),
              ),
            ),
            if (ringingPeers.isNotEmpty)
              SizedBox(
                height: 98,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  scrollDirection: Axis.horizontal,
                  itemCount: ringingPeers.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final rp = ringingPeers[i];
                    final hasF = rp.avatarPath.isNotEmpty && File(rp.avatarPath).existsSync();
                    final isJoinReq = _isCallHost && _incomingJoinRequestIds.contains(rp.nodeId);
                    return Container(
                      width: isJoinReq ? 156 : 108,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF131D29),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: isJoinReq ? const Color(0xFF34D399) : Colors.white12),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: const Color(0xFF1E293B),
                            backgroundImage: hasF ? FileImage(File(rp.avatarPath)) : null,
                            child: hasF ? null : Text(rp.name.isNotEmpty ? rp.name[0].toUpperCase() : '?', style: const TextStyle(color: Colors.white, fontSize: 11)),
                          ),
                          const SizedBox(height: 2),
                          Text(rp.name, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                          if (isJoinReq)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  InkWell(
                                    onTap: () {
                                      _incomingJoinRequestIds.remove(rp.nodeId);
                                      _acceptedJoinRequestIds.add(rp.nodeId);
                                      _connectedPeerIds.add(rp.nodeId);
                                      final allRoomMembers = [widget.myNodeId, ..._connectedPeerIds].toSet().toList();
                                      DirectDiagLog.instance.log('MESH_ACCEPT', 'Accepted ${rp.name}(${rp.nodeId}) room=$_effectiveRoomId members=$allRoomMembers');
                                      unawaited(widget.onSendToMember(rp, 'GRP_CALL_ACCEPT_JOIN', {
                                        'roomId': _effectiveRoomId,
                                        'groupId': widget.groupId,
                                        'participants': allRoomMembers,
                                        'sentMs': DateTime.now().millisecondsSinceEpoch,
                                      }));
                                      unawaited(widget.onSendToMember(rp, 'GRP_CALL_JOIN', {
                                        'roomId': _effectiveRoomId,
                                        'groupId': widget.groupId,
                                        'sentMs': DateTime.now().millisecondsSinceEpoch,
                                      }));
                                      for (final cid in _connectedPeerIds.toList()) {
                                        final cp = _activePeers[cid];
                                        if (cp != null && cid != rp.nodeId) {
                                          unawaited(widget.onSendToMember(cp, 'GRP_CALL_NEW_PEER', {
                                            'roomId': _effectiveRoomId,
                                            'groupId': widget.groupId,
                                            'newPeerId': rp.nodeId,
                                            'newPeerName': rp.name,
                                            'participants': allRoomMembers,
                                          }));
                                        }
                                      }
                                      unawaited(_createOfferForPeer(rp));
                                      if (mounted) setState(() {});
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(color: const Color(0xFF10B981), borderRadius: BorderRadius.circular(8)),
                                      child: Text(tr('قبول', 'Accept'), style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  InkWell(
                                    onTap: () {
                                      _incomingJoinRequestIds.remove(rp.nodeId);
                                      _activePeers.remove(rp.nodeId);
                                      unawaited(widget.onSendToMember(rp, 'GRP_CALL_LEAVE', {'roomId': _effectiveRoomId}));
                                      if (mounted) setState(() {});
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(8)),
                                      child: const Text('✕', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Text(_waitingHostApproval ? tr('بانتظار موافقة المدير...', 'Waiting for host...') : tr('يرنّ...', 'Ringing...'), style: const TextStyle(color: Colors.white54, fontSize: 10)),
                        ],
                      ),
                    );
                  },
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              child: !_answered && widget.isIncoming
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        FloatingActionButton.large(
                          heroTag: 'grp_decline',
                          backgroundColor: Colors.redAccent,
                          onPressed: _hangUpAndClose,
                          child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 32),
                        ),
                        FloatingActionButton.large(
                          heroTag: 'grp_accept',
                          backgroundColor: const Color(0xFF10B981),
                          onPressed: _acceptIncomingGroupCall,
                          child: Icon(widget.isVideo ? Icons.videocam_rounded : Icons.call_rounded, color: Colors.white, size: 32),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _callCtrlBtn(
                          icon: _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                          active: _muted,
                          onTap: () {
                            setState(() => _muted = !_muted);
                            _localStream?.getAudioTracks().forEach((t) => t.enabled = !_muted);
                          },
                        ),
                        if (widget.isVideo)
                          _callCtrlBtn(
                            icon: _camEnabled ? Icons.videocam_rounded : Icons.videocam_off_rounded,
                            active: !_camEnabled,
                            onTap: () {
                              setState(() => _camEnabled = !_camEnabled);
                              _localStream?.getVideoTracks().forEach((t) => t.enabled = _camEnabled);
                            },
                          ),
                        if (widget.isVideo)
                          _callCtrlBtn(
                            icon: Icons.cameraswitch_rounded,
                            active: false,
                            onTap: () async {
                              final tracks = _localStream?.getVideoTracks() ?? const [];
                              if (tracks.isNotEmpty) {
                                await Helper.switchCamera(tracks.first);
                                if (mounted) setState(() => _frontCam = !_frontCam);
                              }
                            },
                          ),
                        _callCtrlBtn(
                          icon: _speakerOn ? Icons.volume_up_rounded : Icons.hearing_rounded,
                          active: _speakerOn,
                          onTap: () async {
                            setState(() => _speakerOn = !_speakerOn);
                            await Helper.setSpeakerphoneOn(_speakerOn);
                          },
                        ),
                        FloatingActionButton(
                          heroTag: 'grp_hangup',
                          backgroundColor: Colors.redAccent,
                          onPressed: _hangUpAndClose,
                          child: const Icon(Icons.call_end_rounded, color: Colors.white),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _callCtrlBtn({required IconData icon, required bool active, required VoidCallback onTap}) {
    return InkWell(
      borderRadius: BorderRadius.circular(28),
      onTap: onTap,
      child: Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: active ? Colors.white24 : Colors.white10,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 24),
      ),
    );
  }

  Widget _buildParticipantTile({
    required String name,
    required String avatarPath,
    required RTCVideoRenderer? renderer,
    required bool hasVideo,
    required bool isMirror,
    required bool isConnected,
  }) {
    final hasFile = avatarPath.isNotEmpty && File(avatarPath).existsSync();
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF131D29),
          border: Border.all(
            color: isConnected ? const Color(0xFF10B981).withValues(alpha: 0.55) : Colors.white12,
            width: 1.4,
          ),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasVideo && renderer != null)
              RTCVideoView(
                renderer,
                mirror: isMirror,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
              )
            else
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: const Color(0xFF1E293B),
                      backgroundImage: hasFile ? FileImage(File(avatarPath)) : null,
                      child: hasFile
                          ? null
                          : Text(
                              name.isNotEmpty ? name[0].toUpperCase() : '?',
                              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                            ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isConnected ? tr('متصل', 'Connected') : tr('يرنّ...', 'Ringing...'),
                      style: TextStyle(
                        color: isConnected ? const Color(0xFF34D399) : Colors.white54,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  name,
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
