import 'dart:async';
import 'dart:io';
import 'package:app_mercadito/screens/order_history_screen.dart';
import 'package:app_mercadito/screens/profile_screen.dart';
import 'package:app_mercadito/services/user_session.dart';
import 'package:app_mercadito/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

class _TestHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _MockHttpClient();
}

class _MockHttpClient implements HttpClient {
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _MockHttpClientRequest();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientRequest implements HttpClientRequest {
  @override
  Future<HttpClientResponse> close() async => _MockHttpClientResponse();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientResponse implements HttpClientResponse {
  @override
  int get statusCode => 200;

  @override
  int get contentLength => _transparentImage.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.value(_transparentImage).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

final List<int> _transparentImage = [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49,
  0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06,
  0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44,
  0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, 0x0D,
  0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42,
  0x60, 0x82,
];

void main() {
  late String? savedRole;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    HttpOverrides.global = _TestHttpOverrides();
  });

  tearDownAll(() {
    HttpOverrides.global = null;
  });

  setUp(() {
    savedRole = UserSession.selectedRole;
    UserSession.selectedRole = 'comprador';
  });

  tearDown(() {
    UserSession.selectedRole = savedRole;
  });

  final Map<String, dynamic> completedOrder = {
    'id': 'ORD-39102',
    'invoice_no': '#FAC-39102',
    'date': '05 SEP 2023',
    'title': 'Miel de Abeja Orgánica (1L)',
    'seller': 'Rancho La Esmeralda',
    'quantity_label': '1 L',
    'initial_price': '\$15.00 / L',
    'final_price': '\$13.50 / L',
    'total_price': '\$13.50',
    'status': 'Completado',
    'imageUrl': 'https://example.com/miel.png',
  };

  final Map<String, dynamic> cancelledOrder = {
    'id': 'ORD-99110',
    'date': '15 SEP 2023',
    'title': 'Canasta de Verduras Mixtas',
    'seller': 'Huerto Urbano Beto',
    'quantity_label': '1 canasta',
    'initial_price': '\$24.00 / canasta',
    'cancel_reason': 'Sin acuerdo de precio',
    'status': 'Cancelado',
    'imageUrl': 'https://example.com/verduras.png',
  };

  group('InteractiveOrderCard multi-resolución y sin badges/solapamiento', () {
    final sizes = <Size>[
      const Size(320, 640),
      const Size(360, 800),
      const Size(412, 915),
      const Size(768, 1024),
    ];

    testWidgets(
      'Renderiza tarjeta completada y cancelada sin Positioned ni overlap en múltiples resoluciones (Día y Noche)',
      (tester) async {
        for (final size in sizes) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          for (final mode in [ThemeMode.light, ThemeMode.dark]) {
            await tester.runAsync(() async {
              await tester.pumpWidget(
                MaterialApp(
                  theme: AppTheme.lightTheme,
                  darkTheme: AppTheme.darkTheme,
                  themeMode: mode,
                  home: Scaffold(
                    body: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          InteractiveOrderCard(
                            order: completedOrder,
                            onProductTap: () {},
                            onProviderTap: () {},
                          ),
                          const SizedBox(height: 12),
                          InteractiveOrderCard(
                            order: cancelledOrder,
                            onProductTap: () {},
                            onProviderTap: () {},
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
              await GoogleFonts.pendingFonts();
            });
            await tester.pumpAndSettle();

            expect(find.text('Precio Inicial'), findsOneWidget);
            expect(find.text('PRECIO UNITARIO INICIAL'), findsNothing);
            expect(find.text('PRECIO FINAL NEGOCIADO'), findsOneWidget);
            expect(find.text('COMPLETADO'), findsOneWidget);
            expect(find.text('CANCELADO'), findsOneWidget);

            final completedStatus = find.byKey(
              const ValueKey('order_status_inline_completed'),
            );
            final cancelledStatus = find.byKey(
              const ValueKey('order_status_inline_cancelled'),
            );
            expect(completedStatus, findsOneWidget);
            expect(cancelledStatus, findsOneWidget);

            // Confirmar que los indicadores de estado ya no usan Positioned ni pill Container.
            expect(
              find.ancestor(
                of: completedStatus,
                matching: find.byType(Positioned),
              ),
              findsNothing,
            );
            expect(
              find.ancestor(
                of: cancelledStatus,
                matching: find.byType(Positioned),
              ),
              findsNothing,
            );

            // Confirmar que ningún indicador se superpone al título ni a los metadatos.
            final statusRect = tester.getRect(completedStatus);
            final titleRect = tester.getRect(
              find.text('Miel de Abeja Orgánica (1L)'),
            );
            final metaRect = tester.getRect(
              find.text('05 SEP 2023 • #FAC-39102'),
            );
            expect(statusRect.overlaps(titleRect), isFalse);
            expect(statusRect.overlaps(metaRect), isFalse);

            expect(tester.takeException(), isNull);
          }
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );
  });

  group('ProfileScreen y OrderHistoryScreen multi-resolución', () {
    testWidgets(
      'ProfileScreen muestra calificación sin badge ni emoji duplicado, Precio Inicial y sin overflow',
      (tester) async {
        for (final size in const [
          Size(320, 900),
          Size(360, 800),
          Size(768, 1024),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              home: const ProfileScreen(),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.text('¿Cómo lo califican los proveedores?'),
            findsOneWidget,
          );
          final ratingInline = find.byKey(
            const ValueKey('buyer_reputation_rating_inline'),
          );
          expect(ratingInline, findsOneWidget);
          expect(find.textContaining('⭐'), findsNothing);

          // Verificar que el historial muestra Precio Inicial y no PRECIO UNITARIO INICIAL.
          expect(find.text('Precio Inicial'), findsWidgets);
          expect(find.text('PRECIO UNITARIO INICIAL'), findsNothing);
          expect(tester.takeException(), isNull);

          await tester.pumpWidget(const SizedBox.shrink());
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets(
      'OrderHistoryScreen adapta tarjetas en móvil 360x800 y tablet 768x1024 sin overflow',
      (tester) async {
        for (final size in const [Size(360, 800), Size(768, 1024)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: const OrderHistoryScreen(),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Histórico de Negociaciones'), findsOneWidget);
          expect(find.text('Precio Inicial'), findsWidgets);
          expect(find.text('PRECIO UNITARIO INICIAL'), findsNothing);
          expect(tester.takeException(), isNull);

          await tester.pumpWidget(const SizedBox.shrink());
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets(
      'InteractiveOrderCard usa GoogleFonts PlusJakartaSans real y estado COMPLETADO/CANCELADO compacto',
      (tester) async {
        GoogleFonts.config.allowRuntimeFetching = false;

        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      InteractiveOrderCard(
                        order: completedOrder,
                        onProductTap: () {},
                        onProviderTap: () {},
                      ),
                      const SizedBox(height: 12),
                      InteractiveOrderCard(
                        order: cancelledOrder,
                        onProductTap: () {},
                        onProviderTap: () {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await GoogleFonts.pendingFonts();
        });
        await tester.pumpAndSettle();

        final completedText = tester.widget<Text>(find.text('COMPLETADO'));
        final cancelledText = tester.widget<Text>(find.text('CANCELADO'));
        final titleText = tester.widget<Text>(
          find.text('Miel de Abeja Orgánica (1L)'),
        );

        expect(completedText.style?.fontSize, 8.5);
        expect(cancelledText.style?.fontSize, 8.5);
        expect(
          completedText.style?.fontFamily,
          contains('PlusJakartaSans'),
        );
        expect(
          cancelledText.style?.fontFamily,
          contains('PlusJakartaSans'),
        );
        expect(
          titleText.style?.fontFamily,
          contains('PlusJakartaSans'),
        );
        expect(completedText.style?.fontFamily, isNot('Plus Jakarta Sans'));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
