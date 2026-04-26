import 'package:drag_and_drop_lists/drag_and_drop_lists.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kanban_board/constants.dart';
import 'package:kanban_board/models/kanban_board.dart';
import 'package:kanban_board/state/kanban_bloc.dart';
import 'package:kanban_board/state/kanban_event.dart';
import 'package:kanban_board/widgets/cards.dart';
import 'package:kanban_board/widgets/column_header.dart';
import 'package:kanban_board/widgets/empty_column.dart';

class BoardView extends StatefulWidget {
  final KanbanBoard board;
  final ScrollController scrollController;

  const BoardView(
      {super.key, required this.board, required this.scrollController});

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> {
  
  @override
  Widget build(BuildContext context) {
    final board = widget.board;
    return LayoutBuilder(builder: (context, constraints) {
      return ScrollbarTheme(
        data: const ScrollbarThemeData(crossAxisMargin: 12),
        child: Scrollbar(
          controller: widget.scrollController,
          trackVisibility: true,
          thumbVisibility: true,
          thickness: 6,
          radius: const Radius.circular(3),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false),
            child: Container(
              decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.grey, AppColors.black],
                  ),
                ),
              child: DragAndDropLists(
                scrollController: widget.scrollController,
                axis: Axis.horizontal,
                listWidth: 300,
                listDraggingWidth: 300,
                listPadding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 16),
                itemDivider: const SizedBox(height: 8),
                itemSizeAnimationDurationMilliseconds: 250,
                listSizeAnimationDurationMilliseconds: 250,
                itemGhostOpacity: 0.35,
                listGhostOpacity: 0.35,
                itemDecorationWhileDragging: BoxDecoration(
                  color: AppColors.grey.withAlpha(100),
                  borderRadius: BorderRadius.circular(10),
                  border:
                      Border.all(color: AppColors.grey.withAlpha(100)),
                ),
                listDecorationWhileDragging: BoxDecoration(
                  color: AppColors.grey,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.white.withAlpha(200)),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.white.withAlpha(51),
                      blurRadius: 20,
                    ),
                  ],
                ),
                onItemReorder: (oldItemIndex, oldListIndex, newItemIndex, newListIndex) {
                  final fromFolderId = board.folderIds[oldListIndex];
                  final toFolderId = board.folderIds[newListIndex];
                  final taskId = board.tasksForFolder(fromFolderId)[oldItemIndex].id;

              
                  // Одна колонка — изменение порядка внутри папки; разные — перемещение между папками.
                  if (oldListIndex == newListIndex) {
                    context.read<KanbanBloc>().add(ReorderTask(
                          folderId: fromFolderId,
                          oldIndex: oldItemIndex,
                          newIndex: newItemIndex,
                        ));
                  } else {
                    context.read<KanbanBloc>().add(MoveTask(
                          taskId: taskId,
                          toFolderId: toFolderId,
                          toIndex: newItemIndex,
                        ));
                  }
                },
                onListReorder: (oldListIndex, newListIndex) {
                  context.read<KanbanBloc>().add(MoveFolder(
                        folderId: board.folderIds[oldListIndex],
                        toIndex: newListIndex,
                      ));
                },
                children: board.folderIds.map((folderId) {
                  final tasks = board.tasksForFolder(folderId);
                  final color = board.folders[folderId]!.color;
                  final items = tasks.isNotEmpty
                      ? tasks
                          .map((task) => DragAndDropItem(
                              child:
                                  taskCard(task: task, color: color)))
                          .toList()
                      : [
                          DragAndDropItem(
                              canDrag: false, child: emptyColumn())
                        ];
                  return DragAndDropList(
                    header: columnHeader(
                      folderId: folderId,
                      taskCount: tasks.length,
                      color: color
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.black.withAlpha(50),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.grey),
                    ),
                    children: items,
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      );
    });
  }
}
