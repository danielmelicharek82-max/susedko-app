// lib/screens/craftsman/open_requests_screen.dart
// Remeselník vidí broadcast požiadavky vo svojich profesiách a môže prejaviť záujem

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../utils/provider_policy.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/service_request.dart';
import '../../models/quote.dart';
import '../../utils/pricing.dart';
import '../../services/service_request_service.dart';
import '../auth/billing_profile_screen.dart';
import 'craftsman_calendar_screen.dart';
import '../../widgets/calendar_request.dart'; // zz11
import 'package:intl/intl.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/inspection.dart';
import '../../services/inspection_service.dart';
import '../../utils/markets.dart'; // zz26
import '../../utils/inspection_deposit_texts.dart'; // zz26
import '../../utils/visit_change.dart'; // zz28
import '../../utils/visit_arrival.dart'; // zz29
import '../../utils/request_info.dart'; // zz36
import '../../utils/request_hide.dart'; // zz37
import '../../widgets/inspection_contact_card.dart'; // zz7:
import 'craftsman_interests_list.dart';
import '../../widgets/request_facts.dart'; // v195y

const _kPrimary = Color(0xFF2563EB);
const _kDeep    = Color(0xFF1E40AF);
const _kAccent  = Color(0xFF60A5FA);
const _kBg      = Color(0xFFF0F4FF);

class OpenRequestsScreen extends StatefulWidget {
  /// true = bez vlastnej hlavičky (vnútri CraftsmanRequestsHub)
  final bool embedded;
  /// v195z: true = len cielené dopyty (určené priamo mne, čakajú na cenovú ponuku)
  final bool targeted;
  const OpenRequestsScreen({super.key, this.embedded = false, this.targeted = false});
  @override
  State<OpenRequestsScreen> createState() => _OpenRequestsScreenState();
}

class _OpenRequestsScreenState extends State<OpenRequestsScreen> {
  List<String> _myProfessions = [];
  bool _loadingProfessions = true;
  bool _showMine = false; // false = otvorené dopyty, true = moje záujmy

  @override
  void initState() {
    super.initState();
    _loadProfessions();
    _z37Load(); // zz37
  }

