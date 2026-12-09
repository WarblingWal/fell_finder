import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

class Race {
  final String id;
  final String name;
  final DateTime date;
  final String county; // e.g., Northumberland, Cumbria, County Durham
  final String fraCategory; // AS, AM, AL, BS, BM, BL, or Trail
  final double distanceKm;
  final int climbMeters;
  final String osGridRef;
  final double latitude;
  final double longitude;
  final bool entryOnDay;
  final String entryUrl;
  final bool isSavedOffline;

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
    this.isSavedOffline = false,
  });

  /// Returns the FRA category pin colour (Aubergine/Rowan for A, Gorse for B, Bracken for C/Trail)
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
      'isSavedOffline': isSavedOffline ? 1 : 0,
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
      isSavedOffline: (map['isSavedOffline'] as int? ?? 0) == 1,
    );
  }

  Race copyWith({bool? isSavedOffline}) {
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
      isSavedOffline: isSavedOffline ?? this.isSavedOffline,
    );
  }

  /// Starter fixtures for North East & Lake District testing
  static List<Race> sampleRaces() {
    return [
      Race(
        id: 'cheviot-goat-ultra',
        name: 'The Cheviot Goat',
        date: DateTime(2026, 12, 12, 6, 0),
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
        id: 'simonside-cairns',
        name: 'Simonside Cairns Fell Race',
        date: DateTime(2026, 12, 20, 11, 0),
        county: 'Northumberland',
        fraCategory: 'BM',
        distanceKm: 17.7,
        climbMeters: 550,
        osGridRef: 'NU 058 016',
        latitude: 55.3084,
        longitude: -1.9102,
        entryOnDay: true,
        entryUrl: 'https://fellrunner.org.uk',
      ),
      Race(
        id: 'roseberry-topping',
        name: 'Roseberry Topping Fell Race',
        date: DateTime(2026, 12, 27, 10, 30),
        county: 'North Yorkshire',
        fraCategory: 'AS',
        distanceKm: 2.4,
        climbMeters: 220,
        osGridRef: 'NZ 572 125',
        latitude: 54.5056,
        longitude: -1.1176,
        entryOnDay: true,
        entryUrl: 'https://fellrunner.org.uk',
      ),
      Race(
        id: 'wasdale-head-show',
        name: 'Wasdale Head Show Fell Race',
        date: DateTime(2027, 1, 10, 13, 0),
        county: 'Cumbria',
        fraCategory: 'AS',
        distanceKm: 3.5,
        climbMeters: 380,
        osGridRef: 'NY 187 087',
        latitude: 54.4678,
        longitude: -3.2571,
        entryOnDay: true,
        entryUrl: 'https://fellrunner.org.uk',
      ),
      Race(
        id: 'high-cup-nick',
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
      ),
    ];
  }
}
