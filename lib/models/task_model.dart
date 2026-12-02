import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Enum tipado que representa los 4 estados de una tarea según su proximidad de entrega.
enum TaskStatus {
  holgado(1, 'Plazo holgado'),
  medio(2, 'Plazo medio'),
  urgente(3, 'Urgente / Crítico'),
  vencido(4, 'Vencido');

  final int value;
  final String label;

  const TaskStatus(this.value, this.label);

  static TaskStatus fromInt(int value) {
    return TaskStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => TaskStatus.urgente,
    );
  }

  /// Color de fondo traslúcido según los tokens de diseño (RGBA)
  Color get backgroundColor {
    switch (this) {
      case TaskStatus.holgado:
        return const Color.fromRGBO(175, 218, 164, 0.28);
      case TaskStatus.medio:
        return const Color.fromRGBO(251, 191, 36, 0.28);
      case TaskStatus.urgente:
        return const Color.fromRGBO(239, 68, 68, 0.28);
      case TaskStatus.vencido:
        return const Color.fromRGBO(107, 114, 128, 0.25);
    }
  }

  /// Barra indicadora sólida según los tokens de diseño (RGBA)
  Color get indicatorColor {
    switch (this) {
      case TaskStatus.holgado:
        return const Color.fromRGBO(52, 211, 153, 1.0); // #34D399
      case TaskStatus.medio:
        return const Color.fromRGBO(245, 158, 11, 1.0); // #F59E0B
      case TaskStatus.urgente:
        return const Color.fromRGBO(220, 38, 38, 1.0); // #DC2626
      case TaskStatus.vencido:
        return const Color.fromRGBO(156, 163, 175, 1.0); // #9CA3AF
    }
  }
}

/// Modelo de datos para las entregas académicas de UCalendar.
class TaskModel {
  final int? id;
  final String titulo;
  final DateTime fechaEntrega;
  final TaskStatus estado;

  TaskModel({
    this.id,
    required this.titulo,
    required this.fechaEntrega,
    TaskStatus? estado,
  }) : estado = estado ?? calculateEstado(fechaEntrega);

  /// Regla de negocio para el cálculo dinámico del estado:
  /// - 4 (Gris - Vencido): fechaEntrega es anterior a now()
  /// - 1 (Verde - Plazo holgado): diasRestantes > 14
  /// - 2 (Amarillo - Plazo medio): diasRestantes >= 7 && diasRestantes <= 14
  /// - 3 (Rojo - Urgente / Crítico): diasRestantes >= 0 && diasRestantes < 7
  static TaskStatus calculateEstado(DateTime fechaEntrega, [DateTime? now]) {
    final current = now ?? DateTime.now();
    if (fechaEntrega.isBefore(current)) {
      return TaskStatus.vencido;
    }

    final diff = fechaEntrega.difference(current);
    final diasRestantes = diff.inDays;

    if (diasRestantes > 14) {
      return TaskStatus.holgado;
    } else if (diasRestantes >= 7) {
      return TaskStatus.medio;
    } else {
      return TaskStatus.urgente;
    }
  }

  /// Recalcula el estado basándose en la fecha actual
  TaskModel withRecalculatedEstado([DateTime? now]) {
    return copyWith(
      estado: calculateEstado(fechaEntrega, now),
    );
  }

  /// Formatea la fecha en español (ej. "Sáb, 31 Oct" o "Sáb, 31 Oct 18:00")
  String get formattedDate {
    try {
      final formatter = DateFormat('EEE, d MMM', 'es');
      final formatted = formatter.format(fechaEntrega);
      // Capitalizar primera letra del día
      return formatted.isNotEmpty
          ? '${formatted[0].toUpperCase()}${formatted.substring(1)}'
          : formatted;
    } catch (_) {
      // Fallback si no está inicializado el locale
      return '${fechaEntrega.day}/${fechaEntrega.month}/${fechaEntrega.year}';
    }
  }

  /// Formatea la fecha y hora completa en español
  String get formattedDateTime {
    try {
      final formatter = DateFormat('EEE, d MMM • HH:mm', 'es');
      final formatted = formatter.format(fechaEntrega);
      return formatted.isNotEmpty
          ? '${formatted[0].toUpperCase()}${formatted.substring(1)}'
          : formatted;
    } catch (_) {
      return '${fechaEntrega.day}/${fechaEntrega.month} ${fechaEntrega.hour}:${fechaEntrega.minute.toString().padLeft(2, '0')}';
    }
  }

  /// Mapeo para persistencia en SQLite
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'titulo': titulo,
      'fecha_entrega': fechaEntrega.toIso8601String(),
      'estado': estado.value,
    };
  }

  /// Creación desde registro de SQLite
  factory TaskModel.fromMap(Map<String, dynamic> map) {
    final fecha = DateTime.parse(map['fecha_entrega'] as String);
    final estadoRaw = map['estado'] as int?;
    return TaskModel(
      id: map['id'] as int?,
      titulo: map['titulo'] as String,
      fechaEntrega: fecha,
      estado: estadoRaw != null
          ? TaskStatus.fromInt(estadoRaw)
          : calculateEstado(fecha),
    );
  }

  /// Mapeo para sincronización con canal nativo (Android / iOS)
  Map<String, dynamic> toNativeMap() {
    return {
      'id': id ?? 0,
      'titulo': titulo,
      'fecha_entrega': fechaEntrega.toIso8601String(),
      'estado': estado.value,
      'fecha_formateada': formattedDate,
      'fecha_hora_formateada': formattedDateTime,
    };
  }

  TaskModel copyWith({
    int? id,
    String? titulo,
    DateTime? fechaEntrega,
    TaskStatus? estado,
  }) {
    return TaskModel(
      id: id ?? this.id,
      titulo: titulo ?? this.titulo,
      fechaEntrega: fechaEntrega ?? this.fechaEntrega,
      estado: estado ?? this.estado,
    );
  }

  @override
  String toString() {
    return 'TaskModel(id: $id, titulo: $titulo, fechaEntrega: $fechaEntrega, estado: ${estado.name})';
  }
}
