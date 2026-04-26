# Канбан-доска — KPI Drive

Flutter-приложение с канбан-доской, которое читает и сохраняет данные задач через REST API KPI Drive. Задачи можно перетаскивать между папками и менять порядок внутри них. Все изменения автоматически сохраняются в фоне. Поддерживается полная история отмены и повтора действий.

---

## Задача

Создать интерактивную канбан-доску на основе API KPI Drive. Доска должна:
- Загружать задачи, сгруппированные по папке (`parent_id`) и отсортированные по `order`
- Поддерживать перетаскивание задач внутри колонок и между ними
- Поддерживать перетаскивание самих колонок
- Сохранять каждое изменение на сервере
- Поддерживать отмену и повтор любого действия на доске

### API

**Базовый URL:** `https://api.dev.kpi-drive.ru/_api`  
**Авторизация:** `Authorization: Bearer <token>` (загружается из `assets/.env`)

| Назначение | Endpoint | Метод |
|---|---|---|
| Загрузка задач | `/indicators/get_mo_indicators` | POST (FormData) |
| Сохранение поля | `/indicators/save_indicator_instance_field` | POST (FormData) |

**Параметры запроса на загрузку**
```
period_start    2026-04-01
period_end      2026-04-30
period_key      month
requested_mo_id 42
behaviour_key   task,kpi_task
response_fields name,indicator_to_mo_id,parent_id,order
auth_user_id    40
```

**Параметры запроса на сохранение** *(одно поле за запрос — ключевое ограничение API, которое определяет всю стратегию сохранения)*
```
period_start       2026-04-01
period_end         2026-04-30
period_key         month
indicator_to_mo_id <id задачи>
field_name         parent_id | order
field_value        <новое значение>
auth_user_id       40
```

---

## Решение

### Зависимости

| Пакет | Версия | Роль |
|---|---|---|
| `flutter_bloc` | ^9.1.1 | Управление состоянием (паттерн BLoC) |
| `dio` | ^5.9.2 | HTTP-клиент с поддержкой FormData |
| `equatable` | ^2.0.8 | Равенство значений для моделей и состояний — используется в логике diff и сравнении при отмене |
| `either_dart` | ^1.0.0 | Функциональная обработка ошибок; вызовы API возвращают `Either<String, T>` вместо исключений |
| `flutter_dotenv` | ^6.0.1 | Загрузка Bearer-токена из `.env` во время выполнения |
| `drag_and_drop_lists` | ^0.4.2 | Горизонтальная доска с перетаскиваемыми колонками и элементами |

---

## Стиль

Визуальный стиль следует дизайн-языку KPI Drive: тёмные фоны, контрастные акцентные цвета и карточки в стиле глассморфизма.

| Токен | Hex | Использование |
|---|---|---|
| `black` | `#0A0A0A` | Фон приложения |
| `grey` | `#333333` | Боковая панель, фон колонок |
| `lime` | `#01FF00` | Состояния успеха, акценты папок |
| `blue` | `#0200FF` | Индикаторы загрузки, акценты |
| `red` | `#F6423D` | Состояния ошибок, акценты папок |
| `yellow` | `#FFEB3A` | Акценты папок |
| `white` | `#FFFFFF` | Текст и рамки |

Карточки задач используют `BackdropFilter` (размытие σ=10) с полупрозрачной заливкой на основе цвета папки, создавая эффект глассморфизма, который визуально привязывает каждую карточку к своей колонке.

---

## Архитектура

### Управление состоянием и модели

