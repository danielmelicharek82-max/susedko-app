// lib/screens/craftsman/craftsman_requests_hub.dart
// v144 — Jedna záložka „Dopyty“ pre remeselníka s tromi prepínačmi:
//   Pre mňa (priame dopyty a výbery zákazníka) | Otvorené (hromadné) | Moje záujmy.
// Nahrádza dve samostatné záložky (Dopyty + Práce) v spodnej lište.

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'craftsman_requests_screen.dart';
import 'open_requests_screen.dart';
import 'craftsman_interests_list.dart';
import '../../widgets/calendar_request.dart'; // zz11

const _kPrimary = Color(0xFF2563EB);
const _kDeep    = Color(0xFF1E40AF);
const _kBg      = Color(0xFFF0F4FF);

class CraftsmanRequestsHub extends StatefulWidget {
  /// 0 = Pre mňa, 1 = Otvorené, 2 = Moje záujmy
  final int initialMode;
  const CraftsmanRequestsHub({super.key, this.initialMode = 0});
  @override
  State<CraftsmanRequestsHub> createState() => _CraftsmanRequestsHubState();
}

class _CraftsmanRequestsHubState extends State<CraftsmanRequestsHub> {
  late int _mode;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode.clamp(0, 2);
  }

  PreferredSizeWidget _modeBar() {
    Widget chip(String label, int index) {
      final selected = _mode == index;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _mode = index),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: selected ? Colors.white : Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(20)),
            child: Center(child: Text(label,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.bold,
                    color: selected ? _kPrimary : Colors.white))))));
    }
    return PreferredSize(
      preferredSize: const Size.fromHeight(48),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(children: [
          chip('requestsHubDirect'.tr(), 0),
          chip('interestsTabOpen'.tr(), 1),
          chip('interestsTabMine'.tr(), 2),
        ])));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: NestedScrollView(
        headerSliverBuilder: (ctx, _) => [
          SliverAppBar(
            expandedHeight: 120,
            pinned: true,
            automaticallyImplyLeading: false,
            backgroundColor: _kPrimary,
            elevation: 0,
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_kDeep, _kPrimary, Color(0xFF3B82F6)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight)),
                child: Stack(children: [
                  Positioned(right: -30, top: -30,
                    child: Container(width: 140, height: 140,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        shape: BoxShape.circle))),
                  Positioned(left: -20, bottom: -20,
                    child: Container(width: 100, height: 100,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.04),
                        shape: BoxShape.circle))),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 52, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('requestsTitle'.tr(),
                          style: const TextStyle(
                            color: Colors.white, fontSize: 22,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5)),
                        const SizedBox(height: 2),
                        Text('requestsHubSubtitle'.tr(),
                          style: const TextStyle(
                            color: Colors.white70, fontSize: 13)),
                      ])),
                ])),
            ),
            bottom: _modeBar(),
          ),
        ],
        body: Column(children: [
          const CalendarRequestBanner(), // zz11
          Expanded(
            child: _mode == 0
                ? const CraftsmanRequestsScreen(embedded: true)
                : _mode == 1
                    ? const OpenRequestsScreen(embedded: true)
                    : const CraftsmanInterestsList()),
        ]),
      ),
    );
  }
}
