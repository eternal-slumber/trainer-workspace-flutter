Первый проход переноса Trainer Workspace во Flutter выполнен 15 ноября 2026 года. Laravel/React использован только как источник структуры и оформления; файлы веб-проекта не изменялись.

Это отчёт о первом проходе. Следующий этап завершён отдельно: [Bottom Tab Bar и мобильная навигация](../mobile-navigation/README.md).

Рабочая область содержит шесть разделов. Существующие репозитории, формы, валидация, архивирование, история, редактор блоков, завершение планов, заметки, авторизация и лабораторные инструменты сохранены. WebView и новые сетевые операции не добавлялись.

| React | Flutter | Направление будущей нижней навигации |
|---|---|---|
| dashboard | OverviewScreen: сегодня, ближайшие шесть дней, быстрый статус | Обзор |
| calendar | CalendarScreen: выбор месяца/дня, дневной список, существующая форма занятия | Календарь |
| trainees | SubjectListScreen(resource: trainees), существующие карточка и форма | Клиенты |
| training-groups | SubjectListScreen(resource: training-groups), существующие карточка и форма | Ещё |
| exercises | ExerciseLibraryScreen, ExerciseDetailScreen, новый ExerciseEditorScreen | Ещё |
| training-plans | PlanListScreen, существующие PlanDetailScreen и PlanEditorScreen | Ещё |

`workspace_tabs.dart` разделён на экраны и общую карточку TrainingTile; старого DefaultTabController больше нет. Общие SectionHeading и StatusBadge находятся рядом с существующими RecordListPane, RecordView и DraftInput. Светлая и тёмная темы задаются в app_theme.dart; используется системный шрифт с кириллицей. Русская локализация системных диалогов подключена через flutter_localizations из SDK.

HomeScreen владеет одним WorkspaceRepository на сеанс. Он также владеет ExerciseRepository: тот же экземпляр используется библиотекой, формой упражнения и выбором упражнения в редакторе плана. Сохранённый план хранит снимок упражнения, поэтому последующие правки библиотеки не переписывают историю плана. Демоизменения сохраняются в памяти до конца сеанса. Новая запись упражнения проходит локальную валидацию; системные упражнения доступны только для чтения; серверный режим не допускает mock-записи.

Готовность к Bottom Tab Bar: четыре направления определены в WorkspaceSection (название, маршрут, иконка). Выбор раздела отделён от его содержимого. IndexedStack сохраняет состояние корневых экранов; для нижней панели можно использовать существующий _select и _section.index. Сейчас переключение выполняется меню, вложенные страницы используют существующий общий Navigator и MaterialPageRoute. Независимые стеки вкладок и deep links на этом этапе не реализованы.

Проверки завершены:

- `flutter analyze`: No issues found.
- `flutter test`: 124 теста прошли, без исключений и предупреждений о пропущенных нажатиях.
- Debug APK успешно собран и запущен: Flutter 3.47.7 / Dart 3.13.5, Android API 37, arm64.
- Widget-тесты: все шесть разделов при ширине 320 px, высоте 568 px, тексте ×1 и ×2, в обеих темах; форма упражнения с имитацией открытой клавиатуры.
- Новые сценарии: выбор дня в месячной сетке и возврат к сегодняшним занятиям; создание/редактирование упражнения через UI; обновление поиска после mock-записи; добавление упражнения в план и сохранение снимка; отказ в изменении системной записи; смена сеанса; выбор занятия для плана и отмена без записи.
- Сохранены проверки авторизации и выхода, архивирования, редактирования, завершения планов и заметок, native-материалов, жестов и других лабораторных сценариев.
- На Android-эмуляторе визуально проверены шесть разделов и «Ещё» в светлой и тёмной темах: 1080×2400, плотность 420 dpi (примерно 411 dp по ширине).
- Дополнительно: 840×1680 при 420 dpi (320 dp), системный текст ×1,5, форма клиента с обычной экранной клавиатурой в обеих темах и прокруткой до кнопки сохранения. В существующей форме ручная прокрутка скрывает клавиатуру. Временные параметры размера, текста и ввода эмулятора восстановлены.

Скриншоты сняты с работающего Android-приложения:

| Экран | Светлая тема | Тёмная тема |
|---|---|---|
| Обзор | [PNG](screenshots/overview-light.png) | [PNG](screenshots/overview-dark.png) |
| Календарь | [PNG](screenshots/calendar-light.png) | [PNG](screenshots/calendar-dark.png) |
| Клиенты | [PNG](screenshots/clients-light.png) | [PNG](screenshots/clients-dark.png) |
| Группы | [PNG](screenshots/groups-light.png) | [PNG](screenshots/groups-dark.png) |
| Упражнения | [PNG](screenshots/exercises-light.png) | [PNG](screenshots/exercises-dark.png) |
| Планы тренировок | [PNG](screenshots/plans-light.png) | [PNG](screenshots/plans-dark.png) |
| Ещё | [PNG](screenshots/more-light.png) | [PNG](screenshots/more-dark.png) |

Дополнительные проверки: [320 dp и крупный текст](screenshots/clients-small-large-text-dark.png), [клавиатура / светлая](screenshots/form-small-keyboard-light.png), [клавиатура / тёмная](screenshots/form-small-keyboard-dark.png), [прокрутка формы](screenshots/form-small-scrolled-dark.png).

