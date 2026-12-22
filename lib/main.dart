// ON-DEVICE version: camera -> hand_detection (21 landmarks) -> TFLite classifier -> letter.
// Needs lib/ui.dart next to this file.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:hand_detection/hand_detection.dart';

import 'ui.dart';

const double kThreshold = 0.50; // minimum confidence
const int kHoldMs = 1000; // hold a letter this long to add it to the text

/// input mode: 0 = raw, 1 = wrist-relative, 2 = wrist-relative + scaled
class Cfg {
  final int mode;
  final bool mirror;
  const Cfg(this.mode, this.mirror);
  String get label => 'mode$mode${mirror ? ' mirror' : ''}';
}

const List<Cfg> kCfgs = [
  Cfg(2, true),
  Cfg(2, false),
  Cfg(1, true),
  Cfg(1, false),
  Cfg(0, true),
  Cfg(0, false),
];

late List<CameraDescription> _cameras;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  _cameras = await availableCameras();
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    home: const SignPage(),
  ));
}

class LetterClassifier {
  late Interpreter _interp;
  late List<String> labels;
  late List<int> _inShape;
  late int _nClasses;

  static Future<LetterClassifier> load() async {
    final c = LetterClassifier();
    try {
      c._interp = await Interpreter.fromAsset('assets/asl_letters.tflite');
    } catch (_) {
      c._interp = await Interpreter.fromAsset('asl_letters.tflite');
    }
    final raw = jsonDecode(await rootBundle.loadString('assets/labels.json')) as List;
    c.labels = raw.map((e) => e.toString()).toList();
    c._inShape = c._interp.getInputTensor(0).shape;
    c._nClasses = c._interp.getOutputTensor(0).shape.last;
    return c;
  }

  static List<double> features(
      List<List<double>> raw, int mode, bool mirror, bool zeroZ) {
    final p = [
      for (final q in raw) [mirror ? 1.0 - q[0] : q[0], q[1], zeroZ ? 0.0 : q[2]]
    ];
    if (mode >= 1) {
      final w = List<double>.from(p[0]);
      for (final q in p) {
        for (var i = 0; i < 3; i++) {
          q[i] -= w[i];
        }
      }
    }
    if (mode == 2) {
      var m = 0.0;
      for (final q in p) {
        for (final v in q) {
          if (v.abs() > m) m = v.abs();
        }
      }
      m += 1e-6;
      for (final q in p) {
        for (var i = 0; i < 3; i++) {
          q[i] /= m;
        }
      }
    }
    return [for (final q in p) ...q];
  }

  (String, double) predict(List<double> flat) {
    final Object input = _inShape.length == 3
        ? [
            [for (var i = 0; i < 21; i++) flat.sublist(i * 3, i * 3 + 3)]
          ]
        : [flat];
    final output = [List<double>.filled(_nClasses, 0.0)];
    _interp.run(input, output);
    final probs = output[0];
    var best = 0;
    for (var i = 1; i < probs.length; i++) {
      if (probs[i] > probs[best]) best = i;
    }
    return (labels[best], probs[best]);
  }
}

class SignPage extends StatefulWidget {
  const SignPage({super.key});
  @override
  State<SignPage> createState() => _SignPageState();
}

class _SignPageState extends State<SignPage> {
  CameraController? _cam;
  HandDetector? _detector;
  LetterClassifier? _clf;
  final FlutterTts _tts = FlutterTts();
  final FrameThrottle _throttle = FrameThrottle();

  String _status = 'Loading...';
  bool _hasHand = false;
  String _letter = '-';
  double _conf = 0;
  double _hold = 0;
  String _text = '';
  int _active = 0;
  bool _zeroZ = false;
  final ValueNotifier<List<String>> _resN =
      ValueNotifier(List<String>.filled(kCfgs.length, '-'));

