import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/race.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('fell_finder.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 2,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE races (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        date TEXT NOT NULL,
        county TEXT NOT NULL,
        fraCategory TEXT NOT NULL,
        distanceKm REAL NOT NULL,
        climbMeters INTEGER NOT NULL,
        osGridRef TEXT NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        entryOnDay INTEGER NOT NULL,
        entryUrl TEXT NOT NULL,
        championship TEXT,
        isSavedOffline INTEGER NOT NULL DEFAULT 0,
        isTargetRace INTEGER NOT NULL DEFAULT 0
      )
    ''');

    for (final race in Race.sampleRaces()) {
      await db.insert('races', race.toMap());
    }
  }

  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE races ADD COLUMN championship TEXT');
      await db.execute(
        'ALTER TABLE races ADD COLUMN isTargetRace INTEGER NOT NULL DEFAULT 0',
      );
      // Refresh starter fixtures so championship badges appear immediately
      for (final race in Race.sampleRaces()) {
        await db.insert(
          'races',
          race.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }
  }

  /// Syncs live races from Firebase Firestore while preserving local Offline Packs & Season Planner stars
  Future<void> syncFromFirestore() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('races')
          .get();
      if (snapshot.docs.isEmpty) return;

      final db = await instance.database;
      final existing = await getAllRaces();
      final savedIds = existing
          .where((r) => r.isSavedOffline)
          .map((r) => r.id)
          .toSet();
      final targetIds = existing
          .where((r) => r.isTargetRace)
          .map((r) => r.id)
          .toSet();

      final batch = db.batch();
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final race = Race(
          id: doc.id,
          name: (data['name'] ?? '') as String,
          date: DateTime.parse(data['date'] as String),
          county: (data['county'] ?? 'UK') as String,
          fraCategory: (data['fraCategory'] ?? 'Trail') as String,
          distanceKm: ((data['distanceKm'] ?? 0) as num).toDouble(),
          climbMeters: ((data['climbMeters'] ?? 0) as num).toInt(),
          osGridRef: (data['osGridRef'] ?? '') as String,
          latitude: ((data['latitude'] ?? 0) as num).toDouble(),
          longitude: ((data['longitude'] ?? 0) as num).toDouble(),
          entryOnDay: (data['entryOnDay'] ?? false) as bool,
          entryUrl: (data['entryUrl'] ?? '') as String,
          championship: data['championship'] as String?,
          isSavedOffline: savedIds.contains(doc.id),
          isTargetRace: targetIds.contains(doc.id),
        );
        batch.insert(
          'races',
          race.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    } catch (_) {
      // Offline on the fells — silently fall back to local SQLite
    }
  }

  /// Fetch all races ordered chronologically
  Future<List<Race>> getAllRaces() async {
    final db = await instance.database;
    final maps = await db.query('races', orderBy: 'date ASC');
    return maps.map((map) => Race.fromMap(map)).toList();
  }

  /// Toggle whether a race is saved in the runner's Offline Pack
  Future<void> toggleOfflineSave(String raceId, bool isSaved) async {
    final db = await instance.database;
    await db.update(
      'races',
      {'isSavedOffline': isSaved ? 1 : 0},
      where: 'id = ?',
      whereArgs: [raceId],
    );
  }

  /// Toggle whether a race is added to the runner's Season Planner
  Future<void> toggleTargetRace(String raceId, bool isTarget) async {
    final db = await instance.database;
    await db.update(
      'races',
      {'isTargetRace': isTarget ? 1 : 0},
      where: 'id = ?',
      whereArgs: [raceId],
    );
  }
}
