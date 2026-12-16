// lib/widgets/order_changes.dart  (zw)
// Zrusenie zakazky s dovodom + navrh/prijatie/odmietnutie presunu terminu.
// Pouziva sa na obrazovkach objednavok remeselnika aj zakaznika.
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:intl/intl.dart';
import '../models/work_order.dart';
import '../models/craftsman.dart';
import '../services/work_order_service.dart';
import '../screens/customer/create_work_order_screen.dart';

/// Vysledok vyberu dovodu zrusenia.
class CancelReason {
  final String? code;
  final String? note;
  const CancelReason(this.code, this.note);
}

class OrderChanges extends StatelessWidget {
  final WorkOrder order;
  final bool isCraftsman;

  /// Ma sa zobrazit tlacidlo zrusenia? (u zakaziek s pevnou cenou ho obrazovky
  /// maju vlastne, preto tam false.)
  final bool allowCancel;

  const OrderChanges({
    super.key,
    required this.order,
    required this.isCraftsman,
    this.allowCancel = true,
  });

  static const _kRed = Colors.red;

  // ── dovod zrusenia ─────────────────────────────────────────────────────────
  static Future<CancelReason?> pickReason(BuildContext context,
      {required bool isCraftsman}) {
    final codes = isCraftsman
        ? const ['sick', 'vehicle', 'overrun', 'other']
        : const ['plans', 'found', 'not_needed', 'other'];
    String? sel;
    final note = TextEditingController();
    return showModalBottomSheet<CancelReason>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
              20, 16, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ocx_cancel_title'.tr(),
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(
                      (isCraftsman
                              ? 'ocx_cancel_craftsman_hint'
                              : 'ocx_cancel_customer_hint')
                          .tr(),
                      style:
                          TextStyle(fontSize: 13, color: Colors.grey.shade700)),
                  const SizedBox(height: 12),
                  Text('ocx_reason_label'.tr(),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  for (final c in codes)
                    InkWell(
                      onTap: () => setS(() => sel = c),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(children: [
                          Icon(
                              sel == c
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              size: 22,
                              color: sel == c
                                  ? _kRed
                                  : Colors.grey.shade500),
                          const SizedBox(width: 10),
                          Expanded(child: Text('ocx_r_$c'.tr())),
                        ]),
                      ),
                    ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: note,
                    maxLength: 300,
                    maxLines: 2,
                    decoration: InputDecoration(
                        hintText: 'ocx_note_hint'.tr(),
                        border: const OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                        child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text('ocx_back'.tr()))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                                backgroundColor: _kRed,
                                foregroundColor: Colors.white),
                            onPressed: sel == null
                                ? null
                                : () => Navigator.pop(
                                    ctx,
                                    CancelReason(
                                        sel,
                                        note.text.trim().isEmpty
                                            ? null
                                            : note.text.trim())),
                            child: Text('ocx_cancel_confirm'.tr()))),
                  ]),
                ]),
          ),
        );
      }),
    );
  }

  static String errText(Object e) {
    final s = e.toString();
    if (s.contains('SLOT_TAKEN')) return 'ocx_err_slot'.tr();
    if (s.contains('RESCHEDULE_PENDING')) return 'ocx_err_pending'.tr();
    if (s.contains('LIMIT')) return 'ocx_err_limit'.tr();
    if (s.contains('IN_PAST')) return 'ocx_err_past'.tr();
    if (s.contains('SAME_TIME')) return 'ocx_err_same'.tr();
    if (s.contains('NO_PROPOSAL')) return 'ocx_err_noprop'.tr();
    if (s.contains('NOT_ALLOWED') ||
        s.contains('MULTI_DAY') ||
        s.contains('NOT_CONFIRMED')) return 'ocx_err_na'.tr();
    return 'ocx_err_gen'.tr();
  }

  static void _snack(BuildContext c, String t, {bool err = false}) {
    if (!c.mounted) return;
    ScaffoldMessenger.of(c).showSnackBar(
        SnackBar(content: Text(t), backgroundColor: err ? Colors.red : null));
  }

  Future<void> _cancel(BuildContext context) async {
    final r = await pickReason(context, isCraftsman: isCraftsman);
    if (r == null) return;
    try {
      await WorkOrderService.cancel(order.id, reason: r.note, reasonCode: r.code);
      _snack(context, 'ocx_cancelled_ok'.tr());
    } catch (e) {
      _snack(context, '${'error'.tr()}: $e', err: true);
    }
  }

  // ── navrh noveho terminu ───────────────────────────────────────────────────
  Future<void> _propose(BuildContext context, bool exact) async {
    Map<String, dynamic> slots = {};
    if (!exact) {
      try {
        final d = await FirebaseFirestore.instance
            .collection('craftsmen')
            .doc(order.craftsmanId)
            .collection('availability')
            .doc('slots')
            .get();
        slots = d.data() ?? {};
      } catch (_) {}
    }
    List<String> timesFor(DateTime day) {
      final k = WorkOrderService.dateKeyFor(day);
      final raw = slots[k];
      if (raw is! List) return [];
      final now = DateTime.now();
      final out = <String>[];
      for (final t in raw) {
        final p = t.toString().split(':');
        if (p.length != 2) continue;
        final dt = DateTime(day.year, day.month, day.day,
            int.tryParse(p[0]) ?? 0, int.tryParse(p[1]) ?? 0);
        if (dt.isAfter(now)) out.add(t.toString());
      }
      out.sort();
      return out;
    }

    bool hasDay(DateTime day) => timesFor(day).isNotEmpty;

    if (!exact) {
      final any = List.generate(120, (i) => DateTime.now().add(Duration(days: i)))
          .any(hasDay);
      if (!any) {
        _snack(context, 'ocx_no_slots_any'.tr(), err: true);
        return;
      }
    }

    DateTime? day;
    String? time; // HH:mm
    final note = TextEditingController();
    final fmt = DateFormat('d.M.yyyy');
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final times = (!exact && day != null) ? timesFor(day!) : <String>[];
        return Padding(
          padding: EdgeInsets.fromLTRB(
              20, 16, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ocx_resched_title'.tr(),
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: Text(day == null
                        ? 'ocx_pick_day'.tr()
                        : fmt.format(day!)),
                    onPressed: () async {
                      final now = DateTime.now();
                      final today = DateTime(now.year, now.month, now.day);
                      final d = await showDatePicker(
                        context: ctx,
                        initialDate: day ?? today,
                        firstDate: today,
                        lastDate: today.add(const Duration(days: 365)),
                        selectableDayPredicate:
                            exact ? null : (d) => hasDay(d),
                      );
                      if (d != null) setS(() { day = d; time = null; });
                    },
                  ),
                  const SizedBox(height: 10),
                  if (exact && day != null)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.schedule),
                      label: Text(time ?? 'ocx_pick_exact_time'.tr()),
                      onPressed: () async {
                        final t = await showTimePicker(
                            context: ctx,
                            initialTime: const TimeOfDay(hour: 9, minute: 0));
                        if (t != null) {
                          setS(() => time =
                              '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
                        }
                      },
                    ),
                  if (!exact && day != null) ...[
                    if (times.isEmpty)
                      Text('ocx_no_slots'.tr(),
                          style: TextStyle(color: Colors.grey.shade700))
                    else
                      Wrap(spacing: 8, runSpacing: 4, children: [
                        for (final t in times)
                          ChoiceChip(
                              label: Text(t),
                              selected: time == t,
                              onSelected: (_) => setS(() => time = t)),
                      ]),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: note,
                    maxLength: 300,
                    maxLines: 2,
                    decoration: InputDecoration(
                        hintText: 'ocx_note_hint'.tr(),
                        border: const OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: (day == null || time == null)
                          ? null
                          : () async {
                              final p = time!.split(':');
                              final dt = DateTime(day!.year, day!.month,
                                  day!.day, int.parse(p[0]), int.parse(p[1]));
                              Navigator.pop(ctx);
                              try {
                                await WorkOrderService.proposeReschedule(
                                    order.id, dt,
                                    note: note.text.trim());
                                _snack(context, 'ocx_sent'.tr());
                              } catch (e) {
                                _snack(context, errText(e), err: true);
                              }
                            },
                      child: Text('ocx_send'.tr()),
                    ),
                  ),
                ]),
          ),
        );
      }),
    );
  }

  Future<void> _respond(BuildContext context, bool accept) async {
    try {
      await WorkOrderService.respondReschedule(order.id, accept: accept);
      _snack(context, (accept ? 'ocx_done' : 'ocx_declined_done').tr());
    } catch (e) {
      _snack(context, errText(e), err: true);
    }
  }

  Future<void> _withdraw(BuildContext context) async {
    try {
      await WorkOrderService.withdrawReschedule(order.id);
    } catch (e) {
      _snack(context, errText(e), err: true);
    }
  }

  Future<void> _orderAgain(BuildContext context) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('craftsmen')
          .doc(order.craftsmanId)
          .get();
      if (!doc.exists || !context.mounted) return;
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => CreateWorkOrderScreen(
                  craftsman: Craftsman.fromFirestore(doc))));
    } catch (_) {}
  }

  Widget _box(Color color, IconData icon, String title, String? text,
      List<Widget> actions) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.35))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
              child: Text(title,
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: color.withOpacity(1)))),
        ]),
        if (text != null && text.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(text, style: const TextStyle(fontSize: 13)),
        ],
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(children: [
            for (int i = 0; i < actions.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: actions[i]),
            ]
          ]),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('work_orders')
          .doc(order.id)
          .snapshots(),
      builder: (context, snap) {
        final d = snap.data?.data();
        if (d == null) return const SizedBox.shrink();
        final status = (d['status'] ?? '').toString();
        final fmt = DateFormat('d.M. HH:mm');

        // ── zrusena: kto a preco ─────────────────────────────────────────
        if (status == 'cancelled') {
          final by = (d['cancelledByRole'] ?? '').toString();
          if (by != 'craftsman' && by != 'customer') {
            return const SizedBox.shrink();
          }
          final code = (d['cancelReasonCode'] ?? '').toString();
          final txt = (d['cancelReason'] ?? '').toString();
          final parts = <String>[];
          if (code.isNotEmpty) parts.add('ocx_r_$code'.tr());
          if (txt.isNotEmpty) parts.add(txt);
          final showAgain = !isCraftsman && by == 'craftsman';
          return _box(
            Colors.red,
            Icons.event_busy_outlined,
            (by == 'craftsman'
                    ? 'ocx_cancelled_by_craftsman'
                    : 'ocx_cancelled_by_customer')
                .tr(),
            parts.isEmpty
                ? null
                : 'ocx_cancelled_reason'.tr(namedArgs: {'reason': parts.join(' – ')}),
            showAgain
                ? [
                    OutlinedButton(
                        onPressed: () => _orderAgain(context),
                        child: Text('ocx_order_again'.tr()))
                  ]
                : [],
          );
        }

        final isConfirmed = status == 'confirmed';
        final isPending = status == 'pending';
        if (!isConfirmed && !(isPending && !isCraftsman && allowCancel)) {
          return const SizedBox.shrink();
        }

        final widgets = <Widget>[];

        // ── cakajuci navrh presunu ───────────────────────────────────────
        final rs = d['reschedule'];
        bool hasPending = false;
        if (isConfirmed && rs is Map && rs['status'] == 'pending') {
          hasPending = true;
          final when = rs['scheduledAt'] is Timestamp
              ? fmt.format((rs['scheduledAt'] as Timestamp).toDate())
              : '';
          final note = (rs['note'] ?? '').toString();
          final mine = rs['proposedBy'] == uid;
          if (mine) {
            widgets.add(_box(
                Colors.orange,
                Icons.hourglass_top_rounded,
                'ocx_outgoing'.tr(),
                [
                  'ocx_outgoing_sub'.tr(namedArgs: {'when': when}),
                  if (note.isNotEmpty) note
                ].join('\n'),
                [
                  OutlinedButton(
                      onPressed: () => _withdraw(context),
                      child: Text('ocx_withdraw'.tr()))
                ]));
          } else {
            widgets.add(_box(
                Colors.blue,
                Icons.event_repeat_outlined,
                'ocx_incoming'.tr(),
                [
                  'ocx_incoming_sub'.tr(namedArgs: {'when': when}),
                  if (note.isNotEmpty) note
                ].join('\n'),
                [
                  ElevatedButton(
                      onPressed: () => _respond(context, true),
                      child: Text('ocx_accept'.tr())),
                  OutlinedButton(
                      onPressed: () => _respond(context, false),
                      child: Text('ocx_decline'.tr())),
                ]));
          }
        }

        // ── tlacidla ─────────────────────────────────────────────────────
        final exact = d['exactTime'] == true;
        final count = (d['rescheduleCount'] is num)
            ? (d['rescheduleCount'] as num).toInt()
            : 0;
        final canResched = isConfirmed &&
            !hasPending &&
            !order.isGoods &&
            !order.isRental &&
            !order.isMultiDay &&
            count < 3 &&
            !(order.isFixed && order.depositDue);
        if (canResched || allowCancel) {
          widgets.add(const SizedBox(height: 8));
          if (canResched) {
            widgets.add(SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                    icon: const Icon(Icons.event_repeat_outlined, size: 18),
                    label: Text('ocx_resched_btn'.tr()),
                    onPressed: () => _propose(context, exact))));
          }
          if (allowCancel) {
            if (canResched) widgets.add(const SizedBox(height: 8));
            widgets.add(SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: _kRed),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: Text('ocx_cancel_btn'.tr()),
                    onPressed: () => _cancel(context))));
          }
        }
        if (widgets.isEmpty) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widgets);
      },
    );
  }
}
