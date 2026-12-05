import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_mercadito/theme/app_theme.dart';
import 'package:app_mercadito/widgets/supplier_quick_view_bottom_sheet.dart';

void main() {
  testWidgets(
    'SupplierQuickViewBottomSheet displays Valoración, Ubicación, Negociaciones and Spanish bio',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: SingleChildScrollView(
              child: SupplierQuickViewBottomSheet(
                supplierData: {
                  'name': 'Ricardo Mendoza',
                  'negotiations': '342',
                },
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('VALORACIÓN'), findsOneWidget);
      expect(find.text('UBICACIÓN'), findsOneWidget);
      expect(find.text('NEGOCIACIONES'), findsOneWidget);
      expect(find.text('342'), findsOneWidget);
      expect(
        find.text(
          'Especialista en maíz blanco de primera calidad y vegetales orgánicos. 5 años de experiencia llevando cosechas frescas a tu mesa.',
        ),
        findsOneWidget,
      );

      expect(find.text('RATING'), findsNothing);
      expect(find.text('LOCATION'), findsNothing);
      expect(find.text('FOLLOWERS'), findsNothing);
    },
  );
}
