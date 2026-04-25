import 'package:equatable/equatable.dart';
import '../models/kanban_board.dart';

abstract class KanbanState extends Equatable {
  const KanbanState();
  @override
  List<Object?> get props => [];
}

class KanbanInitial extends KanbanState {
  const KanbanInitial();
}

class KanbanLoading extends KanbanState {
  const KanbanLoading();
}

/// Хранит два экземпляра доски для эффективного сравнения перед каждым сохранением.
/// [board] — то, что видит пользователь; [savedBoard] — последнее состояние,
/// подтверждённое сервером. По сети передаётся только разница между ними.
class KanbanLoaded extends KanbanState {
  final KanbanBoard board;

  /// Последнее состояние доски, успешно сохранённое на сервере.
  /// Используется как базовый снимок для diff — в следующий запрос включаются
  /// только задачи, у которых изменился parent_id или order.
  final KanbanBoard savedBoard;
  final bool hasPendingChanges;
  final bool isSaving;
  final String? saveError;

  const KanbanLoaded(
    this.board, {
    required this.savedBoard,
    this.hasPendingChanges = false,
    this.isSaving = false,
    this.saveError,
  });

  KanbanLoaded copyWith({
    KanbanBoard? board,
    KanbanBoard? savedBoard,
    bool? hasPendingChanges,
    bool? isSaving,
    String? saveError,
    bool clearError = false,
  }) =>
      KanbanLoaded(
        board ?? this.board,
        savedBoard: savedBoard ?? this.savedBoard,
        hasPendingChanges: hasPendingChanges ?? this.hasPendingChanges,
        isSaving: isSaving ?? this.isSaving,
        saveError: clearError ? null : (saveError ?? this.saveError),
      );

  @override
  List<Object?> get props => [board, savedBoard, hasPendingChanges, isSaving, saveError];
}

class KanbanError extends KanbanState {
  final String message;
  const KanbanError(this.message);

  @override
  List<Object?> get props => [message];
}
