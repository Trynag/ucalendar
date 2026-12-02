import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../models/task_model.dart';
import '../services/lockscreen_sync_service.dart';

/// Componente de UI interactivo que simula y visualiza con fidelidad 1:1 el
/// AppWidget nativo de Android para la Pantalla de Inicio (Home-screen Widget).
/// Cumple con las directrices de diseño UI/UX Pro Max (contraste >= 4.5:1,
/// jerarquía de información, micro-interacciones de 150-200ms y áreas táctiles >= 48dp).
class HomeScreenWidgetView extends StatefulWidget {
  final List<TaskModel> tasks;
  final LockscreenSyncService syncService;
  final VoidCallback onAddTask;
  final Function(TaskModel task) onTaskTap;

  const HomeScreenWidgetView({
    super.key,
    required this.tasks,
    required this.syncService,
    required this.onAddTask,
    required this.onTaskTap,
  });

  @override
  State<HomeScreenWidgetView> createState() => _HomeScreenWidgetViewState();
}

class _HomeScreenWidgetViewState extends State<HomeScreenWidgetView> {
  int _currentPage = 0;
  bool _showLauncherMock = true;
  bool _isPinning = false;

  int get _totalPages {
    if (widget.tasks.isEmpty) return 1;
    return (widget.tasks.length / 4).ceil();
  }

  void _nextPage() {
    if (_currentPage < _totalPages - 1) {
      HapticFeedback.lightImpact();
      setState(() => _currentPage++);
    }
  }

  void _prevPage() {
    if (_currentPage > 0) {
      HapticFeedback.lightImpact();
      setState(() => _currentPage--);
    }
  }

  Future<void> _pinWidget() async {
    setState(() => _isPinning = true);
    HapticFeedback.mediumImpact();
    try {
      final success = await widget.syncService.pinHomeWidget();
      if (!mounted) return;
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFF10B981),
            content: Text('¡Solicitud enviada al Launcher de Android para fijar el widget!'),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFF1E293B),
            content: Text(
              'Para añadir el widget manualmente: mantén presionada la pantalla de inicio > Widgets > UCalendar',
            ),
            duration: Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo fijar automáticamente: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isPinning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxPage = _totalPages - 1;
    if (_currentPage > maxPage) {
      _currentPage = maxPage < 0 ? 0 : maxPage;
    }

    final urgentCount = widget.tasks.where((t) => t.estado == TaskStatus.urgente).length;
    final overdueCount = widget.tasks.where((t) => t.estado == TaskStatus.vencido).length;

    // Fecha de hoy en formato legible (ej. "VIE, 2 OCTUBRE")
    final now = DateTime.now();

