import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'my_reviews_screen.dart';
import '../widgets/location_selector_modal.dart';
import '../data/global_state.dart';
import '../widgets/animated_discount_badge.dart';
import '../widgets/animated_favorite_button.dart';
import '../widgets/product_reviews_modal.dart';
import '../widgets/quality_info_bottom_sheet.dart';
import '../widgets/supplier_quick_view_bottom_sheet.dart';
import '../widgets/skeleton_loading.dart';
import '../widgets/verified_badge.dart';
import '../services/auth_service.dart';
import '../services/user_session.dart';
import '../services/reports_service.dart';
import '../services/notification_service.dart';
import '../services/sound_service.dart';
import '../services/market_prices_service.dart';
import '../utils/negotiation_chat_helper.dart';

class HomeFeedScreen extends StatefulWidget {
  const HomeFeedScreen({super.key});

  @override
  State<HomeFeedScreen> createState() => _HomeFeedScreenState();
}

class _HomeFeedScreenState extends State<HomeFeedScreen> {
  String _currentLocation = 'Distrito Nacional, DO';
  bool _isLoading = true;
  final Map<String, String> _selectedProductModes = {};

  final List<Map<String, dynamic>> _groceryEssentials = [
    {
      'name': 'DOÑA GALLINA Caldo 6ud (131) (AP)',
      'price': '\$48.00',
      'rawPrice': 48.0,
      'wholesalePrice': '\$38.00',
      'wholesaleRawPrice': 38.0,
      'oldPrice': '\$56.00',
      'unit': '6ud',
      'unitText': 'POR CAJA',
      'wholesaleUnitText': 'POR BULTO (24)',
      'available_units': ['6ud', '12ud', 'Caja'],
      'quality': 'Primera Calidad',
      'badge': 'PRIMERA CALIDAD',
      'rating': '4.8',
      'supplier': 'Hipermercados Olé',
      'location': 'Villa Mella, Santo Domingo',
      'category': 'Abarrotes',
      'tags': ['Condimentos', 'Oferta'],
      'salesMode': 'both',
      'img':
          'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1549_Variedad%20de%20Aj%C3%ADes_simple_compose_01jwvncbmqfpvb7qv6rs3vh22x.png',
      'icon': Icons.soup_kitchen,
    },
    {
      'name': 'Chuleta Ahumada Especial Lb',
      'price': '\$124.00',
      'rawPrice': 124.0,
      'wholesalePrice': '\$105.00',
      'wholesaleRawPrice': 105.0,
      'oldPrice': '\$145.00',
      'unit': 'lb',
      'unitText': 'POR LIBRA',
      'wholesaleUnitText': 'POR CAJA 50LB',
      'available_units': ['lb', 'kg'],
      'quality': 'Primera Calidad',
      'badge': 'PRIMERA CALIDAD',
      'rating': '4.9',
      'supplier': 'Hipermercados Olé',
      'location': 'Villa Mella, Santo Domingo',
      'category': 'Carnes',
      'tags': ['Carnes', 'Fresco'],
      'salesMode': 'both',
      'img':
          'https://lh3.googleusercontent.com/aida-public/AB6AXuBXcsVfAn4SXFQcHddnB5qMtM4renFwAuqO-lGdtcJtIIEmGl9tMDsFQiPgu60XnCWVebJO7iP0Ibk5dtJIqrh9Aanp9rZWGv7faUFsthP816CnkwG06d3lv6JAtK1L0AlnAz_e_RO8MTnW4_KInOanUlNL5k2AshcmFlzprpJxW1x81-1wvtFdgqmQ27XRJXCS6DLiTryvA9pgF60utXXNGEKTfgzyHZfbGio0iMIq4G_RBnQepN2i0vJ1-mywwHJNnmaXt1UMSH8',
      'icon': Icons.kebab_dining,
    },
    {
      'name': 'Papa Blanca Alpha Premium',
      'price': '\$85.00',
      'rawPrice': 85.0,
      'wholesalePrice': '\$65.00',
      'wholesaleRawPrice': 65.0,
      'oldPrice': '\$95.00',
      'unit': 'kg',
      'unitText': 'POR KILO',
      'wholesaleUnitText': 'POR SACO 50KG',
      'available_units': ['kg', 'lb', 'saco'],
      'quality': 'Primera Calidad',
      'badge': 'PRIMERA CALIDAD',
      'rating': '4.8',
      'supplier': 'Hipermercados Olé',
      'location': 'Villa Mella, Santo Domingo',
      'category': 'Tubérculos',
      'tags': ['Tubérculos', 'Oferta'],
      'salesMode': 'both',
      'img':
          'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1556_Sacos%20de%20Papas_simple_compose_01jwvnskaee6evykbzreq6j8wm.png',
      'icon': Icons.grass,
    },
    {
      'name': 'MARIA Tortillas de Trigo 10ud 9oz',
      'price': '\$73.00',
      'rawPrice': 73.0,
      'wholesalePrice': '\$58.00',
      'wholesaleRawPrice': 58.0,
      'oldPrice': '\$88.00',
      'unit': '10ud',
      'unitText': 'POR PAQUETE',
      'wholesaleUnitText': 'POR CAJA (12)',
      'available_units': ['10ud', '20ud'],
      'quality': 'Primera Calidad',
      'badge': 'PRIMERA CALIDAD',
      'rating': '4.7',
      'supplier': 'Hipermercados Olé',
      'location': 'Villa Mella, Santo Domingo',
      'category': 'Panadería',
      'tags': ['Panadería', 'Oferta'],
      'salesMode': 'both',
      'img':
          'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1515_Pl%C3%A1tano%20sobre%20Fondo%20Verde_simple_compose_01jwvkfvz0etrr0gg640b8nxwd.png',
      'icon': Icons.breakfast_dining,
    },
    {
      'name': 'Arroz Premium La Garza 5 Lb',
      'price': '\$215.00',
      'rawPrice': 215.0,
      'wholesalePrice': '\$185.00',
      'wholesaleRawPrice': 185.0,
      'oldPrice': '\$240.00',
      'unit': '5 Lb',
      'unitText': 'POR FUNDA',
      'wholesaleUnitText': 'POR FARDO (10)',
      'available_units': ['5 Lb', '10 Lb', 'Saco 100 Lb'],
      'quality': 'Primera Calidad',
      'badge': 'PRIMERA CALIDAD',
      'rating': '4.9',
      'supplier': 'Hipermercados Olé',
      'location': 'Villa Mella, Santo Domingo',
      'category': 'Granos',
      'tags': ['Granos', 'Popular'],
      'salesMode': 'both',
      'img':
          'https://lh3.googleusercontent.com/aida-public/AB6AXuCN-hVTSx1rNbAD9eHpKDImU8vYJNZFoITfQVx73EZIsla3sFfOoX1WKcFfcivkoGD6cfKSKUvwKe2quKBgEgLxJFpQkv0inpNh-tvY1FVwe61aMojskS1J6eWlmYdoEFeaMUrxyGhzKBbn_rAkmvNeu9kgAeCVKeg4IZmh1p7gEOG8Ww0k6j5HLcgnH5larlnuSK9k2mF0Lw782V2ktGYYAR6k1m1pN-ffQWT0y4L2ZJRKh-QiDe1Wr-XvoTyrT8hhyTgO0PSlWBE',
      'icon': Icons.rice_bowl,
    },
    {
      'name': 'Aceite Vegetal Crisol 64 Oz',
      'price': '\$189.00',
      'rawPrice': 189.0,
      'wholesalePrice': '\$160.00',
      'wholesaleRawPrice': 160.0,
      'oldPrice': '\$210.00',
      'unit': '64 Oz',
      'unitText': 'POR BOTELLA',
      'wholesaleUnitText': 'POR CAJA (8)',
      'available_units': ['64 Oz', '128 Oz'],
      'quality': 'Primera Calidad',
      'badge': 'PRIMERA CALIDAD',
      'rating': '4.8',
      'supplier': 'Hipermercados Olé',
      'location': 'Villa Mella, Santo Domingo',
      'category': 'Aceites',
      'tags': ['Aceites', 'Oferta'],
      'salesMode': 'both',
      'img':
          'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1524_Tomate%20Fresco%20Expuesto_simple_compose_01jwvkz8qsfxdazzgv3zd2wnv0.png',
      'icon': Icons.opacity,
    },
  ];

