// lib/widgets/legal_consent_checkbox.dart
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:url_launcher/url_launcher.dart';
import '../utils/legal.dart';

/// Povinný súhlas s VOP a zásadami ochrany údajov pri registrácii.
class LegalConsentCheckbox extends StatefulWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool craftsman;
  const LegalConsentCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.craftsman = false,
  });

  @override
  State<LegalConsentCheckbox> createState() => _LegalConsentCheckboxState();
}

class _LegalConsentCheckboxState extends State<LegalConsentCheckbox> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  TapGestureRecognizer _tap(String url) {
    final r = TapGestureRecognizer()
      ..onTap = () => launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication);
    _recognizers.add(r);
    return r;
  }

  List<InlineSpan> _spans() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    const linkStyle = TextStyle(
      color: Color(0xFF2563EB),
      decoration: TextDecoration.underline,
      fontWeight: FontWeight.w600,
    );
    final template = 'legal_consent'.tr();
    final termsLabel =
        (widget.craftsman ? 'legal_terms_craftsman' : 'legal_terms_customer')
            .tr();
    final termsUrl = widget.craftsman ? kTermsCraftsmanUrl : kTermsCustomerUrl;

    final spans = <InlineSpan>[];
    final re = RegExp(r'\{(terms|privacy)\}');
    int last = 0;
    for (final m in re.allMatches(template)) {
      if (m.start > last) {
        spans.add(TextSpan(text: template.substring(last, m.start)));
      }
      if (m.group(1) == 'terms') {
        spans.add(TextSpan(
            text: termsLabel, style: linkStyle, recognizer: _tap(termsUrl)));
      } else {
        spans.add(TextSpan(
            text: 'legal_privacy'.tr(),
            style: linkStyle,
            recognizer: _tap(kPrivacyUrl)));
      }
      last = m.end;
    }
    if (last < template.length) {
      spans.add(TextSpan(text: template.substring(last)));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 28,
          height: 28,
          child: Checkbox(
            value: widget.value,
            onChanged: (v) => widget.onChanged(v ?? false),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text.rich(
              TextSpan(
                style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: Theme.of(context).textTheme.bodyMedium?.color),
                children: _spans(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
