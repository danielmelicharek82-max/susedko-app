// lib/screens/customer/create_work_order_screen.dart

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../utils/provider_policy.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:table_calendar/table_calendar.dart';
import '../../widgets/calendar_request.dart'; // zz11
import 'package:intl/intl.dart';
import '../../models/craftsman.dart';
import '../../models/work_order.dart';
import '../../models/quote.dart';
import '../../services/work_order_service.dart';
import '../auth/craftsman_register_form.dart'; // kProfessionIcons
import '../auth/billing_profile_screen.dart';
import '../customer/service_request_screen.dart'; // kProfessionCategories
import '../../utils/pricing.dart';
import 'work_order_payment_screen.dart';

const _kPrimary = Color(0xFF2563EB);
const _kDeep    = Color(0xFF1E40AF);
const _kAccent  = Color(0xFF60A5FA);
const _kBg      = Color(0xFFF0F4FF);

class CreateWorkOrderScreen extends StatefulWidget {
  final Craftsman craftsman;
  final String? serviceRequestId;
  final String? initialProfession;

  /// Vybraná cenová ponuka. Ak je zadaná, ide o zákazku s PEVNOU CENOU:
  /// hodiny sa nevyberajú, cena je daná ponukou a zaplatí sa záloha na
  /// materiál + doplatok po dokončení. [serviceRequestId] je povinné.
  final Quote? quote;
  final String? initialDescription;
  // v47-hourly-flow: predvyplnenie z hromadného dopytu
  final String? initialAddress;
  final String? initialCategory;
  final int? initialEstimatedHours;

  const CreateWorkOrderScreen({
    super.key,
    required this.craftsman,
    this.serviceRequestId,
    this.initialProfession,
    this.quote,
    this.initialDescription,
    this.initialAddress,
    this.initialCategory,
    this.initialEstimatedHours,
  });

  @override
  State<CreateWorkOrderScreen> createState() =>
      _CreateWorkOrderScreenState();
}

