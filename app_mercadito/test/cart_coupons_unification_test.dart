import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_mercadito/data/global_state.dart';
import 'package:app_mercadito/screens/cart_screen.dart';
import 'package:app_mercadito/services/coupons_service.dart';
import 'package:app_mercadito/theme/app_theme.dart';

void main() {
  setUp(() {
    // Reset globalCart with correct schema
    globalCart.value = [
      {
        'name': 'Granja El Sol',
        'isVerified': true,
        'delivery': 'Entrega Estimada: 30-45 min',
        'payment_method': 'Efectivo contra entrega',
        'coupon': null,
        'items': [
          {
            'name': 'Tomates Manzano',
            'quality': 'Primera Calidad',
            'price_per_unit': 45.0,
            'selected_unit': 'LIBRA',
            'available_units': ['UNIDAD', 'LIBRA'],
            'quantity': 10,
            'selected': true,
            'tags': ['Orgánico'],
            'img': 'https://example.com/tomates.png',
          },
        ],
      },
    ];

    // Ensure seed buyer coupons are active
    CouponsService.instance.activeBuyerCouponsNotifier.value = [
      CouponsService.instance.coupons.firstWhere((c) => c.code == 'VERDE15'),
      CouponsService.instance.coupons.firstWhere((c) => c.code == 'ORGANICOS'),
      CouponsService.instance.coupons.firstWhere((c) => c.code == 'COSECHA10'),
    ];
  });

  testWidgets(
    'CartScreen modal displays active buyer coupons from CouponsService and selects coupon',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: CartScreen(),
          ),
        ),
      );

      // Settle loading timer
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(find.text('Confirma tu Negociación'), findsOneWidget);
      expect(find.text('Granja El Sol'), findsOneWidget);

      // Find the ELEGIR button to open coupons bottom sheet
      final elegirFinder = find.text('ELEGIR');
      expect(elegirFinder, findsOneWidget);

      await tester.ensureVisible(elegirFinder);
      await tester.tap(elegirFinder);
      await tester.pumpAndSettle();

      // Verify bottom sheet title and coupons match CouponsService
      expect(find.text('Cupones Disponibles'), findsOneWidget);
      expect(find.text('15% OFF'), findsOneWidget);
      expect(find.textContaining('VERDE15'), findsWidgets);
      expect(find.text('RD\$ 250 DTO'), findsOneWidget);
      expect(find.textContaining('ORGANICOS'), findsWidgets);
      expect(find.text('10% OFF'), findsOneWidget);
      expect(find.textContaining('COSECHA10'), findsWidgets);

      // Tap 'Seleccionar' on first coupon (VERDE15)
      final selectButtons = find.text('Seleccionar');
      expect(selectButtons, findsWidgets);

      await tester.tap(selectButtons.first);
      await tester.pumpAndSettle();

      // Bottom sheet should be dismissed, and active coupon displayed in cart
      expect(find.text('Cupones Disponibles'), findsNothing);
      expect(find.text('Cupón Activo: VERDE15'), findsOneWidget);
      expect(globalCart.value[0]['coupon'], 'VERDE15');
    },
  );
}
