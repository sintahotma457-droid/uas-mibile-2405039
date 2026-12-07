
import 'package:flutter_test/flutter_test.dart';
import 'package:tokoku/main.dart';

void main() {
  testWidgets('TokoKu menampilkan halaman login', (tester) async {
    await tester.pumpWidget(const TokoKuApp());

    expect(find.text('TokoKu'), findsOneWidget);
    expect(find.text('LOGIN'), findsOneWidget);
  });
}
