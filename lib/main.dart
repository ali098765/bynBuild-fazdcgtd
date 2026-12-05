import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const LiveDubbingApp());
}

class AppConfig {
  String apiKey;
  String dialect;
  String voiceGender;
  String outputMode;
  bool showOriginal;
  double dubVolume;
  double origVolume;
  bool muteDub;
  bool muteOrig;
  bool duckOrigOnSpeak;
  double speechRate;
  bool whisperBoost;
  bool autoReconnect;
  String themeMode;
  int maxHistoryItems;
  bool autoClearHistory;
  String fontFamily;
  double fontSize;
  int textColorValue;
  int bgColorValue;
  double textOpacity;
  double bgOpacity;
  bool strokeShadow;
  int maxLines;
  bool locked;
  bool autoHide;
  String activePreset;

  AppConfig({
    this.apiKey = '',
    this.dialect = 'iraqi',
    this.voiceGender = 'female',
    this.outputMode = 'both',
    this.showOriginal = true,
    this.dubVolume = 1.0,
    this.origVolume = 0.7,
    this.muteDub = false,
    this.muteOrig = false,
    this.duckOrigOnSpeak = true,
    this.speechRate = 0.56,
    this.whisperBoost = true,
    this.autoReconnect = true,
    this.themeMode = 'dark',
    this.maxHistoryItems = 120,
    this.autoClearHistory = false,
    this.fontFamily = 'sans-serif',
    this.fontSize = 18.0,
    this.textColorValue = 0xFFFFFFFF,
    this.bgColorValue = 0xFF111318,
    this.textOpacity = 1.0,
    this.bgOpacity = 0.82,
    this.strokeShadow = true,
    this.maxLines = 2,
    this.locked = false,
    this.autoHide = false,
    this.activePreset = 'يوتيوب',
  });

  AppConfig copy() => AppConfig.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'apiKey': apiKey,
        'dialect': dialect,
        'voiceGender': voiceGender,
        'outputMode': outputMode,
        'showOriginal': showOriginal,
        'dubVolume': dubVolume,
        'origVolume': origVolume,
        'muteDub': muteDub,
        'muteOrig': muteOrig,
        'duckOrigOnSpeak': duckOrigOnSpeak,
        'speechRate': speechRate,
        'whisperBoost': whisperBoost,
        'autoReconnect': autoReconnect,
        'themeMode': themeMode,
        'maxHistoryItems': maxHistoryItems,
        'autoClearHistory': autoClearHistory,
        'fontFamily': fontFamily,
        'fontSize': fontSize,
        'textColorValue': textColorValue,
        'bgColorValue': bgColorValue,
        'textOpacity': textOpacity,
        'bgOpacity': bgOpacity,
        'strokeShadow': strokeShadow,
        'maxLines': maxLines,
        'locked': locked,
        'autoHide': autoHide,
        'activePreset': activePreset,
      };

  factory AppConfig.fromJson(Map<String, dynamic> m) => AppConfig(
        apiKey: m['apiKey'] ?? '',
        dialect: m['dialect'] == 'msa' ? 'msa' : 'iraqi',
        voiceGender: m['voiceGender'] == 'male' ? 'male' : 'female',
        outputMode: m['outputMode'] ?? 'both',
        showOriginal: m['showOriginal'] ?? true,
        dubVolume: (m['dubVolume'] ?? 1.0).toDouble(),
        origVolume: (m['origVolume'] ?? 0.7).toDouble(),
        muteDub: m['muteDub'] ?? false,
        muteOrig: m['muteOrig'] ?? false,
        duckOrigOnSpeak: m['duckOrigOnSpeak'] ?? true,
        speechRate: (m['speechRate'] ?? 0.56).toDouble(),
        whisperBoost: m['whisperBoost'] ?? true,
        autoReconnect: m['autoReconnect'] ?? true,
        themeMode: m['themeMode'] ?? 'dark',
        maxHistoryItems: m['maxHistoryItems'] ?? 120,
        autoClearHistory: m['autoClearHistory'] ?? false,
        fontFamily: m['fontFamily'] ?? 'sans-serif',
        fontSize: (m['fontSize'] ?? 18.0).toDouble(),
        textColorValue: m['textColorValue'] ?? 0xFFFFFFFF,
        bgColorValue: m['bgColorValue'] ?? 0xFF111318,
        textOpacity: (m['textOpacity'] ?? 1.0).toDouble(),
        bgOpacity: (m['bgOpacity'] ?? 0.82).toDouble(),
        strokeShadow: m['strokeShadow'] ?? true,
        maxLines: m['maxLines'] ?? 2,
        locked: m['locked'] ?? false,
        autoHide: m['autoHide'] ?? false,
        activePreset: m['activePreset'] ?? 'يوتيوب',
      );
}

