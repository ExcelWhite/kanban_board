import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import '../api/task_api_service.dart';
import '../models/kanban_board.dart';
import 'kanban_event.dart';
import 'kanban_state.dart';

const _maxHistorySize = 50;

/// Управляет состоянием доски и координирует сохранение данных через API.
///
/// Мутации (MoveTask, ReorderTask) немедленно обновляют доску в памяти
/// для отзывчивого UI, затем планируют автосохранение через таймер debounce.
/// Стратегия сохранения сравнивает [KanbanLoaded.board] с [KanbanLoaded.savedBoard]
/// и отправляет только изменённые поля в двух фазах:
///   1. Обновления parent_id — полностью параллельно (независимые строки).
///   2. Обновления order — параллельно между папками, последовательно внутри
///      каждой папки, чтобы избежать конфликтов уникальности на сервере.
class KanbanBloc extends Bloc<KanbanEvent, KanbanState> {
  final TaskApiService _apiService;
  Timer? _saveDebounce;

  KanbanBloc({required TaskApiService apiService})
      : _apiService = apiService,
        super(const KanbanInitial()) {
    on<LoadBoard>(_onLoadBoard);
    on<MoveTask>(_onMoveTask);
    on<ReorderTask>(_onReorderTask);
    on<MoveFolder>(_onMoveFolder);
    on<SaveChanges>(_onSaveChanges);
    on<UndoChange>(_onUndo);
    on<RedoChange>(_onRedo);
  }

