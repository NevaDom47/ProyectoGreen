import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lottie/lottie.dart';
import 'package:printing/printing.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:google_fonts/google_fonts.dart';
import '../data/global_state.dart';
import '../models/coupon_model.dart';
import '../services/chat_service.dart';
import '../services/coupons_service.dart';
import '../services/image_verification_service.dart';
import '../services/negotiation_closure_service.dart';
import '../services/pdf_invoice_service.dart';
import '../services/reviews_service.dart';
import '../services/sound_service.dart';
import '../services/user_session.dart';
import '../theme/app_theme.dart';
import '../utils/negotiation_chat_helper.dart';
import '../widgets/chat_image_authenticity_badge.dart';
import '../widgets/coupon_card.dart';
import '../widgets/report_user_bottom_sheet.dart';
import '../widgets/typing_indicator.dart';

class ChatDetailScreen extends StatefulWidget {
  final Map<String, dynamic>? provider;
  final List<Map<String, dynamic>>? initialMessages;
  const ChatDetailScreen({
    super.key,
    this.provider,
    this.initialMessages,
  });

  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen> with SingleTickerProviderStateMixin {
  String get providerName => (widget.provider?['name'] ?? 'Finca La Esperanza').toString();
  String get providerAvatar => (widget.provider?['img'] ?? widget.provider?['image'] ?? widget.provider?['photoUrl'] ?? widget.provider?['avatar'] ?? 'https://lh3.googleusercontent.com/aida-public/AB6AXuB1-y62nOYyFJ87wJ8XFk4QalbfUVPOWB0Eo3ft82Kz8cCrvoW2OKvmm0tWikghVu0SiZD63IGVwe1Z68hWKVgLfFCGLZSj4q1G4kJNdQ9eJ1mer0RAA-8wAKGb3FWW_R7mvTRDQnxAA9aPbrnIQYDKHs5gpb17cjjifu7lwpgh6r1i6VUk5RsfzbkFVMhQJFSf5Vg8Exy7zAuGqJETv1ccQWXdu_oyrUnSiDBFvoiyr1MOCaJo6XJitj7IyKcK7pcjdxKJ_jbn9VE').toString();

  bool get _isTalkingToBuyer {
    final explicit = (widget.provider?['counterpartRole'] ??
            widget.provider?['role'])
        ?.toString()
        .trim()
        .toLowerCase();
    if (explicit == 'comprador') return true;
    if (explicit == 'proveedor') return false;
    return UserSession.isProvider;
  }

  String get _counterpartRoleLabel =>
      _isTalkingToBuyer ? 'comprador' : 'proveedor';

  String? get _chatId {
    final raw = widget.provider?['chatId'] ?? widget.provider?['id'];
    final clean = raw?.toString().trim();
    return (clean != null && clean.isNotEmpty) ? clean : null;
  }

  String get _counterpartLocation =>
      (widget.provider?['location'] ??
              widget.provider?['sector'] ??
              'Santo Domingo, RD')
          .toString();

  String get _counterpartId {
    final explicit = (widget.provider?['counterpartId'] ??
            widget.provider?['providerId'] ??
            widget.provider?['buyerId'] ??
            widget.provider?['id'] ??
            widget.provider?['code'])
        ?.toString()
        .trim();
    if (explicit != null &&
        explicit.isNotEmpty &&
        explicit != UserSession.currentUserId) {
      return explicit;
    }
    if (_isTalkingToBuyer) {
      final lowerName = providerName.trim().toLowerCase();
      for (final buyer in globalMarketplaceBuyers.value) {
        if ((buyer['name'] ?? '').toString().trim().toLowerCase() ==
            lowerName) {
          final matchedId = (buyer['id'] ?? '').toString().trim();
          if (matchedId.isNotEmpty &&
              matchedId != UserSession.currentUserId) {
            return matchedId;
          }
        }
      }
    }
    final slug = providerName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final prefix = _isTalkingToBuyer ? 'BUY' : 'PROV';
    return '$prefix-CHAT-${slug.isEmpty ? 'user' : slug}';
  }

  bool get _isChatBlocked => ChatService.instance.isBlocked(
        chatId: _chatId,
        counterpartName: providerName,
      );

  bool get _isNegotiationBlockedOrLocked => _isChatLocked || _isChatBlocked;

  final TextEditingController _msgController = TextEditingController();
  final FocusNode _msgFocusNode = FocusNode();
  final FocusNode _globalFocusNode = FocusNode();
  late AnimationController _floatController;
  late Animation<double> _floatAnimation;

  bool _isChatLocked = false;
  bool _isNegotiationCancelled = false;
  bool _isNegotiationFinalized = false;
  bool _hasRestoredOrReopenedHistory = false;
  bool _isSyncingToChatService = false;
  FinalizedNegotiationRecord? _finalizedRecord;
  bool _showSuccessOverlay = false;
  Timer? _successOverlayTimer;
  String? _cancellationReason;
  bool _showResponseTimeBanner = true;

  final ValueNotifier<Set<String>> _typingUsersNotifier = ValueNotifier({});
  Timer? _typingTimeoutTimer;
  Timer? _localTypingDebounceTimer;
  Timer? _simulatedReplyDelayTimer;
  Timer? _simulatedReplyTypingTimer;
  bool _isLocalUserTyping = false;

  final List<String> _simulatedReplies = [
    'Excelente, ya estamos alistando los sacos de papas andinas de primera calidad.',
    'De acuerdo, te confirmo que la entrega se realizará mañana por la mañana en el punto de encuentro.',
    'Perfecto, si deseas puedo ofrecerte también un lote de zanahorias frescas cosechadas hoy.',
    'Entendido. Por favor verifícalo y me avisas si necesitas algún ajuste adicional en el pedido.',
  ];
  int _replyCounter = 0;

  final ImagePicker _picker = ImagePicker();

  bool _isProductCardVisible = true;
  Timer? _hideTimer;

  void _showProductCard() {
    setState(() {
      _isProductCardVisible = true;
    });
    _startHideTimer();
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 6), () {
      if (mounted) {
        setState(() {
          _isProductCardVisible = false;
        });
      }
    });
  }
  Map<String, dynamic>? _replyingMessage;

  final String buyerAvatar = 'https://lh3.googleusercontent.com/aida-public/AB6AXuBEQ2ncSmK-un9cbsUJEZ52pAPBKVaHAqBxuhb_Ush3pPrUi89-Ee3bTVaR_gnw_31BqzHFwdHhOwh7MIOBEPPlsdjYbJPdbuwGJm5VQboZUJzoPwcV3Z1FhXfM9MaUGr_2E1_-uPJ37qjitJO4bz8nsMjV6KNRyGDg7eUrdJPyWDC53DAiDkdhTilBDb6iR5dDGxJdFDr-JCN5wFn6q23mD2NxIYqM47hXYM1GSdA8BifA_C7979xmHHbcP5Wu-wYZtjedm1SbtPg';
  final String sellerAvatar = 'https://lh3.googleusercontent.com/aida-public/AB6AXuB1-y62nOYyFJ87wJ8XFk4QalbfUVPOWB0Eo3ft82Kz8cCrvoW2OKvmm0tWikghVu0SiZD63IGVwe1Z68hWKVgLfFCGLZSj4q1G4kJNdQ9eJ1mer0RAA-8wAKGb3FWW_R7mvTRDQnxAA9aPbrnIQYDKHs5gpb17cjjifu7lwpgh6r1i6VUk5RsfzbkFVMhQJFSf5Vg8Exy7zAuGqJETv1ccQWXdu_oyrUnSiDBFvoiyr1MOCaJo6XJitj7IyKcK7pcjdxKJ_jbn9VE';

  static const String _defaultProductImage =
      'https://lh3.googleusercontent.com/aida-public/AB6AXuBdOrqWuBFawImokgw7aX4L0qj7thCEzuBv9_58c_qq_VHRaRgCk6Mdx08Hnv8ygoNk3uBHysg750fc4pl7lLgQlqo9iCjrf-nftrhS_NLlHpyeu1oAdXYgpR-PuGErGXKt28TrVGL2arbyQ-mm3Nq6qJiGc4B4uHS8Yi_iSiT_gwrQIsRr4j2penpybXR1s8ieA7YKs277sSdLmlV4wEwJcnsW0PJz9S2uIL01AqgZsZOBinWZZ4yReKTfrU6jCpFNlqS_VnSceaY';

  late String _productId;
  late String _productName;
  late String _productCategory;
  late String _productSku;
  late String _productQuality;
  late List<String> _productTags;
  late String _productImage;
  late String _productUnit;
  late List<String> _productAvailableUnits;
  double _productCurrentPrice = 2.00;
  int _productCurrentQuantity = 20;
  double _productOriginalPrice = 2.00;
  Coupon? _appliedCoupon;

  double get _subtotalAmount => _productCurrentPrice * _productCurrentQuantity;

  double get _appliedDiscountAmount {
    final coupon = _appliedCoupon;
    if (coupon == null) return 0.0;
    return CouponsService.instance.calculateDiscount(coupon, _subtotalAmount);
  }

  double get _finalTotalAmount =>
      (_subtotalAmount - _appliedDiscountAmount).clamp(0.0, double.infinity);

  ImageProvider _resolveImageProvider(String src) {
    final clean = src.trim();
    if (clean.isEmpty) {
      return const NetworkImage(_defaultProductImage);
    }
    if (clean.startsWith('assets/')) {
      return AssetImage(clean);
    }
    return NetworkImage(clean);
  }

  Widget _buildProductThumbnail(String src, {double size = 60}) {
    final clean = src.trim();
    final effective = clean.isEmpty ? _defaultProductImage : clean;
    if (effective.startsWith('assets/')) {
      return Image.asset(
        effective,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          width: size,
          height: size,
          color: Colors.grey.shade300,
          child: const Icon(Icons.image_not_supported_outlined),
        ),
      );
    }
    return Image.network(
      effective,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => Container(
        width: size,
        height: size,
        color: Colors.grey.shade300,
        child: const Icon(Icons.image_not_supported_outlined),
      ),
    );
  }

  final List<Map<String, dynamic>> _messages = [
    {
      'id': 'msg_1',
      'isMe': false,
      'message': '¡Hola! Me interesan los sacos de papas. ¿Tienen disponibilidad?',
      'time': '10:30 AM',
      'avatarUrl': 'https://lh3.googleusercontent.com/aida-public/AB6AXuBEQ2ncSmK-un9cbsUJEZ52pAPBKVaHAqBxuhb_Ush3pPrUi89-Ee3bTVaR_gnw_31BqzHFwdHhOwh7MIOBEPPlsdjYbJPdbuwGJm5VQboZUJzoPwcV3Z1FhXfM9MaUGr_2E1_-uPJ37qjitJO4bz8nsMjV6KNRyGDg7eUrdJPyWDC53DAiDkdhTilBDb6iR5dDGxJdFDr-JCN5wFn6q23mD2NxIYqM47hXYM1GSdA8BifA_C7979xmHHbcP5Wu-wYZtjedm1SbtPg',
    },
    {
      'id': 'msg_2',
      'isMe': true,
      'message': '¡Hola Juan! Sí, tenemos disponibilidad inmediata. ¿Cuántos necesitas?',
      'time': '10:32 AM',
      'avatarUrl': 'https://lh3.googleusercontent.com/aida-public/AB6AXuB1-y62nOYyFJ87wJ8XFk4QalbfUVPOWB0Eo3ft82Kz8cCrvoW2OKvmm0tWikghVu0SiZD63IGVwe1Z68hWKVgLfFCGLZSj4q1G4kJNdQ9eJ1mer0RAA-8wAKGb3FWW_R7mvTRDQnxAA9aPbrnIQYDKHs5gpb17cjjifu7lwpgh6r1i6VUk5RsfzbkFVMhQJFSf5Vg8Exy7zAuGqJETv1ccQWXdu_oyrUnSiDBFvoiyr1MOCaJo6XJitj7IyKcK7pcjdxKJ_jbn9VE',
    },
    {
      'id': 'msg_3',
      'isMe': false,
      'type': 'proposal',
      'proposalDetails': {
        'proposedPrice': 1.80,
        'originalPrice': 2.00,
        'quantity': 10,
        'total': 18.00,
        'discount': 10.0,
        'message': 'Hola. Me interesa la oferta, pero el precio está un poco alto para la cantidad que necesito. ¿Podemos ajustarlo?',
        'status': 'pending',
      },
      'time': '10:42 AM',
      'avatarUrl': 'https://lh3.googleusercontent.com/aida-public/AB6AXuBEQ2ncSmK-un9cbsUJEZ52pAPBKVaHAqBxuhb_Ush3pPrUi89-Ee3bTVaR_gnw_31BqzHFwdHhOwh7MIOBEPPlsdjYbJPdbuwGJm5VQboZUJzoPwcV3Z1FhXfM9MaUGr_2E1_-uPJ37qjitJO4bz8nsMjV6KNRyGDg7eUrdJPyWDC53DAiDkdhTilBDb6iR5dDGxJdFDr-JCN5wFn6q23mD2NxIYqM47hXYM1GSdA8BifA_C7979xmHHbcP5Wu-wYZtjedm1SbtPg',
    }
  ];

  final Map<String, Map<String, dynamic>> _messageMap = {};
  final Map<String, int> _visibleIndexMap = {};
  final ItemScrollController _itemScrollController = ItemScrollController();
  final ItemPositionsListener _itemPositionsListener = ItemPositionsListener.create();
  final ValueNotifier<String?> _highlightedMessageId = ValueNotifier(null);
  bool _isScrollingToReply = false;

  void _rebuildMaps() {
    _messageMap.clear();
    _visibleIndexMap.clear();
    for (int i = 0; i < _messages.length; i++) {
      final msg = _messages[i];
      final id = msg['id'] as String;
      _messageMap[id] = msg;
      _visibleIndexMap[id] = i;
    }
  }

  Future<bool> _ensureMessageLoaded(String messageId) async {
    if (_messageMap.containsKey(messageId)) return true;
    // fetch de página anterior
    return false;
  }

  Future<void> _scrollToMessage(String messageId) async {
    if (_isScrollingToReply) return;

    bool loaded = await _ensureMessageLoaded(messageId);
    if (!loaded) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('El mensaje original no está disponible.')),
        );
      }
      return;
    }

    setState(() {
      _isScrollingToReply = true;
    });

    try {
      final index = _visibleIndexMap[messageId];
      if (index != null && _itemScrollController.isAttached) {
        await _itemScrollController.scrollTo(
          index: index + 1, // +1 por el header
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeInOut,
        );
        
        await Future.delayed(const Duration(milliseconds: 50));
        _highlightedMessageId.value = messageId;
        
        await Future.delayed(const Duration(milliseconds: 1500));
        if (_highlightedMessageId.value == messageId) {
          _highlightedMessageId.value = null;
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _isScrollingToReply = false;
        });
      }
    }
  }

  String _generateId() => UniqueKey().toString();

  @override
  void initState() {
    super.initState();
    _initNegotiationProductState();
    if (widget.initialMessages != null && widget.initialMessages!.isNotEmpty) {
      _messages.addAll(
        widget.initialMessages!.map((m) => Map<String, dynamic>.from(m)),
      );
    }
    _rebuildMaps();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    if (!_isNegotiationFinalized) {
      _floatController.repeat(reverse: true);
    }
    
    _floatAnimation = Tween<double>(begin: -4.0, end: 4.0).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
    );
    _startHideTimer();
    
    _msgController.addListener(_onTextChanged);
    _typingUsersNotifier.addListener(_onTypingUsersChanged);
    ChatService.instance.blockedChatKeysNotifier.addListener(_onBlockedChatsChanged);
    ChatService.instance.conversationUpdatesNotifier
        .addListener(_onConversationStateUpdated);

    if (widget.provider?['openSendProductSheet'] == true &&
        (UserSession.isProvider || _isTalkingToBuyer) &&
        !_isChatBlocked &&
        !_isNegotiationFinalized) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showReopenChatWithProductSheet(context, isProviderMode: true);
        }
      });
    }
  }

  void _onBlockedChatsChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onConversationStateUpdated() {
    if (!mounted || _isSyncingToChatService) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _applyExternalConversationUpdate();
      });
      return;
    }
    _applyExternalConversationUpdate();
  }

  void _applyExternalConversationUpdate() {
    if (!mounted || _isSyncingToChatService) return;
    final state = ChatService.instance.getConversationState(
      chatId: _chatId,
      counterpartName: providerName,
    );
    if (state == null) return;
    final shouldSyncReopen =
        !state.isCancelled && (_isNegotiationCancelled || _isChatLocked);
    final shouldSyncCancel = state.isCancelled && !_isNegotiationCancelled;
    if (!shouldSyncReopen && !shouldSyncCancel && state.activeProduct == null) {
      return;
    }

    setState(() {
      if (state.activeProduct != null && !state.isCancelled) {
        _applyProductMapToState(state.activeProduct!);
      }
      if (widget.initialMessages == null && state.messages.isNotEmpty) {
        _messages
          ..clear()
          ..addAll(state.messages.map((m) => Map<String, dynamic>.from(m)));
        _rebuildMaps();
      }
      _isNegotiationCancelled = state.isCancelled;
      _isChatLocked = state.isCancelled || _isNegotiationFinalized;
      _cancellationReason = state.cancellationReason;
      if (!state.isCancelled && !_isNegotiationFinalized) {
        _isProductCardVisible = true;
      }
    });
  }

  String get _currentSenderRoleTag =>
      (UserSession.isProvider || _isTalkingToBuyer) ? 'provider' : 'buyer';

  bool _resolveMessageIsMe(Map<String, dynamic> msg) {
    final senderRole = msg['senderRole']?.toString().trim().toLowerCase();
    if (senderRole == 'buyer' || senderRole == 'comprador') {
      return !(UserSession.isProvider || _isTalkingToBuyer);
    }
    if (senderRole == 'provider' || senderRole == 'proveedor') {
      return UserSession.isProvider || _isTalkingToBuyer;
    }
    return msg['isMe'] == true;
  }

  void _syncConversationSnapshotIfTracked() {
    if (ChatService.instance.getConversationState(
          chatId: _chatId,
          counterpartName: providerName,
        ) ==
        null) {
      return;
    }
    _isSyncingToChatService = true;
    try {
      ChatService.instance.saveConversationMessages(
        chatId: _chatId,
        counterpartName: providerName,
        activeProduct: _buildCurrentProductMap(),
        messages: _messages,
      );
    } finally {
      _isSyncingToChatService = false;
    }
  }

  Map<String, dynamic> _buildCurrentProductMap() {
    return {
      'id': _productId,
      'name': _productName,
      'category': _productCategory,
      'sku': _productSku,
      'quality': _productQuality,
      'tags': List<String>.from(_productTags),
      'image': _productImage,
      'img': _productImage,
      'unit': _productUnit,
      'availableUnits': List<String>.from(_productAvailableUnits),
      'price': _productCurrentPrice,
      'originalPrice': _productOriginalPrice,
      'quantity': _productCurrentQuantity,
    };
  }

  void _applyProductMapToState(Map<String, dynamic> rawProduct) {
    _productId = (rawProduct['id'] ?? 'prod_negociacion').toString();
    _productName = (rawProduct['name'] ?? rawProduct['title'] ?? 'Saco de Papas (50kg)').toString();
    _productCategory = (rawProduct['category'] ?? 'General').toString();
    _productSku = (rawProduct['sku'] ?? '').toString();
    _productQuality =
        (rawProduct['quality'] ?? rawProduct['badge'] ?? 'Primera Calidad')
            .toString();
    _productTags = (rawProduct['tags'] is List)
        ? (rawProduct['tags'] as List).map((e) => e.toString()).toList()
        : const [];
    final img = (rawProduct['image'] ?? rawProduct['img'] ?? '').toString().trim();
    _productImage = img.isNotEmpty ? img : _defaultProductImage;
    _productUnit = normalizeProductUnit(rawProduct['unit'], fallback: 'saco');
    final rawAvail = rawProduct['availableUnits'];
    if (rawAvail is List && rawAvail.isNotEmpty) {
      _productAvailableUnits = rawAvail
          .map((e) => normalizeProductUnit(e))
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList();
    } else {
      _productAvailableUnits = {
        _productUnit,
        'Por Libra',
        'Unidad',
        'Saco',
        'Caja',
      }.toList();
    }
    _productCurrentPrice = parseProductPrice(rawProduct['price'], fallback: 2.00);
    final orig = parseProductPrice(
      rawProduct['originalPrice'],
      fallback: _productCurrentPrice,
    );
    _productOriginalPrice = orig > 0 ? orig : _productCurrentPrice;
    final qty = rawProduct['quantity'];
    _productCurrentQuantity = (qty is num && qty > 0) ? qty.toInt() : 1;

    if (_appliedCoupon != null) {
      final recheck = CouponsService.instance.evaluateCouponForNegotiation(
        coupon: _appliedCoupon!,
        subtotal: _subtotalAmount,
        productName: _productName,
        category: _productCategory,
        tags: _productTags,
        sku: _productSku,
        productId: _productId,
      );
      if (!recheck.isApplicable) {
        _appliedCoupon = null;
      }
    }
  }

  void _initNegotiationProductState() {
    final rawProduct = widget.provider?['product'];
    final existingConv = ChatService.instance.getConversationState(
      chatId: _chatId,
      counterpartName: providerName,
    );

    if (rawProduct is Map<String, dynamic>) {
      _applyProductMapToState(rawProduct);

      if (widget.provider?['isNewNegotiation'] == true) {
        if (existingConv != null &&
            (existingConv.isCancelled || existingConv.messages.isNotEmpty)) {
          if (widget.initialMessages == null &&
              existingConv.messages.isNotEmpty) {
            _messages
              ..clear()
              ..addAll(existingConv.messages
                  .map((m) => Map<String, dynamic>.from(m)));
          }
          _messages.add({
            'id': 'msg_reopened_${_generateId()}',
            'isMe': false,
            'type': 'system_reopened',
            'reopenBy': 'buyer',
            'productName': _productName,
            'message':
                'Se inició una nueva negociación con $providerName. El chat vuelve a estar disponible.',
            'time': _formatCurrentTime(),
            'avatarUrl': sellerAvatar,
          });
          _messages.add({
            'id': 'msg_neg_init_${_generateId()}',
            'isMe': !(UserSession.isProvider || _isTalkingToBuyer),
            'senderRole': 'buyer',
            'message':
                '¡Hola $providerName! Me interesa negociar $_productName ($_productCurrentQuantity ${_productUnit.toLowerCase()} a \$${_productCurrentPrice.toStringAsFixed(2)} c/u). ¿Podemos coordinar el pedido?',
            'time': _formatCurrentTime(),
            'avatarUrl': sellerAvatar,
          });
          _isNegotiationCancelled = false;
          _isChatLocked = false;
          _cancellationReason = null;
          _isNegotiationFinalized = false;
          _hasRestoredOrReopenedHistory = true;
          _isSyncingToChatService = true;
          try {
            ChatService.instance.reopenByNewNegotiation(
              chatId: _chatId,
              counterpartName: providerName,
              product: _buildCurrentProductMap(),
              messages: _messages,
              deferNotify: true,
            );
          } finally {
            _isSyncingToChatService = false;
          }
        } else {
          _messages
            ..clear()
            ..add({
              'id': 'msg_neg_init',
              'isMe': true,
              'message':
                  '¡Hola $providerName! Me interesa negociar $_productName ($_productCurrentQuantity ${_productUnit.toLowerCase()} a \$${_productCurrentPrice.toStringAsFixed(2)} c/u). ¿Podemos coordinar el pedido?',
              'time': _formatCurrentTime(),
              'avatarUrl': sellerAvatar,
            });
        }
      }
    } else {
      _productId = 'papas_andinas';
      _productName = 'Saco de Papas (50kg)';
      _productCategory = 'Tubérculos';
      _productSku = 'TUB-PAP-50';
      _productQuality = 'Primera Calidad';
      _productTags = const ['Tubérculos'];
      _productImage = _defaultProductImage;
      _productUnit = 'saco';
      _productAvailableUnits = ['Por Libra', 'Unidad', 'Saco', 'Caja'];
      _productCurrentPrice = 2.00;
      _productOriginalPrice = 2.00;
      _productCurrentQuantity = 20;
    }

    if (widget.provider?['isNewNegotiation'] != true) {
      final existing = NegotiationClosureService.instance.findLatestForChat(
        chatId: _chatId ?? providerName,
        counterpartName: providerName,
        productName: _productName,
      );
      if (existing != null) {
        _finalizedRecord = existing;
        _isNegotiationFinalized = true;
        _isChatLocked = true;
        _isProductCardVisible = false;
        _messages.add({
          'id': 'msg_finalized_${existing.negotiationNumber}',
          'isMe': false,
          'type': 'system_finalized',
          'negotiationNumber': existing.negotiationNumber,
          'time': 'Cerrada',
          'avatarUrl': sellerAvatar,
        });
      } else if (existingConv != null) {
        if (rawProduct is! Map<String, dynamic> &&
            existingConv.activeProduct != null) {
          _applyProductMapToState(existingConv.activeProduct!);
        }
        if (widget.initialMessages == null &&
            existingConv.messages.isNotEmpty) {
          _messages
            ..clear()
            ..addAll(existingConv.messages
                .map((m) => Map<String, dynamic>.from(m)));
        }
        _isNegotiationCancelled = existingConv.isCancelled;
        _isChatLocked = existingConv.isCancelled;
        _cancellationReason = existingConv.cancellationReason;
        _hasRestoredOrReopenedHistory = true;
      }
    }
  }

  @override
  void dispose() {
    _msgController.removeListener(_onTextChanged);
    _typingUsersNotifier.removeListener(_onTypingUsersChanged);
    ChatService.instance.blockedChatKeysNotifier.removeListener(_onBlockedChatsChanged);
    ChatService.instance.conversationUpdatesNotifier
        .removeListener(_onConversationStateUpdated);
    _hideTimer?.cancel();
    _successOverlayTimer?.cancel();
    _typingTimeoutTimer?.cancel();
    _localTypingDebounceTimer?.cancel();
    _simulatedReplyDelayTimer?.cancel();
    _simulatedReplyTypingTimer?.cancel();
    _floatController.dispose();
    _msgController.dispose();
    _msgFocusNode.dispose();
    _globalFocusNode.dispose();
    _highlightedMessageId.dispose();
    _typingUsersNotifier.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final text = _msgController.text.trim();
    if (text.isNotEmpty && !_isLocalUserTyping) {
      _isLocalUserTyping = true;
      debugPrint("Local user typing: STARTED");
    }

    _localTypingDebounceTimer?.cancel();
    _localTypingDebounceTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted && _isLocalUserTyping) {
        _isLocalUserTyping = false;
        debugPrint("Local user typing: STOPPED (Debounce active)");
      }
    });
  }

  void _onTypingUsersChanged() {
    if (_typingUsersNotifier.value.isNotEmpty) {
      _safeScrollToIndex(
        _messages.length + 1,
        onlyIfNearBottom: true,
      );
    }
  }

  bool _isUserNearBottom() {
    if (!_itemPositionsListener.itemPositions.value.isNotEmpty) return true;
    final positions = _itemPositionsListener.itemPositions.value;
    int maxIndex = -1;
    for (final position in positions) {
      if (position.index > maxIndex) {
        maxIndex = position.index;
      }
    }
    return maxIndex >= _messages.length - 1;
  }

  String _getReplyForMessage(String userMsg) {
    final msg = userMsg.toLowerCase();
    if (msg.contains('aceptado') || msg.contains('aceptar la oferta') || msg.contains('he aceptado la contraoferta')) {
      return '¡Excelente decisión! Ya he registrado tu confirmación de compra y comenzaremos a preparar el despacho de los sacos de papas de inmediato.';
    }
    if (msg.contains('envivo') || msg.contains('en vivo') || msg.contains('transmisión')) {
      return 'Claro que sí, con mucho gusto. Ya me encuentro en el campo de cultivo listo para mostrarte la calidad de las papas. ¡Inicio la transmisión ahora mismo!';
    }
    if (msg.contains('propuesta') || msg.contains('contraoferta') || msg.contains('ofrezco')) {
      return 'He recibido tu propuesta de precio. Déjame revisar el inventario con el equipo y te confirmo si podemos cerrar el trato con esos números.';
    }
    final reply = _simulatedReplies[_replyCounter % _simulatedReplies.length];
    _replyCounter++;
    return reply;
  }

  void _triggerSimulatedResponse(String userMsg) {
    if (_isChatBlocked || _isChatLocked) return;
    _simulatedReplyDelayTimer?.cancel();
    _simulatedReplyTypingTimer?.cancel();

    _simulatedReplyDelayTimer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted || _isChatBlocked || _isChatLocked) return;

      final responseText = _getReplyForMessage(userMsg);
      final writerName = providerName;

      final typingDuration = Duration(
        milliseconds: (responseText.length * 30).clamp(1000, 3000),
      );

      _typingUsersNotifier.value = {..._typingUsersNotifier.value}..add(writerName);

      _typingTimeoutTimer?.cancel();
      _typingTimeoutTimer = Timer(const Duration(seconds: 5), () {
        if (mounted && _typingUsersNotifier.value.contains(writerName)) {
          _typingUsersNotifier.value = {..._typingUsersNotifier.value}..remove(writerName);
          debugPrint("Typing timeout safety trigger fired.");
        }
      });

      _simulatedReplyTypingTimer = Timer(typingDuration, () {
        if (!mounted || _isChatBlocked || _isChatLocked) return;

        if (_typingUsersNotifier.value.contains(writerName)) {
          _typingTimeoutTimer?.cancel();

          setState(() {
            _typingUsersNotifier.value = {..._typingUsersNotifier.value}..remove(writerName);

            _messages.add({
              'id': _generateId(),
              'isMe': false,
              'message': responseText,
              'time': _formatCurrentTime(),
              'avatarUrl': buyerAvatar,
            });
            _rebuildMaps();
          });
          SoundService.playChatMessage();

          _safeScrollToIndex(_messages.length, onlyIfNearBottom: true);
        }
      });
    });
  }

  void _cancelReply() {
    setState(() {
      _replyingMessage = null;
    });
  }

  void _replyToMessage(Map<String, dynamic> message) {
    setState(() {
      _replyingMessage = message;
    });
    _msgFocusNode.requestFocus();
  }

  void _acceptProposal(int index) {
    if (_isNegotiationBlockedOrLocked) return;
    SoundService.playNegotiation();
    final msgText = 'He aceptado la contraoferta de \$${_messages[index]['proposalDetails']['proposedPrice'].toStringAsFixed(2)} por cada ${_productUnit.toLowerCase()}.';
    bool couponRemoved = false;
    String? removedCode;
    setState(() {
      var details = _messages[index]['proposalDetails'];
      details['status'] = 'accepted';
      if (details['productName'] != null &&
          details['productName'].toString().trim().isNotEmpty) {
        _productName = details['productName'].toString();
      }
      if (details['productId'] != null &&
          details['productId'].toString().trim().isNotEmpty) {
        _productId = details['productId'].toString();
      }
      if (details['unit'] != null &&
          details['unit'].toString().trim().isNotEmpty) {
        _productUnit = normalizeProductUnit(details['unit'], fallback: _productUnit);
      }
      if (details['productImage'] != null &&
          details['productImage'].toString().trim().isNotEmpty) {
        _productImage = details['productImage'].toString().trim();
      }
      _productCurrentPrice =
          (details['proposedPrice'] as num?)?.toDouble() ?? _productCurrentPrice;
      _productCurrentQuantity =
          (details['quantity'] as num?)?.toInt() ?? _productCurrentQuantity;

      if (_appliedCoupon != null) {
        final recheck = CouponsService.instance.evaluateCouponForNegotiation(
          coupon: _appliedCoupon!,
          subtotal: _subtotalAmount,
          productName: _productName,
          category: _productCategory,
          tags: _productTags,
          sku: _productSku,
          productId: _productId,
        );
        if (!recheck.isApplicable) {
          couponRemoved = true;
          removedCode = _appliedCoupon!.code;
          _appliedCoupon = null;
        }
      }

      _messages.add({
        'id': _generateId(),
        'isMe': true,
        'senderRole': _currentSenderRoleTag,
        'message': msgText,
        'time': _formatCurrentTime(),
        'avatarUrl': sellerAvatar,
      });
      _rebuildMaps();
      _syncConversationSnapshotIfTracked();
      _scrollToBottom();
      _showProductCard();
    });
    if (couponRemoved && removedCode != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'El cupón $removedCode fue retirado porque el nuevo subtotal no cumple la compra mínima.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    _triggerSimulatedResponse(msgText);
  }

  void _rejectProposal(int index) {
    if (_isNegotiationBlockedOrLocked) return;
    const msgText = 'He rechazado la contraoferta propuesta.';
    setState(() {
      var details = _messages[index]['proposalDetails'];
      details['status'] = 'rejected';

      _messages.add({
        'id': _generateId(),
        'isMe': true,
        'senderRole': _currentSenderRoleTag,
        'message': msgText,
        'time': _formatCurrentTime(),
        'avatarUrl': sellerAvatar,
      });
      _rebuildMaps();
      _syncConversationSnapshotIfTracked();
      _scrollToBottom();
      _showProductCard();
    });
    _triggerSimulatedResponse(msgText);
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_isNegotiationBlockedOrLocked) return;
    try {
      final XFile? image = await _picker.pickImage(source: source);
      if (image != null) {
        final verification = await ImageVerificationService.analyzeImage(image, source);

        setState(() {
          _messages.add({
            'id': _generateId(),
            'isMe': true,
            'senderRole': _currentSenderRoleTag,
            'message': '',
            'imagePath': image.path,
            'isLive': verification.isLive,
            'verificationScore': verification.confidenceScore,
            'verificationLabel': verification.label,
            'repliedTo': _replyingMessage,
            'time': _formatCurrentTime(),
            'avatarUrl': sellerAvatar,
          });
          _rebuildMaps();
          _syncConversationSnapshotIfTracked();
          _replyingMessage = null;
        });
        SoundService.playChatMessage();
        _scrollToBottom();
        _msgFocusNode.requestFocus();
      }
    } catch (e) {
      debugPrint("Error picking image: $e");
    }
  }

  void _sendMessage() {
    if (_isNegotiationBlockedOrLocked) return;
    final text = _msgController.text.trim();
    if (text.isNotEmpty) {
      SoundService.playChatMessage();
      setState(() {
        _messages.add({
          'id': _generateId(),
          'isMe': true,
          'senderRole': _currentSenderRoleTag,
          'message': text,
          'repliedTo': _replyingMessage,
          'time': _formatCurrentTime(),
          'avatarUrl': sellerAvatar,
        });
        _rebuildMaps();
        _syncConversationSnapshotIfTracked();
        _replyingMessage = null;
      });
      _msgController.clear();
      _scrollToBottom();
      _msgFocusNode.requestFocus();
      _triggerSimulatedResponse(text);
    }
  }

  Map<String, dynamic> _buildCounterpartProfilePayload() {
    final extra = widget.provider;
    if (_isTalkingToBuyer) {
      final lowerName = providerName.trim().toLowerCase();
      Map<String, dynamic>? matched;
      for (final buyer in globalMarketplaceBuyers.value) {
        final bId = (buyer['id'] ?? '').toString().trim();
        final bName = (buyer['name'] ?? '').toString().trim().toLowerCase();
        if (bId == _counterpartId || bName == lowerName) {
          matched = Map<String, dynamic>.from(buyer);
          break;
        }
      }
      return {
        ...?matched,
        ...?extra,
        'id': matched?['id'] ?? _counterpartId,
        'name': providerName,
        'avatar': providerAvatar,
        'location': matched?['location'] ?? _counterpartLocation,
        'sector': matched?['sector'] ?? extra?['sector'] ?? 'Santo Domingo, RD',
        'distance': matched?['distance'] ?? extra?['distance'] ?? 'A 3.5 km',
        'businessType':
            matched?['businessType'] ??
            extra?['businessType'] ??
            'Comprador Verificado',
        'memberSince':
            matched?['memberSince'] ?? extra?['memberSince'] ?? 'Enero 2024',
        'rating': matched?['rating'] ?? extra?['rating'] ?? 4.8,
        'totalReviews': matched?['totalReviews'] ?? extra?['totalReviews'] ?? 12,
        'negotiationsCount':
            matched?['negotiationsCount'] ?? extra?['negotiationsCount'] ?? 8,
        'onTimePaymentPercent':
            matched?['onTimePaymentPercent'] ??
            extra?['onTimePaymentPercent'] ??
            98,
        'satisfactionPercent':
            matched?['satisfactionPercent'] ??
            extra?['satisfactionPercent'] ??
            96,
        'verified': matched?['verified'] ?? extra?['verified'] ?? true,
      };
    }

    return {
      ...?extra,
      'id': _counterpartId,
      'code': extra?['code'] ?? _counterpartId,
      'name': providerName,
      'img': providerAvatar,
      'image': providerAvatar,
      'banner': extra?['banner'] ?? providerAvatar,
      'rating': (extra?['rating'] ?? '4.8').toString(),
      'sector': extra?['sector'] ?? _counterpartLocation,
      'location': _counterpartLocation,
      'distance': (extra?['distance'] ?? 'A 5 km').toString(),
      'verified': extra?['verified'] ?? true,
      'open': extra?['open'] ?? true,
      'closeTime': (extra?['closeTime'] ?? '6:00 PM').toString(),
      'tags': (extra?['tags'] ?? 'Frutas y verduras').toString(),
      'specialty':
          (extra?['specialty'] ?? extra?['tags'] ?? 'Frutas y verduras')
              .toString(),
      'salesType': (extra?['salesType'] ?? 'Al Detalle').toString(),
      'level': (extra?['level'] ?? 'Nivel 3').toString(),
      'reviews': (extra?['reviews'] ?? '120 reseñas de clientes').toString(),
      'traded': (extra?['traded'] ?? '1,240 productos negociados').toString(),
    };
  }

  bool _isCounterpartFavorite() {
    if (_isTalkingToBuyer) {
      return isFavoriteBuyer(_counterpartId) || isFavoriteBuyer(providerName);
    }
    return isFavoriteProvider(providerName);
  }

  void _toggleCounterpartFavorite() {
    HapticFeedback.selectionClick();
    final payload = _buildCounterpartProfilePayload();
    if (_isTalkingToBuyer) {
      toggleFavoriteBuyer(payload);
    } else {
      toggleFavoriteProvider(payload);
    }
    final isNowFav = _isCounterpartFavorite();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isNowFav
                ? 'Agregaste a $providerName a tus favoritos.'
                : 'Quitaste a $providerName de tus favoritos.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _openCounterpartProfile() {
    SoundService.playButtonClick();
    HapticFeedback.lightImpact();
    final payload = _buildCounterpartProfilePayload();
    if (_isTalkingToBuyer) {
      context.push('/buyer-profile', extra: payload);
    } else {
      context.push('/provider', extra: payload);
    }
  }

  void _unblockChat() {
    SoundService.playButtonClick();
    HapticFeedback.lightImpact();
    ChatService.instance.unblockChat(
      chatId: _chatId,
      counterpartName: providerName,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Desbloqueaste el chat con $providerName.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _confirmBlockChat() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppTheme.getElevatedCardColor(dialogContext),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            '¿Bloquear este chat?',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              color: AppTheme.getTextColor(dialogContext),
            ),
          ),
          content: Text(
            'Si bloqueas a $providerName, este $_counterpartRoleLabel no podrá enviarte más mensajes hasta que lo desbloquees.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13.5,
              color: AppTheme.getSecondaryTextColor(dialogContext),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(
                'Cancelar',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.getSecondaryTextColor(dialogContext),
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.functionalError,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'Bloquear',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.white,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    _simulatedReplyDelayTimer?.cancel();
    _simulatedReplyTypingTimer?.cancel();
    _typingTimeoutTimer?.cancel();
    _typingUsersNotifier.value = <String>{};
    HapticFeedback.mediumImpact();

    ChatService.instance.blockChat(
      chatId: _chatId,
      counterpartName: providerName,
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Chat bloqueado. $providerName ya no podrá enviarte mensajes.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _confirmDeleteChat() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppTheme.getElevatedCardColor(dialogContext),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            '¿Eliminar conversación?',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              color: AppTheme.getTextColor(dialogContext),
            ),
          ),
          content: Text(
            'Se eliminará tu chat con $providerName de la lista de conversaciones.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13.5,
              color: AppTheme.getSecondaryTextColor(dialogContext),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(
                'Cancelar',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.getSecondaryTextColor(dialogContext),
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.functionalError,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'Eliminar',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    _simulatedReplyDelayTimer?.cancel();
    _simulatedReplyTypingTimer?.cancel();
    _typingTimeoutTimer?.cancel();
    HapticFeedback.mediumImpact();

    ChatService.instance.deleteChat(
      chatId: _chatId,
      counterpartName: providerName,
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Chat con $providerName eliminado.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/chats');
    }
  }

  void _openReportCounterpart() {
    SoundService.playButtonClick();
    HapticFeedback.lightImpact();
    ReportUserBottomSheet.show(
      context: context,
      reportedId: _counterpartId,
      reportedName: providerName,
      reportedRole: _counterpartRoleLabel,
      reportedAvatar: providerAvatar,
      reportedLocation: _counterpartLocation,
    );
  }

  void _showChatOptionsSheet() {
    SoundService.playButtonClick();
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        final primaryColor = AppTheme.getPrimaryColor(sheetContext);
        final cardColor = AppTheme.getElevatedCardColor(sheetContext);
        final textColor = AppTheme.getTextColor(sheetContext);
        final subtextColor = AppTheme.getSecondaryTextColor(sheetContext);
        final borderColor = AppTheme.getBorderColor(sheetContext);
        final roleTitle = _isTalkingToBuyer ? 'Comprador' : 'Proveedor';

        Widget buildOptionsContent() {
          final isFav = _isCounterpartFavorite();
          final isBlocked = _isChatBlocked;

          return Container(
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border(top: BorderSide(color: borderColor)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: borderColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundImage: _resolveImageProvider(providerAvatar),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                providerName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: textColor,
                                ),
                              ),
                              Text(
                                '$roleTitle • Opciones del chat',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: subtextColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Divider(height: 1, color: borderColor),
                    const SizedBox(height: 6),
                    ListTile(
                      key: const ValueKey('chat_option_favorite'),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      leading: CircleAvatar(
                        radius: 20,
                        backgroundColor: (isFav
                                ? AppTheme.functionalFavorite
                                : primaryColor)
                            .withValues(alpha: 0.12),
                        child: Icon(
                          isFav
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: isFav
                              ? AppTheme.functionalFavorite
                              : primaryColor,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        isFav ? 'Quitar de favoritos' : 'Agregar a favoritos',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: textColor,
                        ),
                      ),
                      subtitle: Text(
                        isFav
                            ? 'Eliminar este $_counterpartRoleLabel de tus favoritos'
                            : 'Guardar este $_counterpartRoleLabel como favorito',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: subtextColor,
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _toggleCounterpartFavorite();
                      },
                    ),
                    ListTile(
                      key: const ValueKey('chat_option_block'),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      leading: CircleAvatar(
                        radius: 20,
                        backgroundColor: (isBlocked
                                ? primaryColor
                                : AppTheme.functionalOffer)
                            .withValues(alpha: 0.14),
                        child: Icon(
                          isBlocked
                              ? Icons.lock_open_rounded
                              : Icons.block_rounded,
                          color: isBlocked
                              ? primaryColor
                              : AppTheme.functionalOffer,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        isBlocked ? 'Desbloquear chat' : 'Bloquear chat',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: textColor,
                        ),
                      ),
                      subtitle: Text(
                        isBlocked
                            ? 'Permitir que este $_counterpartRoleLabel vuelva a enviarte mensajes'
                            : 'Este $_counterpartRoleLabel no podrá enviarte mensajes',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: subtextColor,
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        if (isBlocked) {
                          _unblockChat();
                        } else {
                          _confirmBlockChat();
                        }
                      },
                    ),
                    ListTile(
                      key: const ValueKey('chat_option_delete'),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      leading: CircleAvatar(
                        radius: 20,
                        backgroundColor: AppTheme.functionalError.withValues(
                          alpha: 0.12,
                        ),
                        child: const Icon(
                          Icons.delete_outline_rounded,
                          color: AppTheme.functionalError,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        'Eliminar chat',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: AppTheme.functionalError,
                        ),
                      ),
                      subtitle: Text(
                        'Borra esta conversación de tu lista de chats',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: subtextColor,
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _confirmDeleteChat();
                      },
                    ),
                    ListTile(
                      key: const ValueKey('chat_option_report'),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      leading: CircleAvatar(
                        radius: 20,
                        backgroundColor: AppTheme.functionalError.withValues(
                          alpha: 0.12,
                        ),
                        child: const Icon(
                          Icons.flag_outlined,
                          color: AppTheme.functionalError,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        'Reportar $_counterpartRoleLabel',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: AppTheme.functionalError,
                        ),
                      ),
                      subtitle: Text(
                        'Informa un problema o comportamiento inadecuado',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: subtextColor,
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _openReportCounterpart();
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return ValueListenableBuilder<List<Map<String, dynamic>>>(
          valueListenable: _isTalkingToBuyer
              ? globalFavoriteBuyers
              : globalFavoriteProviders,
          builder: (_, _, _) {
            return ValueListenableBuilder<Set<String>>(
              valueListenable: ChatService.instance.blockedChatKeysNotifier,
              builder: (_, _, _) => buildOptionsContent(),
            );
          },
        );
      },
    );
  }

  String _formatCurrentTime() {
    final now = DateTime.now();
    int hour = now.hour;
    int minute = now.minute;
    String period = hour >= 12 ? 'PM' : 'AM';
    if (hour > 12) hour -= 12;
    if (hour == 0) hour = 12;
    return '$hour:${minute.toString().padLeft(2, '0')} $period';
  }

  void _safeScrollToIndex(int targetIndex, {bool onlyIfNearBottom = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_itemScrollController.isAttached) return;
      if (onlyIfNearBottom && !_isUserNearBottom()) return;
      final maxIdx = _messages.length + (_typingUsersNotifier.value.isNotEmpty ? 1 : 0);
      final clampedIndex = targetIndex.clamp(0, maxIdx);
      try {
        _itemScrollController.scrollTo(
          index: clampedIndex,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      } catch (_) {
        // Ignora transición si el ScrollController fue desmontado en el frame actual.
      }
    });
  }

  void _scrollToBottom() {
    _safeScrollToIndex(_messages.length);
  }

  void _showCounterOfferModal({int? replaceProposalIndex}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    
    double proposedPrice = _productCurrentPrice;
    int quantity = _productCurrentQuantity;
    TextEditingController messageController = TextEditingController();
    TextEditingController priceController = TextEditingController(text: proposedPrice.toStringAsFixed(2));
    TextEditingController qtyController = TextEditingController(text: quantity.toString());

    String selectedUnit = _productUnit;
    List<String> availableUnits = _productAvailableUnits;

    Map<String, int> getUnitLimits(String unit) {
      if (unit.toLowerCase().contains('unidad')) return {'min': 5, 'max': 20};
      if (unit.toLowerCase().contains('libra')) return {'min': 2, 'max': 50};
      if (unit.toLowerCase().contains('saco')) return {'min': 1, 'max': 10};
      if (unit.toLowerCase().contains('caja')) return {'min': 1, 'max': 15};
      return {'min': 1, 'max': 99};
    }

    void updateQuantity(int newQty, Function setModalState) {
      var limits = getUnitLimits(selectedUnit);
      int min = limits['min']!;
      int max = limits['max']!;

      if (newQty < min || newQty == 0) newQty = min;
      if (newQty > max) newQty = max;

      setModalState(() {
        quantity = newQty;
        qtyController.text = quantity.toString();
        qtyController.selection = TextSelection.fromPosition(TextPosition(offset: qtyController.text.length));
      });
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            double currentParsedPrice = double.tryParse(priceController.text) ?? 0.0;
            double total = currentParsedPrice * quantity;
            double originalTotal = _productOriginalPrice * quantity;
            double discount = originalTotal > 0 ? ((_productOriginalPrice - currentParsedPrice) / _productOriginalPrice) * 100 : 0;

            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1a1c19) : const Color(0xFFf7faf5),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: const EdgeInsets.all(24),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Nueva Propuesta', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.bold, fontSize: 18, color: theme.colorScheme.primary)),
                          IconButton(
                            icon: Icon(Icons.close, color: isDark ? Colors.grey[400] : Colors.grey[600]),
                            onPressed: () => Navigator.pop(context),
                          )
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.black26 : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4, offset: const Offset(0, 2)),
                          ]
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: _buildProductThumbnail(_productImage, size: 60),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_productName, style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
                                ],
                              )
                            )
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text('Precio por unidad', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.w600, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: isDark ? Colors.black26 : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.5)),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: TextField(
                          controller: priceController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            hintText: '0.00',
                          ),
                          style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.w500, fontSize: 16, color: isDark ? Colors.white : Colors.black87),
                          onChanged: (val) {
                            setModalState(() {});
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Precio Original: \$${_productOriginalPrice.toStringAsFixed(2)}', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 12, color: isDark ? Colors.grey[400] : Colors.grey[600], fontWeight: FontWeight.w500)),
                          if (discount > 0)
                            Text('-${discount.toStringAsFixed(0)}%', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 12, color: const Color(0xFFF98436), fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 20),
                      
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Tipo de Unidad', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.w600, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
                          Text('Mín. ${getUnitLimits(selectedUnit)['min']} | Máx. ${getUnitLimits(selectedUnit)['max']}', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 12, color: isDark ? Colors.grey[400] : Colors.grey[600])),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: availableUnits.map((unit) {
                            final isSelected = selectedUnit == unit;
                            return GestureDetector(
                              onTap: () {
                                setModalState(() {
                                  selectedUnit = unit;
                                  updateQuantity(quantity, setModalState);
                                });
                              },
                              child: Container(
                                margin: const EdgeInsets.only(right: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isSelected ? theme.colorScheme.primary : (isDark ? Colors.grey[800] : const Color(0xFFe9eceb)),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  unit,
                                  style: TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontSize: 12,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                    color: isSelected ? Colors.white : (isDark ? Colors.grey[400] : const Color(0xFF88968f)),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),

                      const SizedBox(height: 20),
                      Text('Cantidad ($selectedUnit)', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.w600, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: isDark ? Colors.black26 : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4, offset: const Offset(0, 2)),
                          ]
                        ),
                        padding: const EdgeInsets.all(4),
                        child: Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.remove),
                              onPressed: () => updateQuantity(quantity - 1, setModalState),
                            ),
                            Expanded(
                              child: TextField(
                                controller: qtyController,
                                keyboardType: TextInputType.number,
                                textAlign: TextAlign.center,
                                style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.bold, fontSize: 18, color: isDark ? Colors.white : Colors.black87),
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                  isDense: true,
                                ),
                                onChanged: (val) {
                                  if (val.isEmpty) return;
                                  int newQty = int.tryParse(val) ?? getUnitLimits(selectedUnit)['min']!;
                                  setModalState(() {
                                    quantity = newQty;
                                  });
                                },
                                onSubmitted: (val) {
                                  int newQty = int.tryParse(val) ?? getUnitLimits(selectedUnit)['min']!;
                                  updateQuantity(newQty, setModalState);
                                },
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.add),
                              onPressed: () => updateQuantity(quantity + 1, setModalState),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text('Mensaje al vendedor (Opcional)', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.w600, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: messageController,
                        maxLines: 3,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: isDark ? Colors.black26 : Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          hintText: 'Justifica tu nueva propuesta...',
                          hintStyle: TextStyle(color: isDark ? Colors.grey[500] : Colors.grey[400]),
                        ),
                        style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 14, color: isDark ? Colors.white : Colors.black87),
                      ),
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.1)),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Subtotal ($quantity x \$${currentParsedPrice.toStringAsFixed(2)})', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 14, color: isDark ? Colors.grey[400] : Colors.grey[600])),
                                Text('\$${total.toStringAsFixed(2)}', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 14, color: isDark ? Colors.grey[400] : Colors.grey[600])),
                              ],
                            ),
                            const Divider(height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('Total de la Propuesta', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? Colors.white : Colors.black87)),
                                Text('\$${total.toStringAsFixed(2)}', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.w800, fontSize: 24, color: theme.colorScheme.primary)),
                              ],
                            )
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: theme.colorScheme.primary,
                            foregroundColor: theme.colorScheme.onPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.send, size: 18),
                          label: const Text('ENVIAR PROPUESTA', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.bold, letterSpacing: 1.2)),
                          onPressed: () {
                            Navigator.pop(context);
                            _sendCounterOffer(
                              proposedPrice: currentParsedPrice,
                              quantity: quantity,
                              message: messageController.text.trim(),
                              replaceIndex: replaceProposalIndex,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
        );
      }
    );
  }

  void _sendCounterOffer({required double proposedPrice, required int quantity, required String message, int? replaceIndex}) {
    setState(() {
      if (replaceIndex != null && replaceIndex >= 0 && replaceIndex < _messages.length) {
        _messages[replaceIndex]['proposalDetails']['status'] = 'cancelled';
        _messages.add({
          'id': _generateId(),
          'isMe': true,
          'message': 'He cancelado mi propuesta anterior.',
          'time': _formatCurrentTime(),
          'avatarUrl': sellerAvatar,
        });
        _rebuildMaps();
      }

      double originalTotal = _productOriginalPrice * quantity;
      double total = proposedPrice * quantity;
      double discount = originalTotal > 0 ? ((_productOriginalPrice - proposedPrice) / _productOriginalPrice) * 100 : 0;

      _messages.add({
        'id': _generateId(),
        'isMe': true,
        'senderRole': _currentSenderRoleTag,
        'type': 'proposal',
        'proposalDetails': {
          'proposedPrice': proposedPrice,
          'originalPrice': _productOriginalPrice,
          'quantity': quantity,
          'unit': _productUnit,
          'total': total,
          'discount': discount,
          'message': message,
          'status': 'pending',
        },
        'time': _formatCurrentTime(),
        'avatarUrl': sellerAvatar,
      });
      _rebuildMaps();
      _syncConversationSnapshotIfTracked();
      _scrollToBottom();
      _showProductCard();
    });
    _triggerSimulatedResponse(message.isNotEmpty ? message : 'Nueva propuesta de precio de \$${proposedPrice.toStringAsFixed(2)}');
  }

  void _sendLiveRequest() {
    setState(() {
      _messages.add({
        'id': _generateId(),
        'isMe': true,
        'senderRole': _currentSenderRoleTag,
        'type': 'live_request',
        'time': _formatCurrentTime(),
        'avatarUrl': sellerAvatar,
        'location': 'Valle Central',
        'spectators': '1,240',
      });
      _rebuildMaps();
      _syncConversationSnapshotIfTracked();
      _scrollToBottom();
    });
    _triggerSimulatedResponse('Solicitar Producto EnVivo');
  }

  void _showFullScreenImage(
    BuildContext context,
    String imagePath,
    bool? isLive, {
    String? time,
    int? verificationScore,
  }) {
    final canRequestLive = isLive == false && !_isNegotiationBlockedOrLocked;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (viewerContext) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            iconTheme: const IconThemeData(color: Colors.white),
          ),
          extendBodyBehindAppBar: true,
          body: Stack(
            children: [
              Center(
                child: InteractiveViewer(
                  panEnabled: true,
                  minScale: 0.5,
                  maxScale: 4.0,
                  child: buildChatImageWidget(
                    imagePath,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              if (isLive != null)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    top: false,
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF14181F).withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isLive
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                          width: 1.4,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              ChatImageOriginPill(isLive: isLive),
                              if (time != null && time.trim().isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    time.trim(),
                                    textAlign: TextAlign.end,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      color: Colors.white70,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isLive
                                ? 'Tomada en tiempo real con la cámara'
                                : 'Subida desde la galería — no fue tomada en el momento',
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (verificationScore != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Nivel de validación: $verificationScore pts',
                              style: GoogleFonts.plusJakartaSans(
                                color: Colors.white70,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                          if (canRequestLive) ...[
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              height: 44,
                              child: ElevatedButton.icon(
                                key: const ValueKey('fullscreen_request_live_btn'),
                                onPressed: () {
                                  HapticFeedback.selectionClick();
                                  SoundService.playButtonClick();
                                  Navigator.of(viewerContext).pop();
                                  _sendLiveRequest();
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF10B981),
                                  foregroundColor: const Color(0xFF06281E),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                icon: const Icon(Icons.videocam_rounded, size: 18),
                                label: Text(
                                  'Pedir En Vivo',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    
    final bgColor = isDark ? const Color(0xFF0f231d) : Colors.white;
    final borderColor = theme.colorScheme.primary.withValues(alpha: 0.1);

    return KeyboardListener(
      focusNode: _globalFocusNode,
      autofocus: true,
      onKeyEvent: (event) {
        if (event is KeyDownEvent && !_msgFocusNode.hasFocus) {
          final char = event.character;
          if (char != null && char.isNotEmpty) {
            _msgFocusNode.requestFocus();
            // Append character and move cursor to end
            _msgController.text = _msgController.text + char;
            _msgController.selection = TextSelection.fromPosition(
              TextPosition(offset: _msgController.text.length),
            );
          }
        }
      },
      child: Scaffold(
        backgroundColor: bgColor,
        body: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  _buildAppBar(theme, isDark, borderColor),
                  if (_showResponseTimeBanner)
                    _buildResponseTimeBanner(theme, isDark),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOut,
                    child: (!_isNegotiationFinalized && _isProductCardVisible)
                      ? _buildStickyProductCard(theme, isDark, borderColor) 
                      : const SizedBox.shrink(),
                  ),
                  Expanded(
                    child: _buildChatList(theme, isDark),
                  ),
                  _buildInputArea(theme, isDark, borderColor),
                ],
              ),
              if (!_isProductCardVisible && !_isNegotiationFinalized)
                Positioned(
                  top: 80,
                  right: 16,
                  child: GestureDetector(
                    onTap: _showProductCard,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2), 
                            blurRadius: 8, 
                            offset: const Offset(0, 4),
                          ),
                        ],
                        border: Border.all(color: theme.colorScheme.primary, width: 2),
                        image: DecorationImage(
                          image: _resolveImageProvider(_productImage),
                          fit: BoxFit.cover,
                        ),
                      ),
                      child: Align(
                        alignment: Alignment.bottomRight,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.touch_app, size: 12, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              if (_showSuccessOverlay)
                _buildSuccessLottieOverlay(theme, isDark),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar(ThemeData theme, bool isDark, Color borderColor) {
    final secondaryColor = AppTheme.getSecondaryTextColor(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1C19) : Colors.white,
        border: Border(bottom: BorderSide(color: borderColor)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => context.pop(),
                  child: Icon(Icons.arrow_back, color: theme.colorScheme.primary, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: const ValueKey('chat_header_profile_button'),
                      borderRadius: BorderRadius.circular(10),
                      onTap: _openCounterpartProfile,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    providerName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: isDark ? Colors.white : Colors.black87,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: secondaryColor,
                                ),
                              ],
                            ),
                            if (_isChatBlocked)
                              const Row(
                                key: ValueKey('status_blocked'),
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.block_rounded,
                                    size: 10,
                                    color: AppTheme.functionalError,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'BLOQUEADO',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      color: AppTheme.functionalError,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                ],
                              )
                            else
                              ValueListenableBuilder<Set<String>>(
                                valueListenable: _typingUsersNotifier,
                                builder: (context, typingUsers, child) {
                                  final isTyping = typingUsers.isNotEmpty;
                                  return AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 250),
                                    transitionBuilder: (child, animation) {
                                      return FadeTransition(
                                        opacity: animation,
                                        child: child,
                                      );
                                    },
                                    child: isTyping
                                        ? Row(
                                            key: const ValueKey('status_typing'),
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 8,
                                                height: 8,
                                                decoration: const BoxDecoration(
                                                  color: Color(0xFF2E7D32),
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              const Text(
                                                'ESCRIBIENDO...',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w900,
                                                  color: Color(0xFF2E7D32),
                                                  letterSpacing: 1.0,
                                                ),
                                              ),
                                            ],
                                          )
                                        : Row(
                                            key: const ValueKey('status_online'),
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 8,
                                                height: 8,
                                                decoration: const BoxDecoration(
                                                  color: Colors.green,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                'EN LÍNEA',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: theme.colorScheme.primary,
                                                  letterSpacing: 1.0,
                                                ),
                                              ),
                                            ],
                                          ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('chat_more_options_button'),
            tooltip: 'Opciones del chat',
            icon: Icon(Icons.more_vert, color: isDark ? Colors.grey[400] : Colors.grey[600]),
            onPressed: _showChatOptionsSheet,
          ),
        ],
      ),
    );
  }

  Widget _buildResponseTimeBanner(ThemeData theme, bool isDark) {
    final providerId = (widget.provider?['id'] ?? widget.provider?['code'] ?? widget.provider?['name'] ?? 'prov_granja_sol').toString();
    final metrics = ReviewsService.getProviderResponse(providerId);

    return Container(
      key: const ValueKey('chat_response_time_banner'),
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF162921) : const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF10B981).withValues(alpha: 0.3) : const Color(0xFF10B981).withValues(alpha: 0.35),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFF016042).withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.bolt_rounded,
              size: 16,
              color: Color(0xFF016042),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Tendrás respuesta aproximadamente en ~${metrics.formattedResponseTime} por este proveedor',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : const Color(0xFF065F46),
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('dismiss_response_time_banner'),
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            splashRadius: 16,
            onPressed: () {
              setState(() {
                _showResponseTimeBanner = false;
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStickyProductCard(ThemeData theme, bool isDark, Color borderColor) {
    final cardBg = isDark ? const Color(0xFF1a1c19) : Colors.white;

    return Container(
      color: isDark ? const Color(0xFF0f231d) : const Color(0xFFf5f8f7),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: AnimatedBuilder(
        animation: _floatAnimation,
        builder: (context, child) {
          return Transform.translate(
            offset: Offset(0, _floatAnimation.value),
            child: child,
          );
        },
        child: GestureDetector(
          onTap: () {
            context.push('/product_detail', extra: {
              'id': _productId,
              'name': _productName,
              'category': _productCategory,
              'sku': _productSku,
              'price': '\$${_productCurrentPrice.toStringAsFixed(2)}',
              'originalPrice': '\$${_productOriginalPrice.toStringAsFixed(2)}',
              'image': _productImage,
              'unit': _productUnit,
              'supplier': providerName,
              'rating': '4.8',
              'reviews': '124',
              'isFavorite': false,
            });
          },
          child: Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.2)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _productName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.black87,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'PRECIO DE COMPRA:',
                                        style: TextStyle(
                                          fontFamily: 'Plus Jakarta Sans',
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          '\$${_productCurrentPrice.toStringAsFixed(2)} / ${_productUnit.toLowerCase()}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Plus Jakarta Sans',
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: theme.colorScheme.primary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Text(
                                        'CANTIDAD:',
                                        style: TextStyle(
                                          fontFamily: 'Plus Jakarta Sans',
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          '$_productCurrentQuantity ${_productUnit.toLowerCase()}${_productCurrentQuantity == 1 ? '' : 's'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Plus Jakarta Sans',
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: isDark ? Colors.white : Colors.black87,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  _buildNegotiationCouponSlot(theme, isDark),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          color: isDark ? Colors.grey[800] : Colors.grey[200],
                          borderRadius: BorderRadius.circular(8),
                          image: DecorationImage(
                            image: _resolveImageProvider(_productImage),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.1),
                    border: Border.symmetric(
                      horizontal: BorderSide(color: theme.colorScheme.outline.withValues(alpha: 0.2)),
                    ),
                  ),
                  padding: const EdgeInsets.all(12.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Total a Pagar',
                              style: TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            if (_appliedCoupon != null)
                              Text(
                                _appliedDiscountAmount > 0
                                    ? 'Cupón ${_appliedCoupon!.code}: -\$${_appliedDiscountAmount.toStringAsFixed(2)}'
                                    : 'Beneficio: ${_appliedCoupon!.benefit.displayTitle}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? const Color(0xFF34D399)
                                      : const Color(0xFF016042),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          if (_appliedDiscountAmount > 0) ...[
                            Text(
                              '\$${_subtotalAmount.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.grey[400] : Colors.grey[600],
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            '\$${_finalTotalAmount.toStringAsFixed(2)}',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontWeight: FontWeight.w800,
                              fontSize: 20,
                              color: isDark ? Colors.white : theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: _isNegotiationBlockedOrLocked
                      ? Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF2c1c1c) : Colors.red[50],
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: isDark ? const Color(0xFF8A3A3A) : Colors.red[200]!),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                _isChatBlocked ? Icons.block_rounded : Icons.cancel,
                                color: isDark ? const Color(0xFFFF8B8B) : Colors.red[700],
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  _isChatBlocked ? 'CHAT BLOQUEADO' : 'NEGOCIACIÓN CANCELADA',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    letterSpacing: 1.0,
                                    color: isDark ? const Color(0xFFFF8B8B) : Colors.red[700],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : Row(
                          children: [
                            Expanded(
                              child: ElevatedButton(
                                key: const ValueKey('chat_cancel_negotiation_button'),
                                onPressed: () => _showCancelNegotiationBottomSheet(context),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red[50], 
                                  foregroundColor: Colors.red[700], 
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                ),
                                child: const Text('Cancelar', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.bold, fontSize: 13)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton(
                                key: const ValueKey('chat_finalize_negotiation_button'),
                                onPressed: () {
                                  if (UserSession.isProvider || _isTalkingToBuyer) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'El comprador es quien finaliza la negociación para emitir el documento PDF.',
                                        ),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                    return;
                                  }
                                  _finalizeNegotiationByBuyer();
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: (UserSession.isProvider || _isTalkingToBuyer)
                                      ? (isDark ? Colors.white10 : Colors.grey.shade200)
                                      : theme.colorScheme.primary.withValues(alpha: 0.15),
                                  foregroundColor: (UserSession.isProvider || _isTalkingToBuyer)
                                      ? (isDark ? Colors.grey[400] : Colors.grey[600])
                                      : (isDark ? Colors.white : theme.colorScheme.primary),
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                ),
                                child: Text(
                                  (UserSession.isProvider || _isTalkingToBuyer)
                                      ? 'Esperando cierre'
                                      : 'Finalizar',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNegotiationCouponSlot(ThemeData theme, bool isDark) {
    final primaryColor = AppTheme.getPrimaryColor(context);
    final borderColor = AppTheme.getBorderColor(context);

    return ValueListenableBuilder<List<Coupon>>(
      valueListenable: CouponsService.instance.activeBuyerCouponsNotifier,
      builder: (context, activeCoupons, _) {
        final results = CouponsService.instance.evaluateCouponsForNegotiation(
          subtotal: _subtotalAmount,
          productName: _productName,
          category: _productCategory,
          tags: _productTags,
          sku: _productSku,
          productId: _productId,
        );
        final applicableCount = results.where((r) => r.isApplicable).length;

        if (_appliedCoupon != null) {
          final coupon = _appliedCoupon!;
          return Container(
            key: const ValueKey('chat_applied_coupon_chip'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF10B981).withValues(alpha: 0.16)
                  : const Color(0xFFE5F0EB),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF10B981).withValues(alpha: 0.45)
                    : const Color(0xFF016042).withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.local_offer_rounded,
                  size: 14,
                  color: primaryColor,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: GestureDetector(
                    onTap: _isNegotiationBlockedOrLocked
                        ? null
                        : () => _showApplicableCouponsSheet(context),
                    child: Text(
                      '${coupon.code} (${coupon.benefit.displayTitle})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: primaryColor,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (!_isNegotiationBlockedOrLocked)
                  GestureDetector(
                    key: const ValueKey('chat_remove_coupon_button'),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      SoundService.playButtonClick();
                      setState(() {
                        _appliedCoupon = null;
                      });
                    },
                    child: Icon(
                      Icons.close_rounded,
                      size: 15,
                      color: primaryColor,
                    ),
                  ),
              ],
            ),
          );
        }

        return InkWell(
          key: const ValueKey('chat_add_coupon_button'),
          borderRadius: BorderRadius.circular(8),
          onTap: _isNegotiationBlockedOrLocked
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  SoundService.playButtonClick();
                  _showApplicableCouponsSheet(context);
                },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF1C222B)
                  : const Color(0xFFF7F9F8),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _isNegotiationBlockedOrLocked
                    ? borderColor
                    : primaryColor.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.local_offer_outlined,
                  size: 14,
                  color: _isNegotiationBlockedOrLocked
                      ? AppTheme.getSecondaryTextColor(context)
                      : primaryColor,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    applicableCount > 0
                        ? 'Agregar cupón ($applicableCount)'
                        : 'Agregar cupón',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _isNegotiationBlockedOrLocked
                          ? AppTheme.getSecondaryTextColor(context)
                          : primaryColor,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 15,
                  color: _isNegotiationBlockedOrLocked
                      ? AppTheme.getSecondaryTextColor(context)
                      : primaryColor,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  IconData _getCouponCategoryIcon(String category) {
    final cat = category.toUpperCase();
    if (cat.contains('FRUTA') ||
        cat.contains('VERDURA') ||
        cat.contains('VEGETAL')) {
      return Icons.local_grocery_store;
    } else if (cat.contains('ORG')) {
      return Icons.eco;
    } else if (cat.contains('PAN') || cat.contains('REPOST')) {
      return Icons.bakery_dining;
    } else if (cat.contains('LÁCT') || cat.contains('QUESO')) {
      return Icons.egg_outlined;
    } else if (cat.contains('CARN')) {
      return Icons.restaurant;
    }
    return Icons.local_offer;
  }

  String _formatCouponExpiry(DateTime dt) {
    const months = [
      'Ene',
      'Feb',
      'Mar',
      'Abr',
      'May',
      'Jun',
      'Jul',
      'Ago',
      'Sep',
      'Oct',
      'Nov',
      'Dic',
    ];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  void _showApplicableCouponsSheet(BuildContext parentContext) {
    _hideTimer?.cancel();
    showModalBottomSheet(
      context: parentContext,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext ctx) {
        return _ApplicableCouponsSheet(
          subtotal: _subtotalAmount,
          productName: _productName,
          productCategory: _productCategory,
          productSku: _productSku,
          productId: _productId,
          productTags: _productTags,
          appliedCoupon: _appliedCoupon,
          getCategoryIcon: _getCouponCategoryIcon,
          formatExpiry: _formatCouponExpiry,
          onSelectCoupon: (coupon) {
            setState(() {
              _appliedCoupon = coupon;
            });
          },
        );
      },
    );
  }

  void _showCancelNegotiationBottomSheet(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    
    String selectedReason = 'Encontré un mejor precio';
    final TextEditingController commentsController = TextEditingController(text: _msgController.text);
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF181d1a) : const Color(0xFFf7faf5),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.15),
                    blurRadius: 20,
                    offset: const Offset(0, -5),
                  )
                ],
              ),
              padding: EdgeInsets.only(
                left: 24,
                right: 24,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 48,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white24 : Colors.black12,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Cancelar Negociación',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: isDark ? const Color(0xFFffdad6) : const Color(0xFF93000a),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Lamentamos que la negociación no haya concluido. Por favor, ayúdanos a entender el motivo.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 20),
                  
                  // Product Preview Card
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0f1613) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? Colors.white12 : Colors.grey[200]!),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            image: DecorationImage(
                              image: _resolveImageProvider(_productImage),
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'PRODUCTO',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.0,
                                  color: isDark ? const Color(0xFF67C83B) : const Color(0xFF00462f),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _productName,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '\$${_finalTotalAmount.toStringAsFixed(2)}',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: isDark ? const Color(0xFF67C83B) : const Color(0xFF00462f),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  
                  // Reasons List
                  ...[
                    'Encontré un mejor precio',
                    'El producto ya no está disponible',
                    'Cambio de planes',
                    'Problemas con el proveedor',
                    'Otro (especificar)',
                  ].map((reason) {
                    final isSelected = selectedReason == reason;
                    return InkWell(
                      onTap: () {
                        setModalState(() {
                          selectedReason = reason;
                        });
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected 
                                      ? (isDark ? const Color(0xFF67C83B) : const Color(0xFF00462f))
                                      : (isDark ? Colors.white30 : Colors.black26),
                                  width: isSelected ? 6 : 2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              reason,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                color: isSelected 
                                    ? (isDark ? const Color(0xFF67C83B) : const Color(0xFF00462f))
                                    : (isDark ? Colors.grey[300] : Colors.black87),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  
                  const SizedBox(height: 16),
                  
                  // Comments area header with character counter and mandatory label
                  Builder(
                    builder: (context) {
                      final bool isCommentRequired = selectedReason == 'Problemas con el proveedor' || selectedReason == 'Otro (especificar)';
                      final int currentLength = commentsController.text.trim().length;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                isCommentRequired ? 'Cuéntanos más (Obligatorio)*' : 'Cuéntanos más (Opcional)',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isCommentRequired 
                                      ? (isDark ? const Color(0xFFFFB4AB) : const Color(0xFFBA1A1A))
                                      : (isDark ? Colors.grey[400] : Colors.grey[700]),
                                ),
                              ),
                              Text(
                                '$currentLength/500',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
                                  color: isDark ? Colors.white38 : Colors.black38,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Container(
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF0f1613) : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isCommentRequired && currentLength < 28
                                    ? (isDark ? const Color(0xFFBA1A1A) : const Color(0xFFFFDAD6))
                                    : (isDark ? Colors.white12 : Colors.grey[200]!),
                                width: isCommentRequired && currentLength < 28 ? 1.5 : 1.0,
                              ),
                            ),
                            child: TextField(
                              controller: commentsController,
                              maxLines: 3,
                              maxLength: 500,
                              onChanged: (text) {
                                setModalState(() {});
                              },
                              style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 13),
                              decoration: InputDecoration(
                                hintText: isCommentRequired 
                                    ? 'Por favor, detalle el motivo (mínimo 28 caracteres)...' 
                                    : 'Cuéntanos más...',
                                hintStyle: TextStyle(color: isDark ? Colors.grey[500] : Colors.grey[400], fontSize: 13),
                                contentPadding: const EdgeInsets.all(12),
                                border: InputBorder.none,
                                counterText: '',
                              ),
                            ),
                          ),
                          if (isCommentRequired && currentLength < 28) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Icon(
                                  Icons.error_outline_rounded, 
                                  color: isDark ? const Color(0xFFFFB4AB) : const Color(0xFFBA1A1A), 
                                  size: 14
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Por favor brinde más detalles (faltan ${28 - currentLength} caracteres).',
                                    style: GoogleFonts.plusJakartaSans(
                                      color: isDark ? const Color(0xFFFFB4AB) : const Color(0xFFBA1A1A),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      );
                    }
                  ),
                  
                  const SizedBox(height: 20),
                  
                  // Buttons
                  Builder(
                    builder: (context) {
                      final bool isCommentRequired = selectedReason == 'Problemas con el proveedor' || selectedReason == 'Otro (especificar)';
                      final int currentLength = commentsController.text.trim().length;
                      final bool isButtonEnabled = !isCommentRequired || (currentLength >= 28 && currentLength <= 500);
                      
                      return ElevatedButton(
                        key: const ValueKey('chat_confirm_cancellation_button'),
                        onPressed: isButtonEnabled ? () {
                          final finalReason = selectedReason == 'Otro (especificar)' 
                              ? (commentsController.text.isNotEmpty ? commentsController.text : 'Otro motivo')
                              : selectedReason;
                          
                          Navigator.pop(context);
                          
                          _confirmCancellation(finalReason, commentsController.text);
                        } : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isButtonEnabled ? const Color(0xFFba1a1a) : (isDark ? Colors.white12 : Colors.black12),
                          foregroundColor: isButtonEnabled ? Colors.white : (isDark ? Colors.white30 : Colors.black38),
                          minimumSize: const Size(double.infinity, 48),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                        child: Text(
                          'Confirmar Cancelación',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      );
                    }
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                      foregroundColor: isDark ? Colors.grey[300] : Colors.grey[700],
                      minimumSize: const Size(double.infinity, 48),
                    ),
                    child: Text(
                      'Volver',
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _confirmCancellation(String reason, String comments) {
    _simulatedReplyDelayTimer?.cancel();
    _simulatedReplyTypingTimer?.cancel();
    _typingTimeoutTimer?.cancel();
    _typingUsersNotifier.value = <String>{};

    final cancelledByRole =
        (UserSession.isProvider || _isTalkingToBuyer) ? 'proveedor' : 'comprador';

    setState(() {
      _isChatLocked = true;
      _isNegotiationCancelled = true;
      _cancellationReason = reason;

      // Update proposal status of the last proposal message to 'cancelled' if any
      for (int i = _messages.length - 1; i >= 0; i--) {
        if (_messages[i]['type'] == 'proposal') {
          _messages[i]['proposalDetails']['status'] = 'cancelled';
          break;
        }
      }

      // Add the system cancellation message to the list
      _messages.add({
        'id': 'msg_cancelled_system_${_generateId()}',
        'isMe': false,
        'type': 'system_cancelled',
        'cancelledByRole': cancelledByRole,
        'message': reason,
        'comments': comments,
        'time': 'Justo ahora',
        'avatarUrl': sellerAvatar,
      });
      _rebuildMaps();
    });

    _isSyncingToChatService = true;
    try {
      ChatService.instance.cancelNegotiation(
        chatId: _chatId,
        counterpartName: providerName,
        reason: reason,
        comments: comments,
        cancelledByRole: cancelledByRole,
        activeProduct: _buildCurrentProductMap(),
        messages: _messages,
      );
    } finally {
      _isSyncingToChatService = false;
    }

    // Auto-scroll to the bottom to show the system card
    _scrollToBottom();
  }

  void _showReopenChatWithProductSheet(
    BuildContext context, {
    required bool isProviderMode,
  }) {
    if (_isChatBlocked || _isNegotiationFinalized) return;
    SoundService.playButtonClick();
    HapticFeedback.lightImpact();

    final deprioritizeName =
        (_cancellationReason ?? '').toLowerCase().contains('disponible')
            ? _productName
            : null;
    final candidates = ChatService.instance.buildSelectableProductsForChat(
      providerName: providerName,
      deprioritizeProductName: deprioritizeName,
    );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return _ReopenChatProductSheet(
          isProviderMode: isProviderMode,
          counterpartName: providerName,
          products: candidates,
          onBrowseProviderCatalog: !isProviderMode
              ? () {
                  Navigator.pop(sheetContext);
                  _openCounterpartProfile();
                }
              : null,
          onConfirm: ({
            required Map<String, dynamic> product,
            required double unitPrice,
            required int quantity,
            required String unit,
            required bool isWholesale,
            required String note,
          }) {
            Navigator.pop(sheetContext);
            if (isProviderMode) {
              _reopenChatByProviderProduct(
                product: product,
                unitPrice: unitPrice,
                quantity: quantity,
                unit: unit,
                isWholesale: isWholesale,
                note: note,
              );
            } else {
              _reopenChatByBuyerNewNegotiation(
                product: product,
                unitPrice: unitPrice,
                quantity: quantity,
                unit: unit,
                note: note,
              );
            }
          },
        );
      },
    );
  }

  void _reopenChatByBuyerNewNegotiation({
    required Map<String, dynamic> product,
    required double unitPrice,
    required int quantity,
    required String unit,
    String note = '',
  }) {
    final normalizedProduct = {
      ...product,
      'price': unitPrice,
      'quantity': quantity,
      'unit': unit,
    };

    SoundService.playNegotiation();
    HapticFeedback.mediumImpact();
    _floatController.repeat(reverse: true);
    _startHideTimer();

    setState(() {
      _applyProductMapToState(normalizedProduct);
      _isChatLocked = false;
      _isNegotiationCancelled = false;
      _isNegotiationFinalized = false;
      _cancellationReason = null;
      _isProductCardVisible = true;
      _hasRestoredOrReopenedHistory = true;

      _messages.add({
        'id': 'msg_reopened_${_generateId()}',
        'isMe': false,
        'type': 'system_reopened',
        'reopenBy': 'buyer',
        'productName': _productName,
        'message':
            'Se inició una nueva negociación con $providerName. El chat vuelve a estar disponible.',
        'time': _formatCurrentTime(),
        'avatarUrl': sellerAvatar,
      });

      final greetingText = note.trim().isNotEmpty
          ? note.trim()
          : '¡Hola $providerName! Quisiera iniciar una nueva negociación por $_productName ($_productCurrentQuantity ${_productUnit.toLowerCase()} a \$${_productCurrentPrice.toStringAsFixed(2)} c/u).';

      _messages.add({
        'id': 'msg_neg_init_${_generateId()}',
        'isMe': true,
        'senderRole': 'buyer',
        'message': greetingText,
        'time': _formatCurrentTime(),
        'avatarUrl': sellerAvatar,
      });
      _rebuildMaps();
    });

    _isSyncingToChatService = true;
    try {
      ChatService.instance.reopenByNewNegotiation(
        chatId: _chatId,
        counterpartName: providerName,
        product: _buildCurrentProductMap(),
        messages: _messages,
      );
    } finally {
      _isSyncingToChatService = false;
    }

    _scrollToBottom();
  }

  void _reopenChatByProviderProduct({
    required Map<String, dynamic> product,
    required double unitPrice,
    required int quantity,
    required String unit,
    required bool isWholesale,
    String note = '',
  }) {
    final normalizedProduct = {
      ...product,
      'price': unitPrice,
      'quantity': quantity,
      'unit': unit,
      'saleType': isWholesale ? 'Por Mayor' : 'Al Detalle',
      'isWholesale': isWholesale,
    };

    SoundService.playNegotiation();
    HapticFeedback.mediumImpact();
    _floatController.repeat(reverse: true);
    _startHideTimer();

    final originalUnitPrice = parseProductPrice(
      product['originalPrice'] ?? unitPrice,
      fallback: unitPrice,
    );
    final total = unitPrice * quantity;
    final discount = (originalUnitPrice > unitPrice && originalUnitPrice > 0)
        ? ((originalUnitPrice - unitPrice) / originalUnitPrice) * 100
        : 0.0;

    setState(() {
      _applyProductMapToState(normalizedProduct);
      _isChatLocked = false;
      _isNegotiationCancelled = false;
      _isNegotiationFinalized = false;
      _cancellationReason = null;
      _isProductCardVisible = true;
      _hasRestoredOrReopenedHistory = true;

      _messages.add({
        'id': 'msg_reopened_${_generateId()}',
        'isMe': false,
        'type': 'system_reopened',
        'reopenBy': 'provider',
        'productName': _productName,
        'message':
            'El proveedor abrió nuevamente el chat enviando $_productName para negociar.',
        'time': _formatCurrentTime(),
        'avatarUrl': sellerAvatar,
      });

      _messages.add({
        'id': 'msg_reopen_offer_${_generateId()}',
        'isMe': UserSession.isProvider || _isTalkingToBuyer,
        'senderRole': 'provider',
        'type': 'proposal',
        'proposalDetails': {
          'isProviderProductOffer': true,
          'productId': _productId,
          'productName': _productName,
          'productImage': _productImage,
          'productQuality': _productQuality,
          'unit': _productUnit,
          'proposedPrice': unitPrice,
          'originalPrice': originalUnitPrice,
          'quantity': quantity,
          'total': total,
          'discount': discount,
          'message': note.trim().isNotEmpty
              ? note.trim()
              : 'Te envío este producto disponible para que iniciemos una nueva negociación.',
          'status': 'pending',
        },
        'time': _formatCurrentTime(),
        'avatarUrl': sellerAvatar,
      });
      _rebuildMaps();
    });

    _isSyncingToChatService = true;
    try {
      ChatService.instance.reopenByProviderProduct(
        chatId: _chatId,
        counterpartName: providerName,
        product: _buildCurrentProductMap(),
        messages: _messages,
      );
    } finally {
      _isSyncingToChatService = false;
    }

    _scrollToBottom();
  }

  void _finalizeNegotiationByBuyer() {
    if (_isNegotiationBlockedOrLocked || _isNegotiationFinalized) return;

    _hideTimer?.cancel();
    _simulatedReplyDelayTimer?.cancel();
    _simulatedReplyTypingTimer?.cancel();
    _typingTimeoutTimer?.cancel();
    _typingUsersNotifier.value = <String>{};

    final items = <NegotiationItemData>[
      NegotiationItemData(
        productId: _productId,
        name: _productName,
        category: _productCategory,
        sku: _productSku,
        quality: _productQuality,
        unit: _productUnit,
        quantity: _productCurrentQuantity,
        unitPrice: _productCurrentPrice,
        originalPrice: _productOriginalPrice,
        imageUrl: _productImage,
      ),
    ];

    final record = NegotiationClosureService.instance.finalizeNegotiationByBuyer(
      chatKey: _chatId ?? providerName,
      items: items,
      buyerId: UserSession.currentUserId,
      buyerName: (UserSession.fullName != null && UserSession.fullName!.trim().isNotEmpty)
          ? UserSession.fullName!.trim()
          : 'Juan Pérez',
      buyerProvince: (UserSession.state != null && UserSession.state!.trim().isNotEmpty)
          ? UserSession.state!.trim()
          : 'Santo Domingo, RD',
      providerId: _counterpartId,
      providerName: providerName,
      providerProvince: _counterpartLocation,
      discountAmount: _appliedDiscountAmount,
      couponCode: _appliedCoupon?.code,
      couponDescription: _appliedCoupon?.benefit.displayTitle,
    );

    SoundService.playNegotiation();
    HapticFeedback.mediumImpact();
    _floatController.stop();

    setState(() {
      _finalizedRecord = record;
      _isNegotiationFinalized = true;
      _isChatLocked = true;
      _isProductCardVisible = false;
      _showSuccessOverlay = true;

      for (int i = _messages.length - 1; i >= 0; i--) {
        if (_messages[i]['type'] == 'proposal' &&
            _messages[i]['proposalDetails'] is Map &&
            _messages[i]['proposalDetails']['status'] == 'pending') {
          _messages[i]['proposalDetails']['status'] = 'accepted';
        }
      }

      _messages.add({
        'id': 'msg_finalized_system_${DateTime.now().millisecondsSinceEpoch}',
        'isMe': false,
        'type': 'system_finalized',
        'negotiationNumber': record.negotiationNumber,
        'time': _formatCurrentTime(),
        'avatarUrl': sellerAvatar,
      });
      _rebuildMaps();
    });

    _successOverlayTimer?.cancel();
    _successOverlayTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted && _showSuccessOverlay) {
        setState(() {
          _showSuccessOverlay = false;
        });
      }
    });

    _scrollToBottom();
  }

  Widget _buildSuccessLottieOverlay(ThemeData theme, bool isDark) {
    final cardColor = AppTheme.getElevatedCardColor(context);
    final borderColor = AppTheme.getBorderColor(context);
    final primaryColor = AppTheme.getPrimaryColor(context);
    final textColor = AppTheme.getTextColor(context);
    final secondaryColor = AppTheme.getSecondaryTextColor(context);
    final number = _finalizedRecord?.negotiationNumber ?? '';

    return Positioned.fill(
      key: const ValueKey('chat_success_lottie_overlay'),
      child: GestureDetector(
        onTap: () {
          _successOverlayTimer?.cancel();
          setState(() => _showSuccessOverlay = false);
        },
        child: Container(
          color: Colors.black.withValues(alpha: 0.45),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 320),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: borderColor),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 140,
                  height: 140,
                  child: Lottie.asset(
                    'assets/animations/Succes.json',
                    repeat: false,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => Icon(
                      Icons.check_circle_rounded,
                      size: 80,
                      color: primaryColor,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '¡Negociación Finalizada!',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
                if (number.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      number,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: primaryColor,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Acuerdo cerrado y comprobante PDF emitido.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: secondaryColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFinalizedNegotiationBubble(
    ThemeData theme,
    bool isDark, {
    String? negotiationNumber,
  }) {
    return ValueListenableBuilder<List<FinalizedNegotiationRecord>>(
      valueListenable: NegotiationClosureService.instance.recordsNotifier,
      builder: (context, records, _) {
        FinalizedNegotiationRecord? record;
        if (negotiationNumber != null && negotiationNumber.isNotEmpty) {
          record = NegotiationClosureService.instance.findByNegotiationNumber(
            negotiationNumber,
          );
        }
        record ??= _finalizedRecord;
        if (record == null) return const SizedBox.shrink();

        final activeRecord = record;
        final isProviderView = UserSession.isProvider || _isTalkingToBuyer;
        final primaryColor = AppTheme.getPrimaryColor(context);
        final cardColor = AppTheme.getCardColor(context);
        final elevatedColor = AppTheme.getElevatedCardColor(context);
        final textColor = AppTheme.getTextColor(context);
        final secondaryColor = AppTheme.getSecondaryTextColor(context);
        final borderColor = AppTheme.getBorderColor(context);
        final suggestions = activeRecord.suggestedProducts.take(3).toList();

        return Center(
          child: Container(
            key: const ValueKey('chat_finalized_system_card'),
            margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            constraints: const BoxConstraints(maxWidth: 380),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: primaryColor.withValues(alpha: isDark ? 0.45 : 0.3),
                width: 1.4,
              ),
              boxShadow: isDark
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Encabezado + Número de negociación
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.verified_rounded,
                        color: primaryColor,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isProviderView
                                ? 'Negociación Finalizada'
                                : '¡Negociación Finalizada!',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: textColor,
                            ),
                          ),
                          Text(
                            isProviderView
                                ? 'El comprador cerró la negociación y se emitió el documento.'
                                : 'Negocio cerrado con comprobante PDF emitido.',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              color: secondaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: primaryColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'N° NEGOCIACIÓN',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: secondaryColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          activeRecord.negotiationNumber,
                          key: const ValueKey('chat_finalized_negotiation_number'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: primaryColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Datos de la negociación emitida
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: elevatedColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isProviderView
                            ? 'DOCUMENTO EMITIDO'
                            : 'RESUMEN DEL ACUERDO EMITIDO',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: secondaryColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildFinalizedDetailRow(
                        'Producto',
                        activeRecord.productName,
                        textColor,
                        secondaryColor,
                      ),
                      const SizedBox(height: 4),
                      _buildFinalizedDetailRow(
                        'Cantidad',
                        '${activeRecord.quantity} ${activeRecord.unit.toLowerCase()}${activeRecord.quantity == 1 ? '' : 's'}',
                        textColor,
                        secondaryColor,
                      ),
                      const SizedBox(height: 4),
                      _buildFinalizedDetailRow(
                        'Precio acordado',
                        '\$${activeRecord.unitPrice.toStringAsFixed(2)} / ${activeRecord.unit.toLowerCase()}',
                        textColor,
                        secondaryColor,
                      ),
                      if (activeRecord.discountAmount > 0) ...[
                        const SizedBox(height: 4),
                        _buildFinalizedDetailRow(
                          'Descuento (${activeRecord.couponCode ?? "Cupón"})',
                          '-\$${activeRecord.discountAmount.toStringAsFixed(2)}',
                          primaryColor,
                          secondaryColor,
                        ),
                      ],
                      const Divider(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Total Final',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                          ),
                          Text(
                            '\$${activeRecord.finalTotal.toStringAsFixed(2)}',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: primaryColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Acciones PDF ahí mismo en el chat
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        key: const ValueKey('chat_finalized_view_pdf_btn'),
                        onPressed: () {
                          SoundService.playButtonClick();
                          context.push('/pdf_preview', extra: activeRecord.pdfPayload);
                        },
                        icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
                        label: const Text('Ver PDF'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          backgroundColor: primaryColor,
                          foregroundColor: isDark ? const Color(0xFF06281E) : Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          textStyle: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const ValueKey('chat_finalized_download_pdf_btn'),
                        onPressed: () async {
                          SoundService.playButtonClick();
                          try {
                            final bytes = await PdfInvoiceService.generateInvoice(
                              activeRecord.pdfPayload,
                            );
                            await Printing.layoutPdf(
                              onLayout: (_) async => bytes,
                              name:
                                  'negociacion_${activeRecord.negotiationNumber.replaceAll('#', '')}.pdf',
                            );
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('No se pudo exportar el PDF: $e'),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.download_rounded, size: 17),
                        label: const Text('Descargar PDF'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          foregroundColor: primaryColor,
                          side: BorderSide(
                            color: primaryColor.withValues(alpha: 0.45),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          textStyle: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (isProviderView) ...[
                  // Vista del Proveedor: Realizada vs Completada
                  Container(
                    key: const ValueKey('chat_provider_closure_status'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: activeRecord.isCompletedForProvider
                          ? primaryColor.withValues(alpha: 0.12)
                          : AppTheme.functionalOffer.withValues(alpha: isDark ? 0.14 : 0.10),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: activeRecord.isCompletedForProvider
                            ? primaryColor.withValues(alpha: 0.35)
                            : AppTheme.functionalOffer.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.handshake_rounded,
                              size: 16,
                              color: primaryColor,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Contada como negociación realizada',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: textColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              activeRecord.isCompletedForProvider
                                  ? Icons.check_circle_rounded
                                  : Icons.hourglass_top_rounded,
                              size: 15,
                              color: activeRecord.isCompletedForProvider
                                  ? primaryColor
                                  : AppTheme.functionalOffer,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                activeRecord.isCompletedForProvider
                                    ? 'Negociación completada: el comprador ya publicó su reseña.'
                                    : 'Contará como negociación completada cuando el comprador te coloque su reseña.',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: secondaryColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  // Vista del Comprador: Aviso a Mis Reseñas + Máximo 3 sugerencias
                  InkWell(
                    key: const ValueKey('chat_go_to_reviews_banner'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      SoundService.playButtonClick();
                      context.push('/my-reviews');
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: elevatedColor,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.rate_review_outlined,
                            size: 17,
                            color: primaryColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Disponible en Mis Reseñas para calificar tu compra.',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: textColor,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: secondaryColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (suggestions.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Sugerencias para ti',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...List.generate(suggestions.length, (i) {
                      final suggestion = suggestions[i];
                      return Padding(
                        padding: EdgeInsets.only(
                          bottom: i == suggestions.length - 1 ? 0 : 8,
                        ),
                        child: _buildSuggestedProductTile(
                          index: i,
                          suggestion: suggestion,
                          elevatedColor: elevatedColor,
                          borderColor: borderColor,
                          textColor: textColor,
                          secondaryColor: secondaryColor,
                          primaryColor: primaryColor,
                        ),
                      );
                    }),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFinalizedDetailRow(
    String label,
    String value,
    Color textColor,
    Color secondaryColor,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              color: secondaryColor,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSuggestedProductTile({
    required int index,
    required Map<String, dynamic> suggestion,
    required Color elevatedColor,
    required Color borderColor,
    required Color textColor,
    required Color secondaryColor,
    required Color primaryColor,
  }) {
    final name = (suggestion['name'] ?? suggestion['title'] ?? 'Producto').toString();
    final price = (suggestion['price'] ?? '\$0.00').toString();
    final unit = (suggestion['unit'] ?? '').toString();
    final supplier = (suggestion['supplier'] ?? 'Proveedor').toString();
    final imageSrc = (suggestion['image'] ?? suggestion['img'] ?? '').toString();

    return InkWell(
      key: ValueKey('chat_suggested_product_$index'),
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        SoundService.playButtonClick();
        context.push('/product_detail', extra: suggestion);
      },
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: elevatedColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: _buildProductThumbnail(imageSrc, size: 46),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$supplier • $price ${unit.toLowerCase()}'.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: primaryColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 14,
              color: secondaryColor,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatList(ThemeData theme, bool isDark) {
    return Container(
      color: isDark ? const Color(0xFF0f231d) : const Color(0xFFf5f8f7),
      child: ValueListenableBuilder<Set<String>>(
        valueListenable: _typingUsersNotifier,
        builder: (context, typingUsers, child) {
          final hasTyping = typingUsers.isNotEmpty;
          return ScrollablePositionedList.builder(
            itemScrollController: _itemScrollController,
            itemPositionsListener: _itemPositionsListener,
            initialScrollIndex: (_isNegotiationFinalized ||
                    _isNegotiationCancelled ||
                    _hasRestoredOrReopenedHistory)
                ? _messages.length
                : 0,
            padding: const EdgeInsets.all(16),
            itemCount: _messages.length + 1 + (hasTyping ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == 0) {
                return Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      'HOY',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2.0,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                );
              }

              // Typing Indicator item at bottom of list
              if (index == _messages.length + 1) {
                return AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeInOut,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: hasTyping ? 1.0 : 0.0,
                    child: hasTyping
                        ? Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: TypingIndicator(
                              userName: typingUsers.first,
                              avatarUrl: buyerAvatar,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                );
              }

              final msg = _messages[index - 1];
              return Padding(
                key: ValueKey(msg['id']),
                padding: const EdgeInsets.only(bottom: 16),
                child: Dismissible(
                  key: ValueKey('dismiss_${msg['id']}_$index'),
                  direction: DismissDirection.startToEnd,
                  confirmDismiss: (direction) async {
                    _replyToMessage(msg);
                    return false;
                  },
                  background: Container(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.only(left: 16),
                    child: Icon(Icons.reply, color: theme.colorScheme.primary),
                  ),
                  child: _buildMessageRow(
                    context,
                    index: index - 1,
                    id: msg['id'],
                    isMe: _resolveMessageIsMe(msg),
                    message: msg['message'],
                    type: msg['type'],
                    proposalDetails: msg['proposalDetails'],
                    negotiationNumber: msg['negotiationNumber'] as String?,
                    reopenBy: msg['reopenBy'] as String?,
                    reopenedProductName: msg['productName'] as String?,
                    cancelledByRole: msg['cancelledByRole'] as String?,
                    imagePath: msg['imagePath'],
                    isLive: msg['isLive'],
                    verificationScore: msg['verificationScore'] as int?,
                    repliedTo: msg['repliedTo'],
                    time: msg['time'],
                    avatarUrl: msg['avatarUrl'],
                    theme: theme,
                    isDark: isDark,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildRepliedPhotoLabel(bool? isLive, {double fontSize = 12}) {
    final String label = isLive == null
        ? 'Foto'
        : (isLive ? 'Foto • En Vivo' : 'Foto • De galería');
    final Color color = isLive == null
        ? Colors.black87
        : (isLive ? const Color(0xFF065F46) : const Color(0xFF991B1B));
    final IconData icon = isLive == null
        ? Icons.photo
        : (isLive ? Icons.photo_camera_rounded : Icons.photo_library_rounded);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: fontSize, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: isLive != null ? FontWeight.w700 : FontWeight.normal,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildReopenedSystemBubble(
    BuildContext context, {
    required String? reopenBy,
    required String? productName,
    required String? message,
    required bool isDark,
  }) {
    final primaryColor = AppTheme.getPrimaryColor(context);
    final cardColor = AppTheme.getElevatedCardColor(context);
    final textColor = AppTheme.getTextColor(context);
    final subtextColor = AppTheme.getSecondaryTextColor(context);
    final isProviderReopen = reopenBy == 'provider';

    return Center(
      child: Container(
        key: const ValueKey('chat_reopened_system_card'),
        margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: primaryColor.withValues(alpha: isDark ? 0.45 : 0.35),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isProviderReopen
                    ? Icons.inventory_2_rounded
                    : Icons.handshake_rounded,
                color: primaryColor,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isProviderReopen
                        ? 'Chat Reabierto por el Proveedor'
                        : 'Nueva Negociación Iniciada',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    message ??
                        (productName != null && productName.isNotEmpty
                            ? 'El chat volvió a habilitarse para negociar $productName.'
                            : 'El chat volvió a estar disponible.'),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: subtextColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageRow(
    BuildContext context, {
    required int index,
    required String id,
    required bool isMe,
    String? message,
    String? type,
    Map<String, dynamic>? proposalDetails,
    String? negotiationNumber,
    String? reopenBy,
    String? reopenedProductName,
    String? cancelledByRole,
    String? imagePath,
    bool? isLive,
    int? verificationScore,
    Map<String, dynamic>? repliedTo,
    required String time,
    required String avatarUrl,
    required ThemeData theme,
    required bool isDark,
  }) {
    if (type == 'system_finalized') {
      return _buildFinalizedNegotiationBubble(
        theme,
        isDark,
        negotiationNumber: negotiationNumber,
      );
    }

    if (type == 'system_reopened') {
      return _buildReopenedSystemBubble(
        context,
        reopenBy: reopenBy,
        productName: reopenedProductName,
        message: message,
        isDark: isDark,
      );
    }

    if (type == 'system_cancelled') {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF2c1c1c) : const Color(0xFFFFF0F0),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: isDark ? const Color(0xFF8A3A3A) : const Color(0xFFFFC1C1), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF4A1F1F) : const Color(0xFFFFD6D6),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.cancel, color: isDark ? const Color(0xFFFF8B8B) : const Color(0xFFD32F2F), size: 24),
              ),
              const SizedBox(height: 12),
              Text(
                'Negociación Cancelada',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: isDark ? const Color(0xFFFFE0E0) : const Color(0xFFC2185B),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1F1212) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isDark ? Colors.white12 : Colors.grey[200]!),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MOTIVO DE CANCELACIÓN',
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w900,
                        fontSize: 9,
                        letterSpacing: 1.0,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      message ?? 'No especificado',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.grey[300] : Colors.grey[800],
                      ),
                    ),
                    if (_messages[index]['comments'] != null && _messages[index]['comments'].toString().isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF171a18) : const Color(0xFFF6F8F5),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: isDark ? Colors.white12 : Colors.grey[200]!),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.edit_note_rounded, color: theme.colorScheme.primary, size: 16),
                                const SizedBox(width: 4),
                                Text(
                                  cancelledByRole == 'proveedor'
                                      ? 'NOTA DEL PROVEEDOR'
                                      : 'NOTA DEL COMPRADOR',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 9,
                                    letterSpacing: 0.5,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _messages[index]['comments'],
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                fontStyle: FontStyle.italic,
                                color: isDark ? Colors.grey[300] : Colors.grey[750],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 14,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Los fondos retenidos (si los hubo) han sido liberados.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (type == 'proposal' && proposalDetails != null) {
      final String status = (proposalDetails['status'] ?? 'pending').toString();
      final bool isPending = status == 'pending';
      final bool isProviderProductOffer =
          proposalDetails['isProviderProductOffer'] == true;
      final String propProductName =
          (proposalDetails['productName'] ?? '').toString().trim();
      final String propProductImage =
          (proposalDetails['productImage'] ?? '').toString().trim();
      final String propProductQuality =
          (proposalDetails['productQuality'] ?? '').toString().trim();
      final String propUnit =
          normalizeProductUnit(proposalDetails['unit'], fallback: _productUnit)
              .toLowerCase();
      final int propQty = (proposalDetails['quantity'] as num?)?.toInt() ?? 1;
      final String propUnitQtyLabel = propQty == 1
          ? '$propQty $propUnit'
          : (propUnit == 'lb' || propUnit == 'kg' || propUnit.endsWith('s')
              ? '$propQty $propUnit'
              : (propUnit == 'unidad'
                  ? '$propQty unidades'
                  : '$propQty ${propUnit}s'));
      final double discountValue =
          (proposalDetails['discount'] as num?)?.toDouble() ?? 0.0;

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isMe)
              Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 20),
                child: CircleAvatar(
                  radius: 16,
                  backgroundImage: NetworkImage(avatarUrl),
                ),
              ),
            Flexible(
              child: Column(
                crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Text(isMe ? 'Tú' : providerName, style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 12, fontWeight: FontWeight.w500, color: isDark ? Colors.grey[400] : Colors.grey[600])),
                  const SizedBox(height: 4),
                  
                  if (proposalDetails['message'] != null && proposalDetails['message'].isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isMe ? theme.colorScheme.primary : (isDark ? const Color(0xFF1f2937) : Colors.white),
                        borderRadius: BorderRadius.circular(16).copyWith(
                          bottomRight: isMe ? const Radius.circular(4) : const Radius.circular(16),
                          bottomLeft: !isMe ? const Radius.circular(4) : const Radius.circular(16),
                        ),
                        boxShadow: [
                          if (!isDark && !isMe)
                            BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4, offset: const Offset(0, 2))
                        ]
                      ),
                      child: Text(
                        proposalDetails['message'],
                        style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 14, color: isMe ? Colors.white : (isDark ? Colors.white : Colors.black87)),
                      ),
                    ),

                  Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(maxWidth: 320),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1a1c19) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? Colors.white12 : theme.colorScheme.outline.withValues(alpha: 0.2)),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 4)),
                      ]
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: isPending ? theme.colorScheme.primary : (status == 'accepted' ? Colors.green[700] : Colors.grey[600]),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isProviderProductOffer
                                    ? Icons.inventory_2_outlined
                                    : (isPending
                                        ? Icons.handshake
                                        : (status == 'accepted'
                                            ? Icons.check_circle
                                            : Icons.cancel)),
                                color: Colors.white,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  isPending
                                      ? (isProviderProductOffer
                                          ? (isMe
                                              ? 'PRODUCTO ENVIADO PARA NEGOCIAR'
                                              : 'PRODUCTO PARA NEGOCIAR')
                                          : (isMe
                                              ? 'CONTRAOFERTA ENVIADA'
                                              : 'CONTRAOFERTA RECIBIDA'))
                                      : (status == 'accepted'
                                          ? 'PROPUESTA ACEPTADA'
                                          : (status == 'rejected'
                                              ? 'PROPUESTA RECHAZADA'
                                              : 'PROPUESTA CANCELADA')),
                                  style: const TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.bold, fontSize: 12, color: Colors.white, letterSpacing: 1.0),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (isProviderProductOffer &&
                                  propProductName.isNotEmpty) ...[
                                Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: _buildProductThumbnail(
                                        propProductImage,
                                        size: 44,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            propProductName,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                              color: isDark
                                                  ? Colors.white
                                                  : Colors.black87,
                                            ),
                                          ),
                                          if (propProductQuality.isNotEmpty)
                                            Text(
                                              propProductQuality,
                                              style: GoogleFonts.plusJakartaSans(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: theme.colorScheme.primary,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const Divider(height: 20),
                              ],
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('Precio Propuesto', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.w900, fontSize: 10, color: isDark ? Colors.grey[400] : Colors.grey[600], letterSpacing: 1.0)),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              Text('\$${proposalDetails['proposedPrice'].toStringAsFixed(2)}', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.w800, fontSize: 20, color: theme.colorScheme.primary)),
                                              const SizedBox(width: 4),
                                              Text('/ $propUnit', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 12, color: isDark ? Colors.grey[400] : Colors.grey[600])),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text('Original', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.w900, fontSize: 10, color: isDark ? Colors.grey[400] : Colors.grey[600], letterSpacing: 1.0)),
                                      Text('\$${proposalDetails['originalPrice'].toStringAsFixed(2)}', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.grey[500] : Colors.grey[400], decoration: TextDecoration.lineThrough)),
                                    ],
                                  )
                                ],
                              ),
                              const Divider(height: 24),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Cantidad', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.w900, fontSize: 10, color: isDark ? Colors.grey[400] : Colors.grey[600], letterSpacing: 1.0)),
                                      Text(propUnitQtyLabel, style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
                                    ],
                                  ),
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.secondaryContainer,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.info, size: 14, color: theme.colorScheme.onSecondaryContainer),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text('Total: \$${proposalDetails['total'].toStringAsFixed(2)}', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.bold, fontSize: 10, color: theme.colorScheme.onSecondaryContainer, letterSpacing: 0.5), overflow: TextOverflow.ellipsis),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                ],
                              ),
                              if (discountValue > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 16),
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: isDark ? const Color(0xFF2d312e) : const Color(0xFFf7faf5),
                                      borderRadius: BorderRadius.circular(8),
                                      border: const Border(left: BorderSide(color: Color(0xFFF98436), width: 4)),
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Icon(Icons.analytics, size: 18, color: Color(0xFFF98436)),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            isProviderProductOffer
                                                ? (isMe
                                                    ? 'Ofreces un ${discountValue.toStringAsFixed(0)}% de descuento sobre el precio de referencia.'
                                                    : '$providerName te ofrece un ${discountValue.toStringAsFixed(0)}% de descuento sobre el precio de referencia.')
                                                : (isMe
                                                    ? 'Has solicitado un descuento del ${discountValue.toStringAsFixed(0)}% sobre el precio original.'
                                                    : '$providerName solicita un descuento del ${discountValue.toStringAsFixed(0)}% sobre el precio original.'),
                                            style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 12, color: isDark ? Colors.grey[300] : Colors.grey[700]),
                                          ),
                                        )
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (isPending)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            child: Column(
                              children: [
                                if (!isMe)
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: theme.colorScheme.primaryContainer,
                                      foregroundColor: theme.colorScheme.onPrimaryContainer,
                                      minimumSize: const Size(double.infinity, 48),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    icon: const Icon(Icons.check_circle, size: 18),
                                    label: const Text('ACEPTAR CONTRAOFERTA', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.bold, fontSize: 12, letterSpacing: 1.0)),
                                    onPressed: () => _acceptProposal(index),
                                  ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    if (!isMe)
                                      Expanded(
                                        child: TextButton(
                                          style: TextButton.styleFrom(
                                            backgroundColor: isDark ? Colors.white12 : Colors.grey[200],
                                            foregroundColor: isDark ? Colors.white : Colors.black87,
                                            padding: const EdgeInsets.symmetric(vertical: 14),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                          ),
                                          onPressed: () => _rejectProposal(index),
                                          child: const Text('RECHAZAR', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.bold, fontSize: 10, letterSpacing: 1.0)),
                                        ),
                                      ),
                                    if (!isMe)
                                      const SizedBox(width: 12),
                                    Expanded(
                                      child: OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          side: BorderSide(color: theme.colorScheme.primary),
                                          foregroundColor: theme.colorScheme.primary,
                                          padding: const EdgeInsets.symmetric(vertical: 14),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        ),
                                        onPressed: () => _showCounterOfferModal(replaceProposalIndex: index),
                                        child: const Text('NUEVA PROPUESTA', style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontWeight: FontWeight.bold, fontSize: 10, letterSpacing: 1.0)),
                                      ),
                                    ),
                                  ],
                                )
                              ],
                            ),
                          )
                      ],
                    ),
                  ),

                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(time, style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 10, color: isDark ? Colors.grey[500] : Colors.grey[400])),
                      if (isMe) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.done_all, size: 14, color: theme.colorScheme.primary),
                      ]
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (type == 'live_request') {
      return _buildLiveRequestBubble(
        context,
        isMe: isMe,
        time: time,
        avatarUrl: avatarUrl,
        theme: theme,
        isDark: isDark,
        location: proposalDetails?['location'] ?? 'Valle Central',
        spectators: proposalDetails?['spectators'] ?? '1,240',
      );
    }
    
    final bubbleColor = isMe 
      ? theme.colorScheme.primary 
      : (isDark ? const Color(0xFF1f2937) : Colors.white);
      
    final textColor = isMe 
      ? Colors.white 
      : (isDark ? Colors.grey[200] : Colors.black87);

    return Row(
      mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (!isMe) ...[
          CircleAvatar(
            radius: 14,
            backgroundImage: NetworkImage(avatarUrl),
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: ValueListenableBuilder<String?>(
            valueListenable: _highlightedMessageId,
            builder: (context, highlightedId, child) {
              final isHighlighted = highlightedId == id;
              return TweenAnimationBuilder<Color?>(
                duration: const Duration(milliseconds: 300),
                tween: ColorTween(
                  begin: bubbleColor,
                  end: isHighlighted ? theme.colorScheme.tertiaryContainer : bubbleColor,
                ),
                builder: (context, animatedColor, child) {
                  return Container(
                    constraints: const BoxConstraints(maxWidth: 280),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: animatedColor,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(16),
                        topRight: const Radius.circular(16),
                        bottomLeft: Radius.circular(isMe ? 16 : 0),
                        bottomRight: Radius.circular(isMe ? 0 : 16),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: child,
                  );
                },
                child: Column(
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (repliedTo != null)
                  GestureDetector(
                    onTap: () {
                      final targetId = repliedTo['id'] as String?;
                      if (targetId != null) {
                        _scrollToMessage(targetId);
                      }
                    },
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE6E9E4),
                        borderRadius: BorderRadius.circular(8),
                        border: Border(
                          left: BorderSide(
                            color: theme.colorScheme.primary,
                            width: 4,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            repliedTo['isMe'] == true ? 'Tú' : 'Finca La Esperanza',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          if (repliedTo['imagePath'] != null)
                            _buildRepliedPhotoLabel(repliedTo['isLive'] as bool?)
                          else
                            Text(
                              repliedTo['message'] ?? '',
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.black87,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (imagePath != null)
                  ChatImageMessageBubbleContent(
                    imagePath: imagePath,
                    isLive: isLive,
                    isMe: isMe,
                    isDark: isDark,
                    onTapImage: () => _showFullScreenImage(
                      context,
                      imagePath,
                      isLive,
                      time: time,
                      verificationScore: verificationScore,
                    ),
                    onTapBadge: isLive == null
                        ? null
                        : () => ChatImageAuthenticitySheet.show(
                              context,
                              isLive: isLive,
                              time: time,
                              verificationScore: verificationScore,
                              onRequestLivePhoto:
                                  !_isNegotiationBlockedOrLocked
                                      ? _sendLiveRequest
                                      : null,
                            ),
                  ),
                if (message != null && message.isNotEmpty)
                  Text(message, style: TextStyle(color: textColor, fontSize: 14, height: 1.4)),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      time,
                      style: TextStyle(
                        fontSize: 10,
                        color: isMe ? Colors.white70 : Colors.grey[400],
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.done_all, size: 14, color: Colors.white),
                    ]
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ),
    if (isMe) ...[
          const SizedBox(width: 8),
          CircleAvatar(
            radius: 14,
            backgroundImage: NetworkImage(avatarUrl),
          ),
        ]
      ],
    );
  }

  Widget _buildLiveRequestBubble(
    BuildContext context, {
    required bool isMe,
    required String time,
    required String avatarUrl,
    required ThemeData theme,
    required bool isDark,
    required String location,
    required String spectators,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe)
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 20),
              child: CircleAvatar(
                radius: 16,
                backgroundImage: NetworkImage(avatarUrl),
              ),
            ),
          Flexible(
            child: Column(
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Text(
                  isMe ? 'Tú' : 'Juan Pérez',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Stack(
                    children: [
                      BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 10.0, sigmaY: 10.0),
                        child: Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(maxWidth: 320),
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: isDark 
                                ? Colors.white.withValues(alpha: 0.05) 
                                : Colors.white.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                margin: const EdgeInsets.only(bottom: 16),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFba1a1a),
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFFba1a1a).withValues(alpha: 0.3),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const _PulseDot(),
                                    const SizedBox(width: 8),
                                    const Text(
                                      'LIVE',
                                      style: TextStyle(
                                        fontFamily: 'Plus Jakarta Sans',
                                        fontWeight: FontWeight.w900,
                                        fontSize: 10,
                                        color: Colors.white,
                                        letterSpacing: 2.0,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                'Solicitud de Cosecha envivo',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 22,
                                  height: 1.2,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'El comprador Juan Pérez Solicita ver la cosecha envivo',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                  color: const Color(0xFF3E7F67),
                                ),
                              ),
                              const SizedBox(height: 24),
                              Text(
                                'Pide una transmisión en directo para verificar la calidad del producto.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 12,
                                  color: isDark ? Colors.white70 : Colors.black54,
                                ),
                              ),
                              const SizedBox(height: 32),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: theme.colorScheme.primaryContainer,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(double.infinity, 56),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                  elevation: 8,
                                  shadowColor: theme.colorScheme.primary.withValues(alpha: 0.4),
                                ),
                                onPressed: () {},
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'En espera de respuesta',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'Plus Jakarta Sans',
                                          fontWeight: FontWeight.w900,
                                          fontSize: 12,
                                          letterSpacing: 1.5,
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: 12),
                                    Icon(Icons.access_time, size: 20),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextButton(
                                onPressed: () {},
                                style: TextButton.styleFrom(
                                  foregroundColor: const Color(0xFFba1a1a),
                                  minimumSize: const Size(double.infinity, 48),
                                ),
                                child: const Text(
                                  'cancelar envivo',
                                  style: TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  time,
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 10,
                    color: isDark ? Colors.grey[500] : Colors.grey[400],
                  ),
                ),
              ],
            ),
          ),
          if (isMe)
            Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 20),
              child: CircleAvatar(
                radius: 14,
                backgroundImage: NetworkImage(avatarUrl),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInputArea(ThemeData theme, bool isDark, Color borderColor) {
    if (_isChatBlocked) {
      final primaryColor = AppTheme.getPrimaryColor(context);
      return Container(
        key: const ValueKey('chat_blocked_banner'),
        decoration: BoxDecoration(
          color: AppTheme.getCardColor(context),
          border: Border(top: BorderSide(color: borderColor)),
        ),
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 12,
          bottom: MediaQuery.of(context).padding.bottom > 0
              ? MediaQuery.of(context).padding.bottom + 12
              : 14,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.functionalError.withValues(alpha: isDark ? 0.14 : 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppTheme.functionalError.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.block_rounded,
                color: AppTheme.functionalError,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Bloqueaste a este $_counterpartRoleLabel. No podrá enviarte mensajes.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.getTextColor(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: const ValueKey('chat_unblock_button'),
                onPressed: _unblockChat,
                style: OutlinedButton.styleFrom(
                  foregroundColor: primaryColor,
                  side: BorderSide(color: primaryColor.withValues(alpha: 0.6)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: const Size(0, 36),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  'Desbloquear',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_isChatLocked) {
      final isFinalized = _isNegotiationFinalized;
      final isProviderView = UserSession.isProvider || _isTalkingToBuyer;
      final primaryColor = AppTheme.getPrimaryColor(context);
      final secondaryTextColor = AppTheme.getSecondaryTextColor(context);

      return Container(
        key: ValueKey(
          isFinalized ? 'chat_finalized_locked_bar' : 'chat_cancelled_locked_bar',
        ),
        decoration: BoxDecoration(
          color: AppTheme.getCardColor(context),
          border: Border(top: BorderSide(color: borderColor)),
        ),
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 12,
          bottom: MediaQuery.of(context).padding.bottom > 0
              ? MediaQuery.of(context).padding.bottom + 12
              : 14,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: isFinalized ? 48 : 40,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: isFinalized
                    ? (isDark
                        ? const Color(0xFF10B981).withValues(alpha: 0.14)
                        : const Color(0xFFE5F0EB))
                    : (isDark
                        ? const Color(0xFF1f2937)
                        : const Color(0xFFebefea)),
                borderRadius: BorderRadius.circular(24),
                border: isFinalized
                    ? Border.all(color: primaryColor.withValues(alpha: 0.35))
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    isFinalized ? Icons.verified_rounded : Icons.lock,
                    color: isFinalized
                        ? primaryColor
                        : (isDark
                            ? Colors.grey[400]
                            : const Color(0xFF6f7a73)),
                    size: 17,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      isFinalized
                          ? 'NEGOCIACIÓN CERRADA • ${_finalizedRecord?.negotiationNumber ?? ''}'
                          : (_cancellationReason != null
                              ? 'ESTE CHAT ESTÁ CERRADO ($_cancellationReason)'
                              : 'ESTE CHAT ESTÁ CERRADO'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w900,
                        fontSize: 11.5,
                        letterSpacing: 0.6,
                        color: isFinalized
                            ? primaryColor
                            : (isDark
                                ? Colors.grey[400]
                                : const Color(0xFF6f7a73)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!isFinalized && _isNegotiationCancelled) ...[
              const SizedBox(height: 8),
              Text(
                isProviderView
                    ? 'Puedes abrir este chat nuevamente enviando un producto para negociar.'
                    : 'Este chat volverá a estar disponible si inicias una nueva negociación con $providerName o si te envía un producto.',
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: secondaryTextColor,
                ),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                key: ValueKey(
                  isProviderView
                      ? 'chat_provider_reopen_with_product_button'
                      : 'chat_buyer_new_negotiation_button',
                ),
                onPressed: () => _showReopenChatWithProductSheet(
                  context,
                  isProviderMode: isProviderView,
                ),
                icon: Icon(
                  isProviderView
                      ? Icons.add_business_outlined
                      : Icons.handshake_outlined,
                  size: 18,
                ),
                label: Text(
                  isProviderView
                      ? 'Enviar producto para negociar'
                      : 'Iniciar nueva negociación',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                  backgroundColor: primaryColor,
                  foregroundColor:
                      isDark ? const Color(0xFF06281E) : Colors.white,
                  elevation: isDark ? 0 : 1,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1C19) : Colors.white,
        border: Border(top: BorderSide(color: borderColor)),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_replyingMessage != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFE6E9E4),
                borderRadius: BorderRadius.circular(12),
                border: Border(
                  left: BorderSide(
                    color: theme.colorScheme.primary,
                    width: 4,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _replyingMessage!['isMe'] == true ? 'Respondiendo a ti' : 'Respondiendo a Finca La Esperanza',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (_replyingMessage!['imagePath'] != null)
                          _buildRepliedPhotoLabel(
                            _replyingMessage!['isLive'] as bool?,
                            fontSize: 13,
                          )
                        else
                          Text(
                            _replyingMessage!['message'] ?? '',
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black87,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20, color: Colors.black87),
                    onPressed: _cancelReply,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              Container(
                decoration: BoxDecoration(color: theme.colorScheme.primary.withValues(alpha: 0.1), shape: BoxShape.circle),
                child: IconButton(
                  icon: Icon(Icons.photo_camera, color: theme.colorScheme.primary),
                  onPressed: () => _pickImage(ImageSource.camera),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                decoration: BoxDecoration(color: theme.colorScheme.primary.withValues(alpha: 0.1), shape: BoxShape.circle),
                child: IconButton(
                  icon: Icon(Icons.attach_file, color: theme.colorScheme.primary),
                  onPressed: () => _pickImage(ImageSource.gallery),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1f2937) : const Color(0xFFf1f5f9),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: TextField(
                    controller: _msgController,
                    focusNode: _msgFocusNode,
                    autofocus: true,
                    style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                    onSubmitted: (_) => _sendMessage(),
                    decoration: InputDecoration(
                      hintText: 'Escribe un mensaje...',
                      hintStyle: TextStyle(fontSize: 14, color: isDark ? Colors.grey[500] : Colors.grey[400]),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: theme.colorScheme.primary.withValues(alpha: 0.4), blurRadius: 8, offset: const Offset(0, 4)),
                  ],
                ),
                child: IconButton(
                  key: const ValueKey('chat_send_message_button'),
                  icon: const Icon(Icons.send, color: Colors.white, size: 20),
                  onPressed: _sendMessage,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Quick Options
          SizedBox(
            height: 32,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _buildQuickOption('Aceptar oferta', theme, isDark),
                const SizedBox(width: 8),
                _buildQuickOption('Contraoferta', theme, isDark),
                const SizedBox(width: 8),
                _buildQuickOption('Solicitar Producto EnVivo', theme, isDark),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickOption(String text, ThemeData theme, bool isDark) {
    return InkWell(
      onTap: () {
        if (text == 'Contraoferta') {
          _showCounterOfferModal();
        } else if (text == 'Solicitar Producto EnVivo') {
          _sendLiveRequest();
        } else {
          _msgController.text = text;
          _sendMessage();
        }
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.2)),
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.center,
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot();

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween(begin: 0.8, end: 1.2).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

class _ApplicableCouponsSheet extends StatefulWidget {
  final double subtotal;
  final String productName;
  final String productCategory;
  final String productSku;
  final String productId;
  final List<String> productTags;
  final Coupon? appliedCoupon;
  final IconData Function(String category) getCategoryIcon;
  final String Function(DateTime dt) formatExpiry;
  final ValueChanged<Coupon> onSelectCoupon;

  const _ApplicableCouponsSheet({
    required this.subtotal,
    required this.productName,
    required this.productCategory,
    required this.productSku,
    required this.productId,
    required this.productTags,
    required this.appliedCoupon,
    required this.getCategoryIcon,
    required this.formatExpiry,
    required this.onSelectCoupon,
  });

  @override
  State<_ApplicableCouponsSheet> createState() =>
      _ApplicableCouponsSheetState();
}

class _ApplicableCouponsSheetState extends State<_ApplicableCouponsSheet> {
  final TextEditingController _manualCodeController = TextEditingController();
  String? _inlineFeedback;
  bool _inlineFeedbackSuccess = false;

  @override
  void dispose() {
    _manualCodeController.dispose();
    super.dispose();
  }

  void _applyManualCode() {
    final code = _manualCodeController.text.trim().toUpperCase();
    if (code.isEmpty) {
      setState(() {
        _inlineFeedback = 'Ingresa un código de cupón.';
        _inlineFeedbackSuccess = false;
      });
      return;
    }

    Coupon? targetCoupon;
    for (final c in CouponsService.instance.activeBuyerCouponsNotifier.value) {
      if (c.code.toUpperCase() == code) {
        targetCoupon = c;
        break;
      }
    }

    if (targetCoupon == null) {
      final claimResult = CouponsService.instance.claimCouponCode(code);
      if (!claimResult.success || claimResult.coupon == null) {
        setState(() {
          _inlineFeedback = claimResult.message;
          _inlineFeedbackSuccess = false;
        });
        return;
      }
      targetCoupon = claimResult.coupon;
    }

    final resolvedCoupon = targetCoupon!;
    final check = CouponsService.instance.evaluateCouponForNegotiation(
      coupon: resolvedCoupon,
      subtotal: widget.subtotal,
      productName: widget.productName,
      category: widget.productCategory,
      tags: widget.productTags,
      sku: widget.productSku,
      productId: widget.productId,
    );

    if (!check.isApplicable) {
      setState(() {
        _inlineFeedback =
            check.reason ?? 'El cupón no aplica a esta negociación.';
        _inlineFeedbackSuccess = false;
      });
      return;
    }

    SoundService.playNegotiation();
    widget.onSelectCoupon(resolvedCoupon);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = AppTheme.getBackgroundColor(context);
    final surfaceColor = AppTheme.getElevatedCardColor(context);
    final primaryColor = AppTheme.getPrimaryColor(context);
    final textColor = AppTheme.getTextColor(context);
    final subtextColor = AppTheme.getSecondaryTextColor(context);
    final borderColor = AppTheme.getBorderColor(context);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.82,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: borderColor)),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: borderColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Cupones Aplicables',
                            style: GoogleFonts.plusJakartaSans(
                              color: primaryColor,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${widget.productName} • Subtotal \$${widget.subtotal.toStringAsFixed(2)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              color: subtextColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.close_rounded, color: subtextColor),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _manualCodeController,
                        textCapitalization: TextCapitalization.characters,
                        style: GoogleFonts.plusJakartaSans(
                          color: textColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Ingresar código de cupón...',
                          hintStyle: GoogleFonts.plusJakartaSans(
                            color: AppTheme.getTertiaryTextColor(context),
                            fontSize: 13,
                          ),
                          prefixIcon: Icon(
                            Icons.confirmation_number_outlined,
                            size: 18,
                            color: subtextColor,
                          ),
                          filled: true,
                          fillColor: AppTheme.getInputColor(context),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderColor),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderColor),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(
                              color: primaryColor,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 46,
                      child: ElevatedButton(
                        onPressed: _applyManualCode,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: isDark
                              ? const Color(0xFF06281E)
                              : Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(
                          'Aplicar',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_inlineFeedback != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Row(
                    children: [
                      Icon(
                        _inlineFeedbackSuccess
                            ? Icons.check_circle_outline
                            : Icons.error_outline_rounded,
                        size: 15,
                        color: _inlineFeedbackSuccess
                            ? primaryColor
                            : AppTheme.functionalError,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _inlineFeedback!,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _inlineFeedbackSuccess
                                ? primaryColor
                                : AppTheme.functionalError,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              Expanded(
                child: ValueListenableBuilder<List<Coupon>>(
                  valueListenable:
                      CouponsService.instance.activeBuyerCouponsNotifier,
                  builder: (context, activeCoupons, _) {
                    final evaluated = CouponsService.instance
                        .evaluateCouponsForNegotiation(
                      subtotal: widget.subtotal,
                      productName: widget.productName,
                      category: widget.productCategory,
                      tags: widget.productTags,
                      sku: widget.productSku,
                      productId: widget.productId,
                    );

                    final applicable = evaluated
                        .where((r) => r.isApplicable)
                        .toList();
                    final nonApplicable = evaluated
                        .where((r) => !r.isApplicable)
                        .toList();

                    if (evaluated.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.confirmation_number_outlined,
                                size: 46,
                                color: subtextColor,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No tienes cupones disponibles actualmente.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.plusJakartaSans(
                                  color: textColor,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return ListView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      children: [
                        if (applicable.isEmpty)
                          Container(
                            margin: const EdgeInsets.only(bottom: 16),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: surfaceColor,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: borderColor),
                            ),
                            child: Text(
                              'Ninguno de tus cupones activos aplica actualmente para este producto o monto.',
                              style: GoogleFonts.plusJakartaSans(
                                color: subtextColor,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          )
                        else ...[
                          Text(
                            'DISPONIBLES PARA ESTA NEGOCIACIÓN',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: subtextColor,
                            ),
                          ),
                          const SizedBox(height: 10),
                          for (final item in applicable)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: CouponCard(
                                icon: widget.getCategoryIcon(
                                  item.coupon.category,
                                ),
                                category: item.coupon.category.toUpperCase(),
                                discount: item.coupon.benefit.displayTitle,
                                badge: item.estimatedDiscount > 0
                                    ? 'AHORRAS \$${item.estimatedDiscount.toStringAsFixed(2)}'
                                    : 'APLICABLE',
                                condition: item.coupon.rule.conditionSummary,
                                code: item.coupon.code,
                                expiry: widget.formatExpiry(
                                  item.coupon.rule.endDate,
                                ),
                                buttonLabel:
                                    (widget.appliedCoupon?.id ==
                                                item.coupon.id ||
                                            widget.appliedCoupon?.code ==
                                                item.coupon.code)
                                        ? 'Aplicado'
                                        : 'Aplicar',
                                buttonIcon:
                                    (widget.appliedCoupon?.id ==
                                                item.coupon.id ||
                                            widget.appliedCoupon?.code ==
                                                item.coupon.code)
                                        ? Icons.check_circle
                                        : Icons.check_circle_outline,
                                bgColor: bgColor,
                                surfaceColor: surfaceColor,
                                primaryColor: primaryColor,
                                textColor: textColor,
                                subtextColor: subtextColor,
                                borderColor:
                                    (widget.appliedCoupon?.id ==
                                                item.coupon.id ||
                                            widget.appliedCoupon?.code ==
                                                item.coupon.code)
                                        ? primaryColor
                                        : borderColor,
                                onButtonTap: () {
                                  HapticFeedback.selectionClick();
                                  SoundService.playNegotiation();
                                  widget.onSelectCoupon(item.coupon);
                                  Navigator.pop(context);
                                },
                              ),
                            ),
                        ],
                        if (nonApplicable.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'NO APLICAN A ESTA NEGOCIACIÓN',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: subtextColor,
                            ),
                          ),
                          const SizedBox(height: 10),
                          for (final item in nonApplicable)
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: surfaceColor,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: borderColor),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.local_offer_outlined,
                                    size: 18,
                                    color: subtextColor,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${item.coupon.code} • ${item.coupon.benefit.displayTitle}',
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: textColor,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          item.reason ?? 'No cumple requisitos',
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 11.5,
                                            color: subtextColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReopenChatProductSheet extends StatefulWidget {
  final bool isProviderMode;
  final String counterpartName;
  final List<Map<String, dynamic>> products;
  final VoidCallback? onBrowseProviderCatalog;
  final void Function({
    required Map<String, dynamic> product,
    required double unitPrice,
    required int quantity,
    required String unit,
    required bool isWholesale,
    required String note,
  }) onConfirm;

  const _ReopenChatProductSheet({
    required this.isProviderMode,
    required this.counterpartName,
    required this.products,
    this.onBrowseProviderCatalog,
    required this.onConfirm,
  });

  @override
  State<_ReopenChatProductSheet> createState() =>
      _ReopenChatProductSheetState();
}

class _ReopenChatProductSheetState extends State<_ReopenChatProductSheet> {
  late int _selectedIndex;
  late TextEditingController _priceController;
  late TextEditingController _noteController;
  String _searchQuery = '';
  bool _isWholesale = false;
  late String _selectedUnit;
  int _quantity = 5;

  Map<String, dynamic> get _selectedProduct =>
      widget.products.isNotEmpty
          ? widget.products[_selectedIndex]
          : const {
              'id': 'cat_tomate_saladette',
              'name': 'Tomate Saladette',
              'category': 'Hortalizas',
              'quality': 'Primera Calidad',
              'price': 28.50,
              'wholesalePrice': 22.00,
              'unit': 'LB',
              'availableUnits': ['LB', 'KG', 'Caja'],
              'image': '',
            };

  @override
  void initState() {
    super.initState();
    _selectedIndex = 0;
    _priceController = TextEditingController();
    _noteController = TextEditingController();
    _syncFromSelectedProduct();
  }

  @override
  void dispose() {
    _priceController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _syncFromSelectedProduct() {
    final prod = _selectedProduct;
    _selectedUnit = (prod['unit'] ?? 'KG').toString();
    final retail = parseProductPrice(prod['price'], fallback: 20.0);
    final wholesale = parseProductPrice(prod['wholesalePrice'], fallback: retail);
    final activePrice = _isWholesale ? wholesale : retail;
    _priceController.text = activePrice.toStringAsFixed(2);
    _quantity = _isWholesale ? 10 : 5;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = AppTheme.getBackgroundColor(context);
    final cardColor = AppTheme.getCardColor(context);
    final surfaceColor = AppTheme.getElevatedCardColor(context);
    final primaryColor = AppTheme.getPrimaryColor(context);
    final textColor = AppTheme.getTextColor(context);
    final secondaryColor = AppTheme.getSecondaryTextColor(context);
    final borderColor = AppTheme.getBorderColor(context);

    final filtered = <int>[];
    final q = _searchQuery.trim().toLowerCase();
    for (int i = 0; i < widget.products.length; i++) {
      final p = widget.products[i];
      final name = (p['name'] ?? '').toString().toLowerCase();
      final cat = (p['category'] ?? '').toString().toLowerCase();
      if (q.isEmpty || name.contains(q) || cat.contains(q)) {
        filtered.add(i);
      }
    }

    final parsedPrice = parseProductPrice(_priceController.text, fallback: 0.0);
    final total = parsedPrice * _quantity;
    final availUnits = (_selectedProduct['availableUnits'] is List)
        ? (_selectedProduct['availableUnits'] as List)
            .map((e) => e.toString())
            .toList()
        : <String>[_selectedUnit];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: borderColor)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: borderColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  widget.isProviderMode
                      ? 'Abrir chat enviando producto'
                      : 'Iniciar nueva negociación',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.isProviderMode
                      ? 'Selecciona un producto y envía tu propuesta para reabrir el chat con ${widget.counterpartName}.'
                      : 'Elige un producto de ${widget.counterpartName} para habilitar nuevamente el chat y negociar.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: secondaryColor,
                  ),
                ),
                if (widget.onBrowseProviderCatalog != null) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    key: const ValueKey('chat_buyer_browse_provider_products_btn'),
                    onPressed: widget.onBrowseProviderCatalog,
                    icon: const Icon(Icons.storefront_outlined, size: 17),
                    label: Text(
                      'Ver catálogo de ${widget.counterpartName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 44),
                      foregroundColor: primaryColor,
                      side: BorderSide(color: primaryColor.withValues(alpha: 0.4)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  onChanged: (val) => setState(() => _searchQuery = val),
                  style: GoogleFonts.plusJakartaSans(fontSize: 13.5, color: textColor),
                  decoration: InputDecoration(
                    hintText: 'Buscar producto disponible...',
                    prefixIcon: const Icon(Icons.search, size: 19),
                    isDense: true,
                    filled: true,
                    fillColor: AppTheme.getInputColor(context),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: borderColor),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: borderColor),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 112,
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            'Sin productos coincidentes',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12.5,
                              color: secondaryColor,
                            ),
                          ),
                        )
                      : ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (_, listIdx) {
                            final idx = filtered[listIdx];
                            final prod = widget.products[idx];
                            final isSelected = idx == _selectedIndex;
                            final imgSrc =
                                (prod['image'] ?? prod['img'] ?? '').toString();
                            final retailP = parseProductPrice(
                              prod['price'],
                              fallback: 20.0,
                            );

                            return GestureDetector(
                              key: ValueKey('reopen_product_option_$idx'),
                              onTap: () {
                                setState(() {
                                  _selectedIndex = idx;
                                  _syncFromSelectedProduct();
                                });
                              },
                              child: Container(
                                width: 175,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? primaryColor.withValues(
                                          alpha: isDark ? 0.16 : 0.08,
                                        )
                                      : cardColor,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isSelected
                                        ? primaryColor
                                        : borderColor,
                                    width: isSelected ? 1.6 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: _buildSheetThumb(imgSrc),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            (prod['name'] ?? 'Producto')
                                                .toString(),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: textColor,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '\$${retailP.toStringAsFixed(2)} / ${(prod['unit'] ?? 'KG').toString().toLowerCase()}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: primaryColor,
                                            ),
                                          ),
                                          Text(
                                            (prod['category'] ?? '').toString(),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 10,
                                              color: secondaryColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _buildStyledChoiceChip(
                      label: 'Al Detalle',
                      selected: !_isWholesale,
                      isDark: isDark,
                      onSelected: () {
                        setState(() {
                          _isWholesale = false;
                          _syncFromSelectedProduct();
                        });
                      },
                    ),
                    const SizedBox(width: 8),
                    _buildStyledChoiceChip(
                      label: 'Por Mayor',
                      selected: _isWholesale,
                      isDark: isDark,
                      onSelected: () {
                        setState(() {
                          _isWholesale = true;
                          _syncFromSelectedProduct();
                        });
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: availUnits.map((unit) {
                      final selected = _selectedUnit == unit;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _buildStyledChoiceChip(
                          label: unit,
                          selected: selected,
                          isDark: isDark,
                          onSelected: () => setState(() => _selectedUnit = unit),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Precio ($_selectedUnit)',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: secondaryColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _priceController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                            decoration: InputDecoration(
                              prefixText: '\$ ',
                              isDense: true,
                              filled: true,
                              fillColor: surfaceColor,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: borderColor),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Cantidad',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: secondaryColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 46,
                            decoration: BoxDecoration(
                              color: surfaceColor,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: borderColor),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.remove, size: 18),
                                  onPressed: () {
                                    if (_quantity > 1) {
                                      setState(() => _quantity -= 1);
                                    }
                                  },
                                ),
                                Text(
                                  '$_quantity',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: textColor,
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.add, size: 18),
                                  onPressed: () =>
                                      setState(() => _quantity += 1),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _noteController,
                  maxLines: 2,
                  style: GoogleFonts.plusJakartaSans(fontSize: 13, color: textColor),
                  decoration: InputDecoration(
                    hintText: widget.isProviderMode
                        ? 'Mensaje al comprador (ej. Tengo este producto fresco disponible)...'
                        : 'Mensaje inicial opcional para el proveedor...',
                    filled: true,
                    fillColor: surfaceColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: borderColor),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total estimado',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                      Text(
                        '\$${total.toStringAsFixed(2)}',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: primaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  key: ValueKey(
                    widget.isProviderMode
                        ? 'chat_provider_confirm_reopen_product_button'
                        : 'chat_buyer_confirm_new_negotiation_button',
                  ),
                  onPressed: parsedPrice > 0
                      ? () {
                          widget.onConfirm(
                            product: _selectedProduct,
                            unitPrice: parsedPrice,
                            quantity: _quantity,
                            unit: _selectedUnit,
                            isWholesale: _isWholesale,
                            note: _noteController.text.trim(),
                          );
                        }
                      : null,
                  icon: Icon(
                    widget.isProviderMode
                        ? Icons.send_rounded
                        : Icons.handshake_outlined,
                    size: 18,
                  ),
                  label: Text(
                    widget.isProviderMode
                        ? 'Abrir chat y enviar producto'
                        : 'Iniciar negociación',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                    backgroundColor: primaryColor,
                    foregroundColor:
                        isDark ? const Color(0xFF06281E) : Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStyledChoiceChip({
    required String label,
    required bool selected,
    required bool isDark,
    required VoidCallback onSelected,
  }) {
    final bgColor = selected
        ? (isDark
            ? const Color(0xFF10B981).withValues(alpha: 0.14)
            : const Color(0xFF016042))
        : (isDark ? const Color(0xFF1C222B) : const Color(0xFFF1F4F0));
    final borderColor = selected
        ? (isDark
            ? const Color(0xFF10B981).withValues(alpha: 0.30)
            : const Color(0xFF016042))
        : (isDark ? const Color(0xFF2E3744) : const Color(0xFFCCDFD9));
    final textColor = selected
        ? (isDark ? const Color(0xFF34D399) : Colors.white)
        : (isDark ? const Color(0xFFD1D5DB) : const Color(0xFF20262B));

    return ChoiceChip(
      label: Text(
        label,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          color: textColor,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      backgroundColor: bgColor,
      selectedColor: bgColor,
      side: BorderSide(color: borderColor),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      onSelected: (_) => onSelected(),
    );
  }

  Widget _buildSheetThumb(String src) {
    final clean = src.trim();
    if (clean.startsWith('assets/')) {
      return Image.asset(
        clean,
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          width: 52,
          height: 52,
          color: Colors.grey.shade300,
          child: const Icon(Icons.inventory_2_outlined, size: 22),
        ),
      );
    }
    if (clean.isNotEmpty) {
      return Image.network(
        clean,
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          width: 52,
          height: 52,
          color: Colors.grey.shade300,
          child: const Icon(Icons.inventory_2_outlined, size: 22),
        ),
      );
    }
    return Container(
      width: 52,
      height: 52,
      color: Colors.grey.shade300,
      child: const Icon(Icons.inventory_2_outlined, size: 22),
    );
  }
}
