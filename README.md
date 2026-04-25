# Kanban Board — KPI Drive

A Flutter Kanban board that reads and persists task data through the KPI Drive REST API. Tasks can be dragged between folders and reordered within folders. All changes autosave in the background with no user interaction required.

---

## Task

Build an interactive Kanban board against the KPI Drive API. The board must:
- Fetch tasks grouped by folder (`parent_id`) and sorted by `order`
- Allow drag-and-drop reordering within and between folders
- Allow drag-and-drop reordering of the columns themselves
- Persist every change back to the server

### API

**Base URL:** `https://api.dev.kpi-drive.ru/_api`  
**Auth:** `Authorization: Bearer <token>` (loaded from `assets/.env`)

| Purpose | Endpoint | Method |
|---|---|---|
| Fetch tasks | `/indicators/get_mo_indicators` | POST (FormData) |
| Save a field | `/indicators/save_indicator_instance_field` | POST (FormData) |

**Fetch payload**
```
period_start    2026-04-01
period_end      2026-04-30
period_key      month
requested_mo_id 42
behaviour_key   task,kpi_task
response_fields name,indicator_to_mo_id,parent_id,order
auth_user_id    40
```

**Save payload** *(one field per request — a key API constraint that shapes the entire save strategy)*
```
period_start       2026-04-01
period_end         2026-04-30
period_key         month
indicator_to_mo_id <task id>
field_name         parent_id | order
field_value        <new value>
auth_user_id       40
```

---

## Solution

### Dependencies

| Package | Version | Role |
|---|---|---|
| `flutter_bloc` | ^9.1.1 | State management (BLoC pattern) |
| `dio` | ^5.9.2 | HTTP client with FormData support |
| `equatable` | ^2.0.8 | Value equality on models and states — powers the diff logic |
| `either_dart` | ^1.0.0 | Functional error handling; API calls return `Either<String, T>` instead of throwing |
| `flutter_dotenv` | ^6.0.1 | Loads Bearer token from `.env` at runtime |
| `drag_and_drop_lists` | ^0.4.2 | Horizontal board with draggable columns and items |

---

## Style

The visual style follows the KPI Drive design language: dark backgrounds, high-contrast accent colours, and glassmorphism cards.

| Token | Hex | Usage |
|---|---|---|
| `black` | `#0A0A0A` | App background |
| `grey` | `#333333` | Sidebar, column backgrounds |
| `lime` | `#01FF00` | Success states, folder accents |
| `blue` | `#0200FF` | Loading indicators, accents |
| `red` | `#F6423D` | Error states, folder accents |
| `yellow` | `#FFEB3A` | Folder accents |
| `white` | `#FFFFFF` | Text and borders |

Task cards use `BackdropFilter` (blur σ=10) with a semi-transparent fill derived from the folder colour, creating a glassmorphism effect that ties each card visually to its column.

---

## Architecture

### State Management & Models

The app uses the BLoC pattern. The bloc receives events (user actions), updates an immutable `KanbanBoard` model, and emits new states. Two board instances are kept in `KanbanLoaded` — `board` (what the user sees) and `savedBoard` (last confirmed server state) — enabling a precise diff before every save.

