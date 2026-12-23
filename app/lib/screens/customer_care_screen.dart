import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/speak_button.dart';

/// Phone, WhatsApp and email for the Ek Boond team.
///
/// The one screen in the app that needs a network. Every other screen works
/// with the phone in flight mode, so the bottom of this one says plainly
/// that these three buttons are the exception - otherwise a failed call
/// looks like a broken app.
///
/// Each channel is both a button and a line of text the farmer can read out
/// or long-press to copy. If no dialer, no mail app or no WhatsApp is
/// installed, the button says so and the number is still on screen, rather
/// than failing silently.
class CustomerCareScreen extends StatelessWidget {
  const CustomerCareScreen({super.key});

  /// When true, "Call us" opens a call screen that looks like a call but
  /// places none - see [_DemoCallScreen]. For showing the app on a tablet or
  /// a phone with no SIM, where the real dialer would do nothing visible.
  ///
  /// *** SET THIS TO false BEFORE ANY BUILD A FARMER WILL USE. ***
  ///
  /// A support button that only pretends to dial is worse than no button at
  /// all: someone with a broken sprayer would believe they had called and
  /// wait for a callback that never comes. WhatsApp and email are not
  /// faked - they still open the real apps - so a demo on a phone with no
  /// network will show those two failing while this one succeeds.
  static const bool demoCallMode = true;

  /// Written once, used by the dialer, by WhatsApp and by the text on
  /// screen, so the three can never drift apart.
  static const String phoneDisplay = '+91 XXXXX XXXXX';
  static const String phoneDial = '+91XXXXXXXXXX';

  /// wa.me wants the number with the country code and no + or spaces.
  static const String phoneWhatsApp = '91XXXXXXXXXX';

  /// Placeholder, like the numbers above. Set all of them before a real build.
  static const String email = 'support@example.com';

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();

    return Scaffold(
      appBar: AppBar(
        title: Text(settings.t('care_title')),
        actions: <Widget>[
          SpeakButton(
            textBuilder: () => <String>[
              settings.t('care_title'),
              settings.t('care_intro'),
              '${settings.t('care_call')}: $phoneDisplay',
              '${settings.t('care_email')}: $email',
              settings.t('care_hours'),
            ].join('. '),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
          children: <Widget>[
            _Header(text: settings.t('care_intro')),
            const SizedBox(height: 18),
            _ContactBlock(
              icon: Icons.call_rounded,
              accent: AppColors.darkGreen,
              actionLabel: settings.t('care_call'),
              detail: phoneDisplay,
              copyValue: phoneDial,
              copyHint: settings.t('care_copy_hint'),
              onPressed: () {
                if (demoCallMode) {
                  Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (BuildContext _) => _DemoCallScreen(
                        number: phoneDisplay,
                        calleeName: settings.t('care_callee'),
                      ),
                    ),
                  );
                  return;
                }
                _open(
                  context,
                  settings,
                  Uri(scheme: 'tel', path: phoneDial),
                  'care_no_dialer',
                );
              },
            ),
            const SizedBox(height: 12),
            _ContactBlock(
              icon: Icons.chat_rounded,
              accent: _whatsAppGreen,
              actionLabel: settings.t('care_whatsapp'),
              detail: phoneDisplay,
              copyValue: phoneDial,
              copyHint: settings.t('care_copy_hint'),
              onPressed: () => _open(
                context,
                settings,
                Uri.parse('https://wa.me/$phoneWhatsApp'),
                'care_no_whatsapp',
                external: true,
              ),
            ),
            const SizedBox(height: 12),
            _ContactBlock(
              icon: Icons.mail_rounded,
              accent: AppColors.ink,
              actionLabel: settings.t('care_email'),
              detail: email,
              copyValue: email,
              copyHint: settings.t('care_copy_hint'),
              onPressed: () => _open(
                context,
                settings,
                // Built by hand rather than with queryParameters, which
                // encodes a space as "+" and leaves some mail apps showing
                // a subject full of plus signs.
                Uri.parse(
                  'mailto:$email?subject=${Uri.encodeComponent('Ek Boond app')}',
                ),
                'care_no_email',
              ),
            ),
            const SizedBox(height: 18),
            _InfoLine(
              icon: Icons.schedule_rounded,
              text: settings.t('care_hours'),
            ),
            const SizedBox(height: 8),
            _InfoLine(
              icon: Icons.wifi_off_rounded,
              text: settings.t('care_network_note'),
            ),
          ],
        ),
      ),
    );
  }

  static const Color _whatsAppGreen = Color(0xFF128C7E);

  /// Opens [uri], and tells the farmer if nothing on the phone can handle
  /// it. `launchUrl` can both return false and throw depending on the
  /// platform channel, so both are treated the same way.
  static Future<void> _open(
    BuildContext context,
    SettingsService settings,
    Uri uri,
    String failureKey, {
    bool external = false,
  }) async {
    bool ok;
    try {
      ok = await launchUrl(
        uri,
        mode: external
            ? LaunchMode.externalApplication
            : LaunchMode.platformDefault,
      );
    } catch (_) {
      ok = false;
    }
    if (ok || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(settings.t(failureKey)),
        duration: const Duration(seconds: 6),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.darkGreen,
        borderRadius: BorderRadius.circular(22),
      ),
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            decoration: const BoxDecoration(
              color: AppColors.leafGreen,
              shape: BoxShape.circle,
            ),
            padding: const EdgeInsets.all(12),
            child: const Icon(Icons.support_agent_rounded,
                size: 32, color: AppColors.tile),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One channel: a full-width button and, under it, the number or address in
/// plain text. Long-press copies it.
class _ContactBlock extends StatelessWidget {
  const _ContactBlock({
    required this.icon,
    required this.accent,
    required this.actionLabel,
    required this.detail,
    required this.copyValue,
    required this.copyHint,
    required this.onPressed,
  });

  final IconData icon;
  final Color accent;
  final String actionLabel;
  final String detail;
  final String copyValue;
  final String copyHint;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.read<SettingsService>();

    return AppCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: accent),
              icon: Icon(icon, size: 28),
              label: Text(actionLabel),
              onPressed: onPressed,
            ),
            const SizedBox(height: 10),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onLongPress: () async {
                await Clipboard.setData(ClipboardData(text: copyValue));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(settings.t('care_copied')),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      detail,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      copyHint,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icon, size: 22, color: AppColors.inkSoft),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 15,
              height: 1.35,
              color: AppColors.inkSoft,
            ),
          ),
        ),
      ],
    );
  }
}

