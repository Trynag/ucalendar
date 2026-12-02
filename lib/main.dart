import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'database/db_helper.dart';
import 'models/task_model.dart';
import 'services/lockscreen_service_factory.dart';
import 'services/lockscreen_sync_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es', null);

  final syncService = LockscreenServiceFactory.getService();
  await syncService.init();

  runApp(UCalendarApp(syncService: syncService));
}

class UCalendarApp extends StatelessWidget {
  final LockscreenSyncService syncService;

  const UCalendarApp({super.key, required this.syncService});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UCalendar',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        fontFamily: 'Roboto',

        // ─── Paleta anterior (comentada, no eliminada) ───
        // scaffoldBackgroundColor: const Color(0xFF0F111A),
        // colorScheme: const ColorScheme.dark(
        //   primary: Color(0xFF34D399),
        //   secondary: Color(0xFFF59E0B),
        //   surface: Color(0xFF1E2235),
        // ),

        // ─── Paleta Material 3 Expressive UCalendar ───
        // #351611 → Fondo principal (cacao profundo)
        // #526023 → Secundario (oliva)
        // #E3D37B → Primario (arena)
        scaffoldBackgroundColor: const Color(0xFF351611),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFE3D37B),
          onPrimary: Color(0xFF351611),
          secondary: Color(0xFF526023),
          onSecondary: Color(0xFFE3D37B),
          surface: Color(0xFF3F1E17),
          onSurface: Color(0xFFF7F0E1),
          surfaceContainer: Color(0xFF47251B),
          surfaceContainerHigh: Color(0xFF523024),
        ),
      ),
      home: TaskDashboardScreen(syncService: syncService),
    );
  }
}

class TaskDashboardScreen extends StatefulWidget {
  final LockscreenSyncService syncService;

  const TaskDashboardScreen({super.key, required this.syncService});

  @override
  State<TaskDashboardScreen> createState() => _TaskDashboardScreenState();
}

class _TaskDashboardScreenState extends State<TaskDashboardScreen> {
  final DbHelper _dbHelper = DbHelper();
  List<TaskModel> _tasks = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    widget.syncService.setWidgetActionListener((action, taskId) {
      if (action == 'add_task') {
        _showAddTaskDialog();
      } else if (action == 'view_task' && taskId != null) {
        final found = _tasks.where((t) => t.id == taskId).firstOrNull;
        if (found != null) {
          _showTaskOptions(found);
        }
      }
    });

