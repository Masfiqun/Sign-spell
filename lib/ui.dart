// Shared UI for both app versions (on-device and server).
// Put this file next to main.dart in the lib/ folder.
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

class AppColors {
  static const bg1 = Color(0xFF0B1020);
  static const bg2 = Color(0xFF1B1747);
  static const accent = Color(0xFF22D3EE);
  static const accent2 = Color(0xFF6366F1);
  static const good = Color(0xFF34D399);
  static const warn = Color(0xFFFBBF24);
  static const bad = Color(0xFFF87171);
}

ThemeData buildAppTheme() => ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorSchemeSeed: AppColors.accent,
    );

class SignScreen extends StatelessWidget {
  const SignScreen({
    super.key,
    required this.camera,
    required this.status,
    required this.isError,
    required this.hasHand,
    required this.letter,
    required this.confidence,
    required this.holdProgress,
    required this.text,
    required this.onSpace,
    required this.onBackspace,
    required this.onClear,
    required this.onSpeak,
    required this.onSettings,
  });

  final CameraController? camera;
  final String status;
  final bool isError;
  final bool hasHand;
  final String letter; // '?' = not confident
  final double confidence; // 0..1
  final double holdProgress; // 0..1, fills while you hold a sign
  final String text;
  final VoidCallback onSpace, onBackspace, onClear, onSpeak, onSettings;

  Color get _stateColor {
    if (isError) return AppColors.bad;
    if (!hasHand) return Colors.white38;
    if (letter == '?') return AppColors.warn;
    return AppColors.good;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.bg1, AppColors.bg2],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(children: [
              _header(),
              const SizedBox(height: 12),
              Expanded(child: _cameraCard()),
              const SizedBox(height: 12),
              _textCard(),
              const SizedBox(height: 12),
              Row(children: [
                _ActionButton(icon: Icons.space_bar_rounded, label: 'Space', onTap: onSpace),
                _ActionButton(
                    icon: Icons.backspace_outlined, label: 'Delete', onTap: onBackspace),
                _ActionButton(icon: Icons.delete_outline_rounded, label: 'Clear', onTap: onClear),
                _ActionButton(
                    icon: Icons.volume_up_rounded,
                    label: 'Speak',
                    onTap: onSpeak,
                    primary: true),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  // ---------- header ----------
  Widget _header() {
    return Row(children: [
      Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: const LinearGradient(colors: [AppColors.accent, AppColors.accent2]),
        ),
        child: const Icon(Icons.sign_language_rounded, color: Colors.white, size: 26),
      ),
      const SizedBox(width: 12),
      const Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('SignSpell',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 0.3)),
          Text('ASL fingerspelling recognition',
              style: TextStyle(fontSize: 12.5, color: Colors.white60)),
        ]),
      ),
      IconButton.filledTonal(
        onPressed: onSettings,
        icon: const Icon(Icons.tune_rounded),
        tooltip: 'Settings',
      ),
    ]);
  }

  // ---------- camera ----------
  Widget _cameraCard() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: _stateColor, width: 2.5),
        boxShadow: [
          BoxShadow(color: _stateColor.withAlpha(90), blurRadius: 24, spreadRadius: 1),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(25),
        child: Stack(fit: StackFit.expand, children: [
          Container(color: Colors.black),
          _preview(),
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 90,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black54, Colors.transparent],
                ),
              ),
            ),
          ),
          Positioned(top: 14, left: 14, child: _statusPill()),
          Positioned(left: 0, right: 0, bottom: 0, child: _bottomPanel()),
        ]),
      ),
    );
  }

  Widget _preview() {
    final cam = camera;
    if (cam == null || !cam.value.isInitialized) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (!isError) const CircularProgressIndicator(color: AppColors.accent),
            if (isError) const Icon(Icons.error_outline, color: AppColors.bad, size: 40),
            const SizedBox(height: 16),
            Text(status,
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
          ]),
        ),
      );
    }
    final ps = cam.value.previewSize!;
    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(width: ps.height, height: ps.width, child: CameraPreview(cam)),
      ),
    );
  }

  Widget _statusPill() {
    return Container(
      constraints: const BoxConstraints(maxWidth: 260),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _stateColor.withAlpha(150)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(isError ? Icons.error_outline : Icons.circle,
            size: isError ? 16 : 10, color: _stateColor),
        const SizedBox(width: 8),
        Flexible(
          child: Text(status,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }

  Widget _bottomPanel() {
    final shown = !hasHand ? '–' : letter;
    final headline = !hasHand
        ? 'No hand detected'
        : (letter == '?' ? 'Not sure, hold steadier' : 'Detected');
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 44, 16, 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Color(0xE6000000)],
        ),
      ),
      child: Row(children: [
        SizedBox(
          width: 92,
          height: 92,
          child: Stack(alignment: Alignment.center, children: [
            const SizedBox.expand(
              child: CircularProgressIndicator(
                  value: 1, strokeWidth: 6, color: Colors.white12),
            ),
            SizedBox.expand(
              child: CircularProgressIndicator(
                  value: holdProgress.clamp(0.0, 1.0),
                  strokeWidth: 6,
                  color: _stateColor),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              transitionBuilder: (child, anim) => ScaleTransition(
                  scale: anim, child: FadeTransition(opacity: anim, child: child)),
              child: Text(shown,
                  key: ValueKey(shown),
                  style: const TextStyle(
                      fontSize: 46, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(headline, style: const TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: hasHand ? confidence.clamp(0.0, 1.0) : 0,
                  minHeight: 8,
                  backgroundColor: Colors.white12,
                  valueColor: AlwaysStoppedAnimation<Color>(_stateColor),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                hasHand
                    ? 'Confidence ${(confidence * 100).round()}%  ·  hold to type'
                    : 'Show your hand to the camera',
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  // ---------- text output ----------
  Widget _textCard() {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 84, maxHeight: 130),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(20),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withAlpha(30)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('TRANSLATION',
              style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w700,
                  color: AppColors.accent)),
          const Spacer(),
          Text('${text.length} chars',
              style: const TextStyle(fontSize: 11, color: Colors.white38)),
        ]),
        const SizedBox(height: 6),
        Flexible(
          child: SingleChildScrollView(
            reverse: true,
            child: text.isEmpty
                ? const Text('Hold a sign for 1 second to type it…',
                    style: TextStyle(fontSize: 16, color: Colors.white38))
                : Text.rich(TextSpan(children: [
                    TextSpan(
                        text: text,
                        style: const TextStyle(
                            fontSize: 28, fontWeight: FontWeight.w700, color: Colors.white)),
                    const TextSpan(
                        text: '|',
                        style: TextStyle(fontSize: 28, color: AppColors.accent)),
                  ])),
          ),
        ),
      ]),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Ink(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: primary
                    ? const LinearGradient(colors: [AppColors.accent, AppColors.accent2])
                    : null,
                color: primary ? null : Colors.white.withAlpha(20),
                border: primary ? null : Border.all(color: Colors.white.withAlpha(30)),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, color: Colors.white, size: 24),
                const SizedBox(height: 4),
                Text(label,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
