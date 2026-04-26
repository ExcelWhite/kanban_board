import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kanban_board/constants.dart';
import 'package:kanban_board/widgets/board_view.dart';
import 'package:kanban_board/widgets/sidebar.dart';
import '../state/kanban_bloc.dart';
import '../state/kanban_event.dart';
import '../state/kanban_state.dart';

class KanbanScreen extends StatefulWidget {
  const KanbanScreen({super.key});

  @override
  State<KanbanScreen> createState() => _KanbanScreenState();
}

class _KanbanScreenState extends State<KanbanScreen> {
  bool _justSaved = false;
  Timer? _savedFadeTimer;

  bool _sidebarOpen = false;
  int _sidebarOpenCount = 0;

  final _boardScrollController = ScrollController();
  static const double _columnStride = 300;

  @override
  void dispose() {
    _savedFadeTimer?.cancel();
    _boardScrollController.dispose();
    super.dispose();
  }

  void _navigateToFolder(int folderId) {
    final state = context.read<KanbanBloc>().state;
    if (state is! KanbanLoaded) return;
    final index = state.board.folderIds.indexOf(folderId);
    if (index == -1) return;
    _boardScrollController.animateTo(
      index * _columnStride,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOut,
    );
  }

  void _showJustSaved() {
    _savedFadeTimer?.cancel();
    setState(() => _justSaved = true);
    _savedFadeTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _justSaved = false);
    });
  }

  /// Небольшая табличка состояния отображается в области действий на панели приложений.
  Widget _statusIndicator(KanbanLoaded state) {
    if (state.isSaving) {
      return Padding(
        padding: const EdgeInsets.only(right: 16),
        child: SizedBox(
          width: 15,
          height: 15,
          child: CircularProgressIndicator(
              color: AppColors.white.withAlpha(51), strokeWidth: 1.8),
        ),
      );
    }
    if (_justSaved) {
      return const Padding(
        padding: EdgeInsets.only(right: 16),
        child: Icon(Icons.check_circle_outline, color: AppColors.lime, size: 15),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<KanbanBloc, KanbanState>(
      listenWhen: (prev, curr) {
        if (prev is! KanbanLoaded || curr is! KanbanLoaded) return false;
        return prev.isSaving && !curr.isSaving;
      },
      listener: (context, state) {
        if (state is! KanbanLoaded) return;
        if (state.saveError != null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(state.saveError!),
            backgroundColor: AppColors.red,
            behavior: SnackBarBehavior.floating,
          ));
          return;
        }
        _showJustSaved();
      },
      builder: (context, state) {
        final loaded = state is KanbanLoaded ? state : null;

        return Container(
          color: AppColors.black,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
            
              title: Row(
                children: [
                  const SizedBox(width: 50),
                  const Text(
                    'КАНБАН-ДОСКА',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                  AnimatedOpacity(
                    opacity: (loaded?.canUndo ?? false) ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: IgnorePointer(
                      ignoring: !(loaded?.canUndo ?? false),
                      child: IconButton(
                        icon: Icon(Icons.undo, color: AppColors.white.withAlpha(100)),
                        onPressed: () =>
                            context.read<KanbanBloc>().add(const UndoChange()),
                      ),
                    ),
                  ),
                  AnimatedOpacity(
                    opacity: (loaded?.canRedo ?? false) ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: IgnorePointer(
                      ignoring: !(loaded?.canRedo ?? false),
                      child: IconButton(
                        icon: Icon(Icons.redo, color: AppColors.white.withAlpha(100)),
                        onPressed: () =>
                            context.read<KanbanBloc>().add(const RedoChange()),
                      ),
                    ),
                  ),
                ],
              ),
              leading: IconButton(
                icon: Icon(
                  _sidebarOpen ? Icons.menu_open : Icons.menu,
                  color: AppColors.white,
                ),
                onPressed: () => setState(() {
                  _sidebarOpen = !_sidebarOpen;
                  if (_sidebarOpen) _sidebarOpenCount++;
                }),
                tooltip: _sidebarOpen ? 'Close sidebar' : 'Open sidebar',
              ),
              actions: [
                if (loaded != null) _statusIndicator(loaded),
              ],
            ),
            body: Builder(builder: (context) {
              if (state is KanbanInitial || state is KanbanLoading) {
                return const Center(
                  child: CircularProgressIndicator(color: AppColors.blue),
                );
              }
              if (state is KanbanError) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline,
                          color: AppColors.red, size: 48),
                      const SizedBox(height: 16),
                      Text(state.message,
                          style: const TextStyle(color: AppColors.white),
                          textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () =>
                            context.read<KanbanBloc>().add(const LoadBoard()),
                        child: const Text('Retry',
                            style: TextStyle(color: AppColors.blue)),
                      ),
                    ],
                  ),
                );
              }
              if (state is KanbanLoaded) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Row(
                    children: [
                      //  БОКОВАЯ ПЛАНКА 
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeInOut,
                        width: _sidebarOpen ? 240.0 : 0.0,
                        child: ClipRect(
                          child: OverflowBox(
                            alignment: Alignment.centerLeft,
                            minWidth: 240,
                            maxWidth: 240,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Sidebar(
                                  key: ValueKey(_sidebarOpenCount),
                                  board: state.board,
                                  onNavigate: _navigateToFolder,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      // ДОСКА
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: BoardView(
                            board: state.board,
                            scrollController: _boardScrollController,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }
              return const SizedBox.shrink();
            }),
          ),
        );
      },
    );
  }
}