    // Cargar tareas tras pintar el primer frame para evitar retrasos en el inicio
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadTasks();
      _checkPendingWidgetAction();
    });
  }

  Future<void> _checkPendingWidgetAction() async {
    final pending = await widget.syncService.getPendingWidgetAction();
    if (pending != null && mounted) {
      final action = pending['action'] as String?;
      final taskId = (pending['taskId'] as num?)?.toInt();
      if (action == 'add_task') {
        _showAddTaskDialog();
      } else if (action == 'view_task' && taskId != null) {
        final found = _tasks.where((t) => t.id == taskId).firstOrNull;
        if (found != null) {
          _showTaskOptions(found);
        }
      }
    }
  }

  Future<void> _loadTasks() async {
    final tasks = await _dbHelper.getTasksSortedByProximity();

    if (!mounted) return;

    if (tasks.isEmpty) {
      await _dbHelper.seedMockTasks();
      final seededTasks = await _dbHelper.getTasksSortedByProximity();
      if (!mounted) return;
      setState(() {
        _tasks = seededTasks;
        _isLoading = false;
      });
      _syncToLockscreen(seededTasks);
    } else {
      setState(() {
        _tasks = tasks;
        _isLoading = false;
      });
      _syncToLockscreen(tasks);
    }
  }

  Future<void> _syncToLockscreen(List<TaskModel> tasks) async {
    try {
      await widget.syncService.updateLockscreenTasks(tasks);
    } catch (e) {
      debugPrint('[UCalendar] Error sincronizando con lockscreen: $e');
    }
  }

  Future<void> _stopService() async {
    try {
      await widget.syncService.stopService();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Servicio de pantalla de bloqueo detenido')),
        );
      }
    } catch (e) {
      debugPrint('[UCalendar] Error deteniendo servicio: $e');
    }
  }

  Future<void> _deleteTask(TaskModel task) async {
    if (task.id != null) {
      await _dbHelper.deleteTask(task.id!);
      if (!mounted) return;
      // Actualización optimista: sin releer toda la base de datos.
      setState(() {
        _tasks = _tasks.where((t) => t.id != task.id).toList();
      });
      _syncToLockscreen(_tasks);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Eliminada: "${task.titulo}"')),
      );
    }
  }

  Future<void> _seedDemoData() async {
    setState(() => _isLoading = true);
    await _dbHelper.clearAll();
    await _dbHelper.seedMockTasks();
    final updated = await _dbHelper.getTasksSortedByProximity();
    if (!mounted) return;
    setState(() {
      _tasks = updated;
      _isLoading = false;
    });
    _syncToLockscreen(updated);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Tareas mock cargadas y sincronizadas')),
    );
  }

  /// Saludo según la hora del día.
  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Buenos días';
    if (hour < 19) return 'Buenas tardes';
    return 'Buenas noches';
  }

  /// Inserta una tarea actualizando la lista en memoria de forma optimista
  /// (sin releer toda la base de datos) y sincronizando los widgets en background.
  Future<void> _addTask(TaskModel newTask) async {
    final id = await _dbHelper.insertTask(newTask);
    if (!mounted) return;

    setState(() {
      _tasks = [..._tasks, newTask.copyWith(id: id)]
        ..sort((a, b) => a.fechaEntrega.compareTo(b.fechaEntrega));
    });
    _syncToLockscreen(_tasks);
  }

  Future<void> _showAddTaskDialog() async {
    final titleController = TextEditingController();
    DateTime selectedDate = DateTime.now().add(const Duration(days: 3));
    TimeOfDay selectedTime = const TimeOfDay(hour: 23, minute: 59);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF47251B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28.0)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final deliveryDateTime = DateTime(
              selectedDate.year,
              selectedDate.month,
              selectedDate.day,
              selectedTime.hour,
              selectedTime.minute,
            );
            final previewStatus = TaskModel.calculateEstado(deliveryDateTime);

            return Padding(
              padding: EdgeInsets.only(
                left: 20.0,
                right: 20.0,
                top: 24.0,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24.0,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Nueva Entrega',
                        style: TextStyle(
                          fontSize: 18.0,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFF7F0E1),
                        ),
                      ),
                      // Chip de estado (píldora M3)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12.0,
                          vertical: 6.0,
                        ),
                        decoration: BoxDecoration(
                          color: previewStatus.backgroundColor,
                          borderRadius: BorderRadius.circular(999.0),
                          border: Border.all(
                            color: previewStatus.indicatorColor.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          previewStatus.label,
                          style: TextStyle(
                            fontSize: 12.0,
                            fontWeight: FontWeight.w600,
                            color: previewStatus.indicatorColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16.0),
                  TextField(
                    controller: titleController,
                    autofocus: true,
                    style: const TextStyle(color: Color(0xFFF7F0E1)),
                    decoration: InputDecoration(
                      labelText: 'Título de la Entrega',
                      labelStyle: const TextStyle(color: Color(0xFFF7F0E1)),
                      hintText: 'Ej. Proyecto Final de Base de Datos',
                      hintStyle: TextStyle(color: const Color(0xFFF7F0E1).withValues(alpha: 0.4)),
                      filled: true,
                      fillColor: const Color(0xFF351611),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16.0),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14.0),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.calendar_today, size: 16),
                          label: Text(
                            DateFormat('d MMM yyyy', 'es').format(selectedDate),
                            style: const TextStyle(fontSize: 13),
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: selectedDate,
                              firstDate: DateTime.now().subtract(const Duration(days: 365)),
                              lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
                            );
                            if (picked != null) {
                              setModalState(() => selectedDate = picked);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10.0),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.access_time, size: 16),
                          label: Text(
                            '${selectedTime.hour.toString().padLeft(2, '0')}:${selectedTime.minute.toString().padLeft(2, '0')}',
                            style: const TextStyle(fontSize: 13),
                          ),
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: context,
                              initialTime: selectedTime,
                            );
                            if (picked != null) {
                              setModalState(() => selectedTime = picked);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20.0),
                  // CTA en píldora (radio 999) con easing enfatizado M3
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFE3D37B),
                      foregroundColor: const Color(0xFF351611),
                      padding: const EdgeInsets.symmetric(vertical: 16.0),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    onPressed: () {
                      final title = titleController.text.trim();
                      if (title.isEmpty) return;

                      final newTask = TaskModel(
                        titulo: title,
                        fechaEntrega: deliveryDateTime,
                      );

                      // Cerrar el modal ANTES de cualquier I/O para respuesta instantánea.
                      if (ctx.mounted) Navigator.pop(ctx);

                      // Persistir y sincronizar en background sin bloquear la UI.
                      _addTask(newTask);
                    },
                    child: const Text('Guardar Entrega'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadTasks,
              color: const Color(0xFFE3D37B),
              backgroundColor: const Color(0xFF47251B),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // ─── Header con blur estilo iPhone ───
                  SliverAppBar(
                    pinned: true,
                    backgroundColor: Colors.transparent,
                    elevation: 0,
                    scrolledUnderElevation: 0,
                    title: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6.0),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE3D37B).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8.0),
                          ),
                          child: const Icon(
                            Icons.calendar_month_rounded,
                            color: Color(0xFFE3D37B),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'UCalendar',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5,
                            color: Color(0xFFF7F0E1),
                          ),
                        ),
                      ],
                    ),
                    actions: [
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert, color: Color(0xFFF7F0E1)),
                        onSelected: (value) async {
                          if (value == 'daily_check') {
                            final messenger = ScaffoldMessenger.of(context);
                            final urgentCount = await widget.syncService.triggerDailyCheck(force: true);
                            if (!mounted) return;
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  urgentCount > 0
                                      ? 'Revisión diaria ejecutada: $urgentCount urgente(s) notificado(s)'
                                      : 'Revisión diaria ejecutada: sin entregas urgentes',
                                ),
                              ),
                            );
                          }
                          if (value == 'seed') _seedDemoData();
                          if (value == 'stop') _stopService();
                          if (value == 'clear') {
                            _dbHelper.clearAll().then((_) {
                              setState(() => _tasks = []);
                              _syncToLockscreen([]);
                            });
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'daily_check',
                            child: Row(
                              children: [
                                Icon(Icons.notifications_active_outlined, size: 18, color: Color(0xFFE3D37B)),
                                SizedBox(width: 8),
                                Text('Probar Revisión Diaria y Alerta'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'seed',
                            child: Row(
                              children: [
                                Icon(Icons.refresh, size: 18),
                                SizedBox(width: 8),
                                Text('Recargar Tareas Mock'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'stop',
                            child: Row(
                              children: [
                                Icon(Icons.stop_circle_outlined, size: 18),
                                SizedBox(width: 8),
                                Text('Detener Foreground Service'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'clear',
                            child: Row(
                              children: [
                                Icon(Icons.delete_outline, size: 18, color: Color(0xFFE3D37B)),
                                SizedBox(width: 8),
                                Text('Eliminar Todas'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                    flexibleSpace: ClipRect(
                      // Blur tipo iOS: el contenido hace scroll por detrás del header
                      // y se desenfoca a través de la barra translúcida.
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 18.0, sigmaY: 18.0),
                        child: Container(
                          color: const Color(0xFF351611).withValues(alpha: 0.55),
                        ),
                      ),
                    ),
                  ),

                  // ─── Saludo según la hora ───
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24.0, 24.0, 24.0, 16.0),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$_greeting, Piloso',
                            style: const TextStyle(
                              fontSize: 32.0,
                              fontWeight: FontWeight.bold,
                              letterSpacing: -1.0,
                              color: Color(0xFFF7F0E1),
                            ),
                          ),
                          const SizedBox(height: 6.0),
                          Text(
                            'Así van tus entregas.',
                            style: TextStyle(
                              fontSize: 16.0,
                              color: const Color(0xFFF7F0E1).withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ─── Card con la lista de entregas ───
                  if (_tasks.isEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 120.0),
                      sliver: SliverToBoxAdapter(
                        child: _buildTasksCard(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 40.0),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.inbox_outlined,
                                  size: 48,
                                  color: const Color(0xFFE3D37B).withValues(alpha: 0.5),
                                ),
                                const SizedBox(height: 12.0),
                                const Text('No hay entregas pendientes'),
                                const SizedBox(height: 16.0),
                                FilledButton.tonal(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF526023),
                                    foregroundColor: const Color(0xFFE3D37B),
                                    shape: const StadiumBorder(),
                                  ),
                                  onPressed: _seedDemoData,
                                  child: const Text('Cargar Ejemplos'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 120.0),
                      sliver: SliverToBoxAdapter(
                        child: _buildTasksCard(
                          // Grid responsivo: las columnas se calculan según el
                          // ancho disponible (maxCrossAxisExtent), adaptándose
                          // a teléfonos, tablets y pantallas más grandes.
                          child: GridView.builder(
                            shrinkWrap: true,
                            padding: EdgeInsets.zero,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 240.0,
                              mainAxisSpacing: 4.0,
                              crossAxisSpacing: 8.0,
                              mainAxisExtent: 46.0,
                            ),
                            itemCount: _tasks.length,
                            itemBuilder: (context, index) =>
                                _buildTaskItem(_tasks[index]),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
      // ─── FAB galleta de 7 lados con menú expandible ───
      floatingActionButton: _CookieFabMenu(
        onAdd: _showAddTaskDialog,
        // "Borrar" se mantiene sin funcionalidad por el momento.
        onDelete: () {},
      ),
    );
  }

  /// Contenedor tipo Card M3 (radio 28) que envuelve la lista de entregas.
  Widget _buildTasksCard({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: const Color(0xFF47251B),
        borderRadius: BorderRadius.circular(28.0),
        // Elevación tonal M3: sombra ambiental suave, sin bordes duros.
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 24.0,
            offset: const Offset(0, 8.0),
          ),
        ],
      ),
      child: child,
    );
  }

  /// Item de entrega con el mismo estilo de las tarjetas del widget nativo
  /// (colores pastel por estado, barra indicadora, título y fecha con icono).
  /// Responsive: llena el 100% de su celda del grid; el título crece con el
  /// espacio disponible y solo muestra elipsis al agotarse el ancho.
  Widget _buildTaskItem(TaskModel task) {
    Color cardBg;
    Color strokeColor;
    Color indicatorColor;
    Color dateColor;

    switch (task.estado) {
      case TaskStatus.holgado:
        cardBg = const Color(0xFF587E5C); // Pastel Sage Green
        strokeColor = const Color(0xFF6D9972);
        indicatorColor = const Color(0xFFA9DEAF); // Pastel Mint
        dateColor = const Color(0xFFD8ECD9);
        break;
      case TaskStatus.medio:
        cardBg = const Color(0xFF82663F); // Pastel Amber / Warm Caramel
        strokeColor = const Color(0xFF9C7D52);
        indicatorColor = const Color(0xFFF7D48E); // Pastel Warm Gold
        dateColor = const Color(0xFFF5EBD7);
        break;
      case TaskStatus.urgente:
        cardBg = const Color(0xFF844550); // Pastel Dusty Rose / Berry
        strokeColor = const Color(0xFF9E5966);
        indicatorColor = const Color(0xFFFBAAB6); // Pastel Soft Rose
        dateColor = const Color(0xFFFCE6EA);
        break;
      case TaskStatus.vencido:
        cardBg = const Color(0xFF525E73); // Pastel Muted Slate
        strokeColor = const Color(0xFF6D7A94);
        indicatorColor = const Color(0xFFB8C5E0); // Pastel Sky Slate
        dateColor = const Color(0xFFE5EBF5);
        break;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          _showTaskOptions(task);
        },
        borderRadius: BorderRadius.circular(14.0),
        child: Container(
          padding: const EdgeInsets.only(
            left: 10.0,
            right: 14.0,
            top: 6.5,
            bottom: 6.5,
          ),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14.0),
            border: Border.all(color: strokeColor, width: 1.0),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 4.0,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          // Row expansivo: llena el ancho de la celda (sin huecos laterales);
          // el título se expande y la fecha queda anclada a la derecha.
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Barra vertical de acento
              Container(
                width: 3.5,
                height: 24.0,
                decoration: BoxDecoration(
                  color: indicatorColor,
                  borderRadius: BorderRadius.circular(4.0),
                ),
              ),
              const SizedBox(width: 9.0),

              // Contenido: Título, Icono de calendario, Fecha y Hora
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2.0),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.calendar_month_rounded,
                          size: 10.5,
                          color: dateColor.withValues(alpha: 0.85),
                        ),
                        const SizedBox(width: 4.0),
                        Flexible(
                          child: Text(
                            task.formattedDateTime,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w500,
                              color: dateColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTaskOptions(TaskModel task) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF47251B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 4,
                      height: 24,
                      decoration: BoxDecoration(
                        color: task.estado.indicatorColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        task.titulo,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFF7F0E1),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Fecha de Entrega: ${task.formattedDateTime}',
                  style: TextStyle(color: const Color(0xFFF7F0E1).withValues(alpha: 0.7)),
                ),
                Text(
                  'Estado: ${task.estado.label}',
                  style: TextStyle(color: task.estado.indicatorColor),
                ),
                const SizedBox(height: 20),
                ListTile(
                  shape: const StadiumBorder(),
                  leading: const Icon(Icons.delete_outline, color: Color(0xFFE3D37B)),
                  title: const Text('Eliminar Entrega', style: TextStyle(color: Color(0xFFE3D37B))),
                  onTap: () {
                    Navigator.pop(ctx);
                    _deleteTask(task);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Menú FAB Material 3 Expressive:
/// una "galleta" de 7 lados que gira y se redondea hasta volverse un círculo,
/// desplegando las opciones "Agregar" y "Borrar".
///
/// Easing enfatizado M3: Cubic(0.2, 0, 0, 1).
/// Respeta `MediaQuery.disableAnimations` (accesibilidad: reduced motion).
class _CookieFabMenu extends StatefulWidget {
  final VoidCallback onAdd;
  final VoidCallback onDelete;

  const _CookieFabMenu({required this.onAdd, required this.onDelete});

  @override
  State<_CookieFabMenu> createState() => _CookieFabMenuState();
}

class _CookieFabMenuState extends State<_CookieFabMenu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
    reverseDuration: const Duration(milliseconds: 400),
  );

  // Easing enfatizado Material 3 Expressive.
  static const Curve _emphasized = Cubic(0.2, 0.0, 0.0, 1.0);

  bool get _expanded => _controller.isCompleted || _controller.isAnimating && _controller.value > 0.5;

  void _toggle() {
    HapticFeedback.mediumImpact();
    if (_controller.status == AnimationStatus.completed ||
        _controller.status == AnimationStatus.forward) {
      _controller.reverse();
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Accesibilidad: si el sistema pide reducir motion, saltar el giro.
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = reduceMotion
            ? (_controller.value > 0.5 ? 1.0 : 0.0)
            : _emphasized.transform(_controller.value);
        final optionsVisible = t > 0.55;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // ─── Opciones desplegadas sobre el FAB ───
            _MenuOption(
              icon: Icons.add,
              label: 'Agregar',
              visible: optionsVisible,
              background: const Color(0xFFE3D37B),
              foreground: const Color(0xFF351611),
              onTap: () {
                _controller.reverse();
                widget.onAdd();
              },
            ),
            const SizedBox(height: 10.0),
            _MenuOption(
              icon: Icons.delete_outline,
              label: 'Borrar',
              visible: optionsVisible,
              background: const Color(0xFF526023),
              foreground: const Color(0xFFE3D37B),
              // Sin funcionalidad por el momento.
              onTap: () {
                _controller.reverse();
                widget.onDelete();
              },
            ),
            const SizedBox(height: 12.0),
            // ─── FAB: galleta de 7 lados (M3 Expressive) → círculo ───
            Semantics(
              button: true,
              label: _expanded ? 'Cerrar menú de entregas' : 'Agregar entrega',
              child: GestureDetector(
                onTap: _toggle,
                child: SizedBox(
                  width: 72.0,
                  height: 72.0,
                  child: Center(
                    child: Container(
                      width: 60.0,
                      height: 60.0,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          // Sombra ambiental suave (M3: sin sombras duras)
                          BoxShadow(
                            color: Colors.black38,
                            blurRadius: 14.0,
                            offset: Offset(0, 5.0),
                          ),
                        ],
                      ),
                      child: Transform.rotate(
                        // Giro completo mientras la galleta se vuelve círculo.
                        angle: t * 2 * math.pi,
                        child: CustomPaint(
                          painter: _Cookie7Painter(
                            morph: t,
                            color: const Color(0xFFE3D37B),
                          ),
                          child: Center(
                            child: Transform.rotate(
                              // "+" rota 45° hasta convertirse en "×" al abrir.
                              angle: t * math.pi / 4,
                              child: Icon(
                                Icons.add,
                                size: 30.0,
                                color: const Color(0xFF351611).withValues(alpha: 0.9),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Opción en píldora (radio 999) del menú del FAB.
class _MenuOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool visible;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  const _MenuOption({
    required this.icon,
    required this.label,
    required this.visible,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 180),
        curve: const Cubic(0.2, 0.0, 0.0, 1.0),
        child: AnimatedScale(
          scale: visible ? 1.0 : 0.6,
          duration: const Duration(milliseconds: 220),
          curve: const Cubic(0.2, 0.0, 0.0, 1.0),
          child: Material(
            color: background,
            borderRadius: BorderRadius.circular(999.0),
            elevation: 6.0,
            shadowColor: Colors.black45,
            child: InkWell(
              borderRadius: BorderRadius.circular(999.0),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 12.0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18.0, color: foreground),
                    const SizedBox(width: 8.0),
                    Text(
                      label,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14.0,
                        color: foreground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Réplica fiel de la forma oficial "Cookie 7-sided" de Material 3 Expressive
/// (androidx.compose.material3.MaterialShapes.Cookie7Sided), definida como:
///
///   RoundedPolygon.star(numVerticesPerRadius = 7, innerRadius = .75f,
///                       rounding = CornerRounding(.5f)).transformed(rotateNeg90)
///
/// Se implementa el algoritmo de esquinas de androidx.graphics.shapes con
/// smoothing = 0: cada esquina se sustituye por un arco circular tangente a
/// ambas aristas (corte = r·(1+cosφ)/sinφ, escalado cuando las esquinas
/// vecinas compiten por la misma arista). El resultado se precomputa como
/// tabla radial r(θ) para poder morfear a círculo de forma continua.
class _M3Cookie7 {
  static const double _innerRatio = 0.75; // innerRadius = .75f
  static const double _rounding = 0.5; // cornerRound50
  static const int _lobes = 14; // 7 vértices externos + 7 internos
  static const int _tableSize = 720;

  static Float32List? _radiiCache;
  static double _angle0Cache = 0;

  /// Tabla radial de la galleta (radio en unidades del circunradio),
  /// indexada por ángulo desde el primer punto de la silueta.
  static Float32List radii() {
    final cached = _radiiCache;
    if (cached != null) return cached;

    // 1. Vértices de la estrella (circunradio = 1, punta hacia arriba).
    final pts = List<Offset>.generate(_lobes, (k) {
      final angle = -math.pi / 2 + k * 2 * math.pi / _lobes;
      final r = k.isEven ? 1.0 : _innerRatio;
      return Offset(math.cos(angle) * r, math.sin(angle) * r);
    });

    // 2. Corte esperado por esquina: r·(1+cosφ)/sinφ (= r/tan(φ/2)).
    final cuts = List<double>.filled(_lobes, 0);
    final dirs = List<List<Offset>>.filled(_lobes, const []);
    for (var i = 0; i < _lobes; i++) {
      final p = pts[i];
      final v1 = pts[(i + _lobes - 1) % _lobes] - p;
      final v2 = pts[(i + 1) % _lobes] - p;
      final l1 = v1.distance, l2 = v2.distance;
      final d1 = l1 > 0 ? v1 / l1 : Offset.zero;
      final d2 = l2 > 0 ? v2 / l2 : Offset.zero;
      dirs[i] = [d1, d2];
      final cosA = (d1.dx * d2.dx + d1.dy * d2.dy).clamp(-1.0, 1.0);
      final sinA = math.sqrt(1 - cosA * cosA);
      cuts[i] = sinA > 1e-3 ? _rounding * (cosA + 1) / sinA : 0.0;
    }

    // 3. Si dos esquinas contiguas compiten por la misma arista, escalar
    //    los cortes proporcionalmente (androidx, smoothing = 0).
    final edgeRatio = List<double>.filled(_lobes, 1.0);
    for (var j = 0; j < _lobes; j++) {
      final edge = pts[(j + 1) % _lobes] - pts[j];
      final sum = cuts[j] + cuts[(j + 1) % _lobes];
      if (sum > edge.distance && sum > 0) edgeRatio[j] = edge.distance / sum;
    }
    final allowedA = List<double>.filled(_lobes, 0); // lado arista (i-1, i)
    final allowedB = List<double>.filled(_lobes, 0); // lado arista (i, i+1)
    for (var i = 0; i < _lobes; i++) {
      allowedA[i] = cuts[i] * edgeRatio[(i + _lobes - 1) % _lobes];
      allowedB[i] = cuts[i] * edgeRatio[i];
    }

    // 4. Arco circular tangente por esquina (androidx getCubics con
    //    smoothing = 0 degenera en un arco circular puro).
    final arcStart = List<Offset>.filled(_lobes, Offset.zero);
    final arcEnd = List<Offset>.filled(_lobes, Offset.zero);
    final arcCenter = List<Offset>.filled(_lobes, Offset.zero);
    final arcRadius = List<double>.filled(_lobes, 0);
    for (var i = 0; i < _lobes; i++) {
      final p = pts[i];
      final d1 = dirs[i][0], d2 = dirs[i][1];
      final actualCut = math.min(math.min(allowedA[i], allowedB[i]), cuts[i]);
      if (actualCut < 1e-6) {
        arcStart[i] = arcEnd[i] = arcCenter[i] = p;
        continue;
      }
      // androidx: escala el radio si el corte se redujo.
      final actualR = _rounding * actualCut / cuts[i];
      final bis = Offset((d1.dx + d2.dx) / 2, (d1.dy + d2.dy) / 2);
      final bisDir = bis.distance > 0 ? bis / bis.distance : Offset.zero;
      final centerDist = math.sqrt(actualR * actualR + actualCut * actualCut);
      arcCenter[i] = p + bisDir * centerDist;
      arcStart[i] = p + d1 * actualCut;
      arcEnd[i] = p + d2 * actualCut;
      arcRadius[i] = actualR;
    }

    // 5. Ensamblar la silueta en orden: arco de esquina + arista recta.
    final pathPts = <Offset>[];
    for (var i = 0; i < _lobes; i++) {
      final c = arcCenter[i];
      final r = arcRadius[i];
      if (r < 1e-6) {
        pathPts.add(arcStart[i]);
      } else {
        final a0 = math.atan2(arcStart[i].dy - c.dy, arcStart[i].dx - c.dx);
        final a1 = math.atan2(arcEnd[i].dy - c.dy, arcEnd[i].dx - c.dx);
        // Arco menor: el filete siempre gira menos de 180°.
        var sweep = a1 - a0;
        while (sweep > math.pi) {
          sweep -= 2 * math.pi;
        }
        while (sweep < -math.pi) {
          sweep += 2 * math.pi;
        }
        const arcSteps = 12;
        for (var s = 0; s <= arcSteps; s++) {
          final a = a0 + sweep * s / arcSteps;
          pathPts.add(c + Offset(math.cos(a) * r, math.sin(a) * r));
        }
      }
      // Arista recta hacia la siguiente esquina.
      pathPts.add(arcEnd[i]);
      pathPts.add(arcStart[(i + 1) % _lobes]);
    }

    // 6. Tabla radial: ángulos monótonos desde el primer punto.
    final n = pathPts.length;
    final angles = List<double>.filled(n, 0);
    angles[0] = math.atan2(pathPts[0].dy, pathPts[0].dx);
    for (var i = 1; i < n; i++) {
      var a = math.atan2(pathPts[i].dy, pathPts[i].dx);
      while (a < angles[i - 1] - math.pi) {
        a += 2 * math.pi;
      }
      while (a > angles[i - 1] + math.pi) {
        a -= 2 * math.pi;
      }
      angles[i] = a;
    }
    final span = angles[n - 1] - angles[0];
    _angle0Cache = angles[0];

    final radii = Float32List(_tableSize);
    var cursor = 0;
    for (var j = 0; j < _tableSize; j++) {
      final theta = angles[0] + span * j / (_tableSize - 1);
      while (cursor < n - 2 && angles[cursor + 1] < theta) {
        cursor++;
      }
      final p0 = pathPts[cursor], p1 = pathPts[cursor + 1];
      final a0 = angles[cursor], a1 = angles[cursor + 1];
      final t = a1 > a0 ? (theta - a0) / (a1 - a0) : 0.0;
      radii[j] = p0.distance + (p1.distance - p0.distance) * t.clamp(0.0, 1.0);
    }

    // 7. Normalizar como hace androidx con `normalized()`: la forma toca
    //    los límites de su caja (los lóbulos alcanzan el circunradio).
    var maxR = 0.0;
    for (final r in radii) {
      if (r > maxR) maxR = r;
    }
    if (maxR > 0) {
      for (var j = 0; j < _tableSize; j++) {
        radii[j] = radii[j] / maxR;
      }
    }

    _radiiCache = radii;
    return radii;
  }

  /// Ángulo de la primera muestra de la tabla.
  static double get tableAngle0 {
    radii();
    return _angle0Cache;
  }
}

/// Painter del FAB: dibuja la Cookie7 oficial de M3 Expressive y la interpola
/// radialmente hacia un círculo conforme [morph] va de 0 (galleta) a 1 (círculo).
class _Cookie7Painter extends CustomPainter {
  final double morph;
  final Color color;

  _Cookie7Painter({required this.morph, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final table = _M3Cookie7.radii();
    final angle0 = _M3Cookie7.tableAngle0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    final path = Path();
    const steps = 252;
    for (var i = 0; i <= steps; i++) {
      final theta = -math.pi / 2 + i * 2 * math.pi / steps;
      // Radio base de la galleta desde la tabla precomputada.
      final rel =
          ((theta - angle0) % (2 * math.pi)) / (2 * math.pi) * (_M3Cookie7._tableSize - 1);
      final i0 = rel.floor();
      final frac = rel - i0;
      final rCookie =
          lerpDouble(table[i0], table[(i0 + 1) % _M3Cookie7._tableSize], frac)! * radius;
      // Morphing galleta → círculo (interpolación radial continua).
      final r = lerpDouble(rCookie, radius, morph)!;

      final point = center + Offset(math.cos(theta) * r, math.sin(theta) * r);
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();

    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Cookie7Painter oldDelegate) =>
      oldDelegate.morph != morph || oldDelegate.color != color;
}