class TranscriptEntry {
  final String time;
  final String original;
  final String translated;
  final String dialectLabel;

  TranscriptEntry({
    required this.time,
    required this.original,
    required this.translated,
    required this.dialectLabel,
  });

  Map<String, dynamic> toJson() => {
        'time': time,
        'original': original,
        'translated': translated,
        'dialectLabel': dialectLabel,
      };

  factory TranscriptEntry.fromJson(Map<String, dynamic> m) => TranscriptEntry(
        time: m['time'] ?? '',
        original: m['original'] ?? '',
        translated: m['translated'] ?? '',
        dialectLabel: m['dialectLabel'] ?? 'عراقي',
      );
}

class LiveDubbingApp extends StatefulWidget {
  const LiveDubbingApp({super.key});

  @override
  State<LiveDubbingApp> createState() => _LiveDubbingAppState();
}

class _LiveDubbingAppState extends State<LiveDubbingApp> {
  static const _nativeChannel = MethodChannel('com.iraqdub.live/native');
  final FlutterTts _tts = FlutterTts();

  AppConfig _config = AppConfig();
  List<TranscriptEntry> _history = [];
  Map<String, AppConfig> _presets = {};

  bool _isRunning = false;
  bool _isTestingKey = false;
  bool _hideOverlayText = false;
  bool _processingAudio = false;
  String _connectionStatus = 'جاهز';
  String _latencyLabel = 'فوري';
  String _liveTranslated = '';
  String _liveOriginal = '';
  String _lastAlert = '';

  @override
  void initState() {
    super.initState();
    _setupNativeCallbacks();
    _initTts();
    _loadPersistedData();
  }

