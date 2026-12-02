import 'dart:ui';
import 'package:flutter/material.dart';
import '../models/task_model.dart';

/// Widget modular con estética glassmorphic para visualización de tarjetas de entrega
/// adaptado para cuadrículas de 2 columnas o vistas previas de lockscreen.
/// Envuelto en RepaintBoundary para evitar re-cálculos costosos de BackdropFilter.
class LockscreenTaskCard extends StatelessWidget {
  final TaskModel task;
  final VoidCallback? onTap;
  final double? width;

  const LockscreenTaskCard({
    super.key,
    required this.task,
    this.onTap,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16.0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16.0),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(
              width: width,
              height: 60.0,
              decoration: BoxDecoration(
                color: task.estado.backgroundColor,
                borderRadius: BorderRadius.circular(16.0),
                border: Border.all(
                  color: const Color.fromRGBO(255, 255, 255, 0.15),
                  width: 0.8,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Barra Lateral Flotante
                  Container(
                    margin: const EdgeInsets.only(left: 8.0, right: 8.0),
                    width: 4.0,
                    height: 28.0,
                    decoration: BoxDecoration(
                      color: task.estado.indicatorColor,
                      borderRadius: BorderRadius.circular(4.0),
                    ),
                  ),
                  // Contenido textual
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Título de la tarea
                          Text(
                            task.titulo,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Roboto',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: Color.fromRGBO(255, 255, 255, 0.95),
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 3.0),
                          // Fila de fecha formateada con icono
                          Row(
                            children: [
                              const Icon(
                                Icons.calendar_today_outlined,
                                size: 12.0,
                                color: Color.fromRGBO(255, 255, 255, 0.75),
                              ),
                              const SizedBox(width: 4.0),
                              Expanded(
                                child: Text(
                                  task.formattedDate,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Roboto',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w400,
                                    color: Color.fromRGBO(255, 255, 255, 0.75),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
