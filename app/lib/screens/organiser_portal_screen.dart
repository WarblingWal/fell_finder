import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/race.dart';
import '../theme/app_theme.dart';
import '../utils/os_grid_converter.dart';

class OrganiserPortalScreen extends StatefulWidget {
  final Race? raceToEdit;
  const OrganiserPortalScreen({super.key, this.raceToEdit});

  @override
  State<OrganiserPortalScreen> createState() => _OrganiserPortalScreenState();
}

class _OrganiserPortalScreenState extends State<OrganiserPortalScreen> {
  // Replace with your admin notification email address
  static const String adminNotifyEmail = 'throwshubpro@gmail.com';

  User? _user = FirebaseAuth.instance.currentUser;
  Map<String, dynamic>? _profile;
  bool _loadingProfile = false;
  bool _isRegisterMode = false;
  String _accountType = 'organiser'; // 'organiser' or 'advertiser'

  // Auth form controllers
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _orgCtrl = TextEditingController();
  bool _authBusy = false;

  // Race form controllers
  final _raceNameCtrl = TextEditingController();
  final _countyCtrl = TextEditingController(text: 'Northumberland');
  final _distanceCtrl = TextEditingController();
  final _climbCtrl = TextEditingController();
  final _gridRefCtrl = TextEditingController();
  final _entryUrlCtrl = TextEditingController();
  final _clubCtrl = TextEditingController();
  final _extraNotesCtrl = TextEditingController();
  final _prizesCtrl = TextEditingController();
  final _resultsUrlCtrl = TextEditingController();
  final _winnersCtrl = TextEditingController();

  DateTime _raceDate = DateTime.now().add(const Duration(days: 30));
  String _fraCategory = 'BM';
  bool _entryOnDay = true;
  String? _championship;
  String? _routeMapUrl;
  String? _flyerUrl;
  bool _savingRace = false;

  // Advertiser banner form controllers
  final _adTagCtrl = TextEditingController();
  final _adTitleCtrl = TextEditingController();
  final _adSubtitleCtrl = TextEditingController();
  final _adTargetUrlCtrl = TextEditingController();
  String _adRegion = 'North East';
  String? _adBannerUrl;
  bool _savingAd = false;

  @override
  void initState() {
    super.initState();
    if (widget.raceToEdit != null) {
      final r = widget.raceToEdit!;
      _raceNameCtrl.text = r.name;
      _raceDate = r.date;
      _countyCtrl.text = r.county;
      _fraCategory = r.fraCategory;
      _distanceCtrl.text = r.distanceKm.toString();
      _climbCtrl.text = r.climbMeters.toString();
      _gridRefCtrl.text = r.osGridRef;
      _entryOnDay = r.entryOnDay;
      _entryUrlCtrl.text = r.entryUrl;
      _championship = r.championship;
      _clubCtrl.text = r.organisingClub ?? '';
      _routeMapUrl = r.routeMapUrl;
      _flyerUrl = r.flyerUrl;
      _extraNotesCtrl.text = r.extraNotes ?? '';
      _prizesCtrl.text = r.prizes ?? '';
      _resultsUrlCtrl.text = r.resultsUrl ?? '';
      _winnersCtrl.text = r.winnersSummary ?? '';
    }
    if (_user != null) {
      _loadUserProfile();
    }
  }

