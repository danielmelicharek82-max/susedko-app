// lib/screens/customer/broadcast_request_screen.dart

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import '../../services/inspection_service.dart';
import 'package:homie/widgets/move_scope_picker.dart'; // v195t
import 'package:homie/widgets/transport_details.dart'; // v195u
import 'package:homie/widgets/work_details.dart'; // v195v
import 'package:homie/widgets/service_details.dart'; // v195w
import 'package:homie/widgets/extra_details.dart'; // v195x
import '../../utils/markets.dart'; // v42-country
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import '../../models/service_request.dart';
import '../../services/service_request_service.dart';
import '../auth/craftsman_register_form.dart'; // kProfessionIcons
import 'service_request_screen.dart'; // kProfessionCategories
import '../../utils/provider_policy.dart';
import '../../utils/request_modes.dart'; // v195d
import '../../widgets/profession_picker.dart';

const _kPrimary = Color(0xFF2563EB);
const _kDeep    = Color(0xFF1E40AF);
const _kAccent  = Color(0xFF60A5FA);
const _kBg      = Color(0xFFF0F4FF);

const _kGeoApiKey = 'AIzaSyBXuhp1jKR6dbxhAvOo7_WkX3wSZTAyyNE';

// Max počet profesií na jeden broadcast dopyt.
const int kMaxBroadcastProfessions = 3;

// Kategórie práce pre profesiu; profesie bez vlastného zoznamu majú len "Iné".
List<String> _catsFor(String p) => kProfessionCategories[p] ?? const ['Iné'];

class BroadcastRequestScreen extends StatefulWidget {
  final ServiceRequest? existingRequest;
  final List<String>? initialProfessions;
  final String? initialDescription;
  final String? initialAddress;
  final String? parentOrderId;
  // v174: cielený dopyt jednému predajcovi
  final String? targetCraftsmanId;
  final String? targetCraftsmanName;
  final String? targetMarket;
  const BroadcastRequestScreen({super.key, this.existingRequest, this.initialProfessions, this.initialDescription, this.initialAddress, this.parentOrderId, this.targetCraftsmanId, this.targetCraftsmanName, this.targetMarket});
  bool get isEditing => existingRequest != null;

  @override
  State<BroadcastRequestScreen> createState() =>
      _BroadcastRequestScreenState();
}

