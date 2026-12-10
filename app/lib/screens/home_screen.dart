import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/race.dart';
import '../services/database_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_pill.dart';
import 'organiser_portal_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Race> _allRaces = [];
  List<SponsorAd> _sponsorAds = SponsorAd.defaultPartners;
  String _selectedFilter = 'All';
  String _selectedCounty = 'All Areas';
  String _searchQuery = '';
  bool _showResultsOnly = false;
  int _adIndex = 0;
  String _userRole = '';
  List<String> _managedPrefixes = [];
  int _navIndex = 0; // 0 = Home, 1 = Races, 2 = Map, 3 = Planner & Packs
  int _plannerSubTab = 0; // 0 = Target Calendar, 1 = Offline Packs
  bool _isLoading = true;

  bool _canEditRace(Race race) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    if (_userRole == 'admin') return true;
    if (_userRole != 'approved_organiser') return false;
    if (race.createdBy == user.uid) return true;
    final prefix = race.id.split('-').first.toLowerCase();
    return _managedPrefixes.contains(prefix);
  }

  @override
  void initState() {
    super.initState();
    _loadRaces();
  }

  Future<void> _loadRaces() async {
    final localRaces = await DatabaseHelper.instance.getAllRaces();
    if (mounted) {
      setState(() {
        _allRaces = localRaces;
        _isLoading = false;
      });
    }

    await DatabaseHelper.instance.syncFromFirestore();
    final updatedRaces = await DatabaseHelper.instance.getAllRaces();
    if (mounted) {
      setState(() => _allRaces = updatedRaces);
    }

    try {
      final adSnap = await FirebaseFirestore.instance
          .collection('sponsors')
          .where('approved', isEqualTo: true)
          .get();
      if (adSnap.docs.isNotEmpty && mounted) {
        final liveAds = adSnap.docs.map((d) {
          final data = d.data();
          return SponsorAd(
            id: d.id,
            tag: (data['tag'] ?? 'LOCAL PARTNER') as String,
            title: (data['title'] ?? '') as String,
            subtitle: (data['subtitle'] ?? '') as String,
            region: (data['region'] ?? 'All') as String,
            targetUrl:
                (data['targetUrl'] ?? 'https://fellrunner.org.uk') as String,
            bannerImageUrl: data['bannerImageUrl'] as String?,
          );
        }).toList();
        setState(
          () => _sponsorAds = [...liveAds, ...SponsorAd.defaultPartners],
        );
      }
    } catch (_) {
      // Offline fallback to defaultPartners
    }

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser != null) {
      try {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(currentUser.uid)
            .get();
        final uData = userDoc.data();
        if (uData != null && mounted) {
          setState(() {
            _userRole = (uData['role'] ?? '') as String;
            _managedPrefixes = List<String>.from(
              uData['managedPrefixes'] ?? const [],
            );
          });
        }
      } catch (_) {}
    } else if (mounted) {
      setState(() {
        _userRole = '';
        _managedPrefixes = [];
      });
    }
  }

  Future<void> _openOrganiserPortal({Race? raceToEdit}) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => OrganiserPortalScreen(raceToEdit: raceToEdit),
      ),
    );
    if (changed == true) {
      await _loadRaces();
    }
  }

  Future<void> _toggleOfflinePack(Race race) async {
    await DatabaseHelper.instance.toggleOfflineSave(
      race.id,
      !race.isSavedOffline,
    );
    await _loadRaces();
  }

  Future<void> _toggleTargetRace(Race race) async {
    await DatabaseHelper.instance.toggleTargetRace(race.id, !race.isTargetRace);
    await _loadRaces();
  }

  Future<void> _openUrl(String rawUrl) async {
    final uri = Uri.parse(rawUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openStartNavigation(Race race) async {
    await _openUrl('https://google.com{race.latitude},${race.longitude}');
  }

  Future<void> _confirmAdminDelete(Race race) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.limestoneBg,
        title: const Text(
          'Remove Fixture?',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: AppColors.peatBrown,
          ),
        ),
        content: Text(
          'Delete "${race.name}" locally and add its ID to the Firestore deleted_races blocklist so scrapers skip it?',
          style: const TextStyle(color: AppColors.peatBrown),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.catA),
            child: const Text(
              'Delete',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await DatabaseHelper.instance.deleteRace(race.id);
      if (mounted) {
        Navigator.pop(context); // Dismiss _showRaceDetails sheet
        await _loadRaces();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Removed ${race.name} and updated blocklist.'),
            ),
          );
        }
      }
    }
  }

  Race? get _nextUpcomingRace {
    final todayStart = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
    );
    final upcoming =
        _allRaces.where((r) => !r.date.isBefore(todayStart)).toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    return upcoming.isNotEmpty ? upcoming.first : null;
  }

  List<Race> get _filteredRaces {
    final todayStart = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
    );
    final q = _searchQuery.trim().toLowerCase();

    final list = _allRaces.where((race) {
      final isPast = race.date.isBefore(todayStart);
      if (_showResultsOnly &&
          !isPast &&
          (race.resultsUrl == null || race.resultsUrl!.isEmpty)) {
        return false;
      }
      if (!_showResultsOnly && isPast) {
        return false;
      }
      if (_selectedCounty != 'All Areas' && race.county != _selectedCounty) {
        return false;
      }
      if (_selectedFilter == 'Cat A' && !race.fraCategory.startsWith('A')) {
        return false;
      }
      if (_selectedFilter == 'Cat B' && !race.fraCategory.startsWith('B')) {
        return false;
      }
      if (_selectedFilter == 'EOD' && !race.entryOnDay) {
        return false;
      }
      if (_selectedFilter == 'Champs' && race.championship == null) {
        return false;
      }
      if (q.isNotEmpty) {
        final haystack =
            '${race.name} ${race.county} ${race.organisingClub ?? ''} ${race.osGridRef} ${race.championship ?? ''}'
                .toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();

    list.sort(
      (a, b) => _showResultsOnly
          ? b.date.compareTo(a.date)
          : a.date.compareTo(b.date),
    );
    return list;
  }

  int get _plannerCount => _allRaces.where((r) => r.isTargetRace).length;

  void _jumpToRaces({String county = 'All Areas', String filter = 'All'}) {
    setState(() {
      _selectedCounty = county;
      _selectedFilter = filter;
      _navIndex = 1;
    });
  }

  void _showChampionshipSheet(ChampionshipInfo series) {
    final counters = _allRaces
        .where((r) => r.championship == series.id)
        .toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          margin: const EdgeInsets.fromLTRB(12, 60, 12, 16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.limestoneBg,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: AppColors.peatBrown.withValues(alpha: 0.15),
              width: 1.5,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: series.accentColor,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      series.regionTag,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                series.title,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: AppColors.peatBrown,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                series.subtitle,
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.peatBrown.withValues(alpha: 0.72),
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: series.accentColor,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => _openUrl(series.standingsUrl),
                  icon: const Icon(Icons.emoji_events_rounded, size: 18),
                  label: const Text(
                    'View Latest Official Standings',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Counter Fixtures (${counters.length})',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: AppColors.peatBrown,
                ),
              ),
              const SizedBox(height: 10),
              if (counters.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Fixtures updating soon via Firestore sync.',
                    style: TextStyle(
                      color: AppColors.peatBrown.withValues(alpha: 0.65),
                    ),
                  ),
                )
              else
                ...counters.map(
                  (race) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      onTap: () {
                        Navigator.pop(context);
                        _showRaceDetails(race);
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppColors.peatBrown.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: race.categoryColor,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                race.fraCategory,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    race.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      color: AppColors.peatBrown,
                                    ),
                                  ),
                                  Text(
                                    '${DateFormat('d MMM yyyy').format(race.date)} • ${race.distanceKm} km / ${race.climbMeters} m',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.peatBrown.withValues(
                                        alpha: 0.7,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.peatBrown,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _showRaceDetails(Race race) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final currentRace = _allRaces.firstWhere(
              (r) => r.id == race.id,
              orElse: () => race,
            );
            final hasRouteMap =
                currentRace.routeMapUrl != null &&
                currentRace.routeMapUrl!.isNotEmpty;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 24, 14, 14),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.limestoneBg,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: AppColors.peatBrown.withValues(alpha: 0.18),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.22),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: currentRace.categoryColor,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'FRA ${currentRace.fraCategory}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              currentRace.county,
                              style: const TextStyle(
                                color: AppColors.peatBrown,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            if (currentRace.entryOnDay)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.brackenGreen,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'EOD',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (currentRace.championship != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.aubergine.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.emoji_events_rounded,
                                  size: 14,
                                  color: AppColors.aubergine,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${currentRace.championship} Counter',
                                  style: const TextStyle(
                                    color: AppColors.aubergine,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Text(
                          currentRace.name,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: AppColors.peatBrown,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${DateFormat('EEE d MMM yyyy • HH:mm').format(currentRace.date)}  •  Grid: ${currentRace.osGridRef}',
                          style: TextStyle(
                            color: AppColors.peatBrown.withValues(alpha: 0.78),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            _StatBadge(
                              icon: Icons.straighten_rounded,
                              label: '${currentRace.distanceKm} km',
                            ),
                            const SizedBox(width: 10),
                            _StatBadge(
                              icon: Icons.terrain_rounded,
                              label: '${currentRace.climbMeters} m climb',
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        // v3 Race Metadata Box
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: AppColors.peatBrown.withValues(
                                alpha: 0.12,
                              ),
                            ),
                          ),
                          child: Column(
                            children: [
                              _DetailRow(
                                icon: Icons.groups_rounded,
                                label: 'Organiser',
                                value:
                                    (currentRace.organisingClub != null &&
                                        currentRace.organisingClub!.isNotEmpty)
                                    ? currentRace.organisingClub!
                                    : 'FRA Affiliated Club',
                              ),
                              _DetailRow(
                                icon: Icons.confirmation_number_rounded,
                                label: 'Entry',
                                value:
                                    (currentRace.entriesOpenDate != null &&
                                        currentRace.entriesOpenDate!.isNotEmpty)
                                    ? '${currentRace.entryMethod} (Opens ${currentRace.entriesOpenDate})'
                                    : currentRace.entryMethod,
                              ),
                              if (currentRace.maleRecord != null &&
                                  currentRace.maleRecord!.isNotEmpty)
                                _DetailRow(
                                  icon: Icons.timer_rounded,
                                  label: 'Male Record',
                                  value: currentRace.maleRecord!,
                                ),
                              if (currentRace.femaleRecord != null &&
                                  currentRace.femaleRecord!.isNotEmpty)
                                _DetailRow(
                                  icon: Icons.timer_rounded,
                                  label: 'Female Record',
                                  value: currentRace.femaleRecord!,
                                  isLast: true,
                                ),
                            ],
                          ),
                        ),
                        if (currentRace.extraNotes != null &&
                            currentRace.extraNotes!.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.peatBrown.withValues(
                                  alpha: 0.12,
                                ),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Organiser Notes',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                    color: AppColors.aubergine,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  currentRace.extraNotes!,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.peatBrown,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (currentRace.prizes != null &&
                            currentRace.prizes!.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.catB.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.catB.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.emoji_events_rounded,
                                  size: 18,
                                  color: AppColors.catB,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Prizes',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12.5,
                                          color: AppColors.peatBrown,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        currentRace.prizes!,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: AppColors.peatBrown,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if ((currentRace.resultsUrl != null &&
                                currentRace.resultsUrl!.isNotEmpty) ||
                            (currentRace.winnersSummary != null &&
                                currentRace.winnersSummary!.isNotEmpty)) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.brackenGreen.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.brackenGreen.withValues(
                                  alpha: 0.35,
                                ),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'OFFICIAL RACE RESULTS',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11,
                                    color: AppColors.brackenGreen,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                if (currentRace.winnersSummary != null &&
                                    currentRace.winnersSummary!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    currentRace.winnersSummary!,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                      color: AppColors.peatBrown,
                                    ),
                                  ),
                                ],
                                if (currentRace.resultsUrl != null &&
                                    currentRace.resultsUrl!.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    width: double.infinity,
                                    child: FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppColors.brackenGreen,
                                        shape: const StadiumBorder(),
                                      ),
                                      onPressed: () =>
                                          _openUrl(currentRace.resultsUrl!),
                                      icon: const Icon(
                                        Icons.leaderboard_rounded,
                                        size: 18,
                                      ),
                                      label: const Text(
                                        'View Full Results',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.peatBrown,
                                  side: BorderSide(
                                    color: AppColors.peatBrown.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: () =>
                                    _openStartNavigation(currentRace),
                                icon: const Icon(
                                  Icons.directions_rounded,
                                  size: 18,
                                ),
                                label: const Text(
                                  'Navigate',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                            if (hasRouteMap) ...[
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.aubergine,
                                    side: BorderSide(
                                      color: AppColors.aubergine.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    shape: const StadiumBorder(),
                                  ),
                                  onPressed: () =>
                                      _openUrl(currentRace.routeMapUrl!),
                                  icon: const Icon(
                                    Icons.route_rounded,
                                    size: 18,
                                  ),
                                  label: const Text(
                                    'Route Map',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.peatBrown,
                                  side: BorderSide(
                                    color: AppColors.peatBrown.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: () => _openUrl(currentRace.entryUrl),
                                icon: const Icon(
                                  Icons.open_in_new_rounded,
                                  size: 18,
                                ),
                                label: const Text(
                                  'Entry',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (currentRace.flyerUrl != null &&
                            currentRace.flyerUrl!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.aubergine,
                                side: const BorderSide(
                                  color: AppColors.aubergine,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 11,
                                ),
                                shape: const StadiumBorder(),
                              ),
                              onPressed: () => _openUrl(currentRace.flyerUrl!),
                              icon: const Icon(
                                Icons.campaign_rounded,
                                size: 18,
                              ),
                              label: const Text(
                                'View Race Flyer / Poster',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                        if (_canEditRace(currentRace)) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.peatBrown,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 11,
                                ),
                                shape: const StadiumBorder(),
                              ),
                              onPressed: () {
                                Navigator.pop(context);
                                _openOrganiserPortal(raceToEdit: currentRace);
                              },
                              icon: const Icon(Icons.edit_rounded, size: 17),
                              label: const Text(
                                'Edit Race Details / Results',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: currentRace.isTargetRace
                                      ? AppColors.aubergine
                                      : AppColors.peatBrown,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: () async {
                                  await _toggleTargetRace(currentRace);
                                  setSheetState(() {});
                                },
                                icon: Icon(
                                  currentRace.isTargetRace
                                      ? Icons.event_available_rounded
                                      : Icons.calendar_today_rounded,
                                  size: 17,
                                ),
                                label: Text(
                                  currentRace.isTargetRace
                                      ? 'In My Plan'
                                      : 'Add to Plan',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: currentRace.isSavedOffline
                                      ? AppColors.brackenGreen
                                      : AppColors.gritstone,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: () async {
                                  await _toggleOfflinePack(currentRace);
                                  setSheetState(() {});
                                },
                                icon: Icon(
                                  currentRace.isSavedOffline
                                      ? Icons.offline_pin_rounded
                                      : Icons.download_for_offline_rounded,
                                  size: 17,
                                ),
                                label: Text(
                                  currentRace.isSavedOffline
                                      ? 'Pack Saved'
                                      : 'Offline Pack',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: GestureDetector(
                            onLongPress: () => _confirmAdminDelete(currentRace),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 6,
                                horizontal: 12,
                              ),
                              child: Text(
                                'Hold here to remove fixture',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.peatBrown.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: AppColors.limestoneBg,
      body: Stack(
        children: [
          if (_isLoading)
            const Center(child: CircularProgressIndicator())
          else if (_navIndex == 0)
            _buildHomeDashboard(bottomInset)
          else if (_navIndex == 1)
            _buildRacesDirectory(bottomInset)
          else if (_navIndex == 2)
            _buildMapView(bottomInset)
          else
            _buildSeasonPlanner(bottomInset),
          // Bottom Floating Navigation Pill with safe-area clearance
          Positioned(
            left: 12,
            right: 12,
            bottom: bottomInset + 14,
            child: Center(
              child: FloatingNavPill(
                currentIndex: _navIndex,
                plannerCount: _plannerCount,
                onChanged: (idx) => setState(() => _navIndex = idx),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // TAB 0: HIGH-CONTRAST HOME DASHBOARD
  Widget _buildHomeDashboard(double bottomInset) {
    final featuredRace = _nextUpcomingRace;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 14, 16, bottomInset + 96),
        children: [
          // Brand Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.aubergine,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.terrain_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'FellFinder UK',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: AppColors.peatBrown,
                      letterSpacing: -0.4,
                    ),
                  ),
                  Text(
                    'North East, Moors & Lake District',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.peatBrown.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => _openOrganiserPortal(),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: AppColors.aubergine.withValues(alpha: 0.25),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.add_circle_outline_rounded,
                        size: 16,
                        color: AppColors.aubergine,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Organiser',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                          color: AppColors.peatBrown,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          // Hero Spotlight Card (Rich Dark Peat & Heather Aubergine Gradient)
          if (featuredRace != null)
            GestureDetector(
              onTap: () => _showRaceDetails(featuredRace),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF241B17), AppColors.aubergineDark],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.aubergine.withValues(alpha: 0.28),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.aubergineLight,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'FEATURED FIXTURE',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 10.5,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: featuredRace.categoryColor,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'FRA ${featuredRace.fraCategory}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      featuredRace.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${DateFormat('EEE d MMM yyyy').format(featuredRace.date)}  •  ${featuredRace.county}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        _DarkHeroChip(
                          icon: Icons.straighten_rounded,
                          text: '${featuredRace.distanceKm} km',
                        ),
                        const SizedBox(width: 8),
                        _DarkHeroChip(
                          icon: Icons.terrain_rounded,
                          text: '${featuredRace.climbMeters} m',
                        ),
                        const Spacer(),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 22),
          // Championships Hub Section
          Row(
            children: [
              const Icon(
                Icons.emoji_events_rounded,
                color: AppColors.aubergine,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                'Fell Championships & Series',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.peatBrown,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => _jumpToRaces(filter: 'Champs'),
                child: const Text(
                  'All Counters',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.aubergine,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 138,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: ChampionshipInfo.allSeries.length,
              separatorBuilder: (context, index) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final series = ChampionshipInfo.allSeries[index];
                final count = _allRaces
                    .where((r) => r.championship == series.id)
                    .length;
                return GestureDetector(
                  onTap: () => _showChampionshipSheet(series),
                  child: Container(
                    width: 235,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: series.accentColor.withValues(alpha: 0.28),
                        width: 1.5,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: series.accentColor,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                series.regionTag,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '$count races',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.peatBrown.withValues(
                                  alpha: 0.65,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          series.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.peatBrown,
                            height: 1.2,
                          ),
                        ),
                        const Spacer(),
                        Row(
                          children: [
                            Text(
                              'Counters & Standings',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: series.accentColor,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 14,
                              color: series.accentColor,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 22),
          // Browse by Region Grid
          const Text(
            'Explore by Fell Region',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.peatBrown,
            ),
          ),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.25,
            children: [
              _RegionTile(
                title: 'Northumberland',
                subtitle: 'Cheviots & Simonside',
                color: AppColors.aubergine,
                onTap: () => _jumpToRaces(county: 'Northumberland'),
              ),
              _RegionTile(
                title: 'North York Moors',
                subtitle: 'Esk Valley & Cleveland',
                color: AppColors.brackenGreen,
                onTap: () => _jumpToRaces(county: 'North Yorkshire'),
              ),
              _RegionTile(
                title: 'Lake District',
                subtitle: 'Cumbria & High Fells',
                color: AppColors.peatBrown,
                onTap: () => _jumpToRaces(county: 'Cumbria'),
              ),
              _RegionTile(
                title: 'Entry on the Day',
                subtitle: 'Turn up & run (EOD)',
                color: AppColors.catB,
                onTap: () => _jumpToRaces(filter: 'EOD'),
              ),
            ],
          ),
          const SizedBox(height: 22),
          // Rotating Regional Partner Spotlight Card
          Builder(
            builder: (context) {
              final ad = _sponsorAds[_adIndex % _sponsorAds.length];
              return GestureDetector(
                onTap: () => _openUrl(ad.targetUrl),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: ad.accentColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: ad.accentColor.withValues(alpha: 0.32),
                      width: 1.3,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: ad.accentColor,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.storefront_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ad.tag,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: ad.accentColor,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  ad.title,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.peatBrown,
                                  ),
                                ),
                                Text(
                                  ad.subtitle,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.peatBrown.withValues(
                                      alpha: 0.72,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Next Partner',
                            onPressed: () =>
                                setState(() => _adIndex = _adIndex + 1),
                            icon: Icon(
                              Icons.refresh_rounded,
                              size: 18,
                              color: ad.accentColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          GestureDetector(
                            onTap: () => _openOrganiserPortal(),
                            child: Text(
                              'Sponsor this space →',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: ad.accentColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // TAB 1: FILTERABLE RACES DIRECTORY
  Widget _buildRacesDirectory(double bottomInset) {
    final races = _filteredRaces;
    final availableCounties = <String>{
      'All Areas',
      'Northumberland',
      'County Durham',
      'North Yorkshire',
      'Cumbria',
      ..._allRaces.map((r) => r.county).where((c) => c.isNotEmpty),
    }.toList();

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      _showResultsOnly ? 'Race Results' : 'Race Calendar',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: AppColors.peatBrown,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '(${races.length})',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.peatBrown.withValues(alpha: 0.55),
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () =>
                          setState(() => _showResultsOnly = !_showResultsOnly),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _showResultsOnly
                              ? AppColors.brackenGreen
                              : AppColors.peatBrown,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _showResultsOnly ? 'Upcoming' : 'Results',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        onChanged: (val) => setState(() => _searchQuery = val),
                        decoration: InputDecoration(
                          hintText: 'Search race, club, or grid ref...',
                          hintStyle: TextStyle(
                            fontSize: 13,
                            color: AppColors.peatBrown.withValues(alpha: 0.5),
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 19,
                            color: AppColors.aubergine,
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(999),
                            borderSide: BorderSide(
                              color: AppColors.peatBrown.withValues(
                                alpha: 0.16,
                              ),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(999),
                            borderSide: BorderSide(
                              color: AppColors.peatBrown.withValues(
                                alpha: 0.16,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: _selectedCounty != 'All Areas'
                            ? AppColors.aubergine
                            : Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppColors.peatBrown.withValues(alpha: 0.18),
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: availableCounties.contains(_selectedCounty)
                              ? _selectedCounty
                              : 'All Areas',
                          icon: Icon(
                            Icons.expand_more_rounded,
                            size: 18,
                            color: _selectedCounty != 'All Areas'
                                ? Colors.white
                                : AppColors.peatBrown,
                          ),
                          dropdownColor: Colors.white,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _selectedCounty != 'All Areas'
                                ? Colors.white
                                : AppColors.peatBrown,
                          ),
                          selectedItemBuilder: (context) => availableCounties
                              .map(
                                (c) => Center(
                                  child: Text(
                                    c,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: _selectedCounty != 'All Areas'
                                          ? Colors.white
                                          : AppColors.peatBrown,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                          items: availableCounties
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c,
                                  child: Text(
                                    c,
                                    style: const TextStyle(
                                      color: AppColors.peatBrown,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _selectedCounty = val);
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ['All', 'Champs', 'Cat A', 'Cat B', 'EOD'].map((
                      filter,
                    ) {
                      final isSelected = _selectedFilter == filter;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedFilter = filter),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.aubergine
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.aubergine
                                    : AppColors.peatBrown.withValues(
                                        alpha: 0.18,
                                      ),
                              ),
                            ),
                            child: Text(
                              filter,
                              style: TextStyle(
                                color: isSelected
                                    ? Colors.white
                                    : AppColors.peatBrown,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: races.isEmpty
                ? Center(
                    child: Text(
                      'No races match your current filter.',
                      style: TextStyle(
                        color: AppColors.peatBrown.withValues(alpha: 0.7),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.fromLTRB(16, 4, 16, bottomInset + 96),
                    itemCount: races.length,
                    itemBuilder: (context, index) {
                      final race = races[index];
                      final monthLabel = DateFormat('MMMM yyyy')
                          .format(race.date)
                          .toUpperCase();
                      final prevMonthLabel = index > 0
                          ? DateFormat('MMMM yyyy')
                                .format(races[index - 1].date)
                                .toUpperCase()
                          : null;
                      final showMonthHeader = monthLabel != prevMonthLabel;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (showMonthHeader)
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                4,
                                index == 0 ? 4 : 14,
                                4,
                                8,
                              ),
                              child: Text(
                                monthLabel,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.aubergine,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                          _buildRaceCard(race),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRaceCard(Race race) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: () => _showRaceDetails(race),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: AppColors.peatBrown.withValues(alpha: 0.14),
              width: 1.3,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.peatBrown.withValues(alpha: 0.06),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: race.categoryColor,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Text(
                  race.fraCategory,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (race.championship != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          race.championship!.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: AppColors.aubergine,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    Text(
                      race.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        color: AppColors.peatBrown,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${DateFormat('d MMM yyyy').format(race.date)} • ${race.county} • ${race.distanceKm} km / ${race.climbMeters} m',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.peatBrown.withValues(alpha: 0.72),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                children: [
                  if (race.isTargetRace)
                    const Icon(
                      Icons.event_available_rounded,
                      color: AppColors.aubergine,
                      size: 20,
                    ),
                  if (race.isSavedOffline) ...[
                    const SizedBox(height: 4),
                    const Icon(
                      Icons.offline_pin_rounded,
                      color: AppColors.brackenGreen,
                      size: 20,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // TAB 2: TOPOGRAPHIC MAP VIEW (CARTO VOYAGER)
  Widget _buildMapView(double bottomInset) {
    final races = _filteredRaces;
    return Stack(
      children: [
        FlutterMap(
          options: const MapOptions(
            initialCenter: LatLng(54.95, -2.10),
            initialZoom: 8.0,
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://{s}about:sanitized{z}/{x}/{y}{r}.png',
              subdomains: const ['a', 'b', 'c', 'd'],
              userAgentPackageName: 'uk.co.fellfinder.app',
            ),
            MarkerLayer(
              markers: races.map((race) {
                return Marker(
                  point: LatLng(race.latitude, race.longitude),
                  width: 46,
                  height: 46,
                  child: GestureDetector(
                    onTap: () => _showRaceDetails(race),
                    child: Container(
                      decoration: BoxDecoration(
                        color: race.categoryColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.28),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        race.fraCategory,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: GlassPill(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.map_rounded,
                    color: AppColors.aubergine,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Interactive Race Map',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.peatBrown,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${races.length} pins',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: AppColors.peatBrown.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // TAB 3: SEASON PLANNER & OFFLINE PACKS
  Widget _buildSeasonPlanner(double bottomInset) {
    final targetRaces = _allRaces.where((r) => r.isTargetRace).toList();
    final offlineRaces = _allRaces.where((r) => r.isSavedOffline).toList();
    final activeList = _plannerSubTab == 0 ? targetRaces : offlineRaces;
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'My Fell Season',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: AppColors.peatBrown,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _plannerSubTab = 0),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          decoration: BoxDecoration(
                            color: _plannerSubTab == 0
                                ? AppColors.aubergine
                                : Colors.white,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: AppColors.aubergine.withValues(alpha: 0.3),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Target Calendar (${targetRaces.length})',
                            style: TextStyle(
                              color: _plannerSubTab == 0
                                  ? Colors.white
                                  : AppColors.peatBrown,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _plannerSubTab = 1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          decoration: BoxDecoration(
                            color: _plannerSubTab == 1
                                ? AppColors.brackenGreen
                                : Colors.white,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: AppColors.brackenGreen.withValues(
                                alpha: 0.3,
                              ),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Offline Packs (${offlineRaces.length})',
                            style: TextStyle(
                              color: _plannerSubTab == 1
                                  ? Colors.white
                                  : AppColors.peatBrown,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: activeList.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        _plannerSubTab == 0
                            ? 'Your Season Planner is empty.\nTap any race and hit "Add to Plan" to build your calendar.'
                            : 'No Offline Race Packs saved yet.\nTap any race and hit "Offline Pack" for zero-signal access.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.peatBrown.withValues(alpha: 0.7),
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.fromLTRB(16, 4, 16, bottomInset + 96),
                    itemCount: activeList.length,
                    itemBuilder: (context, index) {
                      return _buildRaceCard(activeList[index]);
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool isLast;
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.isLast = false,
  });
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: AppColors.aubergine),
          const SizedBox(width: 8),
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.peatBrown.withValues(alpha: 0.68),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.peatBrown,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DarkHeroChip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _DarkHeroChip({required this.icon, required this.text});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _RegionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;
  const _RegionTile({
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: 0.25), width: 1.4),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: AppColors.peatBrown,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: AppColors.peatBrown.withValues(alpha: 0.68),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  const _StatBadge({required this.icon, required this.label});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.peatBrown.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.aubergine),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.peatBrown,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}
