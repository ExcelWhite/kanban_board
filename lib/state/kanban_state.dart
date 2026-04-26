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

  /// Стек прошлых состояний доски. Ограничен 50 записями.
  final List<KanbanBoard> history;

  /// Стек состояний, отменённых через undo. Очищается при любом новом изменении.
  final List<KanbanBoard> future;

  final bool hasPendingChanges;
  final bool isSaving;
  final String? saveError;

  bool get canUndo => history.isNotEmpty;
  bool get canRedo => future.isNotEmpty;

  const KanbanLoaded(
    this.board, {
    required this.savedBoard,
    this.history = const [],
    this.future = const [],
    this.hasPendingChanges = false,
    this.isSaving = false,
    this.saveError,
  });

  KanbanLoaded copyWith({
    KanbanBoard? board,
    KanbanBoard? savedBoard,
    List<KanbanBoard>? history,
    List<KanbanBoard>? future,
    bool? hasPendingChanges,
    bool? isSaving,
    String? saveError,
    bool clearError = false,
  }) =>
      KanbanLoaded(
        board ?? this.board,
        savedBoard: savedBoard ?? this.savedBoard,
        history: history ?? this.history,
        future: future ?? this.future,
        hasPendingChanges: hasPendingChanges ?? this.hasPendingChanges,
        isSaving: isSaving ?? this.isSaving,
        saveError: clearError ? null : (saveError ?? this.saveError),
      );

  @override
  List<Object?> get props =>
      [board, savedBoard, history, future, hasPendingChanges, isSaving, saveError];
}

class KanbanError extends KanbanState {
  final String message;
  const KanbanError(this.message);

  @override
  List<Object?> get props => [message];
}
