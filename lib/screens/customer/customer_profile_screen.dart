// lib/screens/customer/customer_profile_screen.dart
// zt: osobnejsi profil zakaznika (pozdrav, statistiky, moji remeselnici,
// oblubeni, vyber sluzieb cez ProfessionPicker, jedno ulozenie).

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';

import '../auth/billing_profile_screen.dart';
import '../login_screen.dart';
import 'about_app_screen.dart';
import 'request_history_screen.dart';
import 'craftsman_detail_screen.dart';
import 'create_work_order_screen.dart';
import '../auth/craftsman_register_form.dart'; // kAllProfessionKeys, kProfessionIcons
import '../../models/craftsman.dart';
import '../../models/wishlist_item.dart';
import '../../providers/wishlist_provider.dart';
import '../../services/app_review_service.dart';
import '../../widgets/app_review_tile.dart';
import '../../widgets/profession_picker.dart';

const _kPrimary = Color(0xFF2563EB);
const _kDeep    = Color(0xFF1E40AF);
const _kAccent  = Color(0xFF60A5FA);
const _kBg      = Color(0xFFF0F4FF);
const _kText    = Color(0xFF1E293B);

const _kPlayUrl  = 'https://play.google.com/store/apps/details?id=com.susedko.app';
const _kAppleUrl = 'https://apps.apple.com/sk/app/susedko/id6766783974';
const _kWebUrl   = 'https://www.susedko.com';

class _PastCraftsman {
  final String id;
  final String name;
  final String? photo;
  final String profession;
  int jobs;
  _PastCraftsman({
    required this.id,
    required this.name,
    this.photo,
    this.profession = '',
    this.jobs = 1,
  });
}

class CustomerProfileScreen extends StatefulWidget {
  const CustomerProfileScreen({super.key});

  @override
  State<CustomerProfileScreen> createState() => _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends State<CustomerProfileScreen> {
  final _nameController = TextEditingController();

  String _savedName = '';
  String? _profileImageUrl;
  File? _newImage;
  List<String> _preferredProfessions = [];

  bool _loading = true;
  bool _saving  = false;

  int _requestsCount = 0;
  int _doneCount     = 0;
  int _reviewsCount  = 0;
  List<_PastCraftsman> _past = [];

  bool get _dirty =>
      _newImage != null || _nameController.text.trim() != _savedName;

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadStats();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppReviewService.maybeAsk(context);
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  // ── Nacitanie ──────────────────────────────────────────────────

  Future<void> _loadProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users').doc(user.uid).get();
      final data = doc.data() ?? <String, dynamic>{};
      final name = (data['name'] ?? user.displayName ?? '').toString();
      _nameController.text = name;
      _savedName = name.trim();
      _profileImageUrl = (data['profileImage'] ?? user.photoURL) as String?;
      _preferredProfessions =
          List<String>.from(data['preferredProfessions'] ?? []);
    } catch (_) {
      // profil sa jednoducho zobrazi prazdny
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<QuerySnapshot<Map<String, dynamic>>?> _safe(
      Query<Map<String, dynamic>> q) async {
    try {
      return await q.get();
    } catch (_) {
      return null;
    }
  }

  DateTime _ts(dynamic v) =>
      v is Timestamp ? v.toDate() : DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> _loadStats() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final db = FirebaseFirestore.instance;
    final res = await Future.wait<QuerySnapshot<Map<String, dynamic>>?>([
      _safe(db.collection('service_requests')
          .where('customerId', isEqualTo: user.uid)),
      _safe(db.collection('work_orders')
          .where('customerId', isEqualTo: user.uid)),
      _safe(db.collection('reviews')
          .where('customerId', isEqualTo: user.uid)),
    ]);

    final docs = [...(res[1]?.docs ?? <QueryDocumentSnapshot<Map<String, dynamic>>>[])];
    docs.sort((a, b) =>
        _ts(b.data()['createdAt']).compareTo(_ts(a.data()['createdAt'])));

    int done = 0;
    final seen = <String, _PastCraftsman>{};
    for (final d in docs) {
      final m = d.data();
      final st = (m['status'] ?? '').toString();
      if (st == 'completed' || st == 'paid') done++;
      if (st == 'pending' || st == 'cancelled') continue;
      final cid = (m['craftsmanId'] ?? '').toString();
      if (cid.isEmpty) continue;
      final existing = seen[cid];
      if (existing != null) {
        existing.jobs++;
        continue;
      }
      final snap = m['craftsmanSnapshot'] is Map
          ? Map<String, dynamic>.from(m['craftsmanSnapshot'] as Map)
          : <String, dynamic>{};
      seen[cid] = _PastCraftsman(
        id: cid,
        name: (snap['name'] ?? '').toString(),
        photo: snap['profileImage']?.toString(),
        profession: (snap['profession'] ?? m['profession'] ?? '').toString(),
      );
    }

    if (!mounted) return;
    setState(() {
      _requestsCount = res[0]?.docs.length ?? 0;
      _doneCount     = done;
      _reviewsCount  = res[2]?.docs.length ?? 0;
      _past          = seen.values.take(12).toList();
    });
  }

