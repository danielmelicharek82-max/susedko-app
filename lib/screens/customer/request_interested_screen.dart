// lib/screens/customer/request_interested_screen.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:intl/intl.dart';
import '../../models/service_request.dart';
import '../../models/craftsman.dart';
import '../../models/quote.dart';
import '../../utils/pricing.dart';
import '../../widgets/goods_photo.dart';
import '../../widgets/quote_state_banner.dart';
import '../../utils/provider_policy.dart'; // v195f
import '../../widgets/open_chat_button.dart'; // zz6:
import '../../services/service_request_service.dart';
import '../auth/craftsman_register_form.dart'; // kProfessionIcons
import 'create_work_order_screen.dart';
import 'inspection_payment_screen.dart';
import '../../models/inspection.dart';
import '../../services/inspection_service.dart';
import '../../utils/markets.dart'; // zz26
import '../../utils/inspection_deposit_texts.dart'; // zz26
import '../../utils/visit_change.dart'; // zz28
import '../../utils/visit_arrival.dart'; // zz29
import '../../widgets/inspection_contact_card.dart'; // zz7:
import '../../widgets/interest_trust_strip.dart'; // zz58 begin
import '../../widgets/interest_tools.dart'; // zz60 begin
import 'package:firebase_auth/firebase_auth.dart';

const _kPrimary = Color(0xFF2563EB);
const _kDeep    = Color(0xFF1E40AF);
const _kAccent  = Color(0xFF60A5FA);
const _kBg      = Color(0xFFF0F4FF);

class RequestInterestedScreen extends StatefulWidget {
  final ServiceRequest request;
  const RequestInterestedScreen({super.key, required this.request});

  @override
  State<RequestInterestedScreen> createState() =>
      _RequestInterestedScreenState();
}