  void _setupNativeCallbacks() {
    _nativeChannel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onOverlayToggleRun':
          if (_isRunning) {
            await _pauseOrStopDubbing(stopService: false);
          } else {
            await _startDubbing();
          }
          break;
        case 'onOverlayToggleMute':
          setState(() => _config.muteDub = !_config.muteDub);
          await _applyTtsSettings();
          await _savePersistedData();
          await _syncOverlay();
          break;
        case 'onOverlayToggleHide':
          setState(() => _hideOverlayText = !_hideOverlayText);
          await _syncOverlay();
          break;
        case 'onOverlaySwitchDialect':
          setState(() {
            _config.dialect = _config.dialect == 'iraqi' ? 'msa' : 'iraqi';
          });
          await _savePersistedData();
          await _syncOverlay();
          break;
        case 'onOverlayStopAll':
          await _pauseOrStopDubbing(stopService: true);
          break;
        case 'onCapturedAudioChunk':
          if (!_isRunning || _processingAudio) return;
          final args = Map<String, dynamic>.from(call.arguments as Map);
          final b64 = args['data'] as String? ?? '';
          final mime = args['mimeType'] as String? ?? 'audio/wav';
          if (b64.isNotEmpty) {
            await _processLiveAudioChunk(b64, mime);
          }
          break;
      }
    });
  }

  Future<void> _initTts() async {
    try {
      await _tts.setLanguage('ar');
      await _tts.setSpeechRate(_config.speechRate);
      await _tts.setVolume(_config.muteDub ? 0.0 : _config.dubVolume);
    } catch (_) {}
  }

  Future<void> _loadPersistedData() async {
    final prefs = await SharedPreferences.getInstance();
    final rawCfg = prefs.getString('app_config');
    final rawHist = prefs.getString('transcript_history');
    final rawPresets = prefs.getString('overlay_presets');

    setState(() {
      if (rawCfg != null) {
        _config = AppConfig.fromJson(jsonDecode(rawCfg));
      }
      if (rawHist != null) {
        final list = jsonDecode(rawHist) as List<dynamic>;
        _history = list.map((e) => TranscriptEntry.fromJson(e)).toList();
      }
      if (rawPresets != null) {
        final map = jsonDecode(rawPresets) as Map<String, dynamic>;
        _presets = map.map((k, v) => MapEntry(k, AppConfig.fromJson(v)));
      }
      if (!_presets.containsKey('يوتيوب')) {
        final p1 = _config.copy()
          ..activePreset = 'يوتيوب'
          ..maxLines = 2
          ..bgOpacity = 0.80
          ..fontSize = 18;
        final p2 = _config.copy()
          ..activePreset = 'فيلم'
          ..maxLines = 3
          ..bgOpacity = 0.65
          ..fontSize = 20
          ..strokeShadow = true;
        _presets['يوتيوب'] = p1;
        _presets['فيلم'] = p2;
      }
    });
    await _applyTtsSettings();
  }

  Future<void> _savePersistedData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_config', jsonEncode(_config.toJson()));
    await prefs.setString('transcript_history', jsonEncode(_history.map((e) => e.toJson()).toList()));
    await prefs.setString('overlay_presets', jsonEncode(_presets.map((k, v) => MapEntry(k, v.toJson()))));
  }

  Future<void> _applyTtsSettings() async {
    try {
      await _tts.setLanguage('ar');
      await _tts.setSpeechRate(_config.speechRate);
      final vol = (_config.muteDub || _config.outputMode == 'text_only') ? 0.0 : _config.dubVolume;
      await _tts.setVolume(vol);
      await _tts.setPitch(_config.voiceGender == 'female' ? 1.15 : 0.88);
    } catch (_) {}
  }

  Future<bool> _hasInternet() async {
    try {
      final res = await InternetAddress.lookup('generativelanguage.googleapis.com')
          .timeout(const Duration(seconds: 4));
      return res.isNotEmpty && res.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<String> _testGeminiKey(String key) async {
    if (key.trim().isEmpty) {
      return 'يرجى إدخال مفتاح Gemini API أولاً.';
    }
    if (!await _hasInternet()) {
      return 'لا يوجد اتصال بالإنترنت حالياً.';
    }
    try {
      final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${key.trim()}',
      );
      final resp = await http
          .post(
            url,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': 'قل: جاهز'}
                  ]
                }
              ]
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        return 'OK';
      } else if (resp.statusCode == 400 || resp.statusCode == 403) {
        return 'مفتاح Gemini API غير صالح أو مقيّد.';
      } else if (resp.statusCode == 429) {
        return 'تم تجاوز حد الاستخدام (Quota) للمفتاح.';
      } else {
        return 'فشل التحقق من المفتاح (رمز ${resp.statusCode}).';
      }
    } catch (_) {
      return 'تعذر الاتصال بخدمة Gemini: تحقق من الشبكة.';
    }
  }

  Future<void> _processLiveAudioChunk(String base64Audio, String mimeType) async {
    _processingAudio = true;
    final stopwatch = Stopwatch()..start();

    if (_config.apiKey.trim().isEmpty) {
      _handleError('المفتاح مفقود: أضف مفتاح Gemini API في الإعدادات.');
      _processingAudio = false;
      return;
    }
    if (!await _hasInternet()) {
      _handleError('انقطع الإنترنت: تعذر إرسال الصوت للترجمة.');
      _processingAudio = false;
      return;
    }

    final dialectDesc = _config.dialect == 'iraqi'
        ? 'العراقية اليومية الواضحة والمفهومة'
        : 'العربية الفصحى السليمة والمباشرة';

    final prompt =
        'استمع إلى هذا المقطع الصوتي بأي لغة كانت، اكتشف اللغة تلقائياً، وأعد النتيجة بصيغة JSON فقط بدون أي علامات إضافية بالشكل التالي: {"original":"النص الأصلي المنطوق كما هو","translated":"الترجمة الفورية باللهجة $dialectDesc"}. إذا كان الصوت صمتاً أو ضوضاء بلا كلام أعد {"original":"","translated":""}.';

    try {
      final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${_config.apiKey.trim()}',
      );
      final resp = await http
          .post(
            url,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': prompt},
                    {
                      'inline_data': {
                        'mime_type': mimeType,
                        'data': base64Audio,
                      }
                    }
                  ]
                }
              ],
              'generationConfig': {
                'responseMimeType': 'application/json',
              }
            }),
          )
          .timeout(const Duration(seconds: 15));

      stopwatch.stop();
      final ms = stopwatch.elapsedMilliseconds;
      if (mounted) {
        setState(() {
          _latencyLabel = ms < 1500 ? 'فوري (${ms}ms)' : 'تأخير (${ms}ms)';
        });
      }

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final candidates = data['candidates'] as List<dynamic>?;
        final parts = candidates?.first?['content']?['parts'] as List<dynamic>?;
        final rawText = (parts?.first?['text'] as String?)?.trim() ?? '';

        if (rawText.isNotEmpty) {
          final parsed = jsonDecode(rawText) as Map<String, dynamic>;
          final orig = (parsed['original'] as String? ?? '').trim();
          final trans = (parsed['translated'] as String? ?? '').trim();

          if (mounted) {
            setState(() {
              _connectionStatus = 'متصل';
              _lastAlert = '';
            });
          }

          if (trans.isNotEmpty && _isRunning) {
            final now = DateTime.now();
            final timeStr =
                '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

            setState(() {
              _liveOriginal = orig;
              _liveTranslated = trans;
              _history.insert(
                0,
                TranscriptEntry(
                  time: timeStr,
                  original: orig,
                  translated: trans,
                  dialectLabel: _config.dialect == 'iraqi' ? 'عراقية' : 'فصحى',
                ),
              );
              if (_config.autoClearHistory && _history.length > _config.maxHistoryItems) {
                _history = _history.take(_config.maxHistoryItems).toList();
              }
            });

            await _savePersistedData();
            await _syncOverlay();

            if (_config.outputMode != 'text_only' && !_config.muteDub) {
              if (_config.duckOrigOnSpeak) {
                await _syncNativeAudioVolumes(duckNow: true);
              }
              try {
                await _tts.speak(trans);
              } catch (_) {}
              if (_config.duckOrigOnSpeak) {
                Future.delayed(const Duration(seconds: 2), () {
                  _syncNativeAudioVolumes(duckNow: false);
                });
              }
            }
          }
        }
      } else if (resp.statusCode == 400 || resp.statusCode == 403) {
        _handleError('مفتاح Gemini API غير صحيح.');
      } else if (resp.statusCode == 429) {
        _handleError('انتهى حد الاستخدام (Quota) على مفتاح Gemini.');
      } else {
        _handleError('خطأ من الخادم (${resp.statusCode}).');
      }
    } catch (_) {
      stopwatch.stop();
      _handleError('انقطاع الاتصال أثناء الترجمة.');
    } finally {
      _processingAudio = false;
    }
  }

  void _handleError(String message) {
    if (!mounted) return;
    setState(() {
      _lastAlert = message;
      _connectionStatus = _config.autoReconnect ? 'يعيد الاتصال' : 'منقطع';
    });
    _syncOverlay(forceShow: true);
    if (_config.autoReconnect && _isRunning) {
      Future.delayed(const Duration(seconds: 3), () {
        if (_isRunning && mounted) {
          setState(() => _connectionStatus = 'متصل');
          _syncOverlay();
        }
      });
    }
  }

  Future<void> _startDubbing() async {
    if (_config.apiKey.trim().isEmpty) {
      _showSnack('أدخل مفتاح Gemini API أولاً من تبويب الإعدادات.');
      return;
    }
    try {
      final audioOk = await _nativeChannel.invokeMethod<bool>('requestAudioPermissions') ?? false;
      if (!audioOk) {
        _showSnack('يرجى السماح بصلاحية الصوت/الإشعارات لالتقاط الصوت.');
        return;
      }
      final canOverlay = await _nativeChannel.invokeMethod<bool>('canDrawOverlays') ?? false;
      if (!canOverlay) {
        await _nativeChannel.invokeMethod('requestOverlayPermission');
        _showSnack('فعّل صلاحية العرض فوق التطبيقات ثم أعد المحاولة.');
        return;
      }
      await _nativeChannel.invokeMethod<bool>('requestMediaProjection');
    } catch (_) {}

    await _applyTtsSettings();
    await _syncNativeAudioVolumes();

    setState(() {
      _isRunning = true;
      _connectionStatus = 'متصل';
      _lastAlert = '';
    });
    await _syncOverlay();
  }

  Future<void> _pauseOrStopDubbing({bool stopService = false}) async {
    try {
      await _tts.stop();
    } catch (_) {}
    await _syncNativeAudioVolumes(duckNow: false);

    if (mounted) {
      setState(() {
        _isRunning = false;
        _connectionStatus = stopService ? 'جاهز' : 'متوقف مؤقتاً';
      });
    }

    if (stopService) {
      try {
        await _nativeChannel.invokeMethod('stopOverlayService');
      } catch (_) {}
    } else {
      await _syncOverlay();
    }
  }

  Future<void> _syncNativeAudioVolumes({bool duckNow = false}) async {
    try {
      await _nativeChannel.invokeMethod('setAudioVolumes', {
        'duckOriginal': duckNow && !_config.muteOrig,
        'muteOriginal': _config.muteOrig,
        'originalVol': _config.origVolume,
      });
    } catch (_) {}
  }

  Future<void> _syncOverlay({bool forceShow = false}) async {
    final textColorWithAlpha = Color(_config.textColorValue)
        .withValues(alpha: _config.textOpacity.clamp(0.1, 1.0))
        .toARGB32();
    final bgColorWithAlpha = Color(_config.bgColorValue)
        .withValues(alpha: _config.bgOpacity.clamp(0.05, 1.0))
        .toARGB32();

    final displayText = _lastAlert.isNotEmpty
        ? _lastAlert
        : (_config.outputMode == 'audio_only' ? '' : _liveTranslated);

    try {
      await _nativeChannel.invokeMethod('startOverlayService', {
        'text': displayText,
        'original': _liveOriginal,
        'status': _connectionStatus,
        'latency': _latencyLabel,
        'isRunning': _isRunning,
        'isMuted': _config.muteDub,
        'hideSubtitle': forceShow ? false : _hideOverlayText,
        'showOriginal': _config.showOriginal,
        'dialect': _config.dialect,
        'fontSize': _config.fontSize,
        'textColor': textColorWithAlpha,
        'bgColor': bgColorWithAlpha,
        'strokeShadow': _config.strokeShadow,
        'maxLines': _config.maxLines,
        'locked': _config.locked,
        'autoHide': _config.autoHide,
        'whisperBoost': _config.whisperBoost,
      });
    } catch (_) {}
  }

  Future<void> _exportHistoryTxt() async {
    if (_history.isEmpty) {
      _showSnack('سجل الترجمة فارغ.');
      return;
    }
    final buf = StringBuffer();
    for (final item in _history.reversed) {
      buf.writeln('[${item.time}] (${item.dialectLabel}) ${item.translated}');
      if (_config.showOriginal && item.original.isNotEmpty) {
        buf.writeln('   الأصل: ${item.original}');
      }
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/dubbing_transcript_${DateTime.now().millisecondsSinceEpoch}.txt');
    await file.writeAsString(buf.toString(), encoding: utf8);
    await Share.shareXFiles([XFile(file.path)], text: 'سجل الترجمة الفورية');
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  ThemeMode _resolveThemeMode() {
    switch (_config.themeMode) {
      case 'light':
        return ThemeMode.light;
      case 'system':
        return ThemeMode.system;
      default:
        return ThemeMode.dark;
    }
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'دبلجة فورية',
      debugShowCheckedModeBanner: false,
      themeMode: _resolveThemeMode(),
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.teal,
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.teal,
        brightness: Brightness.dark,
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: _HomeShell(
          config: _config,
          history: _history,
          presets: _presets.keys.toList(),
          isRunning: _isRunning,
          isTestingKey: _isTestingKey,
          connectionStatus: _connectionStatus,
          latencyLabel: _latencyLabel,
          liveTranslated: _liveTranslated,
          liveOriginal: _liveOriginal,
          lastAlert: _lastAlert,
          onStart: _startDubbing,
          onPause: () => _pauseOrStopDubbing(stopService: false),
          onStopService: () => _pauseOrStopDubbing(stopService: true),
          onUpdateConfig: (updater) async {
            setState(() => updater(_config));
            await _applyTtsSettings();
            await _syncNativeAudioVolumes();
            await _savePersistedData();
            await _syncOverlay();
          },
          onSelectPreset: (name) async {
            final p = _presets[name];
            if (p != null) {
              final next = p.copy()..apiKey = _config.apiKey;
              setState(() => _config = next);
              await _savePersistedData();
              await _syncOverlay();
            }
          },
          onSavePreset: (name) async {
            setState(() {
              _presets[name] = _config.copy()..activePreset = name;
              _config.activePreset = name;
            });
            await _savePersistedData();
            _showSnack('تم حفظ الملف الجاهز: $name');
          },
          onTestKey: () async {
            setState(() => _isTestingKey = true);
            final res = await _testGeminiKey(_config.apiKey);
            setState(() => _isTestingKey = false);
            _showSnack(res == 'OK' ? 'المفتاح شغال وصالح للاستخدام ✅' : res);
          },
          onResetDefaults: () async {
            final keepKey = _config.apiKey;
            setState(() => _config = AppConfig(apiKey: keepKey));
            await _applyTtsSettings();
            await _savePersistedData();
            await _syncOverlay();
            _showSnack('تمت استعادة الإعدادات الافتراضية.');
          },
          onClearHistory: () async {
            setState(() => _history.clear());
            await _savePersistedData();
            _showSnack('تم مسح سجل الجلسة.');
          },
          onExportHistory: _exportHistoryTxt,
          onCopyText: (txt) {
            Clipboard.setData(ClipboardData(text: txt));
            _showSnack('تم النسخ إلى الحافظة.');
          },
          onShareText: (txt) {
            Share.share(txt);
          },
        ),
      ),
    );
  }
}

