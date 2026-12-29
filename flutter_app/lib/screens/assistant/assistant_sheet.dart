import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../../core/l10n/app_strings.dart';
import '../../core/theme/aurora_theme.dart';
import '../../core/utils/safe_nav.dart';
import '../../services/app_controller.dart';
import '../../services/phase_api.dart';
import '../../services/preferences_service.dart';
import '../../services/voice_intent_matcher.dart';

/// Real Phase 4 Tamil & English Voice Assistant (speech_to_text + flutter_tts +
/// keyword matching — zero paid AI).
void showAssistantSheet(BuildContext context, AppStrings strings) {
  final c = AuroraColors.of(context);
  showModalBottomSheet(
    context: context,
    backgroundColor: c.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _VoiceAssistantSheet(colors: c, strings: strings),
  );
}

class _VoiceAssistantSheet extends StatefulWidget {
  final AuroraColors colors;
  final AppStrings strings;
  const _VoiceAssistantSheet({required this.colors, required this.strings});

  @override
  State<_VoiceAssistantSheet> createState() => _VoiceAssistantSheetState();
}

class _VoiceAssistantSheetState extends State<_VoiceAssistantSheet> {
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _listening = false;
  bool _busy = false;
  String _query = '';
  String _reply = '';

  @override
  void dispose() {
    _speech.stop();
    _tts.stop();
    super.dispose();
  }

  Future<void> _ask(String queryText) async {
    final ctrl = context.read<AppController>();
    final prefs = context.read<AppPreferences>();
    final vid = ctrl.selectedVehicle?.id;
    if (vid == null) {
      setState(() => _reply = widget.strings.noCarBody);
      return;
    }

    setState(() {
      _busy = true;
      _query = queryText;
      _reply = '';
    });

    final (intent, matchedLang) = matchCarVoiceIntent(queryText);
    final lang = prefs.isTamil ? 'ta' : matchedLang;

    try {
      final summary = await PhaseApi(ctrl.api).getAssistantSummary(vid);
      final response = buildVoiceReply(intent, summary, lang);
      if (!mounted) return;
      setState(() {
        _reply = response;
        _busy = false;
      });
      await _tts.setLanguage(lang == 'ta' ? 'ta-IN' : 'en-IN');
      await _tts.setSpeechRate(0.46);
      await _tts.speak(response);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _reply = widget.strings.errorGeneric;
        _busy = false;
      });
    }
  }

  Future<void> _toggleListen() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      setState(() => _reply = widget.strings.isTamil
          ? 'மைக்ரோஃபோன் அனுமதி மறுக்கப்பட்டது.'
          : 'Microphone permission denied.');
      return;
    }
    final ready = await _speech.initialize();
    if (!ready) {
      if (!mounted) return;
      setState(() => _reply = widget.strings.isTamil
          ? 'இந்த சாதனத்தில் குரல் அங்கீகாரம் கிடைக்கவில்லை.'
          : 'Speech recognition is unavailable on this device.');
      return;
    }
    if (!mounted) return;
    final prefs = context.read<AppPreferences>();
    setState(() {
      _listening = true;
      _query = '';
      _reply = '';
    });
    await _speech.listen(
      listenOptions: stt.SpeechListenOptions(
        localeId: prefs.isTamil ? 'ta_IN' : 'en_IN',
        listenFor: const Duration(seconds: 7),
      ),
      onResult: (res) {
        if (!mounted) return;
        setState(() => _query = res.recognizedWords);
        if (res.finalResult && res.recognizedWords.trim().isNotEmpty) {
          setState(() => _listening = false);
          _ask(res.recognizedWords);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final s = widget.strings;
    final chips = s.isTamil
        ? ['இடம் எங்கே?', 'கடைசி பயணம்', 'எச்சரிக்கைகள்', 'பெட்ரோல் விலை', 'அடுத்த புதுப்பிப்பு']
        : ['Where is my car?', 'Last trip', 'Alerts', 'Fuel price', 'Next renewal'];

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 18),
            GestureDetector(
              onTap: _toggleListen,
              child: Container(
                width: 74,
                height: 74,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _listening ? c.dangerSoft : c.primarySoft,
                  border: Border.all(
                    color: (_listening ? c.danger : c.primary).withValues(alpha: 0.45),
                    width: 2.5,
                  ),
                ),
                child: Icon(
                  _listening ? Icons.stop_rounded : Icons.mic_rounded,
                  size: 34,
                  color: _listening ? c.danger : c.primary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(s.assistantTitle, style: c.display(19)),
            const SizedBox(height: 4),
            Text(
              _listening
                  ? (s.isTamil ? 'கேட்கிறது...' : 'Listening...')
                  : (s.isTamil ? 'மைக் அல்லது கீழே உள்ள கேள்வியை தட்டவும்' : 'Tap the mic or choose a quick question'),
              style: c.body(12.5),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: chips.map((q) {
                return ActionChip(
                  backgroundColor: c.surfaceTint,
                  side: BorderSide(color: c.border),
                  label: Text(q, style: c.body(11.5, weight: FontWeight.w600, color: c.textPrimary)),
                  onPressed: _busy ? null : () => _ask(q),
                );
              }).toList(),
            ),
            if (_query.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('"$_query"', style: c.body(12.5, weight: FontWeight.w600, color: c.primary)),
            ],
            if (_busy)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: CircularProgressIndicator(),
              )
            else if (_reply.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.tealSoft.withValues(alpha: c.isDark ? 0.55 : 0.8),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.teal.withValues(alpha: 0.3)),
                ),
                child: Text(_reply, textAlign: TextAlign.center, style: c.body(13.5, weight: FontWeight.w600, color: c.textPrimary)),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: c.border),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => safePop(context),
                child: Text(s.ok, style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