  // ── Ukladanie ──────────────────────────────────────────────────

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    setState(() => _newImage = File(picked.path));
  }

  Future<void> _saveProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _saving) return;
    setState(() => _saving = true);
    try {
      String? imageUrl = _profileImageUrl;
      if (_newImage != null) {
        final ref = FirebaseStorage.instance
            .ref().child('users/${user.uid}/profile.jpg');
        await ref.putFile(_newImage!);
        imageUrl = await ref.getDownloadURL();
      }
      final name = _nameController.text.trim();
      await FirebaseFirestore.instance
          .collection('users').doc(user.uid).set({
        'name': name,
        'profileImage': imageUrl,
        'preferredProfessions': _preferredProfessions,
        'email': user.email,
      }, SetOptions(merge: true));
      if (!mounted) return;
      setState(() {
        _savedName = name;
        _profileImageUrl = imageUrl;
        _newImage = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('profileSaved'.tr()),
          backgroundColor: Colors.green));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('cpf_save_error'.tr()),
            backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveServices() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users').doc(user.uid).set({
        'preferredProfessions': _preferredProfessions,
      }, SetOptions(merge: true));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('cpf_save_error'.tr()),
            backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _logout() async {
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false);
  }

  // ── Navigacia na remeselnika ───────────────────────────────────

  Future<void> _openCraftsman(String id,
      {bool order = false, String? profession}) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('craftsmen').doc(id).get();
      if (!doc.exists) throw Exception('missing');
      final c = Craftsman.fromFirestore(doc);
      if (!mounted) return;
      if (order && c.isActive) {
        Navigator.push(context, MaterialPageRoute(
            builder: (_) => CreateWorkOrderScreen(
                craftsman: c,
                initialProfession:
                    (profession != null && profession.isNotEmpty)
                        ? profession : null)));
      } else {
        Navigator.push(context, MaterialPageRoute(
            builder: (_) => CraftsmanDetailScreen(craftsman: c)));
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('cpf_open_error'.tr())));
    }
  }

  // ── Zdielanie ──────────────────────────────────────────────────

  Future<void> _invite() async {
    final text = 'cpf_invite_text'.tr(namedArgs: {
      'play': _kPlayUrl, 'apple': _kAppleUrl});
    await Share.share(text, subject: 'cpf_invite_subject'.tr());
  }

  Future<void> _recommend(String id, String name, String profession) async {
    String link = _kWebUrl;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('craftsmen').doc(id).get();
      final slug = (doc.data()?['publicProfileSlug'] ?? '').toString();
      if (slug.isNotEmpty) link = '$_kWebUrl/r/$slug';
    } catch (_) {
      // zostane odkaz na hlavnu stranku
    }
    final who = profession.isEmpty
        ? name : '$name (${_profLabel(profession)})';
    await Share.share(
        'cpf_recommend_text'.tr(namedArgs: {'who': who, 'link': link}),
        subject: name);
  }

  // ── Vyber sluzieb ──────────────────────────────────────────────

  void _openServicesSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.9,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (ctx, scroll) => StatefulBuilder(
          builder: (ctx, setSheet) => Container(
            decoration: const BoxDecoration(
              color: _kBg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
            child: Column(children: [
              const SizedBox(height: 10),
              Container(width: 40, height: 4,
                  decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2))),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
                child: Row(children: [
                  Expanded(child: Text('cpf_services_title'.tr(),
                      style: const TextStyle(fontSize: 17,
                          fontWeight: FontWeight.bold, color: _kText))),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text('cpf_done'.tr(),
                        style: const TextStyle(color: _kPrimary,
                            fontWeight: FontWeight.bold))),
                ])),
              if (_preferredProfessions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _kPrimary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20)),
                      child: Text(
                        'selectedCount'.tr(namedArgs: {
                          'count': _preferredProfessions.length.toString(),
                        }),
                        style: const TextStyle(fontSize: 12,
                            color: _kPrimary,
                            fontWeight: FontWeight.w600))))),
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  children: [
                    ProfessionPicker(
                      keys: kAllProfessionKeys,
                      selected: _preferredProfessions.toList(),
                      showPrimary: false,
                      onToggle: (p) {
                        setState(() {
                          _preferredProfessions.contains(p)
                              ? _preferredProfessions.remove(p)
                              : _preferredProfessions.add(p);
                        });
                        setSheet(() {});
                      }),
                  ])),
            ])))),
    ).whenComplete(_saveServices);
  }

  // ── Pomocne ────────────────────────────────────────────────────

  String _firstName() {
    final n = _nameController.text.trim();
    if (n.isEmpty) return '';
    return n.split(RegExp(r'\s+')).first;
  }

  String _profLabel(String key) =>
      key.startsWith('prof_') ? key.tr() : key;

  Widget _avatar({String? url, File? file, required String name,
      required double size, Color? bg}) {
    final letter = name.trim().isEmpty
        ? '?' : name.trim().substring(0, 1).toUpperCase();
    final fallback = Container(
      color: bg ?? _kPrimary.withOpacity(0.15),
      alignment: Alignment.center,
      child: Text(letter, style: TextStyle(
          fontSize: size * 0.42, fontWeight: FontWeight.bold,
          color: bg == null ? _kPrimary : Colors.white)));
    Widget img;
    if (file != null) {
      img = Image.file(file, fit: BoxFit.cover);
    } else if (url != null && url.isNotEmpty) {
      img = Image.network(url, fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback);
    } else {
      img = fallback;
    }
    return SizedBox(width: size, height: size, child: ClipOval(child: img));
  }

  // ── Build ──────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
          backgroundColor: _kBg,
          body: Center(child: CircularProgressIndicator(color: _kPrimary)));
    }

    final wishlist = context.watch<WishlistProvider>().items;

    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        title: Text('myProfile'.tr(), style: const TextStyle(
            color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: _kPrimary, elevation: 0,
        automaticallyImplyLeading: false,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [_kDeep, _kPrimary, Color(0xFF3B82F6)],
              begin: Alignment.topLeft, end: Alignment.bottomRight))),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.white),
            tooltip: 'logout'.tr(),
            onPressed: _logout),
        ]),
      body: Stack(children: [
        SingleChildScrollView(
          padding: EdgeInsets.only(bottom: _dirty ? 110 : 40),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: Column(children: [
                _hero(),
                const SizedBox(height: 16),
                _statsCard(),

                if (_past.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  _sectionTitle('cpf_my_craftsmen'.tr(),
                      sub: 'cpf_my_craftsmen_sub'.tr()),
                  const SizedBox(height: 10),
                  _pastStrip(),
                ],

                if (wishlist.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  _sectionTitle('cpf_favorites'.tr()),
                  const SizedBox(height: 10),
                  _favoritesStrip(wishlist),
                ],

                const SizedBox(height: 22),
                _servicesCard(),
                const SizedBox(height: 16),
                _nameCard(),

                const SizedBox(height: 22),
                _inviteCard(),

                const SizedBox(height: 22),
                _sectionTitle('cpf_group_activity'.tr()),
                const SizedBox(height: 10),
                _tile(Icons.history_rounded, 'requestHistoryTitle'.tr(),
                    () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => const RequestHistoryScreen()))),
                const SizedBox(height: 10),
                const BillingProfileTile(role: 'customer'),

                const SizedBox(height: 22),
                _sectionTitle('cpf_group_app'.tr()),
                const SizedBox(height: 10),
                const AppReviewTile(),
                const SizedBox(height: 10),
                _tile(Icons.info_outline, 'terms'.tr(),
                    () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => const AboutAppScreen()))),
              ])),
          ])),

        if (_dirty)
          Positioned(
            left: 16, right: 16, bottom: 16,
            child: SafeArea(
              top: false,
              child: _saving
                  ? Container(
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14)),
                      child: const Center(
                          child: SizedBox(width: 22, height: 22,
                              child: CircularProgressIndicator(
                                  color: _kPrimary, strokeWidth: 2.5))))
                  : GestureDetector(
                      onTap: _saveProfile,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                              colors: [_kDeep, _kPrimary],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [BoxShadow(
                              color: _kPrimary.withOpacity(0.35),
                              blurRadius: 14, offset: const Offset(0, 5))]),
                        child: Center(
                          child: Text('cpf_save_changes'.tr(),
                              style: const TextStyle(color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15))))))),
      ]),
    );
  }

  // ── Casti obrazovky ────────────────────────────────────────────

  Widget _hero() {
    final first = _firstName();
    final year = FirebaseAuth.instance.currentUser?.metadata.creationTime?.year;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(
            color: _kPrimary.withOpacity(0.08),
            blurRadius: 20, offset: const Offset(0, 6))]),
      child: Column(children: [
        Container(
          height: 80,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
                colors: [_kDeep, _kPrimary, _kAccent],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)))),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Transform.translate(
              offset: const Offset(0, -36),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                GestureDetector(
                  onTap: _pickImage,
                  child: Stack(children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: [BoxShadow(
                            color: _kPrimary.withOpacity(0.2),
                            blurRadius: 10)]),
                      child: _avatar(
                          url: _profileImageUrl, file: _newImage,
                          name: _nameController.text, size: 80,
                          bg: _kAccent)),
                    Positioned(bottom: 2, right: 2,
                      child: Container(
                        width: 24, height: 24,
                        decoration: BoxDecoration(
                          color: _kPrimary, shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2)),
                        child: const Icon(Icons.camera_alt,
                            size: 12, color: Colors.white))),
                  ])),
                const SizedBox(width: 12),
                Expanded(child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('cpf_my_susedko'.tr(),
                        style: TextStyle(fontSize: 12, letterSpacing: 0.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade500)),
                    const SizedBox(height: 2),
                    Text(
                      first.isEmpty
                          ? 'cpf_hello_anon'.tr()
                          : 'cpf_hello'.tr(namedArgs: {'name': first}),
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 22,
                          fontWeight: FontWeight.bold, color: _kText)),
                  ]))),
              ])),
            if (year != null)
              Transform.translate(
                offset: const Offset(0, -24),
                child: Text(
                    'cpf_since'.tr(namedArgs: {'year': year.toString()}),
                    style: TextStyle(
                        fontSize: 13, color: Colors.grey.shade600))),
          ])),
      ]));
  }

  Widget _statsCard() => Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(
              color: _kPrimary.withOpacity(0.07),
              blurRadius: 16, offset: const Offset(0, 4))]),
        child: Row(children: [
          Expanded(child: _statBox('$_requestsCount',
              'cpf_stat_requests'.tr(), _kPrimary)),
          Container(width: 1, height: 40, color: Colors.grey.shade200),
          Expanded(child: _statBox('$_doneCount',
              'cpf_stat_orders'.tr(), const Color(0xFF16A34A))),
          Container(width: 1, height: 40, color: Colors.grey.shade200),
          Expanded(child: _statBox('$_reviewsCount',
              'reviewsCount'.tr(), Colors.amber.shade700)),
        ]));

  Widget _statBox(String value, String label, Color color) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        Text(value, style: TextStyle(
            fontSize: 24, fontWeight: FontWeight.bold, color: color)),
        const SizedBox(height: 2),
        Text(label, textAlign: TextAlign.center,
            maxLines: 2, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
      ]);

  Widget _sectionTitle(String title, {String? sub}) => Align(
        alignment: Alignment.centerLeft,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 16,
              fontWeight: FontWeight.bold, color: _kText)),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub, style: TextStyle(
                fontSize: 12.5, color: Colors.grey.shade600)),
          ],
        ]));

  Widget _pastStrip() => SizedBox(
        height: 176,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: _past.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) {
            final p = _past[i];
            return GestureDetector(
              onTap: () => _openCraftsman(p.id),
              child: Container(
                width: 168,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [BoxShadow(
                      color: _kPrimary.withOpacity(0.07),
                      blurRadius: 12, offset: const Offset(0, 3))]),
                child: Column(children: [
                  _avatar(url: p.photo, name: p.name, size: 52),
                  const SizedBox(height: 8),
                  Text(p.name.isEmpty ? '-' : p.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold,
                          fontSize: 13.5, color: _kText)),
                  const SizedBox(height: 2),
                  Text(p.profession.isEmpty ? '' : _profLabel(p.profession),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5,
                          color: Colors.grey.shade600)),
                  const Spacer(),
                  Row(children: [
                    Expanded(child: GestureDetector(
                      onTap: () => _openCraftsman(p.id,
                          order: true, profession: p.profession),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _kPrimary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10)),
                        child: Text('cpf_order_again'.tr(),
                            textAlign: TextAlign.center,
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: _kPrimary))))),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'cpf_recommend'.tr(),
                      child: GestureDetector(
                        onTap: () => _recommend(p.id, p.name, p.profession),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: _kPrimary.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10)),
                          child: const Icon(Icons.share_outlined,
                              size: 16, color: _kPrimary)))),
                  ]),
                ])));
          }));

  Widget _favoritesStrip(List<WishlistItem> items) => SizedBox(
        height: 64,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final w = items[i];
            final String name = w.craftsmanName;
            final String prof = w.profession ?? '';
            return GestureDetector(
              onTap: () => _openCraftsman(w.craftsmanId),
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 16, 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: Colors.grey.shade200)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _avatar(url: w.craftsmanPhoto,
                      name: name, size: 40),
                  const SizedBox(width: 10),
                  Column(mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 140),
                      child: Text(name, maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold,
                              fontSize: 13, color: _kText))),
                    if (prof.isNotEmpty)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 140),
                        child: Text(_profLabel(prof), maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11,
                                color: Colors.grey.shade600))),
                  ]),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => _recommend(w.craftsmanId, name, prof),
                    child: Icon(Icons.share_outlined,
                        size: 18, color: Colors.grey.shade500)),
                ])));
          }));

  Widget _servicesCard() {
    final sel = _preferredProfessions;
    const maxShown = 8;
    return _sectionCard(
      title: 'cpf_my_services'.tr(),
      icon: Icons.handyman_outlined,
      trailing: TextButton(
        onPressed: _openServicesSheet,
        style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: const Size(0, 30),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        child: Text(sel.isEmpty
            ? 'cpf_choose_services'.tr() : 'cpf_edit'.tr(),
            style: const TextStyle(color: _kPrimary,
                fontWeight: FontWeight.bold, fontSize: 13))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('cpf_my_services_desc'.tr(),
            style: TextStyle(fontSize: 12,
                color: Colors.grey.shade500, height: 1.4)),
        const SizedBox(height: 12),
        if (sel.isEmpty)
          GestureDetector(
            onTap: _openServicesSheet,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _kPrimary.withOpacity(0.05),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _kPrimary.withOpacity(0.2))),
              child: Text('cpf_no_services'.tr(),
                  style: TextStyle(fontSize: 13,
                      color: Colors.grey.shade600))))
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            ...sel.take(maxShown).map((key) => Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: _kPrimary,
                    borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(kProfessionIcons[key] ?? Icons.handyman_outlined,
                        size: 13, color: Colors.white),
                    const SizedBox(width: 5),
                    Text(key.tr(), style: const TextStyle(fontSize: 12,
                        color: Colors.white, fontWeight: FontWeight.bold)),
                  ]))),
            if (sel.length > maxShown)
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: _kPrimary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20)),
                child: Text(
                    'cpf_more'.tr(namedArgs: {
                      'count': (sel.length - maxShown).toString()}),
                    style: const TextStyle(fontSize: 12,
                        color: _kPrimary, fontWeight: FontWeight.bold))),
          ]),
      ]));
  }

  Widget _inviteCard() => GestureDetector(
        onTap: _invite,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [_kDeep, _kPrimary],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(
                color: _kPrimary.withOpacity(0.25),
                blurRadius: 14, offset: const Offset(0, 5))]),
          child: Row(children: [
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('cpf_invite_title'.tr(), style: const TextStyle(
                  color: Colors.white, fontSize: 16,
                  fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('cpf_invite_sub'.tr(), style: TextStyle(
                  color: Colors.white.withOpacity(0.85),
                  fontSize: 12.5, height: 1.35)),
            ])),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.share_outlined, size: 16, color: _kPrimary),
                const SizedBox(width: 6),
                Text('cpf_invite_btn'.tr(), style: const TextStyle(
                    color: _kPrimary, fontWeight: FontWeight.bold,
                    fontSize: 13)),
              ])),
          ])));

  Widget _nameCard() => _sectionCard(
        title: 'cpf_about_me'.tr(),
        icon: Icons.person_outline_rounded,
        child: TextField(
          controller: _nameController,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'name'.tr(),
            hintText: 'namePlaceholder'.tr(),
            hintStyle: TextStyle(color: Colors.grey.shade400),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _kPrimary, width: 2)),
            prefixIcon: Icon(Icons.edit_outlined,
                color: Colors.grey.shade400, size: 18))));

  Widget _tile(IconData icon, String title, VoidCallback onTap) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200)),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _kPrimary.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 18, color: _kPrimary)),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: const TextStyle(
                fontWeight: FontWeight.w500, color: _kText))),
            Icon(Icons.chevron_right, color: Colors.grey.shade400, size: 18),
          ])));

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
  }) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(
              color: _kPrimary.withOpacity(0.05),
              blurRadius: 12, offset: const Offset(0, 3))]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: _kPrimary.withOpacity(0.08),
                borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, size: 15, color: _kPrimary)),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14, color: _kText))),
            if (trailing != null) trailing,
          ]),
          const SizedBox(height: 12),
          child,
        ]));
}