class _CreateWorkOrderScreenState
    extends State<CreateWorkOrderScreen> {
  final _descController    = TextEditingController();
  final _addressController = TextEditingController();
  final _noteController    = TextEditingController();

  DateTime _focusedDay  = DateTime.now();
  DateTime? _selectedDay;   // začiatočný deň rozsahu (aj pri jednodňovej zákazke)
  DateTime? _rangeEndDay;   // posledný deň rozsahu — null/rovnaký ako _selectedDay = jednodňová zákazka
  String? _selectedSlot;
  Map<String, List<String>> _availability = {};
  bool _loadingSlots = true;

  late String _selectedProfession;
  late String _selectedCategory;
  int _estimatedHours = 2;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _selectedProfession = widget.initialProfession != null &&
            kProfessionCategories.containsKey(widget.initialProfession)
        ? widget.initialProfession!
        : kProfessionCategories.keys.first;
    _selectedCategory =
        kProfessionCategories[_selectedProfession]!.first;
    if (widget.initialDescription != null) {
      _descController.text = widget.initialDescription!;
    }
    if (widget.initialAddress != null && widget.initialAddress!.trim().isNotEmpty) {
      _addressController.text = widget.initialAddress!.trim();
    }
    if (widget.initialCategory != null &&
        kProfessionCategories[_selectedProfession]!.contains(widget.initialCategory)) {
      _selectedCategory = widget.initialCategory!;
    }
    if (widget.initialEstimatedHours != null && widget.initialEstimatedHours! > 0) {
      _estimatedHours = widget.initialEstimatedHours!;
    }
    _loadAvailability();
  }

  bool get _isQuote => widget.quote != null;
  /// v132: objednávka tovaru (iné texty, žiadna záloha na materiál)
  bool get _gw => _selectedProfession.toString().startsWith('prof_tovary_') || _rent;
  bool get _rent => _selectedProfession.toString().startsWith('prof_prenajom_'); // v195
  // v195i: obdobie prenájmu a presný termín dopravy aj pri priamej objednávke
  DateTimeRange? _rentRange;
  DateTime? _exactAt;
  bool get _needsExact => const {'prof_transfer_letisko', 'prof_preprava_osob'}.contains(_selectedProfession.toString());
  String _fmtD(DateTime d) => '${d.day}.${d.month}.${d.year}';
  String _fmtDT(DateTime d) =>
      '${_fmtD(d)} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  Future<void> _pickRentRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 730)),
      initialDateRange: _rentRange);
    if (r != null) setState(() => _rentRange = r);
  }
  Future<void> _pickExact() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = await showDatePicker(
      context: context,
      initialDate: _exactAt != null && !_exactAt!.isBefore(today) ? _exactAt! : today.add(const Duration(days: 1)),
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: _exactAt != null ? TimeOfDay.fromDateTime(_exactAt!) : const TimeOfDay(hour: 9, minute: 0));
    if (t == null) return;
    setState(() => _exactAt = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }
  String _descFinal() {
    final t = _descController.text.trim();
    if (_rent && _rentRange != null) {
      return '🔑 ${'rent_period_line'.tr(namedArgs: {'from': _fmtD(_rentRange!.start), 'to': _fmtD(_rentRange!.end)})}\n$t';
    }
    if (_needsExact && _exactAt != null) {
      return '📅 ${'exact_term_line'.tr(namedArgs: {'when': _fmtDT(_exactAt!)})}\n$t';
    }
    return t;
  }
  String _gk(String s) => '${_rent ? 'rw' : 'gw'}_$s'; // v195: texty prenájmu
  /// v195j: zákazník vyberá len z profesií tohto remeselníka
  List<String> get _offeredProfessions {
    final mine = <String>{
      ...widget.craftsman.skills,
      if (widget.craftsman.profession.toString().isNotEmpty) widget.craftsman.profession.toString(),
      _selectedProfession,
    };
    final l = kProfessionCategories.keys.where(mine.contains).toList();
    return l.isEmpty ? kProfessionCategories.keys.toList() : l;
  }
  bool get _isGoods => isGoodsProfession(_selectedProfession); // v195j: podľa vybranej profesie

  /// Záloha na materiál s DPH (zrkadlí server: billing.fixedPricing).
  double _quoteDepositGross(Quote q) {
    final m = q.customerMaterial;
    if (m <= 0) return 0;
    final vat = Pricing.vatEnabled ? Pricing.vatAmount(m) : 0.0;
    return Pricing.round2(m + vat);
  }

  @override
  void dispose() {
    _descController.dispose();
    _addressController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String _dateKey(DateTime day) =>
      '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

  Future<void> _loadAvailability() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('craftsmen')
          .doc(widget.craftsman.id)
          .collection('availability')
          .doc('slots')
          .get(const GetOptions(source: Source.server)); // zz14: vzdy cerstve zo servera
      if (doc.exists) {
        final data = doc.data() ?? {};
        final map = <String, List<String>>{};
        data.forEach((k, v) => map[k] = List<String>.from(v ?? []));
        setState(() => _availability = map);
      }
    } catch (e) { debugPrint('availability error: $e'); }
    finally {
      if (mounted) setState(() => _loadingSlots = false);
    }
  }

  List<String> _slotsForDay(DateTime? day) =>
      day == null ? [] : _availability[_dateKey(day)] ?? [];

  bool _hasSlots(DateTime day) => _slotsForDay(day).isNotEmpty;

  // zz11: remeselnik nema ziadne buduce volne terminy -> zakaznik nevie objednat
  bool _noFutureSlotsAtAll() => !zz11HasFutureSlots(_availability.map((k, v) => MapEntry(k, v)));

  // Pri viacdňovej zákazke dni BEZ nastaveného slotu (víkend, voľno v
  // strede týždňa...) jednoducho NEBLOKUJÚ odoslanie objednávky — server
  // (createWorkOrder) ich tichým preskočením akceptuje, keďže sa v nich
  // aj tak nepracuje. Táto funkcia vracia zoznam takých dní LEN kvôli
  // informačnej poznámke pre zákazníka ("v tieto dni sa nepracuje"),
  // nie kvôli blokovaniu odoslania.
  List<DateTime> _freeRangeDays() {
    if (_selectedDay == null || _rangeEndDay == null) return [];
    if (isSameDay(_selectedDay, _rangeEndDay)) return [];
    final free = <DateTime>[];
    var cursor = DateTime(_selectedDay!.year, _selectedDay!.month, _selectedDay!.day)
        .add(const Duration(days: 1));
    final end = DateTime(_rangeEndDay!.year, _rangeEndDay!.month, _rangeEndDay!.day);
    while (!cursor.isAfter(end)) {
      if (!_hasSlots(cursor)) free.add(cursor);
      cursor = cursor.add(const Duration(days: 1));
    }
    return free;
  }

  bool get _isMultiDay =>
      _selectedDay != null && _rangeEndDay != null && !isSameDay(_selectedDay, _rangeEndDay);

  Future<void> _submit() async {
    if (!_isGoods && !_needsExact && (_selectedDay == null || _selectedSlot == null)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('createWorkOrder_select_date_time'.tr()),
          backgroundColor: Colors.orange));
      return;
    }
    if (_rent && _rentRange == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('rent_period_required'.tr()), backgroundColor: Colors.orange));
      return;
    }
    if (_needsExact && _exactAt == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('exact_term_required'.tr()), backgroundColor: Colors.orange));
      return;
    }
    if (_descController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('createWorkOrder_fill_desc'.tr()),
          backgroundColor: Colors.orange));
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // Pred objednávkou musia byť vyplnené fakturačné údaje (telefón, adresa,
    // pri firme IČO/DIČ) — potrebné na vystavenie faktúry.
    if (!await BillingProfileScreen.ensureReady(context, 'customer')) return;
    if (!mounted) return;

    setState(() => _submitting = true);
    try {
      final DateTime scheduledAt;
      if (_isGoods) {
        scheduledAt = DateTime.now(); // tovar: bez termínu
      } else if (_needsExact) {
        scheduledAt = _exactAt!; // v195j: presný dátum + čas (doprava)
      } else {
        final timeParts = _selectedSlot!.split(':');
        scheduledAt = DateTime(
          _selectedDay!.year, _selectedDay!.month, _selectedDay!.day,
          int.parse(timeParts[0]), int.parse(timeParts[1]));
      }

      // scheduledEndAt sa posiela len pri skutočne viacdňovom rozsahu —
      // pri jednodňovej zákazke (rangeEnd == null alebo rovnaký deň) ostáva
      // null, presne ako doteraz.
      final scheduledEndAt = _isMultiDay
          ? DateTime(_rangeEndDay!.year, _rangeEndDay!.month, _rangeEndDay!.day)
          : null;

      final customerDoc = await FirebaseFirestore.instance
          .collection('users').doc(user.uid).get();
      final customerData = customerDoc.data() ?? {};

      final order = WorkOrder(
        id:          '',
        customerId:  user.uid,
        craftsmanId: widget.craftsman.id,
        customerSnapshot: {
          'name':  customerData['name'] ?? user.displayName ?? user.email,
          'email': user.email,
        },
        craftsmanSnapshot: {
          'name':         widget.craftsman.name,
          'profileImage': widget.craftsman.profileImage,
          'cityName':     widget.craftsman.cityName,
          'profession':   widget.craftsman.profession,
        },
        profession:       _selectedProfession,
        category:         _selectedCategory,
        description:      _descFinal(),
        address:          _addressController.text.trim().isEmpty
                              ? null : _addressController.text.trim(),
        note:             _noteController.text.trim().isEmpty
                              ? null : _noteController.text.trim(),
        scheduledAt:      scheduledAt,
        scheduledEndAt:   scheduledEndAt,
        estimatedHours:   _estimatedHours,
        serviceRequestId: widget.serviceRequestId,
        hourlyRate:       _isQuote ? null : widget.craftsman.displayRate,
        createdAt:        DateTime.now(),
      );

      final newOrderId = await WorkOrderService.create(order,
          fromQuote: _isQuote,
          expectedNet: _isQuote ? widget.quote!.customerNet : null);

      // Pevná cena so zálohou na materiál: zákazník ju platí hneď po prijatí
      // ponuky (pri termíne ďalej ako 14 dní až 14 dní pred ním — vtedy dostane
      // pripomienku a zaplatí ju v zákazke).
      WorkOrder? depositOrder;
      if (_isQuote) {
        try {
          final snap = await FirebaseFirestore.instance
              .collection('work_orders').doc(newOrderId).get();
          if (snap.exists) {
            final o = WorkOrder.fromFirestore(snap);
            if (o.depositDue && o.depositPayableNow) depositOrder = o;
          }
        } catch (_) {/* zálohu zaplatí zákazník v zákazke */}
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(depositOrder != null
                ? 'order_created_pay_deposit'.tr()
                : (_gw ? _gk('success') : 'createWorkOrder_success').tr()),
            backgroundColor: Colors.green));
        if (depositOrder != null) {
          final o = depositOrder;
          Navigator.pushReplacement(context, MaterialPageRoute(
              builder: (_) => WorkOrderPaymentScreen(order: o)), result: true);
        } else {
          Navigator.pop(context, true);
        }
      }
    } catch (e) {
      final msg = e.toString();
      String? friendly;
      if (msg.contains('QUOTE_CHANGED')) friendly = 'quote_changed_err'.tr();
      else if (msg.contains('QUOTE_NOT_FOUND')) friendly = 'quote_gone_err'.tr();
      else if (msg.contains('REQUEST_CLOSED')) friendly = 'quote_request_closed_err'.tr();
      else if (msg.contains('SLOT_TAKEN')) {
        friendly = 'slot_taken_err'.tr(); // v195l
        if (mounted) { // zz14: obnov kalendar a zrus vybrany termin
          setState(() { _selectedSlot = null; _loadingSlots = true; });
          _loadAvailability();
        }
      }
      else if (msg.contains('QUOTE_STALE')) friendly = 'zz15_quote_stale_err'.tr(); // zz15
      else if (msg.contains('CRAFTSMAN_BLOCKED')) friendly = 'zz15_blocked_err'.tr(); // zz15
      else if (msg.contains('TRANSPORT_LICENCE_REQUIRED')) friendly = 'transport_licence_err'.tr();
      else if (msg.contains('PROVIDER_NOT_ALLOWED')) friendly = 'provider_not_allowed_err'.tr();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(friendly ?? '${'error'.tr()}: $e'),
          backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final slots = _slotsForDay(_selectedDay);
    // Zobrazená sadzba (s DPH, ak sú ceny s DPH zapnuté). Na zákazku sa
    // posiela sadzba bez DPH (widget.craftsman.displayRate vo _submit).
    final displayRate = widget.craftsman.displayRateForCustomer;
    final profLabel = widget.craftsman.profession.startsWith('prof_')
        ? widget.craftsman.profession.tr()
        : widget.craftsman.profession;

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
                        Text((_gw ? _gk('title') : 'createWorkOrder_title').tr(),
                          style: const TextStyle(
                            color: Colors.white, fontSize: 22,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5)),
                        const SizedBox(height: 2),
                        Text(widget.craftsman.name,
                          style: const TextStyle(
                            color: Colors.white70, fontSize: 13)),
                      ])),
                ])),
            ),
          ),
        ],
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 60),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [

            // ── Craftsman header card ──────────────────────────────────
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _kPrimary.withOpacity(0.1)),
                boxShadow: [BoxShadow(
                    color: _kPrimary.withOpacity(0.07),
                    blurRadius: 14, offset: const Offset(0, 4))]),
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
                  child: ClipOval(child: widget.craftsman.profileImage != null
                      ? Image.network(widget.craftsman.profileImage!,
                          fit: BoxFit.cover)
                      : Container(
                          color: _kPrimary.withOpacity(0.1),
                          child: const Icon(Icons.handyman,
                              size: 24, color: _kPrimary)))),
                const SizedBox(width: 12),
                Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(widget.craftsman.name, style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15,
                      color: Color(0xFF1E293B))),
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10)),
                    child: Text(profLabel, style: const TextStyle(
                        color: _kPrimary, fontSize: 11,
                        fontWeight: FontWeight.w600))),
                  if (widget.craftsman.cityName != null) ...[
                    const SizedBox(height: 3),
                    Row(children: [
                      Icon(Icons.location_on,
                          size: 11, color: Colors.grey.shade400),
                      const SizedBox(width: 3),
                      Text(widget.craftsman.cityName!,
                          style: TextStyle(
                              color: Colors.grey.shade500,
                              fontSize: 11)),
                    ]),
                  ],
                ])),
                if (_isQuote)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_kDeep, _kPrimary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight),
                      borderRadius: BorderRadius.circular(14)),
                    child: Column(children: [
                      Text('${(Pricing.vatEnabled ? widget.quote!.customerGross : widget.quote!.customerNet).toStringAsFixed(2)} ${widget.craftsman.currencySymbol}',
                          style: const TextStyle(color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.bold)),
                      Text('order_fixed_price'.tr(),
                          style: TextStyle(color: Colors.white.withOpacity(0.8),
                              fontSize: 10)),
                    ]))
                else if (displayRate != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_kDeep, _kPrimary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight),
                      borderRadius: BorderRadius.circular(14)),
                    child: Column(children: [
                      Text('${displayRate.toStringAsFixed(0)} ${widget.craftsman.currencySymbol}',
                          style: const TextStyle(color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold)),
                      Text('createWorkOrder_per_hour'.tr() + (widget.craftsman.showsVatTag ? ' ${'price_incl_vat'.tr()}' : ''),
                          style: TextStyle(color: Colors.white.withOpacity(0.8),
                              fontSize: 10)),
                    ])),
              ])),
            const SizedBox(height: 14),

            // ── Info banner ────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.green.shade200)),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(9)),
                  child: Icon(Icons.verified_user_outlined,
                      color: Colors.green.shade700, size: 16)),
                const SizedBox(width: 12),
                Expanded(child: Text((_gw ? _gk('banner') : 'createOrderInfoBanner').tr(),
                    style: TextStyle(fontSize: 12,
                        color: Colors.green.shade800, height: 1.4))),
              ])),
            const SizedBox(height: 20),

            // ── Profession ─────────────────────────────────────────────
            _sectionTitle('createWorkOrder_profession'.tr(),
                Icons.handyman_outlined),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 8)]),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedProfession,
                  isExpanded: true,
                  items: _offeredProfessions.map((key) =>
                      DropdownMenuItem(
                          value: key,
                          child: Row(children: [
                            Icon(kProfessionIcons[key] ??
                                Icons.handyman_outlined,
                                size: 16, color: _kPrimary),
                            const SizedBox(width: 8),
                            Expanded(child: Text(key.tr(), overflow: TextOverflow.ellipsis)), // v195k
                          ]))).toList(),
                  onChanged: (v) => setState(() {
                    _selectedProfession = v!;
                    _selectedCategory =
                        kProfessionCategories[v]!.first;
                  })))),
            const SizedBox(height: 16),

            // ── Category ───────────────────────────────────────────────
            _sectionTitle('createWorkOrder_category'.tr(),
                Icons.category_outlined),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8, runSpacing: 8,
              children: (kProfessionCategories[_selectedProfession] ?? [])
                  .map((cat) {
                final sel = _selectedCategory == cat;
                return GestureDetector(
                  onTap: () =>
                      setState(() => _selectedCategory = cat),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: sel ? _kPrimary : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: sel ? _kPrimary : Colors.grey.shade300,
                          width: sel ? 2 : 1),
                      boxShadow: sel ? [BoxShadow(
                          color: _kPrimary.withOpacity(0.2),
                          blurRadius: 6,
                          offset: const Offset(0, 2))] : []),
                    child: Text(cat.tr(), style: TextStyle(fontSize: 13,
                        color: sel ? Colors.white : Colors.grey.shade700,
                        fontWeight: sel
                            ? FontWeight.bold : FontWeight.normal))));
              }).toList()),
            const SizedBox(height: 16),

            // ── Obdobie prenájmu / presný termín (v195i) ───────────────
            if (_rent) ...[
              _sectionTitle('rent_period'.tr(), Icons.event_outlined),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _pickRentRange,
                icon: const Icon(Icons.date_range_outlined),
                label: Text(_rentRange == null
                    ? 'rent_period_pick'.tr()
                    : '${_fmtD(_rentRange!.start)} – ${_fmtD(_rentRange!.end)}')),
              const SizedBox(height: 16),
            ],
            if (_needsExact) ...[
              _sectionTitle('exact_term'.tr(), Icons.event_available_outlined),
              const SizedBox(height: 6),
              Text('exact_term_hint_req'.tr(),
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _pickExact,
                icon: const Icon(Icons.schedule_outlined),
                label: Text(_exactAt == null ? 'exact_term_pick'.tr() : _fmtDT(_exactAt!))),
              const SizedBox(height: 16),
            ],

            // ── Description ────────────────────────────────────────────
            _sectionTitle((_gw ? _gk('desc') : 'createWorkOrder_desc').tr(),
                Icons.description_outlined),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 8)]),
              child: TextField(
                controller: _descController,
                maxLines: 3, maxLength: 500,
                decoration: InputDecoration(
                  hintText: (_gw ? _gk('desc_hint') : 'createWorkOrder_desc_hint').tr(),
                  hintStyle: TextStyle(
                      color: Colors.grey.shade400, fontSize: 13),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.all(14)))),
            const SizedBox(height: 16),

            // ── Address ────────────────────────────────────────────────
            _sectionTitle((_gw ? _gk('address') : 'createWorkOrder_address').tr(),
                Icons.location_on_outlined),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 8)]),
              child: TextField(
                controller: _addressController,
                decoration: InputDecoration(
                  hintText: 'createWorkOrder_address_hint'.tr(),
                  hintStyle: TextStyle(
                      color: Colors.grey.shade400, fontSize: 13),
                  prefixIcon: Icon(Icons.location_on_outlined,
                      color: _kPrimary.withOpacity(0.6), size: 18),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 14)))),
            const SizedBox(height: 16),

            // ── Pevná cena z ponuky ────────────────────────────────────
            if (_isQuote) ...[
              _sectionTitle('order_fixed_price'.tr(), Icons.lock_outline_rounded),
              const SizedBox(height: 10),
              _fixedPriceCard(widget.quote!),
              const SizedBox(height: 20),
            ] else ...[
            // ── Estimated hours ────────────────────────────────────────
            _sectionTitle('createWorkOrder_estimated'.tr(),
                Icons.timer_outlined),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 8)]),
              child: Row(children: [
                GestureDetector(
                  onTap: _estimatedHours > 1
                      ? () => setState(() => _estimatedHours--)
                      : null,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _estimatedHours > 1
                          ? _kPrimary.withOpacity(0.1)
                          : Colors.grey.shade100,
                      shape: BoxShape.circle),
                    child: Icon(Icons.remove,
                        color: _estimatedHours > 1
                            ? _kPrimary : Colors.grey.shade400,
                        size: 18))),
                Expanded(child: Column(children: [
                  Text(
                    'createWorkOrder_hours_label'.tr(namedArgs: {
                      'hours': _estimatedHours.toString(),
                    }),
                    style: const TextStyle(fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E293B)),
                    textAlign: TextAlign.center),
                  if (displayRate != null)
                    Text(
                      _cur('estimatedNote'.tr(namedArgs: {
                        'total': (_estimatedHours * displayRate)
                            .toStringAsFixed(0),
                      })),
                      style: TextStyle(fontSize: 12,
                          color: Colors.grey.shade500),
                      textAlign: TextAlign.center),
                ])),
                GestureDetector(
                  onTap: () => setState(() => _estimatedHours++),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.1),
                      shape: BoxShape.circle),
                    child: Icon(Icons.add,
                        color: _kPrimary,
                        size: 18))),
              ])),
            const SizedBox(height: 20),
            ],

            if (!_loadingSlots && !_isGoods && !_needsExact && _noFutureSlotsAtAll())
              RequestCalendarBox(craftsmanId: widget.craftsman.id), // zz11
            if (!_isGoods && !_needsExact) ...[
            // ── Calendar ───────────────────────────────────────────────
            _sectionTitle('createWorkOrder_date'.tr(),
                Icons.calendar_today_outlined),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 8)]),
              child: TableCalendar(
                firstDay: DateTime.now(),
                lastDay:
                    DateTime.now().add(const Duration(days: 180)),
                focusedDay: _focusedDay,
                rangeSelectionMode: RangeSelectionMode.toggledOn,
                rangeStartDay: _selectedDay,
                rangeEndDay: _rangeEndDay,
                onRangeSelected: (start, end, foc) => setState(() {
                  _selectedDay = start;
                  // Pri prvom ťuknutí vráti balíček end ako null — berieme
                  // to ako jednodňovú zákazku (rangeEnd = rovnaký deň),
                  // kým používateľ neťukne na druhý deň a nevytvorí rozsah.
                  _rangeEndDay = end ?? start;
                  _focusedDay = foc;
                  _selectedSlot = null;
                }),
                enabledDayPredicate: (day) => _hasSlots(day),
                calendarStyle: CalendarStyle(
                  rangeStartTextStyle: const TextStyle(color: Colors.white),
                  rangeEndTextStyle: const TextStyle(color: Colors.white),
                  rangeStartDecoration: const BoxDecoration(
                      color: _kPrimary, shape: BoxShape.circle),
                  rangeEndDecoration: const BoxDecoration(
                      color: _kPrimary, shape: BoxShape.circle),
                  withinRangeDecoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.15), shape: BoxShape.circle),
                  selectedDecoration: const BoxDecoration(
                      color: _kPrimary, shape: BoxShape.circle),
                  todayDecoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.3),
                      shape: BoxShape.circle),
                  disabledTextStyle: TextStyle(
                      color: Colors.grey.shade300)),
                headerStyle: const HeaderStyle(
                    formatButtonVisible: false,
                    titleCentered: true),
                eventLoader: (day) =>
                    _hasSlots(day) ? ['•'] : [],
                calendarBuilders: CalendarBuilders(
                  markerBuilder: (ctx, day, events) {
                    if (events.isEmpty) return null;
                    return Positioned(
                      bottom: 4,
                      child: Container(
                        width: 6, height: 6,
                        decoration: const BoxDecoration(
                            color: _kPrimary,
                            shape: BoxShape.circle)));
                  }),
              )),
            const SizedBox(height: 16),

            // ── Rozsah dní: súhrn vybraného rozsahu / varovanie pri
            //    neplatných dňoch (deň bez dostupnosti v rámci rozsahu) ──
            if (_isMultiDay) ...[
              Builder(builder: (context) {
                final freeDays = _freeRangeDays();
                if (freeDays.isNotEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.blueGrey.shade50,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.blueGrey.shade100)),
                    child: Row(children: [
                      Icon(Icons.info_outline,
                          color: Colors.blueGrey.shade400, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'V tieto dni remeselník nepracuje, budú preskočené: ${freeDays.map((d) => DateFormat('d.M.').format(d)).join(', ')}.',
                          style: TextStyle(
                              color: Colors.blueGrey.shade600, fontSize: 13))),
                    ]));
                }
                return Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: _kPrimary.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    const Icon(Icons.date_range_outlined,
                        color: _kPrimary, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${DateFormat('d. M.').format(_selectedDay!)} – ${DateFormat('d. M. yyyy').format(_rangeEndDay!)} '
                        '(${_rangeEndDay!.difference(_selectedDay!).inDays + 1} dni)',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: _kPrimary))),
                  ]));
              }),
              const SizedBox(height: 16),
            ],

            // ── Time slots ─────────────────────────────────────────────
            if (_selectedDay != null && !_needsExact && !_isGoods) ...[
              _sectionTitle('createWorkOrder_time'.tr(),
                  Icons.access_time_outlined),
              const SizedBox(height: 10),
              _loadingSlots
                  ? const Center(child: CircularProgressIndicator(
                      color: _kPrimary))
                  : slots.isEmpty
                      ? Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                                color: Colors.orange.shade200)),
                          child: Row(children: [
                            Icon(Icons.warning_amber_outlined,
                                color: Colors.orange.shade700,
                                size: 16),
                            const SizedBox(width: 8),
                            Text('createWorkOrder_no_slots'.tr(),
                                style: TextStyle(
                                    color: Colors.orange.shade700,
                                    fontSize: 13)),
                          ]))
                      : Wrap(
                          spacing: 10, runSpacing: 10,
                          children: slots.map((slot) {
                            final sel = _selectedSlot == slot;
                            return GestureDetector(
                              onTap: () =>
                                  setState(() => _selectedSlot = slot),
                              child: AnimatedContainer(
                                duration:
                                    const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 18, vertical: 10),
                                decoration: BoxDecoration(
                                  color: sel ? _kPrimary : Colors.white,
                                  borderRadius:
                                      BorderRadius.circular(12),
                                  border: Border.all(
                                      color: sel
                                          ? _kPrimary
                                          : Colors.grey.shade300,
                                      width: sel ? 2 : 1),
                                  boxShadow: sel ? [BoxShadow(
                                      color: _kPrimary.withOpacity(0.2),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2))]
                                      : []),
                                child: Text(slot,
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: sel
                                            ? Colors.white
                                            : Colors.grey.shade700))));
                          }).toList()),
              const SizedBox(height: 16),
            ],

            ],

            // ── Note ───────────────────────────────────────────────────
            _sectionTitle((_gw ? _gk('note') : 'noteForCraftsman').tr(), Icons.note_outlined),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 8)]),
              child: TextField(
                controller: _noteController, maxLines: 2,
                decoration: InputDecoration(
                  hintText: (_gw ? _gk('note_hint') : 'noteHintCraftsman').tr(),
                  hintStyle: TextStyle(
                      color: Colors.grey.shade400, fontSize: 13),
                  prefixIcon: Icon(Icons.note_outlined,
                      color: _kPrimary.withOpacity(0.6), size: 18),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 14)))),
            const SizedBox(height: 20),

            // ── Order summary ──────────────────────────────────────────
            if (_selectedDay != null && _selectedSlot != null) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    _kPrimary.withOpacity(0.06),
                    _kAccent.withOpacity(0.04)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: _kPrimary.withOpacity(0.15))),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: _kPrimary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8)),
                      child: const Icon(Icons.receipt_long_outlined,
                          size: 14, color: _kPrimary)),
                    const SizedBox(width: 8),
                    Text('createWorkOrder_summary'.tr(),
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: Color(0xFF1E293B))),
                  ]),
                  const SizedBox(height: 12),
                  _summaryRow(Icons.calendar_today_outlined,
                      _isMultiDay
                          ? '${DateFormat('d. M. yyyy').format(_selectedDay!)} – ${DateFormat('d. M. yyyy').format(_rangeEndDay!)}'
                          : DateFormat('EEE d. MMMM yyyy')
                              .format(_selectedDay!)),
                  _summaryRow(Icons.access_time_outlined,
                      _selectedSlot!),
                  if (_isQuote)
                    _summaryRow(Icons.lock_outline_rounded,
                        (_gw ? _gk('fixed_summary') : 'order_fixed_summary').tr(namedArgs: {
                          'total': (Pricing.vatEnabled
                                  ? widget.quote!.customerGross
                                  : widget.quote!.customerNet)
                              .toStringAsFixed(2),
                        })),
                  if (!_isQuote)
                    _summaryRow(Icons.timer_outlined,
                        'summaryEstimated'.tr(namedArgs: {
                          'hours': _estimatedHours.toString(),
                        })),
                  if (!_isQuote && displayRate != null)
                    _summaryRow(Icons.euro_outlined,
                        'finalPriceNote'.tr(namedArgs: {
                          'total': (_estimatedHours * displayRate)
                              .toStringAsFixed(0),
                        })),
                ])),
              const SizedBox(height: 16),
            ],

            // ── Submit ─────────────────────────────────────────────────
            Builder(builder: (context) {
              final disabled = _submitting;
              return GestureDetector(
              onTap: disabled ? null : _submit,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 15),
                decoration: BoxDecoration(
                  gradient: disabled
                      ? LinearGradient(colors: [
                          Colors.grey.shade400,
                          Colors.grey.shade300])
                      : const LinearGradient(
                          colors: [_kDeep, _kPrimary],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: disabled ? [] : [BoxShadow(
                    color: _kPrimary.withOpacity(0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4))]),
                child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                  if (_submitting)
                    const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                  else
                    const Icon(Icons.send_rounded,
                        color: Colors.white, size: 18),
                  const SizedBox(width: 10),
                  Text(
                    _submitting
                        ? 'createWorkOrder_submitting'.tr()
                        : (_gw ? _gk('submit') : 'createWorkOrder_submit').tr(),
                    style: const TextStyle(color: Colors.white,
                        fontWeight: FontWeight.bold, fontSize: 15)),
                ])));
            }),
          ])),
      ),
    );
  }

  Widget _fixedPriceCard(Quote q) {
    final vatOn = Pricing.vatEnabled;
    final deposit = _gw ? 0.0 : _quoteDepositGross(q);
    final wv = widget.craftsman.commissionVatPercent; // v160: DPH platiteľa
    final total = wv > 0 ? Pricing.round2(q.customerNet * (1 + wv / 100)) : (vatOn ? q.customerGross : q.customerNet);
    Widget row(String l, String v, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(l, style: TextStyle(
                fontSize: 13, color: Colors.grey.shade700,
                fontWeight: bold ? FontWeight.bold : FontWeight.normal))),
            Text(v, style: TextStyle(fontSize: 13,
                fontWeight: bold ? FontWeight.bold : FontWeight.w600,
                color: const Color(0xFF1E293B))),
          ]));
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kPrimary.withOpacity(0.2))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        row((_rent ? 'quote_rent_short' : (_selectedProfession.toString().startsWith('prof_tovary_') ? 'quote_goods_short' : (isRideProfession(_selectedProfession.toString()) ? 'quote_ride_short' : 'quote_labor_short'))).tr(), '${q.customerLabor.toStringAsFixed(2)} ${widget.craftsman.currencySymbol}'),
        if (q.customerMaterial > 0)
          row((_rent ? 'quote_rent_extra_short' : (_selectedProfession.toString().startsWith('prof_tovary_') ? 'quote_postage_short' : (isRideProfession(_selectedProfession.toString()) ? 'quote_ride_extra_short' : 'quote_material_short'))).tr(), '${q.customerMaterial.toStringAsFixed(2)} ${widget.craftsman.currencySymbol}'),
        if (wv > 0)
          row('${'quote_vat'.tr()} ${wv.toStringAsFixed(0)} %', '${Pricing.round2(q.customerNet * wv / 100).toStringAsFixed(2)} ${widget.craftsman.currencySymbol}')
        else if (vatOn)
          row((widget.craftsman.market == 'US' || widget.craftsman.market == 'CA' ? 'quote_salestax' : 'quote_vat').tr(), '${q.customerVat.toStringAsFixed(2)} ${widget.craftsman.currencySymbol}'),
        const Divider(height: 16),
        row('quote_total'.tr(), '${total.toStringAsFixed(2)} ${widget.craftsman.currencySymbol}', bold: true),
        const SizedBox(height: 8),
        if (deposit > 0)
          Text(_cur('order_deposit_explain'.tr(namedArgs: {
                'deposit': deposit.toStringAsFixed(2),
                'balance': (total - deposit).toStringAsFixed(2),
              })),
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.4))
        else
          Text((_gw ? _gk('pay_explain') : 'order_no_deposit_explain').tr(),
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.4)),
        const SizedBox(height: 6),
        Text('order_price_final'.tr(),
            style: TextStyle(fontSize: 12, color: _kPrimary,
                fontWeight: FontWeight.w600)),
      ]),
    );
  }

  /// V preloženom texte vymení € za menu trhu remeselníka (CZ = Kč).
  String _cur(String s) =>
      widget.craftsman.market == 'SK' ? s : s.replaceAll('€', widget.craftsman.currencySymbol);

  Widget _sectionTitle(String text, IconData icon) => Row(children: [
    Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: _kPrimary.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8)),
      child: Icon(icon, size: 15, color: _kPrimary)),
    const SizedBox(width: 8),
    Text(text, style: const TextStyle(fontSize: 15,
        fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
  ]);

  Widget _summaryRow(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(children: [
      Icon(icon, size: 14, color: Colors.grey.shade400),
      const SizedBox(width: 8),
      Expanded(child: Text(_cur(text), style: TextStyle(
          fontSize: 13, color: Colors.grey.shade700))),
    ]));
}