```mermaid
classDiagram
    direction TB

    class KanbanEvent {
        <<abstract>>
    }
    class LoadBoard
    class MoveTask {
        +int taskId
        +int toFolderId
        +int toIndex
    }
    class ReorderTask {
        +int folderId
        +int oldIndex
        +int newIndex
    }
    class MoveFolder {
        +int folderId
        +int toIndex
    }
    class SaveChanges

    KanbanEvent <|-- LoadBoard
    KanbanEvent <|-- MoveTask
    KanbanEvent <|-- ReorderTask
    KanbanEvent <|-- MoveFolder
    KanbanEvent <|-- SaveChanges

    class KanbanState {
        <<abstract>>
    }
    class KanbanInitial
    class KanbanLoading
    class KanbanLoaded {
        +KanbanBoard board
        +KanbanBoard savedBoard
        +bool hasPendingChanges
        +bool isSaving
        +String? saveError
    }
    class KanbanError {
        +String message
    }

    KanbanState <|-- KanbanInitial
    KanbanState <|-- KanbanLoading
    KanbanState <|-- KanbanLoaded
    KanbanState <|-- KanbanError

    class KanbanBloc {
        -TaskApiService _apiService
        -Timer _saveDebounce
        +_onLoadBoard()
        +_onMoveTask()
        +_onReorderTask()
        +_onMoveFolder()
        +_onSaveChanges()
        -_scheduleAutoSave()
    }

    class KanbanBoard {
        +List~int~ folderIds
        +Map~int,Folder~ folders
        +Map~int,Task~ tasks
        +fromApiTasks(rows)
        +serialize() List~Map~
        +moveTask()
        +reorderTask()
        +moveFolder()
    }

    class Folder {
        +int id
        +List~int~ taskIds
        +Color color
    }

    class Task {
        +int id
        +String name
        +int parentId
        +fromJson(row)
        +toJson(order)
    }

    KanbanBloc --> KanbanState : emits
    KanbanBloc --> KanbanEvent : handles
    KanbanLoaded --> KanbanBoard : board
    KanbanLoaded --> KanbanBoard : savedBoard
    KanbanBoard "1" *-- "many" Folder : folders
    KanbanBoard "1" *-- "many" Task : tasks
    Folder --> Task : taskIds (ordered refs)
```

`KanbanBoard.serialize()` produces a flat list of `{indicator_to_mo_id, parent_id, order}` for every task. The save logic diffs this against the same call on `savedBoard` — only the delta reaches the API.

---

### Widget Tree

```mermaid
classDiagram
    direction TB

    class App {
        +BlocProvider~KanbanBloc~
    }

    class KanbanScreen {
        +BlocConsumer~KanbanBloc~
        -bool _justSaved
        -Timer _savedFadeTimer
        -ScrollController _boardScrollController
        +_statusIndicator() Widget
        +_navigateToFolder(folderId)
    }

    class Sidebar {
        +KanbanBoard board
        +void onNavigate(folderId)
        -Map~int,bool~ _expanded
        -_folderSection() DragTarget
        -_taskRow() Draggable
        -_insertionTarget() DragTarget
    }

    class BoardView {
        +KanbanBoard board
        +ScrollController scrollController
    }

    class ColumnHeader {
        +int folderId
        +int taskCount
        +Color color
    }

    class TaskCard {
        +Task task
        +Color color
    }

    class EmptyColumn

    App --> KanbanScreen
    KanbanScreen --> Sidebar : when sidebar open
    KanbanScreen --> BoardView
    BoardView --> ColumnHeader : per folder
    BoardView --> TaskCard : per task
    BoardView --> EmptyColumn : when folder is empty
```

`KanbanScreen` uses a `BlocConsumer`: the **builder** rebuilds the UI on every state change; the **listener** fires only when a save completes to show the status indicator or error snackbar — avoiding unnecessary rebuilds from unrelated state transitions.

---

### API Request Strategy

The save endpoint accepts **one field per request**. A full board change can require up to N×2 API calls. The strategy below minimises wall-clock time while respecting server constraints.

> **Constraint 1:** `order` must be written after `parent_id` for the same task — otherwise the server applies the new order value while the task is still in the old folder, causing 400 errors or silent data corruption.
>
> **Constraint 2:** Concurrent `order` writes to the same folder risk uniqueness collisions. Tasks in *different* folders are fully independent.

