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
      version: 5,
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
        entryMethod TEXT NOT NULL DEFAULT 'Pre-Entry Online',
        entriesOpenDate TEXT,
        organisingClub TEXT NOT NULL DEFAULT 'FRA Affiliated Club',
        maleRecord TEXT,
        femaleRecord TEXT,
        routeMapUrl TEXT,
        flyerUrl TEXT,
        extraNotes TEXT,
        prizes TEXT,
        resultsUrl TEXT,
        winnersSummary TEXT,
        createdBy TEXT,
        entryUrl TEXT NOT NULL,
        championship TEXT,
        isSavedOffline INTEGER NOT NULL DEFAULT 0,
        isTargetRace INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE races ADD COLUMN championship TEXT');
      await db.execute(
        'ALTER TABLE races ADD COLUMN isTargetRace INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (oldVersion < 3) {
      await db.execute(
        "ALTER TABLE races ADD COLUMN entryMethod TEXT NOT NULL DEFAULT 'Pre-Entry Online'",
      );
      await db.execute('ALTER TABLE races ADD COLUMN entriesOpenDate TEXT');
      await db.execute(
        "ALTER TABLE races ADD COLUMN organisingClub TEXT NOT NULL DEFAULT 'FRA Affiliated Club'",
      );
      await db.execute('ALTER TABLE races ADD COLUMN maleRecord TEXT');
      await db.execute('ALTER TABLE races ADD COLUMN femaleRecord TEXT');
      await db.execute('ALTER TABLE races ADD COLUMN routeMapUrl TEXT');
    }
    if (oldVersion < 4) {
      const legacySampleIds = [
        'cheviot-goat-ultra-2027',
        'simonside-cairns-2027',
        'windy-gyle-fell-race',
        'high-cup-nick-2027',
        'gisborough-moors-2027',
        'commondale-clart-2027',
        'wasdale-head-show',
      ];
      for (final id in legacySampleIds) {
        await db.delete('races', where: 'id = ?', whereArgs: [id]);
      }
    }
    if (oldVersion < 5) {
      await db.execute('ALTER TABLE races ADD COLUMN flyerUrl TEXT');
      await db.execute('ALTER TABLE races ADD COLUMN extraNotes TEXT');
      await db.execute('ALTER TABLE races ADD COLUMN prizes TEXT');
      await db.execute('ALTER TABLE races ADD COLUMN resultsUrl TEXT');
      await db.execute('ALTER TABLE races ADD COLUMN winnersSummary TEXT');
      await db.execute('ALTER TABLE races ADD COLUMN createdBy TEXT');
    }
  }

  /// Syncs live races from Firebase Firestore while respecting deleted races & local saves
  Future<void> syncFromFirestore() async {
    try {
      final deletedSnap = await FirebaseFirestore.instance
          .collection('deleted_races')
          .get();
      final deletedIds = deletedSnap.docs.map((d) => d.id).toSet();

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
      for (final id in deletedIds) {
        batch.delete('races', where: 'id = ?', whereArgs: [id]);
      }

      for (final doc in snapshot.docs) {
        if (deletedIds.contains(doc.id)) continue;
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
          entryMethod:
              (data['entryMethod'] ??
                      ((data['entryOnDay'] ?? false)
                          ? 'Entry on the Day'
                          : 'Pre-Entry Online'))
                  as String,
          entriesOpenDate: data['entriesOpenDate'] as String?,
          organisingClub:
              (data['organisingClub'] ?? 'FRA Affiliated Club') as String,
          maleRecord: data['maleRecord'] as String?,
          femaleRecord: data['femaleRecord'] as String?,
          routeMapUrl: data['routeMapUrl'] as String?,
          flyerUrl: data['flyerUrl'] as String?,
          extraNotes: data['extraNotes'] as String?,
          prizes: data['prizes'] as String?,
          resultsUrl: data['resultsUrl'] as String?,
          winnersSummary: data['winnersSummary'] as String?,
          createdBy: data['createdBy'] as String?,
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

  /// Admin delete: removes race from local SQLite & Firestore and adds to blocklist
  Future<void> deleteRace(String raceId) async {
    final db = await instance.database;
    await db.delete('races', where: 'id = ?', whereArgs: [raceId]);

    try {
      await FirebaseFirestore.instance.collection('races').doc(raceId).delete();
      await FirebaseFirestore.instance
          .collection('deleted_races')
          .doc(raceId)
          .set({'deletedAt': DateTime.now().toUtc().toIso8601String()});
    } catch (_) {
      // If offline, local delete already succeeded
    }
  }

  Future<void> toggleOfflineSave(String raceId, bool isSaved) async {
    final db = await instance.database;
    await db.update(
      'races',
      {'isSavedOffline': isSaved ? 1 : 0},
      where: 'id = ?',
      whereArgs: [raceId],
    );
  }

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
