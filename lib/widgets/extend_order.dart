// lib/widgets/extend_order.dart
// zz52: predlzenie hodinovej zakazky na viac dni (zakaznik aj remeselnik).
// Server (callable extendWorkOrderDays, zz51) rozhodne a skontroluje vsetko;
// tlacidlo sa tu len skryje pri stavoch, kde to zjavne nejde.

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:intl/intl.dart';
import '../models/work_order.dart';

class ExtendOrderButton extends StatefulWidget {
  final WorkOrder order;
  final bool isCraftsman;
  const ExtendOrderButton({super.key, required this.order, required this.isCraftsman});

  static const _okStatuses = <WorkOrderStatus>{
    WorkOrderStatus.confirmed,
    WorkOrderStatus.inProgress,
    WorkOrderStatus.hoursLogged,
    WorkOrderStatus.reworkRequested,
    WorkOrderStatus.craftsmanInsisting,
    WorkOrderStatus.hoursApproved,
    WorkOrderStatus.daysApproved,
  };

  static const _knownErrors = <String>{
    'EXTEND_NOT_ALLOWED', 'FEE_ORDER', 'RESCHEDULE_PENDING', 'PAYMENT_STARTED',
    'NOT_AFTER_CURRENT', 'TOO_LONG', 'NO_FREE_DAYS',
  };

  static bool eligible(WorkOrder o) =>
      _okStatuses.contains(o.status) &&
      !o.isFixed && !o.isGoods &&
      o.weeklyInvoiceId == null &&
      !o.isPaid;

  @override
  State<ExtendOrderButton> createState() => _ExtendOrderButtonState();
}

class _ExtendOrderButtonState extends State<ExtendOrderButton> {
  bool _busy = false;

  DateTime get _lastDay {
    final o = widget.order;
    final b = o.scheduledEndAt ?? o.scheduledAt;
    return DateTime(b.year, b.month, b.day);
  }

  Future<void> _start() async {
    final o = widget.order;
    final first = _lastDay.add(const Duration(days: 1));
    final s = o.scheduledAt;
    final last = DateTime(s.year, s.month, s.day).add(const Duration(days: 29));
    if (first.isAfter(last)) {
      _snack('ext_err_TOO_LONG'.tr());
      return;
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: first,
      firstDate: first,
      lastDate: last,
      helpText: 'ext_title'.tr(),
    );
    if (picked == null || !mounted) return;
    final ds = DateFormat('d.M.yyyy').format(picked);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('ext_title'.tr()),
        content: Text('ext_confirm_desc'.tr(namedArgs: {'date': ds})),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('ext_cancel'.tr())),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('ext_confirm'.tr())),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      // poludnie lokalneho casu -> rovnaky kalendarny den aj na serveri (UTC)
      final noon = DateTime(picked.year, picked.month, picked.day, 12);
      final res = await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('extendWorkOrderDays')
          .call({'orderId': o.id, 'newEndAt': noon.toUtc().toIso8601String()});
      final data = (res.data is Map) ? res.data as Map : const {};
      final added = (data['addedDays'] ?? 0).toString();
      _snack('ext_ok'.tr(namedArgs: {'days': added}));
    } on FirebaseFunctionsException catch (e) {
      final code = e.message ?? '';
      _snack(ExtendOrderButton._knownErrors.contains(code)
          ? 'ext_err_$code'.tr()
          : 'ext_err_generic'.tr());
    } catch (_) {
      _snack('ext_err_generic'.tr());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    if (!ExtendOrderButton.eligible(widget.order)) return const SizedBox.shrink();
    const c = Color(0xFF2563EB);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _busy ? null : _start,
          icon: _busy
              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.date_range_rounded, size: 16, color: c),
          label: Text('ext_btn'.tr(),
              style: const TextStyle(color: c, fontWeight: FontWeight.bold, fontSize: 12)),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: c, width: 1.5),
            padding: const EdgeInsets.symmetric(vertical: 11),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ),
    );
  }
}