  final List<String?> _recent = [];
  String? _holdLabel;
  int _holdSince = 0;
  bool _committed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      _clf = await LetterClassifier.load();
      setState(() => _status = 'Loading hand detector...');
      _detector = await HandDetector.create();
      final desc = _cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => _cameras.first,
      );
      final cam = CameraController(
        desc,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup:
            Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420,
      );
      await cam.initialize();
      _cam = cam;
      await cam.startImageStream(_onFrame);
      if (!mounted) return;
      setState(() => _status = 'Show a hand sign');
    } catch (e) {
      if (mounted) setState(() => _status = 'Error: $e');
    }
  }

  void _onFrame(CameraImage image) {
    _throttle.run(() async {
      final cam = _cam, det = _detector, clf = _clf;
      if (cam == null || det == null || clf == null) return;
      try {
        final rotation = rotationForFrame(
          width: image.width,
          height: image.height,
          sensorOrientation: cam.description.sensorOrientation,
          isFrontCamera: cam.description.lensDirection == CameraLensDirection.front,
          deviceOrientation: cam.value.deviceOrientation,
        );
        final size = detectionSize(
          width: image.width,
          height: image.height,
          rotation: rotation,
          maxDim: 640,
        );
        final hands = await det.detectFromCameraImage(
          image,
          rotation: rotation,
          maxDim: 640,
        );

        final now = DateTime.now().millisecondsSinceEpoch;
        String? label;
        double conf = 0;
        final res = List<String>.filled(kCfgs.length, '-');
        final hasHand = hands.isNotEmpty && hands.first.hasLandmarks;
        if (hasHand) {
          final w = size.width.toDouble(), h = size.height.toDouble();
          final raw = [
            for (final l in hands.first.landmarks) [l.x / w, l.y / h, l.z / w]
          ];
          if (raw.length == 21) {
            for (var i = 0; i < kCfgs.length; i++) {
              final (lab, c) = clf.predict(LetterClassifier.features(
                  raw, kCfgs[i].mode, kCfgs[i].mirror, _zeroZ));
              res[i] = '$lab ${(c * 100).round()}%';
              if (i == _active) {
                conf = c;
                if (c >= kThreshold) label = lab;
              }
            }
          }
          _vote(label, now);
        } else {
          _recent.clear();
          _holdLabel = null;
          _committed = false;
          _hold = 0;
        }
        _resN.value = res;
        if (mounted) {
          setState(() {
            _hasHand = hasHand;
            _letter = label ?? '?';
            _conf = conf;
            _status = !hasHand ? 'Show your hand' : 'Hold the sign steady';
          });
        }
      } catch (e) {
        if (mounted) setState(() => _status = 'Error: $e');
      }
    });
  }

  void _vote(String? label, int now) {
    _recent.add(label);
    if (_recent.length > 5) _recent.removeAt(0);
    final counts = <String?, int>{};
    for (final l in _recent) {
      counts[l] = (counts[l] ?? 0) + 1;
    }
    final stable = counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    if (stable == null) {
      _holdLabel = null;
      _committed = false;
      _hold = 0;
      return;
    }
    if (stable != _holdLabel) {
      _holdLabel = stable;
      _holdSince = now;
      _committed = false;
      _hold = 0;
    } else if (_committed) {
      _hold = 1;
    } else {
      _hold = ((now - _holdSince) / kHoldMs).clamp(0.0, 1.0);
      if (now - _holdSince >= kHoldMs) {
        _text += stable;
        _committed = true;
        _hold = 1;
        HapticFeedback.lightImpact();
      }
    }
  }

  void _openSettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF14142B),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: Colors.white24, borderRadius: BorderRadius.circular(2))),
              ),
              const SizedBox(height: 16),
              const Text('Input settings',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text(
                  'Show a sign. If letters are wrong, tap the setting that shows the right letter.',
                  style: TextStyle(color: Colors.white60, fontSize: 13)),
              const SizedBox(height: 14),
              ValueListenableBuilder<List<String>>(
                valueListenable: _resN,
                builder: (_, res, __) => Wrap(spacing: 8, runSpacing: 8, children: [
                  for (var i = 0; i < kCfgs.length; i++)
                    ChoiceChip(
                      label: Text('${kCfgs[i].label}: ${res[i]}'),
                      selected: _active == i,
                      onSelected: (_) {
                        setState(() => _active = i);
                        setSheet(() {});
                      },
                    ),
                ]),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ignore depth (z)'),
                value: _zeroZ,
                onChanged: (v) {
                  setState(() => _zeroZ = v);
                  setSheet(() {});
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _cam?.stopImageStream();
    _cam?.dispose();
    _detector?.dispose();
    _tts.stop();
    _resN.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cam = _cam;
    final ready = cam != null && cam.value.isInitialized;
    return SignScreen(
      camera: ready ? cam : null,
      status: _status,
      isError: _status.startsWith('Error'),
      hasHand: _hasHand,
      letter: _letter,
      confidence: _conf,
      holdProgress: _hold,
      text: _text,
      onSpace: () => setState(() => _text += ' '),
      onBackspace: () => setState(() {
        if (_text.isNotEmpty) _text = _text.substring(0, _text.length - 1);
      }),
      onClear: () => setState(() => _text = ''),
      onSpeak: () {
        if (_text.isNotEmpty) _tts.speak(_text);
      },
      onSettings: _openSettings,
    );
  }
}