class _HomeShell extends StatefulWidget {
  final AppConfig config;
  final List<TranscriptEntry> history;
  final List<String> presets;
  final bool isRunning;
  final bool isTestingKey;
  final String connectionStatus;
  final String latencyLabel;
  final String liveTranslated;
  final String liveOriginal;
  final String lastAlert;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onStopService;
  final Future<void> Function(void Function(AppConfig)) onUpdateConfig;
  final Future<void> Function(String) onSelectPreset;
  final Future<void> Function(String) onSavePreset;
  final Future<void> Function() onTestKey;
  final Future<void> Function() onResetDefaults;
  final Future<void> Function() onClearHistory;
  final Future<void> Function() onExportHistory;
  final void Function(String) onCopyText;
  final void Function(String) onShareText;

  const _HomeShell({
    required this.config,
    required this.history,
    required this.presets,
    required this.isRunning,
    required this.isTestingKey,
    required this.connectionStatus,
    required this.latencyLabel,
    required this.liveTranslated,
    required this.liveOriginal,
    required this.lastAlert,
    required this.onStart,
    required this.onPause,
    required this.onStopService,
    required this.onUpdateConfig,
    required this.onSelectPreset,
    required this.onSavePreset,
    required this.onTestKey,
    required this.onResetDefaults,
    required this.onClearHistory,
    required this.onExportHistory,
    required this.onCopyText,
    required this.onShareText,
  });

