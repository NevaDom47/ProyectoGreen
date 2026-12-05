import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../models/market_news_model.dart';
import '../models/market_price_model.dart';
import '../services/market_news_service.dart';
import '../services/market_prices_service.dart';
import '../services/tutorial_service.dart';

enum MarketPricesState { normal, loading, noConnection, empty }

class MarketAnalysisScreen extends StatefulWidget {
  const MarketAnalysisScreen({super.key});

  static final GlobalKey tutorialTabsKey = GlobalKey();
  static final GlobalKey tutorialModeSwitchKey = GlobalKey();
  static final GlobalKey tutorialPricesListKey = GlobalKey();

  /// Permite iniciar o reiniciar el tutorial interactivo de Análisis de Mercado
  static void startTutorial(BuildContext context, {bool force = true}) {
    TutorialService().showMarketAnalysisTutorial(
      context,
      tabsKey: tutorialTabsKey,
      modeSwitchKey: tutorialModeSwitchKey,
      pricesListKey: tutorialPricesListKey,
      force: force,
    );
  }

  @override
  State<MarketAnalysisScreen> createState() => _MarketAnalysisScreenState();
}

class _MarketAnalysisScreenState extends State<MarketAnalysisScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  MarketPricesState _currentState = MarketPricesState.normal;
  bool _isWholesale = false; // false = Al Detalle (Minorista), true = Al por Mayor (Mayorista)
  String _selectedCategory = 'Todos';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _expandedProducts = {'arroz'}; // Expanded by default for first item

  // --- Estado de Noticias ---
  String _selectedNewsCategory = 'Todas';
  String _newsSearchQuery = '';
  final TextEditingController _newsSearchController = TextEditingController();

  late MarketPriceSnapshot _snapshot;
  Timer? _tutorialTimer;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _snapshot = MarketPricesService.instance.getCachedSnapshot();
    _currentState = MarketPricesState.loading;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tutorialTimer?.cancel();
      _tutorialTimer = Timer(const Duration(milliseconds: 600), () {
        if (!mounted) return;
        MarketAnalysisScreen.startTutorial(context, force: false);
      });
    });
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    await Future.delayed(const Duration(milliseconds: 350));
    final refreshedPrices = await MarketPricesService.instance.refreshPrices();
    await MarketNewsService.instance.refreshNews();
    if (mounted) {
      setState(() {
        _snapshot = refreshedPrices;
        _currentState = MarketPricesState.normal;
      });
    }
  }

  Future<void> _handleManualRefresh() async {
    final latestPrices = await MarketPricesService.instance.refreshPrices();
    await MarketNewsService.instance.refreshNews();
    if (mounted) {
      setState(() {
        _snapshot = latestPrices;
        _currentState = MarketPricesState.normal;
      });
    }
  }

  @override
  void dispose() {
    _tutorialTimer?.cancel();
    _tabController.dispose();
    _searchController.dispose();
    _newsSearchController.dispose();
    super.dispose();
  }

  IconData _iconForKey(String key) {
    switch (key) {
      case 'grain':
        return Icons.grain;
      case 'grass':
        return Icons.grass;
      case 'nature':
        return Icons.nature;
      case 'spa':
        return Icons.spa;
      case 'local_florist':
        return Icons.local_florist;
      case 'energy_savings_leaf':
        return Icons.energy_savings_leaf;
      case 'set_meal':
        return Icons.set_meal;
      case 'egg':
        return Icons.egg_outlined;
      default:
        return Icons.eco;
    }
  }

  List<String> get _availableCategories {
    final cats = <String>{'Todos'};
    for (final g in _snapshot.groups) {
      cats.add(g.category);
    }
    return cats.toList();
  }

  List<MarketPriceGroup> get _filteredGroups {
    final q = _searchQuery.trim().toLowerCase();
    return _snapshot.groups.where((group) {
      final matchesCategory =
          _selectedCategory == 'Todos' || group.category == _selectedCategory;
      final matchesQuery = q.isEmpty ||
          group.name.toLowerCase().contains(q) ||
          group.variants.any(
            (v) =>
                v.name.toLowerCase().contains(q) ||
                v.code.toLowerCase().contains(q),
          );
      return matchesCategory && matchesQuery;
    }).toList();
  }

  String _formatRdCurrency(double value) {
    final fixed = value.toStringAsFixed(2);
    final parts = fixed.split('.');
    final intPart = parts[0];
    final buf = StringBuffer();
    for (int i = 0; i < intPart.length; i++) {
      final posFromEnd = intPart.length - i;
      if (i > 0 && posFromEnd % 3 == 0) {
        buf.write(',');
      }
      buf.write(intPart[i]);
    }
    return 'RD\$ ${buf.toString()}.${parts[1]}';
  }

  String _formatReportDateBadge(String rawDate) {
    final parsed = DateTime.tryParse(rawDate);
    if (parsed == null) return rawDate;
    const months = [
      'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
      'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic',
    ];
    return '${parsed.day} ${months[parsed.month - 1]} ${parsed.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Material 3 / Emerald Harvest Color Palette
    final bgColor = isDark ? const Color(0xFF0F1C18) : const Color(0xFFF6F8F7);
    final primaryColor = isDark ? const Color(0xFF80C652) : const Color(0xFF016042);
    final primaryContainer = isDark ? const Color(0xFF2D402A) : const Color(0xFF016042);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: 8.0),
          child: IconButton(
            icon: Icon(Icons.arrow_back, color: primaryColor),
            onPressed: () => context.pop(),
          ),
        ),
        title: Text(
          'Análisis de Mercado',
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.manrope(
            fontWeight: FontWeight.bold,
            fontSize: 20,
            color: isDark ? Colors.white : const Color(0xFF121C28),
          ),
        ),
        actions: [
          // Demo State Switcher Menu to easily test all 4 designs/states requested
          PopupMenuButton<MarketPricesState>(
            icon: Icon(Icons.tune, color: primaryColor),
            tooltip: 'Cambiar Estado de Vista',
            onSelected: (MarketPricesState state) {
              setState(() {
                _currentState = state;
              });
            },
            itemBuilder: (BuildContext context) => [
              const PopupMenuItem(
                value: MarketPricesState.normal,
                child: Row(
                  children: [
                    Icon(Icons.check_circle_outline, color: Colors.green, size: 20),
                    SizedBox(width: 8),
                    Text('Estado Normal'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: MarketPricesState.loading,
                child: Row(
                  children: [
                    Icon(Icons.hourglass_top, color: Colors.amber, size: 20),
                    SizedBox(width: 8),
                    Text('Estado Cargando'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: MarketPricesState.noConnection,
                child: Row(
                  children: [
                    Icon(Icons.wifi_off, color: Colors.red, size: 20),
                    SizedBox(width: 8),
                    Text('Estado Sin Conexión'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: MarketPricesState.empty,
                child: Row(
                  children: [
                    Icon(Icons.search_off, color: Colors.grey, size: 20),
                    SizedBox(width: 8),
                    Text('Estado Vacío (No Encontrado)'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Column(
            children: [
              TabBar(
                key: MarketAnalysisScreen.tutorialTabsKey,
                controller: _tabController,
                labelColor: primaryColor,
                unselectedLabelColor: isDark ? Colors.grey[400] : const Color(0xFF6F7973),
                indicatorColor: primaryColor,
                indicatorWeight: 3,
                labelStyle: GoogleFonts.manrope(fontWeight: FontWeight.bold, fontSize: 14),
                unselectedLabelStyle: GoogleFonts.manrope(fontWeight: FontWeight.w600, fontSize: 14),
                tabs: const [
                  Tab(text: 'Precios'),
                  Tab(text: 'Noticias'),
                ],
              ),
              Divider(height: 1, color: primaryColor.withValues(alpha: 0.1)),
            ],
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPricesTab(isDark, primaryColor, primaryContainer),
          _buildNoticiasTab(isDark, primaryColor),
        ],
      ),
    );
  }

  Widget _buildPricesTab(bool isDark, Color primaryColor, Color primaryContainer) {
    final surfaceVariant = isDark ? const Color(0xFF27313E) : const Color(0xFFCCDFD9);
    final surfaceContainerLowest = isDark ? const Color(0xFF192420) : Colors.white;
    final surfaceContainerHigh = isDark ? const Color(0xFF23322B) : const Color(0xFFF1F4F0);
    final onSurface = isDark ? const Color(0xFFEAF1FF) : const Color(0xFF121C28);
    final onSurfaceVariant = isDark ? const Color(0xFFA3A3A3) : const Color(0xFF737373);

    final filtered = _filteredGroups;
    final effectiveState = (_currentState == MarketPricesState.normal && filtered.isEmpty)
        ? MarketPricesState.empty
        : _currentState;

    return RefreshIndicator(
      color: primaryColor,
      onRefresh: _handleManualRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Section
            Text(
              'Precios de Mercado',
              style: GoogleFonts.manrope(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: primaryColor,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Consulta las tarifas oficiales y variaciones interdiarias vigentes.',
              style: GoogleFonts.inter(
                fontSize: 14,
                color: onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),

            // Official Source Metadata Banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF142822) : const Color(0xFFE8F2ED),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? const Color(0xFF1F3D33) : const Color(0xFFCCDFD9),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.verified_outlined, size: 15, color: primaryColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_snapshot.meta.sourceName} • Boletín ${_formatReportDateBadge(_snapshot.meta.reportDate)} • US\$1 = RD\$ ${_snapshot.meta.usdExchangeRate.toStringAsFixed(2)}',
                      style: GoogleFonts.manrope(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? const Color(0xFFD1FAE5) : const Color(0xFF016042),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Search Bar
            Opacity(
              opacity: effectiveState == MarketPricesState.loading ? 0.5 : 1.0,
              child: Container(
                decoration: BoxDecoration(
                  color: surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: surfaceVariant),
                ),
                child: TextField(
                  controller: _searchController,
                  enabled: effectiveState != MarketPricesState.loading,
                  onChanged: (value) {
                    setState(() {
                      _searchQuery = value;
                    });
                  },
                  style: GoogleFonts.inter(fontSize: 14, color: onSurface),
                  decoration: InputDecoration(
                    hintText: 'Buscar productos...',
                    hintStyle: GoogleFonts.inter(color: onSurfaceVariant, fontSize: 14),
                    prefixIcon: Icon(Icons.search, color: onSurfaceVariant, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: Icon(Icons.clear, size: 18, color: onSurfaceVariant),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {
                                _searchQuery = '';
                              });
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Price Type Switcher (Segmented Control: Al Detalle vs Al por Mayor)
            Opacity(
              opacity: effectiveState == MarketPricesState.loading ? 0.5 : 1.0,
              child: KeyedSubtree(
                key: MarketAnalysisScreen.tutorialModeSwitchKey,
                child: Column(
                  children: [
                    _buildPriceTypeSegmentedControl(
                      isDark,
                      primaryColor,
                      primaryContainer,
                      surfaceContainerHigh,
                      onSurfaceVariant,
                      surfaceContainerLowest,
                      surfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          _isWholesale ? Icons.inventory_2_outlined : Icons.shopping_bag_outlined,
                          size: 14,
                          color: primaryColor,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _isWholesale
                                ? 'Precios mayoristas por empaque oficial (Mercado Nuevo)'
                                : 'Precios promedio al detalle (Mercados centrales y Supermercados)',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Category Chips
            Opacity(
              opacity: effectiveState == MarketPricesState.loading ? 0.5 : 1.0,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _availableCategories.map((cat) {
                    final isSelected = _selectedCategory == cat;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: ChoiceChip(
                        label: Text(
                          cat,
                          style: GoogleFonts.manrope(
                            fontSize: 12.5,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                            color: isSelected
                                ? (isDark ? const Color(0xFF80C652) : const Color(0xFFFFFFFF))
                                : (isDark ? const Color(0xFFAAB7B0) : const Color(0xFF737373)),
                          ),
                        ),
                        selected: isSelected,
                        selectedColor: isDark ? const Color(0xFF2D402A) : const Color(0xFF016042),
                        backgroundColor: isDark ? const Color(0xFF16251F) : const Color(0xFFF1F4F0),
                        showCheckmark: false,
                        side: BorderSide(
                          color: isSelected
                              ? (isDark ? const Color(0xFF80C652).withValues(alpha: 0.5) : const Color(0xFF016042))
                              : (isDark ? const Color(0xFF233E33) : const Color(0xFFCCDFD9)),
                          width: 1,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        onSelected: effectiveState == MarketPricesState.loading
                            ? null
                            : (selected) {
                                if (selected) {
                                  setState(() {
                                    _selectedCategory = cat;
                                  });
                                }
                              },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Dynamic State Body
            KeyedSubtree(
              key: MarketAnalysisScreen.tutorialPricesListKey,
              child: switch (effectiveState) {
                MarketPricesState.normal => _buildProductList(filtered, isDark, primaryColor, surfaceContainerLowest, surfaceVariant, onSurface, onSurfaceVariant),
                MarketPricesState.loading => _buildLoadingSkeleton(isDark, surfaceContainerLowest, surfaceVariant, primaryContainer),
                MarketPricesState.noConnection => _buildNoConnectionState(primaryColor, onSurface, onSurfaceVariant),
                MarketPricesState.empty => _buildEmptyState(primaryColor, onSurface, onSurfaceVariant),
              },
            ),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildPriceTypeSegmentedControl(
    bool isDark,
    Color primaryColor,
    Color primaryContainer,
    Color surfaceContainerHigh,
    Color onSurfaceVariant,
    Color surfaceContainerLowest,
    Color surfaceVariant,
  ) {
    final containerBg = isDark ? const Color(0xFF16251F) : const Color(0xFFF1F4F0);
    final containerBorder = isDark ? const Color(0xFF233E33) : const Color(0xFFCCDFD9);
    final selectedBg = isDark ? const Color(0xFF047857) : const Color(0xFF016042);
    final unselectedColor = isDark ? const Color(0xFFA3A3A3) : const Color(0xFF737373);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: containerBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: containerBorder, width: 1),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () {
                if (_isWholesale) {
                  setState(() {
                    _isWholesale = false;
                  });
                }
              },
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: !_isWholesale ? selectedBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: !_isWholesale
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : [],
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.shopping_bag_outlined,
                      size: 18,
                      color: !_isWholesale ? Colors.white : unselectedColor,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Al Detalle',
                      style: GoogleFonts.manrope(
                        fontWeight: !_isWholesale ? FontWeight.bold : FontWeight.w600,
                        fontSize: 14,
                        color: !_isWholesale ? Colors.white : unselectedColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () {
                if (!_isWholesale) {
                  setState(() {
                    _isWholesale = true;
                  });
                }
              },
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _isWholesale ? selectedBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: _isWholesale
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : [],
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      size: 18,
                      color: _isWholesale ? Colors.white : unselectedColor,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Al por Mayor',
                      style: GoogleFonts.manrope(
                        fontWeight: _isWholesale ? FontWeight.bold : FontWeight.w600,
                        fontSize: 14,
                        color: _isWholesale ? Colors.white : unselectedColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- 1. SUCCESS / NORMAL PRODUCT LIST ---
  Widget _buildProductList(
    List<MarketPriceGroup> groups,
    bool isDark,
    Color primaryColor,
    Color surfaceContainerLowest,
    Color surfaceVariant,
    Color onSurface,
    Color onSurfaceVariant,
  ) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: groups.length,
      separatorBuilder: (context, index) => const SizedBox(height: 16),
      itemBuilder: (context, index) {
        final group = groups[index];
        final productId = group.id;
        final isExpanded = _expandedProducts.contains(productId);
        final variants = group.variants;
        final groupAvg = group.averageForChannel(isWholesale: _isWholesale) ?? 0.0;
        final groupUnit = group.primaryUnit(isWholesale: _isWholesale);
        final iconData = _iconForKey(group.iconKey);

        return Container(
          decoration: BoxDecoration(
            color: surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: surfaceVariant),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              // Header Card Toggle
              InkWell(
                onTap: () {
                  setState(() {
                    if (isExpanded) {
                      _expandedProducts.remove(productId);
                    } else {
                      _expandedProducts.add(productId);
                    }
                  });
                },
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      // Product Image or Icon Fallback
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF2D402A) : primaryColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: group.imageUrl != null
                              ? Image.network(
                                  group.imageUrl!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) => Icon(
                                    iconData,
                                    color: isDark ? const Color(0xFF80C652) : primaryColor,
                                  ),
                                )
                              : Icon(
                                  iconData,
                                  color: isDark ? const Color(0xFF80C652) : primaryColor,
                                ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      // Name & Avg Price
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              group.name,
                              style: GoogleFonts.manrope(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: onSurface,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _isWholesale
                                  ? 'Prom. Mayorista ${_formatRdCurrency(groupAvg)} / $groupUnit'
                                  : 'Prom. Detalle ${_formatRdCurrency(groupAvg)} / $groupUnit',
                              style: GoogleFonts.inter(
                                fontSize: 13.5,
                                color: onSurfaceVariant,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        isExpanded ? Icons.expand_less : Icons.expand_more,
                        color: onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),

              // Expanded Sub-items
              if (isExpanded)
                Container(
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF141F1B) : const Color(0xFFF8F9FF),
                    border: Border(top: BorderSide(color: surfaceVariant)),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Column(
                    children: variants.map<Widget>((variant) {
                      final double trend =
                          variant.displayVariationPct(isWholesale: _isWholesale);
                      final double displayPrice =
                          variant.displayAvgPrice(isWholesale: _isWholesale) ??
                              0.0;
                      final String displayUnit =
                          variant.displayUnit(isWholesale: _isWholesale);
                      final isPositive = trend > 0;
                      final isNegative = trend < 0;
                      final trendColor = isPositive
                          ? const Color(0xFF16A34A)
                          : (isNegative ? const Color(0xFFBA1A1A) : onSurfaceVariant);

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    variant.name,
                                    style: GoogleFonts.inter(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600,
                                      color: onSurface,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Text(
                                        variant.code,
                                        style: GoogleFonts.jetBrainsMono(
                                          fontSize: 11.5,
                                          color: onSurfaceVariant,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(width: 8),
                                      Builder(
                                         builder: (context) {
                                           final String salesMode = variant.salesMode;
                                           final bool isRetailOnly = salesMode == 'retail_only';
                                           final bool isWholesaleOnly = salesMode == 'wholesale_only';

                                           final String badgeText = isRetailOnly
                                               ? 'SOLO DETALLE'
                                               : (isWholesaleOnly ? 'SOLO MAYOR' : (_isWholesale ? 'MAYOR' : 'DETALLE'));

                                           final Color badgeBg = isRetailOnly
                                               ? (isDark ? const Color(0xFF064E3B).withValues(alpha: 0.35) : const Color(0xFFECFDF5))
                                               : (isWholesaleOnly
                                                   ? (isDark ? const Color(0xFF075985).withValues(alpha: 0.35) : const Color(0xFFF0F9FF))
                                                   : (_isWholesale
                                                       ? (isDark ? const Color(0xFF00415F) : const Color(0xFFE0F2FE))
                                                       : (isDark ? const Color(0xFF065F46) : const Color(0xFFDCFCE7))));

                                           final Color badgeTextColor = isRetailOnly
                                               ? (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857))
                                               : (isWholesaleOnly
                                                   ? (isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1))
                                                   : (_isWholesale
                                                       ? (isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1))
                                                       : (isDark ? const Color(0xFF8BD6B6) : const Color(0xFF15803D))));

                                           return Container(
                                             padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                             decoration: BoxDecoration(
                                               color: badgeBg,
                                               borderRadius: BorderRadius.circular(4),
                                               border: (isRetailOnly || isWholesaleOnly)
                                                   ? Border.all(
                                                       color: isRetailOnly
                                                           ? (isDark ? const Color(0xFF059669).withValues(alpha: 0.4) : const Color(0xFFA7F3D0))
                                                           : (isDark ? const Color(0xFF0284C7).withValues(alpha: 0.4) : const Color(0xFFBAE6FD)),
                                                       width: 0.8,
                                                     )
                                                   : null,
                                             ),
                                             child: Text(
                                               badgeText,
                                               style: GoogleFonts.jetBrainsMono(
                                                 fontSize: 9,
                                                 fontWeight: FontWeight.bold,
                                                 color: badgeTextColor,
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
                            const SizedBox(width: 8),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    RichText(
                                      text: TextSpan(
                                        style: GoogleFonts.manrope(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: primaryColor,
                                        ),
                                        children: [
                                          TextSpan(text: _formatRdCurrency(displayPrice)),
                                          TextSpan(
                                            text: '/$displayUnit',
                                            style: GoogleFonts.inter(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.normal,
                                              color: onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        Icon(
                                          isPositive
                                              ? Icons.trending_up
                                              : (isNegative ? Icons.trending_down : Icons.horizontal_rule),
                                          size: 14,
                                          color: trendColor,
                                        ),
                                        const SizedBox(width: 2),
                                        Text(
                                          '${isPositive ? '+' : ''}${trend.toStringAsFixed(1)}%',
                                          style: GoogleFonts.jetBrainsMono(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: trendColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: const Icon(Icons.storefront, size: 20),
                                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                                  padding: EdgeInsets.zero,
                                  style: IconButton.styleFrom(
                                    backgroundColor: isDark
                                        ? const Color(0xFF2D402A)
                                        : const Color(0xFFDFE9FA),
                                    foregroundColor: isDark ? const Color(0xFF80C652) : primaryColor,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: () {
                                    context.push(
                                      '/market-price-detail',
                                      extra: {
                                        'item': variant.toUiItemMap(
                                          isWholesale: _isWholesale,
                                        ),
                                        'product': group.toUiProductMap(
                                          isWholesale: _isWholesale,
                                        ),
                                        'isWholesale': _isWholesale,
                                      },
                                    );
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  // --- 2. LOADING STATE (SKELETON) ---
  Widget _buildLoadingSkeleton(bool isDark, Color surfaceContainerLowest, Color surfaceVariant, Color primaryContainer) {
    return Column(
      children: [
        // Skeleton Card 1 (Expanded Style)
        Container(
          decoration: BoxDecoration(
            color: surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: surfaceVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: primaryContainer.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 100,
                            height: 18,
                            decoration: BoxDecoration(
                              color: primaryContainer.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            width: 140,
                            height: 14,
                            decoration: BoxDecoration(
                              color: primaryContainer.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: primaryContainer.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF141F1B) : const Color(0xFFF8F9FF),
                  border: Border(top: BorderSide(color: surfaceVariant)),
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: List.generate(2, (index) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 110,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: primaryContainer.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                width: 60,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: primaryContainer.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 60,
                              height: 20,
                              decoration: BoxDecoration(
                                color: primaryContainer.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: primaryContainer.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Skeleton Card 2 (Collapsed Style)
        Container(
          padding: const EdgeInsets.all(16.0),
          decoration: BoxDecoration(
            color: surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: surfaceVariant),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: primaryContainer.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 90,
                      height: 18,
                      decoration: BoxDecoration(
                        color: primaryContainer.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: 120,
                      height: 14,
                      decoration: BoxDecoration(
                        color: primaryContainer.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: primaryContainer.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // --- 3. NO CONNECTION STATE ---
  Widget _buildNoConnectionState(Color primaryColor, Color onSurface, Color onSurfaceVariant) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: const BoxDecoration(
              color: Color(0xFFFFDAD6), // error-container
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.signal_wifi_off_rounded,
              size: 48,
              color: Color(0xFFBA1A1A), // error
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Error de conexión',
            style: GoogleFonts.manrope(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: onSurface,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'No pudimos sincronizar los precios en vivo. Por favor, verifica tu conexión a internet.',
            style: GoogleFonts.inter(
              fontSize: 14,
              color: onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _currentState = MarketPricesState.loading;
              });
              Future.delayed(const Duration(seconds: 1), () {
                if (mounted) {
                  setState(() {
                    _currentState = MarketPricesState.normal;
                  });
                }
              });
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              elevation: 0,
            ),
            child: Text(
              'Intentar de nuevo',
              style: GoogleFonts.jetBrainsMono(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- 4. EMPTY / NOT FOUND STATE ---
  Widget _buildEmptyState(Color primaryColor, Color onSurface, Color onSurfaceVariant) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.energy_savings_leaf,
              size: 48,
              color: primaryColor,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'No hay datos disponibles',
            style: GoogleFonts.manrope(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: onSurface,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            _searchQuery.isNotEmpty
                ? 'No se encontraron productos que coincidan con "$_searchQuery".'
                : 'No se encontraron variaciones de precios para esta categoría en este momento.',
            style: GoogleFonts.inter(
              fontSize: 14,
              color: onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () {
              _searchController.clear();
              setState(() {
                _searchQuery = '';
                _selectedCategory = 'Todos';
                _currentState = MarketPricesState.normal;
              });
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              elevation: 0,
            ),
            child: Text(
              'Reintentar',
              style: GoogleFonts.jetBrainsMono(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- NOTICIAS TAB ---
  Widget _buildNoticiasTab(bool isDark, Color primaryColor) {
    final newsList = MarketNewsService.instance.searchNews(
      _newsSearchQuery,
      category: _selectedNewsCategory,
    );

    final cardBg = isDark ? const Color(0xFF162D25) : Colors.white;
    final cardBorder = isDark ? const Color(0xFF224438) : const Color(0xFFE2E8F0);

    return RefreshIndicator(
      color: primaryColor,
      onRefresh: _handleManualRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Buscador de Noticias
            _buildNewsSearchBar(isDark, primaryColor),

            const SizedBox(height: 14),

            // 2. Filtros por Categoría
            _buildNewsCategoryFilters(isDark, primaryColor),

            const SizedBox(height: 18),

            // 3. Conteo de Noticias y Estado
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Noticias del Sector (${newsList.length})',
                  style: GoogleFonts.manrope(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                if (_selectedNewsCategory != 'Todas' || _newsSearchQuery.isNotEmpty)
                  InkWell(
                    onTap: () {
                      setState(() {
                        _selectedNewsCategory = 'Todas';
                        _newsSearchQuery = '';
                        _newsSearchController.clear();
                      });
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Text(
                        'Restablecer',
                        style: GoogleFonts.manrope(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: primaryColor,
                        ),
                      ),
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 12),

            // 4. Lista de Noticias
            if (newsList.isEmpty)
              _buildEmptyNewsState(isDark, primaryColor)
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: newsList.length,
                separatorBuilder: (context, index) => const SizedBox(height: 16),
                itemBuilder: (context, index) {
                  return _buildNewsCard(context, newsList[index], isDark, primaryColor, cardBg, cardBorder);
                },
              ),

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  // --- BUSCADOR DE NOTICIAS ---
  Widget _buildNewsSearchBar(bool isDark, Color primaryColor) {
    final searchBg = isDark ? const Color(0xFF162D25) : Colors.white;
    final searchBorder = isDark ? const Color(0xFF224438) : const Color(0xFFE2E8F0);

    return Container(
      decoration: BoxDecoration(
        color: searchBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: searchBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        controller: _newsSearchController,
        style: GoogleFonts.manrope(
          fontSize: 13.5,
          color: isDark ? Colors.white : const Color(0xFF0F172A),
        ),
        onChanged: (val) {
          setState(() {
            _newsSearchQuery = val;
          });
        },
        decoration: InputDecoration(
          hintText: 'Buscar por cultivo, fuente o mercado...',
          hintStyle: GoogleFonts.manrope(
            fontSize: 13,
            color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: primaryColor,
            size: 22,
          ),
          suffixIcon: _newsSearchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear_rounded, size: 18),
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  onPressed: () {
                    _newsSearchController.clear();
                    setState(() {
                      _newsSearchQuery = '';
                    });
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        ),
      ),
    );
  }

  // --- FILTROS HORIZONTALES DE CATEGORÍAS ---
  Widget _buildNewsCategoryFilters(bool isDark, Color primaryColor) {
    final categories = ['Todas', 'Frutas', 'Vegetales', 'Granos', 'Pecuarios', 'Comercialización', 'Clima'];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: categories.map((cat) {
          final isSelected = _selectedNewsCategory == cat;
          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedNewsCategory = cat;
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected
                    ? (isDark ? const Color(0xFF047857) : const Color(0xFF016042))
                    : (isDark ? const Color(0xFF16251F) : const Color(0xFFF1F4F0)),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected
                      ? (isDark ? const Color(0xFF047857) : const Color(0xFF016042))
                      : (isDark ? const Color(0xFF233E33) : const Color(0xFFCCDFD9)),
                  width: 1,
                ),
              ),
              child: Text(
                cat,
                style: GoogleFonts.manrope(
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  color: isSelected
                      ? Colors.white
                      : (isDark ? const Color(0xFFA3A3A3) : const Color(0xFF737373)),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // --- TARJETA DE NOTICIA ---
  Widget _buildNewsCard(
    BuildContext context,
    MarketNewsItem item,
    bool isDark,
    Color primaryColor,
    Color cardBg,
    Color cardBorder,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cardBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Imagen destacada de la noticia
          ClipRRect(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
            child: SizedBox(
              height: 150,
              width: double.infinity,
              child: CachedNetworkImage(
                imageUrl: item.imageUrl,
                fit: BoxFit.cover,
                placeholder: (context, url) => Container(
                  color: isDark ? const Color(0xFF1C382C) : const Color(0xFFF1F5F9),
                  child: Center(
                    child: Icon(
                      Icons.image_outlined,
                      size: 32,
                      color: primaryColor.withValues(alpha: 0.3),
                    ),
                  ),
                ),
                errorWidget: (context, url, error) => Container(
                  color: isDark ? const Color(0xFF1C382C) : const Color(0xFFF1F5F9),
                  child: Center(
                    child: Icon(
                      Icons.agriculture_rounded,
                      size: 40,
                      color: primaryColor.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Fila de Badges: Categoría + Medio Fuente Oficial
                Row(
                  children: [
                    // Badge Categoría
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E382E) : const Color(0xFFE9F1EC),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        item.category,
                        style: GoogleFonts.manrope(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: primaryColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Badge Medio Fuente Oficial
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1F2D27) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isDark ? const Color(0xFF2A3D34) : const Color(0xFFE2E8F0),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.public_rounded, size: 12, color: primaryColor),
                          const SizedBox(width: 4),
                          Text(
                            item.sourceName,
                            style: GoogleFonts.manrope(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: primaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const Spacer(),

                    // Tiempo de lectura
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.access_time_rounded,
                          size: 13,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${item.readTimeMinutes} min',
                          style: GoogleFonts.manrope(
                            fontSize: 11,
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // Título de la noticia
                Text(
                  item.title,
                  style: GoogleFonts.manrope(
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                    height: 1.3,
                  ),
                ),

                const SizedBox(height: 6),

                // Fuente y fecha
                Row(
                  children: [
                    Icon(
                      Icons.newspaper_rounded,
                      size: 14,
                      color: primaryColor,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      item.sourceName,
                      style: GoogleFonts.manrope(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: primaryColor,
                      ),
                    ),
                    Text(
                      ' • ${item.publishedAt}',
                      style: GoogleFonts.manrope(
                        fontSize: 11.5,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Resumen breve
                Text(
                  item.summary,
                  style: GoogleFonts.manrope(
                    fontSize: 12.5,
                    height: 1.45,
                    color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                  ),
                ),

                const SizedBox(height: 12),

                // Chips de productos relacionados
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: item.relatedProducts.map((prod) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E382E) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '#$prod',
                        style: GoogleFonts.manrope(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        ),
                      ),
                    );
                  }).toList(),
                ),

                const SizedBox(height: 14),

                // Botón de acción: Enlace a fuente original
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      MarketNewsService.instance.launchSourceUrl(context, item.sourceUrl);
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 15),
                    label: Text(
                      'Leer fuente original',
                      style: GoogleFonts.manrope(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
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

  // --- ESTADO VACÍO DE NOTICIAS ---
  Widget _buildEmptyNewsState(bool isDark, Color primaryColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.newspaper_rounded,
              size: 42,
              color: primaryColor,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No se encontraron noticias',
            style: GoogleFonts.manrope(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Intenta buscar con otros términos o selecciona otra categoría.',
            textAlign: TextAlign.center,
            style: GoogleFonts.manrope(
              fontSize: 12.5,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _selectedNewsCategory = 'Todas';
                _newsSearchQuery = '';
                _newsSearchController.clear();
              });
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            ),
            child: Text(
              'Ver todas las noticias',
              style: GoogleFonts.manrope(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

}
