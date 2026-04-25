import 'dart:ui';

import 'package:equatable/equatable.dart';

class Folder extends Equatable {
  final int id;
  final List<int> taskIds;
  final Color color;

  const Folder({
    required this.id,
    required this.taskIds,
    required this.color,
  });

  Folder copyWith({int? id, List<int>? taskIds, Color? color}) => Folder(
        id: id ?? this.id,
        taskIds: taskIds ?? this.taskIds,
        color: color ?? this.color,
      );

  @override
  List<Object?> get props => [id, taskIds, color];
}