Приложение использует паттерн BLoC. Bloc получает события (действия пользователя), обновляет неизменяемую модель `KanbanBoard` и генерирует новые состояния. `KanbanLoaded` содержит четыре ключевых поля: `board` (то, что видит пользователь), `savedBoard` (последнее подтверждённое серверное состояние для diff-сохранения) и стеки `history`/`future` для отмены/повтора.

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
    class UndoChange
    class RedoChange

    KanbanEvent <|-- LoadBoard
    KanbanEvent <|-- MoveTask
    KanbanEvent <|-- ReorderTask
    KanbanEvent <|-- MoveFolder
    KanbanEvent <|-- SaveChanges
    KanbanEvent <|-- UndoChange
    KanbanEvent <|-- RedoChange

    class KanbanState {
        <<abstract>>
    }
    class KanbanInitial
    class KanbanLoading
    class KanbanLoaded {
        +KanbanBoard board
        +KanbanBoard savedBoard
        +List~KanbanBoard~ history
        +List~KanbanBoard~ future
        +bool hasPendingChanges
        +bool isSaving
        +String? saveError
        +bool canUndo
        +bool canRedo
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
        +_onUndo()
        +_onRedo()
        -_scheduleAutoSave()
        -_pushHistory()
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

    KanbanBloc --> KanbanState : генерирует
    KanbanBloc --> KanbanEvent : обрабатывает
    KanbanLoaded --> KanbanBoard : board
    KanbanLoaded --> KanbanBoard : savedBoard
    KanbanLoaded --> KanbanBoard : стек history
    KanbanLoaded --> KanbanBoard : стек future
    KanbanBoard "1" *-- "many" Folder : folders
    KanbanBoard "1" *-- "many" Task : tasks
    Folder --> Task : taskIds (упорядоченные ссылки)
```

`KanbanBoard.serialize()` формирует плоский список `{indicator_to_mo_id, parent_id, order}` для каждой задачи. Логика сохранения сравнивает его с аналогичным вызовом на `savedBoard` — в API попадает только дельта.

Стеки `history` и `future` хранят неизменяемые снимки `KanbanBoard`. Поскольку модель неизменяема, а оператор spread в Dart разделяет неизменившиеся ссылки, каждая запись в истории выделяет память только для изменившихся частей доски — не полную глубокую копию.

---

### Дерево виджетов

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
        note: Заголовок AppBar содержит центрированный текст\nс кнопками отмены/повтора справа через AnimatedOpacity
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
    KanbanScreen --> Sidebar : когда боковая панель открыта
    KanbanScreen --> BoardView
    BoardView --> ColumnHeader : для каждой папки
    BoardView --> TaskCard : для каждой задачи
    BoardView --> EmptyColumn : когда папка пуста
```

`KanbanScreen` использует `BlocConsumer`: **builder** перестраивает UI при каждом изменении состояния; **listener** срабатывает только когда сохранение завершается, чтобы показать индикатор статуса или snackbar с ошибкой. Кнопки отмены/повтора находятся внутри заголовка AppBar и всегда присутствуют в разметке — они плавно появляются/скрываются через `AnimatedOpacity`, поэтому текст заголовка никогда не смещается.

---

### Стратегия API-запросов

Endpoint сохранения принимает **одно поле за запрос**. Полное изменение доски может потребовать до N×2 API-вызовов. Стратегия ниже минимизирует реальное время выполнения при соблюдении ограничений сервера.

> **Ограничение 1:** `order` должен записываться после `parent_id` для той же задачи — иначе сервер применяет новое значение порядка пока задача ещё в старой папке, что вызывает ошибки 400 или тихую порчу данных.
>
> **Ограничение 2:** Параллельная запись `order` в одну папку рискует коллизиями уникальности. Задачи в *разных* папках полностью независимы.

```mermaid
flowchart TD
    A([SaveChanges запущен]) --> B[Сериализация текущей доски\nO от N]
    B --> C[Diff с снимком savedBoard\nO от N]
    C --> D{Есть изменения?}
    D -- Нет --> Z([Нет операции])
    D -- Да --> E

    subgraph P1 ["⚡ Фаза 1 — сохранение parent_id — полностью параллельно"]
        E[Запуск всех вызовов parent_id одновременно]
        E --> F[await Future.wait]
        F --> G{Ошибка в каком-либо вызове?}
        G -- Да --> H[Добавить в failedIds, продолжить]
        G -- Нет --> I[Все parent_id зафиксированы]
        H --> I
    end

    I --> J[Группировка изменений order по новой папке]

    subgraph P2 ["⚡ Фаза 2 — сохранение order — параллельно между папками, последовательно внутри"]
        J --> K1["Папка A: задача₁ → задача₂ → задача₃"]
        J --> K2["Папка B: задача₁ → задача₂"]
        J --> K3["Папка C: ..."]
        K1 & K2 & K3 --> L[await Future.wait всех цепочек]
    end

    L --> M{Есть failedIds?}
    M -- Да --> N[Откат упавших задач к\nпозициям из savedBoard]
    M -- Нет --> O
    N --> O[Выпустить обновлённые board + savedBoard\nhasPendingChanges = board != savedBoard]
```

**Улучшение по времени**

| Сценарий | Последовательно | Двухфазный параллельный |
|---|---|---|
| N задач, 1 папка | N × T | T + N × T |
| N задач, K равных папок | N × T | T + (N/K) × T |
| 20 задач, 4 па��ки | ~8 с* | ~1,2 с* |

*Оценка при T = 200 мс на вызов.*

**Дебаунс автосохранения**

`Timer` в `KanbanBloc` запускает `SaveChanges` через 2 секунды после последнего перетаскивания. Каждое новое перетаскивание сбрасывает таймер, объединяя быстрые перемещения в одно сохранение.

```
перетаск. ── перетаск. ── перетаск. ──2с──► SaveChanges
                  ↑ таймер сбрасывается каждый раз
```

---

### Отмена / Повтор

Каждая мутация доски (перемещение задачи, изменение порядка, перемещение папки) добавляет предыдущий `KanbanBoard` в стек `history` перед выпуском нового состояния. Любое действие очищает стек `future`. Отмена извлекает из `history` и добавляет в `future`; повтор делает обратное.

```
Действие A → Действие B → Действие C      (текущее: C)
history: [A, B]   future: []

Отмена →
history: [A]      future: [B]       (текущее: B)

Отмена →
history: []       future: [A, B]    (текущее: A — исходное)

Повтор →
history: [A]      future: [B]       (текущее: снова B)

Новое Действие D →
history: [A, B]   future: []        (текущее: D — стек повтора очищен)
```

История ограничена 50 записями для контроля памяти. Поскольку `KanbanBoard` неизменяем и Dart разделяет неизменившиеся ссылки на Map, каждая запись занимает мало памяти. Отмена/повтор естественно интегрируются с автосохранением — если итоговая доска отличается от `savedBoard`, таймер дебаунса срабатывает и сервер обновляется автоматически.

---

## Проблемы и решения

### 1. Параллельные записи вызывают тихую потерю данных

**Проблема:** Исходное сохранение использовало `Future.wait()` для всех вызовов одновременно. При большом количестве изменённых задач сервер получал параллельные записи `order` для одной папки. Задачи, конкурирующие за один слот порядка, вызывали тихое затирание по принципу «последняя запись побеждает» — API возвращал OK, но данные фактически не сохранялись.

**Решение:** Введена двухфазная стратегия: сохранение `parent_id` можно полностью распараллелить (независимые строки), а сохранение `order` группируется по папкам и выполняется последовательно внутри каждой группы. Сами папки обрабатываются параллельно. Это устраняет внутрипапочные гонки, сохраняя большую часть скорости по сравнению со строго последовательным подходом.

---

### 2. Ошибка 400 создаёт бесконечный цикл сохранения

**Проблема:** Некоторые задачи имеют серверное ограничение, отклоняющее изменение `parent_id` («The metric folder cannot be changed»). При возникновении этой ошибки сохранение прерывалось, `savedBoard` не обновлялся, `hasPendingChanges` оставался `true`, и следующее автосохранение снова попадало на тот же 400 — неразрываемый цикл.

**Решение:** Сбой `parent_id` больше не прерывает сохранение. ID упавшей задачи собирается в `failedIds` и операция продолжается для всех остальных задач. После обеих фаз `revertFailed()` возвращает каждую отклонённую задачу на её исходную позицию — как в `board`, так и в `savedBoard`. Поскольку обе доски теперь согласованы по позиции этой задачи, `hasPendingChanges` вычисляется как `false` для неё и повторных попыток не происходит.

---

### 3. hasPendingChanges некорректно срабатывает на нейтральных перетаскиваниях

**Проблема:** `hasPendingChanges` жёстко устанавливался в `true` при каждом событии `MoveTask` и `ReorderTask` — включая случаи, когда задача бросалась на то же место или перемещалась и возвращалась обратно.

**Решение:** После каждой мутации `hasPendingChanges` вычисляется как `newBoard != savedBoard`. `KanbanBoard` реализует `Equatable` с глубоким сравнением по `folderIds`, `folders` и `tasks`, поэтому нейтральные и полностью отменённые перемещения корректно дают `false` без дополнительных затрат. Этот же механизм обеспечивает правильное снятие флага при отмене всех изменений до последнего сохранённого состояния.

---

### 4. Кнопка сохранения заменена на автосохранение

**Проблема:** Требование нажимать кнопку после каждого перетаскивания создаёт лишнее трение. Логика сохранения уже была спроектирована для обработки перетаскиваний во время сохранения через отдельное отслеживание `latest.board` и `current.board`, поэтому ручной триггер не давал технического преимущества.

**Решение:** FAB убран полностью. Таймер с дебаунсом запускает `SaveChanges` через 2 секунды после последнего изменения. Минималистичный индикатор в AppBar показывает спиннер во время сохранения и галочку на 2 секунды после успеха.

---

### 5. Недетерминированный порядок колонок при загрузке

**Проблема:** `fromApiTasks` строил карту папок, итерируясь по сырым строкам ответа API. Порядок колонок на доске зависел от порядка ответа сервера — произвольного и непоследовательного между сессиями.

**Решение:** После группировки задач по `parent_id` записи папок явно сортируются по возрастанию ID папки перед построением карты, что даёт стабильный и воспроизводимый порядок колонок по умолчанию.