  Future<void> _loadProfessions() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) { setState(() => _loadingProfessions = false); return; }
    final doc = await FirebaseFirestore.instance
        .collection('craftsmen').doc(uid).get();
    if (!doc.exists || !mounted) {
      setState(() => _loadingProfessions = false);
      return;
    }
    final data = doc.data()!;
    final skills = List<String>.from(data['skills'] ?? []);
    final profession = data['profession'] as String? ?? '';
    setState(() {
      _myProfessions = skills.isNotEmpty
          ? skills : [if (profession.isNotEmpty) profession];
      _loadingProfessions = false;
    });
  }

  // zz37: skryte dopyty
  Map<String, int> _z37Hidden = {};
  bool _z37Show = false;

  Future<void> _z37Load() async {
    final h = await RequestHide.load();
    if (mounted) setState(() => _z37Hidden = h);
  }

  bool _z37IsHidden(ServiceRequest r) {
    final at = _z37Hidden[r.id];
    if (at == null) return false;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && r.interestedCraftsmanIds.contains(uid)) return false;
    final m = r.rawData['materialEditAt'];
    final ms = m is Timestamp ? m.millisecondsSinceEpoch : 0;
    return !(ms > at);
  }

  Future<void> _z37Set(ServiceRequest r, bool hide) async {
    final msg = ScaffoldMessenger.of(context);
    final ctx = context;
    try {
      final at = await RequestHide.set(r.id, hide);
      if (!mounted) return;
      setState(() {
        if (hide) { _z37Hidden[r.id] = at ?? DateTime.now().millisecondsSinceEpoch; } else { _z37Hidden.remove(r.id); }
      });
      msg.hideCurrentSnackBar();
      msg.showSnackBar(SnackBar(
        content: Text(RequestHide.t(ctx, hide ? 'hidden_ok' : 'restored')),
        action: hide ? SnackBarAction(label: RequestHide.t(ctx, 'undo'), onPressed: () => _z37Set(r, false)) : null,
      ));
    } catch (_) {
      if (!mounted) return;
      msg.showSnackBar(SnackBar(content: Text(RequestHide.t(ctx, 'err'))));
    }
  }

  Widget _z37Button(ServiceRequest r) {
    final hidden = _z37IsHidden(r);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        width: double.infinity,
        child: TextButton(
          onPressed: () => _z37Set(r, !hidden),
          child: Text(RequestHide.t(context, hidden ? 'restore' : 'hide'), style: TextStyle(color: Colors.grey.shade600)),
        ),
      ),
    );
  }

  Widget _z37Body(List<ServiceRequest> all) {
    final hid = widget.targeted ? <ServiceRequest>[] : all.where(_z37IsHidden).toList();
    final shown = _z37Show ? hid : all.where((r) => widget.targeted || !_z37IsHidden(r)).toList();
    final hasBar = !widget.targeted && (hid.isNotEmpty || _z37Show);
    if (shown.isEmpty && !hasBar) return _buildEmpty();
    final bar = hasBar
        ? Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: OutlinedButton(
              onPressed: () => setState(() => _z37Show = !_z37Show),
              child: Text(_z37Show
                  ? RequestHide.t(context, 'back')
                  : RequestHide.t(context, 'hidden_link', {'n': hid.length.toString()})),
            ))
        : const SizedBox.shrink();
    if (shown.isEmpty) {
      return ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 100), children: [
        bar,
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(child: Text(RequestHide.t(context, 'none'), style: TextStyle(color: Colors.grey.shade600))),
        ),
      ]);
    }
    final off = hasBar ? 1 : 0;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
      itemCount: shown.length + off,
      itemBuilder: (ctx, i) => (hasBar && i == 0) ? bar : _buildCard(shown[i - off]),
    );
  }

  /// Prepínač Otvorené | Moje záujmy (pod hlavičkou).
  PreferredSizeWidget _modeBar() {
    Widget chip(String label, bool selected, VoidCallback onTap) => Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.white.withOpacity(0.15),
            borderRadius: BorderRadius.circular(20)),
          child: Center(child: Text(label, style: TextStyle(
              fontSize: 13, fontWeight: FontWeight.bold,
              color: selected ? _kPrimary : Colors.white))))));
    return PreferredSize(
      preferredSize: const Size.fromHeight(48),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(children: [
          chip('interestsTabOpen'.tr(), !_showMine,
              () => setState(() => _showMine = false)),
          chip('interestsTabMine'.tr(), _showMine,
              () => setState(() => _showMine = true)),
        ])));
  }

  // v54-profile-gate: ponuku / záujem / obhliadku môže poslať len remeselník s vyplneným profilom.
  Future<bool> _ensureProfileReady() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    Map<String, dynamic> c = {};
    try {
      c = (await FirebaseFirestore.instance.collection('craftsmen').doc(user.uid).get()).data() ?? {};
    } catch (_) {
      return true; // sieťová chyba nesmie blokovať; server to overí znova
    }
    // Reagovať na dopyty smie len remeselník overený adminom.
    if (c['isVerified'] != true) {
      if (!mounted) return false;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('verify_gate_title'.tr()),
          content: Text('verify_gate_desc'.tr()),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text('profile_gate_ok'.tr()))],
        ),
      );
      return false;
    }
    bool has(dynamic v) => v != null && v.toString().trim().isNotEmpty;
    final skills = c['skills'];
    final hasProf = (skills is List && skills.isNotEmpty) || has(c['profession']);
    final ok = has(c['name']) && has(c['cityName']) && has(c['phone']) &&
        (c['hourlyRate'] != null || c['hourlyRateCustomer'] != null) && hasProf;
    if (ok) return true;
    if (!mounted) return false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('profile_gate_title'.tr()),
        content: Text('profile_gate_desc'.tr()),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text('profile_gate_ok'.tr()))],
      ),
    );
    return false;
  }

  Future<void> _expressInterest(ServiceRequest request) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    if (request.interestedCraftsmanIds.contains(user.uid)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('openRequests_already_snack'.tr()),
          backgroundColor: Colors.orange));
      return;
    }

    if (!await _zz55CalendarOk()) return; // zz55
    if (!mounted) return;

    // Do dopytu sa môže zapojiť len remeselník s kompletnými fakturačnými
    // údajmi (inak by zákazku nemohol prijať ani vyfakturovať).
    if (!await BillingProfileScreen.ensureReady(context, 'craftsman')) return;
    if (!await _ensureProfileReady()) return;
    if (!mounted) return;

    final messageController = TextEditingController();

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: SingleChildScrollView(child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // Handle
            Container(
              margin: const EdgeInsets.only(top: 8, bottom: 20),
              width: 40, height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2))),

            // Icon
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_kDeep, _kPrimary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight),
                shape: BoxShape.circle),
              child: const Icon(Icons.pan_tool_outlined,
                  color: Colors.white, size: 28)),
            const SizedBox(height: 14),

            // ✅ OPRAVA: .tr() pridané
            Text('openRequests_interest_title'.tr(),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text('openRequests_interest_subtitle'.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13,
                    color: Colors.grey.shade500, height: 1.5)),
            const SizedBox(height: 20),

            // Info box
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _kBg,
                borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Icon(Icons.info_outline,
                    size: 16, color: _kPrimary.withOpacity(0.7)),
                const SizedBox(width: 10),
                Expanded(child: Text(
                  'openRequests_interest_info'.tr(),
                  style: TextStyle(fontSize: 12,
                      color: Colors.grey.shade600, height: 1.5))),
              ])),
            const SizedBox(height: 16),

            // Správa
            TextField(
              controller: messageController,
              maxLines: 3, maxLength: 200,
              decoration: InputDecoration(
                hintText: 'openRequests_message_hint'.tr(),
                filled: true, fillColor: Colors.grey.shade50,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey.shade200)),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey.shade200)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                        color: _kPrimary, width: 2)))),
            const SizedBox(height: 16),

            Row(children: [
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, false),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('cancel'.tr(),
                      style: TextStyle(fontWeight: FontWeight.w600,
                          color: Colors.black54)))))),
              const SizedBox(width: 12),
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, true),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_kDeep, _kPrimary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [BoxShadow(
                      color: _kPrimary.withOpacity(0.3),
                      blurRadius: 8, offset: const Offset(0, 3))]),
                  child: Center(child: Text('openRequests_interest_confirm'.tr(),
                      style: const TextStyle(color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 15)))))),
            ]),
          ])))));

    if (confirmed != true || !mounted) return;

    try {
      final craftsmanDoc = await FirebaseFirestore.instance
          .collection('craftsmen').doc(user.uid).get();
      final craftsmanName =
          craftsmanDoc.data()?['name'] ?? user.email ?? '';

      await ServiceRequestService.expressInterest(
        requestId:     request.id,
        craftsmanId:   user.uid,
        craftsmanName: craftsmanName,
        message: messageController.text.trim().isEmpty
            ? null : messageController.text.trim(),
      );

      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('openRequests_interest_snack'.tr()),
              backgroundColor: Colors.green));
      await _maybeAskToSetCalendar();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'error'.tr()}: $e'),
              backgroundColor: Colors.red));
    }
  }

  // ── Odhlásenie zo záujmu (dopyt bez cenovej ponuky) ────────────────────────
  Future<void> _withdrawInterest(ServiceRequest r) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('interestWithdraw_title'.tr()),
        content: Text('interestWithdraw_confirm'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('interestWithdraw_btn'.tr(),
                  style: const TextStyle(color: Colors.red))),
        ]));
    if (ok != true) return;
    try {
      await ServiceRequestService.withdrawInterest(
          requestId: r.id, craftsmanId: uid);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('interestWithdraw_snack'.tr()),
          backgroundColor: Colors.green));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${'error'.tr()}: $e'),
          backgroundColor: Colors.red));
    }
  }

  // v195za: odmietnutie cieleného dopytu (zákazník dostane upozornenie)
  Future<void> _declineTargeted(ServiceRequest r) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('targetedDeclineTitle'.tr()),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('targetedDeclineConfirm'.tr()),
          const SizedBox(height: 12),
          TextField(controller: reason, maxLength: 200, maxLines: 2,
              decoration: InputDecoration(
                  hintText: 'targetedDeclineReasonHint'.tr(),
                  border: const OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('targetedDeclineBtn'.tr(),
                  style: const TextStyle(color: Colors.red))),
        ]));
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ServiceRequestService.declineTargeted(r.id, reason: reason.text);
      messenger.showSnackBar(SnackBar(
          content: Text('targetedDeclineSnack'.tr()),
          backgroundColor: Colors.green));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red));
    }
  }

  // ── Pripomenutie kalendára ─────────────────────────────────────────────────
  // Zákazku (aj z cenovej ponuky) možno vytvoriť len na voľný termín, takže
  // remeselník bez kalendára nemôže byť objednaný. Po prejavení záujmu/ponuke
  // ho na to upozorníme — ale len ak nemá žiadne voľné termíny v budúcnosti.
  Future<bool> _hasFutureSlots(String uid) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('craftsmen').doc(uid)
          .collection('availability').doc('slots').get();
      if (!doc.exists) return false;
      final now = DateTime.now();
      final today = '${now.year}-${now.month.toString().padLeft(2, '0')}'
          '-${now.day.toString().padLeft(2, '0')}';
      final re = RegExp(r'^\d{4}-\d{2}-\d{2}$');
      for (final e in (doc.data() ?? {}).entries) {
        if (!re.hasMatch(e.key) || e.key.compareTo(today) < 0) continue;
        if (e.value is List && (e.value as List).isNotEmpty) return true;
      }
      return false;
    } catch (_) {
      return true; // pri chybe radšej nič nezobrazuj
    }
  }

  Future<void> _maybeAskToSetCalendar() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || !mounted) return;
    if (await _hasFutureSlots(uid) || !mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('interestCal_title'.tr()),
        content: Text('interestCal_desc'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('interestCal_later'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('interestCal_btn'.tr(),
                  style: const TextStyle(fontWeight: FontWeight.bold))),
        ]));
    if (go == true && mounted) {
      Navigator.push(context, MaterialPageRoute(
          builder: (_) => const CraftsmanCalendarScreen()));
    }
  }

  // zz55: kalendar je povinny - bez volnych terminov sa neda prejavit zaujem ani poslat ponuku
  Future<bool> _zz55CalendarOk() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return false;
    if (await _hasFutureSlots(uid)) return true;
    if (!mounted) return false;
    final set = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text('zz55_cal_title'.tr()),
        content: Text('zz55_cal_desc'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('zz55_cal_cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('zz55_cal_set'.tr(),
                  style: const TextStyle(fontWeight: FontWeight.bold))),
        ]));
    if (set == true && mounted) {
      await Navigator.push(context, MaterialPageRoute(
          builder: (_) => const CraftsmanCalendarScreen()));
    }
    return false;
  }

  // ── Cenová ponuka ──────────────────────────────────────────────────────────
  Future<void> _openQuoteSheet(ServiceRequest r, Quote? existing) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    if (!await BillingProfileScreen.ensureReady(context, 'craftsman')) return;
    if (!await _ensureProfileReady()) return;
    if (!mounted) return;
    // zz55: kalendar je povinny
    if (!await _zz55CalendarOk()) return;
    if (!mounted) return;

    final craftsmanDoc = await FirebaseFirestore.instance
        .collection('craftsmen').doc(user.uid).get();
    final name = (craftsmanDoc.data()?['name'] as String?) ?? user.email ?? '';
    if (!mounted) return;

    final quote = await showModalBottomSheet<Quote>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _QuoteSheet(
          request: r, existing: existing,
          craftsmanId: user.uid, craftsmanName: name),
    );
    if (quote == null || !mounted) return;

    try {
      await ServiceRequestService.submitQuote(requestId: r.id, quote: quote);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('quote_sent_snack'.tr()),
          backgroundColor: Colors.green));
      await _maybeAskToSetCalendar();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${'error'.tr()}: $e'),
          backgroundColor: Colors.red));
    }
  }

  // v195zh-h: zmena dopytu po záujme / ponuke – potvrdiť alebo upraviť
  Future<void> _reconfirmOffer(ServiceRequest r) async {
    try {
      await ServiceRequestService.reconfirmOffer(r.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('offer_reconfirmed'.tr()),
          backgroundColor: Colors.green));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red));
    }
  }

  Widget _buildEditBanner(ServiceRequest r, int level, {Quote? q}) {
    final stale = level == 2;
    final c = stale ? Colors.orange : _kPrimary;
    final hasOffer = q != null || r.quoteRequired;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withOpacity(0.4))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (stale) ...[
          Text('offer_stale_title'.tr(),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800,
                  color: Colors.orange.shade800)),
          const SizedBox(height: 4),
        ],
        Text((stale
                ? (hasOffer ? 'offer_stale_body_quote' : 'offer_stale_body_interest')
                : 'offer_minor_body').tr(),
            style: TextStyle(fontSize: 12.5, height: 1.4,
                color: stale ? Colors.orange.shade900 : _kPrimary)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton(
            onPressed: () => _reconfirmOffer(r),
            child: Text((stale ? 'offer_stale_confirm' : 'offer_minor_ok').tr()))),
          if (stale && q != null && !r.quoteExpired) ...[
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(
              onPressed: () => _openQuoteSheet(r, q),
              child: Text('quote_edit'.tr()))),
          ],
        ]),
      ]));
  }

  Future<void> _withdrawQuote(ServiceRequest r) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text('quote_withdraw_confirm'.tr()),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr())),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('quote_withdraw'.tr())),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ServiceRequestService.withdrawQuote(
          requestId: r.id, craftsmanId: uid);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('quote_withdrawn_snack'.tr()),
          backgroundColor: Colors.orange));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${'error'.tr()}: $e'),
          backgroundColor: Colors.red));
    }
  }

  // ── Obhliadka (dopyt s quoteBasis == 'inspection') ─────────────────────────
  Future<void> _expressInspectionInterest(ServiceRequest r) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    if (!await _zz55CalendarOk()) return; // zz55
    if (!mounted) return;
    if (!await BillingProfileScreen.ensureReady(context, 'craftsman')) return;
    if (!await _ensureProfileReady()) return;
    if (!mounted) return;
    final mkt = await InspectionService.marketOf(user.uid);
    final fee = await InspectionService.fee(market: mkt);
    final dep = await InspectionService.depositConfig(mkt); // zz26
    if (!mounted) return;
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('inspection_interest_title'.tr()),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(dep.enabled
              ? DepositTexts.of(context, 'cm_interest_body', args: {
                  'fee': Markets.format(fee, marketCode: mkt),
                  'payout': Markets.format(fee - dep.susedkoFee, marketCode: mkt),
                  'keep': Markets.format(dep.susedkoFee, marketCode: mkt)})
              : InspectionService.localize('inspection_interest_body'.tr(
                  namedArgs: {'fee': fee.toStringAsFixed(0)}), mkt),
              style: const TextStyle(fontSize: 13, height: 1.4)),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl, maxLines: 2, maxLength: 200,
            decoration: InputDecoration(
                labelText: 'inspection_proposed_dates'.tr(),
                hintText: 'inspection_proposed_dates_hint'.tr())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('inspection_interest_send'.tr())),
        ]));
    if (ok != true || !mounted) return;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('craftsmen').doc(user.uid).get();
      final name = (doc.data()?['name'] as String?) ?? user.email ?? '';
      await InspectionService.expressInspectionInterest(
          requestId: r.id, craftsmanId: user.uid,
          craftsmanName: name, proposedDates: ctrl.text);
      await ServiceRequestService.expressInterest(
          requestId: r.id, craftsmanId: user.uid, craftsmanName: name,
          message: ctrl.text.trim().isEmpty ? null : ctrl.text.trim());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('inspection_interest_sent'.tr()),
          backgroundColor: Colors.green));
      await _maybeAskToSetCalendar();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _withdrawInspectionInterest(ServiceRequest r) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await InspectionService.withdrawInspectionInterest(r.id, uid);
      await ServiceRequestService.withdrawInterest(
          requestId: r.id, craftsmanId: uid);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
    }
  }

  // zz7: kontakt na zakaznika (+ jednorazove dopisanie kontaktov k starsej obhliadke)
  final Set<String> _zz7Refreshed = {};
  List<Widget> _zz7Contact(Inspection i, ServiceRequest r) {
    final c = i.customerContact;
    if (c == null) {
      if (_zz7Refreshed.add(i.id)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          InspectionService.refreshContacts(i.id).catchError((_) {});
        });
      }
      return const [];
    }
    final addr = (r.address ?? '').trim();
    return [
      InspectionContactCard(
          title: 'insp_contact_customer'.tr(),
          name: c['name']?.toString(),
          phone: c['phone']?.toString(),
          address: addr.isEmpty ? null : addr,
          cityOnlyHint: addr.isNotEmpty && !RegExp(r'\d').hasMatch(addr)),
    ];
  }

  // zz7: remeselnik navrhne 1 az 3 terminy v kalendari, zakaznik jeden potvrdi
  // zz28: zmena potvrdeného termínu dohodou (model "deposit"; inde platí pôvodné navrhovanie termínov)
  Future<void> _requestVisitChange(Inspection ins) async {
    if (!ins.canChangeVisit) {
      final m = ins.rescheduleCount >= Inspection.maxReschedules ? 'limit' : 'too_late';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(VisitChange.t(context, m))));
      return;
    }
    final slots = await VisitChange.pickSlots(context);
    if (slots == null || slots.isEmpty || !mounted) return;
    await _callInspection(() async {
      await InspectionService.requestVisitChange(ins.id, slots);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(VisitChange.t(context, 'sent')), backgroundColor: Colors.green));
      }
    });
  }

  // zz29: "Som na mieste" a "Zákazník nie je doma"
  List<Widget> _arrivalBox(Inspection i) {
    if (!(i.isDeposit && i.status == 'paid' && i.visitAt != null)) return const [];
    if (i.arrivedAt == null) {
      if (DateTime.now().isAfter(i.visitAt!.add(const Duration(hours: 3)))) return const [];
      return [
        Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: ElevatedButton.icon(
                onPressed: () {
                  if (!i.canMarkArrived) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(VisitArrival.t(context, 'arrive_early'))));
                    return;
                  }
                  _callInspection(() async {
                    await InspectionService.markArrived(i.id);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(VisitArrival.t(context, 'arrived_done')),
                          backgroundColor: Colors.green));
                    }
                  });
                },
                icon: const Icon(Icons.place_outlined, size: 16),
                label: Text(VisitArrival.t(context, 'arrive_btn')))),
      ];
    }
    return [
      Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(VisitArrival.t(context, 'arrived_done'),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
      OutlinedButton.icon(
          onPressed: () async {
            if (!i.canReportNotHome) {
              ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(VisitArrival.t(context, 'not_home_wait'))));
              return;
            }
            final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                      content: Text(VisitArrival.t(ctx, 'not_home_confirm', args: {
                        'payout': Markets.format(i.lateCraftsmanAmount, marketCode: i.market)})),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('cancel'.tr())),
                        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('confirm'.tr())),
                      ],
                    ));
            if (ok != true || !mounted) return;
            _callInspection(() async {
              await InspectionService.reportNotHome(i.id);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(VisitArrival.t(context, 'not_home_sent'))));
              }
            });
          },
          icon: const Icon(Icons.home_outlined, size: 16),
          label: Text(VisitArrival.t(context, 'not_home_btn'))),
      const SizedBox(height: 6),
    ];
  }

  List<Widget> _visitChangeBox(Inspection i) {
    if (i.status != 'paid' || i.visitAt == null) return const [];
    final fmt = DateFormat('EEE d.M.y HH:mm');
    if (i.hasOpenChange && i.changeBy == 'customer') {
      return [
        Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(VisitChange.t(context, 'asked_by_customer'),
                style: const TextStyle(fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w600))),
        for (var si = 0; si < i.changeSlots.length; si++)
          Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: ElevatedButton.icon(
                  onPressed: () => _callInspection(() async {
                        await InspectionService.respondVisitChange(i.id, index: si);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(VisitChange.t(context, 'accepted')),
                              backgroundColor: Colors.green));
                        }
                      }),
                  icon: const Icon(Icons.event_available, size: 16),
                  label: Text(fmt.format(i.changeSlots[si])))),
        OutlinedButton(
            onPressed: () => _callInspection(() async {
                  await InspectionService.respondVisitChange(i.id, decline: true);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(VisitChange.t(context, 'declined'))));
                  }
                }),
            child: Text(VisitChange.t(context, 'keep_original'))),
      ];
    }
    if (i.hasOpenChange && i.changeBy == 'craftsman') {
      return [
        Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('${VisitChange.t(context, 'pending_mine')}\n${i.changeSlots.map(fmt.format).join('\n')}',
                style: TextStyle(fontSize: 12, height: 1.4, color: Colors.grey.shade700))),
      ];
    }
    return const [];
  }

  Future<void> _proposeSlots(Inspection ins) async {
    if (ins.isDeposit && ins.visitAt != null) return _requestVisitChange(ins); // zz28
    final slots = <DateTime>[];
    final fmt = DateFormat('EEE d.M.y HH:mm');
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
              Future<void> add() async {
                final now = DateTime.now();
                final d = await showDatePicker(
                    context: ctx,
                    initialDate: now.add(const Duration(days: 1)),
                    firstDate: now,
                    lastDate: now.add(const Duration(days: 60)));
                if (d == null) return;
                final t = await showTimePicker(
                    context: ctx,
                    initialTime: const TimeOfDay(hour: 10, minute: 0));
                if (t == null) return;
                final dt = DateTime(d.year, d.month, d.day, t.hour, t.minute);
                if (dt.isBefore(DateTime.now()) || slots.contains(dt)) return;
                setS(() {
                  slots.add(dt);
                  slots.sort();
                });
              }

              return AlertDialog(
                title: Text('insp_propose_title'.tr()),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final s in slots)
                    ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.event, size: 18),
                        title: Text(fmt.format(s)),
                        trailing: IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => setS(() => slots.remove(s)))),
                  if (slots.length < 3)
                    OutlinedButton.icon(
                        onPressed: add,
                        icon: const Icon(Icons.add, size: 16),
                        label: Text('insp_propose_add'.tr())),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text('cancel'.tr())),
                  TextButton(
                      onPressed: slots.isEmpty
                          ? null
                          : () => Navigator.pop(ctx, true),
                      child: Text('insp_propose_send'.tr())),
                ],
              );
            }));
    if (ok != true || slots.isEmpty || !mounted) return;
    await _callInspection(() async {
      await InspectionService.proposeSlots(ins.id, slots);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('insp_propose_sent'.tr()),
            backgroundColor: Colors.green));
      }
    });
  }

  Future<void> _scheduleInspection(Inspection ins) async {
    final now = DateTime.now();
    final d = await showDatePicker(
        context: context, initialDate: now.add(const Duration(days: 1)),
        firstDate: now, lastDate: now.add(const Duration(days: 60)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(
        context: context, initialTime: const TimeOfDay(hour: 10, minute: 0));
    if (t == null) return;
    try {
      await InspectionService.schedule(
          ins.id, DateTime(d.year, d.month, d.day, t.hour, t.minute));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
    }
  }

  // zz26: remeselník ruší obhliadku (model "deposit": záznam o zrušení po potvrdení)
  Future<void> _cancelAsCraftsman(Inspection i) async {
    if (i.isDeposit) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(DepositTexts.of(context, 'cm_cancel_confirm')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: Text('cancel'.tr())),
            TextButton(onPressed: () => Navigator.pop(ctx, true),
                child: Text('confirm'.tr())),
          ]));
      if (ok != true || !mounted) return;
    }
    await _callInspection(() => InspectionService.cancel(i.id));
  }

  Future<void> _callInspection(Future<dynamic> Function() fn) async {
    try {
      await fn();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
    }
  }

  /// Nový model: remeselník potvrdí prijatie poplatku za obhliadku od zákazníka.
  List<Widget> _cashButtons(Inspection i) {
    if (!i.isDirect || i.cashReceivedAt != null) return const [];
    return [
      ElevatedButton.icon(
          onPressed: () async {
            // v49-cash: prevod alebo hotovosť
            final method = await showDialog<String>(
                context: context,
                builder: (ctx) => AlertDialog(
                    content: Text('cm_insp_cash_confirm'.tr() + '\n\n' + 'cm_cr_method_title'.tr()),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx),
                          child: Text('cancel'.tr())),
                      TextButton(onPressed: () => Navigator.pop(ctx, 'transfer'),
                          child: Text('cm_cr_method_transfer'.tr())),
                      TextButton(onPressed: () => Navigator.pop(ctx, 'cash'),
                          child: Text('cm_cr_method_cash'.tr())),
                    ]));
            if (method == null) return;
            await _callInspection(() => InspectionService.confirmCashReceived(i.id, method: method));
          },
          icon: const Icon(Icons.payments_outlined, size: 16),
          label: Text('cm_insp_cash_btn'.tr())),
      const SizedBox(height: 6),
    ];
  }

  Widget _insBox(Color c, IconData icon, String text, List<Widget> actions) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: c.withOpacity(0.07),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.withOpacity(0.3))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 16, color: c),
            const SizedBox(width: 8),
            Expanded(child: Text(text,
                style: const TextStyle(fontSize: 12.5, height: 1.4))),
          ]),
          if (actions.isNotEmpty) ...[const SizedBox(height: 8), ...actions],
        ]));

  Widget _buildInspectionAction(ServiceRequest r, String? customerReply) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const SizedBox.shrink();
    final fmt = DateFormat('d.M.y HH:mm');
    return StreamBuilder<InspectionOffer?>(
      stream: InspectionService.watchMyOffer(r.id, uid),
      builder: (ctx, offerSnap) => StreamBuilder<Inspection?>(
        stream: InspectionService.watch(InspectionService.idOf(r.id, uid)),
        builder: (ctx2, insSnap) {
          final offer = offerSnap.data;
          final ins = insSnap.data;
          final active = ins != null && ins.status != 'awaiting_payment' &&
              ins.status != 'refunded';

          if (!active) {
            if (offer == null) {
              return GestureDetector(
                onTap: () => _expressInspectionInterest(r),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                        colors: [_kDeep, _kPrimary]),
                    borderRadius: BorderRadius.circular(12)),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.home_repair_service_outlined,
                        size: 16, color: Colors.white),
                    const SizedBox(width: 8),
                    Flexible(child: Text('inspection_interest_btn'.tr(),
                        style: const TextStyle(color: Colors.white,
                            fontWeight: FontWeight.bold, fontSize: 13))),
                  ])));
            }
            return _insBox(Colors.green, Icons.check_circle_outline,
                ins?.status == 'refunded'
                    ? 'inspection_craftsman_refunded'.tr()
                    : 'inspection_interest_waiting'.tr(),
                [OutlinedButton(
                    onPressed: () => _withdrawInspectionInterest(r),
                    child: Text('inspection_interest_withdraw'.tr()))]);
          }

          final i = ins!;
          switch (i.status) {
            case 'paid':
              return _insBox(_kPrimary, Icons.event_available_outlined,
                  i.visitAt != null
                      ? 'insp_visit_confirmed'.tr(namedArgs: {'date': fmt.format(i.visitAt!)})
                      : i.proposedSlots.isNotEmpty
                          ? '${'insp_propose_waiting'.tr()}\n${i.proposedSlots.map((d) => fmt.format(d)).join('\n')}'
                          : i.slotsRejectedAt != null
                              ? '${'insp_slots_rejected'.tr()}${(i.customerSlotNote ?? '').isEmpty ? '' : '\n${i.customerSlotNote}'}'
                              : (i.isDirect ? 'cm_insp_craftsman_chosen'.tr() : 'inspection_craftsman_paid'.tr()),
                  [
                    ..._zz7Contact(i, r),
                    ..._arrivalBox(i), // zz29
                    ..._visitChangeBox(i), // zz28
                    if (i.isDeposit) // zz26
                      Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                              i.noShowReportedAt != null
                                  ? DepositTexts.of(context, 'cm_noshow_note')
                                  : DepositTexts.of(context, 'cm_paid_info', args: {
                                      'fee': Markets.format(i.fee, marketCode: i.market),
                                      'payout': Markets.format(i.craftsmanPayout, marketCode: i.market)}),
                              style: TextStyle(fontSize: 12, height: 1.4,
                                  color: i.noShowReportedAt != null ? Colors.red.shade700 : Colors.grey.shade700))),
                    ..._cashButtons(i),
                    OutlinedButton.icon(
                        onPressed: () => _proposeSlots(i),
                        icon: const Icon(Icons.event, size: 16),
                        label: Text(i.visitAt != null || i.proposedSlots.isNotEmpty
                            ? 'insp_propose_again'.tr()
                            : 'insp_propose_btn'.tr())),
                    const SizedBox(height: 6),
                    ElevatedButton.icon(
                        onPressed: () => _callInspection(
                            () => InspectionService.markDone(i.id)),
                        icon: const Icon(Icons.done_all, size: 16),
                        label: Text('inspection_mark_done'.tr())),
                    TextButton(
                        onPressed: () => _cancelAsCraftsman(i),
                        child: Text('inspection_craftsman_cancel'.tr())),
                  ]);
            case 'visited':
              return _insBox(Colors.orange, Icons.hourglass_top,
                  'inspection_craftsman_visited'.tr(), _cashButtons(i));
            case 'confirmed':
              if (i.lateCancelled) {
                return _insBox(Colors.grey, Icons.info_outline,
                    i.isDeposit
                        ? DepositTexts.of(context, 'cm_late_cancel', args: {
                            'payout': Markets.format(i.craftsmanPayout, marketCode: i.market)})
                        : 'inspection_craftsman_late_cancel'.tr(), const []);
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _insBox(Colors.green, Icons.check_circle_outline,
                    '${'inspection_craftsman_confirmed'.tr()}${i.quoteDueAt != null ? ' (${DateFormat('d.M.y').format(i.quoteDueAt!)})' : ''}',
                    _cashButtons(i)),
                const SizedBox(height: 8),
                StreamBuilder<Quote?>(
                  stream: ServiceRequestService.watchMyQuote(r.id, uid),
                  builder: (c3, qs) =>
                      _buildQuoteAction(r, qs.data != null, customerReply)),
              ]);
            case 'quote_accepted':
              return _insBox(Colors.green, Icons.check_circle_outline,
                  'inspection_craftsman_accepted'.tr(), const []);
          }
          return const SizedBox.shrink();
        }));
  }

  String _eur(double v, [String sym = '€']) => '${v.toStringAsFixed(2)} $sym';

  bool _isG(ServiceRequest r) =>
      isGoodsProfession(r.profession) || r.professions.any(isGoodsProfession);

  Widget _buildQuoteAction(
      ServiceRequest r, bool sent, String? customerReply) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const SizedBox.shrink();

    // Termín uplynul a ponuka nebola odoslaná.
    if (!sent && r.quoteExpired) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(12)),
        child: Center(child: Text('quote_deadline_passed'.tr(),
            style: TextStyle(fontSize: 12.5,
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w600))));
    }

    if (!sent) {
      return GestureDetector(
        onTap: () => _openQuoteSheet(r, null),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [_kDeep, _kPrimary],
              begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [BoxShadow(
              color: _kPrimary.withOpacity(0.3),
              blurRadius: 6, offset: const Offset(0, 3))]),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.request_quote_outlined,
                size: 15, color: Colors.white),
            const SizedBox(width: 8),
            Text('quote_send'.tr(),
                style: const TextStyle(color: Colors.white,
                    fontWeight: FontWeight.bold, fontSize: 13)),
          ])));
    }

    return StreamBuilder<Quote?>(
      stream: ServiceRequestService.watchMyQuote(r.id, uid),
      builder: (ctx, snap) {
        final q = snap.data;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.green.shade200)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.check_circle_rounded,
                    size: 15, color: Colors.green.shade700),
                const SizedBox(width: 6),
                Text('quote_sent'.tr(),
                    style: TextStyle(fontSize: 12.5,
                        color: Colors.green.shade700,
                        fontWeight: FontWeight.w700)),
              ]),
              if (q != null) ...[
                const SizedBox(height: 6),
                Text(
                  '${(_isG(r) ? (r.profession.toString().startsWith('prof_prenajom_') ? 'quote_rent_short' : 'quote_goods_short') : (isRideProfession(r.profession.toString()) ? 'quote_ride_short' : 'quote_labor_short')).tr()} ${_eur(q.labor, r.currencySymbol)}'
                  '${q.material > 0 ? ' + ${(_isG(r) ? 'quote_postage_short' : (isRideProfession(r.profession.toString()) ? 'quote_ride_extra_short' : 'quote_material_short')).tr()} ${_eur(q.material, r.currencySymbol)}' : ''}'
                  ' = ${_eur(q.craftsmanNet, r.currencySymbol)} ${'quote_without_vat'.tr()}',
                  style: TextStyle(fontSize: 12.5,
                      color: Colors.green.shade800, height: 1.4)),
              ],
            ])),
          if (ServiceRequestService.offerEditLevel(r.rawData, uid, quote: q) > 0) ...[ // v195zh-i
            const SizedBox(height: 8),
            _buildEditBanner(r, ServiceRequestService.offerEditLevel(r.rawData, uid, quote: q), q: q),
          ],
          const SizedBox(height: 8),
          Row(children: [
            if (!r.quoteExpired && q != null)
              Expanded(child: OutlinedButton.icon(
                onPressed: () => _openQuoteSheet(r, q),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text('quote_edit'.tr()))),
            if (!r.quoteExpired && q != null) const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(
              onPressed: () => _withdrawQuote(r),
              icon: const Icon(Icons.undo, size: 16),
              label: Text('quote_withdraw'.tr()))),
          ]),
          if (customerReply != null && customerReply.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _kPrimary.withOpacity(0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _kPrimary.withOpacity(0.2))),
              child: Text('${'customerReplyLabel'.tr()}: $customerReply',
                  style: const TextStyle(fontSize: 12.5,
                      color: _kPrimary, height: 1.4))),
          ],
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) return _embeddedBody();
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
                        Text('openRequests_title'.tr(),
                          style: const TextStyle(
                            color: Colors.white, fontSize: 22,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5)),
                        const SizedBox(height: 2),
                        Text('openRequests_subtitle'.tr(),
                          style: const TextStyle(
                            color: Colors.white70, fontSize: 13)),
                      ]),
                  ),
                ])),
            ),
            bottom: _modeBar(),
          ),
        ],
        body: _showMine
            ? const CraftsmanInterestsList()
            : _loadingProfessions
            ? const Center(
                child: CircularProgressIndicator(color: _kPrimary))
            : _myProfessions.isEmpty
                ? _buildNoProfessions()
                : StreamBuilder<List<ServiceRequest>>(
                    stream: ServiceRequestService
                        .watchOpenRequests(_myProfessions, mode: widget.targeted ? 1 : 0), // v195z
                    builder: (ctx, snap) {
                      if (snap.connectionState ==
                          ConnectionState.waiting) {
                        return const Center(
                            child: CircularProgressIndicator(
                                color: _kPrimary));
                      }
                      return _z37Body(snap.data ?? []); // zz37
                    }),
      ),
    );
  }

  /// Verzia bez hlavičky (vnútri CraftsmanRequestsHub).
  Widget _embeddedBody() => _loadingProfessions
      ? const Center(child: CircularProgressIndicator(color: _kPrimary))
      : _myProfessions.isEmpty
          ? _buildNoProfessions()
          : StreamBuilder<List<ServiceRequest>>(
              stream: ServiceRequestService.watchOpenRequests(_myProfessions, mode: widget.targeted ? 1 : 0), // v195z
              builder: (ctx, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(
                      child: CircularProgressIndicator(color: _kPrimary));
                }
                return _z37Body(snap.data ?? []); // zz37
              });

  // ── Prázdne stavy ──────────────────────────────────────────────────────────
  Widget _buildNoProfessions() => SingleChildScrollView(
    padding: const EdgeInsets.all(32),
    child: Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: _kPrimary.withOpacity(0.07),
            shape: BoxShape.circle),
          child: Icon(Icons.handyman_outlined,
              size: 48, color: _kPrimary.withOpacity(0.4))),
        const SizedBox(height: 16),
        Text('openRequests_no_professions'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.bold,
                fontSize: 16, color: Color(0xFF1E293B))),
        const SizedBox(height: 6),
        Text('openRequests_no_professions_desc'.tr(),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13,
                color: Colors.grey.shade500, height: 1.5)),
      ])));

  Widget _buildEmpty() => widget.targeted ? _buildTargetedEmpty() : _buildOpenEmpty(); // v195z

  Widget _buildTargetedEmpty() => SingleChildScrollView(
    padding: const EdgeInsets.all(32),
    child: Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: _kPrimary.withOpacity(0.07),
            shape: BoxShape.circle),
          child: Icon(Icons.request_quote_outlined,
              size: 48, color: _kPrimary.withOpacity(0.4))),
        const SizedBox(height: 16),
        Text('targetedEmpty'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.bold,
                fontSize: 16, color: Color(0xFF1E293B))),
        const SizedBox(height: 6),
        Text('targetedEmptyDesc'.tr(),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13,
                color: Colors.grey.shade500, height: 1.5)),
      ])));

  Widget _buildOpenEmpty() => SingleChildScrollView(
    padding: const EdgeInsets.all(32),
    child: Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: _kPrimary.withOpacity(0.07),
            shape: BoxShape.circle),
          child: Icon(Icons.campaign_outlined,
              size: 48, color: _kPrimary.withOpacity(0.4))),
        const SizedBox(height: 16),
        Text('openRequests_empty'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.bold,
                fontSize: 16, color: Color(0xFF1E293B))),
        const SizedBox(height: 6),
        Text('openRequests_empty_desc'.tr(),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13,
                color: Colors.grey.shade500, height: 1.5)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: _kPrimary.withOpacity(0.08),
            borderRadius: BorderRadius.circular(20)),
          child: Text(
            _myProfessions.map((p) => p.tr()).join(' · '),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12,
                color: _kPrimary, fontWeight: FontWeight.w500))),
      ])));

  // ── Karta zákazky ──────────────────────────────────────────────────────────
  Widget _buildCard(ServiceRequest r) {
    final user = FirebaseAuth.instance.currentUser;
    final alreadyInterested = user != null &&
        r.interestedCraftsmanIds.contains(user.uid);
    final interestCount = r.interestedCraftsmanIds.length;
    final myInterestData = user != null
        ? r.rawData['interest_${user.uid}'] as Map<String, dynamic>?
        : null;
    final customerReply = myInterestData?['customerReply'] as String?;

    // ✅ OPRAVA: profession key preložený cez .tr()
    final profLabel = r.profession.startsWith('prof_')
        ? r.profession.tr() : r.profession;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: alreadyInterested
              ? Colors.green.withOpacity(0.3)
              : _kPrimary.withOpacity(0.1),
          width: alreadyInterested ? 1.5 : 1),
        boxShadow: [BoxShadow(
          color: _kPrimary.withOpacity(0.05),
          blurRadius: 16, offset: const Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

        // ── Header ───────────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: BoxDecoration(
            color: _kPrimary.withOpacity(0.04),
            borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20))),
          child: Row(children: [
            // profesia chip
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_kDeep, _kPrimary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(20)),
              child: Text(profLabel,
                  style: const TextStyle(color: Colors.white,
                      fontSize: 12, fontWeight: FontWeight.bold))),
            const SizedBox(width: 6),
            // kategória — Expanded aby nepretiekla
            Expanded(child: Text(r.category.isEmpty ? '' : r.category.tr(),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: Colors.grey.shade600, fontSize: 12))),
            const SizedBox(width: 6),
            // čas
            Row(children: [
              Icon(Icons.access_time_rounded,
                  size: 11, color: Colors.grey.shade400),
              const SizedBox(width: 3),
              Text(_formatDate(r.createdAt),
                  style: TextStyle(
                      color: Colors.grey.shade400, fontSize: 11)),
            ]),
          ])),

        // ── Obsah ─────────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [

            RequestFacts(description: r.description), // v195y
            const SizedBox(height: 10),

            if (r.address != null)
              _row(Icons.location_on_outlined, r.address!),
            if (r.budget != null)
              _row(Icons.euro_outlined,
                  InspectionService.localize('openRequests_budget'.tr(namedArgs: {
                    'amount': r.budget!.toStringAsFixed(0),
                  }), r.market)),
            _row(Icons.schedule_outlined, _timeframeLabel(r.timeframe)),
            if (r.rawData['fulfillment'] is String)
              _row(Icons.local_shipping_outlined, 'ful_${r.rawData['fulfillment']}'.tr()),
            if (r.quoteRequired && !isGoodsProfession(r.profession))
              _row(r.quoteByInspection
                      ? Icons.home_repair_service_outlined
                      : Icons.attach_file,
                  r.quoteByInspection
                      ? 'inspection_chip_visit'.tr()
                      : 'inspection_chip_docs'.tr()),
            if (!r.quoteRequired)
              _row(Icons.schedule_outlined,
                  r.estimatedScope == null
                      ? 'inspection_chip_hourly'.tr()
                      : '${'inspection_chip_hourly'.tr()} · ${'scope_${r.estimatedScope}'.tr()}'),
            if (r.documentUrls.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 4),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final d in r.documentUrls)
                    ActionChip(
                      avatar: const Icon(Icons.description_outlined, size: 16),
                      label: Text(d['name'] ?? 'document',
                          overflow: TextOverflow.ellipsis),
                      onPressed: () => launchUrl(Uri.parse(d['url'] ?? ''),
                          mode: LaunchMode.externalApplication)),
                ])),
            if (r.quoteRequired)
              _row(Icons.request_quote_outlined,
                  r.quoteDeadline == null
                      ? 'quote_required_chip'.tr()
                      : '${'quote_required_chip'.tr()} · ${'quote_deadline_until'.tr(namedArgs: {'date': formatQuoteDate(r.quoteDeadline!)})}'),

            if (r.photoUrls.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 76,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: r.photoUrls.length,
                  itemBuilder: (ctx, i) => Container(
                    margin: const EdgeInsets.only(right: 8),
                    width: 76, height: 76,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      image: DecorationImage(
                          image: NetworkImage(r.photoUrls[i]),
                          fit: BoxFit.cover))))),
            ],

            const SizedBox(height: 14),

            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // Záujemci badge
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: interestCount > 0
                      ? Colors.orange.withOpacity(0.1)
                      : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: interestCount > 0
                        ? Colors.orange.withOpacity(0.3)
                        : Colors.grey.shade200)),
                child: Row(children: [
                  Icon(Icons.people_outline,
                      size: 14,
                      color: interestCount > 0
                          ? Colors.orange : Colors.grey.shade400),
                  const SizedBox(width: 6),
                  Flexible(child: Text(
                    interestCount > 0
                        ? 'openRequests_interested_count'.tr(
                            namedArgs: {'count': interestCount.toString()})
                        : (r.rawData['targetCraftsmanId'] != null ? 'bc_target_for_you' : 'waitingForCraftsmen').tr(), // v176
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: interestCount > 0
                            ? Colors.orange.shade700
                            : Colors.grey.shade500))),
                ])),
              const SizedBox(height: 8),
              if (!alreadyInterested) RequestInfoAsk(requestId: r.id, hourly: !r.quoteRequired), // zz36 zz37
              if (!alreadyInterested && !widget.targeted) _z37Button(r), // zz37
              // Tlačidlo záujmu
              r.quoteByInspection
                  ? _buildInspectionAction(r, customerReply)
                  : r.quoteRequired
                  ? _buildQuoteAction(r, alreadyInterested, customerReply)
                  : alreadyInterested
                  ? Column(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.green.shade200)),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.check_circle_rounded,
                              size: 15, color: Colors.green.shade700),
                          const SizedBox(width: 6),
                          Text('openRequests_already_interested'.tr(),
                              style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.green.shade700,
                                  fontWeight: FontWeight.w600)),
                        ])),
                      if (ServiceRequestService.offerEditLevel(r.rawData, user?.uid ?? '') > 0) ...[ // v195zh-j
                        const SizedBox(height: 8),
                        _buildEditBanner(r, ServiceRequestService.offerEditLevel(r.rawData, user?.uid ?? '')),
                      ],
                      // v47-hourly-flow: čo bude ďalej
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _kPrimary.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _kPrimary.withOpacity(0.2))),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          const Icon(Icons.hourglass_top_rounded,
                              size: 14, color: _kPrimary),
                          const SizedBox(width: 8),
                          Expanded(child: Text('hourlyWaitingCustomer'.tr(),
                              style: const TextStyle(fontSize: 12.5,
                                  color: _kPrimary, height: 1.4))),
                        ])),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () => _withdrawInterest(r),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.red.shade200)),
                          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(Icons.close_rounded, size: 15, color: Colors.red.shade400),
                            const SizedBox(width: 6),
                            Text('interestWithdraw_btn'.tr(),
                                style: TextStyle(fontSize: 12,
                                    color: Colors.red.shade400,
                                    fontWeight: FontWeight.w600)),
                          ]))),
                      if (customerReply != null && customerReply.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _kPrimary.withOpacity(0.06),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _kPrimary.withOpacity(0.2))),
                          child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            const Icon(Icons.reply_outlined,
                                size: 14, color: _kPrimary),
                            const SizedBox(width: 8),
                            Expanded(child: RichText(
                                text: TextSpan(
                                    style: TextStyle(fontSize: 12.5,
                                        color: _kPrimary, height: 1.4),
                                    children: [
                                  TextSpan(
                                      text: '${'customerReplyLabel'.tr()}: ',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold)),
                                  TextSpan(text: customerReply),
                                ]))),
                          ])),
                      ],
                    ])
                  : GestureDetector(
                      onTap: () => _expressInterest(r),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_kDeep, _kPrimary],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [BoxShadow(
                            color: _kPrimary.withOpacity(0.3),
                            blurRadius: 6, offset: const Offset(0, 3))]),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          const Icon(Icons.pan_tool_outlined,
                              size: 14, color: Colors.white),
                          const SizedBox(width: 8),
                          Text('openRequests_interest_confirm'.tr(),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13)),
                        ]))),
              if (widget.targeted) ...[ // v195za
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () => _declineTargeted(r),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red.shade200)),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.close_rounded, size: 15, color: Colors.red.shade400),
                      const SizedBox(width: 6),
                      Text('targetedDeclineBtn'.tr(),
                          style: TextStyle(fontSize: 12,
                              color: Colors.red.shade400,
                              fontWeight: FontWeight.w600)),
                    ]))),
              ],
            ]),
            const SizedBox(height: 16),
          ])),
      ]));
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  Widget _row(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(children: [
      Icon(icon, size: 14, color: Colors.grey.shade400),
      const SizedBox(width: 6),
      Expanded(child: Text(text, style: TextStyle(
          fontSize: 13, color: Colors.grey.shade600))),
    ]));

  String _formatDate(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return 'minutesAgo'.tr(namedArgs: {'min': diff.inMinutes.toString()});
    if (diff.inHours < 24)   return 'hoursAgo'.tr(namedArgs: {'hrs': diff.inHours.toString()});
    return 'daysAgo'.tr(namedArgs: {'days': diff.inDays.toString()});
  }

  String _timeframeLabel(String tf) {
    const map = {
      'asap':       'timeframe_asap',
      '1_3_days':   'timeframe_1_3_days',
      '1_2_weeks':  'timeframe_1_2_weeks',
      '1_3_months': 'timeframe_1_3_months',
      '3_6_months': 'timeframe_3_6_months',
      'over_6_months': 'timeframe_over_6_months',
      'no_rush':    'timeframe_no_rush',
    };
    final key = map[tf];
    return key != null ? key.tr() : tf;
  }
}


