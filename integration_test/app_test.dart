
import 'package:car/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Android: вход, создание автомобиля, добавление ТО и удаление тестового автомобиля',
    (tester) async {
      await tester.pumpWidget(const AutoHelperApp());

      // Ожидаем экран авторизации или список автомобилей.
      await _pumpUntilAny(
        tester,
        [
          find.text('Войти'),
          find.byTooltip('Выйти'),
        ],
      );

      // Если сессия уже сохранена, завершаем её.
      final logoutButton = find.byTooltip('Выйти');

      if (logoutButton.evaluate().isNotEmpty) {
        await _pumpUntilNoProgressIndicator(tester);

        await _tapSafely(tester, logoutButton);

        await _pumpUntilFound(tester, find.text('Войти'));
        await _settleTransitions(tester);
      }

      // Авторизация.
      final loginFields = find.byType(TextFormField);

      await tester.enterText(
        loginFields.at(0),
        'student1',
      );

      await tester.enterText(
        loginFields.at(1),
        'Auto12345!',
      );

      await _tapSafely(
        tester,
        find.text('Войти'),
      );

      await _pumpUntilFound(
        tester,
        find.text('Добавить авто'),
      );

      await _pumpUntilNoProgressIndicator(tester);
      await _settleTransitions(tester);

      final stamp = DateTime.now().millisecondsSinceEpoch;

      const brand = 'Тест';
      final model = 'E2E$stamp';
      final carName = '$brand $model';
      final description = 'Интеграционная проверка ТО $stamp';

      // Создаём временный автомобиль.
      await _tapSafely(
        tester,
        find.text('Добавить авто'),
      );

      await _pumpUntilFound(
        tester,
        find.text('Новый автомобиль'),
      );

      await _settleTransitions(tester);

      final carFields = find.byType(TextFormField);

      await tester.enterText(carFields.at(0), brand);
      await tester.enterText(carFields.at(1), model);
      await tester.enterText(carFields.at(2), '2020');
      await tester.enterText(carFields.at(3), '0');

      // Сохраняем автомобиль.
      final addCarButton = find.text('Добавить автомобиль');

      await _pumpUntilFound(tester, addCarButton);

      await _tapSafely(tester, addCarButton);

      await _pumpUntilFound(
        tester,
        find.text(carName),
      );

      await _pumpUntilNoProgressIndicator(tester);
      await _settleTransitions(tester);

      // Открываем созданную карточку автомобиля.
      final createdCar = find.text(carName);

      await _tapSafely(tester, createdCar);

      // Переходим к добавлению обслуживания.
      final addMaintenanceButton =
          find.text('Добавить ТО или ремонт');

      await _scrollToFinder(
        tester,
        addMaintenanceButton,
      );

      await _tapSafely(
        tester,
        addMaintenanceButton,
      );

      await _pumpUntilFound(
        tester,
        find.text('Новая запись обслуживания'),
      );

      await _settleTransitions(tester);

      // Заполняем форму ТО.
      final maintenanceFields = find.byType(TextFormField);

      expect(maintenanceFields, findsNWidgets(3));

      await tester.enterText(
        maintenanceFields.at(0),
        '1000',
      );

      await tester.enterText(
        maintenanceFields.at(1),
        description,
      );

      await tester.enterText(
        maintenanceFields.at(2),
        '1250',
      );

      // Сохраняем обслуживание.
      final saveRecordButton = find.text('Сохранить запись');

      await _tapSafely(
        tester,
        saveRecordButton,
      );

      // Проверяем появление записи.
      await _pumpUntilFound(
        tester,
        find.text(description),
      );

      await _settleTransitions(tester);

      expect(
        find.text(description),
        findsOneWidget,
      );

      // Удаляем временный автомобиль.
      final deleteCarButton = find.text('Удалить автомобиль');

      await _scrollToFinder(
        tester,
        deleteCarButton,
      );

      await _tapSafely(
        tester,
        deleteCarButton,
      );

      await _pumpUntilFound(
        tester,
        find.text('Удалить автомобиль?'),
      );

      await _settleTransitions(tester);

      await _tapSafely(
        tester,
        find.text('Удалить').last,
      );

      // Проверяем возврат в гараж.
      await _pumpUntilFound(
        tester,
        find.text('Мой гараж'),
      );

      await _pumpUntilNoProgressIndicator(tester);
      await _settleTransitions(tester);

      expect(
        find.text(carName),
        findsNothing,
      );
    },
    timeout: const Timeout(
      Duration(minutes: 4),
    ),
  );
}

