import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../main.dart';
import '../models/coupon_model.dart';
import '../services/coupons_service.dart';
import '../widgets/coupon_card.dart';
import '../widgets/skeleton_loading.dart';
import '../data/global_state.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  // Data grouped by Vendor
  List<Map<String, dynamic>> get vendors => globalCart.value;

  final Map<String, TextEditingController> _qtyControllers = {};

  // Coupon input controllers per vendor
  final Map<int, TextEditingController> _couponControllers = {};

  final Map<String, GlobalKey<ShakeWidgetState>> _shakeKeys = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _isLoading = false);
    });
    for (int v = 0; v < vendors.length; v++) {
      _couponControllers[v] = TextEditingController();
      for (int i = 0; i < (vendors[v]['items'] as List).length; i++) {
        vendors[v]['items'][i]['selected'] = true;
        _qtyControllers["${v}_$i"] = TextEditingController(
          text: vendors[v]['items'][i]['quantity'].toString(),
        );
      }
    }
  }

  void _removeItem(int vIndex, int iIndex) {
    setState(() {
      vendors[vIndex]['items'].removeAt(iIndex);
      if ((vendors[vIndex]['items'] as List).isEmpty) {
        vendors.removeAt(vIndex);
      }
    });
  }

  void _showPaymentOptions(BuildContext parentContext, int vIndex) {
    showModalBottomSheet(
      context: parentContext,
      backgroundColor: Colors.transparent,
      builder: (BuildContext ctx) {
        return ValueListenableBuilder<ThemeMode>(
          valueListenable: appThemeMode,
          builder: (context, currentMode, _) {
            final platformBrightness = MediaQuery.platformBrightnessOf(context);
            final isDark =
                currentMode == ThemeMode.dark ||
                (currentMode == ThemeMode.system &&
                    platformBrightness == Brightness.dark);
            final surfaceColor = isDark
                ? const Color(0xFF1C2924)
                : const Color(0xFFffffff);
            final onSurface = isDark
                ? const Color(0xFFF1F5F3)
                : const Color(0xFF20262B);
            final primaryColor = isDark
                ? const Color(0xFF67C83B)
                : const Color(0xFF016042);
            final outline = isDark
                ? const Color(0xFF2B3A34)
                : const Color(0xFFE2E7E4);
            final outlineVariant = isDark
                ? const Color(0xFF2B3A34)
                : const Color(0xFFCCDFD9);

            final options = [
              'Efectivo contra entrega',
              'Tarjeta contra entrega',
              'Transferencia Bancaria',
            ];

            final currentSelection = vendors[vIndex]['payment_method'];

            return Container(
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                ),
              ),
              child: SafeArea(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 12),
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Método de Pago',
                        style: TextStyle(
                          color: onSurface,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Plus Jakarta Sans',
                        ),
                      ),
                      const SizedBox(height: 16),
                      ...options.map((option) {
                        bool isSelected = option == currentSelection;
                        return ListTile(
                          leading: Icon(
                            option.contains('Efectivo')
                                ? Icons.payments_outlined
                                : option.contains('Tarjeta')
                                ? Icons.credit_card_outlined
                                : Icons.account_balance_outlined,
                            color: isSelected ? primaryColor : outline,
                          ),
                          title: Text(
                            option,
                            style: TextStyle(
                              color: onSurface,
                              fontWeight: isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                          trailing: isSelected
                              ? Icon(Icons.check_circle, color: primaryColor)
                              : null,
                          onTap: () {
                            setState(() {
                              vendors[vIndex]['payment_method'] = option;
                            });
                            Navigator.pop(ctx);
                          },
                        );
                      }),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  IconData _getCouponCategoryIcon(String category) {
    final cat = category.toUpperCase();
    if (cat.contains('FRUTA') || cat.contains('VERDURA') || cat.contains('VEGETAL')) {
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
      'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
      'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'
    ];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  void _showCouponOptions(BuildContext parentContext, int vIndex) {
    showModalBottomSheet(
      context: parentContext,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext ctx) {
        return ValueListenableBuilder<ThemeMode>(
          valueListenable: appThemeMode,
          builder: (context, currentMode, _) {
            final platformBrightness = MediaQuery.platformBrightnessOf(context);
            final isDark =
                currentMode == ThemeMode.dark ||
                (currentMode == ThemeMode.system &&
                    platformBrightness == Brightness.dark);

            final bgColor = isDark
                ? const Color(0xFF101815)
                : const Color(0xFFF7F9F8);
            final primaryColor = isDark
                ? const Color(0xFF67C83B)
                : const Color(0xFF016042);
            final surfaceColor = isDark
                ? const Color(0xFF1C2924)
                : Colors.white;
            final textColor = isDark
                ? const Color(0xFFF1F5F3)
                : const Color(0xFF20262B);
            final subtextColor = isDark
                ? const Color(0xFFAAB8B1)
                : const Color(0xFF697177);
            final borderColor = isDark
                ? const Color(0xFF2B3A34)
                : const Color(0xFFE2E7E4);

            final outlineVariant = isDark
                ? const Color(0xFF2B3A34)
                : const Color(0xFFCCDFD9);

            return Container(
              height: MediaQuery.of(context).size.height * 0.85,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(32),
                  topRight: Radius.circular(32),
                ),
              ),
              child: SafeArea(
                child: Column(
                  children: [
                    // Handle
                    const SizedBox(height: 12),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: outlineVariant.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    // Header
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 16,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Cupones Disponibles',
                            style: TextStyle(
                              color: primaryColor,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5,
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.pop(ctx),
                            child: CircleAvatar(
                              radius: 20,
                              backgroundColor: surfaceColor,
                              child: Icon(
                                Icons.close,
                                color: subtextColor,
                                size: 20,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // List
                    Expanded(
                      child: ValueListenableBuilder<List<Coupon>>(
                        valueListenable:
                            CouponsService.instance.activeBuyerCouponsNotifier,
                        builder: (context, activeCoupons, _) {
                          if (activeCoupons.isEmpty) {
                            return Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 40,
                                  horizontal: 24,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.confirmation_number_outlined,
                                      size: 48,
                                      color: subtextColor,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'No tienes cupones disponibles actualmente',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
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

                          return ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            itemCount: activeCoupons.length + 1,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 16),
                            itemBuilder: (context, index) {
                              if (index == activeCoupons.length) {
                                // Bento Style Promo
                                return Column(
                                  children: [
                                    const SizedBox(height: 8),
                                    GestureDetector(
                                      onTap: () => Navigator.pop(ctx),
                                      child: Container(
                                        padding: const EdgeInsets.all(16),
                                        decoration: BoxDecoration(
                                          color: primaryColor.withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '¿Tienes un código?',
                                                  style: TextStyle(
                                                    color: primaryColor,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w900,
                                                    letterSpacing: 1.5,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  'Ingresa tu cupón',
                                                  style: TextStyle(
                                                    color: primaryColor,
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            Icon(
                                              Icons.chevron_right,
                                              color: primaryColor,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                  ],
                                );
                              }

                              final coupon = activeCoupons[index];
                              final isSelected =
                                  vendors[vIndex]['coupon'] == coupon.code;

                              return CouponCard(
                                icon: _getCouponCategoryIcon(coupon.category),
                                category: coupon.category.toUpperCase(),
                                discount: coupon.benefit.displayTitle,
                                badge: 'NUEVO',
                                condition: coupon.rule.conditionSummary,
                                code: coupon.code,
                                expiry: _formatCouponExpiry(coupon.rule.endDate),
                                buttonLabel:
                                    isSelected ? 'Aplicado' : 'Seleccionar',
                                buttonIcon: isSelected
                                    ? Icons.check_circle
                                    : Icons.check_circle_outline,
                                bgColor: bgColor,
                                surfaceColor: surfaceColor,
                                primaryColor: primaryColor,
                                textColor: textColor,
                                subtextColor: subtextColor,
                                borderColor:
                                    isSelected ? primaryColor : borderColor,
                                onButtonTap: () {
                                  setState(() {
                                    vendors[vIndex]['coupon'] = coupon.code;
                                    _couponControllers[vIndex]?.text = '';
                                  });
                                  Navigator.pop(ctx);
                                },
                              );
                            },
                          );
                        },
                      ),
                    ),
                    // (Bottom action area removed)
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    for (var controller in _qtyControllers.values) {
      controller.dispose();
    }
    for (var controller in _couponControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _updateQuantity(
    int vIndex,
    int iIndex,
    int newQty, [
    GlobalKey<ShakeWidgetState>? shakeKey,
  ]) {
    String currentUnit = vendors[vIndex]['items'][iIndex]['selected_unit'];
    var limits = _getUnitLimits(currentUnit);
    int min = limits['min']!;
    int max = limits['max']!;

    if (newQty < min || newQty == 0) {
      // Rule: 0 is not allowed, nor is anything below min
      newQty = min;
      shakeKey?.currentState?.shake();
    } else if (newQty > max) {
      newQty = max;
      shakeKey?.currentState?.shake();
    }

    setState(() {
      vendors[vIndex]['items'][iIndex]['quantity'] = newQty;
      _qtyControllers["${vIndex}_$iIndex"]?.text = newQty.toString();
      _qtyControllers["${vIndex}_$iIndex"]
          ?.selection = TextSelection.fromPosition(
        TextPosition(offset: _qtyControllers["${vIndex}_$iIndex"]!.text.length),
      );
    });
  }

  Color _getQualityColor(String quality) {
    if (quality.toLowerCase().contains('primera')) {
      return const Color(0xFF10B981);
    }
    if (quality.toLowerCase().contains('segunda')) {
      return const Color(0xFFF59E0B);
    }
    if (quality.toLowerCase().contains('tercera')) {
      return const Color(0xFFEF4444);
    }
    return Colors.grey;
  }

  Map<String, int> _getUnitLimits(String unit) {
    if (unit == 'UNIDAD') return {'min': 5, 'max': 20};
    if (unit == 'LIBRA') return {'min': 2, 'max': 50};
    if (unit == 'SACO') return {'min': 1, 'max': 10};
    if (unit == 'CAJA') return {'min': 1, 'max': 15};
    return {'min': 1, 'max': 99};
  }

  String _getLegend(String unit) {
    var limits = _getUnitLimits(unit);
    return 'Mín. ${limits['min']} | Máx. ${limits['max']}';
  }

  String _getPriceSuffix(String unit) {
    if (unit == 'UNIDAD') return 'c/u';
    if (unit == 'LIBRA') return '/ lb';
    if (unit == 'SACO') return '/ saco';
    if (unit == 'CAJA') return '/ caja';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: appThemeMode,
      builder: (context, currentMode, _) {
        final platformBrightness = MediaQuery.platformBrightnessOf(context);
        final isDark =
            currentMode == ThemeMode.dark ||
            (currentMode == ThemeMode.system &&
                platformBrightness == Brightness.dark);

        final surfaceColor = isDark
            ? const Color(0xFF101815)
            : const Color(0xFFF7F9F8);
        final surfaceContainerLow = isDark
            ? const Color(0xFF17221E)
            : const Color(0xFFEEF5F1);
        final surfaceContainerLowest = isDark
            ? const Color(0xFF1C2924)
            : const Color(0xFFffffff);
        final surfaceContainer = isDark
            ? const Color(0xFF22332C)
            : const Color(0xFFE8F2ED);

        final primaryColor = const Color(0xFF016042);
        final primaryDark = const Color(0xFF67C83B);
        final activePrimary = isDark ? primaryDark : primaryColor;
        final onSurface = isDark
            ? const Color(0xFFF1F5F3)
            : const Color(0xFF20262B);
        final secondary = isDark
            ? const Color(0xFFAAB8B1)
            : const Color(0xFF697177);
        final outline = isDark
            ? const Color(0xFF2B3A34)
            : const Color(0xFFE2E7E4);
        final outlineVariant = isDark
            ? const Color(0xFF2B3A34)
            : const Color(0xFFCCDFD9);
        final secondaryContainer = isDark
            ? const Color(0xFF203D31)
            : const Color(0xFFE5F0EB);
        final onSecondaryContainer = isDark
            ? const Color(0xFF67C83B)
            : const Color(0xFF016042);
        final tertiary = isDark
            ? const Color(0xFFFF6B6B)
            : const Color(0xFF682826);

        final titleColor = isDark ? primaryDark : primaryColor;

        double subtotal = 0;
        double discountTotal = 0;
        int totalItemsCount = 0;

        for (var vendor in vendors) {
          double vendorSubtotal = 0;
          bool hasAnySelected = false;
          for (var item in vendor['items']) {
            if (item['selected'] == true) {
              double itemTotal = item['price_per_unit'] * item['quantity'];
              vendorSubtotal += itemTotal;
              subtotal += itemTotal;
              totalItemsCount++;
              hasAnySelected = true;
            }
          }
          if (hasAnySelected && vendor['coupon'] != null) {
            final couponCode =
                (vendor['coupon'] as String).trim().toUpperCase();
            Coupon? matchedCoupon;
            for (final c
                in CouponsService.instance.activeBuyerCouponsNotifier.value) {
              if (c.code.toUpperCase() == couponCode) {
                matchedCoupon = c;
                break;
              }
            }
            if (matchedCoupon == null) {
              for (final c in CouponsService.instance.couponsNotifier.value) {
                if (c.code.toUpperCase() == couponCode) {
                  matchedCoupon = c;
                  break;
                }
              }
            }

            if (matchedCoupon != null) {
              if (matchedCoupon.benefit.type == CouponBenefitType.percentage) {
                double discount = vendorSubtotal *
                    (matchedCoupon.benefit.value / 100.0);
                discountTotal += discount;
              } else if (matchedCoupon.benefit.type ==
                  CouponBenefitType.fixedAmount) {
                double discount =
                    matchedCoupon.benefit.value.clamp(0.0, vendorSubtotal);
                discountTotal += discount;
              } else {
                discountTotal += vendorSubtotal * 0.10;
              }
            } else {
              discountTotal += vendorSubtotal * 0.10; // Fallback
            }
          }
        }
        bool anySelected = totalItemsCount > 0;
        double deliveryFee = anySelected ? 2.50 : 0.0;
        double total = subtotal + deliveryFee - discountTotal;

        return Scaffold(
          backgroundColor: surfaceColor,
          appBar: AppBar(
            backgroundColor: surfaceColor,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: IconButton(
              icon: Icon(Icons.arrow_back, color: titleColor),
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/home');
                }
              },
            ),
            title: Text(
              'Confirma tu Negociación',
              style: TextStyle(
                color: titleColor,
                fontWeight: FontWeight.bold,
                fontSize: 18,
                fontFamily: 'Plus Jakarta Sans',
              ),
            ),
            centerTitle: false,
          ),
          body: SkeletonScreenLoader(
            isLoading: _isLoading,
            skeleton: const SkeletonCartView(),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Vendor Groups
                  ...vendors.asMap().entries.map((entry) {
                    int vIndex = entry.key;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 24.0),
                      child: _buildVendorGroup(
                        vIndex,
                        vendors[vIndex],
                        surfaceColor,
                        surfaceContainerLow,
                        surfaceContainerLowest,
                        surfaceContainer,
                        activePrimary,
                        onSurface,
                        secondary,
                        outline,
                        outlineVariant,
                        secondaryContainer,
                        onSecondaryContainer,
                        tertiary,
                        isDark,
                      ),
                    );
                  }),

                  // Order Summary
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: surfaceContainerLow,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'SUBTOTAL ($totalItemsCount items)',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isDark
                                      ? const Color(0xFFBDBDBD)
                                      : Colors.black,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '\$${subtotal.toStringAsFixed(2)}',
                              style: TextStyle(
                                color: isDark ? Colors.white : onSurface,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'TARIFA DE ENTREGA',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isDark
                                      ? const Color(0xFFBDBDBD)
                                      : Colors.black,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '\$${deliveryFee.toStringAsFixed(2)}',
                              style: TextStyle(
                                color: isDark ? Colors.white : onSurface,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        if (discountTotal > 0) ...[
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'DESCUENTOS',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: tertiary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '-\$${discountTotal.toStringAsFixed(2)}',
                                style: TextStyle(
                                  color: tertiary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 12),
                        Divider(color: outlineVariant.withValues(alpha: 0.3)),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'TOTAL ORDEN',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isDark ? Colors.white : Colors.black,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '\$${total.toStringAsFixed(2)}',
                              style: TextStyle(
                                color: isDark ? Colors.white : titleColor,
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(
                          height: 24,
                        ), // Dynamic spacing before button
                        // Moved Action Button
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              if (!anySelected) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: const Text(
                                      'Por favor, selecciona al menos un producto para negociar.',
                                    ),
                                    backgroundColor: Colors.red.shade700,
                                  ),
                                );
                                return;
                              }

                              showDialog(
                                context: context,
                                builder: (BuildContext dialogContext) {
                                  return Dialog(
                                    backgroundColor: Colors.transparent,
                                    elevation: 0,
                                    child: Container(
                                      padding: const EdgeInsets.all(24),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? const Color(0xFF1e1e1e)
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(28),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: 0.2,
                                            ),
                                            blurRadius: 20,
                                            offset: const Offset(0, 8),
                                          ),
                                        ],
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(16),
                                            decoration: const BoxDecoration(
                                              color: Color(0xFFcaead7),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.receipt_long,
                                              size: 40,
                                              color: Color(0xFF00462f),
                                            ),
                                          ),
                                          const SizedBox(height: 20),
                                          Text(
                                            '¿Confirmar Negociación?',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontFamily: 'Plus Jakarta Sans',
                                              fontSize: 20,
                                              fontWeight: FontWeight.bold,
                                              color: onSurface,
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          Text(
                                            'Se generará un comprobante de negociación formal para los artículos seleccionados por un total de \$${total.toStringAsFixed(2)}.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontFamily: 'Plus Jakarta Sans',
                                              fontSize: 14,
                                              color: secondary,
                                            ),
                                          ),
                                          const SizedBox(height: 24),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                        dialogContext,
                                                      ),
                                                  style: TextButton.styleFrom(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          vertical: 14,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    'CANCELAR',
                                                    style: TextStyle(
                                                      fontFamily:
                                                          'Plus Jakarta Sans',
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: outline,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: ElevatedButton(
                                                  onPressed: () {
                                                    Navigator.pop(
                                                      dialogContext,
                                                    );

                                                    // 1. Generate Invoice No
                                                    final nextId =
                                                        generateNextInvoiceId();

                                                    // 2. Gather selected items
                                                    final List<
                                                      Map<String, dynamic>
                                                    >
                                                    itemsList = [];
                                                    String firstItemTitle = '';
                                                    String firstItemImg = '';
                                                    String sellerName =
                                                        'Proveedor';

                                                    final List<
                                                      Map<String, dynamic>
                                                    >
                                                    remainingCart = [];

                                                    for (var vendor
                                                        in vendors) {
                                                      final List<
                                                        Map<String, dynamic>
                                                      >
                                                      remainingItems = [];
                                                      for (var item
                                                          in vendor['items']) {
                                                        if (item['selected'] ==
                                                            true) {
                                                          itemsList.add({
                                                            'name':
                                                                item['name'],
                                                            'quality':
                                                                item['quality'] ??
                                                                'Primera Calidad',
                                                            'price':
                                                                '\$${item['price_per_unit'].toStringAsFixed(2)}',
                                                            'quantity':
                                                                item['quantity'],
                                                            'unit':
                                                                item['selected_unit'] ??
                                                                'unidad',
                                                            'img':
                                                                item['img'] ??
                                                                '',
                                                          });
                                                          if (firstItemTitle
                                                              .isEmpty) {
                                                            firstItemTitle =
                                                                item['name'];
                                                            firstItemImg =
                                                                item['img'] ??
                                                                '';
                                                            sellerName =
                                                                vendor['name'] ??
                                                                'Proveedor Local';
                                                          }
                                                        } else {
                                                          remainingItems.add(
                                                            item,
                                                          );
                                                        }
                                                      }
                                                      if (remainingItems
                                                          .isNotEmpty) {
                                                        final newVendor =
                                                            Map<
                                                              String,
                                                              dynamic
                                                            >.from(vendor);
                                                        newVendor['items'] =
                                                            remainingItems;
                                                        remainingCart.add(
                                                          newVendor,
                                                        );
                                                      }
                                                    }

                                                    // 3. Insert into global orders
                                                    final currentOrders =
                                                        List<
                                                          Map<String, dynamic>
                                                        >.from(
                                                          globalOrders.value,
                                                        );
                                                    currentOrders.insert(0, {
                                                      'id': nextId,
                                                      'invoice_no': nextId,
                                                      'title': firstItemTitle,
                                                      'price':
                                                          '\$${subtotal.toStringAsFixed(2)}',
                                                      'seller': sellerName,
                                                      'date':
                                                          'Hoy, justo ahora',
                                                      'status': 'En camino',
                                                      'imageUrl': firstItemImg,
                                                      'payment_method':
                                                          'Efectivo contra entrega',
                                                      'shipping_address':
                                                          'Av. de la Reforma 222, Colonia Juárez, Ciudad de México',
                                                      'quantity_label':
                                                          '${itemsList.length} producto(s)',
                                                      'initial_price':
                                                          '\$${subtotal.toStringAsFixed(2)}',
                                                      'final_price':
                                                          '\$${subtotal.toStringAsFixed(2)}',
                                                      'items': itemsList,
                                                      'subtotal':
                                                          '\$${subtotal.toStringAsFixed(2)}',
                                                      'delivery_fee':
                                                          '\$${deliveryFee.toStringAsFixed(2)}',
                                                      'total':
                                                          '\$${total.toStringAsFixed(2)}',
                                                    });
                                                    globalOrders.value =
                                                        currentOrders;

                                                    // 4. Update cart
                                                    globalCart.value =
                                                        remainingCart;

                                                    // 5. Show SnackBar
                                                    ScaffoldMessenger.of(
                                                      context,
                                                    ).showSnackBar(
                                                      SnackBar(
                                                        content: Text(
                                                          'Orden $nextId creada con éxito.',
                                                        ),
                                                        backgroundColor:
                                                            const Color(
                                                              0xFF00462f,
                                                            ),
                                                      ),
                                                    );

                                                    // 6. Navigate to Order History
                                                    context.push(
                                                      '/order-history',
                                                    );
                                                  },
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        const Color(0xFF00462f),
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          vertical: 14,
                                                        ),
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            20,
                                                          ),
                                                    ),
                                                  ),
                                                  child: const Text(
                                                    'CONFIRMAR',
                                                    style: TextStyle(
                                                      fontFamily:
                                                          'Plus Jakarta Sans',
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: Colors.white,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                            icon: const Icon(
                              Icons.shopping_cart_checkout,
                              color: Colors.white,
                              size: 20,
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF00462f),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30),
                              ),
                              shadowColor: Colors.black45,
                              elevation: 4,
                            ),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'NEGOCIAR COMPRA',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2.0,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(
                    height: 110,
                  ), // Spacing below the summary card to clear bottom nav bar
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildVendorGroup(
    int vIndex,
    Map<String, dynamic> vendor,
    Color surfaceColor,
    Color surfaceLow,
    Color surfaceLowest,
    Color surfaceContainer,
    Color primaryColor,
    Color onSurface,
    Color secondary,
    Color outline,
    Color outlineVariant,
    Color secondaryContainer,
    Color onSecondaryContainer,
    Color tertiary,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Vendor Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  SizedBox(
                    height: 24,
                    width: 24,
                    child: Checkbox(
                      value:
                          (vendor['items'] as List).isNotEmpty &&
                          (vendor['items'] as List).every(
                            (i) => i['selected'] == true,
                          ),
                      activeColor: primaryColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                      side: BorderSide(color: outlineVariant, width: 1.5),
                      onChanged: (val) {
                        setState(() {
                          for (var item in vendor['items']) {
                            item['selected'] = val ?? false;
                          }
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: GestureDetector(
                      onTap: () => context.push('/provider', extra: vendor),
                      child: Text(
                        vendor['name'],
                        style: TextStyle(
                          color: isDark ? Colors.white : onSurface,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          letterSpacing: -0.5,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (vendor['isVerified']) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.verified, color: primaryColor, size: 18),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 0,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 190),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: secondaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.schedule, color: onSecondaryContainer, size: 14),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        vendor['delivery'],
                        style: TextStyle(
                          color: onSecondaryContainer,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Products List
        ...vendor['items'].asMap().entries.map((entry) {
          int iIndex = entry.key;
          final item = vendor['items'][iIndex];
          return Padding(
            padding: const EdgeInsets.only(bottom: 12.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  height: 24,
                  width: 24,
                  child: Checkbox(
                    value: item['selected'] == true,
                    activeColor: primaryColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                    side: BorderSide(color: outlineVariant, width: 1.5),
                    onChanged: (val) {
                      setState(() {
                        item['selected'] = val ?? false;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildProductCard(
                    vIndex,
                    iIndex,
                    vendor,
                    surfaceLowest,
                    surfaceLow,
                    surfaceContainer,
                    primaryColor,
                    onSurface,
                    secondary,
                    outline,
                    outlineVariant,
                    tertiary,
                    isDark,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ],
    );
  }

  Widget _buildProductCard(
    int vIndex,
    int iIndex,
    Map<String, dynamic> vendor,
    Color surfaceLowest,
    Color surfaceLow,
    Color surfaceContainer,
    Color primaryColor,
    Color onSurface,
    Color secondary,
    Color outline,
    Color outlineVariant,
    Color tertiary,
    bool isDark,
  ) {
    final item = vendor['items'][iIndex];
    bool showPaymentBlock = iIndex == (vendor['items'] as List).length - 1;
    String currentUnit = item['selected_unit'];

    final String itemKey = "${vIndex}_$iIndex";
    if (!_shakeKeys.containsKey(itemKey)) {
      _shakeKeys[itemKey] = GlobalKey<ShakeWidgetState>();
    }

    return Container(
      decoration: BoxDecoration(
        color: surfaceLowest,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip
          .antiAlias, // Critical so the bottom green container fits the rounded corners
      child: Column(
        children: [
          // TOP SECTION (Product details, White Background)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Sub-bloque 1: Product Info Row
                GestureDetector(
                  onTap: () {
                    final detailItem = Map<String, dynamic>.from(item);
                    detailItem['supplier'] = vendor['name'];
                    context.push('/product_detail', extra: detailItem);
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Image
                      Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          color: surfaceContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(
                            item['img'] as String,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) => Icon(
                              Icons.image_not_supported_outlined,
                              color: secondary,
                              size: 28,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Content
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    item['name'] as String,
                                    style: TextStyle(
                                      color: isDark ? Colors.white : onSurface,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                      height: 1.2,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 88,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '\$${(item['price_per_unit'] * item['quantity']).toStringAsFixed(2)}',
                                          style: TextStyle(
                                            color: isDark
                                                ? Colors.white
                                                : primaryColor,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 18,
                                            height: 1.1,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '\$${item['price_per_unit'].toStringAsFixed(2)} ${_getPriceSuffix(currentUnit)}',
                                          style: TextStyle(
                                            color: isDark
                                                ? const Color(0xFFBDBDBD)
                                                : secondary,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: () => _removeItem(vIndex, iIndex),
                                  behavior: HitTestBehavior.opaque,
                                  child: Icon(
                                    Icons.delete_outline,
                                    color: tertiary,
                                    size: 22,
                                  ),
                                ),
                              ],
                            ),
                            if (item['tags'] != null &&
                                (item['tags'] as List).isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 4,
                                runSpacing: 4,
                                children: (item['tags'] as List).map((tag) {
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.08)
                                          : primaryColor.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(4),
                                      border: isDark
                                          ? Border.all(
                                              color: Colors.white.withValues(
                                                alpha: 0.12,
                                              ),
                                              width: 0.5,
                                            )
                                          : null,
                                    ),
                                    child: Text(
                                      tag.toString(),
                                      style: TextStyle(
                                        color: isDark
                                            ? const Color(0xFFBDBDBD)
                                            : primaryColor,
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                            const SizedBox(height: 6),
                            // Quality tag under the tags
                            Text(
                              item['quality'].toUpperCase(),
                              style: TextStyle(
                                color: _getQualityColor(item['quality']),
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Sub-bloque 2: Full-width Unit Selector
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: surfaceContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: (item['available_units'] as List<String>).map((
                        unit,
                      ) {
                        bool isSelected = currentUnit == unit;
                        return GestureDetector(
                          onTap: () =>
                              setState(() => item['selected_unit'] = unit),
                          behavior: HitTestBehavior.opaque,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? primaryColor
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              unit,
                              style: TextStyle(
                                color: isSelected
                                    ? (isDark
                                          ? const Color(0xFF101815)
                                          : Colors.white)
                                    : (isDark
                                          ? const Color(0xFFBDBDBD)
                                          : secondary),
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Sub-bloque 3: Limits Legend & Quantity Selector Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Flexible(
                      child: ShakeWidget(
                        key: _shakeKeys[itemKey],
                        child: Text(
                          _getLegend(currentUnit),
                          style: TextStyle(
                            color: isDark ? const Color(0xFFBDBDBD) : secondary,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Quantity Selector
                    Container(
                      height: 32,
                      decoration: BoxDecoration(
                        color: surfaceContainer,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: outlineVariant.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            onTap: () => _updateQuantity(
                              vIndex,
                              iIndex,
                              item['quantity'] - 1,
                              _shakeKeys[itemKey],
                            ),
                            behavior: HitTestBehavior.opaque,
                            child: SizedBox(
                              width: 32,
                              child: Center(
                                child: Icon(
                                  Icons.remove,
                                  color: isDark ? Colors.white : onSurface,
                                  size: 16,
                                ),
                              ),
                            ),
                          ),
                          Container(
                            width: 36,
                            alignment: Alignment.center,
                            child: Focus(
                              onFocusChange: (hasFocus) {
                                if (!hasFocus) {
                                  int val =
                                      int.tryParse(
                                        _qtyControllers["${vIndex}_$iIndex"]!
                                            .text,
                                      ) ??
                                      1;
                                  _updateQuantity(
                                    vIndex,
                                    iIndex,
                                    val,
                                    _shakeKeys[itemKey],
                                  );
                                }
                              },
                              child: TextField(
                                controller:
                                    _qtyControllers["${vIndex}_$iIndex"],
                                keyboardType: TextInputType.number,
                                textAlign: TextAlign.center,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                style: TextStyle(
                                  color: isDark ? Colors.white : onSurface,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13,
                                ),
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                  isDense: true,
                                ),
                                onChanged: (val) {
                                  if (val.isEmpty) return;
                                  int newQty = int.tryParse(val) ?? 1;
                                  var limits = _getUnitLimits(currentUnit);

                                  // Immediately limit if user types 0 or goes over the maximum
                                  if (newQty > limits['max']! || newQty == 0) {
                                    _updateQuantity(
                                      vIndex,
                                      iIndex,
                                      newQty,
                                      _shakeKeys[itemKey],
                                    );
                                  } else {
                                    setState(() {
                                      item['quantity'] = newQty;
                                    });
                                  }
                                },
                                onSubmitted: (val) {
                                  int newQty = int.tryParse(val) ?? 1;
                                  _updateQuantity(
                                    vIndex,
                                    iIndex,
                                    newQty,
                                    _shakeKeys[itemKey],
                                  );
                                },
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => _updateQuantity(
                              vIndex,
                              iIndex,
                              item['quantity'] + 1,
                              _shakeKeys[itemKey],
                            ),
                            behavior: HitTestBehavior.opaque,
                            child: SizedBox(
                              width: 32,
                              child: Center(
                                child: Icon(
                                  Icons.add,
                                  color: isDark ? Colors.white : onSurface,
                                  size: 16,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // BOTTOM SECTION (Payment and Coupon, Light Green Background)
          if (showPaymentBlock)
            Container(
              color: isDark ? surfaceLow : const Color(0xFFE5F1E9),
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // Payment Method
                  GestureDetector(
                    onTap: () => _showPaymentOptions(context, vIndex),
                    behavior: HitTestBehavior.opaque,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Icon(
                                vendor['payment_method'].toString().contains(
                                      'Efectivo',
                                    )
                                    ? Icons.payments_outlined
                                    : vendor['payment_method']
                                          .toString()
                                          .contains('Tarjeta')
                                    ? Icons.credit_card_outlined
                                    : Icons.account_balance_outlined,
                                color: isDark
                                    ? const Color(0xFFBDBDBD)
                                    : secondary,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Pago: ${vendor['payment_method']}',
                                  style: TextStyle(
                                    color: isDark ? Colors.white : onSurface,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'CAMBIAR',
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFF67C83B)
                                : primaryColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Divider(
                    color: outlineVariant.withValues(alpha: 0.3),
                    height: 1,
                  ),
                  const SizedBox(height: 12),
                  // Coupon Code
                  Row(
                    children: [
                      Icon(
                        Icons.local_offer,
                        color: isDark
                            ? const Color(0xFF67C83B)
                            : const Color(0xFF33A15C),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _couponControllers[vIndex],
                          decoration: InputDecoration(
                            hintText: vendor['coupon'] != null
                                ? 'Cupón Activo: ${vendor['coupon']}'
                                : 'Cupón para ${vendor['name']}',
                            hintStyle: TextStyle(
                              color: vendor['coupon'] != null
                                  ? (isDark
                                        ? const Color(0xFF67C83B)
                                        : const Color(0xFF365D46))
                                  : (isDark
                                        ? const Color(0xFFBDBDBD)
                                        : Colors.black),
                              fontSize: 13,
                              fontWeight: vendor['coupon'] != null
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                            ),
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                            isDense: true,
                          ),
                          style: TextStyle(
                            color: isDark ? Colors.white : Colors.black,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (vendor['coupon'] != null) ...[
                        GestureDetector(
                          onTap: () =>
                              setState(() => vendors[vIndex]['coupon'] = null),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8.0,
                            ),
                            child: Icon(
                              Icons.close,
                              color: isDark
                                  ? const Color(0xFFBDBDBD)
                                  : outline.withValues(alpha: 0.7),
                              size: 16,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 8),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _couponControllers[vIndex]!,
                        builder: (context, value, child) {
                          final hasText = value.text.isNotEmpty;
                          return GestureDetector(
                            onTap: () {
                              if (hasText) {
                                final code = value.text.trim().toUpperCase();
                                final activeList = CouponsService
                                    .instance.activeBuyerCouponsNotifier.value;
                                final isAlreadyActive = activeList.any(
                                  (c) => c.code.toUpperCase() == code,
                                );

                                if (isAlreadyActive) {
                                  setState(() {
                                    vendors[vIndex]['coupon'] = code;
                                    _couponControllers[vIndex]!.clear();
                                  });
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Cupón aplicado con éxito',
                                        style: TextStyle(color: Colors.white),
                                      ),
                                      backgroundColor: Color(0xFF00462f),
                                      duration: Duration(seconds: 2),
                                    ),
                                  );
                                } else {
                                  final claimRes = CouponsService.instance
                                      .claimCouponCode(code);
                                  if (claimRes.success &&
                                      claimRes.coupon != null) {
                                    setState(() {
                                      vendors[vIndex]['coupon'] =
                                          claimRes.coupon!.code;
                                      _couponControllers[vIndex]!.clear();
                                    });
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '¡Cupón ${claimRes.coupon!.code} canjeado y aplicado con éxito!',
                                          style: const TextStyle(
                                            color: Colors.white,
                                          ),
                                        ),
                                        backgroundColor: const Color(0xFF00462f),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          claimRes.message.isNotEmpty
                                              ? claimRes.message
                                              : 'Cupón no encontrado',
                                          style: const TextStyle(
                                            color: Colors.white,
                                          ),
                                        ),
                                        backgroundColor: Colors.red,
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                }
                              } else {
                                _showCouponOptions(context, vIndex);
                              }
                            },
                            behavior: HitTestBehavior.opaque,
                            child: Text(
                              hasText ? 'VALIDAR' : 'ELEGIR',
                              style: TextStyle(
                                color: isDark
                                    ? const Color(0xFF67C83B)
                                    : primaryColor,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class ShakeWidget extends StatefulWidget {
  final Widget child;
  const ShakeWidget({super.key, required this.child});

  @override
  State<ShakeWidget> createState() => ShakeWidgetState();
}

class ShakeWidgetState extends State<ShakeWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  bool _isShaking = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _animation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 5.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 5.0, end: -5.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -5.0, end: 5.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 5.0, end: -5.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -5.0, end: 0.0), weight: 1),
    ]).animate(_controller);

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        if (mounted) setState(() => _isShaking = false);
        _controller.reset();
      }
    });
  }

  void shake() {
    if (!_isShaking && mounted) {
      setState(() => _isShaking = true);
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(_animation.value, 0),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: _isShaking ? Colors.red : null),
            child: widget.child,
          ),
        );
      },
    );
  }
}