Ограничения этапа:

- Mock-записи теряются при завершении сеанса или перезапуске приложения; синхронизации и нового постоянного хранилища нет.
- Laravel API и AI-генерация не подключались. Существующий серверный режим и контракт авторизации сохранены; интеграция с настоящим сервером не проверялась.
- «Память тренера» в демокарточке — демонстрационный блок для чтения; генерация и редактирование памяти не реализованы.
- Нет недельной часовой сетки, drag-and-drop и resize. Календарь использует часовой пояс устройства и диапазон 2000–2100; индикаторы занятости внутри месячных ячеек не добавлялись.
- Bottom Tab Bar пока отсутствует; вложенные страницы используют общий стек. Группы и планы сохраняют фильтры при возврате из карточки, но после закрытия самого раздела его экран создаётся заново.
- Тема следует настройке ОС. Учебный экран «Оформление» по-прежнему меняет только свой предпросмотр.
- iOS, физическое устройство, реальная камера/геолокация и полный ручной прогон native-лабораторных сценариев не проверялись. Их существующие автоматизированные Flutter-проверки проходят.

Перечень изменённых файлов (без PNG):

| Статус | Файл |
|---|---|
| Изменён | [README.md](../../README.md) |
| Добавлен | [docs/mobile-transfer/README.md](README.md) |
| Изменён | [lib/app/app.dart](../../lib/app/app.dart) |
| Добавлен | [lib/app/workspace_section.dart](../../lib/app/workspace_section.dart) |
| Изменён | [lib/core/theme/app_theme.dart](../../lib/core/theme/app_theme.dart) |
| Изменён | [lib/features/auth/presentation/welcome_screen.dart](../../lib/features/auth/presentation/welcome_screen.dart) |
| Изменён | [lib/features/exercises/data/exercise_repository.dart](../../lib/features/exercises/data/exercise_repository.dart) |
| Изменён | [lib/features/exercises/presentation/exercise_detail_screen.dart](../../lib/features/exercises/presentation/exercise_detail_screen.dart) |
| Добавлен | [lib/features/exercises/presentation/exercise_editor_screen.dart](../../lib/features/exercises/presentation/exercise_editor_screen.dart) |
| Изменён | [lib/features/exercises/presentation/exercise_library_screen.dart](../../lib/features/exercises/presentation/exercise_library_screen.dart) |
| Изменён | [lib/features/exercises/presentation/exercise_search_controller.dart](../../lib/features/exercises/presentation/exercise_search_controller.dart) |
| Изменён | [lib/features/home/presentation/home_screen.dart](../../lib/features/home/presentation/home_screen.dart) |
| Изменён | [lib/features/workspace/data/workspace_repository.dart](../../lib/features/workspace/data/workspace_repository.dart) |
| Добавлен | [lib/features/workspace/presentation/calendar_screen.dart](../../lib/features/workspace/presentation/calendar_screen.dart) |
| Добавлен | [lib/features/workspace/presentation/overview_screen.dart](../../lib/features/workspace/presentation/overview_screen.dart) |
| Изменён | [lib/features/workspace/presentation/plan_editor_screen.dart](../../lib/features/workspace/presentation/plan_editor_screen.dart) |
| Добавлен | [lib/features/workspace/presentation/plan_list_screen.dart](../../lib/features/workspace/presentation/plan_list_screen.dart) |
| Добавлен | [lib/features/workspace/presentation/subject_list_screen.dart](../../lib/features/workspace/presentation/subject_list_screen.dart) |
| Изменён | [lib/features/workspace/presentation/subject_screens.dart](../../lib/features/workspace/presentation/subject_screens.dart) |
| Добавлен | [lib/features/workspace/presentation/training_tile.dart](../../lib/features/workspace/presentation/training_tile.dart) |
| Удалён; содержимое извлечено | `lib/features/workspace/presentation/workspace_tabs.dart` |
| Изменён | [lib/features/workspace/presentation/workspace_widgets.dart](../../lib/features/workspace/presentation/workspace_widgets.dart) |
| Изменён | [pubspec.lock](../../pubspec.lock) |
| Изменён | [pubspec.yaml](../../pubspec.yaml) |
| Изменён | [test/features/auth/presentation/lab_01_test.dart](../../test/features/auth/presentation/lab_01_test.dart) |
| Добавлен | [test/features/exercises/exercise_mock_test.dart](../../test/features/exercises/exercise_mock_test.dart) |
| Изменён | [test/features/gestures/gesture_test.dart](../../test/features/gestures/gesture_test.dart) |
| Изменён | [test/features/schedule/data/training_repository_test.dart](../../test/features/schedule/data/training_repository_test.dart) |
| Изменён | [test/features/schedule/training_form_test.dart](../../test/features/schedule/training_form_test.dart) |
| Добавлен | [test/features/workspace/mobile_workspace_test.dart](../../test/features/workspace/mobile_workspace_test.dart) |
| Изменён | [test/features/workspace/workspace_screens_test.dart](../../test/features/workspace/workspace_screens_test.dart) |