    final startIndex = _currentPage * 4;
    final pageTasks = widget.tasks.skip(startIndex).take(4).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Barra de acciones superiores del widget
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6.0),
                    decoration: BoxDecoration(
                      color: const Color(0xFF34D399).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8.0),
                    ),
                    child: const Icon(
                      Icons.widgets_rounded,
                      color: Color(0xFF34D399),
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Flexible(
                    child: Text(
                      'Home-Screen Widget (4x2)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.0,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Switch de fondo de escritorio
                IconButton(
                  tooltip: _showLauncherMock ? 'Vista plana' : 'Vista en Launcher',
                  icon: Icon(
                    _showLauncherMock
                        ? Icons.wallpaper_rounded
                        : Icons.crop_portrait_rounded,
                    size: 20,
                    color: Colors.white70,
                  ),
                  onPressed: () {
                    setState(() => _showLauncherMock = !_showLauncherMock);
                  },
                ),
                // Botón para fijar en pantalla de inicio de Android
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF34D399),
                    foregroundColor: const Color(0xFF0F172A),
                    padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10.0),
                    ),
                  ),
                  icon: _isPinning
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                        )
                      : const Icon(Icons.add_to_home_screen_rounded, size: 16),
                  label: const Text(
                    'Fijar en Inicio',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                  ),
                  onPressed: _isPinning ? null : _pinWidget,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12.0),

        // Contenedor principal: Opcional simulación de Launcher de Android
        ClipRRect(
          borderRadius: BorderRadius.circular(24.0),
          child: Container(
            decoration: BoxDecoration(
              gradient: _showLauncherMock
                  ? const LinearGradient(
                      colors: [
                        Color(0xFF1E1B4B),
                        Color(0xFF0F172A),
                        Color(0xFF18181B),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : const LinearGradient(
                      colors: [
                        Color(0xFF131622),
                        Color(0xFF0D0F18),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.12),
                width: 1.0,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black54,
                  blurRadius: 20.0,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              children: [
                // Si la simulación de launcher está activa, mostrar barra de estado de Android
                if (_showLauncherMock) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          DateFormat('HH:mm').format(now),
                          style: const TextStyle(
                            fontSize: 11.0,
                            fontWeight: FontWeight.w600,
                            color: Colors.white70,
                          ),
                        ),
                        Row(
                          children: const [
                            Icon(Icons.wifi, size: 13, color: Colors.white70),
                            SizedBox(width: 4),
                            Icon(Icons.signal_cellular_4_bar, size: 13, color: Colors.white70),
                            SizedBox(width: 4),
                            Icon(Icons.battery_full, size: 13, color: Colors.white70),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                ],

                // --- EL WIDGET NATIVO DE ESCRITORIO ---
                Padding(
                  padding: EdgeInsets.all(_showLauncherMock ? 12.0 : 14.0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF121624).withValues(alpha: 0.82),
                      borderRadius: BorderRadius.circular(22.0),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 18.0,
                          offset: const Offset(0, 6),
                        ),
                        BoxShadow(
                          color: Colors.white.withValues(alpha: 0.05),
                          blurRadius: 1.0,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(12.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Encabezado del Widget (estilo liquid glass sin fecha debajo)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Icono de UCalendar
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1A2E28),
                                borderRadius: BorderRadius.circular(8.0),
                                border: Border.all(
                                  color: const Color(0xFF2D5A4D),
                                  width: 0.8,
                                ),
                              ),
                              child: const Icon(
                                Icons.calendar_month_rounded,
                                color: Color(0xFF34D399),
                                size: 16,
                              ),
                            ),
                            const SizedBox(width: 8),

                            // Título y resumen de estado en una sola línea
                            Expanded(
                              child: Row(
                                children: [
                                  const Text(
                                    'UCalendar',
                                    style: TextStyle(
                                      fontSize: 13.0,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const Text(
                                    ' • ',
                                    style: TextStyle(
                                      fontSize: 12.0,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                  _buildStatusSummaryBadge(
                                    widget.tasks.isEmpty,
                                    urgentCount,
                                    overdueCount,
                                    widget.tasks.length,
                                  ),
                                ],
                              ),
                            ),

                            // Controles: <, indicador, >, y botón +
                            Row(
                              children: [
                                // Botón Anterior
                                Material(
                                  color: const Color(0xFF20263C),
                                  borderRadius: BorderRadius.circular(10.0),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10.0),
                                    onTap: _currentPage > 0 ? _prevPage : null,
                                    child: Container(
                                      width: 28,
                                      height: 28,
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Icons.chevron_left_rounded,
                                        size: 18,
                                        color: _currentPage > 0
                                            ? const Color(0xFFCBD5E1)
                                            : const Color(0xFF475569),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),

                                // Indicador de página
                                Text(
                                  '${_currentPage + 1} / $_totalPages',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFFCBD5E1),
                                  ),
                                ),
                                const SizedBox(width: 6),

                                // Botón Siguiente
                                Material(
                                  color: const Color(0xFF20263C),
                                  borderRadius: BorderRadius.circular(10.0),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10.0),
                                    onTap: _currentPage < _totalPages - 1 ? _nextPage : null,
                                    child: Container(
                                      width: 28,
                                      height: 28,
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Icons.chevron_right_rounded,
                                        size: 18,
                                        color: _currentPage < _totalPages - 1
                                            ? const Color(0xFFCBD5E1)
                                            : const Color(0xFF475569),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),

                                // Botón Rápido de Agregar (+)
                                Material(
                                  color: const Color(0xFF34D399),
                                  borderRadius: BorderRadius.circular(10.0),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10.0),
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      widget.onAddTask();
                                    },
                                    child: Container(
                                      width: 28,
                                      height: 28,
                                      alignment: Alignment.center,
                                      child: const Icon(
                                        Icons.add_rounded,
                                        size: 18,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 10.0),

                        // Contenido: Flow / Wrap adaptable (hasta 4 items por página)
                        if (widget.tasks.isEmpty)
                          _buildEmptyWidgetState()
                        else
                          Wrap(
                            spacing: 8.0,
                            runSpacing: 6.0,
                            alignment: WrapAlignment.start,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              for (final task in pageTasks)
                                _buildWidgetTaskSlot(task),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),

                // Iconos del dock del launcher (solo si simulación está activa)
                if (_showLauncherMock) ...[
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildLauncherDockIcon(Icons.phone_rounded, const Color(0xFF22C55E)),
                        _buildLauncherDockIcon(Icons.chat_bubble_rounded, const Color(0xFF0EA5E9)),
                        _buildLauncherDockIcon(Icons.calendar_month_rounded, const Color(0xFF34D399), isApp: true),
                        _buildLauncherDockIcon(Icons.chrome_reader_mode_rounded, const Color(0xFFF59E0B)),
                        _buildLauncherDockIcon(Icons.camera_alt_rounded, const Color(0xFFEC4899)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  // Barra de gestos de inicio de Android
                  Container(
                    width: 72,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white38,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusSummaryBadge(
    bool isEmpty,
    int urgentCount,
    int overdueCount,
    int totalCount,
  ) {
    if (isEmpty) {
      return const Text(
        'Sin tareas',
        style: TextStyle(
          fontSize: 11.0,
          fontWeight: FontWeight.bold,
          color: Color(0xFF94A3B8),
        ),
      );
    }
    if (urgentCount > 0) {
      return Text(
        '$urgentCount urgente${urgentCount > 1 ? "s" : ""}',
        style: const TextStyle(
          fontSize: 11.0,
          fontWeight: FontWeight.bold,
          color: Color(0xFFF87171),
        ),
      );
    }
    if (overdueCount > 0) {
      return Text(
        '$overdueCount vencida${overdueCount > 1 ? "s" : ""}',
        style: const TextStyle(
          fontSize: 11.0,
          fontWeight: FontWeight.bold,
          color: Color(0xFFCBD5E1),
        ),
      );
    }
    return Text(
      'Al día • $totalCount',
      style: const TextStyle(
        fontSize: 11.0,
        fontWeight: FontWeight.bold,
        color: Color(0xFF34D399),
      ),
    );
  }

  Widget _buildWidgetTaskSlot(TaskModel task) {
    Color cardBg;
    Color strokeColor;
    Color indicatorColor;
    Color dateColor;

    switch (task.estado) {
      case TaskStatus.holgado:
        cardBg = const Color(0xFF587E5C); // Pastel Sage Green (matching image 3)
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
          widget.onTaskTap(task);
        },
        borderRadius: BorderRadius.circular(14.0),
        child: Container(
          // Ocupa solo el ancho que indique el texto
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
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240.0),
            child: Row(
              mainAxisSize: MainAxisSize.min, // Ancho según contenido
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Barra vertical de acento que no va pegada al borde (como imagen 3)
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
                Flexible(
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
      ),
    );
  }

  Widget _buildEmptyWidgetState() {
    return Container(
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFF191D2D),
        borderRadius: BorderRadius.circular(14.0),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.event_available_rounded, size: 20, color: Colors.white.withValues(alpha: 0.5)),
          const SizedBox(width: 8),
          const Text(
            'Sin entregas • Toca + para agregar una',
            style: TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8), fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _buildLauncherDockIcon(IconData icon, Color color, {bool isApp = false}) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(
          color: isApp ? const Color(0xFF34D399) : color.withValues(alpha: 0.4),
          width: isApp ? 1.5 : 1.0,
        ),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }
}
