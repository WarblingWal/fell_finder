import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

class ChampionshipInfo {
  final String id;
  final String title;
  final String subtitle;
  final String regionTag;
  final String standingsUrl;
  final Color accentColor;

  const ChampionshipInfo({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.regionTag,
    required this.standingsUrl,
    required this.accentColor,
  });

  static const List<ChampionshipInfo> allSeries = [
    ChampionshipInfo(
      id: 'North East Champs',
      title: 'North East Fell Championships',
      subtitle: 'NEHRA • Northumberland, Durham & North Pennines',
      regionTag: 'NEHRA',
      standingsUrl: 'https://northeast-fellrunning.org.uk',
      accentColor: AppColors.aubergine,
    ),
    ChampionshipInfo(
      id: 'Esk Valley Series',
      title: 'Esk Valley Fell Club Series',
      subtitle: 'North York Moors Winter & Summer Counters',
      regionTag: 'ESK VALLEY',
      standingsUrl: 'https://eskvalleyfellclub.org',
      accentColor: AppColors.brackenGreen,
    ),
    ChampionshipInfo(
      id: 'FRA English',
      title: 'FRA English Championships',
      subtitle: 'Fell Runners Association National Counters',
      regionTag: 'FRA CHAMPS',
      standingsUrl: 'https://fellrunner.org.uk',
      accentColor: AppColors.catA,
    ),
    ChampionshipInfo(
      id: 'Lakeland Classics',
      title: 'Lakeland Classics Trophy',
      subtitle: 'Cumbria • Iconic Long Lake District Fells',
      regionTag: 'LAKELAND',
      standingsUrl: 'https://lakelandclassicstrophy.org.uk',
      accentColor: AppColors.peatBrown,
    ),
  ];
}

class Race {
  final String id;
  final String name;
  final DateTime date;
  final String
  county; // e.g., Northumberland, Cumbria, County Durham, North Yorkshire
  final String fraCategory; // AS, AM, AL, BS, BM, BL, or Trail
  final double distanceKm;
  final int climbMeters;
  final String osGridRef;
  final double latitude;
  final double longitude;
  final bool entryOnDay;
  final String entryUrl;
  final String? championship; // e.g., 'North East Champs', 'Esk Valley Series'
  final bool isSavedOffline;
  final bool isTargetRace;

  const Race({
    required this.id,
    required this.name,
    required this.date,
    required this.county,
    required this.fraCategory,
    required this.distanceKm,
    required this.climbMeters,
    required this.osGridRef,
    required this.latitude,
    required this.longitude,
    required this.entryOnDay,
    required this.entryUrl,
    this.championship,
    this.isSavedOffline = false,
    this.isTargetRace = false,
  });

  /// Returns the FRA category pin colour
  Color get categoryColor {
    if (fraCategory.startsWith('A')) return AppColors.catA;
    if (fraCategory.startsWith('B')) return AppColors.catB;
    return AppColors.catC;
  }

