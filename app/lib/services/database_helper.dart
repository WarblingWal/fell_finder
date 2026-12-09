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

    return await openDatabase(path, version: 1, onCreate: _createDB);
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
        isSavedOffline INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // Seed with starter North East & Cumbria races on first launch
    for (final race in Race.sampleRaces()) {
      await db.insert('races', race.toMap());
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
}