  /// Планирует автосохранение через 2 с после последнего изменения.
  /// Любое новое изменение в этом окне сбрасывает таймер, объединяя
  /// быстрые перетаскивания в одно сохранение.
  void _scheduleAutoSave() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(seconds: 2), () {
      add(const SaveChanges());
    });
  }

  /// Добавляет [board] в конец [history], обрезая до [_maxHistorySize].
  List<KanbanBoard> _pushHistory(List<KanbanBoard> history, KanbanBoard board) {
    final updated = [...history, board];
    return updated.length > _maxHistorySize
        ? updated.sublist(updated.length - _maxHistorySize)
        : updated;
  }

  @override
  Future<void> close() {
    _saveDebounce?.cancel();
    return super.close();
  }

  Future<void> _onLoadBoard(LoadBoard event, Emitter<KanbanState> emit) async {
    emit(const KanbanLoading());
    final result = await _apiService.fetchTasks();
    result.fold(
      (error) => emit(KanbanError(error)),
      (tasks) {
        final board = KanbanBoard.fromApiTasks(tasks);
        emit(KanbanLoaded(board, savedBoard: board));
      },
    );
  }

  void _onMoveTask(MoveTask event, Emitter<KanbanState> emit) {
    if (state is! KanbanLoaded) return;
    final current = state as KanbanLoaded;
    final newBoard = current.board.moveTask(
      taskId: event.taskId,
      toFolderId: event.toFolderId,
      toIndex: event.toIndex,
    );
    emit(current.copyWith(
      board: newBoard,
      history: _pushHistory(current.history, current.board),
      future: const [],
      hasPendingChanges: newBoard != current.savedBoard,
      clearError: true,
    ));
    if (newBoard != current.savedBoard) _scheduleAutoSave();
  }

  void _onReorderTask(ReorderTask event, Emitter<KanbanState> emit) {
    if (state is! KanbanLoaded) return;
    final current = state as KanbanLoaded;
    final newBoard = current.board.reorderTask(
      folderId: event.folderId,
      oldIndex: event.oldIndex,
      newIndex: event.newIndex,
    );
    emit(current.copyWith(
      board: newBoard,
      history: _pushHistory(current.history, current.board),
      future: const [],
      hasPendingChanges: newBoard != current.savedBoard,
      clearError: true,
    ));
    if (newBoard != current.savedBoard) _scheduleAutoSave();
  }

  void _onMoveFolder(MoveFolder event, Emitter<KanbanState> emit) {
    if (state is! KanbanLoaded) return;
    final current = state as KanbanLoaded;
    // Порядок колонок — только UI, parent_id и order задач не меняются,
    // поэтому изменения не помечаются как несохранённые.
    // В историю добавляем для поддержки undo/redo перетаскивания колонок.
    final newBoard = current.board.moveFolder(
      folderId: event.folderId,
      toIndex: event.toIndex,
    );
    emit(current.copyWith(
      board: newBoard,
      history: _pushHistory(current.history, current.board),
      future: const [],
    ));
  }

  void _onUndo(UndoChange event, Emitter<KanbanState> emit) {
    if (state is! KanbanLoaded) return;
    final current = state as KanbanLoaded;
    if (!current.canUndo) return;

    final previousBoard = current.history.last;
    emit(current.copyWith(
      board: previousBoard,
      history: current.history.sublist(0, current.history.length - 1),
      future: [...current.future, current.board],
      hasPendingChanges: previousBoard != current.savedBoard,
      clearError: true,
    ));
    if (previousBoard != current.savedBoard) _scheduleAutoSave();
  }

  void _onRedo(RedoChange event, Emitter<KanbanState> emit) {
    if (state is! KanbanLoaded) return;
    final current = state as KanbanLoaded;
    if (!current.canRedo) return;

    final nextBoard = current.future.last;
    emit(current.copyWith(
      board: nextBoard,
      history: _pushHistory(current.history, current.board),
      future: current.future.sublist(0, current.future.length - 1),
      hasPendingChanges: nextBoard != current.savedBoard,
      clearError: true,
    ));
    if (nextBoard != current.savedBoard) _scheduleAutoSave();
  }

  Future<void> _onSaveChanges(SaveChanges event, Emitter<KanbanState> emit) async {
    if (state is! KanbanLoaded) return;
    final current = state as KanbanLoaded;

    emit(current.copyWith(isSaving: true, clearError: true));

    // Снимок базового состояния: taskId → {parent_id, order}
    final savedSnapshot = {
      for (final row in current.savedBoard.serialize())
        row['indicator_to_mo_id'] as int: row,
    };

    final serialized = current.board.serialize();
    final Set<int> failedIds = {};

    // Фаза 1 — сохранение parent_id, все вызовы параллельно.
    // Каждый вызов затрагивает отдельный indicator_to_mo_id (разные строки),
    // поэтому конфликтов между задачами нет. При ошибке помечаем задачу для
    // отката и продолжаем — одна непереносимая задача не должна блокировать все последующие сохранения.
    final parentIdFutures = <Future<void>>[];
    for (final row in serialized) {
      final id = row['indicator_to_mo_id'] as int;
      final saved = savedSnapshot[id];
      final newParentId = row['parent_id'] as int;

      if (saved == null || saved['parent_id'] != newParentId) {
        parentIdFutures.add(
          _apiService
              .saveTaskField(
                indicatorToMoId: id,
                fieldName: 'parent_id',
                fieldValue: newParentId.toString(),
              )
              .then((result) {
            final error = result.fold((e) => e as String?, (_) => null);
            if (error != null) failedIds.add(id);
          }),
        );
      }
    }
    await Future.wait(parentIdFutures);

    // Фаза 2 — сохранение order: параллельно между папками, последовательно внутри.
    // Задачи в одной папке делят область уникальности на сервере, поэтому
    // одновременная запись в одну папку может вызвать коллизии. Задачи в разных
    // папках полностью независимы. Группируем по НОВОМУ parent_id (после фазы 1).
    final Map<int, List<Map<String, dynamic>>> byFolder = {};
    for (final row in serialized) {
      final id = row['indicator_to_mo_id'] as int;
      if (failedIds.contains(id)) continue;

      final saved = savedSnapshot[id];
      final newOrder = row['order'] as int;
      if (saved != null && saved['order'] == newOrder) continue;

      final folderId = row['parent_id'] as int;
      byFolder.putIfAbsent(folderId, () => []).add(row);
    }

    await Future.wait([
      for (final folderRows in byFolder.values)
        Future(() async {
          for (final row in folderRows) {
            final id = row['indicator_to_mo_id'] as int;
            final result = await _apiService.saveTaskField(
              indicatorToMoId: id,
              fieldName: 'order',
              fieldValue: (row['order'] as int).toString(),
            );
            final error = result.fold((e) => e as String?, (_) => null);
            if (error != null) failedIds.add(id);
          }
        }),
    ]);

    // Возвращаем отклонённые задачи на их последние серверные позиции — как в
    // видимой доске, так и в базовом снимке. Это гарантирует, что hasPendingChanges
    // станет false и задача не будет повторно вызывать неудачный запрос.
    KanbanBoard revertFailed(KanbanBoard board) {
      var b = board;
      for (final id in failedIds) {
        final savedRow = savedSnapshot[id];
        if (savedRow == null) continue;
        b = b.moveTask(
          taskId: id,
          toFolderId: savedRow['parent_id'] as int,
          toIndex: savedRow['order'] as int,
        );
      }
      return b;
    }

    final latest = state is KanbanLoaded ? state as KanbanLoaded : current;
    final newBoard = revertFailed(latest.board);
    final newSavedBoard = revertFailed(current.board);

    emit(latest.copyWith(
      isSaving: false,
      board: newBoard,
      savedBoard: newSavedBoard,
      hasPendingChanges: newBoard != newSavedBoard,
      saveError: failedIds.isNotEmpty
          ? '${failedIds.length} task(s) could not be moved and were reverted.'
          : null,
      clearError: failedIds.isEmpty,
    ));
  }
}