/// A call screen that looks like a call but places none.
///
/// This exists for demonstrations: on a tablet or a phone with no SIM,
/// tapping "Call us" would otherwise do nothing visible, and a judge or a
/// visitor sees a dead button. Here they see the dialling screen they
/// expect.
///
/// It is honest about what it is not: nothing claims the call connected. The
/// screen goes "Calling..." then "Ringing..." and stays there until the red
/// button is pressed. No timer, no "connected", because the team has not
/// picked up - there is no call.
///
/// *** THIS MUST NOT REACH A FARMER. *** A support button that pretends to
/// dial is worse than no support button: someone with a broken sprayer
/// would believe they had called and wait for a callback that is not
/// coming. Set [CustomerCareScreen.demoCallMode] to false before any build
/// that leaves a demo table. The number stays on screen in both modes, so
/// the fallback is always to read it out and dial by hand.
class _DemoCallScreen extends StatefulWidget {
  const _DemoCallScreen({required this.number, required this.calleeName});

  final String number;
  final String calleeName;

  @override
  State<_DemoCallScreen> createState() => _DemoCallScreenState();
}

class _DemoCallScreenState extends State<_DemoCallScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  Timer? _toRinging;
  bool _ringing = false;
  bool _muted = false;
  bool _speaker = false;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);

    // The pause before "Ringing..." is what makes it read as a real call
    // rather than a static picture.
    _toRinging = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _ringing = true);
    });
  }

  @override
  void dispose() {
    _toRinging?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();

    return Scaffold(
      backgroundColor: AppColors.tile,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            const Spacer(flex: 2),
            // Pulsing ring around the avatar, the one moving thing on the
            // screen. Scale rather than opacity: it survives a dusty screen
            // in sunlight, which a fading halo does not.
            AnimatedBuilder(
              animation: _pulse,
              builder: (BuildContext context, Widget? child) {
                final double t = Curves.easeInOut.transform(_pulse.value);
                return Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      // withAlpha, not withOpacity (deprecated on new
                      // Flutter) or withValues (absent on older Flutter):
                      // this compiles on both.
                      color: AppColors.leafGreen.withAlpha(64 + (89 * t).round()),
                      width: 2,
                    ),
                  ),
                  padding: EdgeInsets.all(14 + 10 * t),
                  child: child,
                );
              },
              child: Container(
                decoration: const BoxDecoration(
                  color: AppColors.leafGreen,
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(26),
                child: const Icon(Icons.support_agent_rounded,
                    size: 56, color: AppColors.tile),
              ),
            ),
            const SizedBox(height: 26),
            Text(
              widget.calleeName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.number,
              style: const TextStyle(
                color: Color(0xFFBFC4B8),
                fontSize: 19,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              settings.t(_ringing ? 'care_ringing' : 'care_calling'),
              style: const TextStyle(
                color: AppColors.leafGreen,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(flex: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: <Widget>[
                _CallChip(
                  icon: _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                  active: _muted,
                  onTap: () => setState(() => _muted = !_muted),
                ),
                const _CallChip(icon: Icons.dialpad_rounded, active: false),
                _CallChip(
                  icon: _speaker
                      ? Icons.volume_up_rounded
                      : Icons.volume_down_rounded,
                  active: _speaker,
                  onTap: () => setState(() => _speaker = !_speaker),
                ),
              ],
            ),
            const SizedBox(height: 34),
            Semantics(
              button: true,
              label: settings.t('care_end_call'),
              child: Column(
                children: <Widget>[
                  Material(
                    color: AppColors.danger,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.of(context).pop(),
                      child: const Padding(
                        padding: EdgeInsets.all(22),
                        child: Icon(Icons.call_end_rounded,
                            size: 38, color: Colors.white),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    settings.t('care_end_call'),
                    style: const TextStyle(
                      color: Color(0xFFBFC4B8),
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
          ],
        ),
      ),
    );
  }
}

/// One of the three round controls above the end-call button. The keypad one
/// has no onTap: it is there because a call screen without it looks wrong,
/// and a keypad that opened would have nothing to dial into.
class _CallChip extends StatelessWidget {
  const _CallChip({required this.icon, required this.active, this.onTap});

  final IconData icon;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? Colors.white : const Color(0xFF1F2119),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Icon(
            icon,
            size: 26,
            color: active ? AppColors.tile : const Color(0xFF8B9183),
          ),
        ),
      ),
    );
  }
}