  Future<void> _loadUserProfile() async {
    if (_user == null) return;
    setState(() => _loadingProfile = true);
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(_user!.uid)
          .get();
      if (mounted) {
        setState(() {
          _profile = doc.data();
          if (_clubCtrl.text.isEmpty && _profile?['organisation'] != null) {
            _clubCtrl.text = _profile!['organisation'] as String;
          }
          _loadingProfile = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingProfile = false);
    }
  }

  Future<void> _handleAuthSubmit() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text.trim();
    if (email.isEmpty || password.length < 6) {
      _showMsg('Enter a valid email and a password (min 6 characters).');
      return;
    }

    setState(() => _authBusy = true);
    try {
      if (_isRegisterMode) {
        final name = _nameCtrl.text.trim();
        final org = _orgCtrl.text.trim();
        if (name.isEmpty || org.isEmpty) {
          _showMsg('Please enter your name and club or business name.');
          setState(() => _authBusy = false);
          return;
        }

        final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        final uid = cred.user!.uid;
        final pendingRole = _accountType == 'advertiser'
            ? 'pending_advertiser'
            : 'pending_organiser';

        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'email': email,
          'name': name,
          'organisation': org,
          'accountType': _accountType,
          'role': pendingRole,
          'requestedAt': DateTime.now().toUtc().toIso8601String(),
        });

        // Queues an email alert via Firebase Trigger Email extension or hourly checker
        await FirebaseFirestore.instance.collection('mail').add({
          'to': [adminNotifyEmail],
          'message': {
            'subject':
                'FellFinder UK: New ${_accountType.toUpperCase()} Approval Request ($name)',
            'text':
                '$name ($org - $email) has requested $_accountType access on FellFinder UK. Open the Admin Approvals panel in the app to review.',
          },
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        });

        _user = cred.user;
        await _loadUserProfile();
        _showMsg('Account created! Awaiting admin approval.');
      } else {
        final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
        _user = cred.user;
        await _loadUserProfile();
      }
    } on FirebaseAuthException catch (e) {
      _showMsg(e.message ?? 'Authentication failed.');
    } finally {
      if (mounted) setState(() => _authBusy = false);
    }
  }

  Future<String?> _pickAndUploadFile({
    required String storageFolder,
    required List<String> extensions,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (result == null || result.files.single.path == null) return null;

    final file = File(result.files.single.path!);
    final fileName =
        '${DateTime.now().millisecondsSinceEpoch}_${result.files.single.name}';
    final ref = FirebaseStorage.instance.ref().child(
      '$storageFolder/$fileName',
    );

    _showMsg('Uploading ${result.files.single.name}...');
    await ref.putFile(file);
    final url = await ref.getDownloadURL();
    _showMsg('Upload complete.');
    return url;
  }

  Future<List<double>?> _lookupUkPostcode(String rawPostcode) async {
    final cleaned = rawPostcode.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    final postcodeRegex = RegExp(r'^[A-Z]{1,2}\d[A-Z\d]?\d[A-Z]{2}$');
    if (!postcodeRegex.hasMatch(cleaned)) return null;

    final client = HttpClient();
    try {
      final uri = Uri.https('api.postcodes.io', '/postcodes/$cleaned');
      final request = await client.getUrl(uri);
      final response = await request.close();
      if (response.statusCode != 200) return null;

      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final result = decoded['result'] as Map<String, dynamic>?;
      if (result == null) return null;

      final lat = (result['latitude'] as num?)?.toDouble();
      final lon = (result['longitude'] as num?)?.toDouble();
      if (lat == null || lon == null) return null;
      return [lat, lon];
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  Future<void> _saveRace() async {
    final name = _raceNameCtrl.text.trim();
    final gridRef = _gridRefCtrl.text.trim().toUpperCase();
    final dist = double.tryParse(_distanceCtrl.text.trim());
    final climb = int.tryParse(_climbCtrl.text.trim());

    if (name.isEmpty || dist == null || climb == null || gridRef.isEmpty) {
      _showMsg(
        'Fill in Race Name, Distance, Climb, and OS Grid Ref or Postcode.',
      );
      return;
    }

    setState(() => _savingRace = true);
    var coords = OsGridConverter.gridRefToLatLon(gridRef);
    coords ??= await _lookupUkPostcode(gridRef);

    if (coords == null) {
      if (mounted) setState(() => _savingRace = false);
      _showMsg(
        'Invalid OS Grid Ref (e.g. NY 187 087) or UK Postcode (e.g. NE65 7NW).',
      );
      return;
    }
    try {
      final isEdit = widget.raceToEdit != null;
      final raceId = isEdit
          ? widget.raceToEdit!.id
          : '${name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}-${DateFormat('yyyyMMdd').format(_raceDate)}';

      await FirebaseFirestore.instance.collection('races').doc(raceId).set({
        'id': raceId,
        'name': name,
        'date': _raceDate.toIso8601String(),
        'county': _countyCtrl.text.trim().isEmpty
            ? 'Northumberland'
            : _countyCtrl.text.trim(),
        'fraCategory': _fraCategory,
        'distanceKm': dist,
        'climbMeters': climb,
        'osGridRef': gridRef,
        'latitude': coords[0],
        'longitude': coords[1],
        'entryOnDay': _entryOnDay,
        'entryMethod': _entryOnDay ? 'Entry on the Day' : 'Pre-entry Online',
        'organisingClub': _clubCtrl.text.trim().isEmpty
            ? 'FRA Affiliated Club'
            : _clubCtrl.text.trim(),
        'entryUrl': _entryUrlCtrl.text.trim().isEmpty
            ? 'https://fellrunner.org.uk'
            : _entryUrlCtrl.text.trim(),
        'championship': _championship,
        'routeMapUrl': _routeMapUrl,
        'flyerUrl': _flyerUrl,
        'extraNotes': _extraNotesCtrl.text.trim().isEmpty
            ? null
            : _extraNotesCtrl.text.trim(),
        'prizes': _prizesCtrl.text.trim().isEmpty
            ? null
            : _prizesCtrl.text.trim(),
        'resultsUrl': _resultsUrlCtrl.text.trim().isEmpty
            ? null
            : _resultsUrlCtrl.text.trim(),
        'winnersSummary': _winnersCtrl.text.trim().isEmpty
            ? null
            : _winnersCtrl.text.trim(),
        'createdBy': (isEdit && widget.raceToEdit!.createdBy != null)
            ? widget.raceToEdit!.createdBy
            : _user?.uid,
        'editedByOrganiser': true,
      }, SetOptions(merge: true));

      if (mounted) {
        _showMsg(isEdit ? 'Race updated!' : 'Race published to FellFinder UK!');
        Navigator.pop(context, true);
      }
    } catch (e) {
      _showMsg('Error saving race: $e');
    } finally {
      if (mounted) setState(() => _savingRace = false);
    }
  }

  Future<void> _submitSponsorAd() async {
    if (_adTitleCtrl.text.trim().isEmpty ||
        _adTargetUrlCtrl.text.trim().isEmpty) {
      _showMsg('Please enter your business headline and website link.');
      return;
    }

    setState(() => _savingAd = true);
    try {
      final adId = 'sponsor_${DateTime.now().millisecondsSinceEpoch}';
      await FirebaseFirestore.instance.collection('sponsors').doc(adId).set({
        'id': adId,
        'tag': _adTagCtrl.text.trim().isEmpty
            ? '${_adRegion.toUpperCase()} LOCAL PARTNER'
            : _adTagCtrl.text.trim().toUpperCase(),
        'title': _adTitleCtrl.text.trim(),
        'subtitle': _adSubtitleCtrl.text.trim(),
        'region': _adRegion,
        'targetUrl': _adTargetUrlCtrl.text.trim(),
        'bannerImageUrl': _adBannerUrl,
        'createdBy': _user?.uid,
        'approved': _profile?['role'] == 'admin',
        'submittedAt': DateTime.now().toUtc().toIso8601String(),
      });
      _showMsg(
        'Sponsor listing submitted! We will send external billing details upon activation.',
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      _showMsg('Error submitting sponsor ad: $e');
    } finally {
      if (mounted) setState(() => _savingAd = false);
    }
  }

  void _showMsg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final role = (_profile?['role'] ?? '') as String;
    final isAdmin = role == 'admin';
    final isApprovedOrganiser = role == 'approved_organiser' || isAdmin;
    final isApprovedAdvertiser = role == 'approved_advertiser' || isAdmin;
    return Scaffold(
      backgroundColor: AppColors.limestoneBg,
      appBar: AppBar(
        backgroundColor: AppColors.limestoneBg,
        elevation: 0,
        title: Text(
          widget.raceToEdit != null
              ? 'Edit Race Fixture'
              : 'Organiser & Partner Portal',
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: AppColors.peatBrown,
          ),
        ),
        actions: [
          if (_user != null)
            IconButton(
              tooltip: 'Sign Out',
              onPressed: () async {
                await FirebaseAuth.instance.signOut();
                setState(() {
                  _user = null;
                  _profile = null;
                });
              },
              icon: const Icon(Icons.logout_rounded, color: AppColors.catA),
            ),
        ],
      ),
      body: _user == null
          ? _buildAuthView()
          : _loadingProfile
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              children: [
                _buildStatusBanner(role),
                if (isAdmin) ...[
                  const SizedBox(height: 18),
                  _buildAdminApprovalsSection(),
                ],
                if (isApprovedOrganiser) ...[
                  const SizedBox(height: 18),
                  _buildRaceFormSection(),
                ],
                if (isApprovedAdvertiser) ...[
                  const SizedBox(height: 18),
                  _buildAdvertiserFormSection(),
                ],
              ],
            ),
    );
  }

  Widget _buildStatusBanner(String role) {
    final orgName = (_profile?['organisation'] ?? _user?.email ?? '') as String;
    final isPending = role.startsWith('pending');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isPending
            ? AppColors.catB.withValues(alpha: 0.14)
            : AppColors.brackenGreen.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isPending ? AppColors.catB : AppColors.brackenGreen,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Signed in: $orgName',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.peatBrown,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isPending
                ? 'Status: Pending Admin Approval. An alert has been sent to the FellFinder team.'
                : 'Role: ${role.toUpperCase()}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.peatBrown.withValues(alpha: 0.78),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAuthView() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: AppColors.peatBrown.withValues(alpha: 0.15),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _isRegisterMode
                    ? 'Request Organiser / Partner Access'
                    : 'Organiser & Partner Sign In',
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.peatBrown,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Race organisers can publish fixtures, route maps, flyers & results. Local shops & physios can submit regional sponsor banners.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.peatBrown.withValues(alpha: 0.72),
                ),
              ),
              const SizedBox(height: 16),
              if (_isRegisterMode) ...[
                SegmentedButton(
                  segments: const [
                    ButtonSegment(
                      value: 'organiser',
                      label: Text('Race Organiser'),
                    ),
                    ButtonSegment(
                      value: 'advertiser',
                      label: Text('Local Sponsor'),
                    ),
                  ],
                  selected: {_accountType},
                  onSelectionChanged: (s) =>
                      setState(() => _accountType = s.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Your Full Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _orgCtrl,
                  decoration: InputDecoration(
                    labelText: _accountType == 'organiser'
                        ? 'Fell Club / Race Organisation'
                        : 'Business / Shop Name',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email Address',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.aubergine,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: _authBusy ? null : _handleAuthSubmit,
                  child: Text(
                    _authBusy
                        ? 'Please wait...'
                        : (_isRegisterMode
                              ? 'Submit Access Request'
                              : 'Sign In'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: TextButton(
                  onPressed: () =>
                      setState(() => _isRegisterMode = !_isRegisterMode),
                  child: Text(
                    _isRegisterMode
                        ? 'Already approved? Sign In'
                        : 'New race organiser or sponsor? Request an account',
                    style: const TextStyle(
                      color: AppColors.aubergine,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAdminApprovalsSection() {
    return StreamBuilder(
      stream: FirebaseFirestore.instance
          .collection('users')
          .where('role', whereIn: ['pending_organiser', 'pending_advertiser'])
          .snapshots(),
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs ?? [];
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: AppColors.aubergine.withValues(alpha: 0.3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Admin: Pending Approvals (${docs.length})',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.aubergine,
                ),
              ),
              const SizedBox(height: 8),
              if (docs.isEmpty)
                Text(
                  'No pending organiser or sponsor requests right now.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.peatBrown.withValues(alpha: 0.68),
                  ),
                )
              else
                ...docs.map((doc) {
                  final d = doc.data();
                  final isAd = d['role'] == 'pending_advertiser';
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${d['name']} (${d['organisation']})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.peatBrown,
                                ),
                              ),
                              Text(
                                '${d['email']} • ${isAd ? 'Sponsor' : 'Organiser'}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.brackenGreen,
                          ),
                          onPressed: () async {
                            List<String> prefixes = [];
                            if (!isAd) {
                              final prefixCtrl = TextEditingController();
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  backgroundColor: AppColors.limestoneBg,
                                  title: Text(
                                    'Approve ${d['name']}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.peatBrown,
                                    ),
                                  ),
                                  content: TextField(
                                    controller: prefixCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Club Race Code(s) (optional, e.g. evfc)',
                                      hintText: 'evfc, ne27',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(ctx, false),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppColors.brackenGreen,
                                      ),
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: const Text('Confirm'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed != true) return;
                              prefixes = prefixCtrl.text
                                  .split(',')
                                  .map((e) => e.trim().toLowerCase())
                                  .where((e) => e.isNotEmpty)
                                  .toList();
                            }

                            await doc.reference.update({
                              'role': isAd
                                  ? 'approved_advertiser'
                                  : 'approved_organiser',
                              if (prefixes.isNotEmpty)
                                'managedPrefixes': prefixes,
                            });
                            _showMsg('Approved ${d['name']}!');
                          },
                          child: const Text('Approve'),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRaceFormSection() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.peatBrown.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.raceToEdit != null
                ? 'Update Race Details'
                : 'Publish a Race',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.peatBrown,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _raceNameCtrl,
            decoration: const InputDecoration(
              labelText: 'Race Name *',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _raceDate,
                      firstDate: DateTime(2025),
                      lastDate: DateTime(2030),
                    );
                    if (picked != null) {
                      setState(() {
                        _raceDate = DateTime(
                          picked.year,
                          picked.month,
                          picked.day,
                          11,
                          0,
                        );
                      });
                    }
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: Text(DateFormat('d MMM yyyy').format(_raceDate)),
                ),
              ),
              const SizedBox(width: 10),
              DropdownButton(
                value: _fraCategory,
                items: ['AS', 'AM', 'AL', 'BS', 'BM', 'BL', 'Trail']
                    .map(
                      (c) => DropdownMenuItem(value: c, child: Text('FRA $c')),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _fraCategory = v);
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _distanceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Distance (km) *',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _climbCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Climb (m) *',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _gridRefCtrl,
                  decoration: const InputDecoration(
                    labelText: 'OS Grid Ref (e.g. NY 187 087) *',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _countyCtrl,
                  decoration: const InputDecoration(
                    labelText: 'County / Region',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _clubCtrl,
            decoration: const InputDecoration(
              labelText: 'Organising Club',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _entryUrlCtrl,
            decoration: const InputDecoration(
              labelText: 'Entry / Race Info Website URL',
              border: OutlineInputBorder(),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Entry on the Day (EOD) available'),
            value: _entryOnDay,
            onChanged: (v) => setState(() => _entryOnDay = v),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _extraNotesCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Extra Organiser Notes (Kit, Parking, HQ)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _prizesCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Optional Prizes Section',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final url = await _pickAndUploadFile(
                    storageFolder: 'route_maps',
                    extensions: ['gpx', 'pdf', 'jpg', 'jpeg', 'png'],
                  );
                  if (url != null) setState(() => _routeMapUrl = url);
                },
                icon: Icon(
                  _routeMapUrl != null
                      ? Icons.check_circle_rounded
                      : Icons.route_rounded,
                  size: 18,
                ),
                label: Text(
                  _routeMapUrl != null
                      ? 'Route Map Attached'
                      : 'Upload Route Map',
                ),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final url = await _pickAndUploadFile(
                    storageFolder: 'flyers',
                    extensions: ['pdf', 'jpg', 'jpeg', 'png'],
                  );
                  if (url != null) setState(() => _flyerUrl = url);
                },
                icon: Icon(
                  _flyerUrl != null
                      ? Icons.check_circle_rounded
                      : Icons.image_rounded,
                  size: 18,
                ),
                label: Text(
                  _flyerUrl != null ? 'Flyer Attached' : 'Upload Flyer / Ad',
                ),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final url = await _pickAndUploadFile(
                    storageFolder: 'results',
                    extensions: ['csv', 'pdf', 'xlsx', 'xls'],
                  );
                  if (url != null) {
                    setState(() {
                      _resultsUrlCtrl.text = url;
                    });
                  }
                },
                icon: const Icon(Icons.emoji_events_rounded, size: 18),
                label: const Text('Upload Results File'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _resultsUrlCtrl,
            decoration: const InputDecoration(
              labelText: 'Results Link (or uploaded file URL)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _winnersCtrl,
            decoration: const InputDecoration(
              labelText: 'Optional Podium / Winners Summary',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.aubergine,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: const StadiumBorder(),
              ),
              onPressed: _savingRace ? null : _saveRace,
              child: Text(
                _savingRace
                    ? 'Saving...'
                    : (widget.raceToEdit != null
                          ? 'Save Race Changes'
                          : 'Publish Race'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdvertiserFormSection() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppColors.brackenGreen.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Local Partner & Sponsor Banner',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.peatBrown,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '1. Enter your shop/service details & target fell region.\n2. Upload an optional banner graphic.\n3. Sponsorship billing is handled externally via invoice once approved.',
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.peatBrown.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField(
            initialValue: _adRegion,
            decoration: const InputDecoration(
              labelText: 'Target Fell Region',
              border: OutlineInputBorder(),
            ),
            items: [
              'North East',
              'North Yorkshire',
              'Cumbria',
              'All',
            ].map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
            onChanged: (v) {
              if (v != null) setState(() => _adRegion = v);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _adTagCtrl,
            decoration: const InputDecoration(
              labelText: 'Top Badge (e.g. NORTH EAST PARTNER • NEWCASTLE)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _adTitleCtrl,
            decoration: const InputDecoration(
              labelText: 'Headline *',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _adSubtitleCtrl,
            decoration: const InputDecoration(
              labelText: 'Short Offer / Description',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _adTargetUrlCtrl,
            decoration: const InputDecoration(
              labelText: 'Website / Offer URL *',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final url = await _pickAndUploadFile(
                storageFolder: 'sponsor_banners',
                extensions: ['jpg', 'jpeg', 'png', 'webp'],
              );
              if (url != null) setState(() => _adBannerUrl = url);
            },
            icon: Icon(
              _adBannerUrl != null
                  ? Icons.check_circle_rounded
                  : Icons.upload_rounded,
            ),
            label: Text(
              _adBannerUrl != null
                  ? 'Banner Image Uploaded'
                  : 'Upload Banner Graphic (Optional)',
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.brackenGreen,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: const StadiumBorder(),
              ),
              onPressed: _savingAd ? null : _submitSponsorAd,
              child: Text(
                _savingAd ? 'Submitting...' : 'Submit Sponsor Listing',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
