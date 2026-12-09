import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/race.dart';
import '../services/database_helper.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_pill.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Race> _allRaces = [];
  String _selectedFilter = 'All';
  int _navIndex = 0; // 0 = Map, 1 = Races List, 2 = Offline Packs
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadRaces();
  }

  Future<void> _loadRaces() async {
    final races = await DatabaseHelper.instance.getAllRaces();
    if (!mounted) return;
    setState(() {
      _allRaces = races;
      _isLoading = false;
    });
  }

  Future<void> _toggleOfflinePack(Race race) async {
    final nextState = !race.isSavedOffline;
    await DatabaseHelper.instance.toggleOfflineSave(race.id, nextState);
    await _loadRaces();
  }

  Future<void> _openStartNavigation(Race race) async {
    final uri = Uri.parse(
      'https://google.com{race.latitude},${race.longitude}',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openEntryLink(Race race) async {
    final uri = Uri.parse(race.entryUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  List<Race> get _filteredRaces {
    return _allRaces.where((race) {
      if (_navIndex == 2 && !race.isSavedOffline) return false;
      if (_selectedFilter == 'Cat A') return race.fraCategory.startsWith('A');
      if (_selectedFilter == 'Cat B') return race.fraCategory.startsWith('B');
      if (_selectedFilter == 'EOD') return race.entryOnDay;
      return true;
    }).toList();
  }

  int get _savedCount => _allRaces.where((r) => r.isSavedOffline).length;

  void _showRaceDetails(Race race) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final currentRace = _allRaces.firstWhere(
              (r) => r.id == race.id,
              orElse: () => race,
            );
            return Padding(
              padding: const EdgeInsets.all(16),
              child: GlassPill(
                borderRadius: 28,
                padding: const EdgeInsets.all(20),
                tintColor: AppColors.limestoneBg.withValues(alpha: 0.94),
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
                            fontWeight: FontWeight.w600,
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
                    const SizedBox(height: 12),
                    Text(
                      currentRace.name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.peatBrown,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${DateFormat('EEE d MMM yyyy • HH:mm').format(currentRace.date)}  •  Grid: ${currentRace.osGridRef}',
                      style: TextStyle(
                        color: AppColors.peatBrown.withValues(alpha: 0.75),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        _StatBadge(
                          icon: Icons.straighten_rounded,
                          label: '${currentRace.distanceKm} km',
                        ),
                        const SizedBox(width: 12),
                        _StatBadge(
                          icon: Icons.terrain_rounded,
                          label: '${currentRace.climbMeters} m climb',
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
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
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: () => _openStartNavigation(currentRace),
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
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.peatBrown,
                              side: BorderSide(
                                color: AppColors.peatBrown.withValues(
                                  alpha: 0.35,
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: () => _openEntryLink(currentRace),
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 18,
                            ),
                            label: const Text(
                              'Race Entry',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: currentRace.isSavedOffline
                              ? AppColors.brackenGreen
                              : AppColors.aubergine,
                          padding: const EdgeInsets.symmetric(vertical: 14),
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
                        ),
                        label: Text(
                          currentRace.isSavedOffline
                              ? 'Saved in Offline Race Pack'
                              : 'Save Offline Race Pack',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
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
    final visibleRaces = _filteredRaces;

    return Scaffold(
      backgroundColor: AppColors.limestoneBg,
      body: Stack(
        children: [
          // Main View: Full-bleed Map or Scrollable Race List
          if (_isLoading)
            const Center(child: CircularProgressIndicator())
          else if (_navIndex == 0)
            _buildMap(visibleRaces)
          else
            _buildRaceList(visibleRaces),

          // Top Floating Header & Filter Pills
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GlassPill(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.terrain_rounded,
                          color: AppColors.aubergine,
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'FellFinder UK',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: AppColors.peatBrown,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${visibleRaces.length} races',
                          style: TextStyle(
                            color: AppColors.peatBrown.withValues(alpha: 0.7),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['All', 'Cat A', 'Cat B', 'EOD'].map((filter) {
                        final isSelected = _selectedFilter == filter;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: GlassPill(
                            onTap: () =>
                                setState(() => _selectedFilter = filter),
                            tintColor: isSelected
                                ? AppColors.aubergine
                                : Colors.white.withValues(alpha: 0.82),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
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
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Bottom Floating Navigation Pill
          Positioned(
            left: 0,
            right: 0,
            bottom: 24,
            child: Center(
              child: FloatingNavPill(
                currentIndex: _navIndex,
                savedCount: _savedCount,
                onChanged: (idx) => setState(() => _navIndex = idx),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMap(List<Race> races) {
    return FlutterMap(
      options: const MapOptions(
        initialCenter: LatLng(54.95, -2.25), // North Pennines / Lakes / NE
        initialZoom: 8.2,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://opentopomap.org{z}/{x}/{y}.png',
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
                        color: Colors.black.withValues(alpha: 0.25),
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
    );
  }

  Widget _buildRaceList(List races) {
    if (races.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            _navIndex == 2
                ? 'No Offline Race Packs saved yet.\nTap any race and hit "Save Offline Race Pack".'
                : 'No races match your current filter.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.peatBrown.withValues(alpha: 0.7),
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 136, 16, 100),
      itemCount: races.length,
      itemBuilder: (context, index) {
        final race = races[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GlassPill(
            onTap: () => _showRaceDetails(race),
            borderRadius: 22,
            padding: const EdgeInsets.all(16),
            tintColor: Colors.white.withValues(alpha: 0.9),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: race.categoryColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    race.fraCategory,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        race.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: AppColors.peatBrown,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${DateFormat('d MMM yyyy').format(race.date)} • ${race.county} • ${race.distanceKm} km / ${race.climbMeters} m',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.peatBrown.withValues(alpha: 0.75),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                if (race.isSavedOffline)
                  const Icon(
                    Icons.offline_pin_rounded,
                    color: AppColors.brackenGreen,
                  ),
              ],
            ),
          ),
        );
      },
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