```mermaid
flowchart TD
    A([SaveChanges triggered]) --> B[Serialize current board\nO of N]
    B --> C[Diff vs savedBoard snapshot\nO of N]
    C --> D{Any changes?}
    D -- No --> Z([No-op])
    D -- Yes --> E

    subgraph P1 ["⚡ Phase 1 — parent_id saves — fully parallel"]
        E[Launch all parent_id calls simultaneously]
        E --> F[await Future.wait]
        F --> G{Error on any call?}
        G -- Yes --> H[Add to failedIds, continue]
        G -- No --> I[All parent_id committed]
        H --> I
    end

    I --> J[Group order changes by new folder]

    subgraph P2 ["⚡ Phase 2 — order saves — parallel across folders, sequential within"]
        J --> K1["Folder A: task₁ → task₂ → task₃"]
        J --> K2["Folder B: task₁ → task₂"]
        J --> K3["Folder C: ..."]
        K1 & K2 & K3 --> L[await Future.wait all chains]
    end

    L --> M{Any failedIds?}
    M -- Yes --> N[Revert failed tasks to\nsavedBoard positions]
    M -- No --> O
    N --> O[Emit updated board + savedBoard\nhasPendingChanges = board != savedBoard]
```

**Time improvement**

| Scenario | Sequential | Two-phase parallel |
|---|---|---|
| N tasks, 1 folder | N × T | T + N × T |
| N tasks, K equal folders | N × T | T + (N/K) × T |
| 20 tasks, 4 folders | ~8 s* | ~1.2 s* |

*Estimated at T = 200 ms per call.*

**Autosave debounce**

A `Timer` in `KanbanBloc` fires `SaveChanges` 400 ms after the last drag. Each new drag resets the timer, grouping rapid moves into a single save.

```
drag ── drag ── drag ──400ms──► SaveChanges
                 ↑ timer resets each time
```

---

## Problems & Solutions

### 1. Concurrent writes causing silent data loss

**Problem:** The original save used `Future.wait()` across all calls simultaneously. When many tasks changed, the server received concurrent `order` writes for the same folder. Tasks racing for the same order slot caused silent last-write-wins drops — the API returned OK but the data did not actually persist.

**Solution:** Introduced the two-phase strategy: `parent_id` saves are safe to fully parallelise (independent rows), but `order` saves are grouped by folder and run sequentially within each group. Folders themselves run in parallel. This eliminates intra-folder race conditions while recovering most of the speed lost from strict sequentialisation.

---

### 2. 400 error creating an infinite save loop

**Problem:** Certain tasks carry a server-side constraint rejecting `parent_id` changes ("The metric folder cannot be changed"). When this occurred, the save aborted, `savedBoard` was never updated, `hasPendingChanges` remained `true`, and the next autosave hit the same 400 — an unbreakable loop.

**Solution:** `parent_id` failures no longer abort the save. The failed task ID is collected in `failedIds` and the operation continues for all other tasks. After both phases, `revertFailed()` moves each rejected task back to its original position in both `board` and `savedBoard`. Because both boards now agree on that task's position, `hasPendingChanges` evaluates to `false` for it and it is never retried.

---

### 3. hasPendingChanges incorrectly true on no-op drags

**Problem:** `hasPendingChanges` was hardcoded to `true` on every `MoveTask` and `ReorderTask` event — including when a task was dropped in the same spot or moved and then moved back.

**Solution:** After each mutation, `hasPendingChanges` is computed as `newBoard != savedBoard`. `KanbanBoard` implements `Equatable` with deep comparison across `folderIds`, `folders`, and `tasks`, so no-op and fully-reverted moves correctly evaluate to `false` at zero extra cost.

---

### 4. Manual save button replaced with autosave

**Problem:** Requiring a button press after every drag adds unnecessary friction. The underlying save logic was already designed to handle mid-save drags by tracking `latest.board` separately from `current.board`, so a manual trigger offered no technical advantage.

**Solution:** The FAB was removed entirely. A debounced timer fires `SaveChanges` 400 ms after the last change. A minimal AppBar indicator shows a spinner during save and a checkmark for 2 seconds on success.

---

### 5. Non-deterministic column order on load

**Problem:** `fromApiTasks` built the folder map by iterating over raw API response rows. The column order on the board was therefore dependent on server response ordering — arbitrary and inconsistent between sessions.

**Solution:** After grouping tasks by `parent_id`, folder entries are explicitly sorted ascending by folder ID before the map is constructed, giving a stable and reproducible default column order.
