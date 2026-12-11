import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:car/api/api_client.dart';
import 'package:car/screens/login_screen.dart';

void main() {
  testWidgets('Показывает форму входа АвтоПомощника', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(apiClient: ApiClient())),
    );

    expect(find.text('АвтоПомощник'), findsOneWidget);
    expect(find.text('Войти'), findsOneWidget);
    expect(find.text('Логин'), findsOneWidget);
    expect(find.text('Пароль'), findsOneWidget);
  });
}