  @override
  State<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<_HomeShell> {
  int _tab = 0;
  late final TextEditingController _keyCtrl;
  final TextEditingController _presetNameCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _keyCtrl = TextEditingController(text: widget.config.apiKey);
  }

  @override
  void didUpdateWidget(covariant _HomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_keyCtrl.text != widget.config.apiKey && widget.config.apiKey != oldWidget.config.apiKey) {
      _keyCtrl.text = widget.config.apiKey;
    }
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    _presetNameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildLiveTab(),
      _buildOverlayTab(),
      _buildHistoryTab(),
      _buildSettingsTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('دبلجة فورية'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Chip(
              label: Text('${widget.connectionStatus} • ${widget.latencyLabel}'),
            ),
          ),
        ],
      ),
      body: pages[_tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.graphic_eq), label: 'الدبلجة'),
          NavigationDestination(icon: Icon(Icons.picture_in_picture_alt), label: 'الويدجت'),
          NavigationDestination(icon: Icon(Icons.history), label: 'السجل'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'الإعدادات'),
        ],
      ),
    );
  }

  Widget _buildLiveTab() {
    final c = widget.config;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (widget.lastAlert.isNotEmpty)
          Card(
            color: Colors.red.withValues(alpha: 0.18),
            child: ListTile(
              leading: const Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
              title: Text(widget.lastAlert),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('لهجة الترجمة العربية (المصدر تلقائي)', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'iraqi', label: Text('عراقية')),
                    ButtonSegment(value: 'msa', label: Text('فصحى')),
                  ],
                  selected: {c.dialect},
                  onSelectionChanged: (s) => widget.onUpdateConfig((cfg) => cfg.dialect = s.first),
                ),
                const SizedBox(height: 12),
                const Text('وضع الإخراج', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'both', label: Text('صوت + نص')),
                    ButtonSegment(value: 'audio_only', label: Text('صوت فقط')),
                    ButtonSegment(value: 'text_only', label: Text('نص فقط')),
                  ],
                  selected: {c.outputMode},
                  onSelectionChanged: (s) => widget.onUpdateConfig((cfg) => cfg.outputMode = s.first),
                ),
                SwitchListTile(
                  title: const Text('إظهار النص الأصلي مع المترجم'),
                  value: c.showOriginal,
                  onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.showOriginal = v),
                ),
                SwitchListTile(
                  title: const Text('خفض صوت الفيديو تلقائياً وقت الدبلجة'),
                  value: c.duckOrigOnSpeak,
                  onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.duckOrigOnSpeak = v),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('مستوى الصوت وكتم القنوات', style: TextStyle(fontWeight: FontWeight.bold)),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('صوت الدبلجة: ${(c.dubVolume * 100).round()}%'),
                          Slider(
                            value: c.dubVolume,
                            onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.dubVolume = v),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      icon: Icon(c.muteDub ? Icons.volume_off : Icons.volume_up),
                      tooltip: 'كتم الدبلجة',
                      onPressed: () => widget.onUpdateConfig((cfg) => cfg.muteDub = !cfg.muteDub),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('الصوت الأصلي: ${(c.origVolume * 100).round()}%'),
                          Slider(
                            value: c.origVolume,
                            onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.origVolume = v),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      icon: Icon(c.muteOrig ? Icons.music_off : Icons.music_note),
                      tooltip: 'كتم الأصلي',
                      onPressed: () => widget.onUpdateConfig((cfg) => cfg.muteOrig = !cfg.muteOrig),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('البث المباشر وآخر ترجمة', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (c.showOriginal && widget.liveOriginal.isNotEmpty)
                  Text('الأصل: ${widget.liveOriginal}', style: const TextStyle(color: Colors.grey)),
                const SizedBox(height: 4),
                Text(
                  widget.liveTranslated.isEmpty ? 'لم تبدأ الدبلجة بعد.' : widget.liveTranslated,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.copy, size: 16),
                      label: const Text('نسخ آخر جملة'),
                      onPressed: widget.liveTranslated.isEmpty
                          ? null
                          : () => widget.onCopyText(widget.liveTranslated),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.share, size: 16),
                      label: const Text('مشاركة'),
                      onPressed: widget.liveTranslated.isEmpty
                          ? null
                          : () => widget.onShareText(widget.liveTranslated),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: widget.isRunning ? widget.onPause : widget.onStart,
                icon: Icon(widget.isRunning ? Icons.pause : Icons.play_arrow),
                label: Text(widget.isRunning ? 'إيقاف مؤقت' : 'تشغيل الدبلجة'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: widget.onStopService,
              icon: const Icon(Icons.stop),
              label: const Text('إيقاف الكل'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildOverlayTab() {
    final c = widget.config;
    final previewTextColor = Color(c.textColorValue).withValues(alpha: c.textOpacity.clamp(0.1, 1.0));
    final previewBgColor = Color(c.bgColorValue).withValues(alpha: c.bgOpacity.clamp(0.05, 1.0));

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text('معاينة مباشرة للويدجت العائم', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: previewBgColor,
            borderRadius: BorderRadius.circular(14),
            border: c.strokeShadow ? Border.all(color: Colors.white24) : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.connectionStatus} • ${widget.latencyLabel}',
                style: const TextStyle(fontSize: 11, color: Colors.cyanAccent),
              ),
              if (c.showOriginal)
                Text(
                  widget.liveOriginal.isEmpty ? 'Live sample sentence...' : widget.liveOriginal,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              const SizedBox(height: 4),
              Text(
                widget.liveTranslated.isEmpty ? 'هاي ترجمة فورية تجريبية للعرض المباشر.' : widget.liveTranslated,
                maxLines: c.maxLines,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: c.fontFamily,
                  fontSize: c.fontSize,
                  fontWeight: FontWeight.bold,
                  color: previewTextColor,
                  shadows: c.strokeShadow
                      ? const [Shadow(blurRadius: 6, color: Colors.black, offset: Offset(2, 2))]
                      : null,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('الملفات الجاهزة للويدجت', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: widget.presets
                      .map((name) => ChoiceChip(
                            label: Text(name),
                            selected: c.activePreset == name,
                            onSelected: (_) => widget.onSelectPreset(name),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _presetNameCtrl,
                        decoration: const InputDecoration(hintText: 'اسم ملف جديد (مثلاً: مباراة)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: () {
                        final n = _presetNameCtrl.text.trim();
                        if (n.isNotEmpty) {
                          widget.onSavePreset(n);
                          _presetNameCtrl.clear();
                        }
                      },
                      child: const Text('حفظ الشكل'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('حجم الخط: ${c.fontSize.round()}'),
                Slider(
                  min: 12,
                  max: 30,
                  value: c.fontSize,
                  onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.fontSize = v),
                ),
                Text('شفافية النص: ${(c.textOpacity * 100).round()}%'),
                Slider(
                  min: 0.2,
                  max: 1.0,
                  value: c.textOpacity,
                  onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.textOpacity = v),
                ),
                Text('شفافية الخلفية: ${(c.bgOpacity * 100).round()}%'),
                Slider(
                  min: 0.1,
                  max: 1.0,
                  value: c.bgOpacity,
                  onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.bgOpacity = v),
                ),
                const Text('عدد الأسطر المعروضة'),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 1, label: Text('1 سطر')),
                    ButtonSegment(value: 2, label: Text('2 أسطر')),
                    ButtonSegment(value: 3, label: Text('3 أسطر')),
                  ],
                  selected: {c.maxLines},
                  onSelectionChanged: (s) => widget.onUpdateConfig((cfg) => cfg.maxLines = s.first),
                ),
                const SizedBox(height: 8),
                const Text('نوع الخط ولون النص والخلفية'),
                DropdownButton<String>(
                  isExpanded: true,
                  value: c.fontFamily,
                  items: const [
                    DropdownMenuItem(value: 'sans-serif', child: Text('Sans Serif')),
                    DropdownMenuItem(value: 'serif', child: Text('Serif')),
                    DropdownMenuItem(value: 'monospace', child: Text('Monospace')),
                  ],
                  onChanged: (v) {
                    if (v != null) widget.onUpdateConfig((cfg) => cfg.fontFamily = v);
                  },
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    _colorDot(Colors.white, c.textColorValue == 0xFFFFFFFF,
                        () => widget.onUpdateConfig((cfg) => cfg.textColorValue = 0xFFFFFFFF)),
                    _colorDot(Colors.amber, c.textColorValue == 0xFFFFC107,
                        () => widget.onUpdateConfig((cfg) => cfg.textColorValue = 0xFFFFC107)),
                    _colorDot(Colors.cyanAccent, c.textColorValue == 0xFF18FFFF,
                        () => widget.onUpdateConfig((cfg) => cfg.textColorValue = 0xFF18FFFF)),
                    _colorDot(Colors.black87, c.bgColorValue == 0xDD000000,
                        () => widget.onUpdateConfig((cfg) => cfg.bgColorValue = 0xDD000000)),
                    _colorDot(const Color(0xFF111318), c.bgColorValue == 0xFF111318,
                        () => widget.onUpdateConfig((cfg) => cfg.bgColorValue = 0xFF111318)),
                  ],
                ),
                SwitchListTile(
                  title: const Text('إطار وظل واضح فوق الفيديو'),
                  value: c.strokeShadow,
                  onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.strokeShadow = v),
                ),
                SwitchListTile(
                  title: const Text('قفل موقع الويدجت (منع السحب بالخطأ)'),
                  value: c.locked,
                  onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.locked = v),
                ),
                SwitchListTile(
                  title: const Text('إخفاء الويدجت مؤقتاً عند اللمس'),
                  value: c.autoHide,
                  onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.autoHide = v),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _colorDot(Color color, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: CircleAvatar(
        radius: 16,
        backgroundColor: color,
        child: selected ? const Icon(Icons.check, color: Colors.greenAccent, size: 18) : null,
      ),
    );
  }

  Widget _buildHistoryTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Wrap(
            spacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: widget.history.isEmpty
                    ? null
                    : () {
                        final all = widget.history
                            .map((e) => '[${e.time}] ${e.translated}')
                            .join('
');
                        widget.onCopyText(all);
                      },
                icon: const Icon(Icons.copy_all),
                label: const Text('نسخ الكل'),
              ),
              FilledButton.tonalIcon(
                onPressed: widget.onExportHistory,
                icon: const Icon(Icons.download),
                label: const Text('تصدير TXT'),
              ),
              OutlinedButton.icon(
                onPressed: widget.history.isEmpty ? null : widget.onClearHistory,
                icon: const Icon(Icons.delete_outline),
                label: const Text('مسح السجل'),
              ),
            ],
          ),
        ),
        Expanded(
          child: widget.history.isEmpty
              ? const Center(child: Text('لا يوجد سجل ترجمة بعد.'))
              : ListView.builder(
                  itemCount: widget.history.length,
                  itemBuilder: (_, i) {
                    final item = widget.history[i];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: ListTile(
                        title: Text(item.translated),
                        subtitle: Text(
                          widget.config.showOriginal
                              ? '${item.time} • ${item.dialectLabel}
${item.original}'
                              : '${item.time} • ${item.dialectLabel}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.copy),
                          onPressed: () => widget.onCopyText(item.translated),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSettingsTab() {
    final c = widget.config;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('مفتاح Gemini API', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextField(
                  controller: _keyCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'أدخل مفتاح Gemini API',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.apiKey = v.trim()),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: widget.isTestingKey ? null : widget.onTestKey,
                  icon: widget.isTestingKey
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.verified_user),
                  label: Text(widget.isTestingKey ? 'جاري الفحص...' : 'اختبار المفتاح'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('صوت المترجم وسرعة النطق', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'female', label: Text('صوت نسائي')),
                    ButtonSegment(value: 'male', label: Text('صوت رجالي')),
                  ],
                  selected: {c.voiceGender},
                  onSelectionChanged: (s) => widget.onUpdateConfig((cfg) => cfg.voiceGender = s.first),
                ),
                const SizedBox(height: 10),
                Text('سرعة الدبلجة: ${c.speechRate.toStringAsFixed(2)}'),
                Slider(
                  min: 0.40,
                  max: 0.85,
                  value: c.speechRate,
                  onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.speechRate = v),
                ),
                SwitchListTile(
                  title: const Text('رفع حساسية الجمل الهادئة والهمس'),
                  value: c.whisperBoost,
                  onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.whisperBoost = v),
                ),
                SwitchListTile(
                  title: const Text('إعادة اتصال تلقائية عند الانقطاع'),
                  value: c.autoReconnect,
                  onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.autoReconnect = v),
                ),
                SwitchListTile(
                  title: const Text('تحديد حجم السجل ومسح الزائد تلقائياً'),
                  value: c.autoClearHistory,
                  onChanged: (v) => widget.onUpdateConfig((cfg) => cfg.autoClearHistory = v),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('مظهر التطبيق', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'dark', label: Text('داكن')),
                    ButtonSegment(value: 'light', label: Text('فاتح')),
                    ButtonSegment(value: 'system', label: Text('حسب النظام')),
                  ],
                  selected: {c.themeMode},
                  onSelectionChanged: (s) => widget.onUpdateConfig((cfg) => cfg.themeMode = s.first),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: widget.onResetDefaults,
          icon: const Icon(Icons.restore),
          label: const Text('استعادة الإعدادات الافتراضية'),
        ),
      ],
    );
  }
}