  @override
  void initState() {
    super.initState();
    startGlobalFlashTimer();
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    });
  }

  @override
  void dispose() {
    stopGlobalFlashTimer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Tokens Modo Noche minimalista (#0B0E11 / #14181F / #1C222B)
    final bgColor = isDark ? const Color(0xFF0B0E11) : const Color(0xFFf5f8f7);
    final surfaceColor = isDark
        ? const Color(0xFF14181F)
        : Colors.white;
    final searchBgColor = isDark
        ? const Color(0xFF14181F)
        : const Color(0xFFE5F1EB);

    return Scaffold(
      backgroundColor: bgColor,
      drawer: _buildDrawer(context, isDark, theme.colorScheme.primary),
      body: SafeArea(
        child: SkeletonScreenLoader(
          isLoading: _isLoading,
          skeleton: const SkeletonHomeFeedView(),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(context, searchBgColor, isDark),
                const SizedBox(height: 12),
                _buildMarketTicker(surfaceColor, isDark),
                const SizedBox(height: 24),
                _buildAnalysisBanner(theme),
                const SizedBox(height: 32),
                _buildNearbySuppliers(theme, surfaceColor, isDark),
                const SizedBox(height: 32),
                _buildFlashOffers(theme, surfaceColor, isDark),
                const SizedBox(height: 32),
                _buildGroceryEssentials(theme, surfaceColor, isDark),
                const SizedBox(height: 32),
                _buildMostTraded(theme, surfaceColor, isDark),
                const SizedBox(height: 32),
                _buildForYou(theme, surfaceColor, isDark),
                const SizedBox(height: 100), // padding for custom bottom bar
              ],
            ),
          ),
        ),
      ),
      extendBody: true,
    );
  }

  Widget _buildHeader(BuildContext context, Color searchBgColor, bool isDark) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Column(
        children: [
          // Top Row: Menu, Logo, Notifications, Chat
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Builder(
                    builder: (BuildContext context) {
                      return IconButton(
                        icon: const Icon(Icons.menu),
                        onPressed: () {
                          Scaffold.of(context).openDrawer();
                        },
                      );
                    },
                  ),
                  const SizedBox(width: 8),
                  SvgPicture.asset(
                    isDark
                        ? 'assets/images/logos/logo_horizontal_blanco.svg'
                        : 'assets/images/logos/logo_horizontal_color.svg',
                    height: 28,
                    semanticsLabel: 'Mercadito',
                  ),
                ],
              ),
              Row(
                children: [
                  ValueListenableBuilder<NotificationPreferences>(
                    valueListenable: NotificationService().preferences,
                    builder: (context, prefs, _) {
                      if (!prefs.notificationsEnabled) {
                        return const SizedBox.shrink();
                      }
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: searchBgColor,
                                  shape: BoxShape.circle,
                                ),
                                child: IconButton(
                                  icon: Icon(
                                    Icons.notifications_none,
                                    color: theme.colorScheme.primary,
                                  ),
                                  onPressed: () => context.push('/notifications'),
                                ),
                              ),
                              ValueListenableBuilder<int>(
                                valueListenable: NotificationService().unreadCount,
                                builder: (context, count, _) {
                                  if (count <= 0) return const SizedBox.shrink();
                                  return Positioned(
                                    top: 2,
                                    right: 2,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                                      constraints: const BoxConstraints(
                                        minWidth: 18,
                                        minHeight: 18,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFBD4437),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: const Color(0xFFBD4437),
                                          width: 1.5,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(0xFFBD4437).withValues(alpha: 0.35),
                                            blurRadius: 3,
                                            offset: const Offset(0, 1),
                                          ),
                                        ],
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        count > 99 ? '99+' : '$count',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          fontFamily: 'Plus Jakarta Sans',
                                          height: 1,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                          const SizedBox(width: 8),
                        ],
                      );
                    },
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: searchBgColor,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: Icon(
                        Icons.person_outline,
                        color: theme.colorScheme.primary,
                      ),
                      onPressed: () => context.push('/profile'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Location and Providers Button
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () async {
                    final selected = await showLocationSelector(context);
                    if (selected != null) {
                      setState(() {
                        _currentLocation = selected;
                      });
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: searchBgColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.location_on,
                          size: 16,
                          color: isDark ? Colors.grey[400] : Colors.grey,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _currentLocation,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: isDark
                                  ? Colors.grey[300]
                                  : Colors.grey[700],
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 16,
                          color: isDark ? Colors.grey[400] : Colors.grey,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => context.push('/providers'),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF10B981) : theme.colorScheme.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.search,
                          size: 16,
                          color: isDark ? const Color(0xFF06281E) : Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Proveedores',
                          style: TextStyle(
                            color: isDark ? const Color(0xFF06281E) : Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Search Bar
          Container(
            decoration: BoxDecoration(
              color: searchBgColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? const Color(0xFF262D38) : Colors.transparent,
                width: 1,
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Row(
              children: [
                Icon(
                  Icons.search,
                  color: isDark ? const Color(0xFF6B7280) : theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    readOnly: true,
                    onTap: () => context.push('/search'),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      hintText: 'Buscar productos agrícolas...',
                      hintStyle: TextStyle(
                        color: isDark ? const Color(0xFF6B7280) : Colors.grey,
                      ),
                      fillColor: Colors.transparent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMarketTicker(Color surfaceColor, bool isDark) {
    return MarketTickerWidget(surfaceColor: surfaceColor, isDark: isDark);
  }

  Widget _buildAnalysisBanner(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final bannerColor = theme.colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? null : bannerColor,
          gradient: isDark
              ? const LinearGradient(
                  colors: [Color(0xFF142822), Color(0xFF14181F)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          borderRadius: BorderRadius.circular(16),
          border: isDark
              ? Border.all(color: const Color(0xFF1F3D33), width: 1)
              : null,
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Análisis de Mercado',
                  style: TextStyle(
                    color: isDark ? const Color(0xFFF3F4F6) : Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: 200,
                  child: Text(
                    'Tendencias de cosecha y pronósticos de precios para el próximo trimestre.',
                    style: TextStyle(
                      color: isDark
                          ? const Color(0xFF9CA3AF)
                          : Colors.white.withValues(alpha: 0.9),
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => context.push('/market-analysis'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark
                        ? const Color(0xFF10B981)
                        : Colors.white,
                    foregroundColor: isDark
                        ? const Color(0xFF06281E)
                        : bannerColor,
                    minimumSize: const Size(120, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    elevation: 0,
                    textStyle: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  child: const Text(
                    'Ver Reporte',
                  ),
                ),
              ],
            ),
            Positioned(
              right: -20,
              bottom: -40,
              child: Icon(
                Icons.bar_chart,
                size: 140,
                color: isDark
                    ? const Color(0xFF10B981).withValues(alpha: 0.12)
                    : Colors.white.withValues(alpha: 0.2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNearbySuppliers(
    ThemeData theme,
    Color surfaceColor,
    bool isDark,
  ) {
    final suppliers = [
      {
        'name': 'Ricardo M.',
        'url':
            'https://lh3.googleusercontent.com/aida-public/AB6AXuChaDfC6mw2tpKWw0YFxHzZt6BfxnJPY3d73IfpXMbl9HeSHm7SoOTDWMHsmHiy8C6RxdekQPP8qY-BaYExTICwM4C19rXv_etCTMNRHRQu_tkShzpmO033_1phP9kv9Tq7bg9Sn53b0UG2Iiok0-igbaDGD2aa_IIflUh9uioG-Ip92UnR740j5lNNwTZufCgxfo7POjzOwy2AL-uUMrY9JDML2P4B9WRyksILjFK9yJYUprkJ6TxT-qwnhYz9Y6x-H2d3Xf-0QGU',
        'verified': true,
      },
      {
        'name': 'Elena G.',
        'url':
            'https://lh3.googleusercontent.com/aida-public/AB6AXuDA08Phs1_RYQ5rPknb8I5SM_TqS1ncSGl0M9Rh2HPkK7_kq8GLAD8pN4Hnm1uW9nD4ufN5qB-Gar75NM6f9hHlnBin-CeQQvUG4gNBbVzb5Cq0tg-3ylPb804yPeXsgmf8D9wNrU-gFQK8JhbtA3SBZshFhBQFMuCFauvjCDykPl4fCKBiWvxbETlpjR1rXy4tfBQ6cqbIucFEA_x1nQHEDDZ31YEERCJSDsemGVufhdIKdWozygkrqyrtfNUEB_4nHa5Kjehjm8A',
        'verified': true,
      },
      {
        'name': 'Samuel P.',
        'url':
            'https://lh3.googleusercontent.com/aida-public/AB6AXuDmnB3zEA-jMklOfYpuvp664-Drza8YXnWDGsSM7oi4Kuk1LNF9GnT51DGiuRvYdEhru42AThFqcEAXe7BQxYcVCFE-PX9wYn7OYTStqi6Lyg6xlVKs9SV_4YM6rARBT79qLkwbF2KCEoBqg7alHiGexxD4yZndZ9yrPzypPAs_1dTVQAc0L01a1OPLquvenOfJOnUFgudHS139zS-Tx9kU1VDZMno9BeUjFXHUbKdoRL3SUZZ5KzfT4-94_Tr2a8sm0EmwLWrlFeg',
        'verified': true,
      },
      {
        'name': 'Lucía R.',
        'url':
            'https://lh3.googleusercontent.com/aida-public/AB6AXuBMK_EiApp5qkjHio277q6kwkoMvzDassxK1XfqjRTVe96VSotCSL93SB9OkZ2j9H-J31zXFdwwrkP8kJH8C6uoRsRlQVcun4UYJ85x6lEved6xfXkQuOGUtHc3wxIivlMeu6S3XqUSLCNKd9w1dyuNWIl-PfFjEJole6ui-35xc5s5uFYxxaVxfj0hhRnGqFlXj7t55i0_QWr4ejgqS9ipQ-pwZRueVNTKimU3xbYCjyztYQtZpoEZ74xZYrUOV31lFKFYYRFVbZg',
        'verified': true,
      },
      {
        'name': 'Martín L.',
        'url':
            'https://lh3.googleusercontent.com/aida-public/AB6AXuC5yYBOl6gRU60ro0G8b-arkhMDMmZe0Ysrnt6vi8wS8uLW0Gr5vd1RH-i2LZNm-w79Q6uI-t9QtCRs5fNRr0g5F6c4bEeOF2tkVa7PkHCyQCpEzQFbC7zcwaRnYmilu5GYjgNIVCKGBbQBHO6p1HG-8I3RUDzE62mBw_yXuDJiRE3p3-3nhlKuGMxFDOGPBpE8aCdO6JF-R9FEXZOeBk9FntU7OPBr38cItVNiY8TOTA4--fOR9lTZLlla4gD7iR6AnpQx1O-ahcI',
        'verified': true,
      },
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Proveedores Cercanos',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              GestureDetector(
                onTap: () => context.go('/providers'),
                child: Text(
                  'Ver todos',
                  style: GoogleFonts.plusJakartaSans(
                    color: theme.colorScheme.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 104,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: _isLoading ? 5 : suppliers.length,
            separatorBuilder: (_, _) => const SizedBox(width: 16),
            itemBuilder: (context, index) {
              if (_isLoading) {
                return SkeletonShimmer(
                  child: SizedBox(
                    width: 72,
                    child: Column(
                      children: const [
                        SkeletonContainer(
                          width: 64,
                          height: 64,
                          shape: BoxShape.circle,
                        ),
                        SizedBox(height: 8),
                        SkeletonText(width: 50, height: 11),
                      ],
                    ),
                  ),
                );
              }
              final s = suppliers[index];
              final isVerified = s['verified'] as bool? ?? false;
              return GestureDetector(
                onTap: () {
                  context.push('/provider', extra: {
                    'name': s['name'],
                    'img': s['url'],
                    'image': s['url'],
                    'verified': isVerified,
                    'rating': '4.8',
                    'sales': '1,240',
                    'level': 'Nivel 3',
                  });
                },
                child: SizedBox(
                  width: 72,
                  child: Column(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDark ? const Color(0xFF1E293B) : Colors.white,
                              border: Border.all(
                                color: const Color(0xFF275C42),
                                width: 2.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                                  blurRadius: 6,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: Image.network(
                                s['url'] as String,
                                fit: BoxFit.cover,
                                errorBuilder: (c, e, _) => Container(
                                  color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                                  child: Icon(
                                    Icons.storefront_rounded,
                                    size: 28,
                                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (isVerified)
                            const Positioned(
                              bottom: -1,
                              right: 2,
                              child: VerifiedBadge(
                                size: 20,
                                showWhiteCircle: true,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        s['name'] as String,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.grey[200] : Colors.black87,
                        ),
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget? _buildSalesModeBadge(
    String? salesMode,
    ThemeData theme,
    bool isDark, {
    String? productName,
  }) {
    if (salesMode == null) {
      return null;
    }

    if (salesMode == 'both' && productName != null) {
      final currentMode = _selectedProductModes[productName] ?? 'retail';
      final bool isRetailSelected = currentMode == 'retail';
      final bool isWholesaleSelected = currentMode == 'wholesale';

      return Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF14181F) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDark ? const Color(0xFF262D38) : const Color(0xFFE5E7EB),
            width: 0.8,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
              onTap: () {
                setState(() {
                  _selectedProductModes[productName] = 'retail';
                });
              },
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: isRetailSelected
                      ? (isDark
                            ? const Color(0x2410B981) // rgba(16, 185, 129, 0.14)
                            : const Color(0xFF059669))
                      : (isDark ? const Color(0xFF1C222B) : Colors.transparent),
                  borderRadius: BorderRadius.circular(6),
                  border: isDark
                      ? Border.all(
                          color: isRetailSelected
                              ? const Color(0x4D10B981)
                              : const Color(0xFF2E3744),
                          width: 0.8,
                        )
                      : null,
                  boxShadow: isRetailSelected && !isDark
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : [],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.shopping_bag_outlined,
                      size: 11,
                      color: isRetailSelected
                          ? (isDark ? const Color(0xFF34D399) : Colors.white)
                          : (isDark ? const Color(0xFFD1D5DB) : Colors.grey[600]),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'Detalle',
                      style: GoogleFonts.inter(
                        color: isRetailSelected
                            ? (isDark ? const Color(0xFF34D399) : Colors.white)
                            : (isDark ? const Color(0xFFD1D5DB) : Colors.grey[600]),
                        fontSize: 10,
                        fontWeight: isRetailSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 2),
            GestureDetector(
              onTap: () {
                setState(() {
                  _selectedProductModes[productName] = 'wholesale';
                });
              },
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: isWholesaleSelected
                      ? (isDark
                            ? const Color(0x2410B981)
                            : const Color(0xFF0369A1))
                      : (isDark ? const Color(0xFF1C222B) : Colors.transparent),
                  borderRadius: BorderRadius.circular(6),
                  border: isDark
                      ? Border.all(
                          color: isWholesaleSelected
                              ? const Color(0x4D10B981)
                              : const Color(0xFF2E3744),
                          width: 0.8,
                        )
                      : null,
                  boxShadow: isWholesaleSelected && !isDark
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : [],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      size: 11,
                      color: isWholesaleSelected
                          ? (isDark ? const Color(0xFF34D399) : Colors.white)
                          : (isDark ? const Color(0xFFD1D5DB) : Colors.grey[600]),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'Por Mayor',
                      style: GoogleFonts.inter(
                        color: isWholesaleSelected
                            ? (isDark ? const Color(0xFF34D399) : Colors.white)
                            : (isDark ? const Color(0xFFD1D5DB) : Colors.grey[600]),
                        fontSize: 10,
                        fontWeight: isWholesaleSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

    final bool isRetailOnly =
        salesMode == 'retail_only' || salesMode == 'retail';
    final String label = isRetailOnly ? 'Solo al Detalle' : 'Solo por Mayor';
    final IconData icon = isRetailOnly
        ? Icons.shopping_bag_outlined
        : Icons.inventory_2_outlined;

    final Color bgColor = isRetailOnly
        ? (isDark
              ? const Color(0x2410B981)
              : const Color(0xFFECFDF5))
        : (isDark
              ? const Color(0xFF1C222B)
              : const Color(0xFFF0F9FF));
    final Color borderColor = isRetailOnly
        ? (isDark
              ? const Color(0x4D10B981)
              : const Color(0xFFA7F3D0))
        : (isDark
              ? const Color(0xFF2E3744)
              : const Color(0xFFBAE6FD));
    final Color textColor = isRetailOnly
        ? (isDark ? const Color(0xFF34D399) : const Color(0xFF047857))
        : (isDark ? const Color(0xFFD1D5DB) : const Color(0xFF0369A1));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor, width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: textColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: GoogleFonts.inter(
              color: textColor,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }

  void _showExpiredOfferBottomSheet(BuildContext context, Map<String, dynamic> data) {
    final supplierName = data['supplier'] ?? 'el proveedor';
    final productName = data['name'] ?? 'este producto';
    final regularPrice = data['oldPrice'] ?? data['wholesaleOldPrice'] ?? '\$22.50';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 85),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[400],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.timer_off_outlined, color: Colors.amber, size: 32),
            ),
            const SizedBox(height: 16),
            Text(
              '¡Oferta Relámpago Finalizada!',
              style: GoogleFonts.manrope(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'El tiempo de descuento para $productName ha concluido. El precio regular actual es $regularPrice.',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.grey[300] : Colors.grey[600],
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF047857).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF047857).withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.handshake_outlined, color: Color(0xFF047857), size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '¡Aún puedes tratar de convencer a $supplierName iniciando un chat directo!',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF047857),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF047857),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                icon: const Icon(Icons.chat_bubble_outline),
                label: Text(
                  'Iniciar Chat con $supplierName',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: () {
                  Navigator.pop(context);
                  context.push('/chat', extra: {
                    'name': supplierName,
                    'product': productName,
                    'initialMessage': 'Hola $supplierName, vi que la oferta relámpago de $productName acaba de terminar. ¿Será posible conseguir un precio especial?',
                  });
                },
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  context.push('/product_detail', extra: data);
                },
                child: Text(
                  'Ver detalle al precio regular',
                  style: TextStyle(
                    color: isDark ? Colors.grey[300] : Colors.grey[700],
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getProductSku(Map<String, dynamic> item) {
    if (item['sku'] != null && item['sku'].toString().trim().isNotEmpty) {
      return item['sku'].toString().trim();
    }
    final name = (item['name'] ?? 'PROD').toString().replaceAll(' ', '').toUpperCase();
    final nameCode = name.length >= 3 ? name.substring(0, 3) : name.padRight(3, 'X');
    final cat = (item['category'] ?? 'GEN').toString().replaceAll(' ', '').toUpperCase();
    final catCode = cat.length >= 3 ? cat.substring(0, 3) : cat.padRight(3, 'X');
    return '$catCode-$nameCode-01';
  }

  Widget _buildVariantCard(
    BuildContext context,
    ThemeData theme,
    Map<String, dynamic> data,
    bool isDark, {
    bool showNegotiateIconButton = false,
    bool showBottomNegotiateButton = false,
    bool showSupplier = true,
    bool showLocation = true,
    bool isCompact = false,
  }) {
    final double cardWidth = isCompact ? 220.0 : 280.0;
    final double imageHeight = isCompact ? 120.0 : 180.0;
    final double cardRadius = isCompact ? 18.0 : 24.0;
    final EdgeInsets contentPadding = isCompact
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 14);

    final String badge = (data['badge'] ?? 'Primera Calidad').toString();
    Color badgeColor = theme.colorScheme.primary;
    final lowerBadge = badge.toLowerCase();
    if (lowerBadge.contains('segunda')) {
      badgeColor = const Color(0xFFFF8A5B); // Mamey
    } else if (lowerBadge.contains('tercera')) {
      badgeColor = Colors.red[500]!;
    }

    final productName = data['name'] ?? '';
    final int secondsRemaining = data['secondsRemaining'] as int? ?? 999999;
    final bool isExpired = secondsRemaining <= 0;

    final salesMode = data['salesMode'] ?? 'retail_only';
    final currentMode = (salesMode == 'both')
        ? (_selectedProductModes[productName] ?? 'retail')
        : (salesMode == 'wholesale_only' ? 'wholesale' : 'retail');

    final bool isWholesale = currentMode == 'wholesale';

    final String displayPrice = isExpired
        ? (isWholesale
            ? (data['wholesaleOldPrice'] ?? data['oldPrice'] ?? '\$17.50')
            : (data['oldPrice'] ?? '\$22.50'))
        : (isWholesale
            ? (data['wholesalePrice'] ?? data['price'] ?? '\$14.50')
            : (data['price'] ?? '\$18.00'));

    final String? displayOldPrice = isExpired
        ? null
        : (isWholesale
            ? (data['wholesaleOldPrice'] ?? data['oldPrice'])
            : data['oldPrice']);

    return GestureDetector(
      onTap: () {
        if (isExpired) {
          _showExpiredOfferBottomSheet(context, data);
        } else {
          context.push('/product_detail', extra: data);
        }
      },
      child: Container(
        width: cardWidth,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF14181F) : Colors.white,
          borderRadius: BorderRadius.circular(cardRadius),
          border: Border.all(
            color: isDark ? const Color(0xFF262D38) : Colors.transparent,
            width: 1,
          ),
          boxShadow: isDark
              ? []
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(cardRadius),
                  ),
                  child: Builder(
                    builder: (context) {
                      final imgSrc = data['img']!.toString();
                      if (imgSrc.startsWith('assets/')) {
                        return Image.asset(
                          imgSrc,
                          height: imageHeight,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (c, e, s) =>
                              Container(height: imageHeight, color: Colors.grey[300]),
                        );
                      }
                      return Image.network(
                        imgSrc,
                        height: imageHeight,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (c, e, s) =>
                            Container(height: imageHeight, color: Colors.grey[300]),
                      );
                    },
                  ),
                ),
                if (data['discount'] != null)
                  Positioned(
                    top: isCompact ? 10 : 16,
                    left: isCompact ? 10 : 16,
                    child: AnimatedDiscountBadge(
                      discountText: data['discount'].toString(),
                      isExpired: isExpired,
                    ),
                  ),
                Positioned(
                  top: isCompact ? 10 : 16,
                  right: isCompact ? 10 : 16,
                  child: ValueListenableBuilder<List<Map<String, dynamic>>>(
                    valueListenable: globalFavorites,
                    builder: (context, favoritesList, child) {
                      final bool isFav = isFavorite(data['name']?.toString() ?? '');
                      return AnimatedFavoriteButton(
                        isFavorite: isFav,
                        onTap: () {
                          toggleFavorite(data);
                          final snackBar = SnackBar(
                            content: Row(
                              children: [
                                Icon(
                                  !isFav ? Icons.favorite : Icons.heart_broken,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    !isFav
                                        ? 'Añadido a favoritos'
                                        : 'Eliminado de favoritos',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            backgroundColor: !isFav
                                ? const Color(0xFF016142)
                                : Colors.red.shade400,
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            duration: const Duration(seconds: 2),
                          );
                          ScaffoldMessenger.of(context).clearSnackBars();
                          ScaffoldMessenger.of(context).showSnackBar(snackBar);
                        },
                      );
                    },
                  ),
                ),
                Positioned(
                  bottom: isCompact ? 8 : 12,
                  right: isCompact ? 10 : 16,
                  child: showNegotiateIconButton
                      ? Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              SoundService.playButtonClick();
                              final negotiationPayload =
                                  buildNegotiationChatPayload(
                                {
                                  ...data,
                                  'price': isWholesale
                                      ? (data['wholesalePrice'] ??
                                          data['price'])
                                      : data['price'],
                                  'rawPrice': isWholesale
                                      ? (data['wholesaleRawPrice'] ??
                                          data['rawPrice'])
                                      : data['rawPrice'],
                                  'saleType': isWholesale
                                      ? 'Por Mayor'
                                      : 'Al Detalle',
                                  'isWholesale': isWholesale,
                                  'supplier':
                                      data['supplier'] ?? 'Hipermercados Olé',
                                },
                                isWholesale: isWholesale,
                              );
                              context.push(
                                '/chat-detail',
                                extra: negotiationPayload,
                              );
                            },
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              width: isCompact ? 34 : 38,
                              height: isCompact ? 34 : 38,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF1C222B)
                                    : const Color(0xFFDFF0E8),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF262D38)
                                      : const Color(0xFF88C8A8),
                                  width: 1.0,
                                ),
                              ),
                              child: Center(
                                child: Icon(
                                  Icons.handshake_outlined,
                                  size: isCompact ? 18 : 20,
                                  color: isDark
                                      ? const Color(0xFF34D399)
                                      : const Color(0xFF1B4D3E),
                                ),
                              ),
                            ),
                          ),
                        )
                      : Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF016042),
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: const [
                              BoxShadow(color: Colors.black26, blurRadius: 4),
                            ],
                          ),
                          child: const Icon(
                            Icons.verified,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                ),
              ],
            ),
            Padding(
              padding: contentPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              data['name']?.toString() ?? '',
                              style: TextStyle(
                                fontSize: isCompact ? 13.5 : 17,
                                fontWeight: FontWeight.bold,
                                color: isDark ? const Color(0xFFF3F4F6) : Colors.black,
                                height: 1.2,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'SKU: ${_getProductSku(data)}',
                              style: TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: isCompact ? 8.5 : 9.5,
                                fontWeight: FontWeight.w500,
                                color: isDark ? const Color(0xFF6B7280) : const Color(0xFF94A3B8),
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (displayOldPrice != null)
                            Text(
                              displayOldPrice,
                              style: TextStyle(
                                color: isDark ? const Color(0xFF6B7280) : Colors.grey,
                                fontSize: isCompact ? 9.5 : 11,
                                decoration: TextDecoration.lineThrough,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            transitionBuilder: (child, animation) =>
                                FadeTransition(
                                  opacity: animation,
                                  child: child,
                                ),
                            child: FittedBox(
                              key: ValueKey<String>(displayPrice),
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                displayPrice,
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  color: isWholesale
                                      ? const Color(0xFF0284C7)
                                      : (isDark
                                          ? const Color(0xFFF3F4F6)
                                          : theme.colorScheme.primary),
                                  fontSize: isCompact ? 16.5 : 20,
                                  fontWeight: FontWeight.w900,
                                  height: 1.1,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: Column(
                              key: ValueKey<String>(
                                isWholesale
                                    ? 'wholesale_${data['wholesaleMin']}'
                                    : 'retail',
                              ),
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (isWholesale) ...[
                                  Text(
                                    data['wholesaleUnitText']?.toString() ?? 'POR MAYOR',
                                    style: TextStyle(
                                      fontSize: isCompact ? 7.5 : 8,
                                      fontWeight: FontWeight.w800,
                                      color: isDark
                                          ? const Color(0xFF38BDF8)
                                          : const Color(0xFF0284C7),
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                  if (data['wholesaleMin'] != null)
                                    Text(
                                      '(${data['wholesaleMin']})',
                                      style: TextStyle(
                                        fontSize: isCompact ? 6.5 : 7,
                                        fontWeight: FontWeight.w700,
                                        color:
                                            (isDark
                                                    ? const Color(0xFF38BDF8)
                                                    : const Color(0xFF0284C7))
                                                .withValues(alpha: 0.85),
                                        letterSpacing: 0.1,
                                      ),
                                    ),
                                ] else ...[
                                  Text(
                                    data['unitText']?.toString() ?? 'POR KILO',
                                    style: TextStyle(
                                      fontSize: isCompact ? 7.5 : 8,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.grey[600],
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  SizedBox(height: isCompact ? 6 : 8),
                  Builder(
                    builder: (context) {
                      final salesBadge = _buildSalesModeBadge(
                        data['salesMode'],
                        theme,
                        isDark,
                        productName: productName,
                      );
                      final hasTags =
                          data['tags'] != null &&
                          (data['tags'] as List).isNotEmpty;
                      if (!hasTags && salesBadge == null) {
                        return const SizedBox.shrink();
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              ...salesBadge != null
                                  ? [salesBadge]
                                  : <Widget>[],
                              if (hasTags)
                                ...(data['tags'] as List).map((tag) {
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0x2410B981)
                                          : theme.colorScheme.primary
                                              .withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(
                                        color: isDark
                                            ? const Color(0x4D10B981)
                                            : theme.colorScheme.primary
                                                .withValues(alpha: 0.3),
                                      ),
                                    ),
                                    child: Text(
                                      tag.toString(),
                                      style: TextStyle(
                                        color: isDark
                                            ? const Color(0xFF34D399)
                                            : theme.colorScheme.primary,
                                        fontSize: isCompact ? 9 : 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  );
                                }),
                            ],
                          ),
                          SizedBox(height: isCompact ? 4 : 6),
                        ],
                      );
                    },
                  ),
                  GestureDetector(
                    onTap: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) =>
                            ProductReviewsModal(product: data),
                      );
                    },
                    behavior: HitTestBehavior.opaque,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.star,
                            color: Colors.orange,
                            size: isCompact ? 13 : 15,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            data['rating']?.toString() ?? '4.8',
                            style: TextStyle(
                              fontSize: isCompact ? 11.5 : 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '(128 reseñas)',
                            style: TextStyle(
                              fontSize: isCompact ? 9 : 10,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: isCompact ? 8 : 12),
                  Divider(
                    color: isDark ? const Color(0xFF262D38) : const Color(0xFFE0E3DF),
                    thickness: 0.8,
                  ),
                  SizedBox(height: isCompact ? 8 : 12),
                  // CALIDAD Row
                  GestureDetector(
                    onTap: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) =>
                            QualityInfoBottomSheet(quality: badge),
                      );
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Row(
                      children: [
                        Container(
                          width: isCompact ? 28 : 32,
                          height: isCompact ? 28 : 32,
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.workspace_premium,
                            color: badgeColor,
                            size: isCompact ? 14 : 16,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'CALIDAD',
                                style: TextStyle(
                                  fontSize: isCompact ? 8 : 9,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              Text(
                                badge.toUpperCase(),
                                style: TextStyle(
                                  fontSize: isCompact ? 10.5 : 12,
                                  fontWeight: FontWeight.w900,
                                  color: badgeColor,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  // PROVEEDOR Row (conditionally displayed)
                  if (showSupplier) ...[
                    SizedBox(height: isCompact ? 8 : 12),
                    GestureDetector(
                      onTap: () {
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (context) =>
                              SupplierQuickViewBottomSheet(supplierData: data),
                        );
                      },
                      behavior: HitTestBehavior.opaque,
                      child: Row(
                        children: [
                          Container(
                            width: isCompact ? 28 : 32,
                            height: isCompact ? 28 : 32,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.15,
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.local_florist,
                              color: theme.colorScheme.primary,
                              size: isCompact ? 14 : 16,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'PROVEEDOR',
                                  style: TextStyle(
                                    fontSize: isCompact ? 8 : 9,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.grey,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                Text(
                                  data['supplier'] ?? 'Granja El Sol',
                                  style: TextStyle(
                                    fontSize: isCompact ? 11.5 : 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  // NEGOCIACIONES Row (conditionally displayed after PROVEEDOR)
                  if (data['negotiations'] != null || data['overlayText'] != null) ...[
                    SizedBox(height: isCompact ? 8 : 12),
                    Row(
                      children: [
                        Container(
                          width: isCompact ? 28 : 32,
                          height: isCompact ? 28 : 32,
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF064E3B).withValues(alpha: 0.5)
                                : const Color(0xFFE8F5E9),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.handshake_outlined,
                            color: isDark
                                ? const Color(0xFF6EE7B7)
                                : const Color(0xFF2E7D32),
                            size: isCompact ? 14 : 16,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'NEGOCIACIONES',
                                style: TextStyle(
                                  fontSize: isCompact ? 8 : 9,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              Text(
                                (data['negotiations'] ?? data['overlayText'] ?? '')
                                    .toString()
                                    .replaceAll('negociados', 'realizadas'),
                                style: TextStyle(
                                  fontSize: isCompact ? 11.5 : 13,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? const Color(0xFF6EE7B7)
                                      : const Color(0xFF2E7D32),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                  // UBICACIÓN Row (conditionally displayed)
                  if (showLocation) ...[
                    SizedBox(height: isCompact ? 8 : 12),
                    Row(
                      children: [
                        Container(
                          width: isCompact ? 28 : 32,
                          height: isCompact ? 28 : 32,
                          decoration: BoxDecoration(
                            color: Colors.grey[200],
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.location_on,
                            color: Colors.grey,
                            size: isCompact ? 14 : 16,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'UBICACIÓN',
                                style: TextStyle(
                                  fontSize: isCompact ? 8 : 9,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      data['location'] ?? 'Valle de Santiago, GTO',
                                      style: TextStyle(
                                        fontSize: isCompact ? 11.5 : 13,
                                        color: Colors.grey,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '• A ${data['distance'] != null ? data['distance'].toString() : '4.2'} km',
                                    style: TextStyle(
                                      fontSize: isCompact ? 10 : 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF059669),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (showBottomNegotiateButton) ...[
                    SizedBox(height: isCompact ? 10 : 14),
                    SizedBox(
                      width: double.infinity,
                      height: isCompact ? 36 : 40,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          SoundService.playButtonClick();
                          final negotiationPayload =
                              buildNegotiationChatPayload(
                            {
                              ...data,
                              'price': isWholesale
                                  ? (data['wholesalePrice'] ?? data['price'])
                                  : data['price'],
                              'rawPrice': isWholesale
                                  ? (data['wholesaleRawPrice'] ??
                                      data['rawPrice'])
                                  : data['rawPrice'],
                              'saleType':
                                  isWholesale ? 'Por Mayor' : 'Al Detalle',
                              'isWholesale': isWholesale,
                              'supplier':
                                  data['supplier'] ?? 'Hipermercados Olé',
                            },
                            isWholesale: isWholesale,
                          );
                          context.push(
                            '/chat-detail',
                            extra: negotiationPayload,
                          );
                        },
                        icon: const Icon(
                          Icons.handshake_outlined,
                          size: 16,
                        ),
                        label: const Text(
                          'Negociar',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isDark
                              ? const Color(0xFF10B981)
                              : const Color(0xFF047857),
                          foregroundColor: isDark
                              ? const Color(0xFF06281E)
                              : Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: EdgeInsets.zero,
                          textStyle: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (data['secondsRemaining'] != null) ...[
                    SizedBox(height: isCompact ? 8 : 12),
                    _buildCardCountdownBanner(
                      data['secondsRemaining'] as int,
                      isDark,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardCountdownBanner(int totalSeconds, bool isDark) {
    if (totalSeconds <= 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF334155).withValues(alpha: 0.4)
              : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark
                ? const Color(0xFF475569)
                : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.timer_off_outlined,
              color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF64748B),
              size: 13,
            ),
            const SizedBox(width: 4),
            Text(
              'OFERTA FINALIZADA',
              style: GoogleFonts.inter(
                fontSize: 9,
                fontWeight: FontWeight.bold,
                color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF64748B),
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      );
    }

    final hours = (totalSeconds ~/ 3600).toString().padLeft(2, '0');
    final minutes = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF064E3B).withValues(alpha: 0.25)
            : const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark
              ? const Color(0xFF064E3B).withValues(alpha: 0.5)
              : const Color(0xFFD1FAE5),
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.schedule,
              color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
              size: 13,
            ),
            const SizedBox(width: 4),
            Text(
              'Termina en:',
              style: GoogleFonts.inter(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: isDark ? const Color(0xFF9CA3AF) : const Color(0xFF3F4944),
              ),
            ),
            const SizedBox(width: 5),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildSmallTimeUnitBox(hours, isDark),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    ':',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isDark
                          ? const Color(0xFF9CA3AF)
                          : const Color(0xFF3F4944),
                    ),
                  ),
                ),
                _buildSmallTimeUnitBox(minutes, isDark),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    ':',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isDark
                          ? const Color(0xFF9CA3AF)
                          : const Color(0xFF3F4944),
                    ),
                  ),
                ),
                _buildSmallTimeUnitBox(seconds, isDark),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSmallTimeUnitBox(String value, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: isDark
              ? const Color(0xFF064E3B).withValues(alpha: 0.6)
              : const Color(0xFFD1FAE5),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        value,
        style: GoogleFonts.jetBrainsMono(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
        ),
      ),
    );
  }

  Widget _buildFlashOffers(ThemeData theme, Color surfaceColor, bool isDark) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: const [
                  Icon(Icons.bolt, color: Colors.orange),
                  SizedBox(width: 8),
                  Text(
                    'Ofertas Relámpago',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              GestureDetector(
                onTap: () => context.push('/flash-offers'),
                child: Text(
                  'Ver todo',
                  style: TextStyle(
                    color: theme.colorScheme.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 600,
          child: ValueListenableBuilder<List<Map<String, dynamic>>>(
            valueListenable: globalFlashOffers,
            builder: (context, flashList, child) {
              return ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: _isLoading ? 3 : flashList.length,
                separatorBuilder: (_, _) => const SizedBox(width: 24),
                itemBuilder: (context, index) {
                  if (_isLoading) {
                    return const SkeletonProductCard();
                  }
                  return _buildVariantCard(
                    context,
                    theme,
                    flashList[index],
                    isDark,
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildGroceryEssentials(
    ThemeData theme,
    Color surfaceColor,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              // Store circular logo
              GestureDetector(
                onTap: () => context.push(
                  '/provider',
                  extra: {
                    'name': 'Hipermercados Olé',
                    'location': 'Villa Mella, Santo Domingo',
                    'rating': '4.9',
                    'distance': 'A 2.5 km',
                    'verified': true,
                    'open': true,
                    'closeTime': '22:00',
                    'tags': 'Supermercado, Alimentos y Abarrotes',
                    'reviews': '128 reseñas de clientes',
                    'traded': '3,450 productos negociados',
                    'salesType': 'Ambos',
                    'phone': '+1 (809) 555-0199',
                    'img':
                        'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1549_Variedad%20de%20Aj%C3%ADes_simple_compose_01jwvncbmqfpvb7qv6rs3vh22x.png',
                    'banner':
                        'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1549_Variedad%20de%20Aj%C3%ADes_simple_compose_01jwvncbmqfpvb7qv6rs3vh22x.png',
                  },
                ),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCE1126),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFCE1126).withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Olé',
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            height: 1.0,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          'hipermercados',
                          style: GoogleFonts.poppins(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 5,
                            fontWeight: FontWeight.w600,
                            height: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Section Title and Store Subtitle
              Expanded(
                child: GestureDetector(
                  onTap: () => context.push(
                    '/provider',
                    extra: {
                      'name': 'Hipermercados Olé',
                      'location': 'Villa Mella, Santo Domingo',
                      'rating': '4.9',
                      'distance': 'A 2.5 km',
                      'verified': true,
                      'open': true,
                      'closeTime': '22:00',
                      'tags': 'Supermercado, Alimentos y Abarrotes',
                      'reviews': '128 reseñas de clientes',
                      'traded': '3,450 productos negociados',
                      'salesType': 'Ambos',
                      'phone': '+1 (809) 555-0199',
                      'img':
                          'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1549_Variedad%20de%20Aj%C3%ADes_simple_compose_01jwvncbmqfpvb7qv6rs3vh22x.png',
                      'banner':
                          'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1549_Variedad%20de%20Aj%C3%ADes_simple_compose_01jwvncbmqfpvb7qv6rs3vh22x.png',
                    },
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Proveedor destacado',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : const Color(0xFF111827),
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'De Hipermercados Olé Villa Mella',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.grey[400] : const Color(0xFF6B7280),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
              // Arrow forward button
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => context.push(
                    '/provider',
                    extra: {
                      'name': 'Hipermercados Olé',
                      'location': 'Villa Mella, Santo Domingo',
                      'rating': '4.9',
                      'distance': 'A 2.5 km',
                      'verified': true,
                      'open': true,
                      'closeTime': '22:00',
                      'tags': 'Supermercado, Alimentos y Abarrotes',
                      'reviews': '128 reseñas de clientes',
                      'traded': '3,450 productos negociados',
                      'salesType': 'Ambos',
                      'phone': '+1 (809) 555-0199',
                      'img':
                          'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1549_Variedad%20de%20Aj%C3%ADes_simple_compose_01jwvncbmqfpvb7qv6rs3vh22x.png',
                      'banner':
                          'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1549_Variedad%20de%20Aj%C3%ADes_simple_compose_01jwvncbmqfpvb7qv6rs3vh22x.png',
                    },
                  ),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1F2937) : const Color(0xFFF3F4F6),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark ? const Color(0xFF374151) : const Color(0xFFE5E7EB),
                        width: 0.8,
                      ),
                    ),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: isDark ? Colors.grey[300] : const Color(0xFF374151),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 410,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: _isLoading ? 3 : _groceryEssentials.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              if (_isLoading) {
                return const SkeletonProductCard(width: 220, height: 410);
              }
              return _buildVariantCard(
                context,
                theme,
                _groceryEssentials[index],
                isDark,
                showNegotiateIconButton: false,
                showBottomNegotiateButton: true,
                showSupplier: false,
                showLocation: false,
                isCompact: true,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMostTraded(ThemeData theme, Color surfaceColor, bool isDark) {
    final traded = [
      {
        'name': 'Café de Altura',
        'sku': 'BEB-CAF-01',
        'negotiations': '85 realizadas',
        'overlayText': '85 realizadas',
        'price': '\$85.00',
        'rating': '4.7',
        'badge': 'PRIMERA CALIDAD',
        'supplier': 'Coop. Veracruz',
        'location': 'Coatepec, Veracruz',
        'img':
            'https://lh3.googleusercontent.com/aida-public/AB6AXuCN-hVTSx1rNbAD9eHpKDImU8vYJNZFoITfQVx73EZIsla3sFfOoX1WKcFfcivkoGD6cfKSKUvwKe2quKBgEgLxJFpQkv0inpNh-tvY1FVwe61aMojskS1J6eWlmYdoEFeaMUrxyGhzKBbn_rAkmvNeu9kgAeCVKeg4IZmh1p7gEOG8Ww0k6j5HLcgnH5larlnuSK9k2mF0Lw782V2ktGYYAR6k1m1pN-ffQWT0y4L2ZJRKh-QiDe1Wr-XvoTyrT8hhyTgO0PSlWBE',
      },
      {
        'name': 'Aguacate Hass',
        'sku': 'VER-AGU-02',
        'negotiations': '42 realizadas',
        'overlayText': '42 realizadas',
        'price': '\$45.00',
        'rating': '5.0',
        'badge': 'PRIMERA CALIDAD',
        'supplier': 'Huasca Farms',
        'location': 'Uruapan, Michoacán',
        'img':
            'https://lh3.googleusercontent.com/aida-public/AB6AXuCoJ0D5DucqLAya_-YteH6-8cB0lbCiusShRQ5J7CpVWmeRZq_Dunwko3RtZ6MnlwVNNLu9qIMiXPC02Jr1-ZLXltcDkkQ0pqh4QKIExzuuQRRqrcXdHQcZxH33bpROQ5o-f2IBOsbqiL6lAuXMgnbrH4_kJmNK6b8kKf_2pM4dzh8AtsiiLNaiDX88Fe0OoRYiKx2-omyEvAoG4YwfLUNLxG5W4A6kcm0dv08LBcwmXpObjY9s4lgDuy3fpuu-_bUGZXDeZUcnKro',
      },
      {
        'name': 'Chinola Fresca (Maracuyá)',
        'sku': 'FRU-CHI-03',
        'negotiations': '112 realizadas',
        'overlayText': '112 realizadas',
        'price': '\$55.00',
        'rating': '4.8',
        'badge': 'SEGUNDA CALIDAD',
        'supplier': 'Frutas Tropicales',
        'location': 'Tecomán, Colima',
        'img':
            'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1528_Chinola%20Fresca%20Display_simple_compose_01jwvm7bwxeygt5bww6jkthp81.png',
      },
      {
        'name': 'Tomate Bola Rojo',
        'sku': 'HOR-TOM-04',
        'negotiations': '38 realizadas',
        'overlayText': '38 realizadas',
        'price': '\$22.00',
        'rating': '4.5',
        'badge': 'TERCERA CALIDAD',
        'supplier': 'Invernaderos SLP',
        'location': 'San Luis Potosí',
        'img':
            'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1524_Tomate%20Fresco%20Expuesto_simple_compose_01jwvkz8qsfxdazzgv3zd2wnv0.png',
      },
      {
        'name': 'Plátano Macho Especial',
        'sku': 'FRU-PLA-05',
        'negotiations': '56 realizadas',
        'overlayText': '56 realizadas',
        'price': '\$16.50',
        'rating': '4.9',
        'badge': 'PRIMERA CALIDAD',
        'supplier': 'Plataneros del Sureste',
        'location': 'Teapa, Tabasco',
        'img':
            'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1515_Pl%C3%A1tano%20sobre%20Fondo%20Verde_simple_compose_01jwvkfvz0etrr0gg640b8nxwd.png',
      },
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.handshake, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  const Text(
                    'Más Negociados',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              Text(
                'Ver todo',
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 560,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: _isLoading ? 3 : traded.length,
            separatorBuilder: (_, _) => const SizedBox(width: 24),
            itemBuilder: (context, index) {
              if (_isLoading) {
                return const SkeletonProductCard();
              }
              return _buildVariantCard(context, theme, traded[index], isDark);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildForYou(ThemeData theme, Color surfaceColor, bool isDark) {
    final List<Map<String, dynamic>> forYouItems = [
      {
        'name': 'Jitomate Saladet',
        'sku': 'HOR-JIT-01',
        'badge': 'Primera Calidad',
        'price': '\$22.00/kg',
        'wholesalePrice': '\$16.50/kg',
        'wholesaleMin': 'Caja 20kg',
        'salesMode': 'both',
        'supplier': 'Hacienda San Miguel',
        'location': 'Rancho San José, Querétaro',
        'rating': '4.6 (120)',
        'tags': ['Hortalizas', 'Orgánico'],
        'img':
            'https://lh3.googleusercontent.com/aida-public/AB6AXuBXcsVfAn4SXFQcHddnB5qMtM4renFwAuqO-lGdtcJtIIEmGl9tMDsFQiPgu60XnCWVebJO7iP0Ibk5dtJIqrh9Aanp9rZWGv7faUFsthP816CnkwG06d3lv6JAtK1L0AlnAz_e_RO8MTnW4_KInOanUlNL5k2AshcmFlzprpJxW1x81-1wvtFdgqmQ27XRJXCS6DLiTryvA9pgF60utXXNGEKTfgzyHZfbGio0iMIq4G_RBnQepN2i0vJ1-mywwHJNnmaXt1UMSH8',
      },
      {
        'name': 'Lechuga Francesa',
        'sku': 'HOR-LEC-02',
        'badge': 'Segunda Calidad',
        'price': '\$15.00/pza',
        'wholesalePrice': '\$10.50/pza',
        'wholesaleMin': 'Caja 24 pzas',
        'salesMode': 'both',
        'supplier': 'El Huerto Verde',
        'location': 'Valle Verde, Puebla',
        'rating': '4.8 (85)',
        'tags': ['Local', 'Hidropónico'],
        'img':
            'https://lh3.googleusercontent.com/aida-public/AB6AXuC8i3bYgCoFml8RIwzz2s32HSkKDvOTWEnX-bo6gt_9o4zdC9d3U0ZglOr_m6EMoKc6Oz2ryDTAoXTbMceJxM4huBHJNMRIBp_rkwcL972T0U0FipN8bSOaMvmlsOxI7peoA4M2Uq1zmuTbYTdHFlAe_A_VA3kLfbMf3thYxRRP7gU3H79Xu6gqxI8wfQqLd59xQyc9evPxWOYoH-ufQjjtXka1i6Bn6dDixAquahUTLyExdeosV0TZReH-nBZgtW2Wf1EEcK2VGiY',
      },
      {
        'name': 'Fresas Orgánicas Extras',
        'sku': 'FRU-FRE-03',
        'badge': 'Primera Calidad',
        'price': '\$45.00/kg',
        'wholesalePrice': '\$36.00/kg',
        'wholesaleMin': 'Caja 10kg',
        'salesMode': 'both',
        'supplier': 'AgroFresas',
        'location': 'Zamora, Michoacán',
        'rating': '4.9 (240)',
        'tags': ['Frutas', 'Orgánico'],
        'img':
            'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250620_1233_Fresas%20en%20Fondo%20Rosado_simple_compose_01jy72ypjmeccafrqb33rfm1q8.png',
      },
      {
        'name': 'Ajíes Variados Mix',
        'sku': 'HOR-AJI-04',
        'badge': 'Tercera Calidad',
        'price': '\$38.00/kg',
        'wholesalePrice': '\$28.50/kg',
        'wholesaleMin': 'Saco 15kg',
        'salesMode': 'both',
        'supplier': 'Picantes del Sur',
        'location': 'Mérida, Yucatán',
        'rating': '4.9 (98)',
        'tags': ['Hortalizas', 'Picante'],
        'img':
            'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1549_Variedad%20de%20Aj%C3%ADes_simple_compose_01jwvncbmqfpvb7qv6rs3vh22x.png',
      },
      {
        'name': 'Plátano Verde Tabasco',
        'sku': 'FRU-PLA-05',
        'badge': 'Primera Calidad',
        'price': '\$15.00/kg',
        'wholesalePrice': '\$11.00/kg',
        'wholesaleMin': 'Caja 18kg',
        'salesMode': 'both',
        'supplier': 'Frutales del Sureste',
        'location': 'Teapa, Tabasco',
        'rating': '4.5 (80)',
        'tags': ['Frutas', 'Local'],
        'img':
            'https://raw.githubusercontent.com/NevaDom47/imagenes/refs/heads/main/20250603_1515_Pl%C3%A1tano%20sobre%20Fondo%20Verde_simple_compose_01jwvkfvz0etrr0gg640b8nxwd.png',
      },
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.person_outline, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  const Text(
                    'Para Ti',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              Text(
                'Ver todo',
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_isLoading)
            Column(
              children: List.generate(
                3,
                (index) => const Padding(
                  padding: EdgeInsets.only(bottom: 16.0),
                  child: SkeletonSearchProductCard(),
                ),
              ),
            )
          else
            Column(
              children: forYouItems.map((item) {
                final String productName = item['name'] as String;
                final String badge = (item['badge'] ?? 'Primera Calidad')
                    .toString();
                Color badgeColor = theme.colorScheme.primary;
                final lowerBadge = badge.toLowerCase();
                if (lowerBadge.contains('segunda')) {
                  badgeColor = const Color(0xFFFF8A5B); // Mamey
                } else if (lowerBadge.contains('tercera')) {
                  badgeColor = Colors.red[400]!;
                }

                final salesMode = item['salesMode'] ?? 'both';
                final currentMode = (salesMode == 'both')
                    ? (_selectedProductModes[productName] ?? 'retail')
                    : (salesMode == 'wholesale_only' ? 'wholesale' : 'retail');
                final bool isWholesale = currentMode == 'wholesale';

                final String displayPrice = isWholesale
                    ? (item['wholesalePrice'] ?? item['price'] as String)
                    : (item['price'] as String);

                final salesBadge = _buildSalesModeBadge(
                  salesMode,
                  theme,
                  isDark,
                  productName: productName,
                );

                final itemForDetail = {
                  ...item,
                  'salesMode': salesMode,
                  'saleType': isWholesale ? 'mayor' : 'detalle',
                  'selectedMode': currentMode,
                };

                return GestureDetector(
                  onTap: () => context.push('/product_detail', extra: itemForDetail),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: surfaceColor,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(
                            item['img'] as String,
                            width: 96,
                            height: 104,
                            fit: BoxFit.cover,
                            errorBuilder: (c, e, s) => Container(
                              width: 96,
                              height: 104,
                              color: Colors.grey,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item['name'] as String,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'SKU: ${_getProductSku(item)}',
                                          style: TextStyle(
                                            fontFamily: 'Manrope',
                                            fontSize: 9.0,
                                            fontWeight: FontWeight.w500,
                                            color: isDark
                                                ? Colors.grey.shade400
                                                : const Color(0xFF94A3B8),
                                            letterSpacing: 0.2,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: badgeColor.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      badge,
                                      style: TextStyle(
                                        color: badgeColor,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (salesBadge != null) ...[
                                const SizedBox(height: 6),
                                salesBadge,
                              ],
                              if (item['tags'] != null &&
                                  (item['tags'] as List).isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 4,
                                  runSpacing: 4,
                                  children: (item['tags'] as List).map((tag) {
                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.primary
                                            .withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        tag.toString(),
                                        style: TextStyle(
                                          color: isDark
                                              ? const Color(0xFF6ee7b7)
                                              : theme.colorScheme.primary,
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.star,
                                    color: Colors.orange,
                                    size: 12,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    item['rating'] as String,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.local_florist,
                                    size: 12,
                                    color: Colors.grey,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      item['supplier'] as String,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: Colors.grey,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.location_on,
                                    size: 12,
                                    color: Colors.grey,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      item['location'] as String,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: Colors.grey,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '• A ${item['distance'] != null ? item['distance'].toString() : '4.2'} km',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.bold,
                                      color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF059669),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.baseline,
                                        textBaseline: TextBaseline.alphabetic,
                                        children: [
                                          AnimatedSwitcher(
                                            duration:
                                                const Duration(milliseconds: 200),
                                            child: Text(
                                              displayPrice,
                                              key: ValueKey<String>(displayPrice),
                                              style: TextStyle(
                                                color: isWholesale
                                                    ? (isDark
                                                        ? const Color(0xFF38BDF8)
                                                        : const Color(0xFF0284C7))
                                                    : theme.colorScheme.primary,
                                                fontSize: 14,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          if (isWholesale &&
                                              item['wholesaleMin'] != null) ...[
                                            const SizedBox(width: 4),
                                            Text(
                                              '(${item['wholesaleMin']})',
                                              style: TextStyle(
                                                fontSize: 9,
                                                fontWeight: FontWeight.w600,
                                                color: isDark
                                                    ? const Color(0xFF7DD3FC)
                                                    : const Color(0xFF0284C7),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  ValueListenableBuilder<
                                    List<Map<String, dynamic>>
                                  >(
                                    valueListenable: globalFavorites,
                                    builder: (context, favorites, child) {
                                      final isFav = isFavorite(
                                        item['name'] as String,
                                      );
                                      return AnimatedFavoriteButton(
                                        isFavorite: isFav,
                                        size: 16,
                                        onTap: () {
                                          toggleFavorite(item);
                                          ScaffoldMessenger.of(
                                            context,
                                          ).clearSnackBars();
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Row(
                                                children: [
                                                  Icon(
                                                    isFav
                                                        ? Icons.heart_broken
                                                        : Icons.favorite,
                                                    color: Colors.white,
                                                    size: 20,
                                                  ),
                                                  const SizedBox(width: 12),
                                                  Text(
                                                    isFav
                                                        ? 'Eliminado de favoritos'
                                                        : 'Agregado a favoritos',
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              backgroundColor: isFav
                                                  ? Colors.red.shade400
                                                  : const Color(0xFF016142),
                                              behavior:
                                                  SnackBarBehavior.floating,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                              duration: const Duration(
                                                seconds: 2,
                                              ),
                                            ),
                                          );
                                        },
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
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildDrawer(BuildContext context, bool isDark, Color primaryColor) {
    // Drawer en Surface 2 (#1C222B) con borde lateral de 1px (#262D38)
    final bgColor = isDark
        ? const Color(0xFF1C222B)
        : const Color(0xFFecfdf5);
    final textHeaderColor = isDark
        ? const Color(0xFFF3F4F6)
        : const Color(0xFF064e3b);
    final subtextColor = isDark
        ? const Color(0xFF9CA3AF)
        : const Color(0xFF065f46).withValues(alpha: 0.6);
    final dividerColor = isDark
        ? const Color(0xFF262D38)
        : const Color(0xFFd1fae5).withValues(alpha: 0.2);

    // Normal items (inactivo #9CA3AF, activo/hover rgba(16, 185, 129, 0.14))
    final itemTextColor = isDark
        ? const Color(0xFF9CA3AF)
        : const Color(0xFF065f46).withValues(alpha: 0.7);
    final itemHoverBg = isDark
        ? const Color(0x2410B981)
        : const Color(0xFFd1fae5).withValues(alpha: 0.5);

    // Logout
    final logoutColor = isDark
        ? const Color(0xFFEF4444)
        : const Color(0xFFba1a1a).withValues(alpha: 0.8);

    final isProvider = UserSession.isProvider;
    final avatarUrl =
        UserSession.profilePictureUrl ??
        (isProvider
            ? 'assets/images/Foto Sin perfil Proveedor.png'
            : 'assets/images/Foto sin perfil.png');

    return Drawer(
      backgroundColor: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(16),
          bottomRight: Radius.circular(16),
        ),
        side: isDark
            ? const BorderSide(color: Color(0xFF262D38), width: 1)
            : BorderSide.none,
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Profile Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark ? const Color(0xFF10B981) : primaryColor,
                            width: 2,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(30),
                          child: CircleAvatar(
                            backgroundColor: Colors.transparent,
                            backgroundImage:
                                avatarUrl.startsWith('http') ||
                                    avatarUrl.startsWith('blob:')
                                ? NetworkImage(avatarUrl) as ImageProvider
                                : (avatarUrl.startsWith('assets/')
                                      ? AssetImage(avatarUrl) as ImageProvider
                                      : (kIsWeb
                                            ? NetworkImage(avatarUrl)
                                                  as ImageProvider
                                            : FileImage(File(avatarUrl))
                                                  as ImageProvider)),
                          ),
                        ),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF10B981) : primaryColor,
                          shape: BoxShape.circle,
                        ),
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          Icons.verified,
                          color: isDark ? const Color(0xFF06281E) : Colors.white,
                          size: 14,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    UserSession.fullName ?? 'Juan Pérez',
                    style: TextStyle(
                      color: textHeaderColor,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        UserSession.formattedId,
                        style: TextStyle(
                          color: subtextColor,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  if (!isProvider) ...[
                    // Opciones del Menú del Rol de Comprador
                    _buildDrawerItem(
                      'Tareas',
                      Icons.assignment_outlined,
                      itemTextColor,
                      itemHoverBg,
                      false,
                      onTap: () {
                        context.pop();
                        context.push('/tasks');
                      },
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF20C0E),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          '5',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    _buildDrawerItem(
                      'Reseñas',
                      Icons.rate_review_outlined,
                      itemTextColor,
                      itemHoverBg,
                      false,
                      onTap: () {
                        context.pop();
                        context.push('/my-reviews');
                      },
                      trailing: MyReviewsScreen.pendingReviewsCount > 0
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF20C0E),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${MyReviewsScreen.pendingReviewsCount}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            )
                          : null,
                    ),
                    _buildDrawerItem(
                      'Cupones',
                      Icons.confirmation_number,
                      itemTextColor,
                      itemHoverBg,
                      false,
                      onTap: () {
                        context.pop();
                        context.push('/coupons');
                      },
                    ),
                    _buildDrawerItem(
                      'Productos Favoritos',
                      Icons.favorite_rounded,
                      itemTextColor,
                      itemHoverBg,
                      false,
                      onTap: () {
                        context.pop();
                        context.push('/favorites');
                      },
                    ),
                    _buildDrawerItem(
                      'Proveedores Favoritos',
                      Icons.favorite,
                      itemTextColor,
                      itemHoverBg,
                      false,
                      onTap: () {
                        context.pop();
                        context.push('/favorite-providers');
                      },
                    ),
                  ] else ...[
                    // Opciones del Menú del Rol de Proveedor
                    _buildDrawerItem(
                      'Tareas',
                      Icons.assignment_outlined,
                      itemTextColor,
                      itemHoverBg,
                      false,
                      onTap: () {
                        context.pop();
                        context.push('/tasks');
                      },
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF20C0E),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          '5',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    _buildDrawerItem(
                      'Negociaciones',
                      Icons.handshake,
                      itemTextColor,
                      itemHoverBg,
                      false,
                      onTap: () {
                        context.pop();
                        context.push('/negotiations');
                      },
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF20C0E),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          '3',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    _buildDrawerItem(
                      'Reseñas',
                      Icons.rate_review_outlined,
                      itemTextColor,
                      itemHoverBg,
                      false,
                      onTap: () {
                        context.pop();
                        context.push('/my-reviews');
                      },
                      trailing: MyReviewsScreen.pendingReviewsCount > 0
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF20C0E),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${MyReviewsScreen.pendingReviewsCount}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            )
                          : null,
                    ),
                    _buildDrawerItem(
                      'Compradores',
                      Icons.person_search_rounded,
                      itemTextColor,
                      itemHoverBg,
                      false,
                      onTap: () {
                        context.pop();
                        context.push('/favorite-buyers');
                      },
                    ),
                    _buildDrawerItem(
                      'Gestión de Cupones',
                      Icons.confirmation_number_outlined,
                      itemTextColor,
                      itemHoverBg,
                      false,
                      onTap: () {
                        context.pop();
                        context.push('/coupons-manager');
                      },
                    ),
                    _buildDrawerItem(
                      'Gestor de Ofertas',
                      Icons.bolt,
                      itemTextColor,
                      itemHoverBg,
                      false,
                      onTap: () {
                        context.pop();
                        context.push('/flash-offers-manager');
                      },
                    ),
                    _buildDrawerItem(
                      'Gestion Producto',
                      Icons.inventory_2_outlined,
                      itemTextColor,
                      itemHoverBg,
                      false,
                      onTap: () {
                        context.pop();
                        context.push('/product-management');
                      },
                    ),
                    _buildDrawerItem(
                      'Dashboard',
                      Icons.dashboard,
                      itemTextColor,
                      itemHoverBg,
                      false,
                      onTap: () {
                        context.pop();
                        context.push('/dashboard');
                      },
                    ),
                    _buildDrawerItem(
                      'Reportes',
                      Icons.flag_outlined,
                      itemTextColor,
                      itemHoverBg,
                      false,
                      onTap: () {
                        context.pop();
                        context.push('/reports');
                      },
                      trailing: ValueListenableBuilder(
                        valueListenable: ReportsService.instance.reportsNotifier,
                        builder: (context, reports, _) {
                          final count = reports.where((r) => r.status == 'pending').length;
                          if (count == 0) return const SizedBox.shrink();
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF20C0E),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$count',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                  Divider(color: dividerColor, height: 32),
                  _buildDrawerItem(
                    'Configuración',
                    Icons.settings,
                    itemTextColor,
                    itemHoverBg,
                    false,
                    onTap: () {
                      context.pop(); // dismiss drawer
                      context.push('/settings');
                    },
                  ),
                  _buildDrawerItem(
                    'Políticas legales',
                    Icons.policy,
                    itemTextColor,
                    itemHoverBg,
                    false,
                    onTap: () {
                      context.pop(); // dismiss drawer
                      context.push('/legal-policies');
                    },
                  ),
                  _buildDrawerItem(
                    'Ayuda',
                    Icons.help,
                    itemTextColor,
                    itemHoverBg,
                    false,
                    onTap: () {
                      context.pop(); // dismiss drawer
                      context.push('/help');
                    },
                  ),
                  Divider(color: dividerColor, height: 32),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    leading: Icon(Icons.logout, color: logoutColor, size: 20),
                    title: Text(
                      'Cerrar sesión',
                      style: TextStyle(
                        color: logoutColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    onTap: () async {
                      await AuthService.instance.signOut();
                      if (!context.mounted) return;
                      context.go('/login');
                    },
                  ),
                ],
              ),
            ),

            // Footer
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SvgPicture.asset(
                    isDark
                        ? 'assets/images/logos/logo_m_blanco.svg'
                        : 'assets/images/logos/logo_m_color.svg',
                    width: 38,
                    height: 38,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'El Mercadito V.1.0.1',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: textHeaderColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'BY: Diaz Tecnologies',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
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
        ),
      ),
    );
  }

  Widget _buildDrawerItem(
    String title,
    IconData icon,
    Color textColor,
    Color bgSelectedColor,
    bool isSelected, {
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        selected: isSelected,
        selectedTileColor: bgSelectedColor,
        leading: Icon(icon, color: textColor, size: 20),
        title: Text(
          title,
          style: TextStyle(
            color: textColor,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
        trailing: trailing,
        onTap: onTap ?? () {},
      ),
    );
  }
}

class MarketTickerWidget extends StatefulWidget {
  final Color surfaceColor;
  final bool isDark;

  const MarketTickerWidget({
    super.key,
    required this.surfaceColor,
    required this.isDark,
  });

  @override
  State<MarketTickerWidget> createState() => _MarketTickerWidgetState();
}

class _MarketTickerWidgetState extends State<MarketTickerWidget> {
  late final ScrollController _scrollController;
  Timer? _timer;
  List<MarketTickerEntry> _entries = const [];

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _rebuildEntries();
    MarketPricesService.instance.snapshotNotifier.addListener(_onSnapshotChanged);
    if (!MarketPricesService.instance.getCachedSnapshot().meta.isRemote) {
      MarketPricesService.instance.refreshPrices();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startMarquee();
    });
  }

  void _onSnapshotChanged() {
    if (!mounted) return;
    setState(_rebuildEntries);
  }

  void _rebuildEntries() {
    _entries = MarketPricesService.instance.buildRandomDailyTickerEntries();
  }

  void _startMarquee() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 20), (timer) {
      if (mounted && _scrollController.hasClients && _entries.isNotEmpty) {
        _scrollController.jumpTo(_scrollController.offset + 1.0);
      }
    });
  }

  @override
  void dispose() {
    MarketPricesService.instance.snapshotNotifier.removeListener(_onSnapshotChanged);
    _timer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  String _formatTickerPrice(double price) {
    final fixed = price.toStringAsFixed(2);
    if (fixed.endsWith('.00')) {
      return 'RD\$${price.toStringAsFixed(0)}';
    }
    if (fixed.endsWith('0')) {
      return 'RD\$${price.toStringAsFixed(1)}';
    }
    return 'RD\$$fixed';
  }

  @override
  Widget build(BuildContext context) {
    if (_entries.isEmpty) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      height: 106,
      child: NotificationListener<ScrollNotification>(
        onNotification: (ScrollNotification notification) {
          if (notification is ScrollStartNotification &&
              notification.dragDetails != null) {
            _timer?.cancel();
          } else if (notification is ScrollEndNotification) {
            _startMarquee();
          }
          return false;
        },
        child: ListView.builder(
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          itemBuilder: (context, index) {
            final entry = _entries[index % _entries.length];
            final isUp = entry.variationPct > 0;
            final isDown = entry.variationPct < 0;
            final changeColor = isUp
                ? (widget.isDark ? const Color(0xFF34D399) : Colors.green)
                : (isDown
                    ? (widget.isDark ? const Color(0xFFEF4444) : Colors.red)
                    : (widget.isDark
                        ? const Color(0xFF9CA3AF)
                        : const Color(0xFF697177)));
            final changePrefix = isUp ? '+' : '';
            final changeLabel =
                '$changePrefix${entry.variationPct.toStringAsFixed(1)}%';
            final modeColor = entry.isWholesale
                ? (widget.isDark
                    ? const Color(0xFF7DD3FC)
                    : const Color(0xFF0369A1))
                : (widget.isDark
                    ? const Color(0xFF34D399)
                    : const Color(0xFF016042));

            return GestureDetector(
              onTap: () {
                if (GoRouter.maybeOf(context) != null) {
                  context.push(
                    '/market-price-detail',
                    extra: {
                      'item': entry.itemMap,
                      'product': entry.productMap,
                      'isWholesale': entry.isWholesale,
                    },
                  );
                }
              },
              child: Container(
                width: 210,
                margin: const EdgeInsets.only(left: 16, right: 0),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: widget.isDark
                      ? const Color(0xFF14181F)
                      : widget.surfaceColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: widget.isDark
                        ? const Color(0xFF262D38)
                        : Colors.grey[200]!,
                    width: 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Expanded(
                          child: Text(
                            entry.productName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: widget.isDark
                                  ? const Color(0xFFF3F4F6)
                                  : Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          entry.saleModeLabel,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            color: modeColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      entry.marketName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: widget.isDark
                            ? const Color(0xFF9CA3AF)
                            : Colors.grey[600],
                        letterSpacing: 0.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            _formatTickerPrice(entry.price),
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                              color: widget.isDark
                                  ? const Color(0xFFF3F4F6)
                                  : Colors.black,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            entry.unit.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: widget.isDark
                                  ? const Color(0xFF9CA3AF)
                                  : Colors.grey[700],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          isUp
                              ? Icons.trending_up
                              : (isDown
                                  ? Icons.trending_down
                                  : Icons.horizontal_rule),
                          size: 12,
                          color: changeColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          changeLabel,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: changeColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