class _BroadcastRequestScreenState
    extends State<BroadcastRequestScreen> {
  final _formKey           = GlobalKey<FormState>();
  final _descController    = TextEditingController();
  final _budgetController  = TextEditingController();
  final _addressController = TextEditingController();

  // Vybrané profesie (1–3). Kategória sa viaže na PRVÚ (primárnu) profesiu
  // v zozname, aby UI zostalo jednoduché.
  late List<String> _selectedProfessions;
  late String _selectedCategory;
  String _selectedTimeframe = '1_3_months';
  bool _quoteRequired = false;
  // Smie na dopyt odpovedať aj súkromná osoba (len malé práce)? Ponúka sa pri
  // zapnutom config/pricing.privateProvidersEnabled.
  bool _allowPrivate = false;
  bool _privEnabled = false;
  PrivateConfig _privCfg = const PrivateConfig(); // v195zd
  // Tovar: 'pickup' (osobný odber) | 'shipping' (pošta/kuriér) | 'both'.
  String _fulfillment = 'both';
  DateTime? _quoteDeadline;
  // Podklad pre ponuku: 'documents' (priložené podklady) alebo 'inspection'.
  String _quoteBasis = 'documents';
  String? _estimatedScope;
  bool _professionChosen = true; // v184: false = zákazník ešte nič nevybral
  final List<PlatformFile>        _newDocs      = [];
  final List<Map<String, String>> _existingDocs = [];
  double _inspectionFee = InspectionService.defaultFee;
  // v42-country: krajina, kam sa dopyt posiela
  String _market = 'SK';
  String _homeMarket = 'SK'; // v195zg-a: krajina uctu/zariadenia, v zozname prva
  static const _kCountryOrder = ['SK', 'CZ', 'DE', 'AT', 'PL', 'HU', 'ES', 'US', 'CA', 'GB', 'FR', 'CH']; // v195zf
  static const _kCountryLabel = {
    'SK': '\u{1F1F8}\u{1F1F0} Slovensko',
    'CZ': '\u{1F1E8}\u{1F1FF} \u010cesko',
    'DE': '\u{1F1E9}\u{1F1EA} Deutschland',
    'AT': '\u{1F1E6}\u{1F1F9} \u00d6sterreich',
    'PL': '\u{1F1F5}\u{1F1F1} Polska',
    'HU': '\u{1F1ED}\u{1F1FA} Magyarorsz\u00e1g',
    'ES': '\u{1F1EA}\u{1F1F8} Espa\u00f1a',
    'US': '\u{1F1FA}\u{1F1F8} USA',
    'CA': '\u{1F1E8}\u{1F1E6} Canada',
    'GB': '\u{1F1EC}\u{1F1E7} United Kingdom', // v195zf
    'FR': '\u{1F1EB}\u{1F1F7} France',
    'CH': '\u{1F1E8}\u{1F1ED} Schweiz / Suisse',
  };
  static const _kCountryGeo = {
    'SK': 'Slovakia', 'CZ': 'Czechia', 'DE': 'Germany', 'AT': 'Austria',
    'PL': 'Poland', 'HU': 'Hungary', 'ES': 'Spain', 'US': 'United States',
    'CA': 'Canada', 'GB': 'United Kingdom', // v195ze
    'FR': 'France', 'CH': 'Switzerland', // v195zf
  };

  String _deviceMarket() {
    try {
      final loc = WidgetsBinding.instance.platformDispatcher.locale;
      final cc = (loc.countryCode ?? '').toUpperCase();
      if (Markets.all.containsKey(cc)) return cc;
      const byLang = {'sk': 'SK', 'cs': 'CZ', 'de': 'DE', 'pl': 'PL',
                      'hu': 'HU', 'es': 'ES', 'en': 'US'};
      return byLang[loc.languageCode.toLowerCase()] ?? 'SK';
    } catch (_) {
      return 'SK';
    }
  }

  // v195zg-c: vyber krajiny - domovska krajina prva, zoznam az po "Zmenit"
  List<String> get _countryChoices {
    final all = [_homeMarket, ..._kCountryOrder.where((c) => c != _homeMarket)];
    return [for (final c in all) if (Markets.all.containsKey(c) || c == _market) c];
  }
  bool get _countryLocked => widget.existingRequest != null || widget.targetCraftsmanId != null;
  String _changeLabel() {
    const m = {
      'sk': 'Zmeni\u0165', 'cs': 'Zm\u011bnit', 'de': '\u00c4ndern', 'en': 'Change',
      'pl': 'Zmie\u0144', 'hu': 'M\u00f3dos\u00edt\u00e1s', 'es': 'Cambiar', 'fr': 'Modifier',
    };
    return m[context.locale.languageCode] ?? 'Change';
  }
  Future<void> _pickCountry() async {
    final v = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(child: ListView(
        shrinkWrap: true,
        children: [
          for (final c in _countryChoices)
            ListTile(
              title: Text(_kCountryLabel[c]!),
              trailing: c == _market ? const Icon(Icons.check, color: _kPrimary) : null,
              onTap: () => Navigator.pop(ctx, c)),
        ])));
    if (v == null || v == _market || !mounted) return;
    setState(() => _market = v);
    _loadFee();
  }

  Future<void> _loadFee() async {
    final m = Markets.of(_market);
    double fee = m.defaultFee;
    try {
      final d = await FirebaseFirestore.instance
          .collection('config').doc('pricing').get();
      final v = d.data()?[m.feeKey];
      if (v is num && v > 0) fee = v.toDouble();
    } catch (_) {}
    if (mounted && Markets.of(_market).code == m.code) {
      setState(() => _inspectionFee = fee);
    }
  }

  Future<void> _loadPrivateFlag() async {
    try {
      final d = await FirebaseFirestore.instance
          .collection('config').doc('pricing').get();
      final on = d.data()?['privateProvidersEnabled'] == true;
      bool cur = false;
      final r = widget.existingRequest;
      if (r != null) {
        final rd = await FirebaseFirestore.instance
            .collection('service_requests').doc(r.id).get();
        cur = rd.data()?['allowPrivate'] == true;
        final f = rd.data()?['fulfillment'];
        if (f is String && const ['pickup', 'shipping', 'both'].contains(f)) _fulfillment = f;
      }
      final pc = await PrivateConfig.load(); // v195zd
      if (mounted) setState(() { _privEnabled = on; _allowPrivate = cur; _privCfg = pc; });
    } catch (_) {}
  }

  /// Hodnota, ktorá sa uloží: len ak je funkcia zapnutá a všetky vybrané
  /// profesie sú povolené pre súkromné osoby.
  bool get _allowPrivateEffective =>
      _privEnabled && _allowPrivate && _privCfg.allowsMarket(_market) && _privCfg.professionsOk(_market, _selectedProfessions); // v195zd

  Future<void> _loadCustomerMarket() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      final d = await FirebaseFirestore.instance
          .collection('customers').doc(uid).get();
      final c = (d.data()?['market'] ?? '').toString().toUpperCase();
      await Markets.loadConfig(); // v195ze
      if (mounted && Markets.all.containsKey(c) && widget.existingRequest == null && widget.targetCraftsmanId == null) {
        setState(() { _market = c; _homeMarket = c; }); // v195zg-e
        _loadFee();
      }
    } catch (_) {}
  }
  static const int _kMaxDocs = 5;
  static const int _kMaxDocBytes = 10 * 1024 * 1024;

  final List<File>   _newPhotos    = [];
  final List<String> _existingUrls = [];
  bool _submitting      = false;
  bool _uploadingImages = false;

  String get _primaryProfession => _selectedProfessions.first;
  bool get _isGoods => _professionChosen && _selectedProfessions.any(isGoodsProfession); // v184
  // v195d: povolené spôsoby zadania podľa profesie (lib/utils/request_modes.dart)
  Set<String> get _modes => requestModes(_selectedProfessions);
  bool get _canDocs => _modes.contains('d');
  bool get _canInsp => _modes.contains('i');
  bool get _canHourly => _modes.contains('h');
  bool get _canQuote => _modes.any((x) => x != 'h');
  bool get _showPayChoice => !_isGoods && _professionChosen && _canHourly && _canQuote;
  bool get _showBasis => !_isGoods && _canDocs && _canInsp;
  void _applyModes() {
    if (_isGoods || !_professionChosen) return;
    if (!_canHourly) { _quoteRequired = true; _estimatedScope = null; }
    else if (!_canQuote) { _quoteRequired = false; }
    if (_quoteRequired) {
      if (_canDocs && !_canInsp) _quoteBasis = 'documents';
      else if (_canInsp && !_canDocs) _quoteBasis = 'inspection';
      else if (!_canDocs && !_canInsp) _quoteBasis = 'documents';
    }
  }
  // v195: prenájom (dopyt na cenovú ponuku + obdobie prenájmu od – do)
  bool get _isRental => _selectedProfessions.any((p) => p.startsWith('prof_prenajom_'));
  // v195e: presný termín (dátum + čas) pri doprave
  static const Set<String> _kExactProfs = {
    'prof_kurier', 'prof_dovoz_materialu', 'prof_odtahova_sluzba', 'prof_stahovacie_sluzby',
    'prof_vypratavanie', 'prof_transfer_letisko', 'prof_preprava_osob',
  };
  static const Set<String> _kExactRequired = {'prof_transfer_letisko', 'prof_preprava_osob'};
  DateTime? _exactAt;
  // v195t: sťahovanie a dovoz – rozsah práce a poschodie
  String? _moveSvc;
  String? _moveFloor;
  // v195u: doprava – kam, osoby, zásielka, vozidlo
  final TripData _trip = TripData();
  bool get _needsTrip => _professionChosen && tripNeeded(_selectedProfessions);
  // v195zc: pri doprave je „Odkiaľ“ povinné (pri úprave starého dopytu bez údajov o doprave nie)
  bool get _fromRequired => _needsTrip && !(widget.isEditing && _trip.to.isEmpty);
  // v195v: materiál a plocha
  final WorkData _work = WorkData();
  bool get _needsWork => _professionChosen && workNeeded(_selectedProfessions);
  // v195w: zdravie/krása – miesto; zvieratá – druh a počet
  final SvcData _svc = SvcData();
  bool get _needsSvc => _professionChosen && svcNeeded(_selectedProfessions);
  // v195x: IT/web, catering/podujatia, záhradník
  final ExtData _ext = ExtData();
  bool get _needsExt => _professionChosen && extNeeded(_selectedProfessions);
  Map<String, dynamic>? get _allExtra {
    final m = <String, dynamic>{...?_moveExtra, ...?(_needsTrip ? tripExtra(_selectedProfessions, _trip) : null), ...?(_needsWork ? workExtra(_selectedProfessions, _work) : null), ...?(_needsSvc ? svcExtra(_selectedProfessions, _svc) : null), ...?(_needsExt ? extExtra(_selectedProfessions, _ext) : null)};
    return m.isEmpty ? null : m;
  }
  bool get _needsMove => _professionChosen && _selectedProfessions.any(kMoveProfs.contains);
  bool get _moveCarryOk => _selectedProfessions.contains(kMoveCarryProf);
  String? get _moveSvcEff => (_moveSvc == 'carry' && !_moveCarryOk) ? null : _moveSvc;
  Map<String, dynamic>? get _moveExtra => (_needsMove && _moveSvcEff != null)
      ? {'moveService': _moveSvcEff, if (moveNeedsFloor(_moveSvcEff) && _moveFloor != null) 'moveFloor': _moveFloor}
      : null;
  bool get _needsExact => _professionChosen && _selectedProfessions.any(_kExactProfs.contains);
  bool get _exactRequired => _professionChosen && _selectedProfessions.any(_kExactRequired.contains);
  String _fmtDT(DateTime d) =>
      '${d.day}.${d.month}.${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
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
  static const String _kExactMark = '📅 ';
  String _descFinal() { // v195t/v195u: + riadky „Údaje k doprave“ a „Rozsah práce“
    var b = extStrip(svcStrip(workStrip(moveStrip(tripStrip(_descFinalBase()))))); // v195x
    final ml = _needsMove ? moveLine(_moveSvcEff, _moveFloor) : null;
    if (ml != null) b = '$ml\n$b';
    if (_needsTrip) _trip.from = _addressController.text.trim(); // v195zc
    final tl = _needsTrip ? tripLine(_selectedProfessions, _trip) : null;
    if (tl != null) b = '$tl\n$b';
    final wl = _needsWork ? workLine(_selectedProfessions, _work) : null; // v195v
    if (wl != null) b = '$wl\n$b';
    final sl = _needsSvc ? svcLine(_selectedProfessions, _svc) : null; // v195w
    if (sl != null) b = '$sl\n$b';
    final el = _needsExt ? extLine(_selectedProfessions, _ext) : null; // v195x
    if (el != null) b = '$el\n$b';
    return b;
  }
  String _descFinalBase() {
    var t = _descWithRent();
    if (!_needsExact) return t;
    final lines = t.split('\n')..removeWhere((l) => l.startsWith(_kExactMark));
    t = lines.join('\n');
    if (_exactAt == null) return t;
    return '$_kExactMark${'exact_term_line'.tr(namedArgs: {'when': _fmtDT(_exactAt!)})}\n$t';
  }
  DateTimeRange? _rentRange;
  static const String _kRentMark = '🔑 ';
  String _descWithRent() {
    var t = _descController.text.trim();
    if (!_isRental) return t;
    // zmaž starý riadok s obdobím (pri úprave dopytu), potom pridaj aktuálny
    final lines = t.split('\n');
    if (lines.isNotEmpty && lines.first.startsWith(_kRentMark)) lines.removeAt(0);
    t = lines.join('\n').trim();
    if (_rentRange == null) return t;
    final line = 'rent_period_line'.tr(namedArgs: {'from': _fmtD(_rentRange!.start), 'to': _fmtD(_rentRange!.end)});
    return '$_kRentMark$line\n$t';
  }
  String _fmtD(DateTime d) => '${d.day}.${d.month}.${d.year}';
  Future<void> _pickRentRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 730)),
      initialDateRange: _rentRange);
    if (r != null) setState(() => _rentRange = r);
  }

  @override
  void initState() {
    super.initState();
    _market = _deviceMarket();
    _homeMarket = _market; // v195zg-b
    Markets.loadConfig().then((_) { if (mounted) setState(() {}); }); // v195zf
    if (widget.targetMarket != null && Markets.all.containsKey(widget.targetMarket!.toUpperCase())) {
      _market = widget.targetMarket!.toUpperCase(); // v174
    }
    final r = widget.existingRequest;
    if (r != null && r.market != null && Markets.all.containsKey(r.market!.toUpperCase())) {
      _market = r.market!.toUpperCase();
    }
    _loadFee();
    _loadCustomerMarket();
    // v173b: dopyt na tovar = vždy cenová ponuka
    if (widget.existingRequest == null &&
        (widget.initialProfessions ?? const <String>[]).contains(kGoodsProfession)) {
      _quoteRequired = true; _quoteBasis = 'documents';
    }
    _loadPrivateFlag();
    if (r != null) {
      final existing = r.professions.isNotEmpty
          ? r.professions
          : [r.profession];
      _selectedProfessions = existing
          .where((p) => kProfessionCategories.containsKey(p) || kAllProfessionKeys.contains(p))
          .take(kMaxBroadcastProfessions)
          .toList();
      if (_selectedProfessions.isEmpty) {
        _selectedProfessions = [kProfessionCategories.keys.first];
      }
      _selectedCategory =
          _catsFor(_primaryProfession)
                  .contains(r.category)
              ? r.category
              : _catsFor(_primaryProfession).first;
      _selectedTimeframe      = r.timeframe;
      _quoteRequired          = r.quoteRequired;
      _quoteDeadline          = r.quoteDeadline;
      _quoteBasis             = r.quoteBasis;
      _estimatedScope         = r.estimatedScope;
      _existingDocs.addAll(r.documentUrls);
      _descController.text    = extStrip(svcStrip(workStrip(moveStrip(tripStrip(r.description))))); // v195x
      _trip.loadFrom(r.rawData);
      _work.loadFrom(r.rawData);
      _svc.loadFrom(r.rawData);
      _ext.loadFrom(r.rawData);
      _moveSvc                = r.rawData['moveService']?.toString();
      _moveFloor              = r.rawData['moveFloor']?.toString();
      _budgetController.text  = r.budget?.toStringAsFixed(0) ?? '';
      _addressController.text = r.address ?? '';
      _existingUrls.addAll(r.photoUrls);
    } else {
      _professionChosen = (widget.initialProfessions ?? const <String>[]).isNotEmpty; // v184
      _selectedProfessions = [kProfessionCategories.keys.first];
      _selectedCategory =
          _catsFor(_primaryProfession).first;
    }
  }

  Future<void> _pickDocs() async {
    final left = _kMaxDocs - _newDocs.length - _existingDocs.length;
    if (left <= 0) {
      _snack('inspection_docs_max'.tr(namedArgs: {'max': '$_kMaxDocs'}));
      return;
    }
    // file_picker v11 vracia FilePickerResult?, v12 už List<PlatformFile> –
    // kód znesie obe verzie (rôzne stroje môžu mať rôzne verzie).
    final dynamic raw = await FilePicker.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'xls', 'xlsx', 'csv', 'doc', 'docx', 'jpg', 'jpeg', 'png'],
    );
    if (raw == null) return;
    final List<PlatformFile> picked = raw is List
        ? List<PlatformFile>.from(raw)
        : List<PlatformFile>.from((raw as dynamic).files as List);
    if (picked.isEmpty) return;
    var tooBig = false;
    setState(() {
      for (final f in picked.take(left)) {
        if (f.path == null) continue;
        if (File(f.path!).lengthSync() > _kMaxDocBytes) { tooBig = true; continue; }
        _newDocs.add(f);
      }
    });
    if (tooBig) _snack('inspection_docs_toobig'.tr());
  }

  void _snack(String msg, {Color color = Colors.orange}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: color));
  }

  Future<List<Map<String, String>>> _uploadNewDocs() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return [];
    final out = <Map<String, String>>[];
    for (final f in _newDocs) {
      final safe = f.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final ref = FirebaseStorage.instance.ref().child(
          'service_requests/${user.uid}/${DateTime.now().millisecondsSinceEpoch}_$safe');
      await ref.putFile(File(f.path!));
      out.add({'url': await ref.getDownloadURL(), 'name': f.name});
    }
    return out;
  }

  @override
  void dispose() {
    _descController.dispose();
    _budgetController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _pickQuoteDeadline() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = (_quoteDeadline != null && !_quoteDeadline!.isBefore(today))
        ? _quoteDeadline!
        : today.add(const Duration(days: 7));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: today.add(const Duration(days: 90)),
    );
    if (picked != null) setState(() => _quoteDeadline = picked);
  }

  void _toggleProfession(String p) {
    setState(() {
      if (!_professionChosen) { // v184: prvý výber nahradí nevybraný stav
        _professionChosen = true;
        _selectedProfessions..clear()..add(p);
        _selectedCategory = _catsFor(p).first;
        if (isGoodsProfession(p)) { _quoteRequired = true; _quoteBasis = 'documents'; }
        return;
      }
      if (_selectedProfessions.contains(p)) {
        // Nedovoľ odznačiť poslednú zostávajúcu profesiu.
        if (_selectedProfessions.length == 1) return;
        final wasPrimary = _primaryProfession == p;
        _selectedProfessions.remove(p);
        if (wasPrimary) {
          // Primárna profesia sa zmenila → kategória musí byť platná pre novú.
          _selectedCategory = _catsFor(_primaryProfession).first;
        }
      } else {
        // Tovar je samostatná profesia: nemieša sa so službami (cenová ponuka, bez hodín).
        if (isGoodsProfession(p) || _selectedProfessions.any(isGoodsProfession)) {
          _selectedProfessions.clear();
          _selectedProfessions.add(p);
          WidgetsBinding.instance.addPostFrameCallback((_) => _snack('pp_goods_replaced'.tr(), color: Colors.blueGrey));
          _selectedCategory = _catsFor(p).first;
          if (isGoodsProfession(p)) { _quoteRequired = true; _quoteBasis = 'documents'; }
          return;
        }
        if (_selectedProfessions.length >= kMaxBroadcastProfessions) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('broadcastRequest_profession_max'.tr(
                  namedArgs: {'max': '$kMaxBroadcastProfessions'})),
              backgroundColor: Colors.orange));
          return;
        }
        _selectedProfessions.add(p);
      }
    });
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
        source: ImageSource.gallery, imageQuality: 75);
    if (picked == null) return;
    setState(() => _newPhotos.add(File(picked.path)));
  }

  Future<List<String>> _uploadNewPhotos() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return [];
    final urls = <String>[];
    for (final file in _newPhotos) {
      final ref = FirebaseStorage.instance.ref().child(
          'service_requests/${user.uid}/${DateTime.now().millisecondsSinceEpoch}.jpg');
      await ref.putFile(file);
      urls.add(await ref.getDownloadURL());
    }
    return urls;
  }

  Future<GeoPoint?> _geocodeAddress(String address) async {
    if (address.trim().isEmpty) return null;
    try {
      final addr = address.trim();
      // Pridaj Slovakia ak tam ešte nie je — Google Maps lepšie nájde slovenské mestá
      final country = _kCountryGeo[_market] ?? 'Slovakia';
      final lower = addr.toLowerCase();
      final query = (lower.contains(country.toLowerCase()) ||
                     (_market == 'SK' && lower.contains('slovensko')))
          ? addr
          : '$addr, $country';
      final encoded = Uri.encodeComponent(query);
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/geocode/json'
        '?address=$encoded&key=$_kGeoApiKey');
      final response =
          await http.get(url).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (json['status'] != 'OK') return null;
      final results = json['results'] as List;
      if (results.isEmpty) return null;
      final loc = results[0]['geometry']['location'];
      return GeoPoint((loc['lat'] as num).toDouble(),
          (loc['lng'] as num).toDouble());
    } catch (e) {
      debugPrint('Geocoding error: $e');
      return null;
    }
  }

  Future<void> _submit() async {
    if (_needsTrip) _trip.from = _addressController.text.trim(); // v195zc
    if (!_formKey.currentState!.validate()) return;
    // v184: nič nevybraté -> nepustiť; tovar -> vždy cenová ponuka
    if (!_professionChosen) { _snack('bc_choose_profession'.tr()); return; }
    if (_isGoods) { _quoteRequired = true; _quoteBasis = 'documents'; _estimatedScope = null; }
    _applyModes(); // v195d
    if (_isRental && _rentRange == null && !widget.isEditing) { _snack('rent_period_required'.tr()); return; } // v195
    if (_exactRequired && _exactAt == null && !widget.isEditing) { _snack('exact_term_required'.tr()); return; } // v195e
    if (_needsMove && !(widget.isEditing && _moveSvc == null)) { // v195t
      if (_moveSvcEff == null) { _snack('move_required'.tr()); return; }
      if (moveNeedsFloor(_moveSvcEff) && _moveFloor == null) { _snack('move_floor_required'.tr()); return; }
    }
    if (_needsTrip && !(widget.isEditing && _trip.to.isEmpty)) { // v195u
      final e = tripError(_selectedProfessions, _trip);
      if (e != null) { _snack(e.tr()); return; }
    }
    if (_needsWork && !(widget.isEditing && _work.isEmpty)) { // v195v
      final we = workError(_selectedProfessions, _work);
      if (we != null) { _snack(we.tr()); return; }
    }
    if (_needsSvc && !(widget.isEditing && _svc.isEmpty)) { // v195w
      final se = svcError(_selectedProfessions, _svc);
      if (se != null) { _snack(se.tr()); return; }
    }
    if (_needsExt && !(widget.isEditing && _ext.isEmpty)) { // v195x
      final xe = extError(_selectedProfessions, _ext);
      if (xe != null) { _snack(xe.tr()); return; }
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // Cenová ponuka: buď podklady (aspoň 1 súbor/fotka), alebo obhliadka.
    if (_quoteRequired && !_isGoods && _canDocs && _quoteBasis == 'documents' &&
        _totalPhotos + _newDocs.length + _existingDocs.length == 0) {
      _snack('inspection_docs_required'.tr());
      return;
    }

    setState(() => _submitting = true);
    try {
      setState(() => _uploadingImages = true);
      final newUrls = await _uploadNewPhotos();
      final newDocUrls = await _uploadNewDocs();
      setState(() => _uploadingImages = false);

      final allPhotoUrls = [..._existingUrls, ...newUrls];
      final allDocs = _quoteRequired && _quoteBasis == 'documents'
          ? [..._existingDocs, ...newDocUrls] : <Map<String, String>>[];
      final addressText  = _addressController.text.trim();

      GeoPoint? geoPoint;
      if (addressText.isNotEmpty) {
        final oldAddress = widget.existingRequest?.address;
        final oldGeo     = widget.existingRequest?.location;
        if (widget.isEditing &&
            oldAddress == addressText &&
            oldGeo != null) {
          geoPoint = oldGeo;
        } else {
          geoPoint = await _geocodeAddress(addressText);
          if (geoPoint == null) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                    content:
                        Text('broadcastRequest_address_error'.tr()),
                    backgroundColor: Colors.red));
            setState(() => _submitting = false);
            return;
          }
        }
      }

      if (widget.isEditing) {
        await ServiceRequestService.updateBroadcastRequest(
          requestId:   widget.existingRequest!.id,
          professions: _selectedProfessions,
          category:    _selectedCategory,
          description: _descFinal(),
          address:     addressText.isEmpty ? null : addressText,
          location:    geoPoint,
          budget:      double.tryParse(_budgetController.text.trim()),
          photoUrls:   allPhotoUrls,
          timeframe:   _selectedTimeframe,
          quoteRequired: _quoteRequired,
          quoteDeadline: _quoteRequired ? _quoteDeadline : null,
          quoteBasis: _quoteBasis,
          documentUrls: allDocs,
          estimatedScope: _estimatedScope,
          allowPrivate: _allowPrivateEffective,
          fulfillment: _isGoods ? _fulfillment : null,
          extra: _allExtra, // v195u
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('broadcastRequest_updated'.tr()),
              backgroundColor: Colors.green));
          Navigator.pop(context, true);
        }
      } else {
        final request = ServiceRequest(
          id:            '',
          customerId:    user.uid,
          customerName:  user.displayName ?? user.email ?? '',
          customerEmail: user.email ?? '',
          profession:    _primaryProfession,
          professions:   _selectedProfessions,
          category:      _selectedCategory,
          description:   _descFinal(),
          address:       addressText.isEmpty ? null : addressText,
          location:      geoPoint,
          budget:        double.tryParse(_budgetController.text.trim()),
          photoUrls:     allPhotoUrls,
          timeframe:     _selectedTimeframe,
          quoteRequired: _quoteRequired,
          quoteDeadline: _quoteRequired ? _quoteDeadline : null,
          quoteBasis:    _quoteBasis,
          documentUrls:  allDocs,
          estimatedScope: _quoteRequired ? null : _estimatedScope,
          market:        _market,
          status:        ServiceRequestStatus.open,
          type:          ServiceRequestType.broadcast,
          createdAt:     DateTime.now(),
        );
        await ServiceRequestService.submitBroadcastRequest(request,
            allowPrivate: _allowPrivateEffective,
            fulfillment: _isGoods ? _fulfillment : null,
            parentOrderId: widget.parentOrderId,
            targetCraftsmanId: widget.targetCraftsmanId,
            targetCraftsmanName: widget.targetCraftsmanName,
            extra: _allExtra); // v195u
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text((widget.targetCraftsmanId != null ? 'bc_target_success' : 'broadcastRequest_success').tr(namedArgs: {'name': widget.targetCraftsmanName ?? ''})), // v174c-s
              backgroundColor: Colors.green));
          Navigator.pop(context, true);
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${'error'.tr()}: $e'),
          backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _choiceCard({
    required bool selected,
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? _kBg : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: selected ? _kPrimary : Colors.grey.shade300,
                width: selected ? 2 : 1)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 22, color: selected ? _kPrimary : Colors.grey),
            const SizedBox(width: 10),
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(
                  fontSize: 14.5, fontWeight: FontWeight.bold)),
              const SizedBox(height: 3),
              Text(subtitle, style: TextStyle(
                  fontSize: 12.5, color: Colors.grey.shade600, height: 1.4)),
            ])),
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off,
                size: 20, color: selected ? _kPrimary : Colors.grey),
          ])));

  Widget _basisOption({
    required String value,
    required String title,
    required String subtitle,
  }) {
    final sel = _quoteBasis == value;
    return GestureDetector(
      onTap: () => setState(() => _quoteBasis = value),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: sel ? _kBg : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: sel ? _kPrimary : Colors.grey.shade300,
              width: sel ? 2 : 1)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(sel ? Icons.radio_button_checked : Icons.radio_button_off,
              size: 20, color: sel ? _kPrimary : Colors.grey),
          const SizedBox(width: 8),
          Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(
                fontSize: 13.5, fontWeight: FontWeight.bold)),
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(
                fontSize: 12, color: Colors.grey.shade600, height: 1.35)),
          ])),
        ])));
  }

  // v187: odber / doručenie – každá voľba na vlastnom riadku (nezalamuje sa)
  Widget _fulOption(String k) {
    final sel = _fulfillment == k;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: () => setState(() => _fulfillment = k),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: sel ? _kBg : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: sel ? _kPrimary : Colors.grey.shade300,
                width: sel ? 2 : 1)),
          child: Row(children: [
            Icon(sel ? Icons.radio_button_checked : Icons.radio_button_off,
                size: 20, color: sel ? _kPrimary : Colors.grey),
            const SizedBox(width: 10),
            Expanded(child: Text((_isRental ? 'rent_ful_$k' : 'ful_$k').tr(),
                style: TextStyle(fontSize: 14,
                    fontWeight: sel ? FontWeight.bold : FontWeight.w500))),
          ]))));
  }

  Widget _docTile(String name, VoidCallback onRemove) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
            color: _kBg, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          const Icon(Icons.description_outlined, size: 18, color: _kPrimary),
          const SizedBox(width: 8),
          Expanded(child: Text(name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13))),
          IconButton(
              icon: const Icon(Icons.close, size: 18),
              onPressed: onRemove),
        ]));

  int get _totalPhotos => _existingUrls.length + _newPhotos.length;

  @override
  Widget build(BuildContext context) {
    // v184: tovar = vždy cenová ponuka (bez hodín a odhadu rozsahu)
    if (_isGoods) { _quoteRequired = true; _quoteBasis = 'documents'; _estimatedScope = null; }
    _applyModes(); // v195d
    final categories = _catsFor(_primaryProfession);
    final isEditing  = widget.isEditing;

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
                        Text(
                          isEditing
                              ? 'broadcastRequest_edit_title'.tr()
                              : 'broadcastRequest_title'.tr(),
                          style: const TextStyle(
                            color: Colors.white, fontSize: 22,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5)),
                        const SizedBox(height: 2),
                        Text((widget.targetCraftsmanId != null ? 'bc_target_banner' : 'broadcastRequest_info').tr(namedArgs: {'name': widget.targetCraftsmanName ?? ''}), // v174c
                          style: const TextStyle(
                            color: Colors.white70, fontSize: 12),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      ])),
                ])),
            ),
          ),
        ],
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 60),
          child: Form(
            key: _formKey,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [

              // ── Info banner (new only) ─────────────────────────────
              if (!isEditing && widget.targetCraftsmanId == null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _kPrimary.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: _kPrimary.withOpacity(0.2))),
                  child: Row(children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: _kPrimary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(9)),
                      child: const Icon(Icons.campaign_outlined,
                          color: _kPrimary, size: 16)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(
                      'broadcastRequest_info'.tr(),
                      style: TextStyle(fontSize: 13,
                          color: _kPrimary.withOpacity(0.85),
                          height: 1.4))),
                  ])),
                const SizedBox(height: 20),
              ],

              if (widget.targetCraftsmanId != null) ...[ // v174
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: _kPrimary.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _kPrimary.withOpacity(0.25))),
                  child: Row(children: [
                    const Icon(Icons.person_pin_outlined, size: 18, color: _kPrimary),
                    const SizedBox(width: 10),
                    Expanded(child: Text(
                      'bc_target_banner'.tr(namedArgs: {'name': widget.targetCraftsmanName ?? ''}),
                      style: const TextStyle(fontSize: 13, height: 1.4, color: Color(0xFF1E293B)))),
                  ])),
              ],

              // ── Profession (multi-select, max 3) ───────────────────
              Row(children: [
                Expanded(
                  child: _sectionTitle(
                      'broadcastRequest_profession'.tr(),
                      Icons.handyman_outlined)),
                Text(
                  '${_professionChosen ? _selectedProfessions.length : 0}/$kMaxBroadcastProfessions', // v184
                  style: TextStyle(fontSize: 12,
                      color: Colors.grey.shade500,
                      fontWeight: FontWeight.w600)),
              ]),
              const SizedBox(height: 6),
              Text('broadcastRequest_profession_info'.tr(
                  namedArgs: {'max': '$kMaxBroadcastProfessions'}),
                  style: TextStyle(
                      fontSize: 12, color: Colors.grey.shade500)),
              const SizedBox(height: 10),
              ProfessionPicker(
                keys: {...kAllProfessionKeys, ...kProfessionCategories.keys}.toList(),
                selected: _professionChosen ? _selectedProfessions : const <String>[], // v184
                goodsHint: true,
                onToggle: _toggleProfession),
              if (!_professionChosen)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('bc_choose_profession'.tr(),
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.orange.shade800))),
              if (_privEnabled && // v195zd
                  _privCfg.allowsMarket(_market) &&
                  _privCfg.professionsOk(_market, _selectedProfessions)) ...[
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeColor: _kPrimary,
                  value: _allowPrivate,
                  onChanged: (v) => setState(() => _allowPrivate = v),
                  title: Text('allow_private_title'.tr(),
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                  subtitle: Text('allow_private_desc'.tr(),
                      style: TextStyle(
                          fontSize: 12, color: Colors.grey.shade600)),
                ),
              ],
              const SizedBox(height: 20),

              // ── Category (viazaná na primárnu profesiu) ────────────
              if (_professionChosen) ...[ // v184-cat
              _sectionTitle('broadcastRequest_category'.tr(),
                  Icons.category_outlined),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8, runSpacing: 8,
                children: categories.map((cat) {
                  final sel = _selectedCategory == cat;
                  return GestureDetector(
                    onTap: () =>
                        setState(() => _selectedCategory = cat),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: sel ? _kPrimary : Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: sel
                                ? _kPrimary : Colors.grey.shade300,
                            width: sel ? 2 : 1),
                        boxShadow: sel ? [BoxShadow(
                            color: _kPrimary.withOpacity(0.2),
                            blurRadius: 6,
                            offset: const Offset(0, 2))] : []),
                      child: Text(cat.tr(), style: TextStyle(fontSize: 13,
                          fontWeight: sel
                              ? FontWeight.bold : FontWeight.normal,
                          color: sel
                              ? Colors.white
                              : Colors.grey.shade700))));
                }).toList()),
              const SizedBox(height: 20),
              ],

              // ── Description ────────────────────────────────────────
              _sectionTitle((_isGoods ? (_isRental ? 'rent_desc' : 'bc_goods_desc') : 'broadcastRequest_desc').tr(),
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
                child: TextFormField(
                  controller: _descController,
                  maxLines: 4, maxLength: 600,
                  decoration: InputDecoration(
                    hintText: (_isGoods ? (_isRental ? 'rent_desc_hint' : 'bc_goods_desc_hint') : 'broadcastRequest_desc_hint').tr(),
                    hintStyle: TextStyle(
                        color: Colors.grey.shade400, fontSize: 13),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.all(14)),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? (_isGoods ? (_isRental ? 'rent_desc_required' : 'bc_goods_desc_required') : 'broadcastRequest_desc_required').tr() : null)),
              const SizedBox(height: 20),

              // ── Krajina (v42-country) ──────────────────────────────
              _sectionTitle('country'.tr(), Icons.public),
              const SizedBox(height: 10),
              Container( // v195zg-d: jeden riadok + "Zmenit"
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.grey.shade200),
                  boxShadow: [BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 8)]),
                child: Row(children: [
                  Expanded(child: Text(_kCountryLabel[_market] ?? _market,
                      style: const TextStyle(fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E293B)))),
                  if (!_countryLocked)
                    TextButton(
                      onPressed: _pickCountry,
                      child: Text(_changeLabel())),
                ])),
              const SizedBox(height: 20),

              // ── Address ────────────────────────────────────────────
              _sectionTitle((_needsTrip ? tripFromLabelKey(_selectedProfessions) : 'broadcastRequest_address').tr(), // v195zc
                  Icons.location_on_outlined),
              if (!_needsTrip) ...[
                const SizedBox(height: 6),
                Text('broadcastRequest_address_info'.tr(),
                    style: TextStyle(
                        fontSize: 12, color: Colors.grey.shade500)),
              ],
              const SizedBox(height: 8),
              _inputField(
                controller: _addressController,
                hint: 'broadcastRequest_address_hint'.tr(),
                icon: Icons.location_on_outlined,
                validator: _fromRequired
                    ? (v) => (v == null || v.trim().isEmpty) ? 'trip_from_required'.tr() : null
                    : null),
              const SizedBox(height: 20),

              // ── Údaje k doprave (v195u) ──────────────────────────
              if (_needsTrip) ...[ // v195u
                TripDetailsPicker(
                  profs: _selectedProfessions.toSet(),
                  data: _trip,
                  onChanged: () => setState(() {})),
                const SizedBox(height: 20),
              ],

              // ── Materiál a plocha (v195v) ────────────────────────
              if (_needsWork) ...[ // v195v
                WorkDetailsPicker(
                  profs: _selectedProfessions.toSet(),
                  data: _work,
                  onChanged: () => setState(() {})),
                const SizedBox(height: 20),
              ],

              // ── Údaje k službe (v195w) ───────────────────────────
              if (_needsSvc) ...[ // v195w
                SvcDetailsPicker(
                  profs: _selectedProfessions.toSet(),
                  data: _svc,
                  onChanged: () => setState(() {})),
                const SizedBox(height: 20),
              ],

              // ── Doplňujúce údaje (v195x) ─────────────────────────
              if (_needsExt) ...[ // v195x
                ExtDetailsPicker(
                  profs: _selectedProfessions.toSet(),
                  data: _ext,
                  onChanged: () => setState(() {})),
                const SizedBox(height: 20),
              ],

              // ── Obdobie prenájmu (v195) ──────────────────────────
              if (_isRental) ...[
                _sectionTitle('rent_period'.tr(), Icons.event_outlined),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _pickRentRange,
                  icon: const Icon(Icons.date_range_outlined),
                  label: Text(_rentRange == null
                      ? 'rent_period_pick'.tr()
                      : '${_fmtD(_rentRange!.start)} – ${_fmtD(_rentRange!.end)}'),
                ),
                const SizedBox(height: 20),
              ],

              // ── Odber / doručenie (len tovar) ─────────────────────
              if (_isGoods) ...[
                _sectionTitle('ful_title'.tr(), Icons.local_shipping_outlined),
                const SizedBox(height: 10),
                for (final k in const ['pickup', 'shipping', 'both']) _fulOption(k), // v187
                const SizedBox(height: 8),
                Text((_isRental ? 'rent_flow_info' : 'goods_flow_info').tr(),
                    style: TextStyle(fontSize: 12, height: 1.4, color: Colors.grey.shade600)),
                const SizedBox(height: 20),
              ],

              // ── Spôsob platby ───────────────────────────────────────
              if (_showPayChoice) ...[
              _sectionTitle('pay_title'.tr(), Icons.payments_outlined),
              const SizedBox(height: 10),
              _choiceCard(
                selected: _quoteRequired,
                title: 'pay_quote'.tr(),
                subtitle: 'pay_quote_desc'.tr(),
                icon: Icons.request_quote_outlined,
                onTap: () => setState(() => _quoteRequired = true)),
              const SizedBox(height: 8),
              _choiceCard(
                selected: !_quoteRequired,
                title: 'pay_hourly'.tr(),
                subtitle: 'pay_hourly_desc'.tr(),
                icon: Icons.schedule_outlined,
                onTap: () => setState(() => _quoteRequired = false)),
              const SizedBox(height: 12),
              ],
              if (!_quoteRequired) ...[
                // v46-hourly-flow
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: _kPrimary.withOpacity(0.07),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _kPrimary.withOpacity(0.25))),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    const Icon(Icons.info_outline, size: 16, color: _kPrimary),
                    const SizedBox(width: 8),
                    Expanded(child: Text('hourlyFlowInfo'.tr(),
                        style: TextStyle(fontSize: 12.5, height: 1.4,
                            color: Colors.grey.shade800))),
                  ])),
                Text('scope_title'.tr(), style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B))),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final k in const ['under2h', 'half_day', 'full_day',
                      'multi_day', 'unknown'])
                    ChoiceChip(
                      label: Text('scope_$k'.tr()),
                      selected: _estimatedScope == k,
                      selectedColor: _kPrimary.withOpacity(0.15),
                      onSelected: (v) =>
                          setState(() => _estimatedScope = v ? k : null)),
                ]),
              ],
              if (_quoteRequired)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _kPrimary.withOpacity(0.4)),
                  boxShadow: [BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 8)]),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  if (_quoteRequired) ...[
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: _pickQuoteDeadline,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 11),
                            decoration: BoxDecoration(
                              color: _kBg,
                              borderRadius: BorderRadius.circular(12)),
                            child: Row(children: [
                              const Icon(Icons.event_outlined,
                                  size: 16, color: _kPrimary),
                              const SizedBox(width: 8),
                              Expanded(child: Text(
                                _quoteDeadline == null
                                    ? 'quote_deadline_none'.tr()
                                    : '${'quote_deadline'.tr()}: ${_quoteDeadline!.day}.${_quoteDeadline!.month}.${_quoteDeadline!.year}',
                                style: const TextStyle(fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF1E293B)))),
                            ])))),
                      if (_quoteDeadline != null)
                        IconButton(
                          tooltip: 'quote_deadline_clear'.tr(),
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () =>
                              setState(() => _quoteDeadline = null)),
                    ]),
                    if (_showBasis) ...[
                    const SizedBox(height: 14),
                    Text('inspection_basis_title'.tr(),
                        style: const TextStyle(fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E293B))),
                    const SizedBox(height: 8),
                    _basisOption(
                      value: 'documents',
                      title: 'inspection_basis_docs'.tr(),
                      subtitle: 'inspection_basis_docs_desc'.tr()),
                    const SizedBox(height: 8),
                    _basisOption(
                      value: 'inspection',
                      title: 'inspection_basis_visit'.tr(),
                      subtitle: 'inspection_basis_visit_desc'.tr(namedArgs:
                          {'fee': _inspectionFee.toStringAsFixed(0)})
                          .replaceAll('\u20ac', Markets.of(_market).symbol)),
                    ],
                    if (!_isGoods && _canInsp && !_canDocs) ...[
                      const SizedBox(height: 14),
                      Text('inspection_basis_visit_desc'.tr(namedArgs: {'fee': _inspectionFee.toStringAsFixed(0)}).replaceAll('\u20ac', Markets.of(_market).symbol),
                          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700, height: 1.4)),
                    ],
                    if (!_isGoods && _canDocs && _quoteBasis == 'documents') ...[
                      const SizedBox(height: 10),
                      Text('inspection_docs_hint'.tr(),
                          style: TextStyle(fontSize: 12,
                              color: Colors.grey.shade600, height: 1.4)),
                      const SizedBox(height: 6),
                      for (final d in _existingDocs)
                        _docTile(d['name'] ?? 'document',
                            () => setState(() => _existingDocs.remove(d))),
                      for (final f in _newDocs)
                        _docTile(f.name,
                            () => setState(() => _newDocs.remove(f))),
                      OutlinedButton.icon(
                        onPressed: _pickDocs,
                        icon: const Icon(Icons.attach_file, size: 18),
                        label: Text('inspection_docs_add'.tr())),
                    ],
                  ],
                ])),
              const SizedBox(height: 20),

              // ── Rozsah práce: sťahovanie / dovoz (v195t) ──────────
              if (_needsMove) ...[
                MoveScopePicker(
                  svc: _moveSvcEff,
                  floor: _moveFloor,
                  allowCarry: _moveCarryOk,
                  onSvc: (v) => setState(() {
                    _moveSvc = v;
                    if (!moveNeedsFloor(v)) _moveFloor = null;
                  }),
                  onFloor: (v) => setState(() => _moveFloor = v)),
                const SizedBox(height: 20),
              ],

              // ── Presný termín (v195e) ─────────────────────────────
              if (_needsExact) ...[
                _sectionTitle('exact_term'.tr(), Icons.event_available_outlined),
                const SizedBox(height: 6),
                Text((_exactRequired ? 'exact_term_hint_req' : 'exact_term_hint').tr(),
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: OutlinedButton.icon(
                    onPressed: _pickExact,
                    icon: const Icon(Icons.schedule_outlined),
                    label: Text(_exactAt == null ? 'exact_term_pick'.tr() : _fmtDT(_exactAt!)))),
                  if (_exactAt != null)
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(() => _exactAt = null)),
                ]),
                const SizedBox(height: 20),
              ],

              // ── Timeframe ──────────────────────────────────────────
              _sectionTitle('broadcastRequest_timeframe'.tr(),
                  Icons.schedule_outlined),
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
                    value: _selectedTimeframe,
                    isExpanded: true,
                    items: [
                      DropdownMenuItem(
                          value: 'asap',
                          child: Text(
                              'broadcastRequest_timeframe_asap'.tr())),
                      DropdownMenuItem(
                          value: '1_3_days',
                          child: Text(
                              'broadcastRequest_timeframe_3days'.tr())),
                      DropdownMenuItem(
                          value: '1_2_weeks',
                          child: Text(
                              'broadcastRequest_timeframe_2weeks'.tr())),
                      DropdownMenuItem(
                          value: '1_3_months',
                          child: Text(
                              'broadcastRequest_timeframe_3months'.tr())),
                      DropdownMenuItem(
                          value: '3_6_months',
                          child: Text('timeframe_3_6_months'.tr())),
                      DropdownMenuItem(
                          value: 'over_6_months',
                          child: Text('timeframe_over_6_months'.tr())),
                      DropdownMenuItem(
                          value: 'no_rush',
                          child: Text(
                              'broadcastRequest_timeframe_no_rush'.tr())),
                    ],
                    onChanged: (v) =>
                        setState(() => _selectedTimeframe = v!)))),
              const SizedBox(height: 20),

              // ── Photos ─────────────────────────────────────────────
              _sectionTitle('broadcastRequest_photos'.tr(),
                  Icons.photo_library_outlined),
              const SizedBox(height: 10),

              // Existing photos
              if (_existingUrls.isNotEmpty) ...[
                SizedBox(
                  height: 100,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _existingUrls.length,
                    itemBuilder: (ctx, i) => Stack(children: [
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        width: 100, height: 100,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          image: DecorationImage(
                              image: NetworkImage(_existingUrls[i]),
                              fit: BoxFit.cover))),
                      Positioned(top: 4, right: 12,
                        child: GestureDetector(
                          onTap: () =>
                              setState(() => _existingUrls.removeAt(i)),
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                                color: Colors.red,
                                shape: BoxShape.circle),
                            child: const Icon(Icons.close,
                                size: 14, color: Colors.white)))),
                    ]))),
                const SizedBox(height: 8),
              ],

              // New photos
              if (_newPhotos.isNotEmpty) ...[
                SizedBox(
                  height: 100,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _newPhotos.length,
                    itemBuilder: (ctx, i) => Stack(children: [
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        width: 100, height: 100,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          image: DecorationImage(
                              image: FileImage(_newPhotos[i]),
                              fit: BoxFit.cover))),
                      Positioned(top: 4, right: 12,
                        child: GestureDetector(
                          onTap: () =>
                              setState(() => _newPhotos.removeAt(i)),
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                                color: Colors.red,
                                shape: BoxShape.circle),
                            child: const Icon(Icons.close,
                                size: 14, color: Colors.white)))),
                    ]))),
                const SizedBox(height: 8),
              ],

              if (_totalPhotos < 5)
                GestureDetector(
                  onTap: _pickPhoto,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: _kPrimary.withOpacity(0.25))),
                    child: Row(mainAxisSize: MainAxisSize.min,
                        children: [
                      const Icon(Icons.add_photo_alternate_outlined,
                          color: _kPrimary, size: 18),
                      const SizedBox(width: 8),
                      Text('broadcastRequest_add_photo'.tr(),
                          style: const TextStyle(color: _kPrimary,
                              fontWeight: FontWeight.w600)),
                    ]))),
              const SizedBox(height: 32),

              // ── Submit ─────────────────────────────────────────────
              GestureDetector(
                onTap: _submitting ? null : _submit,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  decoration: BoxDecoration(
                    gradient: _submitting
                        ? LinearGradient(colors: [
                            Colors.grey.shade400,
                            Colors.grey.shade300])
                        : const LinearGradient(
                            colors: [_kDeep, _kPrimary],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: _submitting ? [] : [BoxShadow(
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
                      Icon(isEditing
                          ? Icons.save_outlined
                          : Icons.campaign_outlined,
                          color: Colors.white, size: 18),
                    const SizedBox(width: 10),
                    Text(
                      _submitting
                          ? (_uploadingImages
                              ? 'broadcastRequest_uploading'.tr()
                              : isEditing
                                  ? 'broadcastRequest_saving'.tr()
                                  : 'broadcastRequest_submitting'.tr())
                          : (isEditing
                              ? 'broadcastRequest_save'.tr()
                              : 'broadcastRequest_submit'.tr()),
                      style: const TextStyle(color: Colors.white,
                          fontWeight: FontWeight.bold, fontSize: 15)),
                  ]))),
            ])),
        ),
      ),
    );
  }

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

  Widget _inputField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) =>
      Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [BoxShadow(
              color: Colors.black.withOpacity(0.03), blurRadius: 8)]),
        child: TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          validator: validator,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle:
                TextStyle(color: Colors.grey.shade400, fontSize: 13),
            prefixIcon: Icon(icon,
                color: _kPrimary.withOpacity(0.6), size: 18),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
                horizontal: 14, vertical: 14),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                    color: _kPrimary, width: 2)))));
}