// Ожидание завершения анимаций переходов.
Future<void> _settleTransitions(
  WidgetTester tester,
) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 100),
  );
}

// Безопасное нажатие на кнопку.
Future<void> _tapSafely(
  WidgetTester tester,
  Finder finder,
) async {
  await _scrollToFinder(tester, finder);

  await _pumpUntilFound(tester, finder);

  // Прокручиваем ближайший родительский Scrollable.
  await tester.ensureVisible(finder);

  await tester.pump();

  // Проверяем, что элемент остался доступен.
  if (finder.evaluate().isEmpty) {
    throw TestFailure(
      'Элемент исчез перед нажатием: $finder',
    );
  }

  await tester.tap(finder);

  await tester.pump();
}

// Поиск и прокрутка до элемента.
Future<void> _scrollToFinder(
  WidgetTester tester,
  Finder finder, {
  double delta = 250,
  int maxScrolls = 40,
}) async {
  await _settleTransitions(tester);

  // Если элемент уже создан, используем ближайший Scrollable.
  if (finder.evaluate().isNotEmpty) {
    await tester.ensureVisible(finder);
    await tester.pump();
    return;
  }

  final scrollables = find.byType(Scrollable);

  if (scrollables.evaluate().isEmpty) {
    await _pumpUntilFound(tester, finder);
    await tester.ensureVisible(finder);
    await tester.pump();
    return;
  }

  // Используем внешний Scrollable, а не последний:
  // последний может принадлежать вложенному элементу.
  await tester.scrollUntilVisible(
    finder,
    delta,
    scrollable: scrollables.first,
    maxScrolls: maxScrolls,
  );

  await tester.pump();

  await _pumpUntilFound(tester, finder);
}

// Ожидание появления элемента.
Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 45),
}) async {
  final deadline = DateTime.now().add(timeout);

  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(
      const Duration(milliseconds: 250),
    );

    if (finder.evaluate().isNotEmpty) {
      return;
    }

    await Future<void>.delayed(
      const Duration(milliseconds: 100),
    );
  }

  throw TestFailure(
    'Не дождались появления элемента: $finder',
  );
}

// Ожидание одного из нескольких элементов.
Future<void> _pumpUntilAny(
  WidgetTester tester,
  List<Finder> finders, {
  Duration timeout = const Duration(seconds: 45),
}) async {
  final deadline = DateTime.now().add(timeout);

  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(
      const Duration(milliseconds: 250),
    );

    if (finders.any(
      (finder) => finder.evaluate().isNotEmpty,
    )) {
      return;
    }

    await Future<void>.delayed(
      const Duration(milliseconds: 100),
    );
  }

  throw TestFailure(
    'Не дождались ни одного из ожидаемых экранов.',
  );
}

// Ожидание завершения загрузки приложения.
Future<void> _pumpUntilNoProgressIndicator(
  WidgetTester tester, {
  Duration timeout = const Duration(seconds: 45),
}) async {
  final deadline = DateTime.now().add(timeout);

  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(
      const Duration(milliseconds: 250),
    );

    if (find
        .byType(CircularProgressIndicator)
        .evaluate()
        .isEmpty) {
      return;
    }

    await Future<void>.delayed(
      const Duration(milliseconds: 100),
    );
  }

  throw TestFailure(
    'Загрузка приложения не завершилась за отведённое время.',
  );
}