  /// Convert a Race into a SQLite-compatible Map
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'date': date.toIso8601String(),
      'county': county,
      'fraCategory': fraCategory,
      'distanceKm': distanceKm,
      'climbMeters': climbMeters,
      'osGridRef': osGridRef,
      'latitude': latitude,
      'longitude': longitude,
      'entryOnDay': entryOnDay ? 1 : 0,
      'entryUrl': entryUrl,
      'championship': championship,
      'isSavedOffline': isSavedOffline ? 1 : 0,
      'isTargetRace': isTargetRace ? 1 : 0,
    };
  }

  /// Create a Race from a SQLite row Map
  factory Race.fromMap(Map<String, dynamic> map) {
    return Race(
      id: map['id'] as String,
      name: map['name'] as String,
      date: DateTime.parse(map['date'] as String),
      county: map['county'] as String,
      fraCategory: map['fraCategory'] as String,
      distanceKm: (map['distanceKm'] as num).toDouble(),
      climbMeters: map['climbMeters'] as int,
      osGridRef: map['osGridRef'] as String,
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      entryOnDay: (map['entryOnDay'] as int) == 1,
      entryUrl: map['entryUrl'] as String,
      championship: map['championship'] as String?,
      isSavedOffline: (map['isSavedOffline'] as int? ?? 0) == 1,
      isTargetRace: (map['isTargetRace'] as int? ?? 0) == 1,
    );
  }

  Race copyWith({bool? isSavedOffline, bool? isTargetRace}) {
    return Race(
      id: id,
      name: name,
      date: date,
      county: county,
      fraCategory: fraCategory,
      distanceKm: distanceKm,
      climbMeters: climbMeters,
      osGridRef: osGridRef,
      latitude: latitude,
      longitude: longitude,
      entryOnDay: entryOnDay,
      entryUrl: entryUrl,
      championship: championship,
      isSavedOffline: isSavedOffline ?? this.isSavedOffline,
      isTargetRace: isTargetRace ?? this.isTargetRace,
    );
  }

  /// Starter fixtures for North East, Esk Valley & Lake District
  static List<Race> sampleRaces() {
    return [
      Race(
        id: 'cheviot-goat-ultra-2027',
        name: 'The Cheviot Goat Winter Ultra',
        date: DateTime(2027, 1, 16, 6, 0),
        county: 'Northumberland',
        fraCategory: 'AL',
        distanceKm: 88.5,
        climbMeters: 3600,
        osGridRef: 'NT 954 198',
        latitude: 55.4716,
        longitude: -2.0742,
        entryOnDay: false,
        entryUrl: 'https://sientries.co.uk',
      ),
      Race(
        id: 'simonside-cairns-2027',
        name: 'Simonside Cairns Fell Race',
        date: DateTime(2027, 1, 24, 11, 0),
        county: 'Northumberland',
        fraCategory: 'BM',
        distanceKm: 17.7,
        climbMeters: 550,
        osGridRef: 'NU 058 016',
        latitude: 55.3084,
        longitude: -1.9102,
        entryOnDay: true,
        entryUrl: 'https://fellrunner.org.uk',
        championship: 'North East Champs',
        isTargetRace: true,
      ),
      Race(
        id: 'windy-gyle-fell-race',
        name: 'Windy Gyle Fell Race',
        date: DateTime(2027, 2, 7, 11, 0),
        county: 'Northumberland',
        fraCategory: 'AL',
        distanceKm: 24.0,
        climbMeters: 915,
        osGridRef: 'NT 878 124',
        latitude: 55.4052,
        longitude: -2.1936,
        entryOnDay: true,
        entryUrl: 'https://fellrunner.org.uk',
        championship: 'North East Champs',
      ),
      Race(
        id: 'high-cup-nick-2027',
        name: 'High Cup Nick Fell Race',
        date: DateTime(2027, 2, 27, 11, 30),
        county: 'Cumbria',
        fraCategory: 'BM',
        distanceKm: 15.0,
        climbMeters: 457,
        osGridRef: 'NY 712 204',
        latitude: 54.5781,
        longitude: -2.4472,
        entryOnDay: false,
        entryUrl: 'https://sientries.co.uk',
        championship: 'North East Champs',
        isTargetRace: true,
      ),
      Race(
        id: 'gisborough-moors-2027',
        name: 'Gisborough Moors Fell Race',
        date: DateTime(2027, 3, 14, 10, 30),
        county: 'North Yorkshire',
        fraCategory: 'BL',
        distanceKm: 20.0,
        climbMeters: 790,
        osGridRef: 'NZ 614 156',
        latitude: 54.5326,
        longitude: -1.0524,
        entryOnDay: true,
        entryUrl: 'https://eskvalleyfellclub.org',
        championship: 'Esk Valley Series',
      ),
      Race(
        id: 'commondale-clart-2027',
        name: 'Commondale Clart',
        date: DateTime(2027, 3, 28, 10, 30),
        county: 'North Yorkshire',
        fraCategory: 'BS',
        distanceKm: 9.0,
        climbMeters: 260,
        osGridRef: 'NZ 662 103',
        latitude: 54.4841,
        longitude: -0.9793,
        entryOnDay: true,
        entryUrl: 'https://eskvalleyfellclub.org',
        championship: 'Esk Valley Series',
      ),
      Race(
        id: 'wasdale-head-show',
        name: 'Wasdale Horseshoe Fell Race',
        date: DateTime(2027, 7, 10, 11, 0),
        county: 'Cumbria',
        fraCategory: 'AL',
        distanceKm: 34.0,
        climbMeters: 2750,
        osGridRef: 'NY 187 087',
        latitude: 54.4678,
        longitude: -3.2571,
        entryOnDay: false,
        entryUrl: 'https://sientries.co.uk',
        championship: 'Lakeland Classics',
      ),
    ];
  }
}
