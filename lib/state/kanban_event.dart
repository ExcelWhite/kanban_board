import 'package:equatable/equatable.dart';

abstract class KanbanEvent extends Equatable {
  const KanbanEvent();
  @override
  List<Object?> get props => [];
}

class LoadBoard extends KanbanEvent {
  const LoadBoard();
}

/// Перемещает задачу в другую папку. Сохраняется через обновление parent_id и order.
class MoveTask extends KanbanEvent {
  final int taskId;
  final int toFolderId;
  final int toIndex;

  const MoveTask({
    required this.taskId,
    required this.toFolderId,
    required this.toIndex,
  });

  @override
  List<Object?> get props => [taskId, toFolderId, toIndex];
}

/// Изменяет порядок задачи внутри текущей папки. Сохраняется только через обновление order.
class ReorderTask extends KanbanEvent {
  final int folderId;
  final int oldIndex;
  final int newIndex;

  const ReorderTask({
    required this.folderId,
    required this.oldIndex,
    required this.newIndex,
  });

  @override
  List<Object?> get props => [folderId, oldIndex, newIndex];
}

/// Изменяет порядок колонок на доске. Только UI — parent_id и order задач не меняются,
/// поэтому событие не вызывает сохранение.
class MoveFolder extends KanbanEvent {
  final int folderId;
  final int toIndex;

  const MoveFolder({required this.folderId, required this.toIndex});

  @override
  List<Object?> get props => [folderId, toIndex];
}

/// Запускается автоматически таймером debounce после каждого изменения доски.
class SaveChanges extends KanbanEvent {
  const SaveChanges();
}

/// Откатывает последнее изменение доски.
class UndoChange extends KanbanEvent {
  const UndoChange();
}

/// Повторяет последнее отменённое изменение.
class RedoChange extends KanbanEvent {
  const RedoChange();
}
