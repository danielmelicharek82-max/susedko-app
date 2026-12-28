// lib/widgets/quote_state_banner.dart
//
// Stav dopytu podľa cenových ponúk pre zákazníka:
//   • Čaká sa na reakciu zákazníka — počet odoslaných ponúk + časovač od prvej ponuky
//   • Zatiaľ bez ponuky
//   • Zákazník zrušil ponuku
// Dáta berie z počítadiel v dopyte (quotesCount, quotesDeclinedCount,
// quotesActiveCount, firstQuoteAt), ktoré udržiava server (index.js).

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../models/service_request.dart';

class QuoteStateBanner extends StatefulWidget {
  /// Surové dáta dopytu (ServiceRequest.rawData alebo živý snapshot).
  final Map<String, dynamic> raw;
  final bool compact;
  const QuoteStateBanner({super.key, required this.raw, this.compact = false});

  @override
  State<QuoteStateBanner> createState() => _QuoteStateBannerState();
}

class _QuoteStateBannerState extends State<QuoteStateBanner> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Časovač sa prekresľuje raz za 30 s (zobrazujeme dni / hodiny / minúty).
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _elapsed(DateTime since) {
    var d = DateTime.now().difference(since);
    if (d.isNegative) d = Duration.zero;
    final days = d.inDays;
    final hours = d.inHours % 24;
    final mins = d.inMinutes % 60;
    final dU = 'time_unit_d'.tr();
    final hU = 'time_unit_h'.tr();
    final mU = 'time_unit_m'.tr();
    if (days > 0) return '$days $dU $hours $hU';
    if (d.inHours > 0) return '${d.inHours} $hU $mins $mU';
    return '${d.inMinutes} $mU';
  }

  @override
  Widget build(BuildContext context) {
    final state = quoteStateFromRaw(widget.raw);
    if (state == QuoteState.none) return const SizedBox.shrink();

    late final Color color;
    late final IconData icon;
    late final String title;
    switch (state) {
      case QuoteState.awaitingCustomer:
        color = const Color(0xFFF59E0B);
        icon = Icons.hourglass_top_rounded;
        title = 'quote_state_awaiting'.tr();
        break;
      case QuoteState.customerDeclined:
        color = const Color(0xFFEF4444);
        icon = Icons.cancel_outlined;
        title = 'quote_state_declined'.tr();
        break;
      default:
        color = Colors.grey.shade600;
        icon = Icons.inbox_outlined;
        title = 'quote_state_none'.tr();
    }

    final sent = quotesSentFromRaw(widget.raw);
    final declined = quotesDeclinedFromRaw(widget.raw);
    final interestOnly = state == QuoteState.awaitingCustomer && sent == 0;
    final first = interestOnly
        ? firstInterestAtFromRaw(widget.raw)
        : firstQuoteAtFromRaw(widget.raw);
    final lines = <String>[];
    if (interestOnly) {
      lines.add('quote_state_interest'.tr(
          namedArgs: {'n': interestCountFromRaw(widget.raw).toString()}));
    } else if (state != QuoteState.noOffer && sent > 0) {
      var t = 'quote_state_sent_count'.tr(namedArgs: {'n': sent.toString()});
      if (declined > 0) {
        t += ' · ${'quote_state_declined_count'.tr(namedArgs: {'n': declined.toString()})}';
      }
      lines.add(t);
    }
    if (state == QuoteState.awaitingCustomer && first != null) {
      lines.add('quote_state_since_first'.tr(namedArgs: {'time': _elapsed(first)}));
    }

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
          horizontal: 12, vertical: widget.compact ? 8 : 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: widget.compact ? 16 : 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                    fontSize: widget.compact ? 12.5 : 13.5)),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(l,
                    style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: widget.compact ? 11.5 : 12.5)),
              ),
          ]),
        ),
      ]),
    );
  }
}
