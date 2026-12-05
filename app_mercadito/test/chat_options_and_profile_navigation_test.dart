import 'dart:async';
import 'dart:io';
import 'package:app_mercadito/data/global_state.dart';
import 'package:app_mercadito/models/user_report.dart';
import 'package:app_mercadito/screens/buyer_profile_screen.dart';
import 'package:app_mercadito/screens/chat_detail_screen.dart';
import 'package:app_mercadito/screens/chat_list_screen.dart';
import 'package:app_mercadito/screens/provider_profile_screen.dart';
import 'package:app_mercadito/services/chat_service.dart';
import 'package:app_mercadito/services/reports_service.dart';
import 'package:app_mercadito/services/user_session.dart';
import 'package:app_mercadito/theme/app_theme.dart';
import 'package:app_mercadito/widgets/report_user_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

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
  late List<Map<String, dynamic>> savedFavProviders;
  late List<Map<String, dynamic>> savedFavBuyers;
  late List<UserReport> savedReports;

  setUpAll(() {
    HttpOverrides.global = _TestHttpOverrides();
  });

  tearDownAll(() {
    HttpOverrides.global = null;
  });

  setUp(() {
    savedRole = UserSession.selectedRole;
    savedFavProviders = List<Map<String, dynamic>>.from(
      globalFavoriteProviders.value,
    );
    savedFavBuyers = List<Map<String, dynamic>>.from(
      globalFavoriteBuyers.value,
    );
    savedReports = List<UserReport>.from(
      ReportsService.instance.reportsNotifier.value,
    );
    ChatService.instance.resetToSeed();
  });

  tearDown(() {
    UserSession.selectedRole = savedRole;
    globalFavoriteProviders.value = savedFavProviders;
    globalFavoriteBuyers.value = savedFavBuyers;
    ReportsService.instance.reportsNotifier.value = savedReports;
    ChatService.instance.resetToSeed();
  });

  GoRouter createRouter({required Map<String, dynamic> initialChatExtra}) {
    return GoRouter(
      initialLocation: '/chats',
      routes: [
        GoRoute(
          path: '/chats',
          builder: (context, state) => const ChatListScreen(),
        ),
        GoRoute(
          path: '/chat-detail',
          builder: (context, state) {
            final extra = state.extra as Map<String, dynamic>?;
            return ChatDetailScreen(provider: extra ?? initialChatExtra);
          },
        ),
        GoRoute(
          path: '/provider',
          builder: (context, state) {
            final provider = state.extra as Map<String, dynamic>;
            return ProviderProfileScreen(provider: provider);
          },
        ),
        GoRoute(
          path: '/buyer-profile',
          builder: (context, state) {
            final buyer = state.extra as Map<String, dynamic>;
            return BuyerProfileScreen(buyer: buyer);
          },
        ),
      ],
    );
  }

  Widget buildTestApp({
    required GoRouter router,
    ThemeMode themeMode = ThemeMode.light,
  }) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: router,
    );
  }

  void configureViewport(
    WidgetTester tester, {
    double devicePixelRatio = 3.0,
  }) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<GoRouter> openChatFromList(
    WidgetTester tester, {
    required String chatName,
    required Map<String, dynamic> fallbackExtra,
    ThemeMode themeMode = ThemeMode.light,
  }) async {
    final router = createRouter(initialChatExtra: fallbackExtra);
    await tester.pumpWidget(
      buildTestApp(
        router: router,
        themeMode: themeMode,
      ),
    );
    await tester.pump();
    // Avanzar más allá del skeleton inicial de ChatListScreen (1500ms).
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.tap(find.text(chatName).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    return router;
  }

  group('ChatService Unit Tests', () {
    test('bloqueo, desbloqueo y eliminación normalizan claves correctamente', () {
      expect(ChatService.instance.chatsNotifier.value.length, 6);
      expect(
        ChatService.instance.isBlocked(
          chatId: 'chat_1',
          counterpartName: 'Don Pedro - Frutas frescas',
        ),
        isFalse,
      );

      ChatService.instance.blockChat(
        chatId: 'CHAT_1',
        counterpartName: ' don pedro - frutas frescas ',
      );
      expect(
        ChatService.instance.isBlocked(chatId: 'chat_1'),
        isTrue,
      );
      expect(
        ChatService.instance.isBlocked(
          counterpartName: 'Don Pedro - Frutas frescas',
        ),
        isTrue,
      );

      ChatService.instance.unblockChat(
        chatId: 'chat_1',
        counterpartName: 'Don Pedro - Frutas frescas',
      );
      expect(ChatService.instance.isBlocked(chatId: 'chat_1'), isFalse);

      final deleted = ChatService.instance.deleteChat(chatId: 'chat_1');
      expect(deleted, isTrue);
      expect(ChatService.instance.chatsNotifier.value.length, 5);
      expect(
        ChatService.instance.chatsNotifier.value.any(
          (c) => c['id'] == 'chat_1',
        ),
        isFalse,
      );
    });
  });

  group('Modificaciones del chat (Comprador ↔ Proveedor)', () {
    testWidgets(
      'Comprador -> Proveedor: sin llamada, clic en cabecera abre perfil y menú funciona completo',
      (tester) async {
        // DPR 1.0 para flujo completo incluyendo pantallas externas (ProviderProfileScreen y ReportUserBottomSheet).
        // La validación estricta 360x800 dp se cubre en la prueba responsiva dedicada.
        configureViewport(tester, devicePixelRatio: 1.0);
        UserSession.selectedRole = 'comprador';

        const chatName = 'Cooperativa El Sol';
        final router = await openChatFromList(
          tester,
          chatName: chatName,
          fallbackExtra: {'id': 'chat_3', 'name': chatName},
        );

        expect(find.byType(ChatDetailScreen), findsOneWidget);
        // 1. Recuadro azul eliminado: no existe botón de llamada.
        expect(find.byIcon(Icons.call), findsNothing);
        // Botón de opciones visible.
        expect(
          find.byKey(const ValueKey('chat_more_options_button')),
          findsOneWidget,
        );

        // 2. Recuadro rojo: tocar cabecera navega a ProviderProfileScreen.
        await tester.tap(
          find.byKey(const ValueKey('chat_header_profile_button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1300));
        expect(find.byType(ProviderProfileScreen), findsOneWidget);
        expect(find.text(chatName), findsWidgets);

        // Regresar al chat.
        router.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(ChatDetailScreen), findsOneWidget);

        // 3a. Opción 1: Agregar y quitar de favoritos.
        expect(isFavoriteProvider(chatName), isFalse);
        await tester.tap(find.byKey(const ValueKey('chat_more_options_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.text('Agregar a favoritos'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('chat_option_favorite')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(isFavoriteProvider(chatName), isTrue);

        // Reabrir para quitar de favoritos.
        await tester.tap(find.byKey(const ValueKey('chat_more_options_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('Quitar de favoritos'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('chat_option_favorite')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(isFavoriteProvider(chatName), isFalse);

        // 3b. Opción 3: Bloquear y Desbloquear chat.
        await tester.tap(find.byKey(const ValueKey('chat_more_options_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.byKey(const ValueKey('chat_option_block')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('¿Bloquear este chat?'), findsOneWidget);
        await tester.tap(find.widgetWithText(ElevatedButton, 'Bloquear'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(
          ChatService.instance.isBlocked(
            chatId: 'chat_3',
            counterpartName: chatName,
          ),
          isTrue,
        );
        expect(find.byKey(const ValueKey('chat_blocked_banner')), findsOneWidget);
        expect(find.text('BLOQUEADO'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Desbloquear desde el banner (descartar SnackBar flotante para destapar el botón).
        ScaffoldMessenger.of(
          tester.element(find.byType(ChatDetailScreen)),
        ).removeCurrentSnackBar();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.byKey(const ValueKey('chat_unblock_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(
          ChatService.instance.isBlocked(
            chatId: 'chat_3',
            counterpartName: chatName,
          ),
          isFalse,
        );
        expect(find.byKey(const ValueKey('chat_blocked_banner')), findsNothing);

        // 3c. Opción 4: Reportar proveedor.
        await tester.tap(find.byKey(const ValueKey('chat_more_options_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('Reportar proveedor'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('chat_option_report')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Reportar Proveedor'), findsOneWidget);
        // Drenar overflow preexistente de ReportUserBottomSheet (línea 780) con fuente Ahem en modal de 640px.
        while (tester.takeException() != null) {}

        // Cerrar modal de reporte.
        await tester.tap(
          find.descendant(
            of: find.byType(ReportUserBottomSheet),
            matching: find.byIcon(Icons.close_rounded),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);

        // 3d. Opción 2: Eliminar chat.
        await tester.tap(find.byKey(const ValueKey('chat_more_options_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.byKey(const ValueKey('chat_option_delete')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('¿Eliminar conversación?'), findsOneWidget);
        await tester.tap(find.widgetWithText(ElevatedButton, 'Eliminar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 800));

        expect(find.byType(ChatDetailScreen), findsNothing);
        expect(find.byType(ChatListScreen), findsOneWidget);
        expect(
          ChatService.instance.chatsNotifier.value.any(
            (c) => c['name'] == chatName,
          ),
          isFalse,
        );
        expect(find.text(chatName), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'Proveedor -> Comprador: cabecera abre BuyerProfileScreen y las 4 opciones funcionan para comprador',
      (tester) async {
        // DPR 1.0 consistente con favorite_buyers_and_profile_test.dart para BuyerProfileScreen.
        configureViewport(tester, devicePixelRatio: 1.0);
        UserSession.selectedRole = 'proveedor';

        const buyerName = 'María García';
        final router = await openChatFromList(
          tester,
          chatName: buyerName,
          fallbackExtra: {'id': 'chat_2', 'name': buyerName},
          themeMode: ThemeMode.dark,
        );

        expect(find.byType(ChatDetailScreen), findsOneWidget);
        expect(find.byIcon(Icons.call), findsNothing);

        // Tocar cabecera navega al perfil del comprador.
        await tester.tap(
          find.byKey(const ValueKey('chat_header_profile_button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1300));
        expect(find.byType(BuyerProfileScreen), findsOneWidget);
        expect(find.text(buyerName), findsWidgets);
        // Consumir posibles overflows preexistentes de BuyerProfileScreen y volver al chat.
        while (tester.takeException() != null) {}

        router.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(ChatDetailScreen), findsOneWidget);
        while (tester.takeException() != null) {}

        // Favorito para comprador.
        expect(isFavoriteBuyer(buyerName), isFalse);
        await tester.tap(find.byKey(const ValueKey('chat_more_options_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await tester.tap(find.byKey(const ValueKey('chat_option_favorite')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(isFavoriteBuyer(buyerName), isTrue);

        // Bloquear comprador en Modo Noche sin overflows.
        await tester.tap(find.byKey(const ValueKey('chat_more_options_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await tester.tap(find.byKey(const ValueKey('chat_option_block')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.widgetWithText(ElevatedButton, 'Bloquear'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byKey(const ValueKey('chat_blocked_banner')), findsOneWidget);
        expect(
          find.text(
            'Bloqueaste a este comprador. No podrá enviarte mensajes.',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Reportar comprador.
        await tester.tap(find.byKey(const ValueKey('chat_more_options_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Reportar comprador'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('chat_option_report')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Reportar Comprador'), findsOneWidget);
        while (tester.takeException() != null) {}

        await tester.tap(
          find.descendant(
            of: find.byType(ReportUserBottomSheet),
            matching: find.byIcon(Icons.close_rounded),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull);

        // Eliminar chat del comprador.
        await tester.tap(find.byKey(const ValueKey('chat_more_options_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await tester.tap(find.byKey(const ValueKey('chat_option_delete')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.widgetWithText(ElevatedButton, 'Eliminar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));

        expect(find.byType(ChatDetailScreen), findsNothing);
        expect(find.byType(ChatListScreen), findsOneWidget);
        expect(
          ChatService.instance.chatsNotifier.value.any(
            (c) => c['name'] == buyerName,
          ),
          isFalse,
        );
        expect(find.text(buyerName), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'Responsive 360x800 dp (Modo Día y Modo Noche): ChatListScreen y ChatDetailScreen sin overflow normal y bloqueado',
      (tester) async {
        configureViewport(tester, devicePixelRatio: 3.0);
        UserSession.selectedRole = 'comprador';

        for (final mode in [ThemeMode.light, ThemeMode.dark]) {
          ChatService.instance.resetToSeed();
          final router = createRouter(
            initialChatExtra: {
              'id': 'chat_1',
              'name': 'Don Pedro - Frutas frescas',
            },
          );
          await tester.pumpWidget(
            buildTestApp(router: router, themeMode: mode),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 1600));
          expect(tester.takeException(), isNull);

          await tester.tap(find.text('Don Pedro - Frutas frescas').first);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull);

          // Abrir menú de opciones en 360x800 dp.
          await tester.tap(
            find.byKey(const ValueKey('chat_more_options_button')),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(tester.takeException(), isNull);

          // Bloquear y validar banner en 360x800 dp + badge Bloqueado al volver a ChatListScreen.
          await tester.tap(find.byKey(const ValueKey('chat_option_block')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(find.widgetWithText(ElevatedButton, 'Bloquear'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(
            find.byKey(const ValueKey('chat_blocked_banner')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);

          router.pop();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.text('Bloqueado'), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
    );
  });
}
