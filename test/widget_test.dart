import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ucalendar/models/task_model.dart';
import 'package:ucalendar/services/lockscreen_service_factory.dart';
import 'package:ucalendar/widgets/home_screen_widget_view.dart';
import 'package:ucalendar/widgets/lockscreen_task_card.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es', null);
  });

  group('TaskModel & Business Rules Tests', () {
    final now = DateTime(2026, 10, 2, 12, 0, 0);

    test('Estado 4: Vencido cuando fechaEntrega es anterior a now()', () {
      final pastDate = now.subtract(const Duration(hours: 1));
      final status = TaskModel.calculateEstado(pastDate, now);
      expect(status, TaskStatus.vencido);
      expect(status.value, 4);
    });

    test('Estado 3: Urgente / Crítico cuando diasRestantes >= 0 y < 7', () {
      final urgentDate1 = now.add(const Duration(hours: 6));
      final urgentDate2 = now.add(const Duration(days: 6, hours: 23));

      expect(TaskModel.calculateEstado(urgentDate1, now), TaskStatus.urgente);
      expect(TaskModel.calculateEstado(urgentDate2, now), TaskStatus.urgente);
      expect(TaskStatus.urgente.value, 3);
    });

    test('Estado 2: Plazo medio cuando diasRestantes >= 7 y <= 14', () {
      final mediumDate1 = now.add(const Duration(days: 7, hours: 1));
      final mediumDate2 = now.add(const Duration(days: 14, hours: 23));

      expect(TaskModel.calculateEstado(mediumDate1, now), TaskStatus.medio);
      expect(TaskModel.calculateEstado(mediumDate2, now), TaskStatus.medio);
      expect(TaskStatus.medio.value, 2);
    });

    test('Estado 1: Plazo holgado cuando diasRestantes > 14', () {
      final relaxedDate = now.add(const Duration(days: 15));
      final status = TaskModel.calculateEstado(relaxedDate, now);

      expect(status, TaskStatus.holgado);
      expect(status.value, 1);
    });

    test('Mapeo toMap y fromMap persistencia SQLite', () {
      final task = TaskModel(
        id: 10,
        titulo: 'Proyecto SQLite',
        fechaEntrega: now.add(const Duration(days: 10)),
      );

      final map = task.toMap();
      expect(map['id'], 10);
      expect(map['titulo'], 'Proyecto SQLite');
      expect(map['estado'], 2); // Medio

      final reconstructed = TaskModel.fromMap(map);
      expect(reconstructed.id, 10);
      expect(reconstructed.titulo, 'Proyecto SQLite');
      expect(reconstructed.estado, TaskStatus.medio);
    });

    test('Tokens exactos de color RGBA', () {
      // Estado 1 (Verde)
      expect(TaskStatus.holgado.backgroundColor, const Color.fromRGBO(175, 218, 164, 0.28));
      expect(TaskStatus.holgado.indicatorColor, const Color.fromRGBO(52, 211, 153, 1.0));

      // Estado 2 (Amarillo)
      expect(TaskStatus.medio.backgroundColor, const Color.fromRGBO(251, 191, 36, 0.28));
      expect(TaskStatus.medio.indicatorColor, const Color.fromRGBO(245, 158, 11, 1.0));

      // Estado 3 (Rojo)
      expect(TaskStatus.urgente.backgroundColor, const Color.fromRGBO(239, 68, 68, 0.28));
      expect(TaskStatus.urgente.indicatorColor, const Color.fromRGBO(220, 38, 38, 1.0));

      // Estado 4 (Gris)
      expect(TaskStatus.vencido.backgroundColor, const Color.fromRGBO(107, 114, 128, 0.25));
      expect(TaskStatus.vencido.indicatorColor, const Color.fromRGBO(156, 163, 175, 1.0));
    });
  });

  group('LockscreenTaskCard Widget Tests', () {
    testWidgets('Renderiza LockscreenTaskCard con título, icono y fecha formateada', (tester) async {
      final task = TaskModel(
        id: 1,
        titulo: 'Entrega Final Algoritmos',
        fechaEntrega: DateTime.now().add(const Duration(days: 3)),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 170.0,
                child: LockscreenTaskCard(task: task),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Entrega Final Algoritmos'), findsOneWidget);
      expect(find.byIcon(Icons.calendar_today_outlined), findsOneWidget);
    });
  });

  group('HomeScreenWidgetView Widget Tests', () {
    final mockService = LockscreenServiceFactory.getService();

    testWidgets('Renderiza HomeScreenWidgetView con cabecera, tareas y paginador', (tester) async {
      final tasks = [
        TaskModel(id: 1, titulo: 'Entrega Base de Datos', fechaEntrega: DateTime.now().add(const Duration(days: 2))),
        TaskModel(id: 2, titulo: 'Examen Redes', fechaEntrega: DateTime.now().add(const Duration(days: 8))),
        TaskModel(id: 3, titulo: 'Taller Compiladores', fechaEntrega: DateTime.now().add(const Duration(days: 20))),
        TaskModel(id: 4, titulo: 'Laboratorio Redes', fechaEntrega: DateTime.now().add(const Duration(days: 25))),
        TaskModel(id: 5, titulo: 'Proyecto Final', fechaEntrega: DateTime.now().add(const Duration(days: 30))),
      ];

      bool addTaskTriggered = false;
      TaskModel? tappedTask;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HomeScreenWidgetView(
                tasks: tasks,
                syncService: mockService,
                onAddTask: () => addTaskTriggered = true,
                onTaskTap: (t) => tappedTask = t,
              ),
            ),
          ),
        ),
      );

      // Verificar cabecera y títulos en página 1 (hasta 4 tareas por página)
      expect(find.text('UCalendar'), findsWidgets);
      expect(find.text('1 / 2'), findsOneWidget);
      expect(find.text('Entrega Base de Datos'), findsOneWidget);
      expect(find.text('Examen Redes'), findsOneWidget);
      expect(find.text('Taller Compiladores'), findsOneWidget);
      expect(find.text('Laboratorio Redes'), findsOneWidget);

      // Avanzar de página usando botón '>'
      final nextBtn = find.byIcon(Icons.chevron_right_rounded);
      expect(nextBtn, findsOneWidget);
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();

      // Debe mostrar la página 2 con la quinta tarea
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.text('Proyecto Final'), findsOneWidget);

      // Retroceder de página usando botón '<'
      final prevBtn = find.byIcon(Icons.chevron_left_rounded);
      expect(prevBtn, findsOneWidget);
      await tester.tap(prevBtn);
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);

      // Probar tap en botón rápido '+'
      final addBtn = find.byIcon(Icons.add_rounded);
      expect(addBtn, findsOneWidget);
      await tester.tap(addBtn);
      expect(addTaskTriggered, isTrue);

      // Probar tap en tarjeta de tarea
      final taskCard = find.text('Entrega Base de Datos');
      await tester.tap(taskCard);
      expect(tappedTask?.id, 1);
    });

    testWidgets('Muestra estado vacío amigable cuando la lista de tareas está vacía', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HomeScreenWidgetView(
                tasks: const [],
                syncService: mockService,
                onAddTask: () {},
                onTaskTap: (_) {},
              ),
            ),
          ),
        ),
      );

      expect(find.text('1 / 1'), findsOneWidget);
      expect(find.text('Sin tareas'), findsOneWidget);
      expect(find.text('Sin entregas • Toca + para agregar una'), findsOneWidget);
    });

    testWidgets('HomeScreenWidgetView organiza tareas usando Wrap adaptable', (tester) async {
      final tasks = [
        TaskModel(id: 1, titulo: 'P2', fechaEntrega: DateTime.now().add(const Duration(days: 3))),
        TaskModel(id: 2, titulo: 'P3', fechaEntrega: DateTime.now().add(const Duration(days: 10))),
        TaskModel(id: 3, titulo: 'P1', fechaEntrega: DateTime.now().add(const Duration(days: 20))),
        TaskModel(id: 4, titulo: 'P4', fechaEntrega: DateTime.now().add(const Duration(days: 30))),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HomeScreenWidgetView(
                tasks: tasks,
                syncService: mockService,
                onAddTask: () {},
                onTaskTap: (_) {},
              ),
            ),
          ),
        ),
      );

      expect(find.byType(Wrap), findsWidgets);
      expect(find.text('P2'), findsOneWidget);
      expect(find.text('P3'), findsOneWidget);
      expect(find.text('P1'), findsOneWidget);
      expect(find.text('P4'), findsOneWidget);
    });
  });
}
