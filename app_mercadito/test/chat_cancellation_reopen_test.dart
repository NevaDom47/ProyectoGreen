import 'dart:async';
import 'dart:io';

import 'package:app_mercadito/data/global_state.dart';
import 'package:app_mercadito/screens/chat_detail_screen.dart';
import 'package:app_mercadito/screens/chat_list_screen.dart';
import 'package:app_mercadito/services/chat_service.dart';
import 'package:app_mercadito/services/negotiation_closure_service.dart';
import 'package:app_mercadito/services/reviews_service.dart';
import 'package:app_mercadito/services/user_session.dart';
import 'package:app_mercadito/theme/app_theme.dart';
import 'package:app_mercadito/utils/negotiation_chat_helper.dart';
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

  setUpAll(() {
    HttpOverrides.global = _TestHttpOverrides();
  });

  tearDownAll(() {
    HttpOverrides.global = null;
  });

  setUp(() {
    savedRole = UserSession.selectedRole;
    ChatService.instance.resetToSeed();
    NegotiationClosureService.instance.reset();
    ReviewsService.instance.reset();
  });

  tearDown(() {
    UserSession.selectedRole = savedRole;
    ChatService.instance.resetToSeed();
    NegotiationClosureService.instance.reset();
    ReviewsService.instance.reset();
  });

  void configureViewport(
    WidgetTester tester, {
    double devicePixelRatio = 2.0,
  }) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  GoRouter buildTestRouter({
    required String initialLocation,
    required Map<String, dynamic> chatExtra,
  }) {
    return GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: '/chats',
          builder: (_, _) => const ChatListScreen(),
        ),
        GoRoute(
          path: '/chat-detail',
          builder: (_, state) {
            final extra = state.extra as Map<String, dynamic>?;
            return ChatDetailScreen(provider: extra ?? chatExtra);
          },
        ),
      ],
    );
  }

  Future<void> cancelCurrentNegotiation(
    WidgetTester tester, {
    String reason = 'El producto ya no está disponible',
  }) async {
    await tester.tap(find.byKey(const ValueKey('chat_cancel_negotiation_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    await tester.tap(find.text(reason));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('chat_confirm_cancellation_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
  }

  group('ChatService Unit Tests (Cancelación y Reapertura)', () {
    test(
      'cancelNegotiation vincula ID y nombre, y reopenByNewNegotiation / reopenByProviderProduct reactivan el chat',
      () {
        expect(
          ChatService.instance.isNegotiationCancelled(
            chatId: 'chat_1',
            counterpartName: 'Don Pedro - Frutas frescas',
          ),
          isFalse,
        );

        ChatService.instance.cancelNegotiation(
          chatId: 'chat_1',
          counterpartName: 'Don Pedro - Frutas frescas',
          reason: 'El producto ya no está disponible',
          comments: 'No hubo acuerdo con el stock',
          cancelledByRole: 'comprador',
          activeProduct: {'id': 'papas_1', 'name': 'Saco de Papas (50kg)'},
        );

        expect(
          ChatService.instance.isNegotiationCancelled(chatId: 'chat_1'),
          isTrue,
        );
        expect(
          ChatService.instance.isNegotiationCancelled(
            counterpartName: 'Don Pedro - Frutas frescas',
          ),
          isTrue,
        );
        final cancelledRow = ChatService.instance.chatsNotifier.value
            .firstWhere((c) => c['id'] == 'chat_1');
        expect(cancelledRow['isCancelled'], isTrue);
        expect(cancelledRow['hasPendingNegotiation'], isFalse);

        // Reapertura por nueva negociación del comprador
        final buyerReopened = ChatService.instance.reopenByNewNegotiation(
          counterpartName: 'Don Pedro - Frutas frescas',
          product: {'id': 'tomate_1', 'name': 'Tomate Saladette'},
        );
        expect(buyerReopened.isCancelled, isFalse);
        expect(
          buyerReopened.lastReopenTrigger,
          ChatReopenTrigger.buyerNewNegotiation,
        );
        expect(
          ChatService.instance.isNegotiationCancelled(chatId: 'chat_1'),
          isFalse,
        );
        final reopenedRow = ChatService.instance.chatsNotifier.value
            .firstWhere((c) => c['id'] == 'chat_1');
        expect(reopenedRow['hasPendingNegotiation'], isTrue);

        // Volver a cancelar y reabrir ahora por envío de producto del proveedor
        ChatService.instance.cancelNegotiation(
          chatId: 'chat_1',
          counterpartName: 'Don Pedro - Frutas frescas',
          reason: 'Cambio de planes',
          cancelledByRole: 'comprador',
        );
        expect(
          ChatService.instance.isNegotiationCancelled(chatId: 'chat_1'),
          isTrue,
        );

        final providerReopened = ChatService.instance.reopenByProviderProduct(
          chatId: 'chat_1',
          counterpartName: 'Don Pedro - Frutas frescas',
          product: {'id': 'aguacate_1', 'name': 'Aguacate Hass'},
        );
        expect(providerReopened.isCancelled, isFalse);
        expect(
          providerReopened.lastReopenTrigger,
          ChatReopenTrigger.providerProductOffer,
        );
        expect(
          ChatService.instance.isNegotiationCancelled(
            counterpartName: 'Don Pedro - Frutas frescas',
          ),
          isFalse,
        );
      },
    );

    test(
      'buildSelectableProductsForChat deprioritiza el producto sin stock y evita duplicados',
      () {
        final candidates = ChatService.instance.buildSelectableProductsForChat(
          providerName: 'Don Pedro H.',
          deprioritizeProductName: globalFlashOffers.value.first['name'].toString(),
        );
        expect(candidates, isNotEmpty);
        expect(
          candidates.first['name'],
          isNot(globalFlashOffers.value.first['name']),
        );
      },
    );
  });

  group('ChatDetailScreen Flujo de Cancelación y Reapertura', () {
    testWidgets(
      'Caso 1A: Comprador cancela, vuelve a ChatListScreen (sigue cerrado) y reabre iniciando una nueva negociación en el chat',
      (tester) async {
        configureViewport(tester, devicePixelRatio: 1.5);
        UserSession.selectedRole = 'comprador';

        final chatExtra = Map<String, dynamic>.from(
          ChatService.instance.chatsNotifier.value.first,
        );
        final router = buildTestRouter(
          initialLocation: '/chats',
          chatExtra: chatExtra,
        );

        await tester.pumpWidget(
          MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1600));

        await tester.tap(find.text('Don Pedro - Frutas frescas').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byType(ChatDetailScreen), findsOneWidget);
        await cancelCurrentNegotiation(tester);

        expect(find.text('Negociación Cancelada'), findsWidgets);
        expect(
          find.text('ESTE CHAT ESTÁ CERRADO (El producto ya no está disponible)'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('chat_buyer_new_negotiation_button')),
          findsOneWidget,
        );

        // Regresar a la lista de chats y confirmar badge de cancelado
        router.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Negociación cancelada'), findsOneWidget);

        // Reingresar al chat: debe permanecer cerrado
        await tester.tap(find.text('Don Pedro - Frutas frescas').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          find.byKey(const ValueKey('chat_buyer_new_negotiation_button')),
          findsOneWidget,
        );

        // Iniciar nueva negociación desde el botón del chat cerrado
        await tester.tap(
          find.byKey(const ValueKey('chat_buyer_new_negotiation_button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        await tester.tap(
          find.byKey(const ValueKey('chat_buyer_confirm_new_negotiation_button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));

        // El chat vuelve a estar disponible para conversar y negociar
        expect(
          find.byKey(const ValueKey('chat_cancelled_locked_bar')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('chat_reopened_system_card')),
          findsOneWidget,
        );
        expect(find.text('Nueva Negociación Iniciada'), findsOneWidget);
        expect(find.text('Escribe un mensaje...'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, 'Escribe un mensaje...'),
          'Hola, sí me interesa continuar con el nuevo producto.',
        );
        await tester.pump();
        final sendBtn = find.byKey(const ValueKey('chat_send_message_button'));
        expect(sendBtn, findsOneWidget);
        await tester.tap(sendBtn);
        for (int i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        final convAfterSend = ChatService.instance.getConversationState(
          chatId: 'chat_1',
          counterpartName: 'Don Pedro - Frutas frescas',
        );
        expect(
          convAfterSend?.messages.any(
            (m) =>
                m['message'] ==
                'Hola, sí me interesa continuar con el nuevo producto.',
          ),
          isTrue,
        );
        expect(
          find.text('Hola, sí me interesa continuar con el nuevo producto.'),
          findsWidgets,
        );
        // Avanzar temporizadores simulados para completar respuesta y animación antes del desmontaje
        for (int i = 0; i < 4; i++) {
          await tester.pump(const Duration(seconds: 2));
        }
        await tester.pump();
      },
    );

    testWidgets(
      'Caso 1B: Comprador cancela y luego inicia una negociación nueva con el proveedor desde un producto (isNewNegotiation: true)',
      (tester) async {
        configureViewport(tester, devicePixelRatio: 1.5);
        UserSession.selectedRole = 'comprador';

        final chatExtra = {
          'id': 'chat_1',
          'name': 'Don Pedro - Frutas frescas',
        };
        final router = buildTestRouter(
          initialLocation: '/chat-detail',
          chatExtra: chatExtra,
        );

        await tester.pumpWidget(
          MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        await cancelCurrentNegotiation(tester);
        expect(
          find.byKey(const ValueKey('chat_cancelled_locked_bar')),
          findsOneWidget,
        );

        // Ahora el comprador inicia una negociación nueva con este mismo proveedor desde otro producto
        final newPayload = buildNegotiationChatPayload({
          'id': 'prod_aguacate_new',
          'name': 'Aguacate Hass',
          'category': 'Frutas',
          'supplier': 'Don Pedro - Frutas frescas',
          'price': '\$72.00',
          'unit': 'KG',
          'img': 'assets/images/PapaGemini.png',
        });

        unawaited(router.push('/chat-detail', extra: newPayload));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          find.byKey(const ValueKey('chat_cancelled_locked_bar')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('chat_reopened_system_card')),
          findsWidgets,
        );
        expect(find.text('Aguacate Hass'), findsWidgets);
        expect(find.text('Escribe un mensaje...'), findsOneWidget);
        expect(find.text('Finalizar'), findsOneWidget);
        expect(
          ChatService.instance.isNegotiationCancelled(
            chatId: 'chat_1',
            counterpartName: 'Don Pedro - Frutas frescas',
          ),
          isFalse,
        );
      },
    );

    testWidgets(
      'Caso 2: Proveedor abre el chat cancelado enviando un producto para negociar y habilita el chat para ambos',
      (tester) async {
        configureViewport(tester, devicePixelRatio: 1.5);
        UserSession.selectedRole = 'comprador';

        // 1. El comprador cancela la negociación
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ChatDetailScreen(
              provider: {
                'id': 'chat_1',
                'name': 'Don Pedro - Frutas frescas',
              },
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        await cancelCurrentNegotiation(tester);
        expect(
          find.byKey(const ValueKey('chat_buyer_new_negotiation_button')),
          findsOneWidget,
        );

        // 2. Ahora el proveedor abre el mismo chat cancelado
        UserSession.selectedRole = 'proveedor';
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('provider_reopen_app'),
            theme: AppTheme.darkTheme,
            home: const ChatDetailScreen(
              key: ValueKey('provider_chat_view'),
              provider: {
                'id': 'chat_1',
                'name': 'Juan Pérez',
                'counterpartRole': 'comprador',
              },
            ),
          ),
        );
        // Esperar también cuando el chat se abre directamente con nombre de chat_1:
        // usamos chat_1 como id (vincula con la misma conversación).
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(
          find.byKey(const ValueKey('chat_provider_reopen_with_product_button')),
          findsOneWidget,
        );
        expect(find.text('Enviar producto para negociar'), findsOneWidget);

        // Proveedor toca "Enviar producto para negociar"
        await tester.tap(
          find.byKey(const ValueKey('chat_provider_reopen_with_product_button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('Abrir chat enviando producto'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('chat_provider_confirm_reopen_product_button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));

        // El chat ya está habilitado para el proveedor con su producto enviado
        expect(
          find.byKey(const ValueKey('chat_cancelled_locked_bar')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('chat_reopened_system_card')),
          findsOneWidget,
        );
        expect(find.text('Chat Reabierto por el Proveedor'), findsOneWidget);
        expect(find.text('PRODUCTO ENVIADO PARA NEGOCIAR'), findsOneWidget);
        expect(find.text('Escribe un mensaje...'), findsOneWidget);

        // 3. El comprador vuelve a abrir el chat y lo encuentra disponible con el producto enviado
        UserSession.selectedRole = 'comprador';
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('buyer_after_provider_reopen_app'),
            theme: AppTheme.lightTheme,
            home: const ChatDetailScreen(
              key: ValueKey('buyer_after_reopen_view'),
              provider: {
                'id': 'chat_1',
                'name': 'Don Pedro - Frutas frescas',
              },
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));

        expect(
          find.byKey(const ValueKey('chat_cancelled_locked_bar')),
          findsNothing,
        );
        expect(find.text('PRODUCTO PARA NEGOCIAR'), findsOneWidget);
        expect(find.text('ACEPTAR CONTRAOFERTA'), findsOneWidget);
        expect(find.text('Escribe un mensaje...'), findsOneWidget);
      },
    );

    testWidgets(
      'Responsive 360x800 dp (Modo Día y Modo Noche): barra cancelada para comprador y proveedor sin overflow',
      (tester) async {
        configureViewport(tester, devicePixelRatio: 3.0);

        for (final role in ['comprador', 'proveedor']) {
          for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
            ChatService.instance.resetToSeed();
            UserSession.selectedRole = role;
            ChatService.instance.cancelNegotiation(
              chatId: 'chat_1',
              counterpartName: 'Don Pedro - Frutas frescas',
              reason: 'El producto ya no está disponible',
              cancelledByRole: 'comprador',
            );

            await tester.pumpWidget(
              MaterialApp(
                key: ValueKey('resp_${role}_${themeMode.name}'),
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: themeMode,
                home: ChatDetailScreen(
                  provider: {
                    'id': 'chat_1',
                    'name': role == 'proveedor'
                        ? 'Juan Pérez'
                        : 'Don Pedro - Frutas frescas',
                    if (role == 'proveedor') 'counterpartRole': 'comprador',
                  },
                ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));

            expect(tester.takeException(), isNull);
            expect(
              find.byKey(const ValueKey('chat_cancelled_locked_bar')),
              findsOneWidget,
            );
          }
        }
      },
    );
  });
}
