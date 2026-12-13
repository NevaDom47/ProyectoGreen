import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/market_prices_service.dart';

// ============================================================
// Enums
// ============================================================
enum _RangeFilter { week, month, day }

enum _EntryType { lowest, stable, high, highest }

// ============================================================
// Interactive Animated Chart Painter
// ============================================================
class _ChartPainter extends CustomPainter {
  final List<double> values;
  final double progress;
  final double? touchXNorm;
  final Color lineColor;
  final bool isDark;

  const _ChartPainter({
    required this.values,
    required this.progress,
    this.touchXNorm,
    required this.lineColor,
    this.isDark = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;

    final minV = values.reduce(math.min);
    final maxV = values.reduce(math.max);
    final vRange = (maxV - minV) == 0 ? 1.0 : maxV - minV;
    final displayMin = minV - vRange * 0.18;
    final displayMax = maxV + vRange * 0.18;
    final displayRange = displayMax - displayMin;
    final n = values.length;
    final stepX = size.width / (n - 1);

    Offset pt(int i) {
      final x = i * stepX;
      final y = (1.0 - (values[i] - displayMin) / displayRange) * size.height;
      return Offset(x, y);
    }

    // --- Build paths ---
    final linePath = Path();
    final areaPath = Path();
    linePath.moveTo(pt(0).dx, pt(0).dy);
    areaPath.moveTo(pt(0).dx, size.height);
    areaPath.lineTo(pt(0).dx, pt(0).dy);
    for (int i = 0; i < n - 1; i++) {
      final p0 = pt(i);
      final p1 = pt(i + 1);
      final cpX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(cpX, p0.dy, cpX, p1.dy, p1.dx, p1.dy);
      areaPath.cubicTo(cpX, p0.dy, cpX, p1.dy, p1.dx, p1.dy);
    }
    areaPath.lineTo(pt(n - 1).dx, size.height);
    areaPath.close();

    // --- Grid lines ---
    final gridPaint = Paint()
      ..color = isDark ? const Color(0xFF2A3D34) : const Color(0xFFE5EEFF)
      ..strokeWidth = 1;
    for (int i = 1; i <= 4; i++) {
      final y = size.height * i / 5;
      // Dashed line
      double x = 0;
      while (x < size.width) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 6, size.width), y),
          gridPaint,
        );
        x += 10;
      }
    }

    // --- Clip for draw animation ---
    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(0, -100, size.width * progress, size.height + 200),
    );

    // Area gradient
    final areaGrad = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        lineColor.withValues(alpha: 0.28),
        lineColor.withValues(alpha: 0.0),
      ],
    );
    canvas.drawPath(
      areaPath,
      Paint()
        ..shader = areaGrad.createShader(
          Rect.fromLTWH(0, 0, size.width, size.height),
        ),
    );

    // Line
    canvas.drawPath(
      linePath,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2.8
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    canvas.restore();

    // --- Data points (within progress) ---
    for (int i = 0; i < n; i++) {
      final o = pt(i);
      if (o.dx > size.width * progress + 2) break;
      canvas.drawCircle(o, 3.5, Paint()..color = isDark ? const Color(0xFF1F2924) : Colors.white);
      canvas.drawCircle(
        o,
        3.5,
        Paint()
          ..color = lineColor
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }

    // --- Touch crosshair ---
    if (touchXNorm != null) {
      final touchedIdx = ((touchXNorm! * (n - 1)).round()).clamp(0, n - 1);
      final touchedPt = pt(touchedIdx);

      // Vertical dashed line
      final crossPaint = Paint()
        ..color = lineColor.withValues(alpha: 0.55)
        ..strokeWidth = 1.2;
      double y = 0;
      while (y < size.height) {
        canvas.drawLine(
          Offset(touchedPt.dx, y),
          Offset(touchedPt.dx, math.min(y + 6, size.height)),
          crossPaint,
        );
        y += 10;
      }

      // Highlighted ring + dot
      canvas.drawCircle(
        touchedPt,
        8,
        Paint()..color = lineColor.withValues(alpha: 0.15),
      );
      canvas.drawCircle(touchedPt, 6, Paint()..color = isDark ? const Color(0xFF1F2924) : Colors.white);
      canvas.drawCircle(
        touchedPt,
        6,
        Paint()
          ..color = lineColor
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke,
      );
      canvas.drawCircle(touchedPt, 3, Paint()..color = lineColor);
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) =>
      old.progress != progress ||
      old.touchXNorm != touchXNorm ||
      old.values != values ||
      old.lineColor != lineColor ||
      old.isDark != isDark;
}

// ============================================================
// Screen
// ============================================================
class MarketPriceDetailScreen extends StatefulWidget {
  final Map<String, dynamic> item;
  final Map<String, dynamic> product;
  final bool isWholesale;

  const MarketPriceDetailScreen({
    super.key,
    required this.item,
    required this.product,
    this.isWholesale = false,
  });

  @override
  State<MarketPriceDetailScreen> createState() =>
      _MarketPriceDetailScreenState();
}

class _MarketPriceDetailScreenState extends State<MarketPriceDetailScreen>
    with TickerProviderStateMixin {
  // --- Palette (supports dark and light mode dynamically) ---
  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  Color get _primary => _isDark ? const Color(0xFF80C652) : const Color(0xFF004532);
  Color get _primaryContainer => _isDark ? const Color(0xFF2D402A) : const Color(0xFF065F46);
  Color get _primaryFixed => _isDark ? const Color(0xFF2D402A) : const Color(0xFFA6F2D1);
  Color get _surfaceContainerLowest => _isDark ? const Color(0xFF1F2924) : const Color(0xFFFFFFFF);
  Color get _surfaceContainerHigh => _isDark ? const Color(0xFF24352C) : const Color(0xFFDFE9FA);
  Color get _outlineVariant => _isDark ? const Color(0xFF2A3D34) : const Color(0xFFBEC9C2);
  Color get _onSurface => _isDark ? Colors.white : const Color(0xFF121C28);
  Color get _onSurfaceVariant => _isDark ? const Color(0xFFAAB7B0) : const Color(0xFF3F4944);
  Color get _error => _isDark ? const Color(0xFFF87171) : const Color(0xFFBA1A1A);
  Color get _errorContainer => _isDark ? const Color(0xFF451A1A) : const Color(0xFFFFDAD6);
  Color get _onErrorContainer => _isDark ? const Color(0xFFFCA5A5) : const Color(0xFF93000A);
  Color get _background => _isDark ? const Color(0xFF0F1C18) : const Color(0xFFF8F9FF);
  Color get _surfaceVariant => _isDark ? const Color(0xFF192B23) : const Color(0xFFD9E3F4);

  static const _marketFullNames = [
    'Mercado Nuevo',
    'CONAPROPE',
    'Los Mina',
    'Villa Consuelo',
    'Cristo Rey',
    'MERCADOM',
    'Supermercados',
  ];

  static const _marketColors = [
    Color(0xFF065F46), // Mercado Nuevo
    Color(0xFF00415F), // CONAPROPE
    Color(0xFF904D00), // Los Mina
    Color(0xFF0E7490), // Villa Consuelo
    Color(0xFFBA1A1A), // Cristo Rey
    Color(0xFF15803D), // MERCADOM
    Color(0xFF4F46E5), // Supermercados
  ];

  static const _marketMultipliers = [0.92, 1.00, 0.96, 1.02, 1.04, 0.95, 1.15];

  // --- State ---
  _RangeFilter _selectedRange = _RangeFilter.day;
  int _selectedMarketIndex = 0; // Default: Mercado Nuevo
  int? _expandedStatIndex; // null = todos colapsados/solapados; 0=Mín, 1=Prom, 2=Máx
  double? _touchXNorm;
  int? _touchedPointIndex;
  DateTime _selectedDay = DateTime.now();

  // Chart layout key to get actual width
  final GlobalKey _chartKey = GlobalKey();

  // --- Animations ---
  late AnimationController _chartAnimController;
  late Animation<double> _chartAnimation;
  late AnimationController _cardAnimController;
  late AnimationController _headerAnimController;
  late Animation<double> _headerAnimation;

  // --- Data ---
  late double _basePrice;
  late Map<String, double?> _realMarketPrices;
  late Map<String, Map<_RangeFilter, List<double>>> _allData;

  String get _currencySymbol =>
      widget.item['currency']?.toString().trim().isNotEmpty == true
          ? '${widget.item['currency']} '
          : '\$';

  bool get _hasRealMarketData => _realMarketPrices.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _basePrice =
        double.tryParse(widget.item['price']?.toString() ?? '20') ?? 20.0;
    _realMarketPrices = _extractRealMarketPrices();
    _allData = _generateAllData();

    // Header fade+slide
    _headerAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _headerAnimation = CurvedAnimation(
      parent: _headerAnimController,
      curve: Curves.easeOutCubic,
    );
    _headerAnimController.forward();

    // Chart draw
    _chartAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    _chartAnimation = CurvedAnimation(
      parent: _chartAnimController,
      curve: Curves.easeInOut,
    );
    _chartAnimController.forward();

    // Staggered cards
    _cardAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) _cardAnimController.forward();
    });

    _loadRemoteHistory();
  }

  Map<String, double?> _extractRealMarketPrices() {
    final key =
        widget.isWholesale ? 'wholesaleMarketPrices' : 'retailMarketPrices';
    final raw = widget.item[key];
    if (raw is! Map) return {};
    final parsed = <String, double?>{};
    raw.forEach((k, v) {
      final numVal = (v as num?)?.toDouble();
      parsed[k.toString()] = (numVal != null && numVal > 0) ? numVal : null;
    });
    return parsed;
  }

  Future<void> _loadRemoteHistory() async {
    final code = widget.item['code']?.toString() ?? '';
    if (code.isEmpty) return;
    final history = await MarketPricesService.instance.fetchHistory(
      productCode: code,
      isWholesale: widget.isWholesale,
    );
    if (!mounted || history.isEmpty) return;
    setState(() {
      for (int mi = 0; mi < _marketFullNames.length; mi++) {
        final name = _marketFullNames[mi];
        final pts = history
            .map((h) => h.marketsPrices[name])
            .whereType<double>()
            .where((v) => v > 0)
            .toList();
        if (pts.length >= 2) {
          _allData[name] = {
            _RangeFilter.week: pts.length > 7 ? pts.sublist(pts.length - 7) : pts,
            _RangeFilter.month: pts,
            _RangeFilter.day: [pts.last],
          };
        }
      }
    });
  }

  @override
  void dispose() {
    _chartAnimController.dispose();
    _cardAnimController.dispose();
    _headerAnimController.dispose();
    super.dispose();
  }

  // ---- Data generation ----
  List<double> _series(double base, int count, double vol, int seed) {
    final rng = math.Random(seed);
    final vals = <double>[base];
    for (int i = 1; i < count; i++) {
      final delta = (rng.nextDouble() - 0.47) * vol;
      vals.add((vals.last + delta).clamp(base * 0.72, base * 1.38));
    }
    return vals.map((v) => double.parse(v.toStringAsFixed(2))).toList();
  }

  Map<String, Map<_RangeFilter, List<double>>> _generateAllData() {
    final out = <String, Map<_RangeFilter, List<double>>>{};
    for (int mi = 0; mi < _marketFullNames.length; mi++) {
      final marketName = _marketFullNames[mi];
      final realPrice = _realMarketPrices[marketName];
      final double mb;
      if (_hasRealMarketData) {
        mb = realPrice ?? 0.0;
      } else {
        mb = _basePrice * _marketMultipliers[mi];
      }
      final seed = (_basePrice * 100).toInt() + mi * 31;
      if (mb <= 0) {
        out[marketName] = {
          _RangeFilter.week: const [],
          _RangeFilter.month: const [],
          _RangeFilter.day: const [],
        };
      } else {
        out[marketName] = {
          _RangeFilter.week: _series(mb, 7, mb * 0.03, seed),
          _RangeFilter.month: _series(mb, 8, mb * 0.02, seed + 7),
          _RangeFilter.day: _series(mb, 24, mb * 0.01, seed + 13),
        };
      }
    }
    return out;
  }

  // ---- Derived getters ----
  List<double> get _currentValues =>
      _allData[_marketFullNames[_selectedMarketIndex]]![_selectedRange] ??
      const [];

  Color _marketColorAt(int index) {
    final idx = index.clamp(0, _marketColors.length - 1);
    if (_isDark) {
      const darkColors = [
        Color(0xFF80C652),
        Color(0xFF38BDF8),
        Color(0xFFFBBF24),
        Color(0xFF22D3EE),
        Color(0xFFF87171),
        Color(0xFF34D399),
        Color(0xFFA78BFA),
      ];
      return darkColors[idx];
    }
    return _marketColors[idx];
  }

  Color get _selectedMarketColor => _marketColorAt(_selectedMarketIndex);

  double? _getMarketDisplayPrice(int i) {
    final marketName = _marketFullNames[i];
    if (_hasRealMarketData && _realMarketPrices[marketName] == null) {
      return null;
    }
    final vals = _allData[marketName]![_selectedRange] ?? const [];
    if (_touchedPointIndex != null && _touchedPointIndex! < vals.length) {
      return vals[_touchedPointIndex!];
    }
    if (_hasRealMarketData) {
      return _realMarketPrices[marketName];
    }
    return vals.isNotEmpty ? vals.first : _basePrice * _marketMultipliers[i];
  }

  double get _avgPrice {
    if (_hasRealMarketData) {
      final valid = <double>[];
      for (int i = 0; i < _marketFullNames.length; i++) {
        final p = _getMarketDisplayPrice(i);
        if (p != null && p > 0) valid.add(p);
      }
      if (valid.isEmpty) return _basePrice;
      final sum = valid.fold<double>(0.0, (a, b) => a + b);
      return double.parse((sum / valid.length).toStringAsFixed(2));
    }
    if (!widget.isWholesale) {
      return _getMarketDisplayPrice(6) ?? _basePrice;
    }
    double sum = 0;
    const wholesaleCount = 6;
    for (int i = 0; i < wholesaleCount; i++) {
      sum += _getMarketDisplayPrice(i) ?? 0.0;
    }
    return sum / wholesaleCount;
  }

  double? get _touchedPrice {
    final idx = _touchedPointIndex;
    final v = _currentValues;
    if (idx == null || idx >= v.length) return null;
    return v[idx];
  }

  String _getTouchedLabel(int idx) {
    switch (_selectedRange) {
      case _RangeFilter.week:
        const days = [
          'Lunes',
          'Martes',
          'Miércoles',
          'Jueves',
          'Viernes',
          'Sábado',
          'Domingo',
        ];
        if (idx >= 0 && idx < days.length) return days[idx];
        return '';
      case _RangeFilter.month:
        const months = [
          'Enero',
          'Febrero',
          'Marzo',
          'Abril',
          'Mayo',
          'Junio',
          'Julio',
          'Agosto',
          'Septiembre',
          'Octubre',
          'Noviembre',
          'Diciembre',
        ];
        if (idx >= 0 && idx < months.length) return months[idx];
        return '';
      case _RangeFilter.day:
        final hour = idx.clamp(0, 23);
        final formatted = hour.toString().padLeft(2, '0');
        return '${formatted}h';
    }
  }

  // ---- X-axis labels ----
  List<String> _xLabels() {
    switch (_selectedRange) {
      case _RangeFilter.week:
        return ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
      case _RangeFilter.month:
        return ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago'];
      case _RangeFilter.day:
        return ['00h', '04h', '08h', '12h', '16h', '20h', '23h'];
    }
  }

  List<int> _xLabelIndices() {
    switch (_selectedRange) {
      case _RangeFilter.week:
        return [0, 1, 2, 3, 4, 5, 6];
      case _RangeFilter.month:
        return [0, 1, 2, 3, 4, 5, 6, 7];
      case _RangeFilter.day:
        return [0, 4, 8, 12, 16, 20, 23];
    }
  }

  // ---- Range change ----
  void _changeRange(_RangeFilter r) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedRange = r;
      _touchXNorm = null;
      _touchedPointIndex = null;
    });
    _chartAnimController.forward(from: 0);
  }

  // ---- Market change ----
  void _changeMarket(int idx) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedMarketIndex = idx;
      _touchXNorm = null;
      _touchedPointIndex = null;
    });
    _chartAnimController.forward(from: 0);
  }

  // ---- Touch handling ----
  void _onChartPan(Offset local, double chartWidth) {
    if (chartWidth <= 0) return;
    final norm = (local.dx / chartWidth).clamp(0.0, 1.0);
    final n = _currentValues.length;
    final idx = ((norm * (n - 1)).round()).clamp(0, n - 1);
    setState(() {
      _touchXNorm = norm;
      _touchedPointIndex = idx;
    });
    HapticFeedback.selectionClick();
  }

  void _onChartPanEnd() {
    setState(() {
      _touchXNorm = null;
      _touchedPointIndex = null;
    });
  }

  // ---- Date picker for "Día" ----
  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDay,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
      builder: (ctx, child) {
        final isDarkPicker = Theme.of(ctx).brightness == Brightness.dark;
        return Theme(
          data: Theme.of(ctx).copyWith(
            colorScheme: isDarkPicker
                ? const ColorScheme.dark(
                    primary: Color(0xFF80C652),
                    onPrimary: Color(0xFF0F172A),
                    surface: Color(0xFF1F2924),
                    onSurface: Colors.white,
                  )
                : const ColorScheme.light(
                    primary: Color(0xFF065F46),
                    onPrimary: Colors.white,
                    surface: Colors.white,
                  ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDay) {
      setState(() {
        _selectedDay = picked;
        _touchXNorm = null;
        _touchedPointIndex = null;
      });
      _chartAnimController.forward(from: 0);
    }
  }

  // ---- Card animation helper ----
  Animation<double> _cardAnim(int index) {
    final start = (index * 0.18).clamp(0.0, 1.0);
    final end = (start + 0.45).clamp(0.0, 1.0);
    return CurvedAnimation(
      parent: _cardAnimController,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final unit = widget.product['unit'] as String? ?? 'kg';
    final imageUrl = widget.product['imageUrl'] as String?;
    final itemName = widget.item['name'] as String? ?? 'Producto';

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: _primary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          itemName,
          style: GoogleFonts.manrope(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: _primary,
          ),
        ),
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: _outlineVariant.withValues(alpha: 0.4),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Header summary card (animated)
            _buildAnimatedHeader(imageUrl, unit),
            const SizedBox(height: 28),

            // 2. Interactive chart card
            _buildChartCard(),
            const SizedBox(height: 28),

            // 3. Market comparison list
            Text(
              'Precio en Mercados',
              style: GoogleFonts.manrope(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: _onSurface,
              ),
            ),
            const SizedBox(height: 14),
            ..._buildMarketCards(),
            const SizedBox(height: 28),

            // 4. Supermarket comparison list
            Text(
              'Precio en Supermercado',
              style: GoogleFonts.manrope(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: _onSurface,
              ),
            ),
            const SizedBox(height: 14),
            ..._buildSupermarketCards(),
          ],
        ),
      ),
    );
  }

  // ---- Modal Explicativo del Precio Promedio ----
  void _showPriceExplanationModal() {
    HapticFeedback.lightImpact();
    final isWholesale = widget.isWholesale;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: _surfaceContainerLowest,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Title Header with Icon
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.help_outline_rounded,
                      color: _primary,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '¿Cómo se calcula este precio?',
                          style: GoogleFonts.manrope(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: _onSurface,
                          ),
                        ),
                        Text(
                          isWholesale
                              ? 'Modo Venta al por Mayor'
                              : 'Modo Venta al Detalle',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: isWholesale
                                ? const Color(0xFF0369A1)
                                : const Color(0xFF15803D),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Divider(height: 1),
              const SizedBox(height: 20),

              // Item 1: ¿Qué es el Precio Promedio?
              _buildExplanationRow(
                icon: Icons.analytics_outlined,
                title: '¿Qué es el Precio Promedio?',
                description: isWholesale
                    ? 'Es el precio medio estimado que pagan los comerciantes y revendedores al comprar grandes volúmenes en los mercados mayoristas.'
                    : 'Es el precio medio estimado de venta al consumidor final, que encuentras en los mercados minoristas.',
              ),
              const SizedBox(height: 16),

              // Item 2: ¿Cómo lo obtenemos?
              _buildExplanationRow(
                icon: Icons.calculate_outlined,
                title: '¿Cómo se calcula?',
                description:
                    'Registramos y comparamos las tarifas vigentes en los principales Mercados obteniendo asi la media de venta entre cada uno de ellos.',
              ),
              const SizedBox(height: 16),

              // Item 3: ¿Para qué sirve?
              _buildExplanationRow(
                icon: Icons.lightbulb_outline_rounded,
                title: '¿Para qué te sirve?',
                description:
                    'Te sirve como una guía imparcial de referencia para comprobar si estás pagando un precio justo o para negociar mejores precios.',
              ),
              const SizedBox(height: 28),

              // Close Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: _isDark ? const Color(0xFF0F172A) : Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    '¡Entendido!',
                    style: GoogleFonts.manrope(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildExplanationRow({
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _background,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 20, color: _primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.manrope(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: _onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: _onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // 1. Header Card
  // ============================================================
  Widget _buildAnimatedHeader(String? imageUrl, String unit) {
    return AnimatedBuilder(
      animation: _headerAnimation,
      builder: (_, child) => Transform.translate(
        offset: Offset(0, 20 * (1 - _headerAnimation.value)),
        child: Opacity(opacity: _headerAnimation.value, child: child),
      ),
      child: Material(
        color: _surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _showPriceExplanationModal,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _surfaceContainerLowest,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _outlineVariant.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                // Product image
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _outlineVariant.withValues(alpha: 0.4),
                    ),
                    color: _surfaceContainerHigh,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: imageUrl != null && imageUrl.isNotEmpty
                      ? Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Icon(
                            Icons.grain,
                            size: 36,
                            color: _primaryContainer,
                          ),
                        )
                      : Icon(
                          Icons.grain,
                          size: 36,
                          color: _primaryContainer,
                        ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              widget.isWholesale
                                  ? 'PRECIO PROMEDIO POR MAYOR'
                                  : 'PRECIO PROMEDIO AL DETALLE',
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.7,
                                color: _onSurfaceVariant,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: _onSurfaceVariant.withValues(alpha: 0.6),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        alignment: WrapAlignment.start,
                        runSpacing: 4,
                        children: [
                          Text(
                            '$_currencySymbol${_avgPrice.toStringAsFixed(2)}',
                            style: GoogleFonts.manrope(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              color: _primary,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '/ ${widget.item['unit'] ?? widget.product['unit'] ?? 'lb'}',
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                              color: _onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: widget.isWholesale
                                  ? (_isDark ? const Color(0xFF0C2B3A) : const Color(0xFFE0F2FE))
                                  : (_isDark ? const Color(0xFF2D402A) : const Color(0xFFDCFCE7)),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: widget.isWholesale
                                    ? (_isDark
                                        ? const Color(0xFF0284C7).withValues(alpha: 0.4)
                                        : const Color(0xFF0284C7).withValues(alpha: 0.3))
                                    : (_isDark
                                        ? const Color(0xFF80C652).withValues(alpha: 0.4)
                                        : const Color(0xFF16A34A).withValues(alpha: 0.3)),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  widget.isWholesale
                                      ? Icons.inventory_2_outlined
                                      : Icons.shopping_bag_outlined,
                                  size: 12,
                                  color: widget.isWholesale
                                      ? (_isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1))
                                      : (_isDark ? const Color(0xFF80C652) : const Color(0xFF15803D)),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  widget.isWholesale
                                      ? 'Al por Mayor'
                                      : 'Al Detalle',
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: widget.isWholesale
                                        ? (_isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1))
                                        : (_isDark ? const Color(0xFF80C652) : const Color(0xFF15803D)),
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
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // 2. Chart Card (interactive)
  // ============================================================
  Widget _buildChartCard() {
    final labels = _xLabels();
    final labelIndices = _xLabelIndices();
    final n = _currentValues.length;
    final touchedPrice = _touchedPrice;
    final color = _selectedMarketColor;

    return Container(
      decoration: BoxDecoration(
        color: _surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _outlineVariant.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ----- Header row (title + price tooltip) -----
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tendencia de Precios',
                    style: GoogleFonts.manrope(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _onSurface,
                    ),
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  transitionBuilder: (child, anim) =>
                      ScaleTransition(scale: anim, child: child),
                  child: touchedPrice != null && _touchedPointIndex != null
                      ? Container(
                          key: ValueKey('${_touchedPointIndex}_$touchedPrice'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: color.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            '${_getTouchedLabel(_touchedPointIndex!)} $_currencySymbol${touchedPrice.toStringAsFixed(2)}',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // ----- Range filter chips -----
            _buildRangeFilterRow(),
            const SizedBox(height: 12),

            // ----- Market selector dropdown (default: Mercado Nuevo) -----
            _buildMarketSelectorDropdown(),
            const SizedBox(height: 16),

            // ----- Chart area or Day Detail View -----
            if (_selectedRange == _RangeFilter.day)
              _buildDayDetailView()
            else if (_currentValues.length < 2)
              Container(
                height: 160,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _background,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 28,
                      color: _onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Sin reporte en ${_marketFullNames[_selectedMarketIndex]} para este boletín.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: _onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            else
              LayoutBuilder(
                builder: (ctx, constraints) {
                  final chartWidth = constraints.maxWidth;
                  return Column(
                    children: [
                      // Y-axis price labels + chart
                      SizedBox(
                        height: 180,
                        child: Row(
                          children: [
                            // Y labels
                            _buildYLabels(chartWidth),
                            const SizedBox(width: 8),
                            // Chart + gesture
                            Expanded(
                              child: GestureDetector(
                                key: _chartKey,
                                behavior: HitTestBehavior.opaque,
                                onPanStart: (d) => _onChartPan(
                                  d.localPosition,
                                  chartWidth - 40,
                                ),
                                onPanUpdate: (d) => _onChartPan(
                                  d.localPosition,
                                  chartWidth - 40,
                                ),
                                onPanEnd: (_) => _onChartPanEnd(),
                                onTapDown: (d) => _onChartPan(
                                  d.localPosition,
                                  chartWidth - 40,
                                ),
                                onTapUp: (_) => _onChartPanEnd(),
                                child: AnimatedBuilder(
                                  animation: _chartAnimation,
                                  builder: (_, _) => CustomPaint(
                                    painter: _ChartPainter(
                                      values: _currentValues,
                                      progress: _chartAnimation.value,
                                      touchXNorm: _touchXNorm,
                                      lineColor: color,
                                      isDark: _isDark,
                                    ),
                                    size: Size.infinite,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // X-axis labels
                      Padding(
                        padding: const EdgeInsets.only(left: 40),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: List.generate(labels.length, (i) {
                            final idx = labelIndices[i];
                            final isTouched =
                                _touchedPointIndex != null &&
                                (_touchedPointIndex! - idx).abs() <=
                                    (n / (labels.length * 1.5)).round();
                            return AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 200),
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 10,
                                fontWeight: isTouched
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isTouched ? color : _onSurfaceVariant,
                              ),
                              child: Text(labels[i]),
                            );
                          }),
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Touch hint
                      AnimatedOpacity(
                        opacity: _touchXNorm == null ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 300),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.touch_app_rounded,
                              size: 14,
                              color: _onSurfaceVariant.withValues(alpha: 0.6),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Toca o desliza para ver el precio',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: _onSurfaceVariant.withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // Day View Layout (Official Report + Stats + Info Banner)
  // ============================================================
  Widget _buildDayDetailView() {
    final color = _selectedMarketColor;
    final currentPrice = _getMarketDisplayPrice(_selectedMarketIndex);

    final selectedMarketFullName = _marketFullNames[_selectedMarketIndex];
    final monthVals =
        _allData[selectedMarketFullName]?[_RangeFilter.month] ?? [];

    double minPrice = double.infinity;
    double maxPrice = double.negativeInfinity;
    double sumPrice = 0;
    int totalCount = 0;

    for (final p in monthVals) {
      if (p <= 0) continue;
      if (p < minPrice) {
        minPrice = p;
      }
      if (p > maxPrice) {
        maxPrice = p;
      }
      sumPrice += p;
      totalCount++;
    }

    final fallbackRef = currentPrice ?? _avgPrice;
    final avgPrice = totalCount > 0 ? sumPrice / totalCount : fallbackRef;
    if (minPrice == double.infinity) minPrice = fallbackRef;
    if (maxPrice == double.negativeInfinity) maxPrice = fallbackRef;

    return Column(
      children: [
        // 1. Reporte Oficial Card
        _buildDayReportCard(currentPrice, color),
        const SizedBox(height: 12),

        // 2. Stats Row (Min, Avg, Max)
        _buildDayStatsRow(
          minPrice: minPrice,
          avgPrice: avgPrice,
          maxPrice: maxPrice,
          selectedMarket: selectedMarketFullName,
        ),
        const SizedBox(height: 12),

        // 3. Info Banner
        _buildDayInfoBanner(),
      ],
    );
  }

  void _showConceptDetailBottomSheet({
    required String title,
    required String value,
    required String unit,
    required String description,
    String? market,
    required Color color,
    required IconData icon,
  }) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: _surfaceContainerLowest,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _outlineVariant.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),

              // Icon badge
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(height: 12),

              // Title
              Text(
                title,
                style: GoogleFonts.manrope(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: _onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),

              // Value & Unit display
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      value,
                      style: GoogleFonts.manrope(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '/ $unit',
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: _onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (market != null && market.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _surfaceVariant.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Mercado: $market',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),

              // Description Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _background,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, size: 20, color: color),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        description,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          height: 1.4,
                          color: _onSurface,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Entendido button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: _isDark ? const Color(0xFF0F172A) : Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(
                    'Entendido',
                    style: GoogleFonts.manrope(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDayReportCard(double? price, Color color) {
    final unit = widget.item['unit']?.toString() ?? 'lb';
    final hasPrice = price != null && price > 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: [Reporte Oficial del Día] ... 07:30 AM
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified_rounded, size: 14, color: color),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'Reporte Oficial del Día',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '07:30 AM',
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: _onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Date string
          Text(
            _formatSpanishDate(_selectedDay),
            style: GoogleFonts.manrope(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: _onSurface.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 8),

          // Price row
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        hasPrice ? '$_currencySymbol${price.toStringAsFixed(2)}' : 'Sin reporte',
                        style: GoogleFonts.manrope(
                          fontSize: hasPrice ? 28 : 22,
                          fontWeight: FontWeight.w800,
                          color: hasPrice ? color : _onSurfaceVariant,
                        ),
                      ),
                      if (hasPrice) ...[
                        const SizedBox(width: 6),
                        Text(
                          '/ $unit',
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: _onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _isDark ? const Color(0xFF24352D) : const Color(0xFFE2E9F9),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '— Sin cambio',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _isDark ? const Color(0xFFAAB7B0) : const Color(0xFF3B4858),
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

  Widget _buildDayStatsRow({
    required double minPrice,
    required double avgPrice,
    required double maxPrice,
    required String selectedMarket,
  }) {
    final unit =
        widget.item['unit']?.toString() ??
        widget.product['unit'] as String? ??
        'lb';

    final items = [
      (
        title: 'MÍNIMO',
        value: '$_currencySymbol${minPrice.toStringAsFixed(2)}',
        subtitle: 'Mínimo del Mes',
        color: _isDark ? const Color(0xFF80C652) : const Color(0xFF065F46),
        icon: Icons.arrow_downward_rounded,
        sheetTitle: 'Precio Mínimo del Mes',
        sheetColor: _isDark ? const Color(0xFF80C652) : const Color(0xFF065F46),
        description:
            'Es el valor más bajo registrado en el mes actual para $selectedMarket. Te permite visualizar la oferta más económica en este mercado.',
      ),
      (
        title: 'PROMEDIO',
        value: '$_currencySymbol${avgPrice.toStringAsFixed(2)}',
        subtitle: 'Promedio del Mes',
        color: _onSurface,
        icon: Icons.functions_rounded,
        sheetTitle: 'Precio Promedio del Mes',
        sheetColor: _primaryContainer,
        description:
            'Es la media calculada entre los valores de cada día del mes actual para $selectedMarket. Sirve como referencia del costo habitual en este mercado.',
      ),
      (
        title: 'MÁXIMO',
        value: '$_currencySymbol${maxPrice.toStringAsFixed(2)}',
        subtitle: 'Más alto del mes',
        color: _error,
        icon: Icons.arrow_upward_rounded,
        sheetTitle: 'Precio Máximo del Mes',
        sheetColor: _error,
        description:
            'Es el valor más alto registrado en el mes actual para $selectedMarket. Indica el precio máximo alcanzado en este mercado.',
      ),
    ];

    return Column(
      children: List.generate(items.length, (i) {
        final item = items[i];
        final isExpanded = _expandedStatIndex == i;
        final isLast = i == items.length - 1;
        // Medio solapados cuando están colapsados; al expandirse se separa limpiamente.
        final double heightFactor = (isExpanded || isLast) ? 1.0 : 0.78;

        return Padding(
          padding: EdgeInsets.only(bottom: isExpanded && !isLast ? 8.0 : 0.0),
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: heightFactor,
            child: Material(
              color: _surfaceContainerLowest,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                key: Key('stat_card_$i'),
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _expandedStatIndex = isExpanded ? null : i;
                  });
                },
                borderRadius: BorderRadius.circular(14),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(
                    14,
                    12,
                    14,
                    isExpanded ? 14 : 18,
                  ),
                  decoration: BoxDecoration(
                    color: _surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isExpanded
                          ? item.color.withValues(alpha: _isDark ? 0.55 : 0.45)
                          : _outlineVariant.withValues(
                              alpha: _isDark ? 0.65 : 0.45,
                            ),
                      width: isExpanded ? 1.2 : 1.0,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: _isDark ? 0.24 : 0.05,
                        ),
                        blurRadius: 8,
                        offset: const Offset(0, -1),
                      ),
                    ],
                  ),
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Icon(item.icon, size: 15, color: item.color),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.jetBrainsMono(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                  color: isExpanded
                                      ? item.color
                                      : _onSurfaceVariant,
                                ),
                              ),
                            ),
                            Icon(
                              isExpanded
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 18,
                              color: _onSurfaceVariant,
                            ),
                          ],
                        ),
                        if (isExpanded) ...[
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    item.value,
                                    style: GoogleFonts.manrope(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: item.color,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '/ $unit',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: _onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          InkWell(
                            key: Key('stat_concept_info_$i'),
                            onTap: () => _showConceptDetailBottomSheet(
                              title: item.sheetTitle,
                              value: item.value,
                              unit: unit,
                              description: item.description,
                              market: selectedMarket,
                              color: item.sheetColor,
                              icon: item.icon,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      item.subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        color: _onSurfaceVariant,
                                        decoration: TextDecoration.underline,
                                        decorationColor: _onSurfaceVariant
                                            .withValues(alpha: 0.45),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.info_outline_rounded,
                                    size: 15,
                                    color: item.color,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildDayInfoBanner() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      child: Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: _isDark ? const Color(0xFF80C652) : _onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'El precio de mercado se reporta oficialmente 1 vez al día durante la apertura comercial.',
              style: GoogleFonts.inter(
                fontSize: 12,
                color: _onSurfaceVariant,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatSpanishDate(DateTime dt) {
    const days = [
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo',
    ];
    const months = [
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre',
    ];
    final dayName = days[dt.weekday - 1];
    final monthName = months[dt.month - 1];
    return '$dayName, ${dt.day} de $monthName de ${dt.year}';
  }

  // Y-axis labels
  Widget _buildYLabels(double chartWidth) {
    final vals = _currentValues;
    final minV = vals.reduce(math.min);
    final maxV = vals.reduce(math.max);
    final vRange = (maxV - minV) == 0 ? 1.0 : maxV - minV;
    final displayMin = minV - vRange * 0.18;
    final displayMax = maxV + vRange * 0.18;

    return SizedBox(
      width: 40,
      height: 180,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _yLabel(displayMax),
          _yLabel((displayMax + displayMin) / 2),
          _yLabel(displayMin),
        ],
      ),
    );
  }

  Widget _yLabel(double value) => Text(
    '$_currencySymbol${value.toStringAsFixed(0)}',
    style: GoogleFonts.jetBrainsMono(
      fontSize: 9,
      color: _onSurfaceVariant.withValues(alpha: 0.7),
    ),
  );

  // Range filter chips
  Widget _buildRangeFilterRow() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _rangeChip(
            'Semana',
            _RangeFilter.week,
            Icons.calendar_view_week_rounded,
          ),
          const SizedBox(width: 8),
          _rangeChip('Mes', _RangeFilter.month, Icons.calendar_month_rounded),
          const SizedBox(width: 8),
          _rangeChip('Día', _RangeFilter.day, Icons.today_rounded),
          if (_selectedRange == _RangeFilter.day) ...[
            const SizedBox(width: 8),
            _dayPickerChip(),
          ],
        ],
      ),
    );
  }

  Widget _rangeChip(String label, _RangeFilter range, IconData icon) {
    final isSelected = _selectedRange == range;
    return GestureDetector(
      onTap: () => _changeRange(range),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? (_isDark ? const Color(0xFF2D402A) : _primaryContainer.withValues(alpha: 0.12))
              : (_isDark ? const Color(0xFF16251F) : _surfaceVariant.withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? (_isDark ? const Color(0xFF80C652) : _primaryContainer.withValues(alpha: 0.6))
                : (_isDark ? const Color(0xFF2A3D34) : _outlineVariant.withValues(alpha: 0.4)),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected
                  ? (_isDark ? const Color(0xFF80C652) : _primaryContainer)
                  : _onSurfaceVariant,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color: isSelected
                    ? (_isDark ? const Color(0xFF80C652) : _primaryContainer)
                    : _onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dayPickerChip() {
    final formatted =
        '${_selectedDay.day}/${_selectedDay.month}/${_selectedDay.year}';
    return GestureDetector(
      onTap: _pickDay,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: _isDark
              ? const Color(0xFF2D402A)
              : _primaryContainer.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _isDark
                ? const Color(0xFF80C652).withValues(alpha: 0.5)
                : _primaryContainer.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formatted,
              style: GoogleFonts.jetBrainsMono(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _isDark ? const Color(0xFF80C652) : _primaryContainer,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.edit_calendar_rounded,
              size: 13,
              color: _isDark ? const Color(0xFF80C652) : _primaryContainer,
            ),
          ],
        ),
      ),
    );
  }

  // Market selector dropdown (default: Mercado Nuevo)
  Widget _buildMarketSelectorDropdown() {
    final selectedColor = _selectedMarketColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      decoration: BoxDecoration(
        color: _isDark
            ? const Color(0xFF16251F)
            : _surfaceVariant.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _isDark
              ? const Color(0xFF2A3D34)
              : _outlineVariant.withValues(alpha: 0.6),
          width: 1,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          key: const Key('market_selector_dropdown'),
          value: _selectedMarketIndex,
          isExpanded: true,
          dropdownColor: _surfaceContainerLowest,
          borderRadius: BorderRadius.circular(14),
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            color: _primary,
          ),
          selectedItemBuilder: (context) {
            return List.generate(_marketFullNames.length, (i) {
              final dotColor = _marketColorAt(i);
              return Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dotColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _marketFullNames[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: selectedColor,
                      ),
                    ),
                  ),
                ],
              );
            });
          },
          items: List.generate(_marketFullNames.length, (i) {
            final dotColor = _marketColorAt(i);
            final isSelected = _selectedMarketIndex == i;
            return DropdownMenuItem<int>(
              value: i,
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dotColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _marketFullNames[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected ? dotColor : _onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          onChanged: (val) {
            if (val != null) {
              _changeMarket(val);
            }
          },
        ),
      ),
    );
  }

  _EntryType _classifyMarketPrice(double? price, List<double> validPrices) {
    if (price == null || price <= 0 || validPrices.length < 2) {
      return _EntryType.stable;
    }
    final minP = validPrices.reduce(math.min);
    final maxP = validPrices.reduce(math.max);
    if ((maxP - minP).abs() < 0.01) return _EntryType.stable;
    if ((price - minP).abs() < 0.01) return _EntryType.lowest;
    if ((price - maxP).abs() < 0.01) return _EntryType.highest;
    if (price > _avgPrice) return _EntryType.high;
    return _EntryType.stable;
  }

  String _labelForEntryType(_EntryType type, double? price) {
    if (price == null || price <= 0) return 'Sin reporte en este boletín';
    switch (type) {
      case _EntryType.lowest:
        return 'Precio más bajo';
      case _EntryType.stable:
        return 'En promedio oficial';
      case _EntryType.high:
        return 'Sobre el promedio';
      case _EntryType.highest:
        return 'Precio más alto';
    }
  }

  // ============================================================
  // 3. Market comparison cards (6 Plazas Centrales)
  // ============================================================
  List<Widget> _buildMarketCards() {
    const wholesaleCount = 6; // Excludes Supermercados (index 6)
    final validPrices = <double>[];
    for (int j = 0; j < _marketFullNames.length; j++) {
      final pj = _getMarketDisplayPrice(j);
      if (pj != null && pj > 0) validPrices.add(pj);
    }

    return List.generate(wholesaleCount, (i) {
      final displayPrice = _getMarketDisplayPrice(i);
      final type = _classifyMarketPrice(displayPrice, validPrices);
      final isHighest = type == _EntryType.highest && displayPrice != null;
      final anim = _cardAnim(i.clamp(0, 3));

      return AnimatedBuilder(
        animation: anim,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, 30 * (1 - anim.value)),
          child: Opacity(opacity: anim.value.clamp(0.0, 1.0), child: child),
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _buildOneMarketCard(
            name: _marketFullNames[i],
            label: _labelForEntryType(type, displayPrice),
            price: displayPrice,
            type: type,
            isHighest: isHighest,
            isSelected: _selectedMarketIndex == i,
            onTap: () => _changeMarket(i),
          ),
        ),
      );
    });
  }

  // ============================================================
  // 4. Supermarket comparison cards
  // ============================================================
  List<Widget> _buildSupermarketCards() {
    const i = 6; // Supermercados index
    final displayPrice = _getMarketDisplayPrice(i);
    final hasPrice = displayPrice != null && displayPrice > 0;
    final isSelected = _selectedMarketIndex == i;
    final anim = _cardAnim(0);

    return [
      AnimatedBuilder(
        animation: anim,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, 30 * (1 - anim.value)),
          child: Opacity(opacity: anim.value.clamp(0.0, 1.0), child: child),
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GestureDetector(
            onTap: () => _changeMarket(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: isSelected
                    ? const Color(0xFF4F46E5).withValues(alpha: _isDark ? 0.15 : 0.05)
                    : _surfaceContainerLowest,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected
                      ? (_isDark ? const Color(0xFFA78BFA) : const Color(0xFF4F46E5)).withValues(alpha: 0.7)
                      : _outlineVariant.withValues(alpha: 0.5),
                  width: isSelected ? 1.5 : 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isSelected
                        ? const Color(0xFF4F46E5).withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: _isDark ? 0.15 : 0.03),
                    blurRadius: isSelected ? 10 : 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  // Icon badge
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: (_isDark ? const Color(0xFFA78BFA) : const Color(0xFF4F46E5)).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.shopping_cart_rounded,
                      size: 18,
                      color: _isDark ? const Color(0xFFA78BFA) : const Color(0xFF4F46E5),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'Supermercados',
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: _onSurface,
                                ),
                              ),
                            ),
                            if (isSelected) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFF4F46E5,
                                  ).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Viendo',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF4F46E5),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hasPrice
                              ? 'Venta al Detalle (Consumidor)'
                              : 'Sin reporte en este boletín',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: _onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Supermercado',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: _onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasPrice
                            ? '$_currencySymbol${displayPrice.toStringAsFixed(2)}'
                            : 'Sin reporte',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: hasPrice ? 16 : 12,
                          fontWeight: FontWeight.w700,
                          color: hasPrice
                              ? (_isDark ? const Color(0xFFA78BFA) : const Color(0xFF4F46E5))
                              : _onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }

  Widget _buildOneMarketCard({
    required String name,
    required String label,
    required double? price,
    required _EntryType type,
    required bool isHighest,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final hasPrice = price != null && price > 0;
    Color priceColor;
    Color badgeBg;
    Color badgeIconColor;
    IconData icon;

    switch (type) {
      case _EntryType.lowest:
        priceColor = _isDark ? const Color(0xFF80C652) : _primaryContainer;
        badgeBg = _isDark ? const Color(0xFF2D402A) : _primaryFixed;
        badgeIconColor = _isDark ? const Color(0xFF80C652) : _primaryContainer;
        icon = Icons.arrow_downward_rounded;
        break;
      case _EntryType.stable:
        priceColor = _onSurface;
        badgeBg = _surfaceVariant;
        badgeIconColor = _onSurfaceVariant;
        icon = Icons.remove_rounded;
        break;
      case _EntryType.high:
        priceColor = _isDark ? const Color(0xFFFBBF24) : const Color(0xFF904D00);
        badgeBg = _isDark ? const Color(0xFF402E0A) : const Color(0xFFFFEDD5);
        badgeIconColor = _isDark ? const Color(0xFFFBBF24) : const Color(0xFF904D00);
        icon = Icons.arrow_upward_rounded;
        break;
      case _EntryType.highest:
        priceColor = _error;
        badgeBg = _errorContainer;
        badgeIconColor = _onErrorContainer;
        icon = Icons.arrow_upward_rounded;
        break;
    }

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: isSelected
              ? priceColor.withValues(alpha: _isDark ? 0.15 : 0.05)
              : _surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
          border: isHighest
              ? Border.all(color: _error, width: 2)
              : Border.all(
                  color: isSelected
                      ? priceColor.withValues(alpha: 0.5)
                      : _outlineVariant.withValues(alpha: 0.6),
                  width: isSelected ? 1.5 : 1,
                ),
          boxShadow: [
            BoxShadow(
              color: isHighest
                  ? _error.withValues(alpha: 0.08)
                  : (isSelected
                        ? priceColor.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.04)),
              blurRadius: isHighest || isSelected ? 12 : 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // Left accent bar for highest
            if (isHighest)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(width: 4, color: _error),
              ),
            // Selected market indicator
            if (isSelected && !isHighest)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 4,
                  decoration: BoxDecoration(
                    color: priceColor,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(16),
                      bottomLeft: Radius.circular(16),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                isHighest || isSelected ? 20 : 16,
                14,
                16,
                14,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: _onSurface,
                                ),
                              ),
                            ),
                            if (isSelected) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: priceColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Viendo',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: priceColor,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          label,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: _onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  !hasPrice
                      ? Text(
                          'Sin reporte',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _onSurfaceVariant,
                          ),
                        )
                      : isHighest
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  'Elevado',
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.4,
                                    color: _error,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$_currencySymbol${price.toStringAsFixed(2)}',
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: _error,
                                  ),
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                Text(
                                  '$_currencySymbol${price.toStringAsFixed(2)}',
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: priceColor,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: badgeBg,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    icon,
                                    size: 18,
                                    color: badgeIconColor,
                                  ),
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
  }
}
