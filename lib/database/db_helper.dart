import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/task_model.dart';

/// Helper singleton para la gestión de la base de datos SQLite de UCalendar.
class DbHelper {
  static final DbHelper _instance = DbHelper._internal();
  factory DbHelper() => _instance;
  DbHelper._internal();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final databasesPath = await getDatabasesPath();
    final path = join(databasesPath, 'ucalendar.db');

    return await openDatabase(
      path,
      version: 1,
      onCreate: _onCreate,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE tareas (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        titulo TEXT NOT NULL,
        fecha_entrega TEXT NOT NULL,
        estado INTEGER NOT NULL CHECK (estado BETWEEN 1 AND 4)
      )
    ''');
  }

  /// Inserta una nueva tarea, recalculando y validando el estado antes de persistir.
  Future<int> insertTask(TaskModel task) async {
    final db = await database;
    final validatedTask = task.withRecalculatedEstado();
    return await db.insert('tareas', validatedTask.toMap());
  }

  /// Actualiza una tarea existente recalculando el estado.
  Future<int> updateTask(TaskModel task) async {
    final db = await database;
    final validatedTask = task.withRecalculatedEstado();
    return await db.update(
      'tareas',
      validatedTask.toMap(),
      where: 'id = ?',
      whereArgs: [task.id],
    );
  }

  /// Elimina una tarea por su ID.
  Future<int> deleteTask(int id) async {
    final db = await database;
    return await db.delete(
      'tareas',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Obtiene todas las tareas ordenadas por proximidad de entrega (fecha_entrega ASC).
  /// Los estados se recalculan dinámicamente con la fecha/hora actual de la consulta.
  Future<List<TaskModel>> getTasksSortedByProximity() async {
    final db = await database;
    final result = await db.query(
      'tareas',
      orderBy: 'fecha_entrega ASC',
    );

    return result.map((map) {
      final task = TaskModel.fromMap(map);
      // Recalcular dinámicamente el estado en tiempo de ejecución
      return task.withRecalculatedEstado();
    }).toList();
  }

  /// Obtiene todas las tareas sin alterar el estado guardado.
  Future<List<TaskModel>> getAllTasks() async {
    final db = await database;
    final result = await db.query('tareas');
    return result.map((map) => TaskModel.fromMap(map)).toList();
  }

  /// Limpia todas las tareas para reiniciar datos de prueba.
  Future<void> clearAll() async {
    final db = await database;
    await db.delete('tareas');
  }

  /// Inserta un conjunto de tareas mock representativas de los 4 estados para pruebas inmediatas.
  Future<void> seedMockTasks() async {
    final now = DateTime.now();
    final mockTasks = [
      // Estado 3: Urgente (< 7 días)
      TaskModel(
        titulo: 'Entrega Proyecto Final Flutter',
        fechaEntrega: now.add(const Duration(days: 2, hours: 4)),
      ),
      // Estado 3: Urgente (< 7 días)
      TaskModel(
        titulo: 'Examen Parcial de Sistemas',
        fechaEntrega: now.add(const Duration(days: 4, hours: 2)),
      ),
      // Estado 2: Medio (7 a 14 días)
      TaskModel(
        titulo: 'Laboratorio de Algoritmos II',
        fechaEntrega: now.add(const Duration(days: 8, hours: 6)),
      ),
      // Estado 2: Medio (7 a 14 días)
      TaskModel(
        titulo: 'Informe de Arquitectura de Redes',
        fechaEntrega: now.add(const Duration(days: 12, hours: 1)),
      ),
      // Estado 1: Holgado (> 14 días)
      TaskModel(
        titulo: 'Tesis: Primer Avance Metodología',
        fechaEntrega: now.add(const Duration(days: 20, hours: 3)),
      ),
      // Estado 1: Holgado (> 14 días)
      TaskModel(
        titulo: 'Ensayo Ética Profesional',
        fechaEntrega: now.add(const Duration(days: 30)),
      ),
      // Estado 4: Vencido (< now)
      TaskModel(
        titulo: 'Control de Lectura Cap. 3',
        fechaEntrega: now.subtract(const Duration(days: 1, hours: 5)),
      ),
    ];

    final db = await database;
    // Transacción única: evita 7 transacciones individuales (7 fsync a disco).
    await db.transaction((txn) async {
      for (final task in mockTasks) {
        await txn.insert('tareas', task.withRecalculatedEstado().toMap());
      }
    });
  }
}
