import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Zomato-style voice search: tapping the mic opens the listening pill, you
/// speak, the words land in the search box and the search screen opens with
/// those results. Works on Android (SpeechRecognizer) and on web
/// (SpeechRecognition).
class VoiceSearch {
  VoiceSearch._();

  static final SpeechToText _speech = SpeechToText();
  static bool _available = false;
  static Future<bool>? _init;

  /// Ask for the mic permission once so the very first tap feels instant.
  static Future<bool> warmUp({bool force = false}) {
    if (_available) return Future.value(true);
    if (_init != null && !force) return _init!;
    _init = _speech
        .initialize(
          onError: (_) {},
          onStatus: (_) {},
          debugLogging: false,
        )
        .then((ok) {
          _available = ok;
          return ok;
        })
        .catchError((_) {
          _available = false;
          return false;
        });
    return _init!;
  }

  /// Opens the listening overlay. Resolves with the recognised sentence (or
  /// null when the user cancels / nothing was heard).
  static Future<String?> listen(BuildContext context) async {
    HapticFeedback.mediumImpact();
    final completer = Completer<String?>();
    await Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<String?>(
        opaque: false,
        barrierColor: Colors.black.withValues(alpha: 0.55),
        transitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, __, ___) => _ListeningSheet(
          onDone: (value) {
            if (!completer.isCompleted) completer.complete(value);
          },
        ),
        transitionsBuilder: (_, animation, __, child) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, -0.06), end: Offset.zero)
                .animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
            child: child,
          ),
        ),
      ),
    );
    return completer.future;
  }

  static Future<bool> get ensureReady async {
    if (_available) return true;
    final first = await warmUp();
    if (first) return true;
    // Second attempt (the first one may have raced the permission dialog).
    final second = await warmUp(force: true);
    return second;
  }

  static SpeechToText get engine => _speech;
}

class _ListeningSheet extends StatefulWidget {
  const _ListeningSheet({required this.onDone});

  final ValueChanged<String?> onDone;

  @override
  State<_ListeningSheet> createState() => _ListeningSheetState();
}

class _ListeningSheetState extends State<_ListeningSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  bool _listening = false;
  String _heard = '';
  String _status = 'Listening...';
  bool _typed = false;
  final TextEditingController _controller = TextEditingController();
  double _level = 0;
  Timer? _idle;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final ready = await VoiceSearch.ensureReady;
    if (!mounted) return;
    if (!ready) {
      // No recogniser (e.g. desktop web) — let the user type the query here
      // instead of dropping them into a dead end.
      setState(() {
        _status = 'Type your search';
        _typed = true;
      });
      return;
    }
    setState(() => _listening = true);
    await VoiceSearch.engine.listen(
      onResult: _onResult,
      listenFor: const Duration(seconds: 20),
      pauseFor: const Duration(seconds: 3),
      partialResults: true,
      localeId: 'en_IN',
      onSoundLevelChange: (level) {
        if (mounted) setState(() => _level = level.clamp(0, 20) / 20);
      },
      listenMode: ListenMode.dictation,
    );
    _idle = Timer(const Duration(seconds: 22), () => _finish(_heard));
  }

  void _onResult(SpeechRecognitionResult result) {
    final text = result.recognizedWords.trim();
    if (!mounted) return;
    setState(() {
      _heard = text;
      _status = text.isEmpty ? 'Listening...' : 'Hearing you...';
    });
    if (result.finalResult && text.isNotEmpty) {
      _finish(text);
    }
  }

  void _finishLater(String? value, int ms) {
    Timer(Duration(milliseconds: ms), () => _finish(value));
  }

  void _finish(String? value) {
    VoiceSearch.engine.stop();
    if (!mounted) return;
    Navigator.of(context).pop();
    widget.onDone(value == null || value.trim().isEmpty ? null : value.trim());
  }

  /// X button → Zomato asks before ending the voice conversation.
  Future<void> _tryClose() async {
    await VoiceSearch.engine.stop();
    if (!mounted) return;
    final end = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('End conversation?',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        content: const Text(
          'You can switch it back on from the home page',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14.5, color: Color(0xFF4A4A4A)),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        actions: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Yes, end conversation',
                    style: TextStyle(color: Color(0xFFE23744), fontSize: 15)),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('No, go back',
                    style: TextStyle(
                        color: Color(0xFFE23744),
                        fontSize: 15,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ],
      ),
    );
    if (end == true && mounted) {
      _finish(null);
    } else if (mounted) {
      _start();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _idle?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _retryMic() async {
    setState(() {
      _typed = false;
      _status = 'Listening...';
    });
    await _start();
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final width = MediaQuery.of(context).size.width;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.only(top: topInset + 10),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width - 24),
          child: Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF2A1B4A),
              borderRadius: BorderRadius.circular(28),
              boxShadow: const [
                BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8)),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_typed)
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: TextField(
                        controller: _controller,
                        autofocus: true,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (value) => _finish(value),
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        cursorColor: Colors.white,
                        decoration: const InputDecoration(
                          hintText: 'Type your search',
                          hintStyle: TextStyle(color: Color(0xFFB6A6E8), fontSize: 13.5),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  )
                else ...[
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        _heard.isEmpty ? _status : _heard,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _Waveform(
                    animation: _pulse,
                    level: _listening ? math.max(0.25, _level) : 0.15,
                  ),
                ],
                const SizedBox(width: 6),
                _PillButton(
                  icon: _typed ? Icons.mic : Icons.check,
                  onTap: _typed ? _retryMic : () => _finish(_heard),
                ),
                const SizedBox(width: 4),
                _PillButton(icon: Icons.close, onTap: _tryClose),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 34,
        height: 34,
        decoration: const BoxDecoration(
          color: Color(0xFF4B3A72),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 17, color: Colors.white),
      ),
    );
  }
}

class _Waveform extends StatelessWidget {
  const _Waveform({required this.animation, required this.level});

  final Animation<double> animation;
  final double level;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(9, (i) {
            final phase = animation.value * 2 * math.pi + i * 0.7;
            final height = 8 + 16 * level * (0.5 + 0.5 * math.sin(phase));
            return Container(
              width: 3,
              height: height.clamp(6.0, 26.0),
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: i.isEven ? Colors.white : const Color(0xFFB6A6E8),
                borderRadius: BorderRadius.circular(2),
              ),
            );
          }),
        );
      },
    );
  }
}
