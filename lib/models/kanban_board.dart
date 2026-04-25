import 'package:equatable/equatable.dart';
import 'package:kanban_board/constants.dart';
import 'task.dart';
import 'folder.dart';

const _folderColors = [
  AppColors.lime,
  AppColors.blue,
  AppColors.red,
  AppColors.yellow, 
];

class KanbanBoard extends Equatable {
  final List<int> folderIds;
  final Map<int, Folder> folders;
  final Map<int, Task> tasks;

  const KanbanBoard({
    required this.folderIds,
    required this.folders,
    required this.tasks,
  });


  factory KanbanBoard.fromApiTasks(List<Map<String, dynamic>> rows) {
    // Сортируем по серверному order, чтобы taskIds отражали сохранённую последовательность.
    final sorted = [...rows]
      ..sort((a, b) =>
          Task.orderFromJson(a).compareTo(Task.orderFromJson(b)));

    final Map<int, Task> taskMap = {};
    final Map<int, List<int>> folderTaskIds = {};

    for (final row in sorted) {
      final task = Task.fromJson(row);
      taskMap[task.id] = task;
      folderTaskIds.putIfAbsent(task.parentId, () => []).add(task.id);
    }

    // Сортировка по возрастанию ID папки даёт стабильный и предсказуемый порядок колонок по умолчанию.
    final folderEntries = folderTaskIds.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final Map<int, Folder> folderMap = {
      for (var i = 0; i < folderEntries.length; i++)
        folderEntries[i].key: Folder(
          id: folderEntries[i].key,
          taskIds: folderEntries[i].value,
          color: _folderColors[i % _folderColors.length],
        ),
    };

    return KanbanBoard(
      folderIds: folderMap.keys.toList(),
      folders: folderMap,
      tasks: taskMap,
    );
  }


  /// Возвращает упорядоченные задачи для папки, используемые пользовательским интерфейсом для отображения столбца.
  List<Task> tasksForFolder(int folderId) {
    final folder = folders[folderId];
    if (folder == null) return [];
    return folder.taskIds
        .map((id) => tasks[id])
        .whereType<Task>()
        .toList();
  }


  KanbanBoard moveTask({
    required int taskId,
    required int toFolderId,
    required int toIndex,
  }) {
    final task = tasks[taskId];
    if (task == null) return this;

    final fromFolder = folders[task.parentId];
    final toFolder = folders[toFolderId];
    if (fromFolder == null || toFolder == null) return this;

    final newFromIds = [...fromFolder.taskIds]..remove(taskId);
    // Clamp защищает от устаревших индексов при откате: в целевой папке может
    // оказаться меньше элементов, чем в исходной сохранённой позиции.
    final newToIds = [...toFolder.taskIds]
      ..insert(toIndex.clamp(0, toFolder.taskIds.length), taskId);

    return copyWith(
      tasks: {...tasks, taskId: task.copyWith(parentId: toFolderId)},
      folders: {
        ...folders,
        fromFolder.id: fromFolder.copyWith(taskIds: newFromIds),
        toFolder.id: toFolder.copyWith(taskIds: newToIds),
      },
    );
  }

  KanbanBoard reorderTask({
    required int folderId,
    required int oldIndex,
    required int newIndex,
  }) {
    final folder = folders[folderId];
    if (folder == null) return this;

    final newIds = [...folder.taskIds];
    final id = newIds.removeAt(oldIndex);
    newIds.insert(newIndex.clamp(0, newIds.length), id);

    return copyWith(
      folders: {
        ...folders,
        folderId: folder.copyWith(taskIds: newIds),
      },
    );
  }

  KanbanBoard moveFolder({
    required int folderId,
    required int toIndex,
  }) {
    final newFolderIds = [...folderIds]..remove(folderId);
    newFolderIds.insert(toIndex.clamp(0, newFolderIds.length), folderId);
    return copyWith(folderIds: newFolderIds);
  }

  // СЕРИАЛИЗАЦИЯ 
  /// Плоский список всех задач с вычисленным индексом order, используется логикой
  /// сохранения для сравнения с последним сохранённым состоянием. Order всегда
  /// отсчитывается от 0 в рамках папки — сервер использует его как ключ сортировки.
  List<Map<String, dynamic>> serialize() => [
        for (final folderId in folderIds)
          for (var i = 0; i < (folders[folderId]?.taskIds.length ?? 0); i++)
            tasks[folders[folderId]!.taskIds[i]]!.toJson(order: i),
      ];


  KanbanBoard copyWith({
    List<int>? folderIds,
    Map<int, Folder>? folders,
    Map<int, Task>? tasks,
  }) =>
      KanbanBoard(
        folderIds: folderIds ?? this.folderIds,
        folders: folders ?? this.folders,
        tasks: tasks ?? this.tasks,
      );

  @override
  List<Object?> get props => [folderIds, folders, tasks];
}