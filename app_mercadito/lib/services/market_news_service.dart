import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/market_news_model.dart';
import '../repositories/market_data_repository.dart';

class MarketNewsService {
  MarketNewsService._internal({IMarketDataRepository? repository})
      : _repository = repository ?? PostgrestMarketDataRepository() {
    _news = List<MarketNewsItem>.from(_repository.getSeedNews());
  }

  static final MarketNewsService instance = MarketNewsService._internal();

  IMarketDataRepository _repository;
  late List<MarketNewsItem> _news;

  void configureRepository(IMarketDataRepository repository) {
    _repository = repository;
    _news = List<MarketNewsItem>.from(repository.getSeedNews());
  }

  List<MarketNewsItem> getAllNews() {
    return List.unmodifiable(_news);
  }

  Future<List<MarketNewsItem>> refreshNews() async {
    final fetched = await _repository.fetchLatestNews(limit: 40);
    if (fetched.isNotEmpty) {
      _news = fetched;
    }
    return getAllNews();
  }

  List<MarketNewsItem> getNewsByCategory(String category) {
    if (category == 'Todas') return getAllNews();
    return _news
        .where((item) => item.category.toLowerCase() == category.toLowerCase())
        .toList();
  }

  List<MarketNewsItem> searchNews(String query, {String category = 'Todas'}) {
    final baseList = getNewsByCategory(category);
    if (query.trim().isEmpty) return baseList;
    final q = query.trim().toLowerCase();
    return baseList.where((item) {
      return item.title.toLowerCase().contains(q) ||
          item.summary.toLowerCase().contains(q) ||
          item.sourceName.toLowerCase().contains(q) ||
          item.relatedProducts.any((prod) => prod.toLowerCase().contains(q));
    }).toList();
  }

  /// Abre la URL de la publicación original en el navegador externo
  Future<bool> launchSourceUrl(BuildContext context, String url) async {
    try {
      final uri = Uri.parse(url);
      final canOpen = await canLaunchUrl(uri);
      if (canOpen) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (context.mounted) {
          _showErrorSnackBar(context, 'No se pudo abrir el enlace: $url');
        }
        return false;
      }
    } catch (e) {
      if (context.mounted) {
        _showErrorSnackBar(context, 'Error al abrir la fuente original: $e');
      }
      return false;
    }
  }

  void _showErrorSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.link_off_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFFDC2626),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 3),
      ),
    );
  }
}