// ── Formulár cenovej ponuky (bottom sheet) ──────────────────────────────────
class _QuoteSheet extends StatefulWidget {
  final ServiceRequest request;
  final Quote? existing;
  final String craftsmanId;
  final String craftsmanName;
  const _QuoteSheet({
    required this.request,
    required this.existing,
    required this.craftsmanId,
    required this.craftsmanName,
  });

  @override
  State<_QuoteSheet> createState() => _QuoteSheetState();
}

class _QuoteSheetState extends State<_QuoteSheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _labor;
  late final TextEditingController _material;
  late final TextEditingController _materialNote;
  late final TextEditingController _duration;
  late final TextEditingController _note;
  XFile? _pickedPhoto;
  String? _photoUrl;
  bool _busy = false;
  String? _photoErr;
  double _wvat = 0; // v161: DPH platiteľa (0 = nie je platiteľ)

  /// Dopyt na tovar: cena tovaru + poštovné namiesto práce + materiálu.
  bool get _goods =>
      isGoodsProfession(widget.request.profession) ||
      widget.request.professions.any(isGoodsProfession);
  // v195f: preprava za pevnú cenu
  bool get _ride =>
      isRideProfession(widget.request.profession.toString()) ||
      widget.request.professions.any(isRideProfession);
  // v195: prenájom
  bool get _rent =>
      widget.request.profession.toString().startsWith('prof_prenajom_') ||
      widget.request.professions.any((p) => p.startsWith('prof_prenajom_'));

  /// v161: platiteľ DPH – ponuka sa zákazníkovi zobrazí s DPH.
  Future<void> _loadVat() async {
    try {
      final d = await FirebaseFirestore.instance.collection('craftsmen').doc(widget.craftsmanId).get();
      final m = d.data() ?? {};
      if (m['vatPayer'] == true && Pricing.commissionModelEnabled) {
        final v = Pricing.workVatFor(widget.request.market.toString().toUpperCase());
        if (mounted && v > 0) setState(() => _wvat = v);
      }
    } catch (_) {}
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  @override
  void initState() {
    super.initState();
    _loadVat();
    final e = widget.existing;
    _labor        = TextEditingController(text: e != null ? _fmt(e.labor) : '');
    _material     = TextEditingController(
        text: e != null && e.material > 0 ? _fmt(e.material) : '');
    _materialNote = TextEditingController(text: e?.materialNote ?? '');
    _duration     = TextEditingController(text: e?.duration ?? '');
    _note         = TextEditingController(text: e?.note ?? '');
    _photoUrl     = e?.photoUrl;
  }

  @override
  void dispose() {
    _labor.dispose();
    _material.dispose();
    _materialNote.dispose();
    _duration.dispose();
    _note.dispose();
    super.dispose();
  }

  double _num(String s) =>
      double.tryParse(s.trim().replaceAll(',', '.')) ?? 0;

  String? _opt(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  String? _numValidator(String? v, {bool required = false}) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return required ? (_goods ? (_rent ? 'quote_error_rent_price' : 'quote_error_goods_price') : (_ride ? 'quote_error_ride' : 'quote_error_labor')).tr() : null;
    final n = double.tryParse(t.replaceAll(',', '.'));
    if (n == null || n < 0 || n > 1000000) return 'quote_error_number'.tr();
    if (required && n <= 0) return (_goods ? (_rent ? 'quote_error_rent_price' : 'quote_error_goods_price') : (_ride ? 'quote_error_ride' : 'quote_error_labor')).tr();
    return null;
  }

  Quote _current() => Quote(
        craftsmanId: widget.craftsmanId,
        craftsmanName: widget.craftsmanName,
        labor: _num(_labor.text),
        material: _num(_material.text),
        materialNote: _opt(_materialNote),
        duration: _opt(_duration),
        note: _opt(_note),
        photoUrl: _goods ? _photoUrl : null,
      );

  Future<void> _pickPhoto(ImageSource src) async {
    try {
      final f = await ImagePicker().pickImage(
          source: src, maxWidth: 1000, maxHeight: 1000, imageQuality: 70);
      if (f != null && mounted) setState(() { _pickedPhoto = f; _photoErr = null; });
    } catch (e) {
      if (mounted) setState(() => _photoErr = '$e');
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;
    if (_goods && _pickedPhoto != null) {
      setState(() { _busy = true; _photoErr = null; });
      try {
        final uid = FirebaseAuth.instance.currentUser?.uid ?? widget.craftsmanId;
        final ref = FirebaseStorage.instance.ref(
            'quote_photos/$uid/${widget.request.id}_${DateTime.now().millisecondsSinceEpoch}.jpg');
        await ref.putFile(File(_pickedPhoto!.path),
            SettableMetadata(contentType: 'image/jpeg'));
        _photoUrl = await ref.getDownloadURL();
      } catch (e) {
        if (mounted) setState(() { _busy = false; _photoErr = 'quote_photo_failed'.tr(); });
        return;
      }
    }
    if (mounted) Navigator.pop(context, _current());
  }

  Widget _photoPicker() {
    final has = _pickedPhoto != null || (_photoUrl != null && _photoUrl!.isNotEmpty);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('quote_photo_hint'.tr(),
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.4)),
        const SizedBox(height: 8),
        if (has)
          Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: _pickedPhoto != null
                  ? Image.file(File(_pickedPhoto!.path), width: 84, height: 84, fit: BoxFit.cover)
                  : Image.network(_photoUrl!, width: 84, height: 84, fit: BoxFit.cover)),
            const SizedBox(width: 12),
            Expanded(child: Wrap(spacing: 8, children: [
              OutlinedButton(
                onPressed: _busy ? null : () => _pickPhoto(ImageSource.gallery),
                child: Text('quote_photo_change'.tr())),
              TextButton(
                onPressed: _busy ? null : () => setState(() { _pickedPhoto = null; _photoUrl = null; }),
                child: Text('quote_photo_remove'.tr(),
                    style: const TextStyle(color: Colors.red))),
            ])),
          ])
        else
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _pickPhoto(ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text('quote_photo_camera'.tr()))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _pickPhoto(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
              label: Text('quote_photo_gallery'.tr()))),
          ]),
        if (_busy) ...[const SizedBox(height: 8), const LinearProgressIndicator()],
        if (_photoErr != null) ...[
          const SizedBox(height: 6),
          Text(_photoErr!, style: const TextStyle(color: Colors.red, fontSize: 12)),
        ],
      ]));
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.grey.shade50,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade200)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade200)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _kPrimary, width: 2)),
      );

  @override
  Widget build(BuildContext context) {
    final q = _current();
    final numKb =
        const TextInputType.numberWithOptions(decimal: true);
    return Container(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              margin: const EdgeInsets.only(top: 8, bottom: 16),
              width: 40, height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2))),
            Text('quote_sheet_title'.tr(),
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text((_goods ? (_rent ? 'quote_rent_subtitle' : 'quote_goods_subtitle') : 'quote_sheet_subtitle').tr(),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13,
                    color: Colors.grey.shade500, height: 1.5)),
            const SizedBox(height: 16),
            RequestFacts( // v195y: prehľad dopytu priamo pri písaní ponuky
              description: widget.request.description,
              maxLines: 4,
              onlyIfFacts: true,
              margin: const EdgeInsets.only(bottom: 12)),

            TextFormField(
              controller: _labor,
              keyboardType: numKb,
              onChanged: (_) => setState(() {}),
              validator: (v) => _numValidator(v, required: true),
              decoration: _dec((_goods ? (_rent ? 'quote_rent_price' : 'quote_goods_price') : (_ride ? 'quote_ride_price' : 'quote_labor')).tr().replaceAll('€', widget.request.currencySymbol))), // v195zb: mena trhu dopytu
            const SizedBox(height: 12),
            TextFormField(
              controller: _material,
              keyboardType: numKb,
              onChanged: (_) => setState(() {}),
              validator: _numValidator,
              decoration: _dec((_goods ? (_rent ? 'quote_rent_extra' : 'quote_postage') : (_ride ? 'quote_ride_extra' : 'quote_material')).tr().replaceAll('€', widget.request.currencySymbol))), // v195zb
            const SizedBox(height: 12),
            TextFormField(
              controller: _materialNote,
              maxLength: 200, maxLines: 2,
              decoration: _dec((_goods ? (_rent ? 'quote_rent_extra_note' : 'quote_postage_note') : 'quote_material_note').tr())),
            const SizedBox(height: 4),
            TextFormField(
              controller: _duration,
              maxLength: 100,
              decoration: _dec((_goods ? (_rent ? 'quote_rent_delivery' : 'quote_goods_delivery') : 'quote_duration').tr())),
            const SizedBox(height: 4),
            TextFormField(
              controller: _note,
              maxLength: 300, maxLines: 3,
              decoration: _dec('quote_note'.tr())),
            const SizedBox(height: 12),

            if (_goods) ...[_photoPicker(), const SizedBox(height: 12)],

            // Súhrn: čo bude vidieť zákazník
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: _kBg, borderRadius: BorderRadius.circular(14)),
              child: Column(children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('quote_total_net'.tr(),
                      style: TextStyle(color: Colors.grey.shade700)),
                  Text('${q.craftsmanNet.toStringAsFixed(2)} ${widget.request.currencySymbol}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ]),
                const SizedBox(height: 6),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('${'quote_customer_sees'.tr()}${_wvat > 0 ? ' ${'price_incl_vat'.tr()} ${_wvat.toStringAsFixed(0)} %' : Pricing.vatSuffix}',
                      style: TextStyle(color: Colors.grey.shade700)),
                  Text('${(_wvat > 0 ? Pricing.round2(q.customerNet * (1 + _wvat / 100)) : q.customerGross).toStringAsFixed(2)} ${widget.request.currencySymbol}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, color: _kPrimary)),
                ]),
              ])),
            const SizedBox(height: 16),

            Row(children: [
              Expanded(child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('cancel'.tr()))),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: GestureDetector(
                onTap: _submit,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_kDeep, _kPrimary],
                      begin: Alignment.topLeft, end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('quote_submit'.tr(),
                      style: const TextStyle(color: Colors.white,
                          fontWeight: FontWeight.bold, fontSize: 15)))))),
            ]),
          ]),
        ),
      ),
    );
  }
}