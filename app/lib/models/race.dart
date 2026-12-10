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

class SponsorAd {
  final String id;
  final String tag;
  final String title;
  final String subtitle;
  final String
  region; // e.g., 'North East', 'Cumbria', 'North Yorkshire', 'All'
  final String targetUrl;
  final String? bannerImageUrl;
  final Color accentColor;

  const SponsorAd({
    required this.id,
    required this.tag,
    required this.title,
    required this.subtitle,
    required this.region,
    required this.targetUrl,
    this.bannerImageUrl,
    this.accentColor = AppColors.brackenGreen,
  });

  static const List<SponsorAd> defaultPartners = [
    SponsorAd(
      id: 'northern-runner-ne',
      tag: 'NORTH EAST PARTNER • NEWCASTLE',
      title: 'Northern Runner — Fell & Trail Specialists',
      subtitle:
          'Mudclaw, X-Talon & mandatory FRA kit in stock • Osborne Rd, NE2',
      region: 'North East',
      targetUrl: 'https://northernrunner.com',
      accentColor: AppColors.brackenGreen,
    ),
    SponsorAd(
      id: 'crook-inov8-ne',
      tag: 'NE CHAMPS VETS SPONSOR • DURHAM',
      title: 'Crook Inov8 Outlet — Fell Shoes & Gear',
      subtitle: 'Proud sponsor of North East Fell Running Veterans medals',
      region: 'North East',
      targetUrl: 'https://northeastfellrunningchampionships.uk',
      accentColor: AppColors.aubergine,
    ),
    SponsorAd(
      id: 'pete-bland-lakes',
      tag: 'LAKE DISTRICT PARTNER • KENDAL',
      title: 'Pete Bland Sports — Race Van & Store',
      subtitle: 'Supporting UK fell runners on the fells & at classic races',
      region: 'Cumbria',
      targetUrl: 'https://peteblandsports.co.uk',
      accentColor: AppColors.peatBrown,
    ),
    SponsorAd(
      id: 'moors-physio-ny',
      tag: 'NORTH YORK MOORS • PHYSIOTHERAPY',
      title: 'Cleveland & Esk Valley Sports Physio',
      subtitle: 'Trail & fell injury rehab, gait analysis & race-day taping',
      region: 'North Yorkshire',
      targetUrl: 'https://eskvalleyfellclub.org',
      accentColor: AppColors.catB,
    ),
  ];
}

class Race {
  final String id;
  final String name;
  final DateTime date;
  final String county;
  final String fraCategory; // AS, AM, AL, BS, BM, BL, or Trail
  final double distanceKm;
  final int climbMeters;
  final String osGridRef;
  final double latitude;
  final double longitude;
  final bool entryOnDay;
  final String entryUrl;
  final String? championship;
  final bool isSavedOffline;
  final bool isTargetRace;

  // v3 Schema Fields
  final String entryMethod;
  final String? entriesOpenDate;
  final String? organisingClub;
  final String? maleRecord;
  final String? femaleRecord;
  final String? routeMapUrl;

  // v5 Organiser Portal & Results Fields
  final String? flyerUrl;
  final String? extraNotes;
  final String? prizes;
  final String? resultsUrl;
  final String? winnersSummary;
  final String? createdBy;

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
    this.entryMethod = 'Entry on the Day',
    this.entriesOpenDate,
    this.organisingClub,
    this.maleRecord,
    this.femaleRecord,
    this.routeMapUrl,
    this.flyerUrl,
    this.extraNotes,
    this.prizes,
    this.resultsUrl,
    this.winnersSummary,
    this.createdBy,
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
      'entryMethod': entryMethod,
      'entriesOpenDate': entriesOpenDate,
      'organisingClub': organisingClub,
      'maleRecord': maleRecord,
      'femaleRecord': femaleRecord,
      'routeMapUrl': routeMapUrl,
      'flyerUrl': flyerUrl,
      'extraNotes': extraNotes,
      'prizes': prizes,
      'resultsUrl': resultsUrl,
      'winnersSummary': winnersSummary,
      'createdBy': createdBy,
    };
  }

  /// Create a Race from a SQLite row Map
  factory Race.fromMap(Map<String, dynamic> map) {
    final eod = (map['entryOnDay'] as int? ?? 0) == 1;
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
      entryOnDay: eod,
      entryUrl: map['entryUrl'] as String,
      championship: map['championship'] as String?,
      isSavedOffline: (map['isSavedOffline'] as int? ?? 0) == 1,
      isTargetRace: (map['isTargetRace'] as int? ?? 0) == 1,
      entryMethod:
          map['entryMethod'] as String? ??
          (eod ? 'Entry on the Day' : 'Pre-entry'),
      entriesOpenDate: map['entriesOpenDate'] as String?,
      organisingClub: map['organisingClub'] as String?,
      maleRecord: map['maleRecord'] as String?,
      femaleRecord: map['femaleRecord'] as String?,
      routeMapUrl: map['routeMapUrl'] as String?,
      flyerUrl: map['flyerUrl'] as String?,
      extraNotes: map['extraNotes'] as String?,
      prizes: map['prizes'] as String?,
      resultsUrl: map['resultsUrl'] as String?,
      winnersSummary: map['winnersSummary'] as String?,
      createdBy: map['createdBy'] as String?,
    );
  }

  Race copyWith({
    bool? isSavedOffline,
    bool? isTargetRace,
    String? entryMethod,
    String? entriesOpenDate,
    String? organisingClub,
    String? maleRecord,
    String? femaleRecord,
    String? routeMapUrl,
    String? flyerUrl,
    String? extraNotes,
    String? prizes,
    String? resultsUrl,
    String? winnersSummary,
    String? createdBy,
  }) {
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
      entryMethod: entryMethod ?? this.entryMethod,
      entriesOpenDate: entriesOpenDate ?? this.entriesOpenDate,
      organisingClub: organisingClub ?? this.organisingClub,
      maleRecord: maleRecord ?? this.maleRecord,
      femaleRecord: femaleRecord ?? this.femaleRecord,
      routeMapUrl: routeMapUrl ?? this.routeMapUrl,
      flyerUrl: flyerUrl ?? this.flyerUrl,
      extraNotes: extraNotes ?? this.extraNotes,
      prizes: prizes ?? this.prizes,
      resultsUrl: resultsUrl ?? this.resultsUrl,
      winnersSummary: winnersSummary ?? this.winnersSummary,
      createdBy: createdBy ?? this.createdBy,
    );
  }

  /// Returns an empty list so the app relies strictly on live Firestore data
  static List<Race> sampleRaces() {
    return [];
  }
}
