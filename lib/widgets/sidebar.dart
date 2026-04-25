import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kanban_board/constants.dart';
import 'package:kanban_board/models/kanban_board.dart';
import 'package:kanban_board/models/task.dart';
import 'package:kanban_board/state/kanban_bloc.dart';
import 'package:kanban_board/state/kanban_event.dart';

class Sidebar extends StatefulWidget {
  final KanbanBoard board;
  final void Function(int folderId) onNavigate;

  const Sidebar({super.key, required this.board, required this.onNavigate});

  @override
  State<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<Sidebar> {
  final Map<int, bool> _expanded = {};
  int? _hoveredFolderId;
  int? _draggingFromFolderId;

  bool _isExpanded(int folderId) => _expanded[folderId] ?? false;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration:  BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.grey.withAlpha(210),
            AppColors.grey.withAlpha(100),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: widget.board.folderIds.length,
              itemBuilder: (ctx, i) =>
                  _folderSection(ctx, widget.board.folderIds[i]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Text(
        'ПРОВОДНИК',
        style: TextStyle(
          color: AppColors.white.withAlpha(100),
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.8,
        ),
      ),
    );
  }

  Widget _folderSection(BuildContext context, int folderId) {
    final folder = widget.board.folders[folderId]!;
    final tasks = widget.board.tasksForFolder(folderId);
    final color = folder.color;
    final expanded = _isExpanded(folderId);
    final isTarget = _hoveredFolderId == folderId;

    return DragTarget<int>(
      onWillAcceptWithDetails: (details) {
        // Принимать задачи только из ДРУГОЙ папки; изменение порядка в одной и той же папке
        final task = widget.board.tasks[details.data];
        return task != null && task.parentId != folderId;
      },
      onMove: (_) => setState(() => _hoveredFolderId = folderId),
      onLeave: (_) => setState(() => _hoveredFolderId = null),
      onAcceptWithDetails: (details) {
        setState(() => _hoveredFolderId = null);
        context.read<KanbanBloc>().add(MoveTask(
              taskId: details.data,
              toFolderId: folderId,
              toIndex: folder.taskIds.length,
            ));
      },
      builder: (context, candidateData, _) {
        final dropping = isTarget || candidateData.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: dropping ? color.withAlpha(25) : Colors.transparent,
            border: dropping
                ? Border(left: BorderSide(color: color, width: 2))
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _folderRow(context, folderId, color, tasks.length, expanded),
              if (expanded)
                Column(
                  children: _tasksWithInsertions(
                      context, folderId, tasks, color),
                ),
            ],
          ),
        );
      },
    );
  }

  /// Чередует объекты вставки между строками задач (и вокруг них), чтобы задачи
  /// можно изменить порядок, перетащив его в ту же папку.
  List<Widget> _tasksWithInsertions(
      BuildContext context, int folderId, List<Task> tasks, Color color) {
    final widgets = <Widget>[];
    for (var i = 0; i <= tasks.length; i++) {
      widgets.add(_insertionTarget(context, folderId, i, color));
      if (i < tasks.length) {
        widgets.add(_taskRow(context, tasks[i], color));
      }
    }
    return widgets;
  }

  Widget _insertionTarget(
      BuildContext context, int folderId, int insertIndex, Color color) {
    return DragTarget<int>(
      onWillAcceptWithDetails: (details) {
        if (_draggingFromFolderId != folderId) return false;
        final oldIndex = widget.board.folders[folderId]!.taskIds
            .indexOf(details.data);
        // Отклонить, если удаление не изменит порядок.
        return oldIndex != insertIndex && oldIndex != insertIndex - 1;
      },
      onAcceptWithDetails: (details) {
        final oldIndex = widget.board.folders[folderId]!.taskIds
            .indexOf(details.data);
        // После удаления список уменьшается на один, поэтому корректируем индекс соответственно.
        final newIndex =
            insertIndex > oldIndex ? insertIndex - 1 : insertIndex;
        context.read<KanbanBloc>().add(ReorderTask(
              folderId: folderId,
              oldIndex: oldIndex,
              newIndex: newIndex,
            ));
      },
      builder: (context, candidateData, _) {
        final active = candidateData.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: active ? 28 : 3,
          child: active
              ? Container(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 36, vertical: 3),
                  decoration: BoxDecoration(
                    color: color.withAlpha(40),
                    borderRadius: BorderRadius.circular(4),
                    border: Border(
                      left: BorderSide(color: color, width: 2),
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }

  Widget _folderRow(BuildContext context, int folderId, Color color,
      int taskCount, bool expanded) {
    return InkWell(
      onTap: () => widget.onNavigate(folderId),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _expanded[folderId] = !expanded),
              child: Icon(
                expanded
                    ? Icons.keyboard_arrow_down_rounded
                    : Icons.keyboard_arrow_right_rounded,
                color: AppColors.white.withAlpha(140),
                size: 16,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: color.withAlpha(130), blurRadius: 5)
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Папка $folderId',
                style: TextStyle(
                  color: AppColors.white.withAlpha(220),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.grey,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$taskCount',
                style: TextStyle(
                    color: AppColors.white.withAlpha(150), fontSize: 10),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _taskRow(BuildContext context, Task task, Color color) {
    return Draggable<int>(
      data: task.id,
      onDragStarted: () =>
          setState(() => _draggingFromFolderId = task.parentId),
      onDragEnd: (_) => setState(() => _draggingFromFolderId = null),
      feedback: Material(
        color: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 200),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: color.withAlpha(210),
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(color: color.withAlpha(90), blurRadius: 10)
              ],
            ),
            child: Text(
              task.name,
              style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 12,
                  decoration: TextDecoration.none),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.3, child: _taskTile(task, color)),
      child: InkWell(
        onTap: () => widget.onNavigate(task.parentId),
        child: _taskTile(task, color),
      ),
    );
  }

  Widget _taskTile(Task task, Color color) {
    return Padding(
      padding: const EdgeInsets.only(left: 36, right: 12, top: 5, bottom: 5),
      child: Row(
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: color.withAlpha(160),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              task.name,
              style:
                  TextStyle(color: AppColors.white.withAlpha(175), fontSize: 12),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