class _RequestInterestedScreenState
    extends State<RequestInterestedScreen> {
  List<_CraftsmanInterest> _interested = [];
  bool _loading = true;
  int _loadSeq = 0;

  // Cenové ponuky (len ak je dopyt s quoteRequired)
  Map<String, Quote> _quotes = {};
  StreamSubscription<List<Quote>>? _quotesSub;
  bool _sortByPrice = true;
  String _zz60Sort = 'auto'; // zz60 begin: auto | rating | dist
  final Set<String> _zz60Cmp = {};
  Map<String, dynamic>? _liveRaw; // v195zh-a: aktuálne dáta dopytu (potvrdenia remeselníkov)
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _reqSub;

  // Obhliadky (len ak je dopyt s obhliadkou)
  Map<String, Inspection> _inspections = {};
  Map<String, InspectionOffer> _offers = {};
  StreamSubscription<List<Inspection>>? _insSub;
  StreamSubscription<List<InspectionOffer>>? _offersSub;
  final Set<String> _busyInspections = {};
  DepositConfig _dep = DepositConfig.off; // zz26: záloha cez Susedko

  @override
  void initState() {
    super.initState();
    _loadInterested();
    _listenRequestDoc(); // v195zh-b
    if (widget.request.quoteRequired) _listenQuotes();
    if (widget.request.quoteByInspection) {
      _listenInspections();
      _loadDeposit(); // zz26
    }
  }

  Future<void> _loadDeposit() async {
    final dc = await InspectionService.depositConfig('${widget.request.market}');
    if (mounted) setState(() => _dep = dc);
  }

  void _listenInspections() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    _insSub = InspectionService.watchForRequest(widget.request.id, uid).listen(
      (list) {
        if (!mounted) return;
        setState(() => _inspections = {for (final i in list) i.craftsmanId: i});
      },
      onError: (e) => debugPrint('inspections stream: $e'),
    );
    _offersSub = InspectionService.watchOffers(widget.request.id).listen(
      (list) {
        if (!mounted) return;
        final map = {for (final o in list) o.craftsmanId: o};
        final known = _interested.map((i) => i.craftsman.id).toSet();
        final needReload = map.keys.any((id) => !known.contains(id));
        setState(() => _offers = map);
        if (needReload) _loadInterested();
      },
      onError: (e) => debugPrint('offers stream: $e'),
    );
  }

  /// Zákazník ešte nemá s týmto remeselníkom aktívnu (zaplatenú) obhliadku.
  bool _needsInspectionPayment(String craftsmanId) {
    final i = _inspections[craftsmanId];
    return i == null || i.status == 'refunded' || i.status == 'awaiting_payment';
  }

  int get _activeInspections => _inspections.values
      .where((i) => const ['paid', 'visited', 'confirmed'].contains(i.status))
      .length;

  Future<void> _runInspectionAction(
      String id, Future<dynamic> Function() action, String okMsg) async {
    setState(() => _busyInspections.add(id));
    try {
      await action();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(okMsg), backgroundColor: Colors.green));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${'error'.tr()}: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _busyInspections.remove(id));
    }
  }

  // zz26: text potvrdenia zrušenia podľa modelu (záloha cez Susedko má presné sumy)
  String _cancelBody(Inspection ins) {
    if (!ins.isDeposit) return 'inspection_cancel_body'.tr();
    String m(double v) => Markets.format(v, marketCode: ins.market);
    final vm = ins.visitAt;
    final early = vm == null || vm.difference(DateTime.now()) >= const Duration(hours: 12);
    if (early) {
      return DepositTexts.of(context, 'cancel_early', args: {
        'refund': m(ins.fee - ins.earlyCancelFee), 'keep': m(ins.earlyCancelFee)});
    }
    return DepositTexts.of(context, 'cancel_late', args: {
      'craft': m(ins.lateCraftsmanAmount), 'rest': m(ins.fee - ins.lateCraftsmanAmount)});
  }

  // zz26: zákazník nahlási, že remeselník neprišiel
  Future<void> _reportNoShow(Inspection ins) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(DepositTexts.of(context, 'noshow_confirm')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('confirm'.tr())),
        ]));
    if (ok != true || !mounted) return;
    await _runInspectionAction(
        ins.id,
        () => InspectionService.reportCraftsmanNoShow(ins.id),
        DepositTexts.of(context, 'noshow_sent'));
  }

  Future<void> _cancelInspection(Inspection ins) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('inspection_cancel_title'.tr()),
        content: Text(_cancelBody(ins)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text('confirm'.tr())),
        ]));
    if (ok != true) return;
    await _runInspectionAction(ins.id, () async {
      final refunded = await InspectionService.cancel(ins.id);
      if (!refunded && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('inspection_cancel_late'.tr()),
            backgroundColor: Colors.orange));
      }
    }, 'inspection_cancelled_snack'.tr());
  }

  @override
  void dispose() {
    _insSub?.cancel();
    _offersSub?.cancel();
    _quotesSub?.cancel();
    _reqSub?.cancel(); // v195zh-c
    super.dispose();
  }

  void _listenQuotes() {
    _quotesSub = ServiceRequestService.watchQuotes(widget.request.id).listen(
      (list) {
        if (!mounted) return;
        final map = {for (final q in list) q.craftsmanId: q};
        final known = _interested.map((i) => i.craftsman.id).toSet();
        final needReload = map.keys.any((id) => !known.contains(id));
        setState(() => _quotes = map);
        if (needReload) _loadInterested();
      },
      onError: (e) => debugPrint('quotes stream: $e'),
    );
  }

  List<_CraftsmanInterest> get _visible {
    final list = [..._interested];
    if (_zz60Sort != 'auto') { _zz60SortList(list); return list; } // zz60 begin
    if (widget.request.quoteRequired && _sortByPrice) {
      list.sort((a, b) {
        final qa = _quotes[a.craftsman.id];
        final qb = _quotes[b.craftsman.id];
        if (qa == null && qb == null) return 0;
        if (qa == null) return 1;
        if (qb == null) return -1;
        if (qa.isDeclined != qb.isDeclined) return qa.isDeclined ? 1 : -1; // v200
        return qa.customerGross.compareTo(qb.customerGross);
      });
    }
    return list;
  }

  double? get _lowest {
    final active = _quotes.values.where((q) => !q.isDeclined).toList();
    if (active.length < 2) return null;
    return active
        .map((q) => q.customerGross)
        .reduce((a, b) => a < b ? a : b);
  }

  // v195zh-d: zmena dopytu po reakcii remeselníka
  void _listenRequestDoc() {
    _reqSub = FirebaseFirestore.instance
        .collection('service_requests')
        .doc(widget.request.id)
        .snapshots()
        .listen((s) {
      if (!mounted || !s.exists) return;
      setState(() => _liveRaw = s.data());
    }, onError: (e) => debugPrint('request doc stream: $e'));
  }

  int _editLevel(String uid) => ServiceRequestService.offerEditLevel(
      _liveRaw ?? widget.request.rawData, uid, quote: _quotes[uid]);

  Widget _buildEditBadge(int level) {
    final stale = level == 2;
    final c = stale ? Colors.orange : _kPrimary;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: c.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withOpacity(0.35))),
      child: Text((stale ? 'offer_stale_cust' : 'offer_minor_cust').tr(),
          style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: stale ? Colors.orange.shade800 : _kPrimary,
              height: 1.4)));
  }

  Future<void> _loadInterested() async {
    final r = widget.request;
    final seq = ++_loadSeq;
    // Pri dopyte s ponukami berieme aj remeselníkov, ktorí ponuku poslali
    // po otvorení obrazovky (r.interestedCraftsmanIds je len snímka).
    final ids = <String>{
      ...r.interestedCraftsmanIds, ..._quotes.keys, ..._offers.keys,
    };
    if (ids.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final result = <_CraftsmanInterest>[];
    for (final uid in ids) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('craftsmen').doc(uid).get();
        if (!doc.exists) continue;
        final craftsman = Craftsman.fromFirestore(doc);
        final interestData =
            r.rawData['interest_$uid'] as Map<String, dynamic>?;
        final message = interestData?['message'] as String?;
        final customerReply = interestData?['customerReply'] as String?;
        result.add(_CraftsmanInterest(
            craftsman: craftsman, message: message, customerReply: customerReply));
      } catch (e) {
        debugPrint('Error loading craftsman $uid: $e');
      }
    }
    if (mounted && seq == _loadSeq) {
      setState(() { _interested = result; _loading = false; });
    }
  }

  Future<void> _selectCraftsman(_CraftsmanInterest interest) async {
    if (_editLevel(interest.craftsman.id) == 2) { // v195zh-e
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('offer_stale_block'.tr()),
          backgroundColor: Colors.orange));
      return;
    }
    // Dopyt s obhliadkou: výber = platba obhliadky (kým nie je zaplatená).
    // Výber je platný až po úspešnej platbe; ostatní záujemcovia sa nemenia.
    if (widget.request.quoteByInspection &&
        _needsInspectionPayment(interest.craftsman.id)) {
      if (_activeInspections >= 3) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('inspection_err_max'.tr()),
            backgroundColor: Colors.orange));
        return;
      }
      await Navigator.push<bool>(context, MaterialPageRoute(
          builder: (_) => InspectionPaymentScreen(
              requestId: widget.request.id,
              craftsmanId: interest.craftsman.id,
              craftsmanName: interest.craftsman.name,
              proposedDates: _offers[interest.craftsman.id]?.proposedDates)));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _kPrimary.withOpacity(0.08),
                shape: BoxShape.circle),
              child: const Icon(Icons.check_circle_outline,
                  color: _kPrimary, size: 32)),
            const SizedBox(height: 16),
            Text('selectCraftsmanTitle'.tr(),
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 8),
            Text(
              'selectCraftsmanDesc'.tr(namedArgs: {
                'name': interest.craftsman.name,
              }),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13,
                  color: Colors.grey.shade600, height: 1.5)),
            const SizedBox(height: 8),
            Text('cht_contacts_after_order'.tr(), // zz48
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.4)),
            const SizedBox(height: 24),
            Row(children: [
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, false),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text('cancel'.tr(),
                      style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Colors.black54)))))),
              const SizedBox(width: 12),
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, true),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_kDeep, _kPrimary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [BoxShadow(
                        color: _kPrimary.withOpacity(0.3),
                        blurRadius: 8, offset: const Offset(0, 3))]),
                  child: Center(child: Text('confirm'.tr(),
                      style: const TextStyle(color: Colors.white,
                          fontWeight: FontWeight.bold)))))),
            ]),
          ]))));

    if (confirmed != true || !mounted) return;

    // Dopyt s cenovými ponukami: výber = priama objednávka s PEVNOU CENOU.
    // Dopyt neuzatvárame tu — urobí to server až pri vytvorení zákazky, takže
    // ak zákazník objednávku nedokončí, dopyt zostáva otvorený.
    if (widget.request.quoteRequired) {
      final quote = _quotes[interest.craftsman.id];
      if (quote == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('quote_gone_err'.tr()),
            backgroundColor: Colors.red));
        return;
      }
      final created = await Navigator.push<bool>(context, MaterialPageRoute(
          builder: (_) => CreateWorkOrderScreen(
              craftsman: interest.craftsman,
              serviceRequestId: widget.request.id,
              initialProfession: widget.request.profession,
              initialDescription: widget.request.description,
              quote: quote)));
      if (created == true && mounted) Navigator.pop(context, true);
      return;
    }

    try {
      await ServiceRequestService.selectCraftsman(
        requestId:     widget.request.id,
        craftsmanId:   interest.craftsman.id,
        craftsmanName: interest.craftsman.name,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('craftsmanSelectedSnack'.tr(namedArgs: {
            'name': interest.craftsman.name,
          })),
          backgroundColor: Colors.green));
      Navigator.pop(context, true);
      Navigator.push(context, MaterialPageRoute(
          builder: (_) => CreateWorkOrderScreen(
              craftsman: interest.craftsman,
              serviceRequestId: widget.request.id,
              initialProfession: widget.request.profession)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'error'.tr()}: $e'),
              backgroundColor: Colors.red));
    }
  }

  Future<void> _replyToCraftsman(_CraftsmanInterest interest) async {
    final controller = TextEditingController(text: interest.customerReply ?? '');
    final quickReplies = [
      'replyNoLongerRelevant'.tr(),
      'replyAlreadyChoseSomeone'.tr(),
      'replyPleaseCallMe'.tr(),
    ];

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: StatefulBuilder(
          builder: (ctx, setDialogState) => Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: 20 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.08),
                      shape: BoxShape.circle),
                  child: const Icon(Icons.reply_outlined,
                      color: _kPrimary, size: 22)),
                const SizedBox(width: 12),
                Expanded(child: Text(
                    'replyToTitle'.tr(namedArgs: {'name': interest.craftsman.name}),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16))),
              ]),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: Text('quickReplies'.tr(),
                    style: TextStyle(
                        fontSize: 12, color: Colors.grey.shade500))),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8,
                children: quickReplies.map((q) => GestureDetector(
                  onTap: () => setDialogState(() => controller.text = q),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: controller.text == q
                          ? _kPrimary.withOpacity(0.12)
                          : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: controller.text == q
                              ? _kPrimary.withOpacity(0.4)
                              : Colors.transparent)),
                    child: Text(q, style: TextStyle(
                        fontSize: 12.5,
                        color: controller.text == q
                            ? _kPrimary : Colors.grey.shade700,
                        fontWeight: controller.text == q
                            ? FontWeight.w600 : FontWeight.normal)))))
                .toList()),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                maxLines: 3,
                maxLength: 200,
                onChanged: (_) => setDialogState(() {}),
                decoration: InputDecoration(
                  hintText: 'yourReplyHint'.tr(),
                  filled: true, fillColor: Colors.grey.shade50,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade200)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade200)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _kPrimary, width: 2)))),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: GestureDetector(
                  onTap: () => Navigator.pop(ctx),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12)),
                    child: Center(child: Text('cancel'.tr(),
                        style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Colors.black54)))))),
                const SizedBox(width: 12),
                Expanded(child: GestureDetector(
                  onTap: controller.text.trim().isEmpty
                      ? null
                      : () => Navigator.pop(ctx, controller.text.trim()),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                          colors: controller.text.trim().isEmpty
                              ? [Colors.grey.shade300, Colors.grey.shade300]
                              : [_kDeep, _kPrimary],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight),
                      borderRadius: BorderRadius.circular(12)),
                    child: Center(child: Text('send'.tr(),
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold)))))),
              ]),
            ]),
          )))));

    if (result == null || result.isEmpty || !mounted) return;

    try {
      await FirebaseFirestore.instance
          .collection('service_requests')
          .doc(widget.request.id)
          .update({
        'interest_${interest.craftsman.id}.customerReply': result,
        'interest_${interest.craftsman.id}.customerReplyAt':
            FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      setState(() => interest.customerReply = result);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('replySentSnack'.tr()),
          backgroundColor: Colors.green));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'error'.tr()}: $e'),
              backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final profLabel = r.profession.startsWith('prof_')
        ? r.profession.tr() : r.profession;

    return Scaffold(
      backgroundColor: _kBg,
      body: NestedScrollView(
        headerSliverBuilder: (ctx, _) => [
          SliverAppBar(
            expandedHeight: 120,
            pinned: true,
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
                    child: Container(width: 150, height: 150,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        shape: BoxShape.circle))),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 52, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('interestedTitle'.tr(),
                          style: const TextStyle(
                            color: Colors.white, fontSize: 22,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5)),
                        const SizedBox(height: 2),
                        Text('interestedSubtitle'.tr(),
                          style: const TextStyle(
                            color: Colors.white70, fontSize: 13)),
                      ])),
                ])),
            ),
          ),
        ],
        body: Column(children: [
          // ── Request summary ──────────────────────────────────────────────
          Container(
            margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _kPrimary.withOpacity(0.1)),
              boxShadow: [BoxShadow(
                  color: _kPrimary.withOpacity(0.06),
                  blurRadius: 12, offset: const Offset(0, 3))]),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: _kPrimary.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(8)),
                  child: const Icon(Icons.list_alt_outlined,
                      size: 14, color: _kPrimary)),
                const SizedBox(width: 8),
                Text('requestSummary'.tr(),
                    style: const TextStyle(fontWeight: FontWeight.bold,
                        fontSize: 13, color: Color(0xFF1E293B))),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _kPrimary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: _kPrimary.withOpacity(0.25))),
                  child: Text(profLabel, style: const TextStyle(
                      color: _kPrimary, fontSize: 12,
                      fontWeight: FontWeight.bold))),
                const SizedBox(width: 8),
                Text(r.category,
                    style: TextStyle(
                        color: Colors.grey.shade600, fontSize: 12)),
              ]),
              const SizedBox(height: 8),
              Text(r.description,
                  style: TextStyle(fontSize: 13,
                      color: Colors.grey.shade700, height: 1.4),
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _kPrimary.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(12)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.people_outline,
                      size: 14, color: _kPrimary),
                  const SizedBox(width: 6),
                  Text(
                    'openRequests_interested_count'.tr(namedArgs: {
                      'count': r.interestedCraftsmanIds.length.toString(),
                    }),
                    style: const TextStyle(color: _kPrimary,
                        fontSize: 12, fontWeight: FontWeight.w600)),
                ])),
            ])),

          if (quoteStateFromRaw(_liveRaw ?? widget.request.rawData) != QuoteState.none)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: QuoteStateBanner(raw: _liveRaw ?? widget.request.rawData)),
          _buildOrderInfoBanner(),
          if (_interested.length > 1) // zz60 begin
            _buildSortBar(),

          // ── List ──────────────────────────────────────────────────────────
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: _kPrimary))
                : _interested.isEmpty
                    ? _buildEmpty()
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                        itemCount: _visible.length,
                        itemBuilder: (ctx, i) =>
                            _buildCraftsmanCard(_visible[i]))),
          if (_zz60Cmp.length >= 2) _zz60CompareBar(), // zz60 begin
        ]),
      ),
    );
  }

  /// Banner "Objednávka je nezáväzná" – zákazník sa nemá báť vytvoriť objednávku.
  Widget _buildOrderInfoBanner() {
    final r = widget.request;
    String bodyKey;
    if (r.quoteByInspection) {
      // Pri modeli s províziou sa obhliadka platí priamo remeselníkovi; v starom modeli sa platí pri výbere.
      if (_dep.enabled) return _depositBanner(); // zz26
      if (!Pricing.commissionModelEnabled) return const SizedBox.shrink();
      bodyKey = 'ord_nb_body_insp';
    } else if (r.quoteRequired) {
      bodyKey = _goodsReq ? (_rentReq ? 'ord_nb_body_rental' : 'ord_nb_body_goods') : 'ord_nb_body_quote';
    } else {
      bodyKey = 'ord_nb_body';
    }
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kPrimary.withOpacity(0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kPrimary.withOpacity(0.25))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.verified_user_outlined, size: 20, color: _kPrimary),
        const SizedBox(width: 10),
        Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('ord_nb_title'.tr(),
              style: const TextStyle(fontWeight: FontWeight.bold,
                  fontSize: 13, color: _kPrimary)),
          const SizedBox(height: 4),
          Text(bodyKey.tr(),
              style: TextStyle(fontSize: 12, height: 1.4,
                  color: Colors.grey.shade700)),
        ])),
      ]));
  }

  // zz26: banner pre model "záloha za obhliadku cez Susedko"
  Widget _depositBanner() => Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kPrimary.withOpacity(0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kPrimary.withOpacity(0.25))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.verified_user_outlined, size: 20, color: _kPrimary),
        const SizedBox(width: 10),
        Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(DepositTexts.of(context, 'banner_title'),
              style: const TextStyle(fontWeight: FontWeight.bold,
                  fontSize: 13, color: _kPrimary)),
          const SizedBox(height: 4),
          Text(DepositTexts.of(context, 'banner_body'),
              style: TextStyle(fontSize: 12, height: 1.4,
                  color: Colors.grey.shade700)),
        ])),
      ]));

  // zz60 begin
  double? _zz60Km(_CraftsmanInterest i) =>
      zz60Km(widget.request.location, i.craftsman.geoPoint);

  void _zz60SortList(List<_CraftsmanInterest> l) {
    if (_zz60Sort == 'rating') {
      l.sort((a, b) {
        final c = b.craftsman.rating.compareTo(a.craftsman.rating);
        return c != 0 ? c : b.craftsman.reviewCount.compareTo(a.craftsman.reviewCount);
      });
    } else if (_zz60Sort == 'dist') {
      l.sort((a, b) {
        final ka = _zz60Km(a), kb = _zz60Km(b);
        if (ka == null && kb == null) return 0;
        if (ka == null) return 1;
        if (kb == null) return -1;
        return ka.compareTo(kb);
      });
    }
  }

  List<String> _zz60Badges(_CraftsmanInterest i) {
    final out = <String>[];
    if (_interested.length < 2) return out;
    final id = i.craftsman.id;
    final q = _quotes[id];
    if (widget.request.quoteRequired && q != null && !q.isDeclined &&
        _lowest != null && q.customerGross == _lowest) {
      out.add('zz60_cheapest');
    }
    final kms = _interested.map(_zz60Km).whereType<double>().toList();
    final mine = _zz60Km(i);
    if (kms.length >= 2 && mine != null && mine == kms.reduce((a, b) => a < b ? a : b)) {
      out.add('zz60_nearest');
    }
    final rated = _interested.where((x) => x.craftsman.reviewCount >= 3).toList();
    if (rated.length >= 2 && i.craftsman.reviewCount >= 3 &&
        i.craftsman.rating >= rated.map((x) => x.craftsman.rating).reduce((a, b) => a > b ? a : b)) {
      out.add('zz60_top');
    }
    return out;
  }

  Zz60Entry _zz60Entry(_CraftsmanInterest i) {
    final q = _quotes[i.craftsman.id];
    return Zz60Entry(i.craftsman,
        price: (q != null && !q.isDeclined) ? _eur(q.customerGross) : null,
        km: _zz60Km(i));
  }

  void _zz60OpenMap() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => InterestMapScreen(
        entries: _visible.map(_zz60Entry).toList(),
        requestLocation: widget.request.location)));
  }

  void _zz60OpenCompare() {
    final es = _visible.where((i) => _zz60Cmp.contains(i.craftsman.id))
        .map(_zz60Entry).toList();
    showModalBottomSheet(
        context: context, isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => InterestCompareSheet(
            entries: es, currency: widget.request.currencySymbol));
  }

  Widget _zz60CompareBar() => SafeArea(top: false, child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      child: SizedBox(width: double.infinity, child: ElevatedButton.icon(
          onPressed: _zz60OpenCompare,
          icon: const Icon(Icons.compare_arrows_rounded),
          label: Text('zz60_compare_btn'.tr(namedArgs: {'n': '${_zz60Cmp.length}'}))))));

  Widget _buildSortBar() {
    final q = widget.request.quoteRequired && _quotes.length > 1;
    final auto = _zz60Sort == 'auto';
    Widget chip(String label, bool sel, VoidCallback f) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
            label: Text(label), selected: sel, onSelected: (_) => f()));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          if (q) chip('quote_sort_price'.tr(), auto && _sortByPrice,
              () => setState(() { _zz60Sort = 'auto'; _sortByPrice = true; })),
          chip('quote_sort_new'.tr(), auto && !(q && _sortByPrice),
              () => setState(() { _zz60Sort = 'auto'; _sortByPrice = false; })),
          chip('zz60_sort_rating'.tr(), _zz60Sort == 'rating',
              () => setState(() => _zz60Sort = 'rating')),
          chip('zz60_sort_dist'.tr(), _zz60Sort == 'dist',
              () => setState(() => _zz60Sort = 'dist')),
          ActionChip(
              avatar: const Icon(Icons.map_outlined, size: 16),
              label: Text('zz60_map'.tr()),
              onPressed: _zz60OpenMap),
        ])));
  }
  // zz60 end

  String _eur(double v) => '${v.toStringAsFixed(2)} ${widget.request.currencySymbol}';

  bool get _goodsReq =>
      widget.request.profession.toString().startsWith('prof_tovary_') ||
      widget.request.professions.any((p) => p.startsWith('prof_tovary_')) ||
      _rentReq;

  // v195f: preprava za pevnú cenu
  bool get _rideReq =>
      isRideProfession(widget.request.profession.toString()) ||
      widget.request.professions.any(isRideProfession);

  // v195: prenájom
  bool get _rentReq =>
      widget.request.profession.toString().startsWith('prof_prenajom_') ||
      widget.request.professions.any((p) => p.startsWith('prof_prenajom_'));

  Widget _qRow(String label, double value, {bool bold = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 3),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(label, style: TextStyle(fontSize: bold ? 14 : 13,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          color: Colors.grey.shade800)),
      Text(_eur(value), style: TextStyle(fontSize: bold ? 15 : 13,
          fontWeight: bold ? FontWeight.bold : FontWeight.w500,
          color: bold ? _kPrimary : Colors.grey.shade800)),
    ]));

  /// Tlačidlo "Vybrať" sa zobrazí: pri bežnom dopyte vždy; pri obhliadke buď
  /// keď ešte nie je zaplatená, alebo keď je potvrdená a ponuka je doručená.
  bool _canSelect(_CraftsmanInterest i) {
    if (_quotes[i.craftsman.id]?.isDeclined ?? false) return false; // v200: odmietnutá ponuka
    if (_editLevel(i.craftsman.id) == 2) return false; // v195zh-f
    if (!widget.request.quoteByInspection) return true;
    final id = i.craftsman.id;
    if (_needsInspectionPayment(id)) return true;
    return _inspections[id]?.status == 'confirmed' && _quotes.containsKey(id);
  }

  String _selectLabel(_CraftsmanInterest i) {
    if (widget.request.quoteByInspection &&
        _needsInspectionPayment(i.craftsman.id)) {
      final mk = i.craftsman.market;
      return InspectionService.localize('inspection_select_btn'.tr(
          namedArgs: {'fee': InspectionService.defaultFeeFor(mk).toStringAsFixed(0)}), mk);
    }
    return 'selectAndOrder'.tr();
  }

  // zz7: zakaznik moze poziadat o ine terminy
  Future<void> _rejectSlots(Inspection ins) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text('insp_slots_other'.tr()),
              content: TextField(
                  controller: ctrl,
                  maxLines: 2,
                  maxLength: 200,
                  decoration: InputDecoration(
                      labelText: 'insp_slots_note_hint'.tr())),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text('cancel'.tr())),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text('insp_slots_other_send'.tr())),
              ],
            ));
    if (ok != true || !mounted) return;
    await _runInspectionAction(
        ins.id,
        () => InspectionService.rejectSlots(ins.id, ctrl.text.trim()),
        'insp_slots_other_sent'.tr());
  }

  // zz28: zmena potvrdeného termínu dohodou
  Future<void> _requestVisitChange(Inspection ins) async {
    final slots = await VisitChange.pickSlots(context);
    if (slots == null || slots.isEmpty || !mounted) return;
    await _runInspectionAction(ins.id,
        () => InspectionService.requestVisitChange(ins.id, slots),
        VisitChange.t(context, 'sent'));
  }

  // zz29: remeselník je na mieste / námietka "nebol som doma"
  Future<void> _disputeNotHome(Inspection ins) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(VisitArrival.t(ctx, 'dispute_btn')),
              content: TextField(
                  controller: ctrl, maxLines: 3, maxLength: 300,
                  decoration: InputDecoration(labelText: VisitArrival.t(ctx, 'dispute_hint'))),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('cancel'.tr())),
                TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(VisitArrival.t(ctx, 'dispute_send'))),
              ],
            ));
    if (ok != true || !mounted) return;
    await _runInspectionAction(ins.id,
        () => InspectionService.disputeNotHome(ins.id, ctrl.text.trim()),
        VisitArrival.t(context, 'dispute_sent'));
  }

  Widget? _notHomeBox(Inspection ins, bool busy, Widget Function(Color, IconData, String, [List<Widget>]) box) {
    if (!(ins.notHome && ins.status == 'confirmed')) return null;
    final m = (double v) => Markets.format(v, marketCode: ins.market);
    final text = VisitArrival.t(context, 'cust_not_home', args: {
      'craft': m(ins.craftsmanPayout), 'rest': m(ins.fee - ins.craftsmanPayout)});
    if (ins.canDisputeNotHome) {
      return box(Colors.orange, Icons.home_outlined, text, [
        OutlinedButton(
            onPressed: busy ? null : () => _disputeNotHome(ins),
            child: Text(VisitArrival.t(context, 'dispute_btn'))),
      ]);
    }
    return box(Colors.orange, Icons.home_outlined,
        ins.notHomeDisputedAt != null ? '$text\n${VisitArrival.t(context, 'dispute_pending')}' : text);
  }

  List<Widget> _arrivalInfo(Inspection ins) {
    if (!(ins.isDeposit && ins.status == 'paid' && ins.arrivedAt != null)) return const [];
    return [
      Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(VisitArrival.t(context, 'cust_arrived'),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
    ];
  }

  List<Widget> _visitChangeBox(Inspection ins, bool busy) {
    if (ins.status != 'paid' || ins.visitAt == null) return const [];
    final fmt = DateFormat('EEE d.M.y HH:mm');
    final out = <Widget>[];
    if (ins.hasOpenChange && ins.changeBy == 'craftsman') {
      out.add(Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(VisitChange.t(context, 'asked_by_craftsman'),
              style: const TextStyle(fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w600))));
      for (var si = 0; si < ins.changeSlots.length; si++) {
        out.add(Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: ElevatedButton.icon(
                onPressed: busy ? null : () => _runInspectionAction(ins.id,
                    () => InspectionService.respondVisitChange(ins.id, index: si),
                    VisitChange.t(context, 'accepted')),
                icon: const Icon(Icons.event_available, size: 16),
                label: Text(fmt.format(ins.changeSlots[si])))));
      }
      out.add(OutlinedButton(
          onPressed: busy ? null : () => _runInspectionAction(ins.id,
              () => InspectionService.respondVisitChange(ins.id, decline: true),
              VisitChange.t(context, 'declined')),
          child: Text(VisitChange.t(context, 'keep_original'))));
      return out;
    }
    if (ins.hasOpenChange && ins.changeBy == 'customer') {
      out.add(Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('${VisitChange.t(context, 'pending_mine')}\n${ins.changeSlots.map(fmt.format).join('\n')}',
              style: TextStyle(fontSize: 12, height: 1.4, color: Colors.grey.shade700))));
    }
    if (ins.canChangeVisit) {
      out.add(OutlinedButton.icon(
          onPressed: busy ? null : () => _requestVisitChange(ins),
          icon: const Icon(Icons.edit_calendar_outlined, size: 16),
          label: Text(VisitChange.t(context, 'btn'))));
    } else if (ins.status == 'paid' && ins.visitAt != null && ins.rescheduleCount >= Inspection.maxReschedules) {
      out.add(Text(VisitChange.t(context, 'limit'),
          style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)));
    }
    return out;
  }

  final Set<String> _zz7Refreshed = {};
  List<Widget> _zz7ContactBox(Inspection ins) {
    final c = ins.craftsmanContact;
    if (c == null) {
      if (_zz7Refreshed.add(ins.id)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          InspectionService.refreshContacts(ins.id).catchError((_) {});
        });
      }
      return const [];
    }
    return [
      InspectionContactCard(
          title: 'insp_contact_craftsman'.tr(),
          name: c['name']?.toString(),
          phone: c['phone']?.toString()),
    ];
  }

  Widget _buildInspectionBlock(_CraftsmanInterest interest) {
    final id = interest.craftsman.id;
    final ins = _inspections[id];
    final offer = _offers[id];
    String fmt(DateTime d) => DateFormat('d.M.y HH:mm').format(d);
    Widget box(Color c, IconData icon, String text, [List<Widget> actions = const []]) =>
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: c.withOpacity(0.07),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.withOpacity(0.3))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, size: 16, color: c),
              const SizedBox(width: 8),
              Expanded(child: Text(text,
                  style: const TextStyle(fontSize: 12.5, height: 1.4))),
            ]),
            if (actions.isNotEmpty) ...[const SizedBox(height: 8), ...actions],
          ]));
    final busy = ins != null && _busyInspections.contains(ins.id);

    if (ins == null || ins.status == 'awaiting_payment') {
      final dates = (offer?.proposedDates ?? '').isEmpty ? '' :
          '\n${'inspection_proposed_dates'.tr()}: ${offer!.proposedDates}';
      return box(_kPrimary, Icons.home_repair_service_outlined,
          '${'inspection_wants_visit'.tr()}$dates');
    }
    final nh = _notHomeBox(ins, busy, box); // zz29
    if (nh != null) return nh;
    switch (ins.status) {
      case 'paid':
        return box(_kPrimary, Icons.event_available_outlined,
            ins.visitAt != null
                ? 'insp_visit_confirmed'.tr(namedArgs: {'date': fmt(ins.visitAt!)})
                : ins.proposedSlots.isNotEmpty
                    ? 'insp_slots_pick'.tr()
                    : (ins.isDirect ? 'cm_insp_chosen_waiting'.tr() : 'inspection_paid_waiting_date'.tr()),
            [
              ..._zz7ContactBox(ins),
              ..._arrivalInfo(ins), // zz29
              ..._visitChangeBox(ins, busy), // zz28
              if (ins.visitAt == null)
                for (var si = 0; si < ins.proposedSlots.length; si++)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: ElevatedButton.icon(
                          onPressed: busy ? null : () => _runInspectionAction(
                              ins.id,
                              () => InspectionService.confirmSlot(ins.id, si),
                              'insp_slot_confirmed_snack'.tr()),
                          icon: const Icon(Icons.event_available, size: 16),
                          label: Text(fmt(ins.proposedSlots[si])))),
              if (ins.visitAt == null && ins.proposedSlots.isNotEmpty)
                TextButton(
                    onPressed: busy ? null : () => _rejectSlots(ins),
                    child: Text('insp_slots_other'.tr())),
              if (ins.noShowReportedAt != null) // zz26
                Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(DepositTexts.of(context, 'noshow_reported'),
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.4))),
              if (ins.canReportNoShow) // zz26
                Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: OutlinedButton.icon(
                        onPressed: busy ? null : () => _reportNoShow(ins),
                        icon: const Icon(Icons.report_gmailerrorred_outlined, size: 16),
                        label: Text(DepositTexts.of(context, 'noshow_btn')))),
              OutlinedButton(
                  onPressed: busy ? null : () => _cancelInspection(ins),
                  child: Text('inspection_cancel_btn'.tr())),
            ]);
      case 'visited':
        return box(Colors.orange, Icons.fact_check_outlined,
            'inspection_visited_confirm'.tr(),
            [ElevatedButton(
                onPressed: busy ? null : () => _runInspectionAction(ins.id,
                    () => InspectionService.confirmDone(ins.id),
                    'inspection_confirmed_snack'.tr()),
                child: Text('inspection_confirm_btn'.tr()))]);
      case 'confirmed':
        if (ins.lateCancelled) {
          return box(Colors.grey, Icons.cancel_outlined,
              'inspection_cancel_late'.tr());
        }
        return box(Colors.green, Icons.check_circle_outline,
            _quotes.containsKey(id)
                ? 'inspection_quote_ready'.tr()
                : '${'inspection_waiting_quote'.tr()}${ins.quoteDueAt != null ? ' (${DateFormat('d.M.y').format(ins.quoteDueAt!)})' : ''}');
      case 'quote_accepted':
        return box(Colors.green, Icons.check_circle_outline,
            'inspection_credited'.tr());
      case 'refunded':
        return box(Colors.grey, Icons.undo_outlined,
            ins.isDeposit && ins.refundAmount != null && ins.refundAmount! < ins.fee
                ? '${'inspection_refunded'.tr()}\n${DepositTexts.of(context, 'refunded_partial', args: {
                    'refund': Markets.format(ins.refundAmount!, marketCode: ins.market),
                    'keep': Markets.format(ins.fee - ins.refundAmount!, marketCode: ins.market)})}'
                : 'inspection_refunded'.tr());
    }
    return const SizedBox.shrink();
  }

  Widget _buildQuoteBlock(_CraftsmanInterest interest) {
    final q = _quotes[interest.craftsman.id];
    if (q == null) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(12)),
        child: Text('quote_no_quote'.tr(),
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600)));
    }
    if (q.isDeclined) { // v200: odmietnutá ponuka – kompaktný šedý blok
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: Colors.red.withOpacity(0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.red.withOpacity(0.25))),
        child: Row(children: [
          Icon(Icons.cancel_outlined, size: 16, color: Colors.red.shade400),
          const SizedBox(width: 6),
          Expanded(child: Text('quote_declined_badge'.tr(),
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13,
                  color: Colors.red.shade400))),
          Text('${q.customerGross.toStringAsFixed(2)} ${widget.request.currencySymbol}',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600,
                  decoration: TextDecoration.lineThrough)),
        ]));
    }
    final wv = interest.craftsman.commissionVatPercent; // v160: DPH platiteľa
    final low = _lowest;
    final isLowest = low != null && (q.customerGross - low).abs() < 0.005;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.green.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green.withOpacity(0.3))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.request_quote_outlined,
              size: 16, color: Colors.green.shade700),
          const SizedBox(width: 6),
          Expanded(child: Text('quote_badge'.tr(),
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13,
                  color: Colors.green.shade800))),
          if (isLowest)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                  color: Colors.green.shade600,
                  borderRadius: BorderRadius.circular(10)),
              child: Text('quote_lowest'.tr(),
                  style: const TextStyle(color: Colors.white,
                      fontSize: 10.5, fontWeight: FontWeight.bold))),
        ]),
        const SizedBox(height: 8),
        if (q.photoUrl != null && q.photoUrl!.isNotEmpty) ...[
          GoodsPhoto(url: q.photoUrl!),
          const SizedBox(height: 8),
        ],
        _qRow((_goodsReq ? (_rentReq ? 'quote_rent_short' : 'quote_goods_short') : (_rideReq ? 'quote_ride_short' : 'quote_labor_short')).tr(), q.customerLabor),
        if (q.material > 0)
          _qRow((_goodsReq ? (_rentReq ? 'quote_rent_extra_short' : 'quote_postage_short') : (_rideReq ? 'quote_ride_extra_short' : 'quote_material_short')).tr(), q.customerMaterial),
        if (q.materialNote != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(q.materialNote!,
                style: TextStyle(fontSize: 11.5,
                    color: Colors.grey.shade600, height: 1.3))),
        if (wv > 0)
          _qRow('${'quote_vat'.tr()} ${wv.toStringAsFixed(0)} %', Pricing.round2(q.customerNet * wv / 100))
        else if (Pricing.vatEnabled)
          _qRow('${(widget.request.market == 'US' || widget.request.market == 'CA' ? 'quote_salestax' : 'quote_vat').tr()} ${Pricing.vatPercent.toStringAsFixed(0)} %', q.customerVat),
        const Divider(height: 14),
        _qRow('${'quote_total'.tr()}${wv > 0 ? ' ${'price_incl_vat'.tr()}' : Pricing.vatSuffix}',
            wv > 0 ? Pricing.round2(q.customerNet * (1 + wv / 100)) : q.customerGross, bold: true),
        if (q.duration != null) ...[
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.schedule_outlined,
                size: 13, color: Colors.grey.shade500),
            const SizedBox(width: 6),
            Expanded(child: Text(q.duration!,
                style: TextStyle(fontSize: 12.5,
                    color: Colors.grey.shade700))),
          ]),
        ],
      ]));
  }

  Widget _buildEmpty() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: _kPrimary.withOpacity(0.07), shape: BoxShape.circle),
          child: Icon(Icons.people_outline, size: 52,
              color: _kPrimary.withOpacity(0.4))),
        const SizedBox(height: 20),
        Text('noInterested'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.bold,
                fontSize: 16, color: Color(0xFF1E293B))),
      ])));

  Widget _buildCraftsmanCard(_CraftsmanInterest interest) {
    final c = interest.craftsman;
    final profLabel = c.profession.startsWith('prof_')
        ? c.profession.tr() : c.profession;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kPrimary.withOpacity(0.08)),
        boxShadow: [BoxShadow(
          color: Colors.black.withOpacity(0.05),
          blurRadius: 14, offset: const Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

        // Header
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
              _kDeep.withOpacity(0.06), _kAccent.withOpacity(0.04)],
              begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20))),
          child: Row(children: [
            Container(
              width: 56, height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                    color: _kPrimary.withOpacity(0.2), width: 2),
                boxShadow: [BoxShadow(
                    color: _kPrimary.withOpacity(0.15),
                    blurRadius: 8)]),
              child: ClipOval(child: c.profileImage != null
                  ? Image.network(c.profileImage!, fit: BoxFit.cover)
                  : Container(
                      color: _kPrimary.withOpacity(0.1),
                      child: const Icon(Icons.handyman,
                          size: 24, color: _kPrimary)))),
            const SizedBox(width: 12),
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(c.name, style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B)))),
                if (c.isVerified)
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.08),
                      shape: BoxShape.circle),
                    child: const Icon(Icons.verified,
                        size: 14, color: _kPrimary)),
              ]),
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    _kPrimary.withOpacity(0.12),
                    _kAccent.withOpacity(0.08)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: _kPrimary.withOpacity(0.2))),
                child: Text(profLabel, style: const TextStyle(
                    fontSize: 11, color: _kPrimary,
                    fontWeight: FontWeight.w600))),
              if (c.cityName != null) ...[
                const SizedBox(height: 4),
                Row(children: [
                  Icon(Icons.location_on,
                      size: 12, color: Colors.grey.shade400),
                  const SizedBox(width: 3),
                  Text(c.cityName!, style: TextStyle(
                      color: Colors.grey.shade500, fontSize: 12)),
                ]),
              ],
            ])),
            OpenChatButton( // zz6: chat s remeselnikom, ktory reagoval
                otherUserId: c.id,
                otherUserName: c.name,
                requestId: widget.request.id,
                customerId: widget.request.customerId,
                craftsmanId: c.id),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.amber.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.star_rounded,
                      size: 13, color: Colors.amber),
                  const SizedBox(width: 3),
                  Text(c.rating.toStringAsFixed(1),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13)),
                ])),
              if (c.displayRate != null && c.displayRate! > 0) ...[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_kDeep, _kPrimary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    '${c.displayRate!.toStringAsFixed(0)} ${widget.request.currencySymbol}/h',
                    style: const TextStyle(color: Colors.white,
                        fontWeight: FontWeight.bold, fontSize: 12))),
              ],
            ]),
          ])),

        // Body
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [

            // zz58 begin
            InterestTrustStrip(
                key: ValueKey('zz58_${interest.craftsman.id}'),
                craftsman: interest.craftsman,
                requestLocation: widget.request.location,
                badges: _zz60Badges(interest)), // zz60 begin
            if (_interested.length > 1)
              Align(
                alignment: Alignment.centerLeft,
                child: FilterChip(
                  avatar: const Icon(Icons.compare_arrows_rounded, size: 16),
                  label: Text('zz60_compare'.tr()),
                  selected: _zz60Cmp.contains(interest.craftsman.id),
                  onSelected: (v) {
                    final id = interest.craftsman.id;
                    if (v && _zz60Cmp.length >= 3) {
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('zz60_compare_max'.tr())));
                      return;
                    }
                    setState(() { v ? _zz60Cmp.add(id) : _zz60Cmp.remove(id); });
                  })),
            const SizedBox(height: 10),
            // zz58 end

            // Message
            if (interest.message != null &&
                interest.message!.isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200)),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Icon(Icons.chat_bubble_outline,
                      size: 14, color: Colors.grey.shade400),
                  const SizedBox(width: 8),
                  Expanded(child: Text(interest.message!,
                      style: TextStyle(
                          color: Colors.grey.shade700,
                          fontSize: 13, height: 1.4))),
                ])),
              const SizedBox(height: 10),
            ],

            // v195zh-g: dopyt sa zmenil po reakcii remeselníka
            if (_editLevel(interest.craftsman.id) > 0)
              _buildEditBadge(_editLevel(interest.craftsman.id)),

            // Obhliadka (stav, potvrdenie, zrušenie)
            if (widget.request.quoteByInspection)
              _buildInspectionBlock(interest),

            // Cenová ponuka
            if (widget.request.quoteRequired &&
                (!widget.request.quoteByInspection ||
                    _inspections[interest.craftsman.id]?.status == 'confirmed' ||
                    _quotes.containsKey(interest.craftsman.id)))
              _buildQuoteBlock(interest),

            // Customer's reply (already sent)
            if (interest.customerReply != null &&
                interest.customerReply!.isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _kPrimary.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kPrimary.withOpacity(0.15))),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  const Icon(Icons.reply_outlined,
                      size: 14, color: _kPrimary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(
                      '${'yourReplyLabel'.tr()}: ${interest.customerReply}',
                      style: const TextStyle(
                          color: _kPrimary,
                          fontSize: 12.5, height: 1.4))),
                ])),
              const SizedBox(height: 10),
            ],

            // Skills
            if (c.skills.isNotEmpty) ...[
              Wrap(spacing: 6, runSpacing: 6,
                children: c.skills.take(4).map((s) {
                  final label = s.startsWith('prof_') ? s.tr() : s;
                  final icon =
                      kProfessionIcons[s] ?? Icons.handyman_outlined;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(12)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, size: 11,
                          color: Colors.grey.shade500),
                      const SizedBox(width: 4),
                      Text(label, style: TextStyle(
                          fontSize: 11, color: Colors.grey.shade600)),
                    ]));
                }).toList()),
              const SizedBox(height: 12),
            ],

            // Reply + Select buttons
            Row(children: [
              Expanded(
                flex: 1,
                child: GestureDetector(
                  onTap: () => _replyToCraftsman(interest),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        vertical: 13, horizontal: 4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _kPrimary.withOpacity(0.3))),
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                      const Icon(Icons.reply_outlined,
                          color: _kPrimary, size: 16),
                      const SizedBox(width: 6),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                              interest.customerReply != null &&
                                      interest.customerReply!.isNotEmpty
                                  ? 'editReply'.tr()
                                  : 'reply'.tr(),
                              maxLines: 1,
                              style: const TextStyle(color: _kPrimary,
                                  fontWeight: FontWeight.w600, fontSize: 13))),
                      ),
                    ])))),
              if (_canSelect(interest)) ...[
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: GestureDetector(
                  onTap: () => _selectCraftsman(interest),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        vertical: 13, horizontal: 4),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_kDeep, _kPrimary],
                        begin: Alignment.topLeft, end: Alignment.bottomRight),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [BoxShadow(
                        color: _kPrimary.withOpacity(0.3),
                        blurRadius: 10, offset: const Offset(0, 4))]),
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                      const Icon(Icons.check_circle_outline,
                          color: Colors.white, size: 18),
                      const SizedBox(width: 6),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(_selectLabel(interest),
                              maxLines: 1,
                              style: const TextStyle(color: Colors.white,
                                  fontWeight: FontWeight.bold, fontSize: 14))),
                      ),
                    ])))),
              ],
            ]),
            if (widget.request.quoteRequired &&
                _quotes[interest.craftsman.id] != null &&
                !_quotes[interest.craftsman.id]!.isDeclined &&
                (_liveRaw ?? widget.request.rawData)['status'] == 'open')
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => _declineQuote(interest),
                  icon: Icon(Icons.close_rounded, size: 16, color: Colors.red.shade400),
                  label: Text('quote_decline_btn'.tr(),
                      style: TextStyle(color: Colors.red.shade400, fontSize: 12.5)))),
            const SizedBox(height: 16),
          ])),
      ]));
  }

  // v200: zákazník odmietne jednu ponuku (dopyt ostáva otvorený)
  Future<void> _declineQuote(_CraftsmanInterest interest) async {
    final name = interest.craftsman.name;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('quote_decline_title'.tr()),
        content: Text('quote_decline_body'.tr(namedArgs: {'name': name})),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('quote_decline_back'.tr())),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('quote_decline_confirm'.tr(),
                  style: const TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ServiceRequestService.declineQuote(
          requestId: widget.request.id, craftsmanId: interest.craftsman.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('quote_declined_snack'.tr()),
          backgroundColor: Colors.green));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('quote_decline_err'.tr()),
          backgroundColor: Colors.red));
    }
  }
}

class _CraftsmanInterest {
  final Craftsman craftsman;
  final String? message;
  String? customerReply;
  _CraftsmanInterest({required this.craftsman, this.message, this.customerReply});
}